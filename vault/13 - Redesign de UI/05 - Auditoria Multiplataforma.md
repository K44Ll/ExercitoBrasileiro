---
agente: Rafael Sato
papel: Multiplatform & Accessibility Specialist
rodada: 1
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
data: 2026-12-16
status: concluído (somente leitura)
---

# 05 - Auditoria Multiplataforma e Acessibilidade

Auditoria do estado atual das GUIs do **Exército Brasileiro [EB]** sob a ótica de PC, mobile, console (gamepad) e acessibilidade. Rodada 1 = **somente leitura**: nada foi editado no jogo. O simulador de dispositivo do Studio foi usado para medir layouts e depois restaurado (`StopSimulationAsync`, orientação de volta para paisagem).

## 1. Método e confiança dos dados

- **Propriedades**: lidas via `execute_luau` no DataModel de Edição (StarterGui, ReplicatedStorage.ACS_Engine.HUD, scripts).
- **Layout real**: Device Simulator do Studio (`StudioDeviceSimulatorService`) + leitura de `AbsolutePosition`/`AbsoluteSize` de cada elemento visível. Viewports medidos: Samsung Galaxy A06 paisagem **705×338** e retrato **359×718**, iPhone 17 Pro **750×381**, iPad Pro M5 13" **1375×1032**, Xbox One **1919×1079**, Meta Quest 3 **686×734**, VGA **639×479**.
- **Código**: leitura de todos os LocalScripts relevantes + varredura de padrões (`MouseButton1Click`, `MouseEnter`, `TouchEnabled`, `SelectionGroup`, `SelectedObject`, `PreferredInput`, `GetGuiInset`, `BindAction`).
- Os viewports do simulador são escalados pelo Studio (modo `ScaleToPhysicalSize`), então os valores em px servem para **proporção relativa**, não como pixel exato do aparelho físico. Isso não invalida os achados (a UI usa muito Offset, e qualquer viewport menor piora o overflow).

Confiança das afirmações: **[C] Confirmado** (medido/lido) · **[I] Inferido** (deduzido do código, exige playtest) · **[?] Desconhecido** (não testado).

### Escala de gravidade

| Nível | Significado |
|---|---|
| **S1** | Bloqueante: impede jogar ou usar função essencial numa plataforma |
| **S2** | Grave: função essencial difícil, escondida ou arriscada |
| **S3** | Moderado: usabilidade degradada, workaround existe |
| **S4** | Leve: polimento |

## 2. Resumo executivo

**O console (gamepad) é a plataforma mais quebrada:** o jogo é essencialmente inutilizável com controle, apesar de não ter nenhuma trava técnica. O mobile tem dezenas de alvos de toque pequenos e controles fora da tela. A acessibilidade depende de cor em estados importantes e de texto escalado sem limites.

1. **S1 - Menu inicial sem entrada no console.** `StarterPlayer.StarterPlayerScripts.LoadingUI:269` conecta o botão PLAY via `MouseButton1Click`. A documentação da Roblox define esse evento como "o mouse esquerdo do usuário" - o gamepad dispara `Activated`, não `MouseButton1Click` **[C doc / I comportamento]**.
2. **S1 - ~55 handlers de clique usam `MouseButton1Click`** em Loja, Rádio, Armário, Prancheta, Torre, Viagem Rápida, Economia, Private Server, Heist, Pix, KillFeed-adjacentes e AdminBar. Só Configurações (`ConfigLogic`), Prisão (`PrisaoClient`) e o HUD do ACS (`StatusUI.Main`) usam `Activated`.
3. **S1 - Zero navegação de gamepad desenhada.** Não há `SelectionGroup`, `GuiService.SelectedObject`, `GuiNavigation` ou `SelectionImageObject` em nenhum código do jogo (só no pacote TopbarPlus). Todos os botões têm `SelectionGroup=false` e `SelectionOrder=0`.
4. **S1 - `ButtonB` está ocupado com "Reload"** (`StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework:1098`). Nenhum menu trata `ButtonB` para fechar. O jogador de console não consegue fechar painéis pelo padrão "B = voltar".
5. **S2 - Interagir com portas só existe na tecla G** (`StarterPlayer.StarterPlayerScripts.ACS_EventHandler:495`, `CAS:BindAction("Interact", Interact, false, Enum.KeyCode.G)`). Sem bind de gamepad.
6. **S2 - Ações de personagem só no teclado**: Correr = LeftCtrl (`ACS_Framework:2366`), Levantar = X (`:2369`), Agachar = C (`:2370`), NVG = N (`:2371`), Caminhar = Z (`:2373`), modo de tiro = V (`:1104`), checar pente = M (`:1105`). Existem botões de toque para tudo isso no mobile, mas nada para console.
7. **S2 - Loja com botões de 458 px fixos dentro de colunas de 0.46 da tela.** Medido: fora da tela em Galaxy A06 paisagem, iPhone 17 Pro, Quest 3 e VGA; em retrato, 6 elementos fora (VIP, Dinheiro 2x, Rádio).
8. **S2 - RadioGUI inacessível na base no celular**: os botões Mostrar/Esconder ficam abaixo da borda inferior (y=375..410 com viewport 338). O painel tem `UIAspectRatioConstraint` 0.65 com conteúdo posicionado por Offset até y=395.
9. **S2 - Controle deslizante de volume**: 447×10 px (`ConfiguracoesUI.MainPanel.ListFrame.Volume.SliderBg`), aceito apenas `MouseButton1`/`Touch` (`StarterGui.ConfiguracoesUI.ConfigLogic:253-270`). Gamepad e teclado não ajustam volume.
10. **S2 - Três adaptadores mobile concorrentes** (`MobileOptimizer`, `MobileGuiAdapter`, `UIController`) mudam o tamanho dos mesmos painéis com `UIScale` diferentes, podendo multiplicar escalas (ex.: `Loja.Frame` pode receber `MobileAdapterScale` e `UnifiedResponsiveScale`).
11. **S2 - Contraste reprovado em botões de compra da Loja**: branco sobre `#f0b428` = **1.86:1**, branco sobre `#28c864` = **2.20:1**, branco sobre `#b446dc` = **4.33:1** (WCAG pede 4.5 para texto normal).
12. **S3 - Texto branco em botão azul selecionado do rádio = 4.32:1** e, principalmente, **estado selecionado só por cor** (`SELECTED_VOL`/`SELECTED_SPD` vs `PANEL`, `RadioGUI.GUI_RADIO.LocalScript:186-206`).

## 3. Configuração global observada

- `StarterGui.ScreenOrientation = Sensor` → o jogo aceita retrato e paisagem; nenhum layout foi desenhado para retrato (ver §10).
- As 10 ScreenGuis do StarterGui usam `IgnoreGuiInset=true`, `ScreenInsets=DeviceSafeInsets`, `ClipToDeviceSafeArea=true`, `SafeAreaCompatibility=FullscreenExtension` **[C]**. Ou seja: respeitam notch/home indicator, mas **não reservam a barra superior de CoreGui**.
- O HUD do ACS (`ReplicatedStorage.ACS_Engine.HUD.*`) usa o oposto: `IgnoreGuiInset=false`, `ScreenInsets=CoreUISafeInsets` → respeita a barra superior, mas **pode ficar sob o notch** em celulares **[C]**.
- `StarterPlayerStarterScripts.UIController:358-365` reescreve em runtime `IgnoreGuiInset=false` + `DeviceSafeInsets` para as telas gerenciadas - ou seja, **o estado salvo no Studio difere do estado em jogo** (testes em Edit mode não refletem o runtime) **[C]**.
- A `MainMenu` criada por `LoadingUI:26-31` usa `IgnoreGuiInset=true` e nada mais (fica no default `CoreUISafeInsets`, sem `ClipToDeviceSafeArea`) **[C]**.

## 4. Inventário auditado (contagens no StarterGui)

