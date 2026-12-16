---
tags: [sistema, anti-cheat, auditoria, logs, moderação, privacidade]
status: projeto
---

# Logs e Auditoria

## Identificação
- **Objetivo:** projetar a camada de auditoria do anti-cheat do **Exército Brasileiro [EB]** - o que registrar, em que formato, por quanto tempo, onde persistir com segurança, como um admin revisa casos manualmente e como impedir que o próprio log vire vetor de abuso.
- **Natureza:** **projeto** (Rodada 1). Nada será implementado agora; este documento é o contrato que a implementação futura deve seguir.
- **Localização (prevista):** código novo em `ServerScriptService.AntiCheat.*` (staging `game-source/AntiCheat/`), remote administrativo em `ReplicatedStorage`, sem segredo em `ReplicatedStorage`.
- **Fontes lidas no Studio (somente leitura):** `ServerScriptService.AdminService`, `StarterPlayer.StarterPlayerScripts.AdminBarClient`, `ServerScriptService.CDA Revision AC`, `ServerScriptService.services.KillLogService`, `ServerScriptService.SoftShutdown`, `ServerScriptService.PrivateServerService`, `Workspace.HD Admin.Settings`; webhooks localizados por `script_grep`.
- **Documentos consultados:** [[Administração]], [[DataStores]], [[Salvamento e Carregamento]], [[Vulnerabilidades Potenciais]], [[Manual da Equipe]].

## 1. Estado atual (confirmado pelo código)

Não existe auditoria persistente no jogo. O que existe:

| Sistema | O que registra hoje | Onde registra | Persiste? |
|---|---|---|---|
| `AdminService` | `print`/`warn` de kick, ban, team, kill, heal, to/goto, bring, speed, jump, freeze/thaw | console do servidor | ❌ (some ao desligar) |
| `AdminBarClient` | `print`/`warn` local do comando | console do cliente | ❌ |
| `CDA Revision AC` | `print` de ban/entrada de banido | console do servidor | ❌ |
| `KillLogService` | embed de cada morte no Discord | webhook externo | ⚠️ externo, sem consulta, sem retenção controlada |
| `PrivateServerService` | `print` + webhook de treinamento (mensagem apagada depois) | console + Discord | ⚠️ externo e efêmero |
| `HD Admin` | banland/ranks nos DataStores próprios | DataStores do HD Admin | ⚠️ nomes e schema **desconhecidos** |
| `SoftShutdown` | nada | - | ❌ |

**Conclusão:** hoje é impossível responder "quem baniu quem, por quê, quando e com qual evidência". A única trilha durável de punição é o ban nativo do Roblox (`Players:BanAsync` em `AdminService`) e o banland do HD Admin, ambos sem evidência associada.

### 1.1 Onde aparecem webhooks (valores redigidos)

| Local | Uso | Exposição |
|---|---|---|
| `ServerScriptService.services.KillLogService` | feed de mortes | URL **embutida no código do servidor** |
| `ServerScriptService.services.SegurarService` | aviso de apreensão | URL **embutida no código do servidor** (mesma do KillLog, conforme `script_grep`) |
| `ServerScriptService.ACS_Server` | alertas do ACS via `WebhookModule` | URL **embutida no código do servidor** |
| `ServerScriptService.Gamepasses.radioconfig` | rádio | URL **embutida no código do servidor** |
| `ReplicatedStorage.PrivateServer.Config` | treinamento de patente | URL em **módulo replicado ao cliente** - qualquer jogador lê o token |

Nenhum token é reproduzido neste documento. O webhook replicado é o caso mais grave: com o token, qualquer cliente pode enviar **e apagar** mensagens do canal (o `PrivateServerService` usa `DELETE /messages/{id}`).

## 2. Princípios de projeto

1. **Server-side only.** O cliente nunca escreve no log; ele só dispara sinais que o servidor valida e decide registrar.
2. **Evidência antes de veredito.** O evento bruto (sanitizado) é gravado primeiro; o veredito é uma decisão posterior de um admin, registrada junto.
3. **Allowlist, nunca blocklist.** Campos desconhecidos são descartados, não "filtrados".
4. **Append-only.** Eventos não são editáveis nem apagáveis por admin; casos mudam de estado com compare-and-set versionado. A única remoção é a expurgo automático por retenção/RTBF, que também é registrada (sem dados pessoais).
5. **Orçamento fixo.** A auditoria tem teto próprio de escritas e nunca compete com o salvamento da economia.
6. **Privacidade por padrão.** O mínimo de dados pessoais, pelo menor tempo, com a menor audiência.
7. **Falha do log não trava o jogo.** Se a persistência cair, o jogo continua; eventos ficam em buffer e são descartados com contador, nunca com erro para o jogador.
8. **Todo poder administrativo é registrado** - inclusive a consulta ao log e a decisão de revisão.
9. **Um único dono de cada punição.** Ban nativo, banland do HD Admin e listas temporárias não podem divergir sem reconciliação.

## 3. Arquitetura geral

