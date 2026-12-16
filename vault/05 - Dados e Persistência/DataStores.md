---
tags: [dados, datastore, persistência, riscos]
status: analisado
---

# DataStores

## Identificação
- **Objetivo:** inventariar todas as chaves de persistência do jogo, seus escopos, estruturas de dados, escritores/leitores e riscos de perda ou duplicação de dados.
- **Como foi levantado:** `script_grep` por `DataStore`, `GetDataStore`, `GetAsync`, `SetAsync`, `UpdateAsync`, `ProfileStore`, `MemoryStore`, `MessagingService`, `OrderedDataStore`, seguido de leitura integral ou direcionada de cada script que usa persistência.
- **Localização (instâncias):** `ServerScriptService.Economia`, `ServerScriptService.CodigosService`, `ServerScriptService.ArmarioService`, `ServerScriptService.PrisaoServer`, `ServerScriptService.services.MoneyService`, `ServerScriptService.PrivateServerService`, `Workspace.HD Admin`.

## Inventário de DataStores

Todas as stores abaixo usam o **escopo padrão** (`global`) - nenhuma chamada a `GetDataStore(nome, escopo)` foi encontrada - e **nenhuma** usa `UpdateAsync`, `ProfileStore`, `OrderedDataStore` ou `MessagingService` (grep sem resultados).

| # | DataStore | Chave | Valor salvo | Escritores | Leitores |
|---|---|---|---|---|---|
| 1 | `PlayerData` | `plr.UserId` (**número**) | `{Dinheiro: number}` | `Economia` (leave/BindToClose) | `Economia` (join) |
| 1b | `PlayerData` | `tostring(uid)` (**string**) | `{Dinheiro: number}` | `CodigosService` (após resgate) | - |
| 1c | `PlayerData` | - | - | `MoneyService` **apenas declara** a store (nunca lê/escreve) | - |
| 2 | `CodigosUsados_v1` | `tostring(uid)` | `{ [CODIGO] = true }` | `CodigosService` (leave, BindToClose, após resgate) | `CodigosService` (join) |
| 3 | `AutoEquip_v2` | `tostring(uid)` | array de nomes de acessórios (máx. 9) | `ArmarioService` (leave, BindToClose) | `ArmarioService` (PlayerAdded) |
| 4 | `PrisaoEB_v1` | `tostring(uid)` | `{tempo: number}` (segundos restantes de pena) | `PrisaoServer` (a cada 10 s preso, ao sair, ao ser solto via `RemoveAsync`) | `PrisaoServer` (join) |
| 5 | DataStores internos do HD Admin | desconhecido | dados de jogador (ranks, settings) e de sistema (banland) | HD Admin (pacote externo) | HD Admin |
| 6 | MemoryStore `PrivateServerCodes_v1` | shortCode (8 chars) | accessCode | `PrivateServerService` | `PrivateServerService` |

Observações:
- A store `PlayerData` é compartilhada por **três** scripts (um deles morto), com duas grafias de chave diferentes (`UserId` numérico vs `tostring`). A API de DataStore tipa a chave como string; **não foi possível verificar nesta sessão somente-leitura** se o motor converte o número para string (caso em que ambos compartilham a mesma chave) ou não (caso em que são chaves distintas). De qualquer forma é inconsistência.
- `HD Admin` mantém DataStores próprios: `Workspace.HD Admin.Settings` traz `PlayerDataStoreVersion = "V1.0"` e `SystemDataStoreVersion = "V1.0"`, mas o código real vem de `require(3239236979)` (asset externo), então nomes de store, chaves e schema são **Desconhecido**.
- `PrivateServerService` **não usa DataStore**: usa `MemoryStoreService:GetHashMap("PrivateServerCodes_v1")` com expiração de 48 h; em Studio (ou se o MemoryStore falhar) cai para uma tabela local em memória (`localCodeStore`), que não persiste entre servidores.
- Banimentos nativos de `Players:BanAsync` (AdminService) são persistidos pela Roblox fora do DataStoreService.
- Não há DataStore para bans do CDA (`plr.Banned` nem existe), nem para `VIP`/`2xMoney`/`Radio` (recalculados da posse da gamepass a cada join).

## Estruturas de dados

