---
tags: [eb, ui, inventario, redesign]
status: rodada-1
autor: Heitor Braga
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 02 - Inventário de GUIs

> [!info] Escopo e método
> Inventário **somente leitura** do DataModel aberto no Roblox Studio (`Exército Brasileiro [EB]`, placeId `121821352024962`, universeId `10150560129`), em modo **Edit**, em 2026-12-16.
> Ferramentas: `search_game_tree` (filtros `ScreenGui`, `SurfaceGui`, `BillboardGui`, `LayerCollector`) e `execute_luau` puro apenas para enumerar propriedades, árvores e fontes de script. **Nada foi alterado no jogo.**
> A fonte de verdade é o Studio ao vivo. A pasta `game-source/` do repositório é um snapshot e só foi usada como referência cruzada.

> [!warning] Convenções deste documento
> - **[Confirmado]** - observado diretamente no DataModel ou no código-fonte do script.
> - **[Inferido]** - dedução a partir da estrutura/código, ainda não testada em playtest.
> - **[Desconhecido]** - não foi possível determinar na Rodada 1 (exige playtest ou informação externa).
> - Caminhos citados seguem `Serviço.GUI.Elemento.Script`.

---

## 1. Números do inventário

| Métrica | Valor |
| --- | --- |
| `LayerCollector`s no DataModel (Edit) | **68** |
| ... que pertencem ao jogo | **42** |
| ... que são CoreGui ou janelas de plugins do Studio (fora do escopo) | 26 |
| `ScreenGui` estáticas do jogo | **13** (10 em `StarterGui` + 3 no ACS HUD) |
| `BillboardGui` estáticas do jogo | **4** (ACS HUD) |
| `SurfaceGui` estáticas do jogo | **25** (6 miras de arma + 19 sinais no mundo) |
| `ScreenGui` criadas em runtime por scripts | **12** |
| GUIs de mundo criadas em runtime (identidades) | **4** (PlayerTag, ArmarioUI, Hitmarker, projétil) |
| Outros collectors de runtime | TopbarPlus (2+ ScreenGuis), HD Admin |
| `LocalScript`s dentro de `StarterGui` | **19** (18 dentro de GUIs + `MobileOptimizer` solto) |
| `GuiObject`s estáticos do jogo | **423** (StarterGui 100 · ACS HUD 292 · miras 12 · sinais 19) |

**Leitura dos números:** o projeto tem ~42 GUIs estáticas do jogo + ~18 identidades de GUI criadas em runtime ≈ **60 identidades de GUI**. O número "68 LayerCollectors" do briefing anterior inclui 26 GUIs que são do Studio/CoreGui/plugins e não fazem parte do jogo.

---

## 2. Mapa por serviço

| Serviço / local | GUIs estáticas | GUIs em runtime | Natureza |
| --- | --- | --- | --- |
| `StarterGui` | 10 `ScreenGui` | - | 10 GUIs de jogo entregues ao jogador |
| `ReplicatedStorage.ACS_Engine.HUD` | 3 `ScreenGui` + 4 `BillboardGui` | 2+ clonadas para `PlayerGui` pelo ACS | HUD de combate de terceiros (ACS) |
| `ReplicatedStorage.ACS_Engine.AttModels` | 6 `SurfaceGui` | - | Miras de armas (sightmarks) |
| `Workspace` | 19 `SurfaceGui` | 1+ `SurfaceGui` (TorreServer), 5 `BillboardGui` ArmarioUI, `PlayerTag`, hitmarkers, projéteis | Sinais/decoração e UI de mundo |
| `StarterPlayer.StarterPlayerScripts` | - | 12 `ScreenGui` | Menus, HUDs, prisão, heist, admin, PIX, servidor privado, recrutamento |
| `Workspace.TopbarPlus` | - | `TopbarStandard` / `TopbarCentered` | Framework de barra superior (ícones) |
| `Workspace.HD Admin` | - | `HDAdminInterface` | Admin de terceiros |
| `ReplicatedStorage.Gd.*` (tools) | - | `RecrutamentoGUI` | GUI criada por ferramenta |
| `ServerScriptService` | - | `SoftShutdownUI` | Tela de shutdown |

---

## 3. Tabela mestra - GUIs estáticas

### 3.1 `StarterGui` - 10 `ScreenGui`

Todas usam `IgnoreGuiInset = true`, `ScreenInsets = DeviceSafeInsets` e `DisplayOrder = 0` (exceto o cursor), com `DisplayOrder` real reatribuído em runtime pelo `UIController`.