```mermaid
flowchart LR
  subgraph Fontes
    R[Remotes validados]
    D[Detectores server-side]
    A[AdminService / HD Admin]
    B[Banimentos]
    PS[PrivateServer / KillLog]
    S[SoftShutdown / sessão]
  end

  R --> AS[AuditService.ingest]
  D --> AS
  A --> AS
  B --> AS
  PS --> AS
  S --> AS

  AS --> SAN[Sanitizador + schema]
  SAN --> DED[Dedup + contadores]
  DED --> BUF[Ring buffer]
  BUF --> DS[(DataStore<br/>AntiCheatAudit_v1)]
  BUF --> MS[(MemoryStore<br/>fila viva / contadores / locks)]
  BUF --> WH[Fila de webhook]
  WH --> DC[Discord<br/>somente notificação]

  CS[CaseService] --> DS
  CS --> MS
  ADM[Admin revisor] --> AR[AuditAdminRemote]
  AR --> CS
  CS --> ACT[Executor de ações]
  ACT --> BAN[Players:BanAsync / UnbanAsync]
  ACT --> AS
```

## 4. O que registrar

### 4.1 Taxonomia de eventos

Cada tipo é escolhido **pelo servidor** (call site), nunca pelo cliente.

| Categoria | Tipos | Gravidade padrão | Abre caso? |
|---|---|---|---|
| `admin` | `command.executed`, `command.denied`, `command.invalid` | média | se negado repetidamente |
| `remote` | `invalid_args`, `unauthorized`, `rate_limited`, `honeypot` | baixa→alta | por limiar |
| `movement` | `speed_anomaly`, `fly_signal_corroborado`, `teleport_anomaly` | alta | sim |
| `combat` | `damage_anomaly`, `hit_sem_origem` | alta | sim |
| `economy` | `currency_delta_suspeita` | crítica | sim |
| `ban` | `applied`, `reverted`, `reconciled`, `native_mismatch` | alta | ligado ao caso |
| `case` | `opened`, `claimed`, `decision`, `action_applied`, `action_reverted`, `archived`, `merged` | - | - |
| `access` | `query`, `viewed`, `export_denied` | baixa | não |
| `privacy` | `erase_requested`, `erased`, `purge_ran` | - | não |
| `system` | `flush_failed`, `budget_exceeded`, `webhook_failed`, `schema_rejected` | média | se repetido |
| `session` | `server_start`, `server_end`, `player_join_suspect` | baixa | não |

Regra: **não** registrar join/leave de todo jogador (volume sem valor); registrar apenas contexto de suspeito ou agregados.

### 4.2 Campos do evento

| Campo | Tipo | Conteúdo |
|---|---|---|
| `v` | int | versão do schema (migração explícita) |
| `id` | string | ID único do evento (ULID/GUID) |
| `ts` | int | Unix time do servidor |
| `seq` | int | sequência monotônica por sessão (ordenação) |
| `srv` | table | `{ job = <jobId>, place = <placeId> }` |
| `cat` | enum | categoria (4.1) |
| `type` | string | tipo do evento (4.1) |
| `p` | table | jogador alvo: `{ uid, name, display? }` - `uid` é a identidade; nomes são snapshots |
| `actor` | table | quem gerou: `{ kind = player\|admin\|system, uid }` |
| `src` | table | origem: `{ kind = remote\|prompt\|touch\|detector\|admin, path }` (caminho do remote/instância, máx. 120) |
| `args` | table | argumentos **sanitizados** conforme schema do call site (6) |
| `ctx` | table | contexto: `ping`, `pos` arredondada, `alive`, `humanoidState`, `tool` |
| `sig` | table | sinal: `{ rule, ver, score, limiar }` |
| `ev` | table | evidência: `{ hash, det }` - `det` é pequeno e estruturado por regra |
| `dec` | table? | decisão (só eventos de decisão): `{ verdict, action, admin }` |
| `case` | string? | ID do caso correlacionado |
| `meta` | table? | `{ sampled, dedup, dropped, truncated }` |

Limites duros: **2 KB por evento** (JSON), profundidade de tabela 3, 20 chaves por tabela, string 200 caracteres (salvo campo de schema específico).

### 4.3 O que nunca registrar

- Códigos de acesso de servidor privado (`accessCode`, `shortCode`) - são credenciais; no máximo hash com salt do servidor.
- URLs/tokens de webhook, senhas de API (`LS`), `Secret` de qualquer tipo.
- Chat, voz, mensagens privadas ou qualquer conteúdo de conversa.
- Argumentos brutos de remote (só os campos previstos no schema).
- Instâncias serializadas inteiras (só classe, nome e caminho).
- Dados de pagamento/Robux (fora do escopo).
- Nomes de exibição com caracteres de controle, sem sanitização.

## 5. Formato estruturado

JSON (tabela Luau → `HttpService:JSONEncode`) dentro do DataStore. Chaves curtas e fixas, documentadas na tabela 4.2.

Exemplo de **evento bruto**:

