---
tags: [interface, mobile, responsividade]
status: analisado
---

# Mobile

## Identificação

- **Objetivo:** adaptar a interface para celulares/tablets (toque), substituindo botões físicos por ícones da barra superior e redimensionando painéis.
- **Localização (instâncias):**
  - `StarterPlayer.StarterPlayerScripts.Data.LocalScript` (cria a BoolValue `PlayerScripts.Data.OnMobile`)
  - `StarterGui.MobileOptimizer` (LocalScript)
  - `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter` (LocalScript)
  - `StarterPlayer.StarterPlayerScripts.UIController` (LocalScript - camada responsiva/tema)
  - `StarterGui.ConfiguracoesUI.ConfigLogic`, `StarterGui.RadioGUI.BTN_RADIO.LocalScript`, `StarterGui.Loja.BTN_OPENLOJA.OPENLOJA` (usam `OnMobile` para trocar botões por ícones)
  - `StarterPlayer.StarterPlayerScripts.EnviaDevice` (envia o tipo de dispositivo ao servidor)
- **Arquivos/scripts envolvidos:** os acima + `Workspace.TopbarPlus.Icon` (barra de ícones) + `ServerScriptService.LS` (recebe o dispositivo).

## Funcionamento

### Detecção

- `Data.LocalScript` cria `OnMobile` (BoolValue) e a reparenta sob si mesmo (`script.Parent = OnMobile`, ficando em `PlayerScripts.Data.OnMobile`):
  - `KeyboardEnabled == false and TouchEnabled == true` → `true`
  - `KeyboardEnabled == true` → `false`
  - Atualiza em `UserInputService.LastInputTypeChanged` (Touch → true; MouseButton2/Keyboard → false).
- `MobileOptimizer` e `MobileGuiAdapter` usam detecções **próprias e diferentes**:
  - `MobileOptimizer`: `TouchEnabled and not KeyboardEnabled` (só roda se for mobile "puro"; retorna cedo se não for).
  - `MobileGuiAdapter`: `TouchEnabled and not KeyboardEnabled` apenas para `isTouchDevice`, mas quase todas as decisões usam `isTouchDevice or ViewportSize.X < 850`.
  - `UIController`: `isSmallScreen()` = toque **ou** largura < 900 (`Theme.Breakpoints.SmallWidth`) **ou** altura < 500 (`ShortHeight`).

Ou seja: há **três noções concorrentes** de "mobile" no mesmo cliente.

### O que cada camada faz

**`MobileOptimizer` (StarterGui, roda uma vez após 1 s):**
- Desabilita `CustomCursorGUI`.
- Ajusta `RadioGUI` (botão 65×65 em 0.02/0.22; painel 0,92×0,8 centralizado; remove `UIAspectRatioConstraint`).
- Ajusta `Loja` (botão 65×65; frame 0,94×0,88; remove aspect ratio), `Armario-Armario` (0,96×0,9), `KillFeedGUI` (45%×25% no canto superior direito), `TorreUI` (0,85×0,7 e botões de 50 px), `ConfiguracoesUI` (botão 65×65; painel 0,94×0,88), `ViagemRapidaGUI`, `Prancheta`.
- Otimização global: qualquer `TextButton`/`ImageButton` com tamanho em offset < 44 vira ≥ 48; `TextSize` < 14 vira 14 - exceto descendentes de `HDAdminInterface`, `TopbarStandard` e `Chat`.
- **Não** trata GUIs criadas depois (roda só uma vez; não escuta `ChildAdded`).

**`MobileGuiAdapter` (StarterPlayerScripts, roda em todo `ChildAdded` do PlayerGui e em mudança de `ViewportSize`):**
- `Armario-Armario.bg`: centraliza e aplica `UIScale` (`clampScale(1153, 495, 0.42)`) em telas pequenas.
- `Loja.Frame`: centraliza e escala (`clampScale(850, 560, 0.58)`); `BTN_OPENLOJA` vira 58×58 no canto inferior esquerdo.
- `RadioGUI.GUI_RADIO`: centraliza e escala (`clampScale(520, 430, 0.72)`); `BTN_RADIO` vira 58×58 no canto inferior direito.
- `Mobile.Correr`: 62×62 (se a GUI existir).

**`UIController` (camada "unificada"):**
- Aplica `ScreenInsets = DeviceSafeInsets` + `ClipToDeviceSafeArea` (exceto `MainMenu` e `PrivateServerGui`), força `ZIndexBehavior = Sibling` e `DisplayOrder` por tela.
- Normaliza cores por uma tabela de equivalência, fontes, cantos, strokes, botões (hover próprio) e tamanho mínimo de toque 44×44 (`UnifiedTouchTarget`).
- Para telas pequenas: centraliza `RadioGUI`, `Armario-Armario`, `Loja`, `ConfiguracoesUI`, `ViagemRapidaGUI`, `TorreUI`; reposiciona `KillFeedGUI` e o botão `Correr`; adiciona alvos de toque em botões da Prancheta e da Loja.
- Escala painéis de Prisão/PIX/Hack/LojaKali/AdminBar/Heist quando aparecem.

**`ConfigLogic` / `BTN_RADIO` / `OPENLOJA`:**
- No mobile escondem os botões físicos e criam ícones TopbarPlus (`Config` ordem 5, `📻 Rádio` ordem 3, `🛒 Loja` ordem 4) - `PrivateServerClient` cria o seu ("Privado", ordem 1) em todas as plataformas.
- `ConfigLogic` também redimensiona o painel com `UISizeConstraint` de 350×420 no mobile.