| GUI | GuiObjects | Botões | Botões Selectable | Textos | Scripts |
|---|---|---|---|---|---|
| RadioGUI | 19 | 12 | 12 | 18 | 3 |
| Armario-Armario | 7 | 3 | 3 | 4 | 2 |
| Loja | 20 | 5 | 5 | 13 | 6 |
| Prancheta | 20 | 9 | 9 | 12 | 1 |
| CustomCursorGUI | 2 | 0 | 0 | 1 | 1 |
| KillFeedGUI | 1 | 0 | 0 | 0 | 1 |
| TorreUI | 8 | 6 | 6 | 7 | 1 |
| ConfiguracoesUI | 18 | 5 | 5 | 9 | 1 |
| EconomiaGUI | 0 (criada em runtime) | - | - | - | 1 |
| ViagemRapidaGUI | 5 | 2 | 2 | 3 | 1 |

HUDs do ACS em `ReplicatedStorage.ACS_Engine.HUD`: StatusUI (com MobileUI, MobileGunUI, InteractionMenu), GPShud, CombatLog, CrossHair, TeamTagUI, DoorTag, BreachTag.

A observação positiva: **todos os botões têm `Selectable=true`** por padrão. O problema nunca é "não selecionável"; é não haver ordem, grupo ou foco gerenciado.

---

## 5. GUIs do StarterGui - auditoria por GUI

### 5.1 RadioGUI (`StarterGui.RadioGUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| PC | O painel tem largura fixa de 300 px e conteúdo em Offset: no VGA (639×479) o Play/Pause têm 112×40 e Vol 78×35; no iPad/4K o painel não cresce. | `RadioGUI.GUI_RADIO Size=0,300,0.88,0` + `Aspect=0.65` | S3 | Largura por Scale (`min(0.92, ...)`) + `UIPadding` + `UIListLayout` vertical; nada de Offset para seções. |
| Mobile | Mostrar/Esconder fora da tela (y=375..410, viewport 338). Medido também no iPhone 17 Pro (y=378..413). | Medição A06/iPhone; `BTN_MOSTRAR Pos=0.00,20,0.00,355`, `BTN_ESCONDER` idem | S2 | Reorganizar em `ScrollingFrame` vertical (ou `AutomaticCanvasSize`) para o painel caber em 338 px de altura. |
| Mobile | 11 botões visíveis abaixo de 44 px (Play/Pause 40 px de altura; Vol/Spd 35 px; Mostrar/Esconder 35 px). | Medição A06 | S3 | Altura mínima 44 (Scale + `UISizeConstraint.MinSize=44,44`). |
| Mobile | `BTN_RADIO` (50×50) é o único acesso ao rádio quando `GUI_RADIO.Visible=false`; o `MobileOptimizer` o aumenta para 65×65 depois de 1 s, mas se o script não rodar (detecção "mobile" falha em tablet com teclado) fica 50×50. | `MobileOptimizer:13` (`TouchEnabled and not KeyboardEnabled`) | S4 | Usar `PreferredInput` e `UISizeConstraint` no próprio botão (não em runtime). |
| Console | Todos os cliques via `MouseButton1Click` (8 no total) → não ativam com gamepad. | `RadioGUI.GUI_RADIO.LocalScript:170-220`, `RadioGUI.BTN_RADIO.LocalScript:66` | S1 | Trocar por `Activated` (funciona em mouse, toque e gamepad). |
| Console | 12 botões focáveis sem `SelectionGroup`/`SelectionOrder`; foco entra no painel mesmo fechado? (botões de painel invisível não recebem foco, mas o botão de abrir e os do painel aberto ficam no mesmo escopo global de seleção). | `SelectionGroup=false`, `SelectionOrder=0` em todos | S2 | `SelectionGroup` por painel + `GuiService.SelectedObject` no primeiro controle ao abrir + `ButtonB` fecha. |
| Acessibilidade | Estado de volume/velocidade só por cor (azul/roxo no selecionado). | `GUI_RADIO.LocalScript:186-206` (`SELECTED_VOL`, `SELECTED_SPD`) | S3 | Marcar o selecionado com texto ("Vol 2 ✓"), borda ou `UIStroke` além da cor. |
| Acessibilidade | Branco sobre `#5078c8` = **4.32:1** (limite 4.5). | Cálculo WCAG | S4 | Escurecer o azul de seleção ou usar texto escuro. |

### 5.2 Loja (`StarterGui.Loja`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| PC | `BTN_FECHA` 77×25 e botões de compra de 458 px fixos; em janelas < 900 px o `Economia`/`Viagem` já assumem "mobile" por largura, mas a Loja não tem layout adaptativo próprio. | Medições; `Loja.Frame.VIP.BTN_VIP_COMPRA Size=0,458,0,50` | S3 | Botões com `Size = 1,-pad`, `UIPadding`, sem Offset fixo. |
| Mobile | `Loja.Frame.RADIO.BTN_2X_COMPRA` fora da tela (458 px de largura num painel RADIO de ~330 px no iPhone). | Medição A06 (x=377..835, viewport 705), iPhone, Quest, VGA | S2 | Mesmo fix acima; usar `Size=1,-8` dentro de `UIPadding` da coluna. |
| Mobile | Retrato: 6 elementos fora (VIP, 2x, Rádio, títulos). Ex.: VIP em (35,343) 458×50 com viewport 359 de largura. | Medição A06 retrato 359×718 | S2 | Layout em coluna única com `ScrollingFrame` e `UIListLayout` quando vp.X < 600. |
| Mobile | `BTN_FECHA` 77×25 < 44. | Medição | S3 | `UISizeConstraint` 44×44 no botão. |
| Console | Compra VIP/Dinheiro 2x/Rádio e fechar via `MouseButton1Click`. | `Loja.Frame.VIP.BTN_VIP_COMPRA.VIP:24`, `...DINHEIRO2X...:24`, `...RADIO...:24`, `Loja.Frame.BTN_FECHA.LocalScript:4`, `Loja.BTN_OPENLOJA.OPENLOJA:168` | S1 | `Activated`. |
| Console | Sem `SelectionGroup`; abrir a Loja não move o foco para o botão de fechar/primeira compra. | `SelectionGroup=false` em todos | S2 | Grupo por painel + foco ao abrir. |
| Acessibilidade | Contraste dos botões de compra: **1.86:1** (VIP, `#f0b428`), **2.20:1** (2x, `#28c864`), **4.33:1** (Rádio, `#b446dc`), com texto branco. | Cálculo WCAG sobre cores literais | S2 | Texto escuro (`#111`) nesses fundos, ou escurecer 35-45% o fundo. |

### 5.3 Armario-Armario (`StarterGui.Armario-Armario`, abre com `Enabled=true`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | Botões por Scale em painel achatado: num bg de ~603×287, Fechar = 60×23 e Equipar/Adicionar = 169×34 → alturas < 44. | `bg Aspect=2.10` + `BTN_FECHA Size=0.10,0,0.08,0` | S3 | `UISizeConstraint.MinSize` 44 e/ou tamanhos em Offset para ações primárias. |
| Mobile | Mostruário (ViewportFrame) 0.64×0.68 pode dominar a tela em retrato; sem breakpoint. | `bg Mostruario Size=0.64,0,0.68,0` | S4 | Empilhar em retrato. |
| Console | Equipar/Adicionar/Fechar via `MouseButton1Click`. | `Armario-Armario.bg.UI.LocalScript:443,452,461` | S1 | `Activated`. |
| Console | 3 botões sem grupo de seleção. | `SelectionGroup=false` | S2 | Grupo do painel. |
| Acessibilidade | Hover (`MouseEnter`) usado para realce (`:298`), sem equivalente de foco. | `Armario...LocalScript:298` | S4 | Reagir a `SelectionGained`/`SelectionLost`. |