| # | GUI | Enabled | DisplayOrder | ResetOnSpawn | ZIndex | GuiObjects | Papel | Controladores principais |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| S1 | `Armario-Armario` | false | 0 | false | Sibling | 7 | Armário de equipamentos/acessórios | `bg.UI.LocalScript`, `AbreGUI`, `ArmarioEvent` |
| S2 | `ConfiguracoesUI` | true | 0 | false | Sibling | 18 | Painel de configurações (toggles, volume) | `ConfigLogic` |
| S3 | `CustomCursorGUI` | true | **9999** | false | **Global** | 2 | Cursor customizado + nametag | `CursorHandler` |
| S4 | `EconomiaGUI` | true | 0 | true | Sibling | **0** | Economia/códigos (UI construída em runtime) | `MainScript` |
| S5 | `KillFeedGUI` | true | 0 | false | **Global** | 1 | Feed de kills | `KillFeedClient` |
| S6 | `Loja` | true | 0 | true | Sibling | 20 | Loja (VIP, 2x dinheiro, rádio) | 6 LocalScripts |
| S7 | `Prancheta` | false | 0 | true | Sibling | 20 | Prancheta de recrutamento/aprovação | `PranchetaManager` |
| S8 | `RadioGUI` | true | 0 | true | Sibling | 19 | Player de rádio | 3 LocalScripts |
| S9 | `TorreUI` | true | 0 | false | **Global** | 8 | Curso da torre | `TorreClient` |
| S10 | `ViagemRapidaGUI` | true | 0 | false | Sibling | 5 | Menu de viagem rápida | `ViagemRapidaClient` |

### 3.2 `ReplicatedStorage.ACS_Engine.HUD` - 7 GUIs (HUD de combate)

| # | GUI | Classe | Enabled | DisplayOrder | ResetOnSpawn | Insets | ZIndex | GuiObjects | Papel |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| H1 | `StatusUI` | ScreenGui | true | 1 | true | CoreUISafeInsets | Global | **262** | HUD principal: vida, fome/sede, arma, interação, crosshair, controles mobile |
| H2 | `GPShud` | ScreenGui | true | 2 | true | CoreUISafeInsets | Global | 13 | Radar/GPS + esquadrão |
| H3 | `CombatLog` | ScreenGui | true | 5 | false | CoreUISafeInsets | Sibling | 6 | Log de combate |
| H4 | `CrossHair` | BillboardGui | true | - | - | - | - | 5 | Crosshair dinâmico |
| H5 | `BreachTag` | BillboardGui | true | - | - | - | - | 2 | Indicador de breaching em portas |
| H6 | `DoorTag` | BillboardGui | true | - | - | - | - | 2 | Tag de porta |
| H7 | `TeamTagUI` | BillboardGui | **false** | - | - | - | - | 2 | Tag de equipe sobre jogadores (`MaxDistance = 0`) |

`StatusUI` concentra 262 dos 292 `GuiObject`s do HUD e contém sub-HUDs: `MainFrame`, `GunHUD`, `InteractionMenu`, `InteractionMouse`, `Crosshair`, `MobileUI`, `MobileGunUI`, `Old` (legado oculto), `Efeitos`, `Frame` (fome/sede), `Supressao`.

### 3.3 `ReplicatedStorage.ACS_Engine.AttModels` - 6 `SurfaceGui` (miras)

| # | Caminho | Elementos | Observação |
| --- | --- | --- | --- |
| A1 | `ACS_Engine.AttModels.Acog.SightMark.SurfaceGui` | `Border(ImageLabel)` + mira | Template repetido |
| A2 | `ACS_Engine.AttModels.Aimpoint.SightMark.SurfaceGui` | idem | Template repetido |
| A3 | `ACS_Engine.AttModels.EOTech.SightMark.SurfaceGui` | idem | Template repetido |
| A4 | `ACS_Engine.AttModels.PM II.SightMark.SurfaceGui` | idem | Template repetido |
| A5 | `ACS_Engine.AttModels.Reflex.SightMark.SurfaceGui` | idem | Template repetido |
| A6 | `ACS_Engine.AttModels.TA33 Acog.SightMark.SurfaceGui` | idem | Template repetido |

### 3.4 `Workspace` - 19 `SurfaceGui` (sinais no mundo)

| # | Caminho | Elementos | Papel |
| --- | --- | --- | --- |
| W1 | `Workspace.Kit-Obby.Passou-torre.SurfaceGui` | `Fundo(Frame)` | Aviso "passou" do obby |
| W2-W9 | `Workspace.PRISAO.CellPlaque_1..8.SignGui` | `Label(TextLabel)` | Placas das celas |
| W10 | `Workspace.PRISAO.InspectionDeskSign.SignGui` | `Label` | Sinal da mesa de inspeção |
| W11 | `Workspace.PRISAO.MainSign.SignGui` | `Label` | Sinal principal da prisão |
| W12 | `Workspace.PRISAO.WarningSign_1.SignGui` | `Label` | Aviso |
| W13 | `Workspace.PRISAO.WarningSign_2.SignGui` | `Label` | Aviso |
| W14-W17 | `Workspace.Parkour 1..4.Passou-parkourN.SurfaceGui` | `Fundo(Frame)` | Aviso "passou" dos parkours |
| W18-W19 | `Workspace.Torre 1..2.Passou-torreN.SurfaceGui` | `Fundo(Frame)` | Aviso "passou" das torres |

Os sinais `Passou-*` são atualizados em runtime por `ServerScriptService.TorreServer` (`setupSurfaceGui`/`updateSurfaceGui`), que cria o `SurfaceGui` se não existir.

---

## 4. GUIs criadas em runtime (`PlayerGui`)