```json
{
  "v": 1,
  "id": "01J9Z6K3M8Q2R",
  "ts": 1790000000,
  "seq": 4821,
  "srv": { "job": "<jobId>", "place": 121821352024962 },
  "cat": "remote",
  "type": "invalid_args",
  "p": { "uid": 4315636604, "name": "calvo90470" },
  "actor": { "kind": "player", "uid": 4315636604 },
  "src": { "kind": "remote", "path": "ReplicatedStorage.Eventos.AdminEvent" },
  "args": { "n": 3, "t": ["string", "string", "string"], "s1": "kick", "s2": "thcruz", "s3": "[truncado 20/180]" },
  "ctx": { "ping": 180, "pos": "1234,56,789", "alive": true },
  "sig": { "rule": "ADMIN_ARG_SCHEMA", "ver": "ac-1", "score": 10, "limiar": 40 },
  "ev": { "hash": "<hash dos inputs>", "det": { "motivo": "extra fora do padrão" } },
  "case": null,
  "dec": null
}
```

Exemplo de **caso** (visão consolidada):

```json
{
  "v": 1,
  "id": "C202612160007",
  "status": "confirmado",
  "ver": 3,
  "criado": 1790000000,
  "atualizado": 1790000500,
  "alvo": { "uid": 4315636604, "nome": "calvo90470" },
  "prioridade": 80,
  "regras": ["ADMIN_ARG_SCHEMA"],
  "eventos": ["01J9Z6K3M8Q2R", "01J9Z6M1A0B7C"],
  "resumo": { "score": 65, "nEventos": 2, "janela": 600 },
  "decisoes": [
    { "admin": 416122579, "acao": "confirmar", "nota": "evidencia consistente", "ts": 1790000400 }
  ],
  "acao": { "tipo": "ban_temp", "duracao": 86400, "ref": "<id do ban>", "aplicada": 1790000450, "revertida": null }
}
```

Decisões de formato:
- `ver` é a versão do registro do caso (compare-and-set em `UpdateAsync`); cada decisão é **anexada** a `decisoes`, nunca sobrescrita.
- `hash` da evidência = hash canônico dos inputs da regra + versão da regra, para deduplicar e detectar repetição sem guardar o input bruto.
- IDs de caso são `C` + data + sequência, **sem hífen** - o `AdminEvent` valida `targetName` com `^[%w_]+$`; IDs com hífen/uppercase só funcionam no remote dedicado (10.4).

## 6. Sanitização dos argumentos

Cada call site declara um schema; o sanitizador aplica o schema e descarta o resto.

| Tipo recebido | Regra |
|---|---|
| `string` | valida UTF-8 (`utf8.len`), remove caracteres de controle, trunca em 200 (marca `[truncado n/200]`) |
| `number` | rejeita `NaN`/`±inf` (`math.isfinite`); fora do intervalo conhecido → registra `"fora_de_faixa"` + valor clampado |
| `boolean` | direto |
| `Vector3` | arredonda para inteiros e formata `"x,y,z"` |
| `Instance` | só `ClassName:Name` + caminho se descendente de `game`; senão `"<instância>"` |
| `EnumItem` | `tostring` limitado |
| `table` | profundidade 3, máx. 20 chaves, chaves convertidas para string; ciclo detectado → `"<ciclo>"` |
| `function`/`thread`/`userdata`/`buffer` | `"<function>"` etc.; `buffer` só tamanho + hash |
| `nil` | omitido |

Esboço da interface (projeto, não implementação):

```lua
-- ServerScriptService.AntiCheat.AuditService
AuditService.emit(category, eventType, {
    player = player,
    src = remoteOrInstance,
    args = { schema = { "string", "string", "string?" }, values = { ... } },
    ctx = { ping = ... },
    sig = { rule = "ADMIN_ARG_SCHEMA", score = 10, threshold = 40 },
    ev = { det = { motivo = "extra fora do padrão" } },
})
```

Regras:
- O sanitizador **nunca** concatena texto do jogador em mensagem de log humana sem escape; o log é estruturado, não textual.
- Strings que parecem URL de webhook/token são redigidas por padrão (`https?://discord...` → `<webhook redigido>`), como defesa em profundidade.
- Se o evento sanitizado passar de 2 KB, descarta campos opcionais na ordem `args → ctx → ev.det`; se ainda passar, grava só o resumo (`sig` + hash + `meta.truncated = true`).

## 7. Onde persistir

| Opção | Papel no desenho | Por quê |
|---|---|---|
| **DataStore** | **fonte de verdade** durável: eventos em lote, casos, índices | sobrevive a servidores, consultável, retenção sob nosso controle |
| **MemoryStore** | fila viva de casos, contadores de rate limit, locks de revisão | rápido, TTL nativo, descartável; **nunca** a única cópia |
| **Webhook (Discord)** | **notificação** de caso grave/decisão | sem consulta, sem retenção nossa, terceiro fora do Brasil; nunca fonte de verdade |
| **Open Cloud / arquivo externo** | exportação de longo prazo (opcional, fora do escopo) | auditoria forense além da janela do DataStore |

### 7.1 Layout no DataStore (`AntiCheatAudit_v1`)

Chaves curtas (limite de 50 caracteres), um escritor por chave sempre que possível:

| Chave | Valor | Escritor |
|---|---|---|
| `ses/{job12}` | `{ iniciado, place, ultimoSeq }` | servidor da sessão |
| `ev/{yyyymmdd}/{job12}/{seq}` | array de até 100 eventos (≤ 200 KB) | servidor da sessão |
| `dia/{yyyymmdd}` | lista de `job12` do dia (para varredura) | servidor da sessão (1 escrita no início) |
| `case/{caseId}` | registro do caso | CaseService (UpdateAsync) |
| `idx/{status}/{yyyymm}` | lista limitada de caseIds | CaseService (UpdateAsync) |
| `usr/{userId}` | `{ primeiro, ultimo, casos = {...} }` (capado) | CaseService |
| `meta/config` | versão de retenção/schema | deploy |

- Escritas em lote: a cada **20 s** ou **100 eventos**, o que vier primeiro (≈ 3 escritas/min por servidor em regime normal).
- `UpdateAsync` obrigatório em `case/*`, `idx/*` e `usr/*` (múltiplos servidores podem escrever). Shards de evento têm dono único (a sessão), então podem usar `SetAsync` com retry.
- Não guardar instâncias, `Vector3` cru - já sanitizado para primitivos.

### 7.2 MemoryStore (`AntiCheatLive_v1`)

| Estrutura | Uso | TTL |
|---|---|---|
| `SortedMap` `fila` | caseId → prioridade (severidade, idade) | 7 dias (reconstruída do DataStore se perder) |
| `HashMap` `contadores` | bucket por jogador/remote, chaves de dedup | 1-10 min |
| `HashMap` `locks` | claim de caso: `{ admin, expira }` | 5 min, renovado |

MemoryStore **não** é auditável a longo prazo: expira e pode ser perdido. Toda informação que precisa sobreviver é gravada no DataStore antes de entrar na fila.

### 7.3 Webhook externo

- Fila em memória + worker em `task.spawn`; **nunca** `PostAsync` dentro do handler do evento.
- URL em `ServerStorage`/`Secrets` (via `HttpService:GetSecret`), **jamais** em `ReplicatedStorage` (hoje o `PrivateServer.Config` está replicado - ver 1.1 e [[Vulnerabilidades Potenciais]] M-16).
- Um único módulo `WebhookQueue` com: rate limit (1 msg/2 s, burst 5), truncamento por campo, `allowed_mentions = { parse = {} }`, `pcall` e backoff.
- Conteúdo: só `caseId`, `uid`, regra, score, severidade, timestamp e status. **Nada** de argumentos, evidência detalhada, notas de admin ou posição.
- Mensagens podem ser apagadas ao fechar o caso (guarda o `messageId` no caso), reduzindo a retenção em terceiro.

### 7.4 Por que não usar webhook como log

Sem query, sem garantia de entrega, sem controle de retenção, com dados pessoais saindo para um terceiro (transferência internacional) e com o token como alvo de ataque. Webhook é notificação, não auditoria.

## 8. Retenção

| Dado | Local | Retenção padrão | Justificativa |
|---|---|---|---|
| Eventos brutos | DataStore `ev/*` | **7 dias** | evidência de curto prazo; reduz exposição e viabiliza RTBF |
| Resumos/agregados anonimizados | DataStore | 30 dias | calibração de regras |
| Casos encerrados | DataStore `case/*` | **180 dias** após o fechamento | contestação e histórico de moderação |
| Casos ligados a ban permanente | DataStore | enquanto o ban durar + 90 dias | defesa do banimento |
| Log de acesso administrativo | DataStore | 180 dias | responsabilização |
| Mensagens de webhook | Discord | 7 dias ou apagar ao fechar o caso | minimização em terceiro |
| Contadores/locks | MemoryStore | minutos | operacional |

- DataStore **não tem TTL**: o expurgo é feito por um job diário (`AuditJanitor`) em um único servidor, com lock em MemoryStore, que lê `dia/*` antigos e remove shards vencidos e casos fechados expirados.
- O expurgo registra apenas `privacy.purge_ran { removidos = n }` - sem dados pessoais.
- Mudança de retenção é configurável (`meta/config`) e versionada; nunca apagar antes do prazo sem registro.

## 9. Privacidade (LGPD / RTBF)

> Orientação de engenharia, não parecer jurídico: o dono do jogo deve confirmar base legal e prazo com um profissional.

| Aspecto | Decisão |
|---|---|
| **Dados tratados** | UserId, nome de usuário (snapshot), DisplayName (opcional), eventos de comportamento no jogo, posição grosseira, horários, decisões administrativas |
| **Finalidade** | segurança do jogo, prevenção a fraude/cheat e moderação - somente |
| **Minimização** | sem chat, sem dados de pagamento, sem argumentos brutos, sem segredos; posição arredondada |
| **Base legal (informativo)** | provável legítimo interesse (LGPD art. 7º, IX) ou execução de contrato (ToS da Roblox); confirmar |
| **Acesso** | somente revisores; toda consulta é registrada (`access.query` com UID do admin e filtro sanitizado) |
| **Retenção** | tabela da seção 8 |
| **RTBF (direito ao esquecimento)** | ver abaixo |
| **Transferência internacional** | evitar PII no webhook Discord (EUA); enviar só UID/caseId |
| **Segurança** | token de webhook server-only, rotação, permissão mínima; DataStore protegido pela Roblox |
| **Incidente** | plano: rotacionar webhook, expurgar, registrar `privacy.erased` |