```mermaid
flowchart LR
  subgraph PlayerData[DataStore "PlayerData" - escopo global]
    A["chave UserId (número)<br/>{Dinheiro = n}"]
    B["chave tostring(uid) (string)<br/>{Dinheiro = n}"]
    C["MoneyService: store declarada e nunca usada"]
  end
  E[Economia] -->|SetAsync no leave| A
  E -->|GetAsync no join| A
  CS[CodigosService] -->|SetAsync após resgate| B
  CS -->|GetAsync no join| D[CodigosUsados_v1]
  AS[ArmarioService] --> F[AutoEquip_v2]
  PS[PrisaoServer] --> G[PrisaoEB_v1]

  HD[HD Admin externo] --> H[(DataStores próprios<br/>nomes desconhecidos)]
  PSS[PrivateServerService] --> M[(MemoryStore<br/>PrivateServerCodes_v1)]
```

### 1. `PlayerData`
- Schema efetivo: `{ Dinheiro = <number inteiro> }`. Não há versão de schema, campos extras ou migração.
- `Economia`: `GetAsync(plr.UserId)` no join; falha → kick. `SetAsync(plr.UserId, {Dinheiro = ...})` no leave e no BindToClose.
- `CodigosService`: `GetAsync`? **Não** - só escreve `{Dinheiro = ...}` após resgate (usa a mesma store para "salvar imediatamente").
- `MoneyService`: `local store = ds:GetDataStore("PlayerData")` na linha 3, sem nenhum outro uso.
- Riscos específicos:
  - **Três escritores conceituais, dois reais, sem coordenação** → *lost update*: o `SetAsync` do resgate (assíncrono, sujeito a throttle) pode chegar depois do `SetAsync` do leave e sobrescrever um saldo mais novo com um mais antigo (rollback de gastos = duplicação aparente).
  - Chaves com tipos diferentes (acima).
  - Kick no join protege contra carregar vazio, mas não contra sobrescrita por outro servidor.

### 2. `CodigosUsados_v1`
- Schema: dicionário `CODIGO = true`.
- Ciclo: `GetAsync` no join → cache em memória → `SetAsync` no leave, no BindToClose e após cada resgate.
- **Falha de leitura é tratada como "nenhum código usado"** (`cache[uid] = {}`) e esse vazio é gravado depois → apaga o histórico e libera todos os códigos de novo (duplicação de recompensas).

### 3. `AutoEquip_v2`
- Schema: array de strings (nomes de acessórios válidos para o time do jogador, máx. 9).
- `readSaved` faz `GetAsync` uma vez por sessão e guarda em `sessionData`; falha → `{}` cacheado → no leave grava `{}` por cima do que existia. `writeSaved` só atualiza o cache; gravação real apenas no leave/BindToClose.
- Keys são `tostring(UserId)`.

### 4. `PrisaoEB_v1`
- Schema: `{ tempo = <segundos restantes> }`; `RemoveAsync` ao terminar a pena.
- É o único sistema com **autosave periódico** (a cada 10 s enquanto preso) - porém cada `SetAsync` roda em `task.spawn` sem espera nem retry; vários presos = várias escritas concorrentes consumindo o orçamento de requisições.
- No join, se houver pendência, aplica pena fixa de 5 minutos por "fuga" em vez do tempo restante.

### 5. HD Admin
- Desconhecido em detalhes (código externo). Settings versiona os dados (`V1.0`); trocar a versão "reseta todos os dados" segundo o próprio comentário.
- É o único sistema de persistência de ranks/banland administrativo.

### 6. MemoryStore `PrivateServerCodes_v1`
- Não é DataStore; expira em 48 h (`Config.CodeExpiry`). Em Studio o sistema usa tabela local - códigos não cruzam servidores em testes.

## Riscos consolidados (por gravidade)

