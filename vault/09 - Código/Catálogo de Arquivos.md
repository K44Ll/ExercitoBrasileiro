---
tags: [arquitetura, catalogo, inventario]
status: analisado
---

# Catálogo de Arquivos

Inventário dos **170 `Script`/`LocalScript`** do jogo Exército Brasileiro [EB], obtido via varredura de descendentes do DataModel (`execute_luau`) e agrupado por área. `ModuleScript`s (137) aparecem resumidos na última seção; não entram na contagem de 170.

**Distribuição por tipo:** 91 `Script` + 79 `LocalScript` = 170.

| Área | Scripts |
|---|---|
| Workspace | 89 |
| ServerScriptService | 26 |
| StarterPlayer (18 Scripts de jogador + 2 de personagem) | 20 |
| StarterGui | 19 |
| ReplicatedStorage | 13 |
| StarterPack | 2 |
| ServerStorage | 1 |
| **Total** | **170** |

Convenções: caminhos são nomes completos do DataModel (`GetFullName`). Réplicas idênticas são documentadas uma vez com a multiplicidade e a distribuição. **Estado**: `Ativo` = código funcional; `Parcial` = implementação incompleta/quebrada; `Placeholder` = só `print("Hello world!")` ou equivalente; `Terceiro` = biblioteca/pacote embarcado. Papéis marcados *inferido* quando deduzidos só pelo nome/estrutura.

---

## 1. ServerScriptService (26)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `ServerScriptService.KnitServer` | Script | Bootstrap do Knit: `AddServices(SSS.services)` + `Knit.Start()` | Serviços, arquitetura | Ativo |
| `ServerScriptService.Script` | Script | `print("Hello world!")` | nenhum | Placeholder |
| `ServerScriptService.LS` | Script | Cria `leaderstats` (Patente/Divisão/Subdivisão/Curso/Dispositivo), consulta API externa de patente/divisão, define `Team`, entrega Prancheta/Recrutamento/Segurar; recebe `EnviarDevice` | Times, patente, armário, ferramentas | Ativo |
| `ServerScriptService.Economia` | Script | Cria `Economia.Dinheiro`, `VIP`, `2xMoney`, `Radio`, `AutoEquip`; carrega/salva DataStore `PlayerData` | Economia, persistência | Ativo |
| `ServerScriptService.MainMenuService` | Script | Trata `MainMenuEvent("Play")` → `LoadCharacter()` com debounce de 4 s | Menu, spawn | Ativo |
| `ServerScriptService.ACS_Server` | Script | Lado servidor da engine ACS: dano autoritativo, equipar, granadas, portas, anti-cheat, setup de personagem | ACS, combate, segurança | Ativo |
| `ServerScriptService.ArmarioService` | Script | Lógica do armário, acessórios por time, auto-equipar persistido (`AutoEquip_v2`), dispara `TriggerAutoEquip` | Armário, personagem | Ativo |
| `ServerScriptService.AdminService` | Script | Comandos de admin (kick, ban, team, kill, heal, to/goto, bring, speed, jump, freeze/thaw) via `AdminEvent` | Administração | Ativo |
| `ServerScriptService.Billboard` | Script | Cria billboard/tag acima do personagem (com tratamento de VIP) | Interface, jogador | Ativo |
| `ServerScriptService.CDA Revision AC` | Script | Banimento via `Eventos.Ok`; verifica `plr.Banned` no join | Segurança | Parcial — `plr.Banned` não é criado por ninguém |
| `ServerScriptService.CodigosService` | Script | Valida/resgata códigos (`CodigosModule`), 1 uso por conta (`CodigosUsados_v1`), grava economia | Economia, códigos | Ativo |
| `ServerScriptService.HeistJoalheriaV2` | Script | Lógica servidor do assalto à Joalheria (portas, alarme, joias) | Heist | Bloqueado (`WaitForChild("Joalheria")` não resolve) |
| `ServerScriptService.KaliShopService` | Script | Compra de armas do NPC Kali com dinheiro (FN FAL $1500) | Economia, loja | Ativo |
| `ServerScriptService.PrisaoServer` | Script | Prisão: celas, countdown, pendências (`PrisaoEB_v1`) | Prisão | Parcial (colocação na cela quebrada) |
| `ServerScriptService.PrivateServerService` | Script | Cria remotes de servidor privado, MemoryStore de códigos, teleporte e webhook de treinamento | Servidor privado | Ativo |
| `ServerScriptService.RecrutamentoChatService` | Script | Cria `RecrutamentoChatGate` e valida quem tem a ferramenta Recrutamento | Recrutamento, chat | Ativo |
| `ServerScriptService.RopeDamper` | Script | Amortece rotação de peças presas por RopeConstraint | Mundo, física | Ativo |
| `ServerScriptService.SoftShutdown` | Script | GUI e teleporte de jogadores quando o servidor fecha | Operação | Ativo |
| `ServerScriptService.TorreServer` | Script | Lógica das torres/parkour: cronômetro, SurfaceGui, dados do curso | Torres, parkour | Ativo |
| `ServerScriptService.ViagemRapidaServer` | Script | Teleporta para destinos de `Workspace["Viagem Rapida"]`, respeita `ExclusiveTeam` e combate (15 s) | Viagem rápida | Ativo |
| `ServerScriptService.portaconfig` | Script | Abre/fecha portas (Models com `Part` "Porta") por toque | Mundo, portas | Parcial (aborta em `Joalheria.Porta`, que é Model) |
| `ServerScriptService.BankSystemServer` | Script | Adiciona ProximityPrompts aos modelos do banco | Banco, mundo | Bloqueado (`WaitForChild("BankBuild")` não resolve) |
| `ServerScriptService.services.SegurarService` | Script | Algemar/segurar jogador (weld, imobiliza), webhook Discord | Segurar, RP | Ativo |
| `ServerScriptService.services.KillLogService` | Script | Kill feed + embed Discord a partir de `Humanoid.Died` | Logs, combate | Ativo |
| `ServerScriptService.Gamepasses.Launch` | Script | Chama `GamepassesService:VIP/Money2x/Radio` em `PlayerAdded` | Gamepasses | Ativo |
| `ServerScriptService.Gamepasses.radioconfig` | Script | Configura/recebe ações do rádio (`RadioAction`), equipa acessório | Rádio, gamepasses | Ativo |