> [!note] Por que importam
> Em modo Edit essas GUIs **não existem** no DataModel: são construídas em código por `LocalScript`s. Quem procura "todas as GUIs" só no Explorer encontra 10, quando o jogador vê ~22.

| # | GUI | Criador | DisplayOrder (criador → UIController) | Elementos principais | Dependências |
| --- | --- | --- | --- | --- | --- |
| R1 | `MainMenu` | `StarterPlayerScripts.LoadingUI` | 1000 → 1000 | Fundo gradiente + vinheta, título, subtítulo, barra de progresso, botões PLAY/CRÉDITOS, painel de créditos | `LoadingFinished`, `MainMenuEvent`, `MainMenuService`, `leaderstats.Patente/Ready` |
| R2 | `PrisaoOficialGui` | `StarterPlayerScripts.PrisaoClient` | 50 → 260 | Overlay, painel 420×300, barra superior, lista de alvos, botões confirmar/cancelar | `PrisaoRemotes.*` |
| R3 | `PrisaoPresoGui` | `StarterPlayerScripts.PrisaoClient` | 100 → 270 | Barra superior 80px "VOCÊ ESTÁ PRESO", motivo, countdown | `UpdateCountdown`, `LiberarPreso` |
| R4 | `HeistHUD` | `StarterPlayerScripts.HeistClientSystem` | 100 → 200 | Frame 200×50 "💎 Joias: N" | `Heist_HUD`, `Heist_Notification`, ... |
| R5 | `HackMinigameGUI` | `StarterPlayerScripts.HeistClientSystem` | 100 → 240 | Frame 400×300, timer, anagrama, input, submit | `Heist_HackStart`, `Heist_HackSubmit` |
| R6 | `LojaKaliGUI` | `StarterPlayerScripts.HeistClientSystem` | 100 → 220 | Frame 300×300, venda de joias | `Heist_SellJewels` |
| R7 | `PixGUI` | `StarterPlayerScripts.PixClientSystem` | 110 → 230 | Frame 350×400, título, input de nome/valor, confirmação | [Desconhecido] no inventário de remotes |
| R8 | `AdminBarGui` | `StarterPlayerScripts.AdminBarClient` | padrão → 300 | Barra inferior de comandos (só admins) | `AdminEvent` |
| R9 | `PrivateServerGui` | `StarterPlayerScripts.PrivateServerClient` | padrão → 250 | `CanvasGroup` MainPanel, overlay, popup, TopbarPlus "Privado" | `ReplicatedStorage.PrivateServer.Config` |
| R10 | `RecrutamentoGUI` | `ReplicatedStorage.Gd.Recrutamento.LocalScript` (tool) | padrão (não gerenciada) | Frame 400×500, título "SCRIPT DE RECRUTAMENTO" | **Ausente** de `UIController` e de `ACClientSignals.GUI_ALLOWLIST` |
| R11 | `ViagemTransition` | `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient` | 999 | Fade full-screen durante teleporte | `ViagemRapidaEvent` |
| R12 | `SoftShutdownUI` | `ServerScriptService.SoftShutdown` | 99999 | Tela cheia "Por favor, aguarde..." | Shutdown do servidor |

### 4.1 GUIs de mundo criadas em runtime

| # | GUI | Criador | Papel | Observações |
| --- | --- | --- | --- | --- |
| M1 | `PlayerTag` (BillboardGui) | `ServerScriptService.Billboard` | Nome/patente sobre a cabeça | `MaxDistance = 100`, `AlwaysOnTop = true` |
| M2 | `ArmarioUI` (BillboardGui) | `Workspace.Build-EB.Armario-armario.Part.Script` **e 4 cópias** (`Base-PE`, `Base-CIE`, `Base-BAC`, `Base-FE`) | Placa "Armário" sobre o armário | Código idêntico duplicado em 5 bases; `MaxDistance = 20` |
| M3 | Hitmarker (BillboardGui) | `ReplicatedStorage.ACS_Engine.Modules.Hitmarker` | Feedback de acerto | Transiente, criado por tiro |
| M4 | BillboardGui de projétil | `StarterPlayerScripts.ACS_EventHandler` / `StarterCharacterScripts.ACS_Client.ACS_Framework` | Rastro de bala | Transiente |

### 4.2 Frameworks de terceiros com UI

| # | Framework | Local | Papel | Observações |
| --- | --- | --- | --- | --- |
| F1 | **TopbarPlus** | `Workspace.TopbarPlus` | Barra superior de ícones | Cria `TopbarStandard`, `TopbarCentered` e containers "Clipped". Ícones do jogo: `Privado` (order 1), `📻 Rádio` (3), `🛒 Loja` (4), `Config` (5) |
| F2 | **HD Admin** | `Workspace.HD Admin` | Interface de admin | Cria `HDAdminInterface`; ignorada pelo UIController e pelo MobileOptimizer |
| F3 | **ACS Engine HUD** | `ReplicatedStorage.ACS_Engine.HUD` | HUD de combate | Clonado para `PlayerGui` por `ACS_Framework`; subsistema visual próprio |
| F4 | **Roblox CoreGui / plugins do Studio** | `CoreGui`, `PluginGuiService` | Fora do escopo do jogo | 26 collectors observados e excluídos |

