---
tags: [sistema, economia, moeda, datastore]
status: analisado
---

# Economia

## Identificação
- **Objetivo:** manter a moeda do jogo (`Dinheiro`, um `IntValue` dentro de `Player.Economia`), carregá-la/salvá-la em DataStore e expor as flags de vantagens (`VIP`, `2xMoney`, `Radio`) criadas no mesmo contêiner. Também concentra os fluxos que gastam/ganham dinheiro (loja da Kali, heist da joalheria, códigos e PIX).
- **Localização (instâncias):**
  - `ServerScriptService.Economia` (Script) - carregamento/salvamento da moeda.
  - `ServerScriptService.services.MoneyService` (ModuleScript/Knit) - `AddMoney`, `RemoveMoney`, `Pix` e o endpoint `SendPix`.
  - `ServerScriptService.KaliShopService` (Script) - compra de armas do NPC Kali.
  - `ServerScriptService.HeistJoalheriaV2` (Script) - compra de Jammer/FAL e venda de joias no heist.
  - `ServerScriptService.CodigosService` + `ReplicatedStorage.CodigosModule` - códigos que dão dinheiro/itens.
  - `ServerScriptService.BankSystemServer` + `StarterPlayer.StarterPlayerScripts.PixClientSystem` - interface PIX do caixa eletrônico.
  - `StarterGui.EconomiaGUI.MainScript` (LocalScript) - HUD do dinheiro e popup de códigos.
- **Arquivos/scripts envolvidos:** os acima; a persistência está detalhada em [[DataStores]] e o ciclo de vida em [[Salvamento e Carregamento]].

## Funcionamento

### Inicialização (join)
`ServerScriptService.Economia` conecta `Players.PlayerAdded` e, para cada jogador (linha a linha):

1. `store:GetAsync(plr.UserId)` em `pcall`, onde `store = DataStoreService:GetDataStore("PlayerData")`.
2. Se a leitura falhar, o jogador é **expulso**: `plr:Kick("Problema ao carregar seus dados. Por favor, entre novamente.")`.
3. Só depois da leitura, cria a estrutura no `Player`:
   - `Folder "Economia"` → `IntValue "Dinheiro"`;
   - `BoolValue "VIP"`, `BoolValue "2xMoney"`, `BoolValue "Radio"` (default `false`);
   - `Folder "AutoEquip"` (usado pelo armário, ver [[Armário]]).
4. `Dinheiro.Value = dados.Dinheiro or 0` (ou `0` quando não há dados).

```mermaid
sequenceDiagram
  participant P as Player
  participant E as Economia (Script)
  participant DS as DataStore "PlayerData"
  participant G as GamepassesService
  E->>DS: GetAsync(UserId)
  alt erro
    E->>P: Kick("Problema ao carregar...")
  else sucesso
    E->>P: cria Economia/Dinheiro, VIP, 2xMoney, Radio, AutoEquip
    E->>P: Dinheiro.Value = dados.Dinheiro or 0
    G->>P: aplica VIP/2xMoney/Radio a partir da posse da gamepass
  end
```

### Estrutura no jogador
```
Player
└─ Economia (Folder)
   └─ Dinheiro (IntValue)          -- moeda, Int32 (limite ~2.147.483.647)
├─ VIP (BoolValue)                -- gamepass 1836212393
├─ 2xMoney (BoolValue)            -- gamepass 1836554340
├─ Radio (BoolValue)              -- gamepass 1840927349
└─ AutoEquip (Folder)             -- gerenciado por ArmarioService
```

### Fontes e drenos de dinheiro (confirmado no código)
| Operação | Quem altera | Valor |
|---|---|---|
| Código resgatado | `CodigosModule.money` via `CodigosService` | `BEMVINDO` +500 · `MILITAR100` +1000 · `DEVTEST` +1.000.000.000 |
| Venda de joias | `HeistJoalheriaV2` (`r_SellJewels`) | `math.random(1000, 3000)` por joia |
| PIX recebido | `MoneyService:Pix` | valor − taxa de 10%–30% |
| PIX enviado | `MoneyService:Pix` | valor integral debitado do emissor |
| Compra FN FAL na Kali (código existe, mas nenhuma UI dispara) | `KaliShopService` | 1500 |
| Compra Jammer (heist) | `HeistJoalheriaV2` | 2000 |
| Compra FN FAL (heist) | `HeistJoalheriaV2` | 2000 |