## 2. StarterPlayer (20)

### 2.1 StarterPlayerScripts (18)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `StarterPlayer.StarterPlayerScripts.LoadingUI` | LocalScript | Cria o menu principal, barra de loading, espera a patente, dispara `LoadingFinished`, botão PLAY | Inicialização, menu | Ativo |
| `StarterPlayer.StarterPlayerScripts.Client` | LocalScript | `print("Hello world, from client!")` | nenhum | Placeholder |
| `StarterPlayer.StarterPlayerScripts.Data.LocalScript` | LocalScript | Detecta mobile; cria `OnMobile` e reparenta-se para dentro dele | Mobile, dispositivo | Ativo |
| `StarterPlayer.StarterPlayerScripts.EnviaDevice` | LocalScript | Envia `M`/`P`/`C` por `EnviarDevice` após 2 s | Dispositivo, leaderstats | Ativo |
| `StarterPlayer.StarterPlayerScripts.AbreGUI` | LocalScript | Conecta ProximityPrompts de `Armario-armario` à GUI do armário | Armário, mundo | Ativo |
| `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` | LocalScript | Entrada e eventos do ACS no cliente (raycast, interação, mensagens) | ACS | Ativo |
| `StarterPlayer.StarterPlayerScripts.UIController` | LocalScript | Estilização global de UI (cantos, strokes, cores, tamanhos, hover) | Interface | Ativo |
| `StarterPlayer.StarterPlayerScripts.AdminBarClient` | LocalScript | Barra de comandos de admin com sugestões/autofill | Administração | Ativo |
| `StarterPlayer.StarterPlayerScripts.AntiCheatClient` | LocalScript | Detecta GUIs/objetos não-whitelist no PlayerGui e ambiente de executor | Segurança | Inativo (módulos dependentes ausentes) |
| `StarterPlayer.StarterPlayerScripts.AudioConfigManager` | LocalScript | Garante grupos de som (MasterVolume) e configura áudio | Áudio | Ativo |
| `StarterPlayer.StarterPlayerScripts.AutoJJSHandler` | LocalScript | Toca animação quando o jogador envia mensagem CAIXA ALTA terminada em `!` (se `Config_AutoJJS`) | Social, animação | Ativo |
| `StarterPlayer.StarterPlayerScripts.DeathCameraTween` | LocalScript | Tween de câmera na morte | Combate, câmera | Ativo |
| `StarterPlayer.StarterPlayerScripts.UniversalHoverEffect` | LocalScript | Efeito hover universal em botões | Interface | Ativo |
| `StarterPlayer.StarterPlayerScripts.HeistClientSystem` | LocalScript | UI e fluxo cliente do heist (hack, quebrar vidro, vender joias) | Heist | Bloqueado (heist não inicia) |
| `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter` | LocalScript | Adapta Armário, Loja, Rádio e botões para mobile | Mobile, interface | Ativo |
| `StarterPlayer.StarterPlayerScripts.PixClientSystem` | LocalScript | UI do PIX (transferência entre jogadores) | Economia, PIX | Ativo |
| `StarterPlayer.StarterPlayerScripts.PrisaoClient` | LocalScript | UI da prisão (oficial/preso, countdown) | Prisão | Ativo |
| `StarterPlayer.StarterPlayerScripts.PrivateServerClient` | LocalScript | UI de criar/entrar em servidor privado | Servidor privado | Ativo |