### 5.4 Prancheta (`StarterGui.Prancheta`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | `POPUP_LISTA.Aprovados` (TextBox) e `Selecao` têm largura fixa de 273 px; em retrato (359) sobram 14 px de margem e qualquer `UIPadding` estoura. | `Aprovados Size=0,273,0,80` | S3 | `Size=1,-24` com `UIPadding`. |
| Mobile | Selecionar jogador no mundo é por clique/toque no personagem. | `PranchetaManager:767-784` (só `MouseButton1` e `Touch`) | S2 | Alternativa por lista de nomes/`ProximityPrompt` para gamepad. |
| Console | 7 handlers `MouseButton1Click`. | `PranchetaManager:427,670,690,706,713,729,741` | S1 | `Activated`. |
| Console | Não há como "clicar no mundo" com gamepad (acima) → função central da Prancheta fica inacessível. | idem | S1 | Fluxo alternativo pelo gamepad. |
| Acessibilidade | Textos com `TextScaled` + `UITextSizeConstraint` variados (13..21, 12..16) → tamanhos mudam por dispositivo; mínimo 12 px é pequeno para celular. | `Prancheta.*.TextLabel [TxtCons=...]` | S4 | Fixar mínimo 14 e revisar hierarquia. |

### 5.5 TorreUI (`StarterGui.TorreUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| PC/Mobile | Painel 300×300 fixo e 6 botões de 35 px de altura. | `TorreUI.Frame Size=0,300,0,300`; medido 240×35 em todos os aparelhos | S3 | Painel responsivo + altura 44. |
| PC/Mobile | Botão X de 30×30. | `TorreUI.Frame.TextButton Size=0,30,0,30` | S3 | 44×44 mínimo. |
| Console | Escolha de tempo e fechar via `MouseButton1Click`; sem foco inicial. | `TorreClient:107,168` | S1 | `Activated` + SelectionGroup + foco. |
| Acessibilidade | Contraste do texto `#d2e6d2` sobre `#286e28` = 4.77 (OK), mas `TextSize=8` no X com `TextScaled` num botão de 30 px → ~8-10 px efetivos. | `TorreUI.Frame.TextButton TxtSize=8 Scaled=true` | S3 | "X" com 16+ px ou ícone. |

### 5.6 ConfiguracoesUI (`StarterGui.ConfiguracoesUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | Slider de volume com **10 px de altura** (447×10 no A06; 1099×10 no iPad) → quase impossível de arrastar. | Medição; `Volume.SliderBg Size=1,-30,0,10` | S2 | Trilho visual 10 px + área de toque 44 px invisível (`UISizeConstraint`/frame de hitbox). |
| Mobile | Toggle 50×26 (altura 26) e CloseBtn 40×40. | Medição em todos os aparelhos | S3 | 44×44 mínimo (hitbox). |
| Console | Slider só aceita mouse/toque → **volume inadjustável com gamepad**. | `ConfigLogic:253-270` | S2 | `SelectionGained` + D-pad esquerda/direita alterando o valor; ou um botão -/+. |
| Console | Toggles funcionam (`Activated`) mas sem feedback de foco customizado. | `ConfigLogic:195` | S3 | Estado de foco visível. |
| Acessibilidade | Toggles sem rótulo textual de estado ("Ligado/Desligado"); só posição do knob + cor. | `ConfigLogic:188-193` | S3 | Texto de estado ao lado. |
| Acessibilidade | `TextSize=8` em Toggle/Slider (scaled) e 10 px de altura → texto ilegível. | `TxtScaled=true` + altura 10/26 | S3 | Sem texto nesses controles; usar rótulo externo. |

### 5.7 ViagemRapidaGUI (`StarterGui.ViagemRapidaGUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | `BtnFechar` 30×30; `TemplateButton` (lista) 40 px de altura. | Medição; `TemplateButton Size=1,-10,0,40` | S3 | 44×44 / 44 de altura. |
| Mobile | `small` = `TouchEnabled or vp.X<900 or vp.Y<500` → um PC com janela 800×600 também recebe o layout "small". | `ViagemRapidaClient:88` | S4 | Usar `PreferredInput` + breakpoints reais. |
| Console | Lista e fechar via `MouseButton1Click`; `MouseEnter` sem equivalente. | `ViagemRapidaClient:128,228,235` | S1 | `Activated` + foco. |

### 5.8 EconomiaGUI (`StarterGui.EconomiaGUI`, UI 100% criada em runtime)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | HUD de economia ancorado no canto inferior esquerdo (220×50), **exatamente sobre o slot do GPS** (`GPShud.Frame 0.10×0.20 em y=0.80`) e sobre a área do joystick virtual. | `EconomiaGUI.MainScript:100-106` (AnchorPoint 0,1) + `HUD.GPShud.Frame Pos=0.00,0,0.80,0 Size=0.10,0,0.20,0` | S2 | Reposicionar HUD de economia (ex.: topo-esquerda) e reservar zona de polegar. |
| Mobile | Popup de códigos 280×216 ancorado embaixo à esquerda cobre quase metade da tela de um celular de 338 px de altura → bloqueia movimento enquanto aberto. | `MainScript:171-173` | S3 | Centralizar o popup (modal) e pausar/escurecer o fundo. |
| PC | `isMobile = TouchEnabled or vp.X <= 900` calculado uma vez; redimensionar a janela não reajusta. | `MainScript:10` | S4 | Escutar `ViewportSize`. |
| Console | Abrir resgatar códigos, +, fechar via `MouseButton1Click`. | `MainScript:311,319,358` | S1 | `Activated`. |

### 5.9 KillFeedGUI (`StarterGui.KillFeedGUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Mobile | `ListFrame` 350 px fixos no canto superior direito, y=10 → sob a barra superior de CoreGui no estado salvo (`IgnoreGuiInset=true`). O `UIController` corrige em runtime, mas o Studio mostra o layout sobreposto. | `ListFrame Size=0,350,0.40,0 Pos=1,-360,0,10`; `UIController:358-364` | S3 | `IgnoreGuiInset=false` desde o design; largura `min(350, 0.5*vp)`; altura por conteúdo. |
| PC/Console | Texto 14 px fixo; em 4K/TV fica pequeno; linhas de 34 px. | `KillFeedClient:9-16` | S3 | `TextScaled` com `UITextSizeConstraint` 14..22. |
| Acessibilidade | Fundo `#151d18` com transparência 0.12 sobre o mundo → contraste varia com o cenário. | `KillFeedClient:10-16` | S4 | Aumentar opacidade do fundo do feed. |

### 5.10 CustomCursorGUI (`StarterGui.CustomCursorGUI`)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| PC | Esconde o cursor do sistema (`MouseIconEnabled=false`) e desenha um ponto de 6 px atualizado em `RenderStepped`. Se o script falhar com o cursor já escondido, o jogador fica sem ponteiro. | `CursorHandler:36-43, 81` | S3 | Fallback: só esconder após o primeiro frame desenhado; reexibir em erro/`WindowFocusReleased`. |
| Console | Não desliga no gamepad: o último `LastInputType` de mouse deixa o ponto parado na tela; o `NameTag` verde (`#00ff00`) sobre o mundo = **1.37:1** no pior caso. | `CursorHandler:19-29` (`Touch` desliga, `Gamepad` não é tratado) | S3 | Desligar em `PreferredInput == Gamepad`. |
| Mobile | OK: desabilita no toque e no `LastInputTypeChanged`. | `CursorHandler:6-9,20-22` | - | - |
| Acessibilidade | `RenderStepped` contínuo para mover 2 Frames (custo por frame). | `CursorHandler:81` | S4 | Usar `GetPropertyChangedSignal`/`InputChanged` do mouse. |

### 5.11 MainMenu (criada por `LoadingUI` em runtime)

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Console | **PLAY e CRÉDITOS via `MouseButton1Click`** → não há como entrar no jogo com gamepad. | `LoadingUI:269,288,293` | S1 | `Activated`; focar PLAY automaticamente (`GuiService.SelectedObject`). |
| Mobile | `creditsPanel` 420×220 fixo → estoura em retrato (359). `closeCredits` 38×34. | `LoadingUI:169,211` | S3 | Painel `0.9×0.5` com max size + botão 44. |
| Mobile | `buttonHolder` 280×132 fixo: ok em 359, apertado em aparelhos de 320. | `LoadingUI:125` | S4 | Scale com `UISizeConstraint`. |
| Acessibilidade | Botões têm `AutoButtonColor=true` (bom para mouse) mas nenhum estado de foco próprio. | `LoadingUI:143` | S4 | - |

### 5.12 GUIs de runtime restantes

