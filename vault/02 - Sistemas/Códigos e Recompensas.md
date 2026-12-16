---
tags: [sistema, códigos, recompensas, economia, datastore]
status: analisado
---

# Códigos e Recompensas

## Identificação
- **Objetivo:** permitir que o jogador resgate códigos promocionais uma única vez por conta, recebendo dinheiro ou um item, com persistência em DataStore.
- **Localização (instâncias):**
  - `ServerScriptService.CodigosService` (Script) - validação, cache, persistência e aplicação.
  - `ReplicatedStorage.CodigosModule` (ModuleScript) - tabela de códigos e funções de recompensa.
  - `StarterGui.EconomiaGUI.MainScript` (LocalScript) - popup "RESGATAR CODIGO".
  - `ReplicatedStorage.Eventos.ResgataCode` (RemoteEvent) e `ReplicatedStorage.Eventos.CodeResult` (RemoteEvent).
- **Arquivos/scripts envolvidos:** os acima; a persistência compartilha a store `PlayerData` com [[Economia]].

## Funcionamento

### Fluxo do resgate
```mermaid
sequenceDiagram
  participant C as Cliente (EconomiaGUI)
  participant S as CodigosService
  participant M as CodigosModule
  participant D as DataStores
  C->>S: ResgataCode:FireServer(codigo)
  S->>S: valida string, tamanho, padrão, rate limit 30 s
  S->>S: cache[uid] carregado? código existe? já usado?
  S->>M: money(player, amount) ou item(player, location)
  M->>S: true/false
  S->>D: SetAsync(CodigosUsados_v1, cache)
  S->>D: SetAsync(PlayerData, {Dinheiro = valor})
  S->>C: CodeResult:FireClient(true/false, mensagem, motivo)
```

### Validação (servidor)
- `type(codigo) == "string"` e `#codigo <= 64`.
- Normalização `string.upper` + remoção de espaços.
- `TextSafety.ValidateIdentifier(codigo, 32, "^[A-Z0-9_-]+$")`.
- Rate limit `TextSafety.CheckRateLimit(player, "RedeemCode", 30)` - 30 s por jogador **por servidor** (estado em memória; reentrar zera).
- Cache do jogador precisa existir: se ainda não carregou, responde "Aguarde, dados carregando...".

### Códigos disponíveis (`ReplicatedStorage.CodigosModule`)
| Código | Tipo | Recompensa | Descrição |
|---|---|---|---|
| `BEMVINDO` | money | 500 | "Bônus de boas-vindas! +$500" |
| `MILITAR100` | money | 1000 | "Código militar especial! +$1.000" |
| `DEVTEST` | money | `10^9` (1 bilhão) | "Teste de Dev" |
| outros | item | caminho em `ReplicatedStorage` | formato `item`, ex.: `"Armas.Pistola"` |

- `CodigosModule.money(player, amount)` soma em `Player.Economia.Dinheiro` e devolve `true`.
- `CodigosModule.item(player, location)` navega `ReplicatedStorage` por `string.split(location, ".")`, clona o objeto e coloca no `Backpack`.
- O módulo é **estático**: adicionar/alterar código exige editar o script e publicar.

### Persistência
- `CodigosUsados_v1` (DataStore): chave `tostring(userId)` → `{ [CODIGO] = true, ... }`.
  - Carregada no `PlayerAdded`; salva no `PlayerRemoving`, no `BindToClose` e **imediatamente após cada resgate**.
- `PlayerData` (DataStore): o dinheiro é salvo imediatamente após resgate (mesma store/chave usada pela Economia).

### Interface
- `EconomiaGUI.MainScript`: popup arrastável aberto pelo botão `+`; `BTN_Resgatar` e Enter disparam `ResgataCode`; `CodeResult.OnClientEvent(success, msg)` mostra `[OK]/[X]` por 4 s. O terceiro argumento (motivo: `cooldown`, `loading`, `invalid`, `used`, `error`, `ok`) é ignorado pela UI.

