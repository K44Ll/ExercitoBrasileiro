# Contratos e Testes - Paula Arquivo (Auditoria)

Documento de contrato dos módulos de auditoria em `game-source/AntiCheat/src/`:
`ACAuditLog`, `ACReviewQueue` e `ACMetrics`, com o plano de integração ao
`AdminService`/HD Admin e os cenários de teste executados em Lune 0.11.2.

Referências do desenho: [[Logs e Auditoria]] (vault) e `docs/API-Contratos.md`.

## 1. Visão geral

| Módulo | Papel | Dependências recebidas |
|---|---|---|
| `ACAuditLog` | log append-only de eventos e casos, sanitização, persistência versionada, retenção, RTBF | codec compatível com `ACEvidence`; store; `ACConfig` opcional; `ACMetrics` opcional |
| `ACReviewQueue` | fila de casos, máquina de estados, claim, CAS por versão, duplo controle | store; `ACEventBus` opcional; `ACMetrics` opcional |
| `ACMetrics` | contadores, gauges e histogramas em memória; taxas derivadas | nenhuma |

Regras comuns:

- **Sem `require` cruzado.** As dependências (`ACEvidence`, `ACEventBus`, `ACConfig`,
  `ACMetrics`) são injetadas pelo bootstrap, como manda o contrato de módulos
  puros em `docs/API-Contratos.md`.
- **Sem serviços do Roblox** e sem `wait`/`spawn`/`:Connect` no código.
- `Record`, `RecordSystem`, `Metrics.*` e todas as consultas **não cedem thread**.
  Apenas `ACAuditLog:Flush` pode ceder quando há um store real (DataStore).
- Erro de programador (construtor/config) **lança**; payload inválido em runtime
  é **ignorado** (`nil`/`false`), seguindo o contrato da equipe.
- Nenhum segredo aparece no código: a chave do HMAC e a URL de webhook vêm do
  bootstrap (`HttpService:GetSecret`/`ServerStorage`).

## 2. Contrato do adaptador de Store

```lua
export type Store = {
    GetAsync: (self: Store, key: string) -> any,
    UpdateAsync: (self: Store, key: string, transform: (any) -> any) -> any,
    RemoveAsync: (self: Store, key: string) -> any,
}
```

Semântica exigida:

1. `GetAsync(key)` devolve `nil` se não existir e uma **cópia** do valor (o DataStore
   serializa; mutar o valor devolvido não pode alterar o armazenado).
2. `UpdateAsync(key, transform)` chama `transform(valorAtual)`; se devolver `nil`,
   **cancela** e o método devolve `nil`; senão grava o novo valor e o devolve.
   O transform pode rodar mais de uma vez em conflito: deve ser puro.
3. `RemoveAsync(key)` remove e devolve o valor anterior.

No Roblox, o bootstrap envolve `DataStoreService:GetDataStore(nome)`:

```lua
-- Esboco do adaptador (bootstrap, fora destes modulos)
function Adapter:UpdateAsync(key, transform)
    local aborted = false
    local result = self.ds:UpdateAsync(key, function(old)
        local new = transform(old)
        if new == nil then aborted = true; return nil end
        return new
    end)
    if aborted then return nil end
    return result
end
```

(O `aborted` é necessário porque o `UpdateAsync` real pode devolver o valor antigo
ao cancelar, e o contrato acima exige `nil`.) Chamadas do adaptador devem ter
`pcall` + retry com backoff no bootstrap - os módulos já tratam erro de store
preservando o buffer.

Adaptadores em memória prontos: `ACAuditLog.NewMemoryStore()` e
`ACReviewQueue.NewMemoryStore()`.

## 3. `ACAuditLog`

Log append-only de eventos do anti-cheat (formato derivado de `ACEvidence`) com
persistência em partes versionadas, índice por jogador (RTBF) e expurgo.

### 3.1 Construtor