**RTBF:** a Roblox entrega pedidos de exclusão ao criador; o apagamento automático só funciona para templates de chave configurados. O desenho:
1. `usr/{userId}` é a chave de índice por jogador - é ela que o pedido localiza.
2. Ao receber o pedido: apagar `usr/{userId}`, marcar casos do jogador com `nome = "[redigido]"`, remover evidência detalhada e substituir `uid` por `uid_hash = HMAC(uid, salt)` (salt server-side), preservando veredito agregado.
3. Shards brutos expiram em ≤ 7 dias (retenção curta já é mitigação); se necessário, purgar shards referenciados.
4. Registrar `privacy.erased { casos = n }` sem PII.
5. Se o template automático cobrir `usr/User_{userId}`, manter a chave nesse padrão; senão, implementar o handler via Open Cloud (fora do escopo, ver [[DataStores]]).

O jogo deve ter **política de privacidade** acessível e canal de contato do titular - recomendação ao dono.

## 10. Fluxo de revisão manual

### 10.1 Máquina de estados do caso

```mermaid
stateDiagram-v2
    [*] --> aberto: sinais atingem o limiar
    aberto --> confirmado: admin confirma
    aberto --> falso_positivo: admin descarta
    aberto --> arquivado: expira (30 dias)
    confirmado --> aplicado: ação executada
    confirmado --> falso_positivo: segunda revisão discorda
    aplicado --> revertido: admin reverte
    revertido --> [*]
    falso_positivo --> [*]
    arquivado --> [*]
    aplicado --> [*]: encerrado após estabilizar
```

Estados do caso e transições:

| De | Para | Quem | Efeito |
|---|---|---|---|
| - | `aberto` | CaseService | cria caso, entra na fila, notifica se P0/P1 |
| `aberto` | `confirmado` | revisor | veredito `confirmado`; exige evidência anexada |
| `aberto` | `falso_positivo` | revisor | regra penalizada na calibração |
| `aberto` | `arquivado` | janitor | sem decisão em 30 dias |
| `confirmado` | `aplicado` | revisor (+ 2º aprovador p/ ban permanente) | executa ação, grava `acao.ref` |
| `confirmado` | `falso_positivo` | revisor sênior | corrige erro de primeira revisão |
| `aplicado` | `revertido` | revisor sênior | desfaz ban/restrição (`Players:UnbanAsync`) |
| `aplicado` | `[encerrado]` | janitor | após retenção |

Cada transição grava uma decisão anexada (`decisoes[]`) com admin UID, timestamp e nota.

### 10.2 Fila de casos

- Prioridade = `gravidade * 1e6 + idade_em_minutos` (maior primeiro); casos críticos no topo.
- Merge: casos do mesmo jogador + mesma família de regra dentro de 10 min viram um caso só (campos `eventos[]`).
- Cap: no máximo 2 casos abertos por jogador; excedente vira `merged`.
- Claim: ao abrir um caso, o admin pega um lock de 5 min (renovável); outro admin vê "em revisão por X". A escrita final usa `ver` (otimista) e falha se outro decidiu antes.
- Reconstrução: se o MemoryStore perder a fila, o CaseService re-popula a partir de `idx/aberto/*`.

### 10.3 Ciclo de revisão

1. Sinal chega ao `AuditService` → evento sanitizado → correlação → caso se passar do limiar.
2. Caso entra na fila; P0/P1 notifica no Discord (só metadados).
3. Revisor abre o caso (claim), lê eventos, evidência e histórico do jogador.
4. Decide: `confirmado` ou `falso_positivo` (nota opcional).
5. Se confirmado: aplica a ação (ou escala para 2º aprovador).
6. Ação executada pelo executor único, com resultado verificado e registrado.
7. Reversão possível a qualquer momento por revisor sênior.
8. Métrica semanal de falso positivo por regra → recalibração; regra com FP alto volta a ser só consultiva.

### 10.4 Comandos de admin

Dois canais, por causa dos limites do `AdminEvent` (comando `^[a-z]+$` ≤ 12; alvo `^[%w_]+$` ≤ 20; extra `^[%w_%-]+$` ≤ 20):

**A. Chat (via `AdminService`, mesmo `isAdmin`):**

| Comando | Ação |
|---|---|
| `ac` | lista os 5 casos de maior prioridade |
| `ac ver <id>` | resumo do caso (ID curto sem hífen) |
| `ac conf <id>` | aberto → confirmado |
| `ac fp <id>` | aberto → falso positivo |
| `ac apl <id> <acao> [dur]` | confirmado → aplicado |
| `ac rev <id>` | aplicado → revertido |
| `ac busca <nome>` | casos de um jogador |

**B. Remote dedicado `AuditAdminRemote` (RemoteFunction validada):** operações que não cabem no chat - nota livre (≤ 500 caracteres), ver evidência detalhada, exportar resumo, paginar fila. Mesma permissão, validação própria de schema, rate limit próprio.

Regras de permissão:
- `isAdmin` compartilhado num único módulo `AdminPermissions` (fim da lista duplicada entre `AdminService` e `AdminBarClient`) - ver [[Administração]] B-03.
- `isReviewer` configurável por UID/rank; **não** usar `GetRankInGroup(0)` (grupo inválido).
- Rate limit próprio (`"AuditCommand"`, ex. 5/min) em vez do cooldown global de 30 s de `"AdminCommand"`.
- Ban permanente exige **dois revisores distintos** (um confirma, outro aplica) - configuração `REQUIRE_SECOND_APPROVER`.