`MoneyService:AddMoney` e `MoneyService:RemoveMoney` existem, mas **não têm nenhum chamador** no lugar (confirmado por grep). O heist, a Kali e os códigos alteram `Dinheiro.Value` diretamente.

### HUD do jogador (`StarterGui.EconomiaGUI.MainScript`)
- Lê `plr:WaitForChild("Economia"):WaitForChild("Dinheiro")` e atualiza um `TextLabel` a cada `Changed`, formatando com sufixos `K/M/B/T/Qd`.
- O botão `+` abre o popup "RESGATAR CODIGO" (detalhado em [[Códigos e Recompensas]]): dispara `Eventos.ResgataCode` e escuta `Eventos.CodeResult`.
- Layout responsivo (mobile detectado por `TouchEnabled`/largura), popup arrastável pelo header.

### Multiplicador 2x
`GamepassesService` marca `2xMoney = true` para quem possui a gamepass. O **único** consumidor pretendido seria `MoneyService:AddMoney`, que faz `plr:WaitForChild("Money2x")` - nome que **não existe** (o valor criado chama-se `2xMoney`). Como `AddMoney` nem é chamado, a gamepass 2x não tem efeito prático no jogo hoje. Ver [[Loja e Gamepasses]].

### VIP
`VIP` só é consumido por `ServerScriptService.Billboard` (cor dourada do nome/tag). Não há desconto na loja nem outro bônus.

### PIX
- `MoneyService.Client:SendPix` valida tipo, nome (até 50 chars), rate-limit de 30 s (`TextSafety.CheckRateLimit`), valor inteiro > 0 e saldo; procura o destino por `Name` **ou** `DisplayName` (sem distinguir maiúsculas); recusa autoenvio.
- `MoneyService:Pix` aplica taxa aleatória de 10%–30% e transfere.
- A UI (`PixClientSystem`) só abre ao receber o `ProximityPrompt` chamado `PixPrompt`, criado por `BankSystemServer`. Como `BankSystemServer` faz `Workspace:WaitForChild("BankBuild")` e o `BankBuild` existente está em `Workspace["LADO DE FORA"].BankBuild`, o prompt nunca é criado e o PIX fica inacessível em jogo normal (ver [[PIX]] e [[DataStores]]). O script fica parado para sempre no `WaitForChild`.

## Dependências
- **Módulos utilizados:** `Knit` (`ReplicatedStorage.Packages.Knit`), `TextSafety` (`ServerScriptService.TextSafety`), `CodigosModule` (`ReplicatedStorage.CodigosModule`).
- **Funções chamadas:** `DataStoreService:GetDataStore/GetAsync/SetAsync`; `MarketplaceService:UserOwnsGamePassAsync` (via GamepassesService); `Knit.CreateService/GetService`.
- **Eventos recebidos:** `Players.PlayerAdded`, `Players.PlayerRemoving`, `game:BindToClose`, `Eventos.ResgataCode`, `Eventos.RadioAction` (indireto), `Eventos.CompraArmaKali`, `Eventos.Heist_*`.
- **Eventos enviados:** `Eventos.CodeResult`, `Eventos.CompraArmaKaliResult`, `Eventos.Heist_HUD/Heist_Notification`.
- **Dados consumidos:** DataStore `PlayerData` (chave `UserId`), gamepasses 1836212393/1836554340/1840927349.
- **Dados produzidos:** `Player.Economia.Dinheiro`, `VIP`, `2xMoney`, `Radio`, `AutoEquip`.

## Integrações
- **Sistemas relacionados:** [[DataStores]] · [[Salvamento e Carregamento]] · [[Loja e Gamepasses]] · [[Códigos e Recompensas]] · [[PIX]] · [[Heist Joalheria]] · [[Prisão]] (usa Preço? não - só ferramentas) · [[HUD]] · [[Armário]].
- **Como se comunicam:** estado compartilhado (`IntValue`/`BoolValue` no `Player`) + remotes em `ReplicatedStorage.Eventos` + Knit (`MoneyService`).
- **O que acontece se a dependência falhar:**
  - DataStore indisponível no join → kick imediato (Economia).
  - DataStore indisponível no leave → `pcall` engole o erro, dinheiro perdido em silêncio.
  - `Dinheiro` ainda não criado → `KaliShopService` responde "Sistema de economia não carregado"; `MoneyService` espera; `CodigosModule.money` devolve `false`.

