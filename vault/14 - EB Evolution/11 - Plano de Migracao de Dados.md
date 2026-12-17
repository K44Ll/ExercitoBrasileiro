---
tags: [eb-evolution, dados, migracao, datastore, persistencia, fase-2]
status: plano-proposto
autor: Débora Lima (Equipe 3 - Data Engineering)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 11 - Plano de Migração de Dados

> [!info] Papel deste documento
> Plano de migração dos stores legados para o `DataService` do EB Core, produzido pela Equipe 3. **Nada foi editado no jogo, no `DataService` ou em qualquer script legado**, e nenhuma sessão de Studio foi necessária: a análise parte do código versionado em `game-source/` e do vault. A implementação do plano é uma rodada futura, após aprovação do coordenador.
>
> Contrato de referência: [[01 - EB Core - Contratos]] §7.3 · Estado do staging: `game-source/EB-Core/src/DataService.lua` · Integração em modo observação: [[07 - Integracao do EB Core]].

## 0. Resumo executivo

| # | Store legado | Chave | Namespace destino | Estratégia | Rollback |
|---|---|---|---|---|---|
| 1 | `PlayerData` | `UserId` (número) | `wallet` | import atômico + **espelho contínuo** | espelho completo |
| 2 | `CodigosUsados_v1` | `tostring(UserId)` | `codes` | import único + **espelho de união** | união (monotônico) |
| 3 | `AutoEquip_v2` | `tostring(UserId)` | `autoEquip` | import único + espelho do último valor | espelho completo |
| 4 | `PrisaoEB_v1` | `tostring(UserId)` | `prison` | import único + espelho do último valor | espelho completo |
| 5 | MemoryStore `PrivateServerCodes_v1` | `shortCode` | **nenhum** | **não migra** - permanece no `PrivateServerService` (§3.5) | n/a |

Princípios que guiam o plano:

1. **Perder dado é o único resultado inaceitável.** A migração nunca é mais arriscada que o legado: qualquer falha leva o jogador de volta ao modo legado, nunca a um perfil vazio.
2. **Um escritor por estado.** Durante a janela de convivência só o `DataService` escreve o perfil novo; os stores legados viram espelho de mão única (Core → legado).
3. **Import atômico.** O bundle legado e o claim do session lock acontecem no mesmo `UpdateAsync`, dentro do `DataService` - não existe estado "meio importado".
4. **Rollback ensaiado, não teórico.** O rollback é um caminho executado em teste de unidade, universo de teste e ensaio geral antes da primeira onda.

## 1. Escopo, fontes e limites

### 1.1 Fontes consultadas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | quadro de comando, regras da operação |
| [[01 - EB Core - Contratos]] §7.3 | contrato do `DataService`: API, namespaces, plano de migração A→B→B2→C, critérios DATA-01..08 |
| [[DataStores]] | inventário original das 5 stores, schemas, escritores/leitores, riscos |
| [[Salvamento e Carregamento]] | ciclo de vida join/leave/BindToClose e corridas |
| [[09 - Dados - Débora Lima]] (Rodada Final) | estado atual após correções: escritor único por store, lock, fila |
| `game-source/EB-Core/src/DataService.lua` | comportamento real do serviço que vai receber os dados |
| `game-source/EB-Core/tests/DataService_test.luau` + `tests/fakes.luau` | infraestrutura de teste pura já existente |
| `game-source/ServerScriptService/{Economia,CodigosService,ArmarioService,PrisaoServer,PrivateServerService}.lua` | formato real dos dados legados hoje |

### 1.2 Não-objetivos

- Não migra `HD Admin` (pacote externo, autoridade paralela; fora das 5 stores).
- Não redesenha regra de negócio (economia, prisão, códigos): só move a persistência.
- Não implementa nada nesta rodada; não edita o `DataService`.

## 2. Inventário atual (o que existe de verdade)

Levantado do código versionado - estado após as correções da Rodada Final:

