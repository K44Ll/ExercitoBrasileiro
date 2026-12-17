# DataService e EconomyService - estado da implementacao

> Staging: `game-source/EB-Core/` (integracao no Studio em modo observacao).
> Contrato: `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.3 e §7.4.
> Reviews: `vault/14 - EB Evolution/10 - Review do EB Core.md` (PR-01..05, PR-08,
> PR-12, PR-18, PR-20 e N-01).
> Autora desta entrega: Renata Prado (Equipe 1 - Arquitetura e EB Core).

## Arquivos

| Arquivo | Papel |
|---|---|
| `src/DataService.lua` | persistencia por jogador + stores globais |
| `src/EconomyService.lua` | autoridade do saldo, ledger e recibos |
| `src/Types.lua` | codigos de erro e helpers compartilhados (PR-18) |
| `tests/harness.luau` | harness minimo PASS/FAIL |
| `tests/fakes.luau` | DataStore, DataService, Identity, Permission, espelho, journal e relogios falsos |
| `tests/DataService_test.luau` | 28 testes |
| `tests/EconomyService_test.luau` | 20 testes |

Os servicos importam `Types` de forma dual: no Roblox via `script.Parent.Types`
e no Lune via caminho relativo. Assim continuam puros e testaveis sem sandbox.

## Correcoes dos reviews

| ID | Correcao |
|---|---|
| **PR-01** | Session lock em tempo de parede (`WallClock`, padrao `os.time`, injetavel). `Clock` fica so para timeout/backoff locais. Skew > 60 s e anomalia; lock antigo (os.clock) expira em vez de prender. |
| **PR-02** | `_persist` propaga falha; `Credit`/`Debit` revertem e devolvem erro. Removida a narrativa de buffer inexistente. |
| **PR-03** | `Transfer` com journal duravel (`EBEconomyTx_v1`), recibos `opId`/`opId:in` e `ReconcileTransfers` idempotente (inclusive apos recarga). Retry com o mesmo `opId` devolve `(true, "RECONCILED", recibo)`. |
| **PR-04** | `Release` cede thread: save final, remove o lock, limpa memoria; com save em voo retorna `(true, "PENDING")` e a drenagem conclui. Guarda por objeto `Player` no rejoin. |
| **PR-05** | `GenerateId` unico obrigatorio; `Start` recusa sem ele. |
| **PR-11** | `Update` reverte o namespace em qualquer falha de save. |
| **PR-08** | `MULTIPLIABLE` vazia (decisao do dono, Q7). |
| **PR-12** | Timeout aplicado de verdade (`Save`, `FlushAll`, `LoadProfile`, `AwaitProfile`) com deadline no retry/backoff. Enfileirado deixa de ser sucesso: `(false, "QUEUED")`, com o resultado final nos eventos `Data.Saved`/`Data.SaveFailed`. |
| **PR-18** | `Types` ganhou `isInteger`, `deepCopy`, `deepFreeze`, `freezeCopy` e os codigos de erro dos servicos; `DataService`/`EconomyService` passaram a importar em vez de duplicar. O restante (EventService etc.) e dos donos desses modulos. |
| **PR-20** | Valor persistido nao-tabela ou namespace invalido aborta o load com `SCHEMA_UNSUPPORTED` (nunca grava default por cima). `validate` roda no load; dado invalido e rejeitado. |
| **N-01** | `_finalizeRelease` so limpa o estado se `self._sessions[userId] == session` (identidade de sessao), na drenagem e nos caminhos diretos. Teste reproduz Release `PENDING` + rejoin antes da drenagem. |

## Findings de outros donos (nao sao deste escopo)

- **PR-09** (`RankApiClient` + `IdentityService`): orcamento HTTP de identidade.
- **PR-13** (`PermissionService`/`InterfaceService`/`Types` em `ReplicatedStorage`).
- **PR-14** (`Policy`): divergencias da matriz de autorizacao.
- **PR-19** (`EBCoreBootstrap`/`Config`): bootstrap real, grafo topologico, ponte.
- **N-02** (`EventService`): performance do `Emit`.
- **N-03/N-04** (`NotificationService`), **N-05** (`EconomyService`, Baixa - journal
  sem TTL: registrada para o proximo ciclo), **N-06** (`AuditService`).

## API implementada - DataService

Protocolo: `DataService.new(deps)` -> `Start()` -> `Stop()`; `Reset()` apenas em
testes. `Start` retorna `(boolean, string?)` e exige `GenerateId`.

| Metodo | Retorno | Cede |
|---|---|---|
| `RegisterNamespace(name, spec)` | `(boolean, string?)` | nao |
| `LoadProfile(player, deadline?)` (ciclo de vida) | `(boolean, string?)` | ⏳ |
| `AwaitProfile(player, timeout?)` | `Profile?` | ⏳ |
| `GetProfile(player)` | `Profile?` | nao |
| `IsLoaded(player)` | `boolean` | nao |
| `Get(player, namespace)` | `any?` (copia congelada) | nao |
| `Update(player, namespace, transform, options?)` | `(boolean, any?)` | ⏳ |
| `Set(player, namespace, value)` | `(boolean, string?)` | ⏳ |
| `Save(player, timeout?)` | `(boolean, string?)` | ⏳ |
| `Flush(player, timeout?)` | `(boolean, string?)` | ⏳ |
| `FlushAll(timeout?)` | `(number, number)` | ⏳ |
| `OpenGlobalStore(name, owner, options?)` | `Store?` | nao |
| `GetSession(player)` | `{ sessionId, startedAt, key }?` | nao |
| `RefreshLock(player)` | `boolean` (renova o lease) | ⏳ |
| `Release(player)` | `(boolean, string?)` | ⏳ |
| `ReleaseAll()` | `(number, number)` = liberadas, falhas | ⏳ |

Dependencias injetadas: `Events`, `Stores`, `Clock` (local), `WallClock`
(parede, so lock), `Sleep`, `IsPlayer`, `GenerateId` (obrigatorio).

### Lease do session lock

O lock e um lease de `LOCK_TTL = 45 s` renovado a cada `LOCK_REFRESH = 15 s`:
`RefreshLock(player)` (ou qualquer save) renova; um servidor morto sem
`Release` perde o lock em ate 45 s e um rejoin assume sozinho (validacao de
`sessionId`/`jobId` dentro do `UpdateAsync`). O driver DEVE chamar `RefreshLock`
a cada 15 s por jogador e `Release`/`ReleaseAll` no `PlayerRemoving`/`BindToClose`.
O contrato em `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.3 ainda
cita 300 s e deve ser atualizado pelo dono.