### 2.2 StarterCharacterScripts (2)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` | LocalScript | Engine ACS no cliente (2.846 linhas): mira, tiro, recarga, animações, postura | ACS, combate | Ativo |
| `StarterPlayer.StarterCharacterScripts.ACS_Client.FX` | LocalScript | Efeitos visuais/sonoros de armas no cliente | ACS, VFX | Ativo |

## 3. StarterGui (19)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `StarterGui.Armario-Armario.bg.DragScript` | LocalScript | Arrastar a janela do armário | Armário, UI | Ativo |
| `StarterGui.Armario-Armario.bg.UI.LocalScript` | LocalScript | Lógica da UI do armário (lista/seleção/envio ao `ArmarioEvent`) | Armário | Ativo |
| `StarterGui.ConfiguracoesUI.ConfigLogic` | LocalScript | Painel de configurações (áudio, gráficos, etc.) | Interface, configurações | Ativo |
| `StarterGui.CustomCursorGUI.CursorHandler` | LocalScript | Cursor customizado (desativado no mobile) | Interface | Ativo |
| `StarterGui.EconomiaGUI.MainScript` | LocalScript | Exibe dinheiro (K/M/B/T) e popup de códigos (`ResgataCode`) | Economia, códigos | Ativo |
| `StarterGui.KillFeedGUI.KillFeedClient` | LocalScript | Renderiza o kill feed recebido | Combate, logs | Ativo |
| `StarterGui.Loja.BTN_OPENLOJA.OPENLOJA` | LocalScript | Abre a Loja e aplica tema | Loja | Ativo |
| `StarterGui.Loja.Frame.BTN_FECHA.LocalScript` | LocalScript | Fecha a Loja | Loja | Ativo |
| `StarterGui.Loja.Frame.DINHEIRO2X.BTN_2X_COMPRA.DINHEIRO2X` | LocalScript | Prompt de compra do gamepass 2x dinheiro (1836554340) | Loja, gamepasses | Ativo |
| `StarterGui.Loja.Frame.DragScript` | LocalScript | Arrastar a janela da Loja | Loja, UI | Ativo |
| `StarterGui.Loja.Frame.RADIO.BTN_2X_COMPRA.RADIO` | LocalScript | Prompt de compra do gamepass rádio (1840927349) | Loja, gamepasses | Ativo |
| `StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA.VIP` | LocalScript | Prompt de compra do gamepass VIP (1836212393) | Loja, gamepasses | Ativo |
| `StarterGui.MobileOptimizer` | LocalScript | Ajusta todas as GUIs para uso no mobile | Mobile, interface | Ativo |
| `StarterGui.Prancheta.PranchetaManager` | LocalScript | Constrói e controla a Prancheta (lista de jogadores, notas, aprovados) | Prancheta, RP | Ativo |
| `StarterGui.RadioGUI.BTN_RADIO.LocalScript` | LocalScript | Botão de abrir o rádio (checa gamepass `Radio`) | Rádio | Ativo |
| `StarterGui.RadioGUI.GUI_RADIO.DragScript` | LocalScript | Arrastar a janela do rádio | Rádio, UI | Ativo |
| `StarterGui.RadioGUI.GUI_RADIO.LocalScript` | LocalScript | UI do rádio e envio de `RadioAction` | Rádio | Ativo |
| `StarterGui.TorreUI.TorreClient` | LocalScript | UI das torres/parkour (`TorreEvent`) | Torres | Ativo |
| `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient` | LocalScript | UI de destinos da Viagem Rápida | Viagem rápida | Ativo |

## 4. StarterPack (2)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `StarterPack.Continência.continencia` | LocalScript | Tool de continência (animação, RequiresHandle=false) | RP, animação | Ativo |
| `StarterPack.Descansar.descansar` | LocalScript | Tool de descansar (animação) | RP, animação | Ativo |

## 5. ServerStorage (1)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `ServerStorage.Prisão.ToolClient` | LocalScript | Cliente da Tool de prisão (clicar em alvo) | Prisão | Ativo |

