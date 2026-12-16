---
tags: [sistema, loja, gamepasses, monetização, interface]
status: analisado
---

# Loja e Gamepasses

## Identificação
- **Objetivo:** vender três gamepasses (VIP, 2x Dinheiro e Rádio), entregar os benefícios correspondentes e abrir a loja no desktop e no mobile.
- **Localização (instâncias):**
  - `StarterGui.Loja` (ScreenGui) - interface da loja: `BTN_OPENLOJA`, `Frame` (oculto por padrão), `BTN_FECHA`, `DragScript`, itens `VIP`, `DINHEIRO2X`, `RADIO`.
  - `StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA.VIP` (LocalScript)
  - `StarterGui.Loja.Frame.DINHEIRO2X.BTN_2X_COMPRA.DINHEIRO2X` (LocalScript)
  - `StarterGui.Loja.Frame.RADIO.BTN_2X_COMPRA.RADIO` (LocalScript)
  - `ServerScriptService.services.GamepassesService` (ModuleScript, Knit)
  - `ServerScriptService.Gamepasses.Launch` (Script de inicialização)
  - `ServerScriptService.Gamepasses.radioconfig` (Script do rádio)
  - `Workspace.TopbarPlus` (biblioteca de UI de terceiros)
  - `Workspace.segmento-muro.Part.Script` (muro que vende VIP)
- **Arquivos/scripts envolvidos:** os acima + `ServerScriptService.Economia` (cria os BoolValues consumidos) e `Workspace.HD Admin.Settings` (mapeia a VIP para rank).

## Catálogo de gamepasses (confirmado por IDs no código)
| Produto | GamePassId | Onde é vendido | Onde é entregue |
|---|---|---|---|
| VIP | `1836212393` | Loja (`VIP`), muro `segmento-muro`, HD Admin | `GamepassesService:VIP` - `VIP = true`; arma `golden AK-47` após loading; rank VIP no HD Admin |
| 2x Dinheiro | `1836554340` | Loja (`DINHEIRO2X`) | `GamepassesService:Money2x` - `2xMoney = true` (sem consumidor efetivo) |
| Rádio | `1840927349` | Loja (`RADIO`) | `GamepassesService:Radio` - `Radio = true` + Tool `Radio` no personagem |

Não há **Developer Products** nem `ProcessReceipt` no lugar (grep "ProcessReceipt" = nenhum resultado). Toda monetização é por gamepass.

## Funcionamento

### Interface da Loja
- `StarterGui.Loja.Frame` começa com `Visible = false`; `BTN_OPENLOJA` abre no desktop.
- `BTN_OPENLOJA.OPENLOJA` (LocalScript):
  - Aplica tema verde-militar em runtime.
  - Detecta mobile via `PlayerScripts.Data.OnMobile` (`StarterPlayerScripts.Data.LocalScript` cria um `BoolValue` conforme `UserInputService`).
  - No mobile: esconde o botão físico, cria `MobileScroll` (ScrollingFrame) e reorganiza os itens, redimensiona o Frame, e cria um ícone na barra superior com `TopbarPlus` (`Icon.new():setLabel("🛒 Loja"):setOrder(4)`), conectando `selected`/`deselected` à visibilidade da loja.
  - No desktop: `btn.MouseButton1Click` → `frame.Visible = true`.
- `BTN_FECHA.LocalScript` fecha o Frame; `DragScript` arrasta a janela.

### Botões de compra (LocalScripts)
Os três são idênticos em estrutura:
```lua
local mks = game:GetService("MarketplaceService")
local id = <ID>
local btn = script.Parent
local plr = game.Players.LocalPlayer

if mks:UserOwnsGamePassAsync(plr.UserId, id) then
    btn.Interactable = false
    btn.Text = "Comprado"
    ...
end

btn.MouseButton1Click:Connect(function()
    mks:PromptGamePassPurchase(game.Players.LocalPlayer, id)
end)
```
`UserOwnsGamePassAsync` e `PromptGamePassPurchase` são APIs de servidor (a documentação oficial exemplifica o prompt sempre a partir de um Script do servidor). Rodando em LocalScript, o esperado é erro na primeira chamada, abortando o script antes de conectar o clique - ou seja, **os botões da Loja tendem a não funcionar** (inferido; não foi possível testar em playtest neste modo Edit). Ver "Limitações".

