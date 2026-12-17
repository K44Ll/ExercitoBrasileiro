# EB-Core - lote de Miguel Farias (Equipe 1)

Implementacao em STAGING de 4 servicos do EB Core, conforme
`vault/14 - EB Evolution/01 - EB Core - Contratos.md` (§7.5 a §7.8):

| Servico | Contrato | Arquivo |
|---|---|---|
| `EventService` | §7.8 | `src/EventService.lua` |
| `InterfaceService` | §7.5 | `src/InterfaceService.lua` |
| `NotificationService` | §7.6 | `src/NotificationService.lua` |
| `AuditService` | §7.7 | `src/AuditService.lua` |

Nada foi integrado no Studio e nada do jogo foi alterado: os modulos sao puros
(sem servicos do Roblox) e recebem tudo por injecao, como o anti-cheat ja faz.

## Como rodar os testes

```powershell
cd game-source\EB-Core
C:\Users\Dell\.local\bin\lune.exe run tests\eventservice_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\interfaceservice_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\notificationservice_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\auditservice_test.luau
```

`tests/testkit_farias.luau` e o kit de testes deste lote (harness + jogador
falso). O `tests/harness.luau` da pasta e compartilhado com outros agentes e
pode mudar; os testes deste lote nao dependem dele.

## API implementada

### EventService (`EventService.new(options?)`)

Catalogo tipado servidor->servidor com `Define`, `Emit`, `On`, `Once`, `Wait`,
`GetCatalog`, `SetErrorHandler`, `Start`, `Stop`, `Reset`.

- Handler roda isolado (`xpcall`): erro de um nao impede os outros.
- `strictYields = true` (testes) descarta handler que tenta yield.
- `Define` apos `Start` -> `(false, "ALREADY_STARTED")`; duplicado -> `DUPLICATE`.
- `Emit` de evento desconhecido/payload invalido -> `false` (nunca lanca).
- `options.sleep` permite injetar `task.wait` no `Wait` (em Lune: `@lune/task`).

### InterfaceService (`InterfaceService.new(deps)`)

Catalogo de telas e HUDs com `RegisterScreen`, `RegisterHud`, `Open`, `Update`,
`Close`, `CloseAll`, `IsOpen`, `GetOpen`, `OnAction`, `DispatchAction`,
`SetHudState`, `Release`, `Start`, `Stop`, `Reset`.

- Dependencias injetadas: `permissions` (`:Has(player, permission)`),
  `events` (`:Emit(name, payload)`), `transport` (`:SendCommand(player, command)`),
  `playerGuard`, `clock`, `defaultRate`.
- Sem transporte real: envia `{ kind = "open"|"update"|"close"|"hud", screenId, payload }`.
- Payload: primitivos, tabelas com profundidade <= 2, <= 16 chaves, string <= 256,
  numero finito, tamanho <= `maxPayloadBytes` (padrao 1024).
- Rate limit por token bucket (tela e acao tem baldes separados).
- `DispatchAction` e a entrada do `UIAction`: revalida permissao, tela aberta,
  handler e payload antes de chamar o handler.
- Permissao ausente -> `DENIED` (fail closed quando nao ha PermissionService).

### NotificationService (`NotificationService.new(deps)`)

`RegisterTemplate`, `Notify`, `NotifyAll`, `GetInbox`, `MarkRead`, `Dismiss`,
`Track`, `Release`, `Start`, `Stop`, `Reset`.

- Dependencias injetadas: `interface` (InterfaceService), `data` (DataService),
  `events`, `playerGuard`, `clock`, `rateLimit`, `inboxCap`, ids de tela/HUD.
- Texto sempre do servidor: template registrado ou titulo/corpo da chamada;
  controles removidos e tamanho cortado. Nao existe caminho para texto do cliente.
- Dedupe por `tag` em 5 s (substitui a entrada, nao empilha).
- Limite 20/min: excedente vira 1 resumo a cada 30 s; senao `RATE_LIMITED`.
- Inbox no namespace `notifications` via `DataService:Get/Update` (cap 50).
  `channel = "inbox"|"both"` com perfil nao carregado -> `NOT_LOADED`.
- Falha de entrega nao gera erro para o chamador; emite `Notification.Failed`.