`PrivateServerGui` (PrivateServerClient), Prisão (`PrisaoOficialGui`/`PrisaoPresoGui`), Heist, Pix, LojaKali, HackMinigame e AdminBar são criadas em runtime e não puderam ser medidas em Edit mode (§11). Da leitura do código:

| Plataforma | Problema | Evidência | Gravidade | Correção recomendada |
|---|---|---|---|---|
| Console | `PrivateServerGui`: 10 `MouseButton1Click` (criar, entrar, copiar código, fechar). | `StarterPlayerScripts.PrivateServerClient:346-748` | S1 | `Activated`. |
| Console | Heist: 5 `MouseButton1Click` (hack submit, comprar/vender Kali). | `HeistClientSystem:216-269` | S1 | `Activated`. |
| Console | Pix: 2 `MouseButton1Click` (enviar, fechar). | `PixClientSystem:107-113` | S1 | `Activated`. |
| Console | AdminBar: alternância por tecla P (não existe no console); o botão de toque só existe em `isTouchOnly`. | `AdminBarClient:164-181` | S3 (staff) | Botão de toque também em console, ou bind de gamepad. |

## 6. HUDs do ACS (`ReplicatedStorage.ACS_Engine.HUD`)

| GUI | Plataforma | Problema | Evidência | Gravidade | Correção |
|---|---|---|---|---|---|
| StatusUI (todas) | Mobile/PC | `ScreenInsets=CoreUISafeInsets` + `IgnoreGuiInset=false` → respeita a barra superior mas fica sob o notch em celulares com recorte. | Propriedades lidas | S3 | `DeviceSafeInsets` + `ClipToDeviceSafeArea`. |
| StatusUI.MainFrame / GunHUD | PC/4K | Ancorados em `1.00,0.80` com `0.09×0.19` e `Aspect=1.0`: ~63×63 px no celular, ~173×173 px em 1080p e ~346×346 px em 4K - o ícone de status é pequeno para leitura à distância de TV e minúsculo no celular. | `MainFrame Size=0.09,0,0.19,0` | S3 | `UIScale` por breakpoint / tamanho mínimo em Offset. |
| StatusUI.MobileUI | Mobile | Vários alvos < 44 px em telefone pequeno: Sprint/Crouch/Uncrouch usam 0.10-0.12 de uma tela de 338 de altura → 34-40 px; PeekLeft/Right 40×40 fixos. | `MobileUI.* Size=0.10-0.12` com `Aspect=1` | S3 | `UISizeConstraint.MinSize=44` nos botões. |
| StatusUI.MobileUI | Mobile | `ALT` 58×58 fica em `1.00,-18` (colado na borda direita) → sob o home indicator/notch em paisagem. | `ALT Pos=1.00,-18,1.00,-214` | S3 | Margem de safe area. |
| StatusUI.MobileUI / MobileGunUI | Mobile | Sobreposição provável com `MainFrame` (0.91-1.0 × 0.80-1.0) e `Uncrouch` (0.96-1.08 × 0.70-0.82). | Geometria | S4 [I] | Reservar zonas (esquerda/direita/inferior). |
| StatusUI.InteractionMenu | Console | Botões usam `Activated` (bom), mas sem `SelectionGroup` e sem foco ao abrir; o menu fica no centro. | `StatusUI.Main:106-254`; `SelectionGroup=false` | S2 | Grupo + foco no primeiro item + B fecha. |
| GPShud | Mobile | `Frame 0.10×0.20` no canto inferior esquerdo → mesmo lugar do HUD de economia e do joystick. | `GPShud.Frame Pos=0.00,0,0.80,0` | S2 | Mover GPS para canto superior esquerdo. |
| CombatLog | Mobile | `HUD 0.35×0.45` fixo no centro e `Close` 0.10×0.10 → em telefone o botão de fechar fica com ~25×15 px. | `CombatLog.HUD Size=0.35,0,0.45,0`; `HUD.Close Size=0.10,0,0.10,0` | S3 | Min 44 px. |
| CrossHair | Todas | Miras de 1-6 px (padrão de mira), ok; `AlwaysOnTop=true` e `MaxDistance=inf`. | Propriedades | S4 | - |
| TeamTagUI / DoorTag / BreachTag | Todas | `AlwaysOnTop=true`, `MaxDistance=inf` → tags através de paredes/em qualquer distância; poluição visual e perda de leitura. | Propriedades | S3 | `MaxDistance` finito + `AlwaysOnTop` seletivo. |

## 7. Input e navegação (transversal)

| Plataforma | Problema | Evidência | Gravidade | Correção |
|---|---|---|---|---|
| Console | **Nenhuma** `SelectionGroup` no jogo; todos os botões `SelectionGroup=false`, `SelectionOrder=0`, espalhados por ~8 ScreenGuis habilitadas ao mesmo tempo. | Varredura de propriedades + `script_grep SelectionGroup` (só TopbarPlus) | S1 | `SelectionGroup` por painel; `NextSelectionUp/Down/Left/Right` onde a ordem geométrica não serve. |
| Console | Nenhum código define `GuiService.SelectedObject` ao abrir um painel → o foco permanece no botão que abriu, ou no primeiro selecionável arbitrário. | `script_grep SelectedObject` (só TopbarPlus/sleitnick) | S2 | Helper `openPanel(): GuiService.SelectedObject = panel_first_button`. |
| Console | `ButtonB` = Reload de arma; nenhum menu escuta B para fechar. | `ACS_Framework:1098` | S1 | Remover B do Reload (usar só R) e tratar B para fechar o painel ativo. |
| Console | `MouseButton1Click` em ~55 pontos (ver §2). | Varredura de Source | S1 | Migrar para `Activated`. |
| Mobile | Detecção de plataforma por `TouchEnabled and not KeyboardEnabled` em 10 scripts; só `Data.LocalScript` usa `PreferredInput`. Tablets com teclado e híbridos (Surface) são classificados como "PC". | `MobileOptimizer:13`, `MobileGuiAdapter:8`, `UIController:298-305`, `Economia:10`, `Viagem:88`, `Prancheta:11`, `CursorHandler:6`, `AdminBar:164`, `ACClientSignals:233` | S3 | Um módulo único `Platform` baseado em `UserInputService.PreferredInput`. |
| Mobile/PC | Hover usado como único feedback de pressionar: `AutoButtonColor=false` em `UniversalHoverEffect:26` e `UIController:165` e as mudanças só ocorrem em `MouseEnter/Leave/Down/Up`. No gamepad não há hover nem down/up de mouse → botão sem feedback de pressionar; no toque o overlay pode ficar preso em 0.85 de transparência. | `UniversalHoverEffect:53-67`, `UIController:170-191` | S3 | Usar `Activated`/`SelectionGained`/`InputBegan` e restaurar `AutoButtonColor` ou desenhar estado por `InputChanged`. |
| PC | Arrastar painéis só funciona com mouse/toque; no console não há como reposicionar painéis que abriram sobre outros elementos. | `DragScript` (Loja/Rádio/Armário) - só `MouseButton1`/`Touch` | S4 | Botão "restaurar posição" universal. |

## 8. Adaptação de layout (transversal)