```lua
local audit = ACAuditLog.New({
    codec = ACEvidence,          -- obrigatorio: Sanitize/Serialize/SizeOf/Hash (+ IsValid opcional)
    config = ACConfig,           -- opcional: retention.auditDays, evidence.maxBytes
    store = store,               -- opcional: sem store => modo memoria
    clock = os.time,             -- opcional
    hmacKey = segredo,           -- opcional: obrigatorio para HashUid/EraseUser
    sessionId = game.JobId,      -- opcional (vira 12 caracteres alfanumericos)
    placeId = game.PlaceId,      -- opcional
    retentionDays = 30,          -- opcional (default 30 ou config.retention.auditDays)
    maxRecordBytes = 2048,       -- opcional (teto 2048)
    maxBufferRecords = 80,       -- opcional
    maxRecordsPerPart = 100,     -- opcional
    maxPartBytes = 204800,       -- opcional
    maxIndexWritesPerFlush = 10, -- opcional
    metrics = metrics,           -- opcional (ACMetrics)
})
```

### 3.2 Registro

```lua
audit:Record(evidence, extra?) -> id?
audit:RecordSystem(eventType, data?, extra?) -> id?
```

- `evidence` precisa ser uma `ACEvidence` válida (`ACEvidence.IsValid`), senão `nil`.
- `extra` é **allowlist**:

| Campo | Aceito | Regra |
|---|---|---|
| `verdict` | `pendente`, `confirmado`, `falso_positivo`, `inconclusivo`, `revertido` | enum |
| `action` | `nenhuma`, `aviso`, `restricao`, `kick`, `ban_temp`, `ban_perm`, `revertido` | enum |
| `caseId` | string | `^C%w+$`, até 20 |
| `admin` | inteiro ≥ 0 | UserId do admin |
| `meta` | tabela | sanitizada em 256 bytes, chaves sensíveis redigidas |

- O registro final é `{ v, id, ts, seq, uid, cat, rule, sev, src, hash, data, verdict?, action?, caseId?, admin?, meta? }`.
- `RecordSystem` usa `cat = "System"` (extensão da auditoria, não existe no `ACEvidence`),
  `uid = 0` e sanitiza `data` em 512 bytes. Usado por eventos de persistência,
  privacidade e saúde do próprio log.
- **Limite de 2 KB por registro**: se o registro inteiro passar do teto, `data` é
  re-sanitizado com limites decrescentes; persistindo, `data = { ["<truncado>"] = true, bytesOriginais = n }`
  e campos opcionais são descartados na ordem `meta → admin → verdict → action → caseId`.

### 3.3 Persistência

```lua
audit:Flush() -> (gravados: number, erro: string?)
```

Chaves (sessão = `srv1`, dia = `YYYYMMDD`):

| Chave | Conteúdo |
|---|---|
| `log/{sessao}/{parte}` | `{ v, parte, versao, registros, bytes, criado, atualizado }` |
| `ses/{sessao}` | `{ v, iniciado, ultimaParte, atualizado, place }` |
| `dia/{dia}` | `{ v, jobs = {...} }` |
| `meta/dias` | `{ v, dias = {...} }` (máx. 200) |
| `usr/{userId}` | `{ v, uidHash, primeiro, ultimo, refs, casos }` (refs/casos máx. 20) |

- Toda escrita usa `UpdateAsync`; cada parte tem `versao` incrementada a cada lote.
- Lote de até `maxBufferRecords` registros; quando a parte enche, avança para a próxima.
- Falha de escrita restaura o lote no buffer e devolve `(0, erro)`; metadados e
  índices são *best-effort* e não desfazem o lote gravado.
- Uma escrita por UID por lote no índice (`maxIndexWritesPerFlush`); o excedente é
  contado em `Stats().indicesIgnorados` e coberto pela retenção curta dos shards.

### 3.4 Leitura, RTBF e retenção