| # | Store | Chave | Valor atual | Escritor único hoje | Leitor |
|---|---|---|---|---|---|
| 1 | `PlayerData` | `plr.UserId` (número; o motor coage para string) | `{ Dinheiro: number, version: 1, __sessionLock?: { jobId: string, time: number } }` | `Economia` | `Economia` |
| 2 | `CodigosUsados_v1` | `tostring(UserId)` | `{ [CODIGO] = true }` | `CodigosService` | `CodigosService` |
| 3 | `AutoEquip_v2` | `tostring(UserId)` | array de nomes de acessórios (máx. 9) | `ArmarioService` | `ArmarioService` |
| 4 | `PrisaoEB_v1` | `tostring(UserId)` | `{ tempo: number }` (segundos restantes) | `PrisaoServer` | `PrisaoServer` |
| 5 | MemoryStore `PrivateServerCodes_v1` | `shortCode` (8 chars) | `accessCode`, expiração 48 h | `PrivateServerService` | `PrivateServerService` |

Evidências:

- `PlayerData`: `Economia.lua` L3 (`GetDataStore("PlayerData")`), L7 (`SCHEMA_VERSION = 1`), L15 (`__sessionLock`), L38-48 (`migrate`), L54/L89 (`UpdateAsync(plr.UserId, ...)`).
- `CodigosUsados_v1`: `CodigosService.lua` L16, L39 (`GetAsync`), L68 (`UpdateAsync` de marcação idempotente).
- `AutoEquip_v2`: `ArmarioService.lua` L5, L144 (`GetAsync(tostring(userId))`), L176 (`SetAsync`).
- `PrisaoEB_v1`: `PrisaoServer.lua` L22, L161 (`SetAsync`), L165 (`RemoveAsync`), L208 (`GetAsync(tostring(userId))`).
- MemoryStore: `PrivateServerService.lua` L79 (`GetHashMap(Config.MemoryStoreName)`), L105 (`SetAsync(shortCode, accessCode, Config.CodeExpiry)`).

Observações que a migração herda:

1. **Chave numérica x string no `PlayerData`.** A `Economia` usa `plr.UserId` (número) e o histórico documentado mostra um `tostring(uid)` antigo escrito pelo `CodigosService`. A API de DataStore tipa a chave como string; a coerção precisa ser **provada** antes de qualquer escrita (§5, W0), porque dela depende o espelho de rollback.
2. **`__sessionLock` no mesmo valor.** O import deve remover o lock legado; o espelho de rollback deve gravá-lo sem lock (o `Economia` o reivindica ao carregar, se for reativado).
3. **Falha de leitura vira vazio** era o bug clássico dessas stores; as correções atuais bloquearam a regravação, mas o padrão continua sendo o maior risco da migração (R-01).

## 3. Decisões de migração

### 3.1 Mapa de namespaces

| Namespace | version | default | Fonte legada | migrate | validate |
|---|---|---|---|---|---|
| `wallet` | 1 | `{ amount = 0 }` | `PlayerData.Dinheiro` | normaliza número finito, `floor`, clamp `[0, 2^31-1]`; ignora `__sessionLock`; idempotente se `amount` existe | inteiro em `[0, 2^31-1]` |
| `codes` | 1 | `{ used = {} }` | `CodigosUsados_v1` | aceita dict cru ou `{used={...}}`; chave string `1..64`, valor truthy → `true` | tabela `string -> true`, tamanho limitado |
| `autoEquip` | 1 | `{ items = {} }` | `AutoEquip_v2` | aceita array cru ou `{items={...}}`; filtra strings não vazias, deduplica, corta em 9 | array de até 9 strings |
| `prison` | 1 | `{ remaining = 0 }` | `PrisaoEB_v1.tempo` | aceita `{tempo=n}` cru, `{remaining=n}` ou bundle; clamp `[0, MAX_PENA]` | inteiro `>= 0` |

`MAX_PENA` é regra de negócio (Equipe 5) - provisório de 7 dias (604800 s), a confirmar.