## Dependências
- **Módulos utilizados:** `CodigosModule`, `TextSafety`.
- **Funções chamadas:** `DataStoreService:GetDataStore/GetAsync/SetAsync`; `CodigosModule.money/item`.
- **Eventos recebidos:** `Players.PlayerAdded`, `Players.PlayerRemoving`, `game:BindToClose`, `ResgataCode.OnServerEvent`.
- **Eventos enviados:** `CodeResult` (FireClient).
- **Dados consumidos:** `CodigosUsados_v1[uid]`, `PlayerData[UserId]`, `Player.Economia.Dinheiro`.
- **Dados produzidos:** marcações de código usado e gravação do saldo.

## Integrações
- **Sistemas relacionados:** [[Economia]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[Loja e Gamepasses]] (o popup vive na mesma GUI do HUD).
- **Como se comunicam:** RemoteEvents `ResgataCode`/`CodeResult`; DataStores compartilhadas; `IntValue Dinheiro`.
- **O que acontece se a dependência falhar:**
  - `Economia` não criou `Dinheiro` → recompensa devolve `false` e o código **não** é marcado como usado.
  - Carga inicial de `CodigosUsados_v1` falha → `cache[uid] = {}` e um `warn`; no leave o cache vazio é salvo por cima do histórico.
  - `SetAsync` falha → `pcall` silencioso; a marcação só existia no cache e se perde no shutdown/crash.

## Implementação
- **Funções importantes:** handler de `resgataEvent.OnServerEvent`; carregamento por `PlayerAdded`; `PlayerRemoving`; `BindToClose`; pré-carga dos jogadores já conectados no fim do script.
- **Variáveis relevantes:** `CODE_COOLDOWN = 30`, `MAX_CODE_LENGTH = 32`, `cache`, `codesStore` (`CodigosUsados_v1`), `ecoStore` (`PlayerData`).
- **Estruturas de dados:** `cache[uid] = { CODIGO = true }`.
- **Regras de negócio:** um resgate por conta por código; o código é marcado como usado **depois** de aplicar a recompensa.
- **Limitações conhecidas (graves):**
  1. **Códigos são públicos:** `CodigosModule` fica em `ReplicatedStorage`, replicado a todos os clientes - qualquer um pode ler `DEVTEST` (1e9) e todos os futuros códigos. A proteção é só o uso único por conta.
  2. **Janela de duplicação:** recompensa aplicada → só depois `SetAsync` dos códigos usados. Crash entre os dois passos = dinheiro recebido e código ainda disponível.
  3. **Falha de gravação silenciosa:** se `codesStore:SetAsync` falhar, o jogador pode resgatar de novo após reentrar.
  4. **Carga falha zera o histórico:** `cache[uid] = {}` + gravação no leave pode apagar todos os códigos já usados (permite resgate repetido).
  5. **Duas gravações concorrentes em `PlayerData`:** `CodigosService` grava `{Dinheiro}` por `SetAsync` enquanto `Economia` grava no leave - *last write wins* e perda de alterações.
  6. **Overflow:** `Dinheiro` é `IntValue` (Int32) e `DEVTEST` sozinho dá 1e9.
  7. Sem expiração de código, sem log de auditoria e sem cooldown global entre servidores.

## Estado
**Parcialmente implementado / funcional com riscos.** O fluxo principal funciona pelo código, mas a persistência não é atômica e o catálogo de códigos é totalmente visível ao cliente.

## Rastreabilidade
- `ServerScriptService.CodigosService` → `local codesStore = DS:GetDataStore("CodigosUsados_v1")` e `local ecoStore = DS:GetDataStore("PlayerData")`.
- `ServerScriptService.CodigosService` → normalização → `codigo = string.upper(string.gsub(codigo, "%s+", ""))`.
- `ServerScriptService.CodigosService` → marca e salva → `cache[uid][codigo] = true` seguido de `codesStore:SetAsync(uid, cache[uid])`.
- `ServerScriptService.CodigosService` → grava dinheiro → `ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })`.
- `ReplicatedStorage.CodigosModule` → `["DEVTEST"] = { rewardType = 'money', amount = 10^9 ... }`.
- `ReplicatedStorage.CodigosModule` → `function CodigosModule.money(player, amount)` → `din.Value = din.Value + amount`.
- `StarterGui.EconomiaGUI.MainScript` → `resgataEvt:FireServer(code)` e `resultEvt.OnClientEvent`.

## Links
[[Economia]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[Loja e Gamepasses]] · [[HUD]]