```lua
audit:ReadPart(sessao, parte) -> parte?
audit:ListUser(userId) -> indice?
audit:HashUid(userId) -> hmac-hex?   -- nil sem hmacKey
audit:EraseUser(userId, { caseHandler = fn? }) -> (resumo?, erro?)
audit:PurgeExpired(now?) -> partesRemovidas
audit:Stats() -> { registrados, gravados, descartados, falhas, indicesIgnorados, buffer, parte, sessao }
audit:GetBuffered() -> number
audit:PeekBuffer() -> { registros }  -- copia (debug/teste)
```

- `EraseUser` exige `hmacKey`; redige os registros indexados (`uid = 0`,
  `uidHash`, `data = { ["<redigido>"] = true }`), chama `caseHandler(caseId, uidHash)`
  para os casos e apaga `usr/{userId}`. Registra `PRIVACY_ERASED` sem PII.
- `PurgeExpired` remove dias inteiros mais antigos que a retenção, via `meta/dias`
  e `dia/*`; retorna quantas partes removeu. **Não** apaga o dia corrente parcial.
- Utilitários verificáveis: `ACAuditLog.Sha256(msg)` e `ACAuditLog.Hmac(key, msg)`
  (HMAC-SHA256 em hexadecimal). O hash de UID é `Hmac(hmacKey, tostring(userId))`.

## 4. `ACReviewQueue`

Máquina de estados de casos com persistência versionada.

```mermaid
stateDiagram-v2
    [*] --> aberto: Open
    aberto --> confirmado: Decide
    aberto --> falso_positivo: Decide
    aberto --> merged: Merge
    aberto --> arquivado: Archive/expurgo
    confirmado --> aplicado: Apply
    confirmado --> falso_positivo: Decide
    confirmado --> arquivado: Archive/expurgo
    aplicado --> revertido: Revert
    falso_positivo --> [*]
    revertido --> [*]
    arquivado --> [*]
    merged --> [*]
```

### 4.1 Construtor e configuração

```lua
local queue = ACReviewQueue.New({
    store = store,        -- opcional: sem store => memoria
    clock = os.time,      -- opcional
    bus = bus,            -- opcional: ACEventBus (publica categoria "Case")
    metrics = metrics,    -- opcional: ACMetrics
    config = {
        mergeWindowSeconds = 600,
        maxOpenPerPlayer = 2,
        claimTtlSeconds = 300,
        retentionDays = 180,
        archiveDays = 30,
        duploControlePermaban = true,
        maxNoteLength = 500,
        maxDecisions = 200,
        maxIndexSize = 500,
        banMinSeconds = 60,
        banMaxSeconds = 31536000,
    },
})
```

### 4.2 Métodos

| Método | Contrato |
|---|---|
| `Open(spec) -> (caseId?, erro?)` | `spec = { uid, nome?, score?, severidade?, regras?, eventos?, janela? }`. Faz merge com caso aberto do mesmo jogador/regra dentro da janela; respeita `maxOpenPerPlayer` |
| `Get(caseId) -> caso?` | valida `^C%w+$` antes de acessar a store |
| `Claim(caseId, adminId, ttl?) -> (ok, erro?)` | lock com expiração; falha se outro admin tem claim ativo |
| `Release(caseId, adminId) -> boolean` | só o dono libera |
| `Decide(caseId, adminId, verdict, note?, versao?) -> (ok, erro?)` | `aberto → confirmado/falso_positivo`; `confirmado → falso_positivo` |
| `CanApply(caseId, adminId, action) -> (ok, erro?)` | validação sem mutação (executor chama antes de punir) |
| `Apply(caseId, adminId, action, ref?, versao?) -> (ok, erro?)` | `confirmado → aplicado`; revalida claim, ação e duplo controle dentro do CAS |
| `Revert(caseId, adminId, note?, versao?) -> (ok, erro?)` | `aplicado → revertido` |
| `AddNote(caseId, adminId, texto) -> (ok, erro?)` | nota sanitizada (UTF-8, sem controles, ≤ 500) |
| `Archive(caseId, motivo?) -> boolean` | `aberto/confirmado → arquivado` |
| `Merge(caseId, destino, adminId?) -> (ok, erro?)` | `aberto → merged` com `mergeInto` |
| `List(status?, limit?) -> { casos }` | lê `idx/{status}` e ordena por prioridade desc, criação asc |
| `CountOpen() -> number` | tamanho da fila aberta |
| `PurgeClosed(now?) -> number` | arquiva abertos antigos e apaga terminais fora da retenção |
| `RedactForErasure(caseId, uidHash?) -> boolean` | RTBF: alvo redigido, eventos e notas apagados, veredito preservado |

