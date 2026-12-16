---
tags: [interface, hud]
status: parcial
---

# HUD

## Identificação

- **Objetivo:** elementos de interface exibidos durante o jogo (dinheiro, kill feed, cursor, HUDs de sistemas como ACS, prisão e heist), com ordem de exibição e adaptação responsiva centralizadas no `UIController`.
- **Localização (instâncias):**
  - `StarterGui.EconomiaGUI.MainScript` (HUD de dinheiro + popup de códigos)
  - `StarterGui.KillFeedGUI.KillFeedClient` (feed de mortes)
  - `StarterGui.CustomCursorGUI.CursorHandler` (cursor customizado)
  - `StarterPlayer.StarterPlayerScripts.UIController` (ordem, tema, área segura, escala)
  - `StarterPlayer.StarterPlayerScripts.DeathCameraTween` (câmera de morte)
  - HUDs gerados em runtime por outros sistemas: `PrisaoOficialGui`, `PrisaoPresoGui`, `HeistHUD`, `HackMinigameGUI`, `AdminBarGui`, `LojaKaliGUI`, `PixGUI`, `TorreUI` e o HUD do ACS.
- **Arquivos/scripts envolvidos:** os acima + `ReplicatedStorage.UITheme`, `Workspace.TopbarPlus`.

## Funcionamento

### HUD de economia (`EconomiaGUI`)

- A `ScreenGui` é estática, mas **todo o conteúdo é criado por código**: `HUD_Economia` no canto inferior esquerdo (220×50 no desktop, 184×48 no mobile), com badge `$` dourado, `MoneyLabel` e botão `+`.
- O dinheiro vem de `plr.Economia.Dinheiro` (ValueBase criada por outro sistema) e é formatado com sufixos K/M/B/T/Qd (`fmt`); `dinheiro.Changed` atualiza.
- O botão `+` abre `Popup_Codigos` (arrastável pelo header) que envia códigos em `Eventos.ResgataCode` e escuta `Eventos.CodeResult` para feedback (`[OK]`/`[X]`).
- `ResetOnSpawn = true` → o LocalScript roda de novo a cada respawn.

### Kill feed (`KillFeedGUI`)

- `ListFrame` estático (350 px, canto superior direito) + labels criados por `KillFeedEvent.OnClientEvent(richTextMsg)`: RichText, fundo semitransparente, canto 8, alinhamento à direita, fade e `Destroy` após 6 s.
- O formato da mensagem (nomes, time, arma) é definido no servidor (`KillLogService`, fora desta área - ver [[KillLog e Billboard]]).

### Cursor (`CustomCursorGUI`)

- `CursorDot` (Frame) e `NameTag` (TextLabel); em `RenderStepped` posiciona pelo mouse, desliga o cursor padrão (`UserInputService.MouseIconEnabled = false` a cada frame) e colore:
  - branco: nada sob o mouse;
  - verde + nome: apontando para jogador do **mesmo time**;
  - vermelho: apontando para jogador de outro time (nome oculto).
- `DisplayOrder = 9999`, `ZIndexBehavior = Global`, `ResetOnSpawn = false`. Desabilitado no toque (`MobileOptimizer` e o próprio script).

### Câmera de morte (`DeathCameraTween`)

- No `Died` do Humanoid: câmera vira `Scriptable` e faz tween de 3 s para 40 studs acima do corpo (estilo Sine/Out).
- No próximo `CharacterAdded`: se a câmera ainda estiver `Scriptable`, faz tween de 1,5 s de volta para trás do novo personagem e restaura `CameraType = Custom`, `CameraSubject = humanoid`.

### Camadas, ordem e área segura (`UIController`)

O `UIController` centraliza:

- `ZIndexBehavior = Sibling` e `DisplayOrder` por tela:
  - `EconomiaGUI` 40 · `KillFeedGUI` 60 · `RadioGUI` 100 · `Loja` 110 · `Armario-Armario` 120 · `ViagemRapidaGUI` 125 · `TorreUI` 130 · `Prancheta` 140 · `ConfiguracoesUI` 150 · `HeistHUD` 200 · `LojaKaliGUI` 220 · `PixGUI` 230 · `HackMinigameGUI` 240 · `PrivateServerGui` 250 · `PrisaoOficialGui` 260 · `PrisaoPresoGui` 270 · `AdminBarGui` 300 · `MainMenu` 1000.
- Área segura: `ScreenInsets = DeviceSafeInsets`, `ClipToDeviceSafeArea = true`, `IgnoreGuiInset = false` - exceto `MainMenu` e `PrivateServerGui`.
- Tema unificado (`ReplicatedStorage.UITheme`): mapeia cores antigas para a paleta militar, fonte, cantos, strokes, scrollbars, botões com hover próprio e alvo mínimo de 44×44.
- Escala de painéis fixos de HUDs de runtime (`PrisaoOficialGui` 420×300, `PixGUI` 350×400, `HackMinigameGUI` 400×300, `LojaKaliGUI` 300×300, `AdminBarGui` 450×50 embaixo, `HeistHUD` 200×50 no canto inferior direito).