| # | Risco | Evidência | Gravidade |
|---|---|---|---|
| 1 | Sem `UpdateAsync`/session-lock: escritas "cegas" por `SetAsync` → perda de dados e duplicação entre servidores/escritores | grep `UpdateAsync` = nenhum; `PlayerData` escrita por 2 scripts | **Crítico** |
| 2 | Falhas de DataStore engolidas por `pcall` sem retry/backoff → perda silenciosa | `Economia`, `CodigosService`, `ArmarioService`, `PrisaoServer` | **Crítico** |
| 3 | Falha de leitura vira estado vazio e é regravada por cima | `CodigosService` (`cache[uid] = {}`), `ArmarioService` (`sessionData = {}`) | **Crítico** |
| 4 | Janela de duplicação de código: recompensa antes de marcar usado | `CodigosService` (money → SetAsync) | **Alto** |
| 5 | `BindToClose` da Economia espera só 1 s; `PrisaoServer` não tem BindToClose | `task.wait(1)`; prisão só salva no PlayerRemoving/10 s | **Alto** |
| 6 | Sem autosave (exceto prisão) → crash do servidor descarta tudo desde o join | sem loops de save nos demais | **Alto** |
| 7 | Chave `UserId` numérica vs `tostring(uid)` na mesma store | `Economia` x `CodigosService` | **Alto** (se não houver coerção, são registros distintos) |
| 8 | `DEVTEST` = 1e9 + `IntValue` (Int32, máx. 2 147 483 647) | `CodigosModule` | **Alto** |
| 9 | Teleporte do `SoftShutdown` dispara `PlayerRemoving` e o novo servidor pode carregar antes do `SetAsync` terminar | `SoftShutdown` + `Economia` | **Alto** |
| 10 | Sem versionamento/migração de schema | `PlayerData` só tem `Dinheiro` | **Médio** |
| 11 | Orçamento de requisições: até ~4 leituras no join e 3+ no leave por jogador, x60 jogadores, sem fila | contagem dos scripts | **Médio** |

> Nota de teste: no Studio, sem "Enable Studio Access to API Services", toda leitura de DataStore falha - e `Economia` expulsa o jogador. É comportamento esperado do código, mas atrapalha testes em Estúdio.

## Recomendações de correção (documentadas, não aplicadas)
- Usar `UpdateAsync` (ou ProfileStore) com *session lock* por jogador e um único escritor para `PlayerData`; remover a escrita paralela do `CodigosService`.
- Padronizar chaves em `tostring(UserId)` e adicionar `SchemaVersion` ao valor.
- Tratar falha de leitura como "não carregado" (bloquear/expulsar), nunca como "vazio".
- Retry com backoff exponencial; `BindToClose` aguardando a conclusão real de todos os saves (e não 1 s).
- Autosave periódico com fila e orçamento.
- Salvar a marcação de código usado na mesma operação atômica da recompensa (ou antes, com rollback).
- Remover `DEVTEST` de produção; limitar `Dinheiro` ao Int32.
- Não expor `CodigosModule` em `ReplicatedStorage`.

## Estado
**Parcialmente implementado e frágil.** A persistência existe para as quatro stores, mas nenhuma das práticas mínimas (atomicidade, retry, lock, versionamento, autosave) foi aplicada; o sistema de prisão é o único com gravação periódica.

## Rastreabilidade
- `ServerScriptService.Economia` → `local store = ds:GetDataStore("PlayerData")`; `store:GetAsync(plr.UserId)`; `store:SetAsync(plr.UserId, dadosParaSalvar)`.
- `ServerScriptService.CodigosService` → `DS:GetDataStore("CodigosUsados_v1")`; `DS:GetDataStore("PlayerData")`; `codigo = ...`; `ecoStore:SetAsync(player.UserId, {Dinheiro = dinheiro.Value})`.
- `ServerScriptService.ArmarioService` → `DataStoreService:GetDataStore("AutoEquip_v2")`; `sessionData[player.UserId] = {}` em falha; `autoEquipStore:SetAsync(tostring(player.UserId), data)`.
- `ServerScriptService.PrisaoServer` → `DataStoreService:GetDataStore("PrisaoEB_v1")`; `PrisaoStore:SetAsync(tostring(userId), {tempo = tempoRestante})`; `PrisaoStore:RemoveAsync(tostring(userId))`.
- `ServerScriptService.services.MoneyService` → `local store = ds:GetDataStore("PlayerData")` (única referência).
- `ReplicatedStorage.PrivateServer.Config` → `Config.MemoryStoreName = "PrivateServerCodes_v1"`.
- `Workspace.HD Admin.Settings` → `PlayerDataStoreVersion = "V1.0"`; `SystemDataStoreVersion = "V1.0"`.

## Links
[[Salvamento e Carregamento]] · [[Economia]] · [[Códigos e Recompensas]] · [[Armário]] · [[Prisão]] · [[Private Server]] · [[Administração]] · [[Vulnerabilidades Potenciais]] · [[Dívidas Técnicas]]