---

## 5. Fichas detalhadas - `StarterGui`

### S1. `Armario-Armario`
- **Caminho:** `StarterGui.Armario-Armario` (`ScreenGui`, Enabled = false, ResetOnSpawn = false).
- **Papel:** armário de acessórios/fardas; aberto por `ProximityPrompt` dos armários no mundo.
- **Elementos:** `bg(Frame)` → `TextLabel`, `UI(ScrollingFrame)`, `BTN_FECHA`, `BTN_EQUIPA`, `BTN_ADD`, `Mostruario(ViewportFrame)`.
- **Scripts:** `bg.DragScript` (drag genérico), `bg.UI.LocalScript` (15.684 chars).
- **Eventos/dependências:** `ArmarioEvent:FireServer("Equip"/"Add"/"Sync")` e `ArmarioEvent.OnClientEvent`; `ReplicatedStorage.Character` (acessórios/fardas); `player.AutoEquip`; `AbreGUI` escuta os prompts.
- **Plataformas:** todas; adaptado no mobile por `MobileOptimizer`, `MobileGuiAdapter` e `UIController`.
- **Problemas:** `Enabled=false` é o único modelo de fechamento; `UI` cresce por código sem virtualização; `DragScript` duplicado com o da Loja/Rádio.

### S2. `ConfiguracoesUI`
- **Caminho:** `StarterGui.ConfiguracoesUI` (`ScreenGui`, Enabled = true).
- **Elementos:** `OpenConfigBtn`, `MainPanel` (Visible = false) → `Title`, `CloseBtn`, `ListFrame` (toggles AutoJJS/Radios, slider de volume).
- **Scripts:** `ConfigLogic` (8.589 chars).
- **Dependências:** `Icon.new()` do TopbarPlus (ícone "Config", order 5); `PlayerScripts.Data.OnMobile`.
- **Problemas:** botão aberto na tela **e** ícone na topbar ao mesmo tempo (duas entradas); painel com `Visible=false` dentro de ScreenGui `Enabled=true`.

### S3. `CustomCursorGUI`
- **Caminho:** `StarterGui.CustomCursorGUI` (`ScreenGui`, DisplayOrder 9999, ZIndexBehavior Global).
- **Elementos:** `CursorDot(Frame)`, `NameTag(TextLabel)` (Visible = false).
- **Scripts:** `CursorHandler`.
- **Plataformas:** PC; desabilitada no mobile por `StarterGui.MobileOptimizer`.
- **Problemas:** `DisplayOrder` máximo e `ZIndex Global`; conflita com o cursor nativo do Roblox; sem fallback para gamepad.

### S4. `EconomiaGUI`
- **Caminho:** `StarterGui.EconomiaGUI` (`ScreenGui`, Enabled = true, ResetOnSpawn = true).
- **Elementos:** **nenhum estático** - 16 `Instance.new` no `MainScript` constroem a UI em runtime.
- **Scripts:** `MainScript` (12.253 chars).
- **Dependências:** `player.Economia.Dinheiro`; `Eventos.ResgataCode` e `Eventos.CodeResult` - **ambos não existem no DataModel** (`ReplicatedStorage.Eventos` não os contém). [Confirmado]
- **Problemas:** GUI invisível no Explorer; usa `Draggable = true` (API obsoleta); remotes ausentes = fluxo de resgate de código quebrado ou morto. [Inferido: quebrado]

### S5. `KillFeedGUI`
- **Caminho:** `StarterGui.KillFeedGUI` (`ScreenGui`, ZIndexBehavior Global).
- **Elementos:** `ListFrame(Frame)` (entradas criadas em runtime).
- **Scripts:** `KillFeedClient`.
- **Dependências:** `Eventos.KillFeedEvent.OnClientEvent(richTextMsg)`.
- **Problemas:** `RichText` com texto vindo do servidor - precisa de filtro/sanitização (verificar na Rodada 3); sem âncora responsiva própria (depende do `UIController`).

### S6. `Loja`
- **Caminho:** `StarterGui.Loja` (`ScreenGui`, ResetOnSpawn = true).
- **Elementos:** `BTN_OPENLOJA(TextButton)` → `TextLabel`; `Frame` (Visible = false) → `VIP`, `DINHEIRO2X`, `RADIO`, `BTN_FECHA`, `LojaTitle`.
- **Scripts (6):** `BTN_OPENLOJA.OPENLOJA`, `Frame.DragScript`, `Frame.VIP.BTN_VIP_COMPRA.VIP`, `Frame.DINHEIRO2X.BTN_2X_COMPRA.DINHEIRO2X`, `Frame.RADIO.BTN_2X_COMPRA.RADIO`, `Frame.BTN_FECHA.LocalScript`.
- **Dependências:** TopbarPlus (ícone "🛒 Loja", order 4); `PlayerScripts.Data.OnMobile`; `MarketplaceService` (inferido nos scripts de compra).
- **Problemas:** 6 scripts para uma GUI; compras embutidas em GUIs em vez de serviço central; duas entradas (botão + topbar).