### 10.5 Execução de ações

- Executor único (`AuditActionExecutor`): `Players:BanAsync{ UserIds, Duration, DisplayReason, PrivateReason = "Caso " .. caseId, ApplyToUniverse = true }` e `Players:UnbanAsync{...}`, ambos em `pcall` com resultado verificado.
- Diferença do `AdminService` atual: **não expulsar se o ban falhou**; registrar `ban.applied`/`ban.failed` e só então `Kick` com mensagem coerente.
- `DisplayReason` genérico (sem acusação detalhada); `PrivateReason` só com o ID do caso (limite de 400 caracteres).
- Espelhar o resultado em `case/{id}` → `acao`.
- Reconciliar periodicamente com `Players:GetBanHistoryAsync` para achar banimentos feitos fora da auditoria (`ban.reconciled`).

## 11. Integração com os sistemas existentes

### 11.1 `AdminService`
- Extrair `isAdmin`/`ADMIN_IDS` para `AdminPermissions` (um só lugar).
- Registrar **todo** comando: `admin.command.executed` (autorizado) e `admin.command.denied` (negado), com alvo UID, comando e resultado - hoje só há `print` ([[Administração]]).
- Corrigir o ban: aplicar e verificar antes do kick; logar a falha.
- Adicionar os comandos `ac` com bucket de rate limit separado.

### 11.2 `AdminBarClient`
- Sem lógica de auditoria no cliente. A UI de casos (painel) é opcional; se existir, é só apresentação e o servidor valida tudo.
- Permissão vinda do servidor (flag no join) em vez da lista duplicada; a lista local é conveniência, nunca autoridade.
- O `AdminEvent` continua sendo o canal; o cliente nunca vê notas internas de outros admins nem evidência sensível sem permissão.

### 11.3 HD Admin
- Configuração observada (`Workspace.HD Admin.Settings`): prefixo `.`; `Groups = {}`; `Gamepasses = { [1836212393] = "VIP" }`; `ViewBanland = 3`; `Cmdbar = 1`; `RankRequiredToViewDashboardIcon = 1`; `PlayerDataStoreVersion`/`SystemDataStoreVersion = "V1.0"`.
- O núcleo é externo (`Workspace.HD Admin.Core.MainModule` → `require(3239236979)`), então **não é auditável por dentro**. O banland vive nos DataStores próprios (nomes desconhecidos).
- Plano:
  1. Mover `HD Admin` para `ServerScriptService` (hoje está em `Workspace`, replicado - M-13).
  2. Configurar `Groups` com o grupo militar real para ranks coerentes (hoje ninguém ganha rank por grupo).
  3. Integração de auditoria **somente via API pública** do HD Admin, se e quando confirmada (`_G.HDAdminMain` ou módulo de comandos customizados no `Config.Commands.Server`). Enquanto não confirmada: as ações do HD Admin **não são auditadas** - limitação documentada.
  4. Recomendar centralizar punições no fluxo auditado e deixar o HD Admin só para comandos de conveniência (jump, speed etc.), reduzindo a divergência de banimentos.
- **Desconhecido:** schema/limites dos DataStores do HD Admin; API de comandos customizados; se ele loga internamente.

### 11.4 `CDA Revision AC`
- Hoje: `Eventos.Ok:OnServerEvent` → `plr.Banned.Value = true` (valor inexistente → erro) + kick; sem validação de quem disparou (qualquer cliente pode chamar).
- No desenho novo: `Eventos.Ok` vira **sinal** para o `AuditService` com rate limit e correlação server-side; **nenhum ban automático** por um sinal de cliente. O ban só sai do fluxo de caso (`confirmado` → `aplicado`).
- Se um ban temporário de sessão for desejado, criar `Banned` de verdade (IntValue/Attribute server-side) ou usar `Players:BanAsync` de curto prazo - nunca depender de instância inexistente.

### 11.5 `KillLogService`
- É feed social, não auditoria. Manter, mas:
  - registrar o **evento estruturado** de morte na auditoria (`combat`/`ban`? → `combat.kill` com atacante/vítima UIDs, arma, distância) para correlacionar anomalias;
  - rate limit e fila no webhook (hoje envia HTTP por morte, sem limite);
  - sanitizar nomes (markdown/`@everyone`) antes do embed;
  - não usar o webhook como fonte de verdade.

### 11.6 `PrivateServerService`
- Registrar na auditoria: `uid` criador, hash do código (salt), tipo de treinamento, UID de quem entrou, resultado - **nunca o código**.
- Tirar o webhook de `ReplicatedStorage.PrivateServer.Config` (replicado!) e rotacionar o token.
- O `messageId` viaja em TeleportData; com o token replicado, um cliente podia apagar mensagens - consequência do segredo exposto, não da auditoria.