### 3.2 Por que o import importa pelo gancho `migrate`

Lendo o `DataService` real:

- `prepareProfile` (`DataService.lua` L173-227) só chama `spec.migrate` quando `old ~= nil` **e** `old.namespaces == nil`. Um fixture legado gravado em `profile_v2/{uid}` alimenta o `migrate` de cada namespace com `fromVersion = 0` - é exatamente o caminho do teste DATA-04 (`DataService_test.luau` L39-74).
- `serialize` (L230-246) grava só `namespaces` + `__meta.namespaceVersions`: o bundle legado é consumido uma vez e não vai para o perfil final.
- O lock é reivindicado no mesmo `UpdateAsync` do load (L383-403): **o import e o claim são uma única escrita atômica**.

Consequência de desenho: o import não é um script que "lê legado e dá `Set` depois". É um **bundle composto passado ao load**, migrado dentro do transform atômico.

Corolário crítico: se já existir um `profile_v2/{uid}` com `namespaces` (mesmo com um namespace só), o `prepareProfile` preenche os ausentes com `default` **sem chamar `migrate`** - um perfil parcial importaria "vazio" por cima. Regra: **nunca gravar `namespaces` parcial; ou o bundle inteiro, ou nada.**

### 3.3 Bundle composto (staging em memória, nunca persistido como `namespaces`)

```lua
-- Montado pelo LegacyImporter somente quando as 4 leituras legadas têm sucesso.
-- Gravado em profile_v2/{uid} e consumido pelo migrate de cada namespace.
{
    __legacy = {
        source = "migration-v1",
        at = 1766000000,                       -- timestamp do import
        playerData = { Dinheiro = 1234, version = 1 }, -- __sessionLock removido
        codes = { ["EB2026"] = true },
        autoEquip = { "Capacete", "Colete" },
        prison = { tempo = 240 },
    },
}
```

Cada `migrate` precisa ser **total** (nunca lança para nenhuma entrada) e reconhecer três formatos: fixture cru legado (`{Dinheiro=100}`, compatível com DATA-04), bundle (`__legacy.*`) e valor já migrado (idempotência).

### 3.4 Escrita de staging e a regra do escritor único

Duas opções:

| Opção | Como | Prós | Contras |
|---|---|---|---|
| A (recomendada) | Extensão pequena do `DataService`: `LoadProfile(player, options?)` / `AwaitProfile(player, timeout?, options?)` com `options.legacy = bundle`; `prepareProfile` usa o bundle quando `old == nil` | `DataService` continua o único escritor de `profile_v2`; atômico; testável com fakes | depende da Equipe 1 aprovar a extensão de contrato |
| B | O `LegacyImporter` grava o bundle em `profile_v2/{uid}` antes do load | não toca no `DataService` | segundo escritor temporário de `profile_v2`; janela entre staging e load |

O plano adota **A**. A extensão é aditiva e mantém a assinatura atual funcionando.

### 3.5 MemoryStore `PrivateServerCodes_v1` - decisão: não migrar

- O contrato do `DataService` diz explicitamente que ele **não** gerencia "MemoryStore de servidor privado" ([[01 - EB Core - Contratos]] §7.3).
- `OpenGlobalStore` embrulha `DataStoreService` (`DataService.lua` L631-701), não `MemoryStoreService`; não há operação com TTL.
- O conteúdo é efêmero (expira em 48 h) e não é dado de jogador: perder não perde progresso, só invalida códigos de entrada de servidor privado ativos.
- Migrar para DataStore exigiria campo de expiração + job de limpeza e escritas por código gerado - custo sem benefício.

**Plano para a #5:** permanece no `PrivateServerService` (dono atual), com nome vindo de `Config.MemoryStoreName` e o fallback local de Studio documentado. Se o dono insistir na centralização, é uma mudança de contrato da Equipe 1 (adicionar `OpenMemoryStore(name, owner)` ao `DataService`) - não faz parte deste plano.