### S7. `Prancheta`
- **Caminho:** `StarterGui.Prancheta` (`ScreenGui`, Enabled = false, ResetOnSpawn = true).
- **Elementos:** `Fundo(ScrollingFrame)`, `BTN_Lista`, `Limpa`, `ListaPainel` (Visible=false, com `Confirmar`), `POPUP_LISTA` (Visible=false) → `Aprovados(TextBox)`, `Selecao`, `Click`, `ExportFrame` (Visible=false) → `BtnRecrutamento`, `BtnPracas`, `BtnGraduados`, `ResultBox`, `BtnClose`.
- **Scripts:** `PranchetaManager` (25.726 chars, 787 linhas - a maior GUI do projeto).
- **Dependências:** `ServerScriptService.LS` → `EnviarDevice`; tool `ReplicatedStorage.Gd.Prancheta` faz `PlayerGui.Prancheta.Enabled = true/false`.
- **Problemas:** monolito de 787 linhas; `Enabled` alternado por ferramenta externa; `ExportFrame` com `TextBox` de resultado (não copiável por padrão? verificar).

### S8. `RadioGUI`
- **Caminho:** `StarterGui.RadioGUI` (`ScreenGui`, ResetOnSpawn = true).
- **Elementos:** `BTN_RADIO` (**Visible = false**) → `TextLabel`; `GUI_RADIO` (Visible = false) → `Title`, `TextBox`, `BTN_PLAY`, `BTN_PAUSE`, `BTN_VOL1-3`, `BTN_SPD1-3`, `BTN_MOSTRAR`, `BTN_ESCONDER`, `BTN_FECHA`.
- **Scripts:** `BTN_RADIO.LocalScript` (TopbarPlus), `GUI_RADIO.LocalScript` (player de rádio), `GUI_RADIO.DragScript`.
- **Dependências:** `Eventos.RadioAction` (`Play`, `Pause`, `Volume`, `Speed`, `Show`, `Hide`); `player.Radio` (gamepass); TopbarPlus.
- **Problemas:** botão próprio escondido - só abre pela topbar; `TextBox` de ID sem validação visível no cliente (servidor valida? verificar).

### S9. `TorreUI`
- **Caminho:** `StarterGui.TorreUI` (`ScreenGui`, ZIndexBehavior Global).
- **Elementos:** `Frame` (Visible = false) → `TextLabel` + 6 `TextButton`.
- **Scripts:** `TorreClient`.
- **Dependências:** `ReplicatedStorage.TorreEvent`; `ServerScriptService.TorreServer` (curso, sinais `SurfaceGui`).
- **Problemas:** botões sem nomes semânticos (`TextButton` × 6); lógica de curso acoplada ao servidor.

### S10. `ViagemRapidaGUI`
- **Caminho:** `StarterGui.ViagemRapidaGUI` (`ScreenGui`).
- **Elementos:** `MainFrame` (Visible = false) → `Title`, `BtnFechar`, `ListFrame(ScrollingFrame)` com `TemplateButton`.
- **Scripts:** `MainFrame.ViagemRapidaClient`.
- **Dependências:** `Eventos.ViagemRapidaEvent`; `Workspace.Viagem Rapida`; cria `ViagemTransition` durante o teleporte.
- **Problemas:** lista construída por clonagem de template; depende de pasta no Workspace.

---

## 6. Fichas detalhadas - subsistemas de HUD

### H1. `StatusUI` (ACS)
- **Caminho:** `ReplicatedStorage.ACS_Engine.HUD.StatusUI` → clonado para `PlayerGui` por `StarterCharacterScripts.ACS_Client.ACS_Framework:166`.
- **Elementos (nível 2):** `Supressao`, `OmbroTexto`, `MainFrame` (Vest, Helm, Status, Poses), `Frame` (Fome, Sede, Oxygen), `Efeitos` (Oxigen, Aim, Health, Suppress, LowHealth), `GunHUD` (Bullets, Ammo, Att, ...), `InteractionMenu` (Breach, Equipes, Fortify, Interagir, Ombro, Porta, Rappel, Tratar, Fechar, FLM), `InteractionMouse`, `Crosshair`, `GrenadeForce`, `MobileUI` (Crouch, Sprint, Uncrouch, NightVision, Peek, GrenadeKnife, ...), `MobileGunUI` (Aim, Reload, Fire, Firemode, Attachments, ...), `Old` (legado oculto).
- **Scripts:** `Stances`, `FomeSede`, `Main` (LocalScripts), `InteractionMenu.LocalScript`, `MobileUI.GrenadeKnife.ActivateCircle.LocalScript`, `MobileGunUI.Fire.ActivateCircle.LocalScript`, `MobileGunUI.Attachments.AttachmentList`, mais `GPShud.GPS` e `CombatLog.CLS`.
- **Dependências:** `ACS_Engine.Events` (22 remotes/RemoteFunctions), `GameRules.Config`, `Modules` (Hitmarker, Spring, Thread, Utilities), `ACS_Server`.
- **Plataformas:** `MobileUI`/`MobileGunUI` só aparecem em touch (`OnMobile` em `StarterPlayerScripts.Data`); restante em todas.
- **Problemas:** HUD, controles mobile e menus de interação no mesmo `ScreenGui` de 262 elementos; `ZIndexBehavior Global`; tema próprio (não usa `UITheme`); `Old` é lixo legado oculto; nomes em inglês misturados com `Fome`, `Sede`, `OmbroTexto`.