| Plataforma | Problema | Evidência | Gravidade | Correção |
|---|---|---|---|---|
| Mobile/PC | **Três adaptadores** mudam os mesmos painéis: `MobileOptimizer` (StarterGui), `MobileGuiAdapter` e `UIController` (StarterPlayerScripts). | Ver §2 | S2 | Um adaptador único (`UIController`), e remover `MobileOptimizer`/`MobileGuiAdapter`. |
| Mobile | `UIScale` duplicado possível no mesmo painel: `MobileAdapterScale` + `UnifiedResponsiveScale` se multiplicam. O `MobileGuiAdapter` só zera a escala quando `Size.X.Scale > 0.5`, condição que o `UIController` muda em runtime → corrida. | `MobileGuiAdapter:25-70`, `UIController:307-343` | S2 | Uma única `UIScale` nomeada por painel. |
| Mobile | `MobileOptimizer` reescreve `UIAspectRatioConstraint.AspectRatio` (propriedade de design) para "fixar o ratio no tamanho aplicado". | `MobileOptimizer:36-42` | S3 | Não mutar constraint; usar `UISizeConstraint`/layout. |
| Mobile | `MobileOptimizer` cresce qualquer TextButton com Offset < 44 para 48×48 **sem reposicionar** → pode gerar sobreposição. | `MobileOptimizer:185-193` | S3 | Hitbox invisível (`UISizeConstraint`) em vez de mudar o visual. |
| Todas | Uso massivo de `TextScaled=true` sem `UITextSizeConstraint` (Rádio, Loja, Torre, Armário, HUD) → tamanho de texto inconsistente entre aparelhos. | Crawl de propriedades | S3 | `TextScaled` + `UITextSizeConstraint` sempre juntos. |
| Todas | `ScreenOrientation=Sensor` mas nenhum layout para retrato; em retrato a Loja tem 6 elementos fora e a Prancheta usa larguras fixas de 273 px. | Medição A06 retrato | S2 | Ou `LandscapeSensor`, ou desenhar retrato. |

## 9. Acessibilidade

| Item | Problema | Evidência | Gravidade | Correção |
|---|---|---|---|---|
| Contraste | Botões de compra Loja: 1.86 / 2.20 / 4.33. | Cálculo WCAG | S2 | Texto escuro ou fundo mais escuro. |
| Contraste | Cursor NameTag verde puro sobre o mundo (1.37 contra branco puro). | `CustomCursorGUI.NameTag TextColor=00ff00` | S3 | Fundo semi-opaco atrás do texto e cor melhor. |
| Contraste | Rádio "Vol 2" selecionado branco sobre azul = 4.32. | Cálculo | S4 | Escurecer azul. |
| Cor como única informação | Volume/velocidade selecionados no rádio só por cor. | `RadioGUI.GUI_RADIO.LocalScript:186-206` | S3 | Rótulo/check/borda. |
| Cor como única informação | Equipes (Vermelho/Verde/Azul/Amarelo) identificadas só por cor nos botões do InteractionMenu. | `HUD.StatusUI.InteractionMenu.Equipes.*` | S3 | Ícone + texto. |
| Texto | TextSize=8 em X de Torre/Viagem; 10 no slider; 14 fixo em KillFeed; `TextScaled` sem limite em vários. | Crawl | S3 | Mínimo 14 px para texto de leitura; 16-18 para TV. |
| Hierarquia | Títulos de painel com 18-54 px `Scaled`, corpo com 14-16 `Scaled` - mas botões e corpo têm fontes sem peso consistente (Gotham/GothamBold/GothamBlack alternados por script). | Crawl + scripts | S4 | Tokens de tipografia (Marcela/Luna). |
| Foco | Sem estado de foco customizado; depende do retângulo padrão do Roblox. | §7 | S3 | `SelectionImageObject`/estado visual próprio. |
| Movimento | Tweens de painel inteiro (`fadeOutAndDestroy`, `MainMenu`) sem opção de reduzir movimento. | `LoadingUI:249-267` | S4 | Respeitar preferência de acessibilidade (tween curto). |

## 10. Matriz de medições por dispositivo (elementos visíveis no spawn)

| GUI | A06 705×338 | iPhone 17 Pro 750×381 | iPad M5 1375×1032 | Xbox 1919×1079 | Quest 3 686×734 | VGA 639×479 | A06 retrato 359×718 |
|---|---|---|---|---|---|---|---|
| RadioGUI | fora: 3 · <44: 11 | fora: 2 · <44: 11 | <44: 11 | <44: 11 | <44: 11 | <44: 11 | <44: 11 |
| Loja | fora: 2 · <44: 1 | fora: 2 · <44: 1 | <44: 1 | <44: 1 | fora: 2 · <44: 1 | fora: 2 · <44: 1 | **fora: 6** · <44: 1 |
| TorreUI | <44: 6 | <44: 6 | <44: 6 | <44: 6 | <44: 6 | <44: 6 | <44: 6 |
| ConfiguracoesUI | <44: 4 · 10px de altura | <44: 4 | <44: 4 | <44: 4 | <44: 4 | <44: 4 | <44: 4 |
| ViagemRapidaGUI | <44: 1 | <44: 1 | <44: 1 | <44: 1 | <44: 1 | <44: 1 | <44: 1 |
| KillFeedGUI | OK | OK | OK | OK | OK | OK | OK |

"fora" = elemento visível com retângulo além do viewport; "<44" = GuiButton com um lado < 44 px. Armário e Prancheta ficam com a ScreenGui desabilitada no spawn e não entram na matriz (análise estática em §5.3/§5.4).

## 11. O que NÃO pôde ser testado (registro explícito)

- **Playtest / jogo rodando**: a Rodada 1 é somente leitura e não houve autorização de playtest. Tudo que depende de `PlayerGui`, `AbsolutePosition` em runtime, `CoreGui`, joystick virtual e criação dinâmica de UI fica marcado como **[I]**.
- **Gamepad físico / GuiNavigation**: não há controle conectado. O comportamento "ButtonA em botão selecionado dispara `Activated` e não `MouseButton1Click`" está confirmado pela documentação, mas a navegação prática (ordem de foco entre 8 ScreenGuis abertas) precisa de playtest.
- **GUIs criadas em runtime**: MainMenu, EconomiaGUI, Prisão, Heist, Pix, LojaKali, HackMinigame, PrivateServerGui, AdminBar, InteractionMenu (estados abertos) - lidas no código, não medidas.
- **HUDs do ACS**: ficam em ReplicatedStorage e não são renderizados em Edit mode; tamanhos relativos foram lidos, mas overlap/posição em tela não foram medidos.
- **Controles de toque do mobile** (`PlayerGui.Mobile`, MobileUI/MobileGunUI em jogo): só existem em runtime.
- **Contraste após o tema em runtime**: `UIController` remapeia cores por `colorMap`; o contraste real em jogo pode diferir das cores literais calculadas aqui.
- **4K/TV** (só 1920×1080 foi simulado) e distância de sofá - inferência apenas.
- **VR/Quest**: apenas o layout em Edit mode foi medido; conforto em VR não foi avaliado.
- **Notch/recorte real**: só as propriedades (`ScreenInsets`, `ClipToDeviceSafeArea`) foram inspecionadas, não um aparelho físico.
- **Daltonismo**: nenhuma simulação formal; a dependência "só por cor" foi avaliada estaticamente.
- **Leitor de tela / acessibilidade assistiva**: a Roblox não expõe suporte a leitores de tela do sistema; não há o que testar hoje, mas o tema deve constar como limitação de plataforma.

## 12. Recomendações priorizadas (para as próximas rodadas)

1. **(S1)** Migrar **todos** os `MouseButton1Click` para `Activated` - especialmente `LoadingUI` (PLAY) e Loja/Rádio/Armário/Torre/Viagem/Economia/PrivateServer/Heist/Pix.
2. **(S1)** Desenhar navegação de gamepad: `SelectionGroup` por painel, `GuiService.SelectedObject` ao abrir/fechar, `ButtonB` fecha (e tirar B do Reload), indicador de foco próprio.
3. **(S1)** Cobrir as ações sem bind de gamepad: Interagir (G), Correr (LeftCtrl), Agachar/Levantar (C/X), NVG (N), Firemode (V), pente (M), e o "clicar no mundo" da Prancheta.
4. **(S2)** Layout responsivo de verdade: eliminar Offsets fixos grandes (458 px da Loja, 273 px da Prancheta, 300 px do Rádio/Torre), usar Scale + `UIPadding` + `UIListLayout` + `UISizeConstraint`, e desenhar o retrato (ou forçar paisagem).
5. **(S2)** Unificar os adaptadores mobile em um só e trocar a detecção para `PreferredInput`.
6. **(S2)** Alvos de toque: hitbox mínima 44×44 (inclusive slider de volume, toggles, X de 30 px, botões de 35 px do rádio).
7. **(S2)** Safe area: uma regra única (`DeviceSafeInsets` + `ClipToDeviceSafeArea` + `IgnoreGuiInset=false`) para StarterGui **e** HUD do ACS, com o menu principal incluído.
8. **(S2)** Contraste dos botões coloridos da Loja e remover estados só por cor (rádio, equipes, toggles).
9. **(S3)** Reorganizar HUD: GPS/economia/joystick no mesmo canto; tags de mundo com `MaxDistance`; texto com `UITextSizeConstraint`.
10. **(S4)** Cursor customizado: fallback seguro, desligar no gamepad, atualizar por evento em vez de `RenderStepped`.