### CoreGui

- `LoadingUI` desabilita a **Backpack** até o Play (`SetCoreGuiEnabled`).
- TopbarPlus esconde/mostra a **PlayerList** conforme os ícones da barra superior (`Workspace.TopbarPlus.Icon`).
- Outros CoreGuis (chat, leaderboard) não são controlados por esta área.

## Dependências

- **Módulos utilizados:** `ReplicatedStorage.UITheme`.
- **Funções chamadas:** `TweenService`, `UserInputService:GetMouseLocation`, `RunService.RenderStepped`.
- **Eventos recebidos:** `KillFeedEvent.OnClientEvent`, `CodeResult.OnClientEvent`, `dinheiro.Changed`, `Humanoid.Died`, `CharacterAdded`, `PlayerGui.ChildAdded/DescendantAdded`, `ViewportSize`.
- **Eventos enviados:** `ResgataCode:FireServer`.
- **Dados consumidos:** `plr.Economia.Dinheiro`, mensagens de kill, posição do mouse.
- **Dados produzidos:** labels do kill feed, HUD de dinheiro, cursor.

## Integrações

- **Sistemas relacionados:** [[Economia]] (dinheiro), [[KillLog e Billboard]] (conteúdo do kill feed), [[ACS - HUD]] (HUD de armas), [[Prisão]] (GUIs de prisão), [[Heist Joalheria]] (HUD do heist), [[Mobile]], [[Menus]].
- **Como se comunicam:** ValueObjects em `plr.Economia`, RemoteEvents `KillFeedEvent`, `ResgataCode`/`CodeResult`, `Heist_*`; GUIs em `PlayerGui`.
- **O que acontece se a dependência falhar:** sem `plr.Economia.Dinheiro` o `EconomiaGUI` trava no `WaitForChild`; sem `KillFeedEvent` o feed fica vazio; sem `UIController` as telas mantêm a ordem/tema originais.

## Implementação

- **Funções importantes:** `fmt`, `makeDraggableByHeader`, `showFeedback` (economia); `styleObject`, `hookButton`, `adaptRuntimeScreen`, `fitFixedPanel` (UIController).
- **Variáveis relevantes:** `managedScreens`, `displayOrders`, `colorMap`, `isMobile` (Economia).
- **Estruturas de dados:** tabela nome→DisplayOrder; tabela de cores antigas→tema.
- **Algoritmos:** formatação numérica por potência de mil; mapeamento de cor por chave `"r,g,b"`.
- **Regras de negócio:** HUD de economia sempre visível; kill feed expira em 6 s; cursor diferencia aliado/inimigo.
- **Limitações conhecidas:**
  - O `UIController` estiliza telas inteiras em todo `DescendantAdded` - custo contínuo em GUIs muito dinâmicas.
  - Não há suporte a gamepad nos HUDs.
  - O cursor customizado roda `RenderStepped` mesmo com o menu aberto, e seta `MouseIconEnabled` todo frame.
  - Dois sistemas de hover coexistem (`UIController.hookButton` e `UniversalHoverEffect`), podendo duplicar efeitos.
  - O HUD do ACS e os HUDs de prisão/heist não foram analisados em profundidade nesta área (ver documentos próprios).

## Estado

**Parcialmente implementado / funcional.** Os HUDs principais (economia, kill feed, cursor, câmera de morte) existem e funcionam; a padronização visual é feita por cima de várias GUIs legadas, e não há um framework único de HUD. Muitos HUDs são estáticos no StarterGui (mas desenhados por código), outros inteiramente de runtime.

## Rastreabilidade

- `StarterGui.EconomiaGUI.MainScript` → `local dinheiro = eco:WaitForChild("Dinheiro")` e `moneyLabel.Text = "$" .. fmt(valor)`.
- `StarterGui.KillFeedGUI.KillFeedClient` → `KillFeedEvent.OnClientEvent:Connect` → `task.delay(6, ...)`.
- `StarterGui.CustomCursorGUI.CursorHandler` → `RunService.RenderStepped` → `UserInputService.MouseIconEnabled = false`.
- `StarterPlayer.StarterPlayerScripts.DeathCameraTween` → `humanoid.Died:Connect` → `camera.CameraType = Enum.CameraType.Scriptable`.
- `StarterPlayer.StarterPlayerScripts.UIController` → `displayOrders` → `KillFeedGUI = 60` etc.
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)`.

## Links

[[Menus]] · [[Mobile]] · [[Configurações]] · [[Economia]] · [[KillLog e Billboard]] · [[ACS - HUD]] · [[Prisão]] · [[Heist Joalheria]] · [[Fluxos de Interface]]