## 4. Arquitetura da migração

```mermaid
flowchart TB
    subgraph LEG["Stores legados - leitura na migração, espelho no rollback"]
        PD[("PlayerData<br/>{Dinheiro, version, __sessionLock}")]
        CU[("CodigosUsados_v1<br/>{CODIGO = true}")]
        AE[("AutoEquip_v2<br/>array de acessórios")]
        PE[("PrisaoEB_v1<br/>{tempo}")]
        MS[("MemoryStore PrivateServerCodes_v1<br/>efêmero, TTL 48h")]
    end

    IMP["LegacyImporter (Equipe 3)<br/>lê os 4 stores por OpenGlobalStore"]
    BUNDLE["Bundle composto<br/>{__legacy = {...}}"]
    DS["DataService<br/>session lock + UpdateAsync atômico"]
    NS["Namespaces versionados<br/>wallet · codes · autoEquip · prison"]
    SHIM["Shims legados<br/>Economia, Codigos, Armário, Prisão<br/>(write-off por jogador)"]
    MIRROR["Espelho de rollback<br/>Core → stores legados"]
    LOG[("EBMigrationLog_v1<br/>status por jogador")]
    PSP["PrivateServerService<br/>permanece dono"]

    PD --> IMP
    CU --> IMP
    AE --> IMP
    PE --> IMP
    IMP -->|"4 leituras OK"| BUNDLE
    BUNDLE -->|"LoadProfile(player, {legacy})"| DS
    DS --> NS
    NS --> SHIM
    DS --> MIRROR
    MIRROR --> PD
    MIRROR --> CU
    MIRROR --> AE
    MIRROR --> PE
    IMP --> LOG
    MS --> PSP
```

### 4.1 Máquina de estados por jogador

```mermaid
stateDiagram-v2
    [*] --> Legacy
    Legacy --> Importando: PlayerAdded
    Importando --> Core: 4 leituras OK + perfil migrado
    Importando --> Legacy: leitura falhou após retries
    Core --> Core: sessão (lock, autosave, espelho)
    Core --> [*]: PlayerRemoving / save final
    Legacy --> [*]: PlayerRemoving / saves legados
```

Regras da máquina:

- `Importando` tem timeout curto (ex.: 5 s) - estourou, cai para `Legacy`. **Migração nunca expulsa jogador.**
- `Core` desliga os handlers de persistência legados **daquele jogador** (shims checam o modo); `Legacy` mantém tudo ligado.
- O modo é decidido **antes** de qualquer escritor legado agir - os handlers legados esperam a decisão (com timeout que cai para `Legacy`).

### 4.2 Formato do relatório

`OpenGlobalStore("EBMigrationLog_v1", "DataMigration")`, chave `tostring(uid)`:

```lua
{
    at = 1766000000,
    status = "IMPORTED" | "ALREADY_IMPORTED" | "IMPORT_READ_FAILED" | "LEGACY_MODE"
          | "MIGRATE_FAILED" | "RECONCILED" | "ROLLED_BACK",
    sources = {                    -- por store
        playerData = { ok = true, bytes = 64, normalized = "amount 1234 -> 1234" },
        codes      = { ok = true, count = 12 },
        autoEquip  = { ok = true, count = 3, dropped = 0 },
        prison     = { ok = true, remaining = 240 },
    },
    profileKey = "profile_v2/1234567890",
    warnings = { "autoEquip truncado de 11 para 9" },
}
```

Sem nomes de jogador, sem texto de chat: só UserId e valores normalizados - consistente com a regra de privacidade do EB Core §4.5.

## 5. Fases e janela de convivência