## 13. Evidências rápidas (caminhos para consulta)

- `StarterPlayer.StarterPlayerScripts.LoadingUI:269` - `playButton.MouseButton1Click`
- `StarterGui.RadioGUI.GUI_RADIO.LocalScript:170-220` - 8 `MouseButton1Click`
- `StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA.VIP:24` - compra via `MouseButton1Click`
- `StarterGui.ConfiguracoesUI.ConfigLogic:253-270` - slider mouse/toque
- `StarterPlayer.StarterPlayerScripts.ACS_EventHandler:495` - `Interact` só em G
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework:1098` - `ButtonB` = Reload
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework:2366-2376` - binds só de teclado
- `StarterPlayer.StarterPlayerScripts.UIController:158-192` - `AutoButtonColor=false` + hover
- `StarterPlayer.StarterPlayerScripts.UniversalHoverEffect:53-67` - hover sem checar toque
- `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter:25-70` - UIScale concorrente
- `StarterGui.MobileOptimizer:13,36-42,185-193` - detecção por TouchEnabled, muta AspectRatio, cresce botões
- `StarterGui.CustomCursorGUI.CursorHandler:19-43,81` - cursor escondido, RenderStepped
- `StarterGui.Prancheta.PranchetaManager:767-784` - seleção no mundo só mouse/toque

---

# Implementação - Rodada 4

> [!info] Escopo
> Implementação de input multiplataforma, navegação por gamepad, slider acessível, área segura e responsividade sobre o redesign da Luna ([[06 - Redesign por GUI]]). **Sem redesenho visual**, **sem playtest**, **sem git**. Toda edição foi feita no Studio (`f4086611-5482-4136-b54c-4a6a44edff81`) e todo script alterado foi verificado com `loadstring`.

## I1. Resumo das entregas

| Entrega | Estado |
|---|---|
| Input unificado (`MouseButton1Click` → `Activated`) | **0 restantes** no código do jogo |
| Navegação por gamepad (`UINavigation`) | Módulo novo + **13** pontos de `attach` |
| Slider de volume por gamepad/teclado | Implementado (`bindSlider`) |
| Área segura | `CoreUISafeInsets` em todas as UIs interativas |
| Adaptadores mobile ativos | **1** (`UIController`) |
| Botões com lado < 44 px no `StarterGui` | **0** (medido no Device Simulator) |
| `loadstring` | **24/24 OK** |
| Playtest | **Não executado** (QA fará) |

## I2. Novo módulo compartilhado: `ReplicatedStorage.UINavigation`

ModuleScript `UINavigation` v1.0.0, cliente, com tokens de `UITheme` (nunca cores fixas).

| API | Comportamento |
|---|---|
| `attach(panel, options)` | Ordena os botões do painel pela posição visual (`SelectionOrder`), cria o anel de foco (`UIStroke` "FocusRing" = `UITheme.Colors.Focus`, 2 px) por `SelectionGained`/`SelectionLost`, agrupa o painel (`GuiService:AddSelectionParent` + `SelectionGroup=true`), define o foco inicial **somente no gamepad**, restaura o foco anterior ao fechar, rola `ScrollingFrame` até o item selecionado e fecha com **ButtonB** (via `ContextActionService` na prioridade 3000) ou **Escape**. Pilha de painéis: B fecha o mais recente. |
| `bindSlider(guiObject, options)` | D-pad ←/→, setas, A/D, PageUp/PageDown, Home/End quando o objeto está selecionado; `SelectionBehaviorLeft/Right = Stop` para o D-pad não escapar do slider. |
| `markOverlay(button)` | Tira overlays de clique da navegação (`Selectable=false`). |

O bind de ButtonB usa prioridade alta e **só consome o B enquanto um painel está aberto** - o "Reload" do ACS (também em ButtonB) continua funcionando fora dos menus. Nada foi removido do ACS.

Snapshot: `game-source/ReplicatedStorage/UINavigation.lua` - **byte a byte idêntico ao Studio** (9.433 bytes).

## I3. O que mudou por GUI

| GUI | Mudanças de input/navegação/acessibilidade | Evidência no código |
|---|---|---|
| **RadioGUI** | 8 `MouseButton1Click` → `Activated` (`BTN_RADIO` + 7 no painel); `UINavigation.attach(GUI_RADIO)` (B/Escape fecham, foco no gamepad, anel de foco). | `StarterGui.RadioGUI.GUI_RADIO.LocalScript`, `...BTN_RADIO.LocalScript` |
| **Loja** | Abrir, compras (VIP/Dinheiro 2x/Rádio) e fechar → `Activated`; `attach` no `Frame` com `onClose` que fecha o painel (e deseleciona o ícone TopbarPlus). | `Loja.BTN_OPENLOJA.OPENLOJA`, `Loja.Frame.*.BTN_*` |
| **Armário** | 4 handlers → `Activated`; `attach(bg)` com fechamento pelo B → `ScreenGui.Enabled = false`. | `Armario-Armario.bg.UI.LocalScript` |
| **Torre** | Fechar e botões de tempo → `Activated`; `attach(Frame)`; botões clonados entram na ordem por `DescendantAdded`. | `TorreUI.TorreClient` |
| **Viagem Rápida** | 2 handlers → `Activated`; `attach(MainFrame)`; detecção de layout "small" passa a usar `PreferredInput` (em vez de `TouchEnabled`). | `ViagemRapidaGUI.MainFrame.ViagemRapidaClient` |
| **Economia** | 3 handlers → `Activated`; `attach` no popup de códigos; HUD mobile movido do canto inferior esquerdo (joystick) para o superior esquerdo; `isMobile` por `PreferredInput`. | `EconomiaGUI.MainScript` |
| **Configurações** | Slider com `bindSlider` (D-pad/setas/teclado); `attach(MainPanel)`; `UIAspectRatioConstraint` legado removido (em retrato o painel virava 323×179). | `ConfiguracoesUI.ConfigLogic` |
| **Prancheta** | 7 handlers → `Activated`; painel 310×470 fixo → `0.9×0.9` + `UISizeConstraint 280×300…360×520` centralizado; botões do cabeçalho/rodapé em 44×44; popup 340×400 → `0.9×0.9` + constraint; **captura no mundo por ButtonY no gamepad** (mira no centro); `attach` no painel e no popup. | `Prancheta.PranchetaManager` |
| **Cursor** | Desliga no gamepad (inclusive no início) e devolve o cursor do sistema; continua desligado no toque. | `CustomCursorGUI.CursorHandler` |
| **HUD ACS** | GPS e Esquadrão saem do canto inferior esquerdo (joystick/HUD de dinheiro) para o superior esquerdo; `ClipToDeviceSafeArea` nos `ScreenGui`s. | `ACS_Engine.HUD.GPShud` |
| **Menu principal** | PLAY/CRÉDITOS/FECHAR → `Activated`; `attach` no holder e nos créditos; `CoreUISafeInsets` + `ClipToDeviceSafeArea`. Ordem de foco corrigida ao abrir créditos. | `StarterPlayerScripts.LoadingUI` |
| **Servidor privado** | 10 handlers → `Activated`; `attach` no painel e no popup; overlays fora da navegação; `CoreUISafeInsets`. | `StarterPlayerScripts.PrivateServerClient` |
| **Heist / Pix / AdminBar / CombatLog / Recrutamento** | `MouseButton1Click` → `Activated` (sem `attach` de navegação nesta rodada). | scripts correspondentes |

## I4. Input unificado - detalhes