### 11.7 `SoftShutdown`
- No `BindToClose`, a auditoria faz seu próprio flush com timeout (≤ 5 s) e não depende do `SoftShutdown` (callbacks rodam em paralelo; o teleporte dispara `PlayerRemoving`).
- Registrar `session.server_end { jogadores = n }` e `audit.flush_failed` se não terminar.
- Eventos gerados após o teleporte podem se perder; o lote periódico limita a perda a ≤ 20 s.

## 12. Proteção contra abuso do próprio log

### 12.1 Flood / amplificação
- Buckets por jogador (40 eventos/min) e por servidor (120/min, configuráveis) no `ingest`.
- Dedup: mesmo `(uid, remote, regra)` em 10 s → incrementa `meta.dedup` no evento existente em vez de criar outro.
- Acima do limite: **1 evento-resumo** por jogador a cada 30 s (`remote.rate_limited { n = count }`), não N eventos.
- Ring buffer de 200 eventos: em overflow descarta primeiro P3 (ruído), **nunca** P0/P1; contador `meta.dropped` preservado.
- O cliente não escolhe texto, tipo nem severidade - só fornece dados que o servidor classifica.
- Escritas de auditoria com teto próprio (60/min por servidor) para não consumir o orçamento de DataStore da economia.

### 12.2 Injeção no webhook
- `HttpService:JSONEncode` sempre; nunca concatenar strings no payload.
- Nome de jogador/DisplayName escapados para markdown do Discord (``\ ` * _ ~ | > `` e `@`) e truncados.
- `allowed_mentions = { parse = {} }` - bloqueia `@everyone`/`@here`/cargo.
- `username`/`avatar_url` fixos no servidor; o jogador não controla o autor da mensagem.
- Campos com limites do Discord (título 256, descrição 4096, campo 1024, 25 campos, total 6000) aplicados antes do envio.
- Nenhuma nota de admin ou argumento bruto vai para o Discord.
- Falha de envio não bloqueia nada; backoff e descarte.

### 12.3 Adulteração
- Não existe remote que escreva evento; o escritor é módulo do servidor.
- Casos: `UpdateAsync` + `ver` (compare-and-set) - dois admins não sobrescrevem decisões.
- Decisões append-only com UID do admin.
- (Opcional) hash-chain por lote (`prev` no registro) para detectar edição no arquivo exportado; verificação fora do jogo, não em runtime.
- Acesso externo ao DataStore só via Open Cloud com API key restrita ao dono - não no jogo.

### 12.4 Dados pessoais no log
- Allowlist de campos, truncamento, redação de URLs/tokens (seção 6).
- Retenção curta de eventos brutos (7 dias) reduz o dano de um vazamento.
- Sem chat/conversas; posição grosseira.
- Agregados pseudonimizados (`HMAC`) para calibração sem PII.

### 12.5 Abuso do poder de revisão
- Toda consulta/decisão é registrada (`access.*`, `case.decision`).
- Ban permanente com duplo controle; reversão só por revisor sênior.
- Claim + versão impedem decisão concorrente silenciosa.
- Métricas por admin (casos revisados, taxa de reversão) para detectar uso abusivo.
- Reversão sempre possível e também registrada.

## 13. Orçamento e desempenho

Premissas a validar na implementação (o jogo suporta até 60 jogadores conforme o brief):

| Recurso | Capacidade (60 jogadores) | Uso projetado |
|---|---|---|
| Escritas de DataStore por servidor | ~2.460/min (60 + 40×60) | ≤ 60/min (teto próprio) |
| Tamanho por valor | 4 MB | lote ≤ 200 KB |
| Evento | - | ≤ 2 KB |
| MemoryStore | quotas por CCU | fila/contadores pequenos |

- Lote a cada 20 s ou 100 eventos → ~3 escritas/min normais.
- Sob ataque: dedup + resumo mantêm o volume quase constante.
- Estimativa de armazenamento: cenário normal (poucos eventos de suspeita) ~ centenas de KB por servidor/hora; retenção de 7 dias mantém o conjunto bem abaixo do limite de 500 MB + 1 MB por usuário vitalício. A implementação deve medir e ajustar a retenção se preciso.
- Leitura de casos: cache em memória por 30 s; admin pagina via MemoryStore.

## 14. Falhas e degradação

| Falha | Comportamento |
|---|---|
| DataStore indisponível | buffer em memória + retry com backoff; após N tentativas, `system.flush_failed`; jogo segue |
| MemoryStore indisponível | fila vira local; casos ainda gravados no DataStore; revisão continua |
| Webhook indisponível | descarta notificação (com log de falha); nada bloqueia |
| Buffer cheio | descarta P3 primeiro; contador de descartados |
| Dois servidores escrevendo o mesmo caso | `UpdateAsync` resolve; o segundo recebe `ver` antigo e refaz |
| Admin aplica ban e o `BanAsync` falha | registra `ban.failed`, **não** expulsa, mostra erro ao admin |
| Servidor encerra | flush no `BindToClose` com timeout; perda máxima de um lote |

## 15. Implementação proposta (módulos)

```
ServerScriptService/
  AntiCheat/
    AuditService        -- ingest, classify, emit (público)
    AuditSchema         -- versão, campos, limites
    AuditSanitizer      -- allowlist por tipo + redação
    AuditBuffer         -- ring buffer, dedup, contadores
    AuditStore          -- DataStore: lote, índices, UpdateAsync, retry
    AuditLive           -- MemoryStore: fila, locks, contadores
    AuditWebhook        -- fila + template + escape + rate limit
    AuditCaseService    -- máquina de estados, claim, versão
    AuditActionExecutor -- BanAsync/UnbanAsync verificados
    AuditAdminHandler   -- validação do AuditAdminRemote e comandos
    AdminPermissions    -- isAdmin/isReviewer (fonte única)
    AuditJanitor        -- expurgo/retenção
ReplicatedStorage/
    AuditShared         -- constantes de schema (SEM segredos)
StarterPlayer/StarterPlayerScripts/
    AuditPanelClient    -- UI opcional de fila (admins), só apresentação
```

Interfaces públicas mínimas:

```lua
-- AuditService
emit(category, eventType, fields)          -- nunca yields para o chamador
emitAdmin(player, command, target, extra, outcome)
flush(timeout)                             -- usado no BindToClose

-- AuditCaseService
openFromSignals(signalIds) -> caseId?
get(caseId) -> case?
decide(caseId, admin, verdict, note, expectedVersion) -> ok, err
applyAction(caseId, admin, action, expectedVersion) -> ok, err
revert(caseId, admin, note, expectedVersion) -> ok, err
```

Nada disso existe hoje; é desenho para a fase de implementação (staging `game-source/AntiCheat/`).

## 16. Verificação (plano de testes da implementação)

- **Sanitizador (fuzz):** `NaN`, `±inf`, tabela cíclica, tabela com 10⁶ chaves, string inválida UTF-8, string de 1 MB, `Instance`, `function`, `buffer` - nenhum deve derrubar o serviço nem estourar 2 KB.
- **Flood:** 60 jogadores disparando o mesmo remote 100×/s - taxa de escrita ≤ teto, P0 preservados, resumo correto.
- **Injeção:** nome com `@everyone`, markdown, newline, `<@&id>` - payload sem ping e com texto escapado.
- **Adulteração:** tentar alterar caso com `ver` antigo → falha; nenhum remote alcança o escritor.
- **Falha de DataStore:** simular erro - jogo continua, buffer drena, `flush_failed` registrado.
- **RTBF:** pedido de teste → índice apagado, caso redigido, hash preservado, `privacy.erased` gravado.
- **Ban:** `BanAsync` falha → sem kick; sucesso → `ban.applied` com `acao.ref` e caso consistente.
- **Concorrência:** dois admins decidindo o mesmo caso → um vence, o outro recebe erro claro.
- **Duplo controle:** ban permanente com um só revisor → recusado.

## 17. Rastreabilidade

| Item | Evidência |
|---|---|
| Sem log persistente de admin | `ServerScriptService.AdminService` → só `print`/`warn` em todos os ramos |
| Lista de admins duplicada | `AdminService.ADMIN_IDS` e `AdminBarClient.ADMIN_IDS` |
| Grupo inválido | `AdminService.isAdmin` → `player:GetRankInGroup(0) >= 200` |
| Ban sem verificação | `AdminService` → `pcall(...BanAsync...)` seguido de `target:Kick` incondicional |
| CDA inoperante | `CDA Revision AC` → `plr.Banned.Value` (instância inexistente) e `Eventos.Ok` sem validação |
| Webhook por morte sem limite | `services.KillLogService` → `sendDiscordEmbed` a cada `humanoid.Died` |
| Webhook replicado | `ReplicatedStorage.PrivateServer.Config` → `TrainingWebhookUrl` |
| HD Admin externo | `Workspace.HD Admin.Core.MainModule` → `require(3239236979)` |
| HD Admin replicado | `Workspace.HD Admin` está em `Workspace` |
| MemoryStore de códigos | `PrivateServerService` → `MemoryStoreService:GetHashMap(Config.MemoryStoreName)` |

**Confirmado pelo código:** tudo acima e o inventário de webhooks (1.1).
**Inferido:** taxas/quotas reais de DataStore/MemoryStore nesta experiência; comportamento interno do HD Admin; limites de retenção adequados.
**Desconhecido:** schema dos DataStores do HD Admin; API de comandos customizados do HD Admin; se `Players.BanningEnabled` está ativo; se existe política de privacidade; grupo militar real para ranks.

## 18. Perguntas em aberto

1. Qual é o grupo Roblox do Exército Brasileiro e o rank mínimo de admin? (hoje `GetRankInGroup(0)` nunca funciona)
2. Quem são os revisores e quantos? Ban permanente exige dois?
3. Qual retenção o dono quer para casos de ban permanente? Qual a orientação jurídica?
4. O HD Admin será mantido, restringido ou aposentado? Existe dashboard externo?
5. Os 3 webhooks atuais (KillLog, Segurar, ACS, rádio) serão consolidados num único canal com fila?
6. Deve haver UI de revisão (painel) além dos comandos de chat?
7. Alguma punição automática é aceitável sem revisão humana? (o desenho assume que não para ban)

## Links
[[Manual da Equipe]] · [[Administração]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[Vulnerabilidades Potenciais]] · [[Arquitetura do Anti-Cheat]] · [[Política de Punição]] · [[Validação de Remotes]] · [[Private Server]]