```mermaid
flowchart LR
    W0["W0 Preparação<br/>censo + backup"] --> W1["W1 Sombra<br/>dry-run, sem escrita"]
    W1 --> W2["W2 Piloto<br/>contas de teste + voluntários"]
    W2 --> W3["W3 Ondas<br/>10% → 50% → 100%"]
    W3 --> W4["W4 Estabilização<br/>100% core, espelho on → off"]
    W4 --> W5["W5 Aposentadoria<br/>stores arquivadas"]
    W2 -. "incidente" .-> RB["Rollback R1/R2"]
    W3 -. "incidente" .-> RB
    RB -. "reconciliação + re-import" .-> W3
```

| Fase | O que acontece | Escritas em `profile_v2` | Espelho legado | Critério de saída |
|---|---|---|---|---|
| **W0** | Censo via `ListKeysAsync` (só leitura), prova da coerção de chave, backup completo dos stores legados, fixtures anonimizadas | nenhuma | n/a | censo anexado ao relatório; backup verificado por amostra |
| **W1** | Import em modo sombra a cada join: lê legado, monta o bundle, compara com o que o legado carregou; não grava | nenhuma | n/a | ≥ 48 h e ≥ N sessões com divergência < 0,1% e nenhuma falha de leitura não tratada |
| **W2** | Piloto em allowlist (contas de teste + voluntários); cutover completo por jogador | piloto | ligado | 7 dias sem incidente; reconciliação OK; ensaio de rollback aprovado |
| **W3** | Ondas por cohort estável (`hash(userId) % 100 < onda`): 10% → 50% → 100% | crescente | ligado | 48 h por onda com os gates da §8 |
| **W4** | 100% core; espelho ligado por 7-14 dias e depois desligado; stores retidas | 100% | desligado ao fim | período de retenção definido pelo coordenador (sugestão: 30-90 dias) |
| **W5** | Remover handlers/scripts legados, arquivar stores, atualizar vault | 100% | n/a | nenhum `GetDataStore` fora do `DataService` (gate DATA-01) |

Janela de convivência padrão: W2-W4, tipicamente 3-6 semanas. O ponto de não retorno é o **início de W5** (fim do espelho); depois dele, rollback passa a ser restauração de backup (R3), com perda do progresso pós-corte.

## 6. Compatibilidade com os dados antigos

| Caso real | Comportamento do import | Regra |
|---|---|---|
| `PlayerData` sem `version` (pré-correções) | `{Dinheiro=n}` → `wallet.amount = n` | aceitar |
| `PlayerData` com `__sessionLock` | lock descartado no bundle | nunca importar lock |
| `Dinheiro` string (`"100"`), `NaN`, infinito, negativo, > Int32 | normaliza/clampa e **registra warning** | nunca descartar em silêncio |
| `PlayerData` não-tabela (ex.: número) | import recusado; jogador fica em `Legacy`; log `IMPORT_READ_FAILED` | nunca sobrescrever valor inesperado |
| Chave numérica e string coexistindo com valores diferentes | lê as duas formas; **numérica é autoritativa** (é a que a `Economia` usa); a outra vai para `warnings` | não mesclar saldos |
| `CodigosUsados_v1` com valores não-boolean | truthy → `true` | normalizar |
| Código com chave > 64 chars | mantém com warning (histórico não deve ser perdido) | não apagar histórico |
| `AutoEquip_v2` com itens inválidos para o time | **mantém**; a validação é no uso, não no import | não perder escolha |
| `AutoEquip_v2` > 9 itens | corta em 9 com warning | limite do sistema |
| `PrisaoEB_v1` `tempo` negativo ou enorme | clampa em `[0, MAX_PENA]` com warning | regra de negócio no consumidor |
| Chave ausente em qualquer store | default do namespace | ausente ≠ falha (só é ausência se a leitura teve sucesso) |
| Jogador novo (nenhum dado legado) | nenhum bundle; perfil novo | não logar como falha |

## 7. Estratégia de rollback