## 6. ReplicatedStorage (13)

### 6.1 ACS_Engine.HUD (9)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `ReplicatedStorage.ACS_Engine.HUD.CombatLog.CLS` | LocalScript | Exibe log de combate | ACS, HUD | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.GPShud.GPS` | LocalScript | HUD de GPS | ACS, HUD | Quebrado (`ServerConfigs`/`Saude` inexistentes) |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.FomeSede` | LocalScript | HUD de fome/sede | ACS, HUD | Quebrado (`ServerConfigs` inexistente) |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.InteractionMenu.LocalScript` | LocalScript | Menu de interação | ACS, HUD | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` | LocalScript | HUD principal de status | ACS, HUD | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.MobileGunUI.Attachments.AttachmentList` | LocalScript | Lista de acessórios da arma no mobile | ACS, mobile | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.MobileGunUI.Fire.ActivateCircle.LocalScript` | LocalScript | Botão de tiro mobile | ACS, mobile | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.MobileUI.GrenadeKnife.ActivateCircle.LocalScript` | LocalScript | Botão granada/faca mobile | ACS, mobile | Ativo |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Stances` | LocalScript | HUD de posturas | ACS, HUD | Ativo |

### 6.2 Ferramentas de RP em Gd (3)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `ReplicatedStorage.Gd.Prancheta.Prancheta` | LocalScript | Tool que abre a GUI da Prancheta | Prancheta | Ativo |
| `ReplicatedStorage.Gd.Segurar.Segurar` | LocalScript | Tool de algemar; dispara `SegurarEvent` | Segurar | Ativo |
| `ReplicatedStorage.Gd.Recrutamento.LocalScript` | LocalScript | Tool de recrutamento; usa `RecrutamentoChatGate` e `Falas` | Recrutamento | Ativo |

### 6.3 Outro (1)

| Caminho | Tipo | Papel provável | Sistemas relacionados | Estado |
|---|---|---|---|---|
| `ReplicatedStorage.ACS_Engine.GunModels.golden AK-47.Handle.Chamber.Shell.CoreTextureSystem` | Script | Sistema de textura/shell da golden AK-47 | ACS, armas | Ativo (inferido) |

## 7. Workspace (89)

### 7.1 Armário (48 = 24 + 24 réplicas)

| Caminho | Tipo | Papel provável | Sistemas | Estado |
|---|---|---|---|---|
| `*.Armario-armario.Part.Script` | Script | Billboard GUI + interação do armário (126 linhas) | Armário | Ativo — **24 réplicas**: `Build-EB` (8), `Base-PE` (4), `Base-CIE` (4), `Base-BAC` (4), `Base-FE` (4) |
| `*.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` | LocalScript | Abre a GUI do armário no `Triggered` (7 linhas) | Armário | Ativo — **24 réplicas**: mesma distribuição acima |

### 7.2 Bandeiras (13)

| Caminho | Tipo | Papel provável | Sistemas | Estado |
|---|---|---|---|---|
| `*.Flag.AnimatedFlag.Animate` | Script | Anima a bandeira (63 linhas) | Mundo | Ativo — **13 réplicas**: `Build-EB` (2), `Base-BAC` (2), `Base-CIE` (2), `Base-FE` (2), `Base-PE` (2), `BASE-TREINO` (1), `LADO DE FORA.PLANALTO` (2) |

### 7.3 Portões, portas e bases (16)

| Caminho | Tipo | Papel provável | Estado |
|---|---|---|---|
| `Workspace.Base-BAC.botao.ProximityPrompt.Script` | Script | Botão abre `PORTAO-BAC` (tween + som) | Ativo |
| `Workspace.Base-CIE.botao.ProximityPrompt.Script` | Script | Botão abre `PORTAO-CIE` | Ativo |
| `Workspace.Base-FE.botao.ProximityPrompt.Script` | Script | Botão abre `PORTAO-BAC` (nome reaproveitado) | Ativo |
| `Workspace.Base-PE.botao.ProximityPrompt.Script` | Script | Botão abre `PORTAO-BAC` | Ativo |
| `Workspace.BASE-TREINO.botao.ProximityPrompt.Script` | Script | Botão abre `PORTAO-TREINO` | Ativo |
| `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script` | Script | Botão do portão principal do muro (74 linhas) | Ativo |
| `Workspace.segmento-muro.Part.Script` | Script | Interação de porta do muro (77 linhas) | Ativo |
| `Workspace.Base-BAC.Part.Script` | Script | Part interativa da base (11 linhas) | Ativo (inferido) |
| `Workspace.Base-BAC.Union.Script` | Script | Porta união da base (14 linhas) | Ativo (inferido) |
| `Workspace.Base-CIE.Part.Script` | Script | Idem, CIE | Ativo (inferido) |
| `Workspace.Base-CIE.Union.Script` | Script | Idem, CIE | Ativo (inferido) |
| `Workspace.Base-CIE.Build-CIE.Model.Part.Script` | Script | Part com som/luz (14 linhas) | Ativo (inferido) |
| `Workspace.Base-FE.Part.Script` | Script | Idem, FE | Ativo (inferido) |
| `Workspace.Base-FE.Union.Script` | Script | Idem, FE | Ativo (inferido) |
| `Workspace.Base-PE.Part.Script` | Script | Idem, PE | Ativo (inferido) |
| `Workspace.Base-PE.Union.Script` | Script | Idem, PE | Ativo (inferido) |