`action = { tipo, duracao?, motivo? }`; tipos: `nenhuma`, `aviso`, `restricao`,
`kick`, `ban_temp` (duração entre 60 s e 1 ano), `ban_perm` (sem duração).

### 4.3 Garantias

- Toda mutação incrementa `ver`; `versao` esperada divergente aborta a transição.
- O transform do `UpdateAsync` revalida estado, claim e duplo controle - a checagem
  prévia (`CanApply`) é só uma prévia para o executor.
- `ban_perm` exige uma decisão `confirmar` de **outro** admin quando
  `duploControlePermaban = true`.
- Punir não é responsabilidade do módulo: o executor chama `CanApply`, executa
  `Players:BanAsync` (ou kick) e só então chama `Apply` com a referência.
- Índices (`idx/*`, `u/*`) são mantidos de forma *best-effort*; `List` filtra pelo
  estado real do caso, então índice sujo não produz falso positivo.

## 5. `ACMetrics`

```lua
local metrics = ACMetrics.New({ clock = os.clock, buckets = { 1, 5, 15, 60, 300, 900, 3600 } })
metrics:Increment("case.confirmado", 1)   -- contador (valor finito)
metrics:Gauge("case.fila", 12)             -- ultimo valor
metrics:Observe("case.decision_seconds", 42) -- histograma
metrics:FalsePositiveRate() -> number      -- FP / (FP + confirmados)
metrics:AverageDecisionTime() -> number    -- media do histograma
metrics:Snapshot() -> { counters, gauges, histograms, taxas }  -- copia
metrics:Reset()
metrics:Format() -> string                -- resumo para o comando `ac metricas`
```

Nome inválido (vazio/ > 80) lança; valor não finito é ignorado (`false`). Sem
serviço externo: o bootstrap decide se publica o snapshot no log ou no webhook.

## 6. Integração com o jogo

### 6.1 Bootstrap (esboço)

```lua
-- ServerScriptService/AntiCheatBootstrap (esboco; nao faz parte dos modulos puros)
local ACConfig = require(script.Parent.AntiCheat.ACConfig)
local ACEvidence = require(script.Parent.AntiCheat.ACEvidence)
local ACEventBus = require(script.Parent.AntiCheat.ACEventBus)
local ACMetrics = require(script.Parent.AntiCheat.ACMetrics)
local ACAuditLog = require(script.Parent.AntiCheat.ACAuditLog)
local ACReviewQueue = require(script.Parent.AntiCheat.ACReviewQueue)

local bus = ACEventBus.New()
local metrics = ACMetrics.New()
local audit = ACAuditLog.New({
    codec = ACEvidence, config = ACConfig, metrics = metrics,
    store = AuditDataStoreAdapter, sessionId = game.JobId, placeId = game.PlaceId,
    hmacKey = HttpService:GetSecret("audit_hmac_key"),
})
local queue = ACReviewQueue.New({ bus = bus, metrics = metrics, store = CaseDataStoreAdapter })

bus:SubscribeAll(function(event)
    if ACEvidence.IsValid(event) then
        audit:Record(event)
    end
end)
-- Flush periodico (20 s) em task.spawn no bootstrap e no BindToClose.
```

### 6.2 `AdminService`

O `AdminService` atual (`ServerScriptService.AdminService`) só faz `print`/`warn`
- nada persiste. Integração planejada:

1. Extrair `isAdmin`/`ADMIN_IDS` para um módulo único `AdminPermissions`
   (hoje a lista está duplicada entre `AdminService` e `AdminBarClient`) e corrigir
   `player:GetRankInGroup(0)` (grupo inválido) para o grupo real.
2. Registrar **todo** comando: `audit:Record(evidence, { admin = player.UserId, action = ..., caseId = ... })`
   com `admin.command.executed`/`admin.command.denied`.
3. `ban`: executar e **verificar** o `BanAsync` antes do `Kick` (hoje expulsa mesmo se o ban falhar).
4. Adicionar os comandos `ac` com bucket de rate limit próprio (`"AuditCommand"`,
   5/min) - o cooldown global de 30 s do `"AdminCommand"` inviabiliza a revisão.
5. Notas e evidência detalhada vão pelo `AuditAdminRemote`, não pelo chat.

### 6.3 Plano de comandos `ac`

Restrições do `AdminEvent`: comando `^[a-z]+$` ≤ 12; alvo `^[%w_]+$` ≤ 20; extra
`^[%w_%-]+$` ≤ 20. IDs de caso `C202612160001` passam como alvo; texto livre não.

| Comando | Operação | Efeito | Permissão |
|---|---|---|---|
| `ac` | `list` | 5 casos abertos de maior prioridade | revisor |
| `ac ver <id>` | `get` | resumo do caso | revisor |
| `ac conf <id>` | `decide` | aberto → confirmado | revisor |
| `ac fp <id>` | `decide` | aberto → falso positivo | revisor |
| `ac apl <id> <acao>` | `apply` | confirmado → aplicado (executor) | revisor / 2º p/ permaban |
| `ac rev <id>` | `revert` | aplicado → revertido | revisor sênior |
| `ac busca <nome>` | `search` | casos do jogador | revisor |
| `ac metricas` | `metrics` | `ACMetrics:Format()` | revisor |
| `ac nota <id> <texto>` | `note` | nota livre ≤ 500 | via `AuditAdminRemote` |

`AuditAdminRemote` (RemoteFunction validada no servidor): `{ op, caseId, verdict,
action, note, expectedVersion }`, com validação de tipos, allowlist de `op`,
rate limit e a mesma checagem de permissão. O cliente só apresenta; nunca decide.

### 6.4 Executor de punição

```lua
local ok, reason = queue:CanApply(caseId, adminId, action)
if not ok then return end
local banOk, banErr = pcall(Players.BanAsync, Players, {
    UserIds = { target.UserId },
    Duration = action.tipo == "ban_perm" and -1 or action.duracao,
    DisplayReason = "Voce foi banido. Recorra no Discord do EB.",
    PrivateReason = "Caso " .. caseId,
    ApplyToUniverse = true,
})
if banOk then
    queue:Apply(caseId, adminId, action, "ban:" .. caseId)
    target:Kick("Voce foi banido do EB.")
else
    -- sem kick fantasma: registra a falha e mostra erro ao admin
end
```

### 6.5 HD Admin e CDA

- `HD Admin` (`Workspace.HD Admin`, núcleo externo `require(3239236979)`): não é
  auditável por dentro. Mover para `ServerScriptService`, configurar `Groups` e
  manter fora do fluxo de punição crítica até existir gancho público confirmado.
  Enquanto isso, ações do HD Admin **não** entram na auditoria (limitação).
- `CDA Revision AC`: hoje bane (tenta) a partir de `Eventos.Ok` disparado pelo
  cliente e depende de `plr.Banned` inexistente. Substituir por sinal no barramento
  com rate limit; a punição só sai do fluxo de caso confirmado.

## 7. Testes

Executar na pasta `game-source/AntiCheat`:

```
lune run tests/acauditlog_test.luau
lune run tests/acreviewqueue_test.luau
lune run tests/acmetrics_test.luau
lune run tests/audit_integration_test.luau
```