- Todos os ~55 handlers de UI migrados para `Activated` (funciona com mouse, toque e gamepad). Mantido `MouseButton1Click` **apenas** em `Workspace.TopbarPlus` (pacote de terceiros que já trata touch/gamepad internamente).
- Hover (`MouseEnter`/`MouseLeave`) **não foi removido**: é realce visual de mouse; no gamepad o papel é do anel de foco. `UniversalHoverEffect` agora ignora o hover quando não há mouse.
- `AutoButtonColor=false` + hover eram o único feedback de pressionar; o anel de foco do `UINavigation` cobre o gamepad.

## I5. Área segura

Regra única aplicada: `ScreenInsets = CoreUISafeInsets`, `IgnoreGuiInset = false`, `ClipToDeviceSafeArea = true`.

- `UIController.applySafeArea` passou a usar **CoreUISafeInsets** (antes forçava `DeviceSafeInsets` em runtime, divergindo do que estava salvo no Studio).
- Exceções documentadas: `CustomCursorGUI` (mantém `DeviceSafeInsets` + `IgnoreGuiInset=true` de propósito - o ponteiro usa coordenadas do mouse e mudar o inset desalinharia o cursor), fade da Viagem Rápida (`ScreenGui` fullscreen), `TopbarPlus` (pacote) e `SoftShutdown` (tela cheia de desligamento).
- HUD do ACS (`StatusUI`, `GPShud`, `CombatLog`) agora com `ClipToDeviceSafeArea`.

## I6. Responsividade e mobile

- **Adaptadores consolidados**: `StarterGui.MobileOptimizer` e `StarterPlayerScripts.MobileGuiAdapter` foram desabilitados (`Enabled = false`); `UIController` é o único adaptador ativo. Os scripts continuam no lugar para reversão.
- Medições no Device Simulator (Galaxy A06 705×338 e retrato 359×718, iPad, Xbox):
  - `StarterGui`: **0** botões com lado < 44 px e **0** elementos fora da tela nas GUIs habilitadas (Rádio, Loja, Torre, Config, Viagem, KillFeed, Economia).
  - `ConfiguracoesUI.MainPanel`: 420×320 em paisagem / 323×560 em retrato; slider 356×44; toggle 84×44.
  - `TorreUI`, `ViagemRapidaGUI`, `Loja`, `RadioGUI`: sem overflow após o redesign da Luna.
- **Não alterado**: `Prancheta.POPUP_LISTA` estático (larguras fixas de 273 px) - é escondido em runtime pelo `PranchetaManager`; o painel realmente usado foi tornado responsivo.

## I7. Snapshots em `game-source/`

| Situação | Arquivos |
|---|---|
| **Byte-exatos com o Studio** | `ReplicatedStorage/UINavigation.lua`, `StarterGui/Loja/BTN_OPENLOJA/OPENLOJA.lua`, `StarterGui/ConfiguracoesUI/ConfigLogic.lua` |
| Sincronizados por substituição textual (contêm as mudanças desta rodada) | `RadioGUI/GUI_RADIO`, `RadioGUI/BTN_RADIO`, `Armario-Armario/bg/UI`, `Loja/Frame/{VIP,DINHEIRO2X,RADIO,BTN_FECHA}`, `TorreUI/TorreClient`, `ViagemRapidaGUI/MainFrame/ViagemRapidaClient`, `Prancheta/PranchetaManager`, `EconomiaGUI/MainScript`, `StarterPlayerScripts/{LoadingUI,HeistClientSystem,PixClientSystem,AdminBarClient,UniversalHoverEffect,UIController}`, `CustomCursorGUI/CursorHandler`, `ACS_Engine/HUD/CombatLog/CLS`, `Gd/Recrutamento/LocalScript` |
| Pendentes | `EconomiaGUI/MainScript` ainda carrega a paleta da Rodada 3 (snapshot antigo); `PrivateServerClient` não tinha snapshot e não foi criado nesta rodada |

## I8. Pendências (não feitas nesta rodada)

- **HUD do ACS**: alvos < 44 px (MobileUI ≈ 34-40 px em telefones pequenos; `CombatLog.Close` ≈ 25×15), `TextScaled` sem `UITextSizeConstraint`, tags de mundo com `AlwaysOnTop`/`MaxDistance` infinitos - lote do HUD (Luna).
- **Binds de gameplay no gamepad**: Interagir (G), Correr (LeftCtrl), Agachar/Levantar (C/X), NVG (N), modo de tiro (V), checar pente (M), zero (colchetes) continuam só no teclado (fora do escopo de UI; o mobile tem botões próprios).
- Heist, Pix, Recrutamento e CombatLog só com `Activated` - sem `UINavigation.attach`.
- Hover-only continua em Torre/Viagem/Rádio/Loja/Armário (realce de mouse; o foco do gamepad usa o anel).
- Arrastar painéis só com mouse/toque.
- Escape é tecla reservada da Roblox: pode abrir o menu do sistema junto com o fechamento do painel.

## I9. O que NÃO pôde ser testado

- **Playtest e gamepad físico** (nenhum controle conectado): navegação D-pad, anel de foco, fechamento por B/Escape e o slider por D-pad precisam de QA com controle real.
- Semântica de `SelectionGroup`/`AddSelectionParent` (se o foco fica de fato preso ao painel) - precisa de gamepad.
- Mobile em aparelho físico (viewports do simulador são escalados pelo Studio).
- HUD do ACS e GUIs criadas em runtime em jogo (MainMenu, Prisão, Heist, Pix, LojaKali, Hack, PrivateServer, AdminBar, InteractionMenu).
- VR/Quest e contraste após o repaint do `UIController`.

## I10. Verificação executada

| Verificação | Resultado |
|---|---|
| `loadstring` nos 23 scripts alterados + `UINavigation` | **24/24 OK** |
| Smoke test de `attach`/`bindSlider`/`markOverlay` (ScreenGui temporária, destruída) | **OK** |
| `MouseButton1Click` restante no código do jogo | **0** |
| Chamadas `UINavigation.attach` | **13** |
| Botões < 44 px no `StarterGui` (A06 paisagem/retrato) | **0** |
| Elementos fora da tela nas GUIs habilitadas | **0** |

## I11. Correções pós-QA (Rodada 4.1)

> Correções sobre os achados do QA pós-redesign ([[07 - Relatório de QA]] §8): QA-49, QA-50, QA-47 e QA-46. QA-43 foi apenas documentado (ver abaixo). Sem playtest e sem git; verificação por `loadstring` e smoke test do módulo.

| QA | Problema | Correção aplicada | Arquivos | Estado |
|---|---|---|---|---|
| **QA-49** (S4) | Conexões de `SelectionGained`/`SelectionLost` fora da tabela `connections`; `destroy()` não as desconectava; `bindSlider` nunca era desconectado. | `destroy()` agora desconecta todas as conexões (inclusive por botão), remove `SelectionGroup`, zera `SelectionOrder`, apaga o atributo `UINavigationHooked` e destrói o `FocusRing` que nós criamos; `close()`/`destroy()` chamam `GuiService:RemoveSelectionGroup` (a API correta - antes era `RemoveSelectionParent`, que não existe). `bindSlider` virou binding com ciclo de vida: desconecta quando o painel fecha e reconecta ao abrir; o handle devolve `disconnect()`. | `ReplicatedStorage.UINavigation` | **Corrigido** |
| **QA-50** (S3) | `UIController.hookButton` adiciona hover em botões que já têm hover próprio (Torre/Viagem/Rádio/Loja/Armário). | Convenção de atributo `CustomHover`: os dois sistemas genéricos (`UIController` e `UniversalHoverEffect`) ignoram o botão no hook **e** dentro dos handlers `MouseEnter`/`MouseLeave` (cobre marcação tardia). Os scripts com hover próprio marcam seus botões: Torre, Viagem, Economia, Prancheta, Armário e Servidor Privado. | `UIController`, `UniversalHoverEffect`, `TorreClient`, `ViagemRapidaClient`, `MainScript` (Economia), `PranchetaManager`, `Armario UI LocalScript`, `PrivateServerClient` | **Corrigido** |
| **QA-47** (S3) | Escape não fechava painéis (a engine marca o evento como processado ao abrir o menu da Roblox). | O handler de Escape agora **ignora `gameProcessedEvent`** e não bloqueia por `GuiService.MenuIsOpen`; foi adicionado um fallback em `GuiService.MenuOpened` (se o menu abrir antes do evento, o painel do topo fecha). `ButtonB` continua no `ContextActionService` (prioridade 3000): só consome o B quando há painel aberto e, com o menu da Roblox aberto, deixa o B para o menu. `ContextActionService` **não** é usado para Escape (tecla reservada). | `ReplicatedStorage.UINavigation` | **Corrigido no código** (validação em playtest pendente) |
| **QA-46** (S4) | Botões de item do Armário com 269×42. | Altura 42 → **44 px** (`button.Size = UDim2.new(1, -10, 0, 44)`). | `StarterGui.Armario-Armario.bg.UI.LocalScript` | **Corrigido** |
| **QA-43** (S2) | `require(UITheme)` falha em thread sandboxed nos billboards do Armário no mundo. | **Não editado**: são 24 cópias de `Armario-armario.Part.Script` no Workspace, arquivos diferentes do `StarterGui.Armario-Armario.bg.UI.LocalScript` que eu edito - o Davi está investigando. Sugestão registrada: `pcall` no require com paleta de fallback, ou rodar o script em contexto não-sandboxed. | - | **Documentado** (fora do meu arquivo) |