## API implementada - EconomyService

`EconomyService.new(deps)`, com `Data`, `Identity`, `Permission`, `Events`,
`Clock`, `Mirror`, `Journal`, `GenerateId`, `Config`.

| Metodo | Retorno |
|---|---|
| `AwaitWallet(player, timeout?)` | `Wallet?` (⏳) |
| `GetBalance(player)` | `number?` |
| `Credit` / `Debit` / `Purchase` | `(boolean, string?, Receipt?)` |
| `Transfer(from, to, amount, source, options?)` | `(boolean, string?, Receipt?)` |
| `Grant(player, amount, source, actor)` | `(boolean, string?, Receipt?)` |
| `ReconcileTransfers(userId?)` | `(number, number)` |
| `GetHistory(player, limit?)` | `{ Receipt }` |
| `OnChanged(player, handler)` | `Connection?` |
| `VerifyMirror(player)` | `(boolean, string?)` |
| `Release(player)` | `()` |

## Testes

```
C:\Users\Dell\.local\bin\lune.exe run tests/DataService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests/EconomyService_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2):

| Suite | Resultado |
|---|---|
| `DataService_test.luau` | **28 pass, 0 fail** |
| `EconomyService_test.luau` | **20 pass, 0 fail** |
| Todas as 13 suites do staging | **192 pass, 0 fail** |

Novos testes: N-01 (rejoin durante drenagem), PR-12 (timeout do Save e do
AwaitProfile, fila `QUEUED`), PR-20 (valor corrompido e `validate` no load).

## Proximos passos de integracao

- Bootstrap real: registrar `wallet`, injetar dependencias e dirigir
  `ReleaseAll`/`FlushAll` no `BindToClose` (PR-19, de outro dono).
- Importacao unica dos stores legados (`codes`, `autoEquip`, `prison`).
- Ponte `AntiCheatBridge` consumindo `Economy.IllegalWrite` / `Data.Conflict`.
- Playtest no Studio para DATA-05, DATA-06 e ECO-07.