| Nível | Gatilho | Ação | Perda máxima |
|---|---|---|---|
| **R0 - por jogador** | erro de import/validação de um usuário | modo `Legacy` para ele (shims ligados); tentar de novo no próximo join | nenhuma |
| **R1 - por onda** | incidente sistêmico em W2/W3 | desliga o rollout (`Config.Migration.Rollout = false`); novos joins vão para `Legacy` | saves core desde o último espelho (mitigado: espelho a cada save) |
| **R2 - rollback total** | incidente grave | republicar a versão anterior dos scripts (ação do dono, não da equipe); stores legados já têm o espelho | progresso desde o último espelho |
| **R3 - restauração de store** | corrupção/perda | versionamento nativo do DataStore (`ListVersionsAsync`/`GetVersionAsync`) + backup do W0 | desde o versionamento/backup |

Política de **re-import após rollback** (o ponto mais delicado):

- Depois de um rollback, o legado volta a ser autoritativo e avança. O `profile_v2` fica congelado (o `prepareProfile` não roda `migrate` de novo em perfil com `namespaces`).
- Re-cutover exige um **Reconcile**: lê legado + `profile_v2`, aplica a política por namespace, grava `profile_v2` com backup do anterior no log:
  - `wallet`: legado vence (o espelho o manteve atualizado até o rollback);
  - `codes`: **união** (monotônico - nunca permitir resgate repetido);
  - `autoEquip`/`prison`: legado vence (último valor).
- Reconcile é uma ferramenta de admin auditada (`AuditService`), nunca automática.

Regras que tornam o rollback confiável:

1. O espelho grava **a cada save** do perfil (save final e autosave), não só no fim da sessão.
2. O espelho nunca escreve `__sessionLock`; o legado reivindica o lock ao carregar.
3. Rollback só é suportado enquanto o espelho está ligado (W2-W4). Em W5 em diante, só R3.
4. Servidores com código antigo não podem rodar durante a migração (risco R-03): republicar o shim antes, drenar, só então habilitar o import.

## 8. Validação e reconciliação

### 8.1 Validação por jogador (online)

- Após o load, comparar `DataService:Get(player, "wallet").amount` com o valor legado lido no import; divergência > 0 → `MIGRATE_FAILED` + modo legado + alerta.
- Mesma comparação para contagem de códigos, itens e pena restante.
- Eventos `Data.LoadFailed`, `Data.SaveFailed`, `Data.Conflict`, `LOCKED`, `SESSION_REPLACED` durante W2/W3 são alerta imediato (não ruído).

### 8.2 Reconciliação por agregado (offline, diária)

| Métrica | Antes (legado) | Depois (core) | Tolerância |
|---|---|---|---|
| Soma dos saldos da coorte | soma `PlayerData.Dinheiro` | soma `wallet.amount` | exata para a coorte migrada |
| Códigos usados (contagem) | soma de chaves | soma de `used` | exata (união nunca perde) |
| Itens autoEquip (contagem) | soma de itens | soma de `items` | exata |
| Presos com pena pendente | chaves com `tempo > 0` | `remaining > 0` | ± 1 sessão (jogadores saindo/entrando) |
| Jogadores com perfil | n/a | contagem `profile_v2` | ≥ coorte |

Ferramenta: leitura online via `DataService`; offline via Open Cloud **somente leitura** (credencial separada, nunca no repositório).

### 8.3 Gates para avançar de onda

- 0 perda de dados detectada na reconciliação;
- 0 jogadores em `MIGRATE_FAILED` sem tratamento;
- `IMPORT_READ_FAILED` < 0,5% das sessões (falha de rede é esperada, mas não pode ser rotina);
- nenhum `LOCKED`/`SESSION_REPLACED` correlacionado a kick;
- latência de join com import < 2 s p95.

## 9. Testar a migração sem tocar dados reais