### H2. `GPShud`
- `Frame(ImageLabel)` com radar (`MinhaVisao`, `RosaDosVentos`, blips) + `Squad` (Esquadrão, Membros).
- Script: `GPS`. `DisplayOrder = 2`, Z Global.
- Problema: `FriendBlip`/`FoeBlip`/`Exemplo` ficam ocultos por padrão e são clonados; tamanho fixo em offset.

### H3. `CombatLog`
- `HUD(Frame)` → `List(ScrollingFrame)`, `Close(ImageButton)`, `TextButton`; `Fx(LogText)`; `Refresh(BindableEvent)`.
- Script: `CLS`. `DisplayOrder = 5`, Z Sibling.
- Problema: lista recriada a cada refresh (`Destroy` + clone) - custo em combate intenso.

### H4-H7. `CrossHair`, `BreachTag`, `DoorTag`, `TeamTagUI`
- `CrossHair`: 4 traços + `Center(ImageLabel)` (Visible=false).
- `BreachTag`/`DoorTag`: `Frame` + `ImageLabel`, `AlwaysOnTop = true`, `MaxDistance = inf`.
- `TeamTagUI`: desabilitada, `MaxDistance = 0` - efetivamente **morta** no estado atual. [Confirmado]

---

## 7. Dependências

### 7.1 Grafo geral (macro)

```mermaid
graph TD
    subgraph Entrada
        TP[TopbarPlus<br/>Workspace.TopbarPlus]
        PB[Botões internos<br/>Loja / Config / Rádio]
    end
    subgraph StarterGui
        LOJA[Loja]
        RADIO[RadioGUI]
        CONF[ConfiguracoesUI]
        ARM[Armario-Armario]
        PRAN[Prancheta]
        TORRE[TorreUI]
        VIAG[ViagemRapidaGUI]
        KF[KillFeedGUI]
        ECO[EconomiaGUI]
        CUR[CustomCursorGUI]
    end
    subgraph Runtime
        MENU[MainMenu]
        PRIS[PrisaoOficialGui / PrisaoPresoGui]
        HEIST[HeistHUD / HackMinigameGUI / LojaKaliGUI]
        PIX[PixGUI]
        ADMIN[AdminBarGui]
        PRIV[PrivateServerGui]
        RECR[RecrutamentoGUI]
    end
    subgraph Dados
        EV[ReplicatedStorage.Eventos<br/>22 remotes]
        PR[ReplicatedStorage.PrisaoRemotes<br/>6 remotes]
        ACS[ACS_Engine.Events<br/>22 remotes]
        THEME[ReplicatedStorage.UITheme]
        PLAYER[PlayerScripts.Data.OnMobile]
    end
    TP --> LOJA & RADIO & CONF & PRIV
    PB --> LOJA & CONF
    LOJA & RADIO & CONF & ARM & PRAN & TORRE & VIAG & KF & ECO --> EV
    PRIS --> PR
    HEIST --> EV
    ADMIN --> EV
    PRIV --> EV
    MENU --> EV
    ACS --> ACS
    CONF & LOJA & RADIO --> PLAYER
    LOJA & RADIO & CONF & PRIV --> TP
    THEME --> UIC[UIController]
    UIC --> LOJA & RADIO & CONF & ARM & PRAN & TORRE & VIAG & KF & ECO & MENU & PRIS & HEIST & PIX & ADMIN & PRIV
```

### 7.2 GUI → eventos/remotes

| GUI | Remotes / eventos |
| --- | --- |
| `Armario-Armario` | `Eventos.ArmarioEvent` |
| `RadioGUI` | `Eventos.RadioAction` |
| `KillFeedGUI` | `Eventos.KillFeedEvent` |
| `TorreUI` | `ReplicatedStorage.TorreEvent` |
| `ViagemRapidaGUI` | `Eventos.ViagemRapidaEvent` |
| `EconomiaGUI` | `Eventos.ResgataCode`, `Eventos.CodeResult` - **ausentes** |
| `Prancheta` | `Eventos.EnviarDevice` (via `ServerScriptService.LS`) |
| `MainMenu` | `LoadingFinished`, `Eventos.MainMenuEvent` |
| `PrisaoOficialGui` / `PrisaoPresoGui` | `PrisaoRemotes.AbrirGUI`, `ConfirmarPrisao`, `CancelarPrisao`, `UpdateCountdown`, `LiberarPreso`, `SolicitarAlvo` |
| `HeistHUD` / `HackMinigameGUI` / `LojaKaliGUI` | `Eventos.Heist_*` (10 remotes) |
| `AdminBarGui` | `Eventos.AdminEvent` |
| `PrivateServerGui` | `ReplicatedStorage.PrivateServer.Config` |
| `StatusUI` / `GPShud` / `CombatLog` | `ACS_Engine.Events` (22) |