## Implementação
- **Funções importantes:**
  - `Economia.onPlayerAdded` - carga + criação da estrutura.
  - `Economia.onPlayerRemoving` - `SetAsync(plr.UserId, {Dinheiro = ...})`.
  - `Economia BindToClose` - dispara `onPlayerRemoving` em `task.spawn` e espera apenas 1 segundo.
  - `MoneyService:AddMoney/RemoveMoney/Pix` e `MoneyService.Client:SendPix`.
  - `KaliShopService` - `WeaponPrices` (`["FN FAL"] = 1500`), valida arma no `ReplicatedStorage.Armas`, debita e entrega no `Backpack` + `StarterGear`.
- **Variáveis relevantes:** `store` (`PlayerData`), `dinheiro`, `dados`; `ADMIN` não se aplica.
- **Estruturas de dados:** `PlayerData[UserId] = { Dinheiro: number }` - sem versão de schema; a mesma store também é escrita por `CodigosService` com `{Dinheiro = ...}`.
- **Algoritmos:** carregar → criar valores → exibir; ao sair, serializar `{Dinheiro}` e sobrescrever a chave.
- **Regras de negócio:**
  - O jogador recebe 0 se nunca jogou.
  - Códigos são de uso único por conta (ver [[Códigos e Recompensas]]).
  - Compras validam saldo no servidor antes de debitar.
  - PIX tem taxa e cooldown de 30 s.
- **Limitações conhecidas:**
  - Sem autosave, sem retry/backoff e sem *session lock*: crash do servidor perde tudo desde o join; dois servidores podem sobrescrever a mesma chave (ver [[DataStores]]).
  - Três scripts usam a mesma store/chave (`Economia`, `CodigosService` e a declaração morta de `MoneyService`) → risco de *lost update*.
  - `2xMoney` não tem consumidor efetivo; `Money2x` (nome esperado) nunca existe.
  - `Dinheiro` é `IntValue`: `DEVTEST` (1e9) + outras fontes podem estourar o limite de Int32.
  - PIX identifica o destino por `DisplayName`/`Name` sem desambiguar - pode pagar a pessoa errada.
  - `BankSystemServer` com caminho errado mantém o PIX sem interface.

## Estado
**Parcialmente implementado.** O núcleo (carregar/salvar `Dinheiro`, gastar em lojas/heist, PIX no servidor) funciona pelo código, mas há subsistemas quebrados ou sem efeito: multiplicador 2x inexistente na prática, interface PIX inacessível, `MoneyService` com funções mortas e persistência sem proteção contra perda/duplicação.

## Rastreabilidade
- `ServerScriptService.Economia` → `store = ds:GetDataStore("PlayerData")` → "local store = ds:GetDataStore("PlayerData")".
- `ServerScriptService.Economia` → kick em falha → "plr:Kick("Problema ao carregar seus dados...")".
- `ServerScriptService.Economia` → `createValue("BoolValue", "2xMoney", plr, false)`.
- `ServerScriptService.Economia` → `store:SetAsync(plr.UserId, dadosParaSalvar)`.
- `ServerScriptService.services.MoneyService` → `plr:WaitForChild("Money2x")`.
- `ServerScriptService.services.MoneyService` → `local taxa = q * (taxat / 100)`.
- `ServerScriptService.KaliShopService` → `["FN FAL"] = 1500` e `din.Value = din.Value - price`.
- `ServerScriptService.HeistJoalheriaV2` → `money.Value = money.Value - JAMMER_PRICE` / `+ totalGanhos`.
- `ReplicatedStorage.CodigosModule` → `amount = 10^9`.
- `ServerScriptService.BankSystemServer` → `Workspace:WaitForChild("BankBuild")`.

## Links
[[DataStores]] · [[Salvamento e Carregamento]] · [[Loja e Gamepasses]] · [[Códigos e Recompensas]] · [[PIX]] · [[Heist Joalheria]] · [[HUD]] · [[Armário]] · [[Administração]]