### Entrega dos benefícios (GamepassesService)
- `Gamepasses.Launch` espera o Knit iniciar (`knit.OnStart():andThen(startService)`) e então chama `GamepassesService:CheckAndApplyAttributes(plr)` para cada jogador (PlayerAdded + jogadores existentes).
- `CheckAndApplyAttributes` = `VIP`, `Money2x`, `Radio`.
- `VIP`: `MarketplaceService:UserOwnsGamePassAsync` em `pcall`; se possui, `plr:WaitForChild("VIP", 5).Value = true` e, **somente depois do loading** (`playerLoaded[userId]`), entrega `golden AK-47` no Backpack se ainda não tiver.
- `Money2x`: seta `2xMoney` (com timeout de 5 s).
- `Radio`: seta `Radio` e clona a Tool `ReplicatedStorage.Character.Radio` no personagem.
- `KnitStart` escuta `ReplicatedStorage.LoadingFinished.OnServerEvent` (RemoteEvent) para marcar o jogador como carregado e reaplicar o VIP; reconecta em `CharacterAdded` para reentregar VIP a cada respawn; limpa `playerLoaded` no `PlayerRemoving`.
- Não há `PromptGamePassPurchaseFinished`: quem compra com o servidor aberto só recebe o benefício no próximo join (ou ao respawn, para a arma VIP).

### Rádio (radioconfig)
- Equipa a Tool `Radio` (clone de `ReplicatedStorage.Character.Radio`) quando `plr.Radio.Value` é verdadeiro, no `CharacterAdded` (após 2 s) e quando `Radio` muda de valor.
- `Eventos.RadioAction` (RemoteEvent) controla `Play`, `Pause`, `Volume` (1/2/3 → 0.33/0.66/1), `Speed` (1/2/3 → 0.5/1/1.5), `Hide`/`Show` do `Handle`.
- `Play` valida o ID (`^%d+$`, até 20 dígitos, != 0), aplica cooldown de 30 s por jogador (`TextSafety.CheckRateLimit`) e toca `rbxassetid://<id>`.
- `Eventos.ID` é um fallback legado com as mesmas validações.
- **Segredo exposto:** há uma URL de webhook do Discord (`https://discord.com/api/webhooks/...`) hardcoded no script; cada `Play` envia um embed via `HttpService:PostAsync`.
- Detalhes de áudio em [[Rádio]].

### Muro VIP (`Workspace.segmento-muro.Part.Script`)
- Script de servidor em uma das partes do muro (31 partes no modelo; só uma contém o Script).
- `Touched` com debounce: verifica posse da gamepass VIP (com cache por UserId), e libera a passagem se o jogador tiver a gamepass, **ou** não for Civil/Praça, **ou** for Cabo (`Patente == "[Cb]"`).
- Se for barrado e for Civil: destrói todas as Tools do personagem e do Backpack.
- Em seguida chama `PromptGamePassPurchase(plr, 1836212393)` e espera 2 s.

### HD Admin
`Workspace.HD Admin.Settings` mapeia `[1836212393] = "VIP"`: a gamepass VIP também dá o rank VIP do HD Admin (comandos apenas em si mesmo). Ver [[Administração]].

### TopbarPlus
- Pacote de UI de terceiros em `Workspace.TopbarPlus`, versão declarada `v3.4.0` (`Workspace.TopbarPlus.Icon.VERSION` → `VERSION.appVersion = "v3.4.0"`).
- Origem: biblioteca open-source TopbarPlus (Roblox). Papel aqui: fornecer ícones na barra superior - usado só pela Loja no mobile.
- `VERSION.getLatestVersion` consulta `MarketplaceService:GetProductInfo` do place de desenvolvimento do pacote (ID `117501901079852`) - chamada de rede em runtime.