### 7.4 NPCs, scanner e terceiros (12)

| Caminho | Tipo | Papel provável | Estado |
|---|---|---|---|
| `Workspace.Refeitório.Edvaldo.Head.Script` | Script | Cabeça do NPC Edvaldo (115 linhas, usa InsertService) | Ativo |
| `Workspace.Refeitório.Edvaldo.Animate` | LocalScript | Animações do NPC Edvaldo (586 linhas, biblioteca de animação) | Ativo |
| `Workspace.Scanner.view.Script` | Script | Scanner com luz/efeitos (45 linhas) | Ativo |
| `Workspace.HD Admin.Core.Loader` | Script | Carrega o HD Admin (terceiro) | Terceiro |
| `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Kit-Obby.botao-torre.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Parkour 1.botao-parkour1.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Parkour 2.botao-parkour2.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Parkour 3.botao-parkour3.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Parkour 4.botao-parkour4.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Torre 1.botao-torre1.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |
| `Workspace.Torre 2.botao-torre2.ClickDetector.Script` | Script | `print("Hello world!")` | Placeholder |

> Os oito botões de parkour/torre/teleporte/Kit-Obby compartilham exatamente o mesmo código de placeholder; a lógica real de torre está em `TorreServer`/`TorreClient`.

### 7.5 Total do Workspace
48 (armário) + 13 (bandeiras) + 16 (portões/bases) + 12 (NPC/terceiros/placeholders) = **89**.

---

## 8. ModuleScripts relevantes (fora dos 170)

137 `ModuleScript`s, majoritariamente bibliotecas:

| Grupo | Exemplos / quantidade |
|---|---|
| Pacotes (`ReplicatedStorage.Packages`) | `Knit`, `Comm`, `Component`, `Input`, `Promise`, `Signal`, `Streamable`, `TableUtil`, `Timer`, `Trove`, `Option`, `EnumList` + pasta `_Index` com as versões reais (ex.: `evaera_promise@4.0.0`, `sleitnick_comm@1.0.1`, `sleitnick_component@2.4.8`, `sleitnick_input@2.3.0`, `sleitnick_signal@1.5.0` e `@2.0.1`, `sleitnick_trove@0.4.2` e `@1.1.0`) |
| ACS (`ReplicatedStorage.ACS_Engine`) | `GameRules.Config`, `GameRules.CombatLog`, `Modules.Utilities`, `Modules.Spring`, `Modules.Ragdoll`, `Modules.Hitmarker`, `Modules.Thread`, 17 `AttModules` (Base, Acog, Reflex, Suppressor, ...) |
| Jogo | `ServerScriptService.TextSafety`, `ReplicatedStorage.CodigosModule`, `ReplicatedStorage.UITheme`, `ReplicatedStorage.Shared.Hello`, `ReplicatedStorage.PrivateServer.Config` |
| Terceiros no Workspace | `HD Admin` (MainModule, Settings, Config...) e `TopbarPlus.Icon` (com `Elements`, `Features`, `Packages`, `Utility`, `Types`) |

## Estado
**Completo** para o inventário: todos os 170 scripts foram enumerados a partir do DataModel e agrupados; a classificação de papel é confirmada quando há leitura do código e marcada *inferido* quando vem só do nome/estrutura.

## Rastreabilidade
- Contagem e agrupamento: varredura `game:GetDescendants()` com `IsA("BaseScript")` e `IsA("ModuleScript")` via `execute_luau`.
- Papéis: leitura de prefixo/código de cada script (ex.: `LoadingUI`, `LS`, `ACS_Server`, `PrivateServerService`, `PranchetaManager`, `services.*`).

## Links
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Arquitetura Geral]] · [[Glossário]] · [[Mapa do Projeto]]