### 7.3 Registries de GUI (três listas que precisam concordar)

| Registry | Onde | Conteúdo |
| --- | --- | --- |
| Registry de criação | scripts em `StarterPlayerScripts` / `Gd` | 12 ScreenGuis em runtime |
| `UIController.managedScreens` + `displayOrders` | `StarterPlayerScripts.UIController` (linhas 10-50) | 18 nomes (9 de `StarterGui` + 9 runtime; `CustomCursorGUI` fica de fora) |
| `ACClientSignals.GUI_ALLOWLIST` | `StarterPlayerScripts.ACClientSignals` (linhas 407-420) | 10 StarterGui + 9 runtime + Topbar/HDAdmin/Chat |

**Divergências confirmadas:** `RecrutamentoGUI` existe (criada por tool) e não está em nenhum dos dois registries; `Mobile` é citada pelo `UIController` (linha 392/443) mas não existe no DataModel nem tem criador encontrado; `HackMinigameGUI`, `LojaKaliGUI` etc. existem no registry do AC mas são criadas por outro script.

---

## 8. Duplicação, legado e inconsistências

### 8.1 Duplicação
1. **Armário no mundo:** o mesmo `Part.Script` que cria `ArmarioUI` existe em 5 bases (`Build-EB`, `Base-PE`, `Base-CIE`, `Base-BAC`, `Base-FE`) - cópia literal sem template compartilhado. [Confirmado]
2. **Miras:** 6 `SurfaceGui` idênticas em `AttModels` (mesmo `Border` + `SightMark`). [Confirmado]
3. **Sinais:** 19 `SurfaceGui` de placa (`CellPlaque_1..8`, `WarningSign_1..2`, parkour 1-4, torre 1-2 ...) repetindo o mesmo padrão `Label(TextLabel)`. [Confirmado]
4. **DragScript:** o mesmo script de arrastar aparece em `Armario-Armario.bg`, `Loja.Frame` e `RadioGUI.GUI_RADIO`. [Confirmado]
5. **Temas:** cada GUI hardcoda cores/fontes; `UITheme` é usado por apenas 1 script (`UIController`). [Confirmado - `script_grep "UITheme"` retorna 1 uso]

### 8.2 GUIs legadas / ocultas
6. `ACS HUD.TeamTagUI` desabilitada, `MaxDistance = 0`. [Confirmado]
7. `StatusUI.Old` - menu antigo oculto (`Visible=false`) mantido no HUD. [Confirmado]
8. `CrossHair.Center` invisível; `GunHUD.Deletable` e dezenas de filhos começam invisíveis. [Confirmado]
9. `RadioGUI.BTN_RADIO` invisível (substituído pelo ícone TopbarPlus). [Confirmado]
10. `Mobile` - referência morta no `UIController`. [Confirmado]
11. `EconomiaGUI` vazia no Explorer - UI em runtime. [Confirmado]

### 8.3 Inconsistências
11. **Três adaptadores mobile concorrentes:** `StarterGui.MobileOptimizer` (força tamanhos fixos), `StarterPlayerScripts.MobileGuiAdapter` (aplica `UIScale`) e `StarterPlayerScripts.UIController` (recentraliza e reescreve tamanhos). Os três escrevem nas mesmas propriedades; o resultado depende da ordem de execução. [Confirmado]
12. **Tema por matching de cor:** `UIController` mapeia `BackgroundColor3`/`TextColor3` RGB → cores do `UITheme` (`colorMap`, linhas 72-111). Qualquer cor nova não entra no mapa; qualquer mudança de matiz quebra o casamento. [Confirmado]
13. **Safe area contraditória:** `StarterGui` = `IgnoreGuiInset true` + `DeviceSafeInsets`; ACS = `CoreUISafeInsets` + `IgnoreGuiInset false`; `UIController` reaplica `DeviceSafeInsets` + `ClipToDeviceSafeArea` em runtime. [Confirmado]
14. **DisplayOrder com duas fontes de verdade:** propriedade estática (0 / 50 / 100 / 110) versus mapa do `UIController` (200-300, MainMenu 1000). [Confirmado]
15. **Visibilidade com dois modelos:** `ScreenGui.Enabled` (Armário, Prancheta) vs `Frame.Visible` (Loja, Rádio, Config, Torre, Viagem). [Confirmado]
16. **ZIndexBehavior misto:** `Global` (ACS HUD, KillFeed, Torre, Cursor) vs `Sibling` (demais). [Confirmado]
17. **ResetOnSpawn misto:** `true` para Economia, Loja, Prancheta, Rádio, StatusUI, GPShud; `false` para Armário, Config, Cursor, KillFeed, Torre, Viagem, CombatLog. [Confirmado]
18. **Pontos de entrada duplicados:** Loja e Config têm botão interno **e** ícone TopbarPlus; Rádio só tem ícone; outros só botão. [Confirmado]
19. **Painéis em Offset fixo:** `PrisaoOficial` 420×300, `HackMinigame` 400×300, `LojaKali` 300×300, `Pix` 350×400, `Recrutamento` 400×500, `HeistHUD` 200×50 - todos corrigidos depois por `UIScale` em runtime. [Confirmado]
20. **APIs obsoletas:** `Draggable = true` em `EconomiaGUI.MainScript` e `Gd.Recrutamento.LocalScript`; `MouseButton1Click` em 20 scripts; `Activated` em apenas 6 scripts. [Confirmado]
21. **Gamepad/acessibilidade:** `GuiService.SelectedObject`/`SelectionGroup` não aparecem em nenhum script de GUI do projeto (apenas TopbarPlus e o pacote `Input`). Nenhum uso de `UIAccessibility`/narração. [Confirmado]
22. **Texto:** `TextScaled = true` em 154 objetos de texto das GUIs do jogo - tamanho de fonte imprevisível entre dispositivos; sem `UITextSizeConstraint` na maioria. [Confirmado]