## Dependências
- **Módulos utilizados:** `Knit`; `TopbarPlus.Icon`; `TextSafety` (rádio).
- **Funções chamadas:** `MarketplaceService:UserOwnsGamePassAsync`, `MarketplaceService:PromptGamePassPurchase`, `MarketplaceService:GetProductInfo` (TopbarPlus); `HttpService:PostAsync`.
- **Eventos recebidos:** `LoadingFinished.OnServerEvent`, `RadioAction.OnServerEvent`, `ID.OnServerEvent`, `Players.PlayerAdded`, `Players.PlayerRemoving`, `CharacterAdded`, `PromptTriggered` (muro via Touched).
- **Eventos enviados:** nenhum de compra (não há `PromptGamePassPurchaseFinished` conectado).
- **Dados consumidos:** BoolValues `VIP`, `2xMoney`, `Radio`; `ReplicatedStorage.Armas["golden AK-47"]`; `ReplicatedStorage.Character.Radio`.
- **Dados produzidos:** BoolValues acima; Tool rádio; Tool golden AK-47.

## Integrações
- **Sistemas relacionados:** [[Economia]] · [[Administração]] · [[Rádio]] · [[Menus]] · [[Mobile]] · [[DataStores]].
- **Como se comunicam:** valores no `Player` + Knit + RemoteEvents (`LoadingRadioAction`, `ID`) + `MarketplaceService`.
- **O que acontece se a dependência falhar:**
  - `Economia` não criou os BoolValues em 5 s → `WaitForChild(..., 5)` devolve nil e o benefício não é aplicado silenciosamente.
  - `Armas["golden AK-47"]` ausente → VIP só ganha o BoolValue.
  - `MarketplaceService` falha no `pcall` → tratado como "não possui" (para VIP/2x/Rádio).

## Implementação
- **Funções importantes:** `GamepassesService:VIP/Money2x/Radio/CheckAndApplyAttributes`; `KnitStart` (loading/respawn); `Launch.startService`; `radioconfig EquipRadio/getRadioData`; `OPENLOJA` (tema/mobile/topbar).
- **Variáveis relevantes:** `VIPID = 1836212393`, `MNY2xID = 1836554340`, `RADIOID = 1840927349`, `playerLoaded`, `RADIO_PLAY_COOLDOWN = 30`, `MAX_AUDIO_ID_LENGTH = 20`.
- **Estruturas de dados:** `playerLoaded[userId] = true`; cache de posse do muro (`gamepassCache`).
- **Regras de negócio:** posse verificada a cada join; VIP dá arma; 2x não tem efeito; rádio exige o passe para equipar a Tool.
- **Limitações conhecidas:**
  - Compra feita no cliente (APIs de servidor) - provável script quebrado.
  - Sem reação à compra concluída (`PromptGamePassPurchaseFinished`): benefício só no próximo join.
  - `2xMoney` sem consumidor (o `MoneyService` espera `Money2x`).
  - Webhook do Discord hardcoded (segredo no repositório/Studio).
  - Timeout de 5 s competindo com a carga do DataStore da Economia.
  - TopbarPlus faz chamada de rede para checar versão.

## Estado
**Parcialmente implementado.** A entrega por posse no join funciona no servidor; os botões de compra da interface provavelmente não (chamada de API de servidor em LocalScript) e o multiplicador 2x não tem efeito. O muro VIP é o único ponto de venda que roda no servidor.

## Rastreabilidade
- `StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA.VIP` → `local id = 1836212393` e `mks:PromptGamePassPurchase(game.Players.LocalPlayer, id)`.
- `StarterGui.Loja.Frame.DINHEIRO2X.BTN_2X_COMPRA.DINHEIRO2X` → `local id = 1836554340`.
- `StarterGui.Loja.Frame.RADIO.BTN_2X_COMPRA.RADIO` → `local id = 1840927349`.
- `ServerScriptService.services.GamepassesService` → `VIPID`/`MNY2xID`/`RADIOID` e `function GamepassesService:CheckAndApplyAttributes(plr)`.
- `ServerScriptService.Gamepasses.Launch` → `knit.OnStart():andThen(startService):catch(warn)`.
- `ServerScriptService.Gamepasses.radioconfig` → `local webhook = "https://discord.com/api/webhooks/..."`.
- `Workspace.TopbarPlus.Icon.VERSION` → `VERSION.appVersion = "v3.4.0"`.
- `Workspace.segmento-muro.Part.Script` → `if hasGamepass or isNotCivilOrPraca or isCabo then`.

## Links
[[Economia]] · [[Administração]] · [[Rádio]] · [[Menus]] · [[Mobile]] · [[DataStores]] · [[Salvamento e Carregamento]]