**Pendentes do QA não incluídos nesta rodada**: QA-45 (painel da Prancheta em y=-17 no viewport de 497), QA-44 (guard de nil no `fmt` da Economia), QA-48 (persistência do `__sessionLock`), QA-01/02/03 (HUD do ACS) e QA-06 (GPS por frame).

### Verificação pós-QA

| Verificação | Resultado |
|---|---|
| `loadstring` nos 23 scripts + `UINavigation` | **24/24 OK** |
| Smoke test do `UINavigation` atual (attach → close → destroy): atributo limpo, `SelectionOrder=0`, `FocusRing` removido, `SelectionGroup=false`, slider desconectado | **OK** |
| `RemoveSelectionParent` restante no módulo | **0** (usa `RemoveSelectionGroup`) |
| `RemoveSelectionGroup` no módulo | **1** (close) + **1** (destroy) |
| Snapshots sincronizados nesta rodada | `UINavigation`, `UIController`, `UniversalHoverEffect`, `TorreClient`, `ViagemRapidaClient`, `MainScript` (Economia), `PranchetaManager`, `Armario UI`; `PrivateServerClient` continua sem snapshot |
| Playtest / gamepad físico | **Não executado** |

> [!note] Cache de módulos no Studio
> Durante a verificação, `require(UINavigation)` devolveu a versão anterior porque o Studio mantém o ModuleScript em cache na sessão. O smoke test final carrega a fonte atual com `loadstring(module.Source)()` - é essa fonte que roda num playtest novo.

## I12. Correções QA - Rodada 4.2 (input/acessibilidade)

> Fechamento de pendências do QA (§8 do [[07 - Relatório de QA]]) no Studio atual (`0fe4df79-…`). Sem playtest; verificação por `loadstring` (27/27 OK) e smoke test do `UINavigation` (fonte atual via `loadstring`).

| QA | Problema | Correção | Arquivos | Estado |
|---|---|---|---|---|
| **QA-01** (S1) | `InteractionMenu` inacessível em PC/console. | Bind real via `ContextActionService`: **LeftAlt** (teclado) + **ButtonY** (gamepad) na ação `EB_InteractionMenu`; `InteractionMenuKey` passou de `Unknown` para `LeftAlt`; `UINavigation.attach` no `InteractionMenu` (anel de foco, ordem visual, **B fecha**); submenus que aparecem depois (equipes, tratar, etc.) entram na ordem porque o `UINavigation` agora atualiza a ordem quando um botão muda de `Visible`. | `ACS_Engine.HUD.StatusUI.Main`, `ACS_Engine.GameRules.Config`, `ReplicatedStorage.UINavigation` | **Corrigido no código** - abrir/fechar precisa de playtest com gamepad |
| **QA-02** (S2) | Botão Rappel sem remote. | O botão só aparece se `Evt.Rappel` existir (`hasRappel` no laço `RenderStepped`); o handler continua avisando. | `StatusUI.Main` | **Mitigado** |
| **QA-03** (S2) | Botão Ombro sem ação. | `Ombro.Visible` nunca mais fica `true` (ação comentada). | `StatusUI.Main` | **Mitigado** |
| **QA-06** (S2) | GPS destrói e clona blips a cada frame. | Os laços de limpeza só destroem um blip/membro quando o jogador **saiu** do jogo; os existentes são reaproveitados e apenas reposicionados. | `ACS_Engine.HUD.GPShud.GPS` | **Corrigido** |
| **QA-44** (S4) | `fmt(nil)` estoura em `math.floor`. | **Nada a corrigir**: a fonte atual já usa `math.floor(tonumber(n) or 0)` - único `math.floor` do script, com guard. | `StarterGui.EconomiaGUI.MainScript` | **Já estava corrigido** |
| **QA-45** (S3) | Painel da Prancheta cortado no topo (y=-17). | `UISizeConstraint.MaxSize.Y` de 520 → **440** no painel principal. | `StarterGui.Prancheta.PranchetaManager` | **Mitigado** - confirmar em playtest |
| **QA-43** (S2) | `require(UITheme)` falha em thread sandboxed no Armário do mundo. | **Causa raiz confirmada no DataModel**: os 5 Models `Armario-armario` (e 2 Unions de bandeira) têm `Sandboxed = true`; scripts descendentes herdam a thread sandboxed, e `UITheme.Sandboxed = false`. **É comportamento real, não do harness de teste.** Não editei os scripts (Davi investiga): proposta registrada em §I12.1. | `Workspace.*.Armario-armario` (Models) | **Documentado** - correção combinada com Davi |
| **QA-31** (S2) | `AntiCheatClient` trava esperando módulos inexistentes. | Verificado de novo: `ReplicatedStorage.AntiCheatConfig` e `AntiCheatRemote` continuam **nil**. Fora da área de UI - precisa do Heitor/Davi. | - | **Pendente** (não é minha área) |
| **QA-08** (S4) | Botão de anexos da arma responde só a `TouchTap`. | `TouchTap` → `Activated` (cobre toque, mouse e gamepad). | `ACS_Engine.HUD.StatusUI.MobileGunUI.Attachments.AttachmentList` | **Corrigido** |

### I12.1 Proposta para o QA-43 (Davi)

Escolher uma das opções:

1. **Recomendada**: `Sandboxed = false` nos Models `Armario-armario` do mundo (o armário não precisa de sandbox) - resolve o `require` de uma vez.
2. Manter o sandbox e trocar `require(UITheme)` por `pcall(require, UITheme)` com paleta de fallback local (aceita o risco de cores divergentes).
3. Rodar o billboard num script fora do container sandboxed (ex.: um único LocalScript no `StarterPlayerScripts` que monta as Billboards).

### I12.2 Verificação da Rodada 4.2

| Verificação | Resultado |
|---|---|
| `loadstring` em 27 scripts/módulos (23 de UI + `StatusUI.Main`, `GameRules.Config`, `GPS` + `UINavigation`) | **27/27 OK** |
| Smoke test do `UINavigation` (refresh por visibilidade de submenu, `destroy` limpando atributo/grupo/anel, slider com ciclo de vida) | **OK** |
| Snapshot `UINavigation` × Studio | **Idêntico: 11.909 bytes** |
| Snapshots patchados nesta rodada | `UINavigation`, `StatusUI/Main`, `GameRules/Config`, `GPShud/GPS`, `PranchetaManager`, `MobileGunUI/Attachments/AttachmentList` |
| Playtest / gamepad físico | **Não executado** |

> [!note] Studio ocupado
> Parte da rodada aconteceu com o Studio em **Play mode** por outro agente; nada foi editado nesse período. As edições foram feitas antes e depois, em Edit mode, no id atual `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`.

---

Relacionado: [[Brief do Redesign]] · [[Equipe de Revisão]] · [[Home]]