### Envio do dispositivo ao servidor (`EnviaDevice` → `LS`)

- `EnviaDevice` espera 2 s, lê `UserInputService:GetLastInputType()` e manda uma vez em `Eventos.EnviarDevice`: `Touch → "M"`, `Gamepad1 → "C"`, qualquer outro → `"P"`.
- `ServerScriptService.LS` valida contra a tabela permitida (`M = 📱`, `P = 💻`, `C = 🎮`) e grava em `leaderstats.Dispositivo` (aparece na lista de jogadores).
- É um retrato do momento: o valor não muda se o jogador trocar de controle depois (a menos que reentre).

### Dispositivos/entrada

- Toque: controles padrão da Roblox (joystick, pulo) + botões da UI; o botão `Correr` vem do ACS (`ContextActionService:SetTitle("Run","Correr")`), não desta área.
- Gamepad/teclado: menus usam `Activated`/`MouseButton1Click`; `UIController` adiciona alvos de toque, mas não configura navegação por gamepad (`GuiService.SelectedObject` não aparece nestes scripts).
- `CustomCursorGUI.CursorHandler` desliga o cursor customizado no toque (e `MobileOptimizer` desabilita a GUI).

## Dependências

- **Módulos utilizados:** `ReplicatedStorage.UITheme` (UIController); `Workspace.TopbarPlus.Icon`.
- **Funções chamadas:** `UserInputService`, `Camera.ViewportSize`, `UIScale`, `UISizeConstraint`.
- **Eventos recebidos:** `PlayerGui.ChildAdded`, `PlayerGui.DescendantAdded`, `ViewportSize` mudou, `LastInputTypeChanged`.
- **Eventos enviados:** `Eventos.EnviarDevice`.
- **Dados consumidos:** `OnMobile`, tamanho do viewport, tipo de input.
- **Dados produzidos:** `leaderstats.Dispositivo`; propriedades de tamanho/posição/escala das GUIs.

## Integrações

- **Sistemas relacionadas:** [[Menus]], [[HUD]], [[Configurações]], [[Rádio]], [[Loja e Gamepasses]].
- **Como se comunicam:** BoolValue `OnMobile`, atributos de GUI e ícones TopbarPlus.
- **O que acontece se a dependência falhar:** sem `OnMobile`, `ConfigLogic`/`BTN_RADIO`/`OPENLOJA` caem no layout desktop (WaitForChild com 5 s retorna nil); sem TopbarPlus, os scripts que fazem `require(game.Workspace.TopbarPlus.Icon)` erram no mobile.

## Implementação

- **Funções importantes:** `adaptArmario`, `adaptLoja`, `adaptRadio`, `adaptMobileButton`, `adaptAll` (MobileGuiAdapter); `isSmallScreen`, `fitFixedPanel`, `centerResponsivePanel`, `ensureTouchTarget`, `adaptStaticScreens` (UIController).
- **Variáveis relevantes:** `isTouchDevice`, `isMobile`, `clampScale(baseWidth, baseHeight, minScale)`.
- **Algoritmos:** escala = `min((viewport.X - margem)/baseW, (viewport.Y - margem)/baseH)` limitada a [minScale, 1].
- **Regras de negócio:** botões de toque devem ter ≥ 44 px; texto mínimo 14; painéis centralizados em telas pequenas.
- **Limitações conhecidas:**
  - **Três adaptadores brigam pelas mesmas propriedades** (`RadioGUI`, `Loja`, `Armario`, `ConfiguracoesUI`, `KillFeed`): o último a rodar vence, e a ordem depende de `task.defer`/eventos - resultado imprevisível.
  - `MobileOptimizer` roda uma única vez e não vê GUIs criadas depois (ex.: `PrivateServerGui`, popups).
  - Escalas `UIScale` podem ser sobrescritas por `centerResponsivePanel` (que não remove a existente).
  - Não há suporte consistente a gamepad.
  - O `ScreenGui` `Mobile` com o botão `Correr` **não existe no DataModel** (nenhuma instância chamada `Mobile`); as referências em `MobileGuiAdapter`/`UIController` são defensivas e não têm efeito hoje.
  - `MobileOptimizer` destrói `UIAspectRatioConstraint` de painéis - pode distorcer a proporção original.

## Estado

**Parcialmente implementado.** Funciona (botões viram ícones, painéis escalam), mas há sobreposição de três sistemas independentes, sem uma arquitetura única de responsividade. A UI é estática; as adaptações e ícones são gerados por código.

## Rastreabilidade

- `StarterPlayer.StarterPlayerScripts.Data.LocalScript` → `OnMobile.Parent = script.Parent` → `script.Parent = OnMobile`.
- `StarterGui.MobileOptimizer` → `if not isMobile then return end` e ajustes de `RadioGUI`/`Loja`/...
- `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter` → `adaptRadio` → `clampScale(520, 430, 0.72)`.
- `StarterPlayer.StarterPlayerScripts.UIController` → `isSmallScreen` → `Viewport.X < Theme.Breakpoints.SmallWidth`.
- `StarterGui.ConfiguracoesUI.ConfigLogic` → `if isMobile then openBtn.Visible = false` + `Icon.new():setLabel("Config")`.
- `StarterPlayer.StarterPlayerScripts.EnviaDevice` → `ev:FireServer(detectDevice())`.
- `ServerScriptService.LS` → `ev_device.OnServerEvent` → `plr.leaderstats.Dispositivo.Value = icon`.

## Links

[[Menus]] · [[HUD]] · [[Configurações]] · [[Rádio]] · [[Loja e Gamepasses]] · [[Fluxos de Interface]]