| Camada | O que testa | Infra |
|---|---|---|
| 1. Lune puro | `migrate` de cada namespace: total, idempotente, preserva dados, normaliza casos-limite; propriedades geradas (random) | `tests/harness.luau`, sem Roblox |
| 2. Fake DataStore + `DataService` real | bundle → load → namespaces; falha injetada não grava; lock; fila; dois servidores | `tests/fakes.luau` (já tem `store.failNext`, `onUpdate`) |
| 3. Corpus congelado | fixtures anonimizadas dos formatos v0/v1 (sem PII, UserId hasheado) | `tests/fixtures/migration/` |
| 4. Universo de teste | cópia de 50-200 contas de teste para uma experiência de staging (via Open Cloud: lê produção, grava staging); playtest com deploy candidato | experiência separada - DataStore é por universo, nunca encosta na produção |
| 5. Dry-run em produção | W1 sombra: lê produção, não escreve | flag `DRY_RUN` |
| 6. Caos | falha de leitura/escrita, saída no meio do import, `BindToClose`, rejoin, dois servidores, lock órfão | injeção nos fakes + playtest |
| 7. Ensaio de rollback | executar R2 inteiro no staging e medir perda | runbook da §7 |

### 9.1 Critérios de aceite

| ID | Critério | Tipo |
|---|---|---|
| MIG-01 | `migrate` é total e idempotente para todo fixture do corpus (2ª execução = mesma saída) | unitário |
| MIG-02 | Falha de leitura de qualquer fonte → nenhum bundle é gravado e o store permanece intacto | unitário |
| MIG-03 | Fixture `{Dinheiro=100}` → `wallet.amount = 100` (compatível com DATA-04) | unitário |
| MIG-04 | Bundle composto → os 4 namespaces com os valores exatos | unitário |
| MIG-05 | Conjunto de códigos preservado; re-import faz união, nunca remove código usado | unitário |
| MIG-06 | `autoEquip` filtrado/limitado a 9 e `prison` clampado com relatório | unitário |
| MIG-07 | Dois servidores, mesma conta: o segundo recebe `LOCKED` e nada é perdido | fake |
| MIG-08 | Crash entre staging e load não deixa `namespaces` parcial | fake |
| MIG-09 | 100 jogadores copiados no universo de teste: 0 divergência após load | integração |
| MIG-10 | Coorte piloto: soma dos saldos e códigos antes = depois; ninguém expulso | integração |
| MIG-11 | Ensaio de rollback: legado carrega o espelho; re-cutover com reconciliação não perde códigos nem saldo | integração |
| MIG-12 | Injeção de falha no lote: status `IMPORT_READ_FAILED`, jogador em modo legado, nenhum perfil vazio gravado | caos |
| MIG-13 | Nenhum `GetDataStore` fora do `DataService` (o importer usa `OpenGlobalStore`) | estático |
| MIG-14 | MemoryStore permanece no `PrivateServerService`; nenhuma referência a ele no `DataService` | estático |

DATA-04, DATA-07 e DATA-08 do contrato continuam valendo e são reexecutados no staging.

## 10. Riscos

| # | Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|---|
| R-01 | Falha de leitura no import virar default gravado por cima | Média | **Crítico** | só monta bundle com as 4 leituras OK; fallback legado; MIG-02/MIG-12 |
| R-02 | Chave numérica x string do `PlayerData` separar os dados | Média | Alto | provar a coerção no W0; ler as duas formas; numérica é autoritativa |
| R-03 | Servidores com código antigo escrevendo durante a migração | Média | Alto | publicar o shim primeiro, drenar servidores, só então habilitar o import |
| R-04 | Throttle/orçamento de requisições no volume total | Alta | Alto | lotes com orçamento, backoff, horário de baixa, concorrência limitada; Open Cloud tem orçamento próprio |
| R-05 | Perfil criado com defaults antes do import existir (corrida de rollout) | Baixa | **Crítico** | guard `RequireLegacyImport`: perfil sem registro no log + legado com dados → Reconcile antes de jogar; habilitar import no mesmo deploy do `DataService` |
| R-06 | Lock órfão de 300 s expulsando jogador | Média | Médio | mensagem clara, retry, monitorar `LOCKED`; documentar TTL |
| R-07 | Divergência entre espelho e core na convivência | Baixa | Alto | espelho unidirecional; escritores legados desligados; reconciliação diária |
| R-08 | Rollback após import perder progresso pós-corte | Média | Alto | espelho a cada save; janela curta; política de re-import da §7 |
| R-09 | `migrate` não é validado pelo `prepareProfile` (gap do `DataService`) | Média | Médio | `migrate` autovalidante + testes de propriedade; pedir à Equipe 1 validação pós-migrate |
| R-10 | MemoryStore migrado por engano (violação do contrato) | Baixa | Baixo | decisão explícita §3.5; MIG-14 |
| R-11 | Dados malformados (string em `Dinheiro`, NaN, > Int32) | Média | Médio | normalização + clamp + relatório; nunca descartar em silêncio |
| R-12 | Valor > 4 MB (códigos crescendo sem limite) | Baixa | Alto | limite e alerta no `codes`; códigos são strings curtas |
| R-13 | Shutdown/teleporte no meio do import | Média | Médio | import atômico no `UpdateAsync`; idempotência; teste com `BindToClose` |
| R-14 | PII vazando nos fixtures/relatórios | Baixa | Alto | anonimização, UserId hasheado, sem nomes no log |