Resultado em 2026-12-16 (Lune 0.11.2):

| Suíte | IDs | Resultado |
|---|---|---|
| Audit | AU-01..AU-17 | **17 pass, 0 fail** |
| Queue | RQ-01..RQ-24 | **24 pass, 0 fail** |
| Metric | MT-01..MT-12 | **12 pass, 0 fail** |
| Integr | INT-01..INT-05 | **5 pass, 0 fail** |

Cenários cobertos:

- **AU:** registro válido/sequência, evidência inválida, allowlist de `extra`,
  teto de 2 KB, flush versionado com índices, falha de flush preserva buffer,
  rollover de parte, versão incremental, HMAC determinístico, RTBF com redação e
  `caseHandler`, RTBF sem chave, expurgo por retenção, modo memória, limites de
  buffer, `RecordSystem`, vetores conhecidos de SHA-256/HMAC, stats.
- **RQ:** abertura/prioridade, spec inválida, merge, cap por jogador, claim
  exclusivo/expirado, decisão e transição inválida, claim alheio, CAS por versão,
  ban temporário, duplo controle (ligado/desligado), ações inválidas, reversão,
  notas, ordenação da fila, arquivamento/expurgo, merge explícito, RTBF, métricas
  e barramento, taxa de falso positivo, entradas hostis.
- **MT:** contadores, gauges, histogramas/buckets, snapshot imutável, taxa de FP,
  tempo médio, reset, nome inválido, valores não finitos, `Format`.
- **INT:** evidência → barramento → auditoria → flush, evento inválido descartado,
  revisão completa, RTBF atravessando log e fila, falha de persistência sem
  derrubar o jogo.

Testes manuais no Studio (quando o coordenador autorizar): `BanAsync` real,
DataStore real com limites de orçamento, `BindToClose` com flush, 2 ou mais
servidores disputando o mesmo caso.

## 8. Limitações e desconhecidos

- **Hash de evidência não é criptográfico:** `ACEvidence.Hash` é DJB2; serve para
  integridade/dedup, não para assinatura. O HMAC-SHA256 existe só para o UID.
- **HMAC depende de segredo:** sem `hmacKey` (Secret configurado), `EraseUser` falha
  com erro claro - por desenho, não há chave embutida.
- **Índice por UID é capado** (20 refs/20 casos, 10 UIDs por lote): dados antigos
  ficam cobertos só pela retenção curta dos shards.
- **Expurgo por dia inteiro:** o dia corrente pode conter dados além da retenção
  até o próximo expurgo.
- **Adaptador de DataStore e executor de punição não fazem parte destes módulos** -
  são bootstrap no jogo, ainda não implementados.
- **HD Admin:** internos, API de comandos e schema dos DataStores desconhecidos.
- **Não medido:** orçamento real de DataStore/MemoryStore nesta experiência e
  latência do `BanAsync`.
- O modo memória é para Studio/testes: não cruza servidores.

## 9. Segurança e privacidade

- Allowlist de campos e sanitização por `ACEvidence` (2 KB, profundidade/chaves
  limitadas, redação de chaves sensíveis, UTF-8 validado).
- Nenhum token/webhook em código, documento ou log; o webhook, quando existir no
  bootstrap, fica em `ServerStorage`/Secret e é notificação - nunca fonte de verdade.
- Retenção curta dos eventos brutos (7-30 dias configuráveis), casos 180 dias,
  expurgo registrado sem PII.
- RTBF com HMAC do UID, redação de casos e preservação apenas do veredito agregado.
- Acesso administrativo e revisões são registrados; ban permanente tem duplo controle.

## Links

- Desenho: [[Logs e Auditoria]]
- Contratos da equipe: `docs/API-Contratos.md`
- Integrações por sistema: `docs/Integracao-por-Sistema.md`
- Vulnerabilidades: [[Vulnerabilidades Potenciais]]
- Persistência: [[DataStores]] · [[Salvamento e Carregamento]]
- Administração: [[Administração]]