### AuditService (`AuditService.new(deps)`)

`Record`, `RecordAdmin`, `RecordEconomy`, `RecordPermission`, `RecordData`,
`Query`, `Flush`, `PurgeExpired`, `EraseUser`, `Stats`, `PeekBuffer`,
`Start`, `Stop`, `Reset`.

- **Unica instancia de `ACAuditLog`**: o modulo `ACAuditLog` (e o codec
  `ACEvidence`) e injetado no construtor; o servico chama `ACAuditLog.New(...)`
  uma vez e nunca duplica o modulo.
- `store` e o `DataService.OpenGlobalStore("EBAudit_v1", "AuditService")`.
- `Record` nao cede thread; valida o spec, sanitiza o detalhe pelo codec e
  entrega a evidencia ao engine (categorias mapeadas para o ACEvidence:
  Permission->Admin, Data->DataStore, Interface->Remote, Security->World).
- Buffer cheio: o engine descarta o mais antigo e o contador fica em
  `Stats().descartados`; `rejectWhenFull = true` retorna `BUFFER_FULL`.
- `Query(filter, limit)` exige `filter.requester` com `audit.read`; negado vira
  registro `audit.query.denied`. Percorre as partes persistidas do store.
- `EraseUser(userId, actor?)` exige `data.erase` quando ha ator e delega ao
  engine (que redige o indice e preserva o veredito agregado).

## Revisao pos code review (17/12)

Correcoes aplicadas no lote (review [[10 - Review do EB Core]]):

| Finding | Servico | Correcao |
|---|---|---|
| PR-06 | AuditService | `EraseUser` nega por padrao sem ator; ator de sistema so com `allowSystemErase = true`; negacao registrada |
| PR-07 | AuditService | `store` do DataService (Get/Set/Update/Remove) adaptado UMA vez para a interface Store do ACAuditLog; `Query` le pelo mesmo caminho adaptado |
| PR-10 | EventService | Guarda de yield ligada por padrao (`strictYields = false` e excecao); custo caiu para 1 corrotina por disparo |
| PR-15 | NotificationService | Inbox carrega quando o perfil fica disponivel, funde, aplica cap 50; `Release` grava com `flush = true`; falhas de persistencia logadas |
| PR-16 | NotificationService | `NotifyAll` usa `getPlayers` injetado e cria estado sob demanda |
| PR-17 | InterfaceService | `singleton = false` empilha instancias; `HandleDeath`/`HandleTeamChange`; `DispatchAction` valida `payloadSchema`; rate de HUD |
| PR-22 | todos | `pcall` mudo trocado por log `[Servico]` + evento onde aplicavel |
| PR-24 | EventService | `getfenv(0)`/busy-wait removidos; `Wait` exige `Options.sleep` injetado |
| PR-25 | EventService | Payload entregue como copia congelada em profundidade; `Define` sempre retorna `(ok, codigo)`; `Reset` marcado como apenas testes |
| PR-32 | testes | EVT-H com aquecimento, melhor de 5 e tolerancia documentada |
| QUAL-05 | AuditService | `Record` e atalhos retornam so o id (`string?`); falha emite `Audit.Rejected` e conta em `Stats().rejected` |

PR-18 (consolidar validadores em `Types`) e um refactor transversal de varios
servicos: fica para o dono do `Types`/Bootstrap, porque exige um padrao de
`require` comum a todo o EB Core. Os modulos deste lote continuam
autossuficientes, como o restante do staging.

## Notas de integracao

- Todos os modulos sao `--!strict`, sem `wait`/`spawn`/`:connect` legados,
  sem `GetDataStore` direto e sem copia de modulo do anti-cheat.
- No jogo, o Bootstrap injeta as dependencias reais; os remotes do EB Core
  (`UICommand`, `UIAction`, `PermissionSnapshot`) devem ser criados via
  `ACRuntime` e o transporte do `InterfaceService` e o adaptador desse remote.
- Os codigos de erro estao expostos em `Servico.ErrorCodes`; espelham o
  `ReplicatedStorage.EBCore.Types.ErrorCodes` do contrato para nao depender de
  require entre modulos no staging (Lune usa require por string, Roblox por
  instancia).