## 11. Checklist

### W0 - Preparação
- [ ] Censo das 5 stores com `ListKeysAsync` (contagem de chaves, amostras de formato, anomalias)
- [ ] Prova da coerção de chave do `PlayerData` (número → string) em store de teste
- [ ] Backup completo dos stores legados antes de qualquer escrita
- [ ] Corpus de fixtures anonimizadas montado
- [ ] `MAX_PENA` e política de retenção aprovadas

### W1 - Sombra
- [ ] Namespaces `wallet`, `codes`, `autoEquip`, `prison` registrados no `DataService`
- [ ] `LegacyImporter` com `DRY_RUN` e relatório comparativo
- [ ] Testes Lune das camadas 1-3 verdes
- [ ] 48 h de sombra com divergência < 0,1%

### W2 - Piloto
- [ ] Extensão `LoadProfile(options.legacy)` aprovada e implementada pela Equipe 1
- [ ] Shims legados com write-off por jogador implementados e testados
- [ ] Espelho de rollback ligado
- [ ] Universo de teste migrado e playtest sem divergência (MIG-09)
- [ ] Ensaio de rollback aprovado (MIG-11)

### W3 - Ondas
- [ ] Onda 10% com gates da §8.3
- [ ] Onda 50% com gates da §8.3
- [ ] Onda 100% com gates da §8.3
- [ ] Nenhum jogador em `MIGRATE_FAILED` sem tratamento

### W4 - Estabilização
- [ ] 7-14 dias em 100% core sem incidente
- [ ] Espelho desligado após aprovação
- [ ] Stores legadas retidas pelo período aprovado

### W5 - Aposentadoria
- [ ] Scripts legados removidos (`Economia`, persistência de `CodigosService`, `ArmarioService`, `PrisaoServer`)
- [ ] Gate estático DATA-01/MIG-13 verde
- [ ] Vault atualizado ([[DataStores]], [[Salvamento e Carregamento]], este documento)

## 12. Decisões que precisam de aprovação

| # | Decisão | Quem aprova |
|---|---|---|
| 1 | MemoryStore `PrivateServerCodes_v1` não migra (§3.5) | Coordenador + dono do sistema de servidor privado |
| 2 | Extensão `LoadProfile(player, options.legacy)` no `DataService` | Equipe 1 (Gabriel Nunes) |
| 3 | Período de retenção dos stores legados após W5 | Coordenador |
| 4 | Política de re-import pós-rollback (§7) | Equipe 3 + Equipe 12 |
| 5 | `MAX_PENA` e demais limites de normalização | Equipe 5 (Sofia Ramalho) |
| 6 | Quem executa a cópia de produção para o universo de teste (Open Cloud) | Coordenador |

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[07 - Integracao do EB Core]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[09 - Dados - Débora Lima]] · [[Home]]