### 8.4 Dependências frágeis
23. **Remotes ausentes:** `EconomiaGUI` usa `ResgataCode`/`CodeResult` que não existem em `ReplicatedStorage.Eventos`. [Confirmado]
24. **GUI fantasma:** `UIController` referencia `playerGui.Mobile.Correr`; não há criador para uma ScreenGui `Mobile`. [Confirmado]
25. **Dois namespaces de remotes:** `ReplicatedStorage.Eventos` (22) para o jogo e `ReplicatedStorage.ACS_Engine.Events` (22) para o ACS, com convenções de nome diferentes. [Confirmado]
26. **Acoplamento servidor-cliente por nome:** `TorreServer` cria `SurfaceGui` que o `TorreClient` espera; `MainMenuService` valida `LoadingFinished`/`MainMenuEvent`; renomear qualquer lado quebra silenciosamente. [Confirmado pelo código]

---

## 9. Observações preparadas para `03 - Arquitetura do Sistema de UI` (Rodada 2)

> [!note] Ainda não é o documento 03 - são insumos para ele
> O 03 vai consolidar tokens, componentes e a arquitetura-alvo. Estas são as decisões que o inventário força:

- **Uma única camada responsiva.** Hoje há 3 adaptadores mobile competindo. O 03 deve definir um só (ex.: um `UIAdapter` por GUI, orientado a `PreferredInput` e breakpoints do `UITheme`) e desligar os outros.
- **Um único registry de GUIs.** Criar um módulo compartilhado (`UIRegistry`) com nome, classe, DisplayOrder, safe area e dono; `UIController`, `ACClientSignals` e os scripts criadores passam a ler dele em vez de manter listas paralelas.
- **Tokens de verdade.** `UITheme` já tem `Colors`, `Fonts`, `Radius`, `Spacing`, `Breakpoints` - falta todo mundo usá-lo. O 03 deve definir tokens semânticos (superfície, texto, perigo, sucesso, foco, overlay) e proibir cor literal em GUI nova.
- **Componentes base.** Botão primário/secundário/ícone, painel, modal, toast, barra de progresso, lista virtualizada, tooltip, slot de inventário - com estados (normal, hover, pressed, disabled, focus) e navegação por gamepad.
- **Separação dados × visão.** As GUIs runtime (Prisão, Heist, PIX, Admin, Privado, Recrutamento) são construídas linha a linha dentro de serviços; o alvo é controller (estado) + view (declarativa) + componente.
- **Safe area única.** Decidir `ScreenInsets` por tipo (HUD = `CoreUISafeInsets`; menus = `DeviceSafeInsets` + `IgnoreGuiInset=false` apropriado) e remover a reaplicação em runtime.
- **Ordem de camadas.** Substituir DisplayOrder espalhado por uma escala documentada (ex.: mundo 0-99, HUD 100-199, janelas 200-499, modal 500-899, sistema 900-999).
- **Subsistema ACS.** Decidir se o HUD do ACS é tema próprio (isolado) ou se é redesenhado junto; ele é 70% dos `GuiObject`s do jogo (294 de 425).
- **Depreciações.** Eliminar `Draggable`, trocar `MouseButton1Click` por `Activated`, adotar `GuiService.SelectedObject`/`SelectionGroup` nos menus.
- **Dívida de remotes.** Resolver `ResgataCode`/`CodeResult` (criar ou remover o fluxo) e a GUI `Mobile` fantasma antes de redesenhar essas telas.

---

## 10. Desconhecidos / próximos passos

- [ ] Confirmar em playtest quais DisplayOrders e tamanhos realmente vencem na disputa entre os 3 adaptadores mobile.
- [ ] Confirmar se `ACConfig.clientGuiAllowlist` sobrescreve a lista do `ACClientSignals` (o módulo `ACConfig` não foi localizado no DataModel em Edit). Se **não** sobrescrever, `RecrutamentoGUI` dispara G-01. [Inferido: dispara]
- [ ] Confirmar o fluxo real do `PixGUI` (não foram encontrados remotes no scan de dependências).
- [ ] Mapear estados de hover/pressed/focus existentes por GUI para a biblioteca de componentes.
- [ ] Verificar filtragem de texto do `KillFeedGUI` e do `CombatLog` (RichText vindo do servidor).
- [ ] Medir custo de `CanvasGroup`/`UIGradient`/`UIStroke` no MicroProfiler antes de padronizar.
