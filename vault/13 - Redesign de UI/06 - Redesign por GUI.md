---
tags: [eb, ui, redesign, rodada-3]
status: rodada-3
autor: Luna Azevedo
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 06 - Redesign por GUI

> [!info] Escopo e método
> Redesign das GUIs estáticas de `StarterGui` no Studio (`Exército Brasileiro [EB]`), em modo **Edit**, via `execute_luau` (Roblox Studio MCP). **Sem playtest**, **sem git**. Cada GUI foi lida (árvore + scripts), redesenhada com `ReplicatedStorage.UITheme` v2.0.0 e verificada por dump de propriedades + `loadstring` de todo script alterado.
> Este documento registra antes/depois, instâncias e scripts alterados, o que mudou visualmente e o que foi preservado.

> [!warning] Lacuna de entrada
> `04 - Guia de Identidade Visual.md` **não existe no vault** (só 01, 02, 03, 05, Brief). A identidade aplicada aqui vem do `UITheme` v2 (tokens) e das diretrizes do [[01 - Pesquisa e Diretrizes]] §5-§8. O guia 04 deve ser regenerado na Rodada 4 a partir deste documento.

> [!note] Evidência de screenshot
> `screen_capture` foi executado uma vez antes das edições (`capture_id = Loja_antes`), mas a saída é imagem e não é inspecionável neste contexto de sessão. A verificação visual foi feita de forma estrutural: dump de propriedades (`AbsoluteSize`, tamanhos de texto, insets) e checagem de sintaxe. Nenhum arquivo de imagem foi gravado.

## 1. Resumo executivo

| Métrica (StarterGui) | Antes (Rodada 1) | Depois (medido agora) |
| --- | --- | --- |
| Menor `TextSize` estático | **8 px** | **12 px** |
| `TextScaled` sem `UITextSizeConstraint` | **60 objetos** (01 §3.3) | **0** |
| `GuiButton` com algum lado < 44 px | 23+ nas GUIs do lote (05 §10) | **0** |
| `ScreenInsets` correto para UI interativa | 0 de 10 | **9 de 10** (cursor mantido de propósito) |
| GUIs redesenhadas | - | **10** (Loja, RadioGUI, ConfiguracoesUI, TorreUI, ViagemRapidaGUI, KillFeedGUI, Armario-Armario, EconomiaGUI, CustomCursorGUI, Prancheta) |
| Scripts alterados | - | **14**, todos com `loadstring` OK |

O que **não** foi feito (de propósito): nenhuma migração de input (`MouseButton1Click` → `Activated`), nenhum `SelectionGroup`/foco de gamepad, nenhuma mudança nos adaptadores mobile, nenhuma lógica de negócio/remotes. Isso é do Rafael e do Heitor (ver §5).

## 2. Regras visuais aplicadas

Como o guia 04 não existe no vault, esta é a identidade efetivamente usada (todos os valores vêm de `UITheme` v2):

| Função | Valor | Regra |
| --- | --- | --- |
| Fundo de app | `#0C110E` (`Background`) | tela, scrim, HUD |
| Superfície | `#151D18` (`Surface`) | painel/menu |
| Superfície elevada | `#1D2821` (`SurfaceRaised`) | card, linha de lista, botão secundário |
| Poço | `#111713` (`SurfaceSunken`) | trilho de barra, input, área de scroll |
| Borda | `#314639` (`Border`) | 1 px, sempre `Inner` quando possível |
| Ação | `#54A965` (`Accent`) | ação primária/seleção; **texto é `TextOnAccent` `#0A100B`** (6,63:1) - nunca branco sobre o verde (2,9:1) |
| Texto | `#EEF4EF` / `#9DADA2` / `#606C63` | primário / secundário / desabilitado |
| Semântica | `Success #46B56A`, `Warning #D3A94B`, `Danger #C64545`, `Info #5894C4` | nunca só cor: + ícone/rótulo |
| Tipografia | **Michroma** (display, só ≥ 20 px) + **Gotham** (corpo) | máx. 2 famílias |
| Escala | 12 · 14 · 16 · 18 · 24 · 32 | no máx. 4 tamanhos por tela |
| Espaçamento | 4 · 8 · 12 · 16 · 24 · 32 | grade de 4, ritmo de 8 |
| Raios | 4 chip · 8 controle/painel · 12 modal · pílula só em toggle/avatar | |
| Movimento | 0,12 s / 0,18 s / 0,28 s, `Quad/Out` | respeitar `ReducedMotionEnabled` |
| Alvo de toque | 44 px mínimo (48 primário) | |

## 3. Regras de execução

1. Nenhuma instância existente foi **renomeada ou removida** com dependência de script - exceto três `TextLabel` da Loja renomeados para `Title`/`Description` depois de confirmar que os scripts os acessam por classe, não por nome.
2. Só foram **adicionados** filhos de layout (`UICorner`, `UIStroke`, `UIPadding`, `UISizeConstraint`, `UIAspectRatioConstraint` quando faltava).
3. Nos scripts, só blocos **visuais** foram trocados (paleta, fonte, tamanho, tween, estado visual). Conexões de evento, remotes, ids de gamepass e fluxos foram preservados linha a linha.
4. Todo script alterado passou por `loadstring` no Studio logo após a edição.

## 4. Redesign por GUI

### 4.1 Loja (`StarterGui.Loja`)

| | |
| --- | --- |
| Papel | Loja de gamepasses (VIP, Dinheiro 2x, Rádio) |
| Scripts | 6 `LocalScript`s (1 deles `DragScript`) |

**Antes** (Confirmado em [[02 - Inventário de GUIs]] §5/S6 e [[05 - Auditoria Multiplataforma]] §5.2): painel 0,88×0,85 com `UIAspectRatioConstraint` 2:1; 3 cartões de 0,46 de largura com botões de compra **fixos em 458 px** (fora da tela em vários aparelhos); títulos em Michroma 54; texto branco sobre `#F0B428` (1,86:1), `#28C864` (2,20:1) e `#B446DC` (4,33:1); botão fechar 77×25; entrada dupla (botão interno + TopbarPlus).

**Depois**: painel `Surface` ancorado ao centro, `Size 0.9 × 0.8` com `UISizeConstraint 280×240 … 720×520` (o `AspectRatio` 2:1 foi removido), raio 8, borda 1 px. Cabeçalho com título Michroma 24 e fechar 88×44 (`Ghost`). Os três produtos viraram **linhas empilhadas** de 94% da largura: imagem 64², título Gotham Bold 18, descrição Gotham 14 muted e CTA `Accent` 44 px com rótulo `TextOnAccent` (6,63:1). Nada mais depende de 458 px.

**Instâncias alteradas**: `ScreenGui` (insets), `BTN_OPENLOJA` (+`Icon`), `Frame` (+`UISizeConstraint`, -`UIAspectRatioConstraint`), `LojaTitle`, `BTN_FECHA`, `VIP`/`DINHEIRO2X`/`RADIO` (+`Title`, `Description`, `ImageLabel`, CTA).
**Scripts alterados**: `BTN_OPENLOJA.OPENLOJA` (`applyTheme` agora aplica tokens; a criação do `HeaderLine` e todo o ramo mobile foram mantidos); `VIP`, `DINHEIRO2X`, `RADIO` (estado "Comprado" com tokens).
**Preservado**: `MouseButton1Click` das compras, `MarketplaceService` e ids de gamepass, `PromptGamePassPurchaseFinished`, TopbarPlus, `MobileScroll`, `DragScript`, `BTN_FECHA.LocalScript`.
**Pendente (outros agentes)**: `Activated` (Rafael), `SelectionGroup`/foco, repaint do `UIController` (§5).

### 4.2 Rádio (`StarterGui.RadioGUI`)

| | |
| --- | --- |
| Papel | Player de rádio (ID, play/pause, volume, velocidade, mostrar/esconder) |
| Scripts | 3 `LocalScript`s |

**Antes** (05 §5.1): painel 300 px fixo com `AspectRatio 0.65`; 11 botões abaixo de 44 px (35-40); Michroma em tudo (14 px no corpo, 60 px no botão de topo); texto branco sobre `#5078C8` (4,32:1) e seleção **só por cor**; no mobile o script forçava **320×480** e Mostrar/Esconder caíam fora da tela (y=375-410 num viewport de 338).

**Depois**: painel `0.92 × 0.86` com `UISizeConstraint 280×304 … 420×560`; layout compacto em linhas - título Michroma 20, input de ID 44 px, Reproduzir (Accent) / Pausar (secundário) 44 px lado a lado, e três linhas `rótulo + controles` (VOLUME, VELOCIDADE, EXIBIÇÃO) com botões de 44 px. A seleção de volume/velocidade agora é `Accent` + texto `TextOnAccent` + sufixo **"✓"** (não depende só de cor) e respeita movimento reduzido.

**Instâncias**: `ScreenGui`, `BTN_RADIO` (+`TextLabel`), `GUI_RADIO` (+`UISizeConstraint`, -`AspectRatio`), `Title`, `TextBox`, `BTN_PLAY`, `BTN_PAUSE`, `BTN_VOL1-3`, `BTN_SPD1-3`, `BTN_MOSTRAR`, `BTN_ESCONDER`, `BTN_FECHA`, `HeaderLine`.
**Scripts**: `GUI_RADIO.LocalScript` (bloco de tema tokenizado; laço de seleção com ✓/motion; conexões intactas) e `BTN_RADIO.LocalScript` (tamanho fixo 320×480 → escala responsiva). `DragScript` intocado.
**Preservado**: todos os `RadioAction:FireServer("Play"/"Pause"/"Volume"/"Speed"/"Show"/"Hide")`, visibilidade por gamepass, TopbarPlus, `MouseButton1Click`.
**Pendente**: `Activated`, foco/gamepad (Rafael); hover só no mouse.

### 4.3 Configurações (`StarterGui.ConfiguracoesUI`)

| | |
| --- | --- |
| Papel | Painel de ajustes (Auto JJS, mutar rádio, volume) |
| Scripts | 1 (`ConfigLogic`) |

**Antes** (05 §5.6): painel quadrado com `AspectRatio` normalizado em runtime; fechar 40×40; toggles 50×26; slider com **10 px de altura**; texto de 8 px; toggles sem estado textual (só knob+cor); engrenagem escura sobre fundo escuro (1,25:1).

**Depois**: painel `0.9 × 0.8` com `UISizeConstraint 300×320 … 420×560`, raio 8, borda; título Michroma 20; fechar 44×44; linhas `SurfaceRaised` de 56/72 px em lista com 8 px de espaçamento; **toggle de 84×44** em pílula, com texto **"LIGADO"/"DESLIGADO"** (estado deixa de ser só cor); **slider com área de toque de 44 px** e trilho visual de 6 px com knob 18; engrenagem 48×48 com glifo claro sobre `SurfaceRaised`.

**Instâncias**: `ScreenGui`, `OpenConfigBtn`, `MainPanel` (+`UISizeConstraint`), `Title`, `CloseBtn`, `ListFrame`, `AutoJJS`/`Volume`/`Radios` (+ filhos `ToggleBg`, `Knob`, `SliderBg`, `Track`, `Fill`).
**Scripts**: `ConfigLogic` - tema tokenizado; bloco de normalização do `AspectRatio` removido; tween de abrir/fechar em Scale com movimento reduzido; toggles com estado textual; fill do slider fino dentro do hitbox. `loadstring` OK.
**Preservado**: atributos `Config_AutoJJS`/`Config_MuteRadios`/`Config_Volume`, `Activated` dos toggles, arrasto do slider (mouse/toque), sincronização por `GetAttributeChangedSignal`, TopbarPlus.
**Pendente**: ajuste do slider por gamepad/teclado e botões -/+ (Rafael).

### 4.4 Torre (`StarterGui.TorreUI`)

| | |
| --- | --- |
| Papel | Escolha do tempo do curso da torre |
| Scripts | 1 (`TorreClient`) |

**Antes** (05 §5.5): painel 300×300 fixo; 6 botões de 35 px; X de 30×30 com texto 8 px; fundo `#329632` saturado; sem foco.

**Depois**: painel `0.5 × 0.55` com `UISizeConstraint 280×260 … 480×420`; título 16 px; X 44×44; botões de tempo 44 px (`SurfaceRaised` + hover `Accent`), grade com 8 px de espaçamento.

**Scripts**: `TorreClient` tokenizado (tema, frame, cabeçalho, template, hover, motion). O mecanismo de **template clonado** foi preservado - o tamanho do template continua virando o tamanho da célula da grade.
**Preservado**: `TorreEvent`, tabelas de tempos (torre e parkour), `MouseButton1Click`, fluxo de abrir/fechar.
**Pendente**: `Activated` e foco (Rafael).

### 4.5 Viagem Rápida (`StarterGui.ViagemRapidaGUI`)

| | |
| --- | --- |
| Papel | Lista de destinos de teleporte |
| Scripts | 1 (`ViagemRapidaClient`) |

**Antes** (05 §5.7): `MainFrame` 0,85 quadrado com aspect; título 22 px; fechar 30×30 (texto 8); botões da lista 40 px; hover manual com cores fixas.

**Depois**: painel `0.85 × 0.7` com `UISizeConstraint 300×260 … 460×420`; título Michroma 20; fechar 44×44; lista com scrollbar tokenizada e template de 44 px; botões com padding interno de 12.

**Scripts**: `ViagemRapidaClient` - cores → tokens; abertura com tamanho Scale (sem 380×280 fixo) e easing `Quad` (sem `Back`); hover/pressed com duração de `Motion`; fechar com `Danger`. `loadstring` OK.
**Preservado**: tabela `DESTINOS`, restrição por time, fade de transição de teleporte, remotes, `MouseButton1Click`.
**Pendente**: `Activated`/foco, detecção por `PreferredInput` (Rafael).

### 4.6 KillFeed (`StarterGui.KillFeedGUI`)

| | |
| --- | --- |
| Papel | Feed de abates no canto superior direito |
| Scripts | 1 (`KillFeedClient`) |

**Antes** (05 §5.9): `ListFrame` 350 px fixo em y=10, sob a barra superior no estado salvo; entradas 34 px com fundo `#151D18` a 0,12 de transparência.

**Depois**: `ListFrame` ancorado no topo-direita com margem 16, largura `0.42` com `UISizeConstraint 200…350`, sem fundo próprio; entradas de 32 px em `SurfaceRaised` (transparência 0,15), padding 12, raio 8, Gotham Medium 14. Insets `CoreUISafeInsets`.

**Scripts**: `KillFeedClient` tokenizado (estilo da entrada + fade com movimento reduzido). `loadstring` OK.
**Preservado**: `KillFeedEvent`, `RichText`, alinhamento à direita, destruição após 6 s.
**Pendente**: sanitização do RichText vindo do servidor (fora do escopo visual); `TextScaled` com constraint em TV (Rafael).

### 4.7 Armário (`StarterGui.Armario-Armario`)

| | |
| --- | --- |
| Papel | Armário de acessórios/fardas com mostruário 3D |
| Scripts | 2 (`DragScript`, `bg.UI.LocalScript` 15.684 chars) |

**Antes** (05 §5.3): `bg` 0,9×0,85 com `AspectRatio 2.10`; título 39 px; Fechar ~60×23 e Equipar/Adicionar ~169×34 em telas menores; `UI` de 0,3 de largura sem padding; paleta própria dentro do script.

**Depois**: `bg` com `UISizeConstraint 320×300 … 760×540` (aspect removido), título Michroma 24; `UI` à esquerda em `SurfaceSunken` com scrollbar tokenizada; mostruário com borda; `Adicionar` secundário (44), `Equipar` primário `Accent` (44) e fechar 44×44. No script: **20 literais de cor mapeados para tokens** (fundo, bordas, textos, estados equipado/selecionado/bloqueado/disponível).

**Scripts**: `bg.UI.LocalScript` - `require` do tema adicionado no topo e literais substituídos; nenhuma conexão alterada. `loadstring` OK.
**Preservado**: `ArmarioEvent` (Equip/Add/Sync), lógica de possuir/equipar, câmera do mostruário, `AutoEquip`.
**Pendente**: `Activated` e foco; drag só mouse/toque (Rafael).

### 4.8 Economia (`StarterGui.EconomiaGUI`)

| | |
| --- | --- |
| Papel | HUD de dinheiro + popup de códigos |
| Scripts | 1 (`MainScript`) - **a UI inteira é criada em código** (0 elementos estáticos) |

**Antes** (05 §5.8): HUD inferior-esquerdo 220×50 (mobile 184×48); botão `+` de 38 px; popup 320×200 ancorado ao HUD (no mobile cobria metade da tela); paleta hardcoded idêntica à do tema.

**Depois**: a paleta virou **aliases de token** (`BG`, `PANEL`, `ACCENT`… continuam existindo com os mesmos valores - o resto do script não precisou mudar); `+` com 44 px; valor monetário 16 px; popup **centralizado como modal** (320×200, arrastável pelo cabeçalho); fechar 44×44; feedback 12 px. O botão **RESGATAR** agora é criado por `UIComponents.Button` (variante `Primary`) - ganhou hover/pressed/foco de gamepad do componente e perdeu o hover manual.

**Scripts**: `MainScript` (14 substituições localizadas). `loadstring` OK.
**Preservado**: notação K/M/B/T/Qd, `ResgataCode`/`CodeResult`, `FocusLost`, arrasto pelo header, `MouseButton1Click`.
**Pendente**: os remotes `ResgataCode`/`CodeResult` não existem no DataModel (falha pré-existente, 03 §10); posição do HUD no mobile (Rafael).

### 4.9 Cursor (`StarterGui.CustomCursorGUI`)

| | |
| --- | --- |
| Papel | Cursor customizado + nametag do jogador apontado |
| Scripts | 1 (`CursorHandler`) |

**Antes** (05 §5.10): ponto de 6 px; `NameTag` 150×20 com fundo cinza padrão do Studio e texto `#00FF00` (1,37:1 no pior caso contra o mundo).

**Depois**: ponto de 8 px em `Text` com contorno `Background` de 1 px; `NameTag` com `AutomaticSize.X`, 24 px de altura, `SurfaceRaised` opaco, borda, padding 8 e Gotham Medium 12. As cores do script (aliado/inimigo/neutro) viraram `Success`/`Danger`/`Text`.
**Scripts**: `CursorHandler` (3 constantes). `loadstring` OK.
**Preservado**: detecção de dispositivo híbrido, lógica aliado/inimigo, `RenderStepped`.
**Pendente**: desligar no gamepad e atualizar por evento em vez de `RenderStepped` (Rafael). Insets mantidos em `DeviceSafeInsets` **de propósito**: o ponteiro é posicionado com coordenadas do mouse e mudar o inset desalinharia o cursor do ponteiro real.

### 4.10 Prancheta (`StarterGui.Prancheta`)

| | |
| --- | --- |
| Papel | Recrutamento/aprovação de jogadores |
| Scripts | 1 monólito (`PranchetaManager`, 787 linhas / 25.726 chars) |

**Antes** (05 §5.4): `Selecao` com fundo `#A3A2A5` (cinza padrão do Studio); textos de 9-11 px; paleta hardcoded no monólito.

**Depois**: casca estática alinhada ao tema (painéis `Surface`, bordas 1 px, botões 44 px, textboxes `SurfaceSunken`, título Michroma 24, `Selecao` em `SurfaceSunken`); no `PranchetaManager`: paleta central → tokens (mesmos valores) e os 5 tamanhos de texto abaixo do piso (9/10/11) elevados a 12.

**Scripts**: `PranchetaManager` (bloco de paleta + 5 tamanhos). `loadstring` OK.
**Preservado**: toda a lógica de seleção, aprovação e exportação; o monólito foi mantido em uma peça.
**Pendente**: separação controller/view (Fase 2/3, Heitor); larguras fixas de 273 px no `POPUP_LISTA` (Rafael).

## 5. Decisões registradas para outros agentes

Registradas aqui em vez de mudadas no jogo:

| # | Decisão / achado | Dono | Por quê |
| --- | --- | --- | --- |
| 1 | **`UIController` pode repintar as GUIs redesenhadas** por matching de RGB (`colorMap`, 03 §10 risco 1). Antes do playtest, adicionar opt-out (`SetAttribute("SkipUnifiedStyling", true)`) ou desligar o override | Heitor / Fase 2 | Não é lógica minha; mudar o adaptador é decisão de arquitetura |
| 2 | **Três adaptadores mobile continuam ativos** (`MobileOptimizer`, `MobileGuiAdapter`, `UIController`) e podem sobrescrever tamanhos/`UIScale` do que foi desenhado | Heitor / Rafael | Fase 2 da arquitetura |
| 3 | `MouseButton1Click` **não foi migrado** em nenhuma GUI (Loja, Rádio, Torre, Viagem, Armário, Economia, Prancheta, Cursor) | Rafael | Instrução explícita desta rodada |
| 4 | **Sem foco de gamepad**: nenhum `SelectionGroup`, `SelectedObject` ou tratamento de `ButtonB`. O único `FocusRing` novo vem de `UIComponents.Button` (botão Resgatar da Economia) | Rafael | Console é da auditoria 05 |
| 5 | Hover continua **só no mouse** nas GUIs cujo script usa `MouseEnter` (Torre, Viagem, Rádio, Loja) | Rafael | Requer estados por `SelectionGained` |
| 6 | **HUD do ACS não entrou neste lote** (`ReplicatedStorage.ACS_Engine.HUD`, 70% dos GuiObjects do jogo) | Luna (Rodada 4?) | Lote 1 é só `StarterGui` |
| 7 | `EconomiaGUI` usa remotes **inexistentes** (`ResgataCode`, `CodeResult`) | Heitor / dev | Falha pré-existente, não visual |
| 8 | `04 - Guia de Identidade Visual` **ausente no vault** | Coordenação | Não foi possível lê-lo; identidade veio do `UITheme` |
| 9 | O `PranchetaManager` e o `MainScript` da Economia ainda são **monólitos** | Heitor | Divisão controller/view é arquitetura |

## 6. Verificação

| Verificação | Resultado |
| --- | --- |
| `loadscript`/`loadstring` dos 14 scripts alterados | **14/14 OK** |
| Menor `TextSize` em `StarterGui` | 12 px (era 8) |
| `TextScaled` sem `UITextSizeConstraint` | 0 (era 60) |
| `GuiButton` com lado < 44 px | 0 |
| `ScreenInsets = CoreUISafeInsets` | 9/10 `ScreenGui`s (cursor de fora por alinhamento do ponteiro) |
| Referências de script preservadas | Conferido por marcadores (ex.: `_G.LojaIcon`, `MouseButton1Click`, `topbarIcon:deselect` na Loja) |
| Playtest | **Não executado** (regra da rodada) |
| Git | **Não usado** |

## 7. Próximos passos (Rodada 4)

1. Regenerar `04 - Guia de Identidade Visual` a partir da §2 deste documento.
2. Rafael: `Activated`, `SelectionGroup`/foco, `ButtonB`, binds de gamepad, slider por D-pad.
3. Heitor: opt-out do `UIController`, adaptador único, `UIRegistry`.
4. Camila: QA em 4 tamanhos e 3 inputs; confirmar que os tweens respeitam movimento reduzido.
5. Luna: HUD do ACS e revisão de contraste residual em `RichText` do KillFeed.

## 8. Lote 2 - HUD do ACS e GUIs de runtime (Rodada 5)

> [!info] Método
> Feito no Studio em modo Edit sobre o redesign da Rodada 3 **e** sobre as mudanças de input/console do Rafael ([[05 - Auditoria Multiplataforma]] §I1-I10): nenhum `Activated`, `UINavigation.attach`, anel de foco ou regra de safe area foi desfeito. Edições visuais apenas - fontes, cores, tamanhos, bordas, limites de alvo. Sem playtest, sem git.

### 8.1 O que foi alterado

| Item | Alteração | Verificação |
| --- | --- | --- |
| HUD do ACS (292 `GuiObject`s em `StatusUI`, `GPShud`, `CombatLog`, `CrossHair`, tags) | 68 fontes → Gotham; 82 `TextScaled` desligados; 79 textos brancos → `Text`; 2 botões brancos → `Accent` + `TextOnAccent`; 7 fundos pretos → `Surface`; 2 barras vermelhas → `Danger`; 2 textos escuros → `TextOnAccent`; 1 frame cinza → `SurfaceRaised`; 26 controles mobile com mínimo 44×44; `CombatLog` com limite 220×120…360×300 e fechar 44×44; `DoorTag`/`BreachTag` com `MaxDistance = 80` | Pós-checagem: fontes Gotham 83/83, `TextScaled` 0, texto < 12 px 0 |
| `ACS_Engine.HUD.StatusUI.Stances` / `GPShud.GPS` | 8 constantes fixas de cor → `UITheme` | `loadstring` OK |
| `MainMenu` (`StarterPlayerScripts.LoadingUI`) | 14 cores → `UITheme` | `loadstring` OK |
| `PrisaoOficialGui` / `PrisaoPresoGui` (`StarterPlayerScripts.PrisaoClient`) | 26 cores → `UITheme`; TextSize 13 → 14 | `loadstring` OK |
| `HeistHUD` / `HackMinigameGUI` / `LojaKaliGUI` (`StarterPlayerScripts.HeistClientSystem`) | 11 cores → `UITheme`; `Enum.Font.Code` → Gotham | `loadstring` OK |
| `PixGUI` (`StarterPlayerScripts.PixClientSystem`) | 9 cores → `UITheme` | `loadstring` OK |
| `AdminBarGui` (`StarterPlayerScripts.AdminBarClient`) | 12 cores → `UITheme` | `loadstring` OK |
| `PrivateServerGui` (`StarterPlayerScripts.PrivateServerClient`) | 15 cores (script já usava os valores do tema hardcoded) → tokens; 11→12, 13→14 | `loadstring` OK |
| `RecrutamentoGUI` (`ReplicatedStorage.Gd.Recrutamento.LocalScript`) | 15 cores → `UITheme` | `loadstring` OK |
| `SoftShutdownUI` (`ServerScriptService.SoftShutdown`) | 2 cores → `UITheme` | `loadstring` OK |
| `PlayerTag` (`ServerScriptService.Billboard`) | 2 cores → `UITheme` | `loadstring` OK |
| `ArmarioUI` - **24 cópias** em 5 bases (`Build-EB`, `Base-PE`, `Base-CIE`, `Base-BAC`, `Base-FE`) | Cores hardcoded (que já batiam com o tema) → tokens; `UIStroke` 2 → 1 px; `TextScaled` sem limite → 20/12 px fixos | **24/24** `loadstring` OK |
| `Hitmarker` (`ACS_Engine.Modules.Hitmarker`) | 8 constantes de cor → `UITheme` | `loadstring` OK |

**Total do Lote 2: 36 scripts/cópias alterados, 36 `loadstring` OK, 0 erros.**

### 8.2 O que foi avaliado e deixado sem mudança (de propósito)

| Item | Por quê |
| --- | --- |
| Gradientes dinâmicos de vida/fome/sede/oxigênio (`FomeSede`, `Stances`, `ACS_Framework`) | A cor é calculada a partir do valor - é informação semântica, não paleta. Trocar por token perderia a leitura de estado. |
| `ViagemTransition` (`ViagemRapidaClient`) | Overlay preto full-bleed de teleporte: não usa paleta de UI e já cumpre a função. |
| Billboard de projétil (`ACS_EventHandler:403`, `ACS_Framework:1578`) | Transitório, com `ImageColor3` dinâmico (`BColor`); não é UI de leitura. Mexer no núcleo do ACS por um rastro de bala traria risco sem ganho visual. |
| 9 linhas da mira (frames brancos) | A mira precisa ser branca para ser visível sobre qualquer cena. |
| `TeamTagUI` | Desabilitada no DataModel (documentado em 02 §8.2). |

### 8.3 Preservado e pendente

**Preservado:** toda a lógica de gameplay do ACS (`Main`, `FomeSede`, `InteractionMenu`, `MobileUI`, `ACS_Framework`, `CLS`), os remotes, os ids de gamepass, os fluxos de prisão/heist/PIX/admin/servidor privado/recrutamento, e todas as mudanças do Rafael (input, navegação, safe area).

**Pendente (para a Rodada 4/QA):**
- Legibilidade do texto do ACS **sobre o mundo 3D**: as cores foram tokenizadas, mas não há fundo de apoio atrás de textos críticos - validar com screenshot em playtest (não foi possível avaliar imagens nesta sessão).
- `TargetSize` real dos controles mobile em aparelho físico (o constraint de 44 foi adicionado, mas sobreposição em telas pequenas precisa de QA).
- `UIComponents` não foi adotado no HUD do ACS nem nas GUIs de runtime construídas em código: as factories criam instâncias novas e todas essas GUIs são referenciadas por scripts existentes - a adoção pertence à migração controller/view (Fase 2/3). A única adoção em caminho real foi o botão "Resgatar" da Economia (§4.8).
- Hover-only restante em Torre/Viagem/Rádio/Loja/Armário (foco por gamepad usa o anel do `UINavigation`).

## 9. Ops Center (Rodada 6)

> [!info] Contexto
> Especificação: `vault\14 - EB Evolution\09 - Centro de Operacoes.md` (9 telas, envelope de payload, catálogo `ops.*`, estados). Construção da GUI do cliente em `StarterGui.OpsCenter` com `UITheme` v2 / `UIComponents` v1. Sem playtest, sem git.
> Studio nesta rodada: `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`.

### 9.1 O que foi construído (aplicado no Studio)

| Item | Detalhe |
| --- | --- |
| `StarterGui.OpsCenter` (ScreenGui) | `DisplayOrder = 24` (camada `Panel`), `CoreUISafeInsets`, `IgnoreGuiInset = false`, `ClipToDeviceSafeArea`, `ResetOnSpawn = false`, `Enabled = false` (é aberta pelo `InterfaceService`, não sozinha) |
| Shell | `Root` 0,94×0,90 com `UISizeConstraint 300×260…960×600`, `Surface`, raio 8, borda 1 px |
| Cabeçalho | Emblema "EB", título Michroma 20 "CENTRO DE OPERAÇÕES", chip de status "NORMAL", botão fechar 44×44 (`Action = close`) |
| Abas | 9 botões de 112×44 em `ScrollingFrame` horizontal: Visão geral, Mapa, Divisões, Efetivo, Treinamentos, Comunicados, Agenda, Estatísticas, Administração |
| Corpo | 9 `ScrollingFrame`s (um por `screenId`), só o primeiro visível, `UIListLayout` + 16 px de padding |
| Rodapé | "DADOS DE EXEMPLO · MOCK LOCAL (STUDIO)" + versão do serviço/schema |
| Tamanho | ~805 descendentes no total |

**Conteúdo por tela (fiel à especificação):**

| Tela | Blocos |
| --- | --- |
| Visão Geral | 4 KPIs (efetivo, treinamentos, comunicados, ocorrências), chips das divisões, próxima agenda, último comunicado |
| Mapa | legenda, 13 zonas clicáveis (atributos `ZoneId/ZoneName/ZoneStatus/ZoneOcc/ZoneNote/ZoneMasked`), detalhe da zona selecionada, ações "Ver treinamento" / "Voltar ao mapa" |
| Divisões | linha de situação + 3 cartões de divisão com buckets |
| Efetivo | chips de filtro, tabela (patente, nome, divisão, time, detalhe), paginação |
| Treinamentos | ativos (cartão + Alistar-se/Encerrar), programados, encerrados recentes |
| Comunicados | cartões com prioridade, data, autor, corpo e "Marcar como lido" + contagem |
| Agenda | HOJE com RSVP (Confirmar/Talvez/Ausente), próximos 7 dias, depois, últimos 7 dias |
| Estatísticas | 8 linhas chave/valor (efetivo, times, níveis, treinamentos, comunicados, agenda, ocorrências, economia) |
| Administração | sessão, serviço, dependências (chips), coleções, auditoria, degradado |

### 9.2 Estados e camada de dados

- Cada tela tem **camada de estado**: `StateBanner` (degradado), `StateEmpty`, `StateError` (com "Tentar novamente") e `StateDenied` ("Acesso restrito"). `ready`/`degraded` mostram conteúdo; `degraded` mostra a faixa de aviso.
- `MockState` / `MockState_<screenId>` como atributos do `ScreenGui` permitem forçar qualquer estado em Studio para QA.
- **Camada de dados plugável**: a GUI consome `requestView(screenId)`; em produção essa função chama o `InterfaceService` (payload do `OpsCenterService`, já filtrado pelo servidor). O mock só roda em Studio (`RunService:IsStudio()`) e cada tela tem `state = "ready"`.
- Toda ação (aba, zona, botão de ação) passa por um despachante único; em Studio ele mostra uma notificação "Ação enviada ao servidor (mock)", fora de Studio apenas `warn` - nenhuma permissão é decidida no cliente.
- Nenhum botão decorativo: abas navegam, zonas atualizam o detalhe, ações existem só onde a especificação define ação.

### 9.3 Controlador - aplicado e verificado

O `LocalScript` `OpsCenterController` (5.800 chars) foi aplicado em `StarterGui.OpsCenter` e **passou por `loadstring` OK**. Ele conecta: abas (via atributo `Action = "tab:<screenId>"`), camada de estados (`applyState`), seleção de zona do mapa (atualiza o detalhe a partir dos atributos da zona), ações (refresh/reset/mock) e `UINavigation.attach(root, { onClose })` para foco e fechamento por B.

**Testes de lógica pura (sem playtest):**

| Verificação | Resultado |
| --- | --- |
| `loadstring` do controlador | OK |
| Abas que apontam para uma tela existente | 9/9 |
| Zonas com atributos completos (`ZoneName`, `ZoneStatus`, `ZoneMasked`) | 13/13 |
| Telas com camada de estado completa (banner/empty/error/denied) | 9/9 |
| `UINavigation.attach` disponível no módulo | sim |
| Smoke test do chunk real (com `script.Parent` resolvido) | OK - exatamente 1 tela visível, Visão Geral selecionada |

O que só o QA com controle real pode validar: foco D-pad entre os controles, anel de foco, fechamento por B/Escape e o layout nos 4 tamanhos de tela.

### 9.4 Preservado

Nenhuma GUI ou script existente foi alterado para construir o Ops Center (só uma `ScreenGui` nova em `StarterGui`). As mudanças do Rafael (`Activated`, `UINavigation`, safe area) não foram tocadas.

### 9.5 Pendências

| # | Pendência | Dono |
| --- | --- | --- |
| 1 | ~~Aplicar o `OpsCenterController` + `loadstring`~~ - **concluído**: aplicado e verificado (§9.3) | Luna |
| 2 | Transporte real: `InterfaceService` ↔ `OpsCenterService` | Equipe 8 / EB Core |
| 3 | `ops.*` no `Policy` + `audit.read` | Equipe 1 |
| 4 | Cadastro do remote no `ACRemoteRegistry` e do `UIRegistry` | Equipe 2 / Heitor |
| 5 | Deep link `InterfaceService:Open(player, "Ops.<Tela>")` e HUD `OpsStatus` | Equipe 8 |
| 6 | Filtrar abas por `screens[].available` no payload real (hoje o mock mostra as 9) | Luna + Equipe 8 |
| 7 | QA de layout em telefone/tablet/TV e navegação por gamepad | Camila/Rafael |

## 10. Links

[[Brief do Redesign]] · [[01 - Pesquisa e Diretrizes]] · [[02 - Inventário de GUIs]] · [[03 - Arquitetura do Sistema de UI]] · [[04 - Guia de Identidade Visual]] · [[05 - Auditoria Multiplataforma]] · [[Equipe de Revisão]]

## 10. Correções do Armário (Rodada 6 - investigação com playtest)

> [!info] Método
> Investigação com a skill `systematic-debugging` (causa raiz antes da correção) no Studio `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`, em 2026-12-17. Playtest autorizado pelo dono, que reportou "a GUI do armário está muito bugada". Viewport de teste: **1006×497** (padrão do Studio), entrada real de teclado/mouse via MCP. **Gamepad físico e toque não existem nesta máquina** - não testados. Sem git.

### 10.1 Bugs encontrados (com evidência)

| # | Grav. | Onde | Sintoma | Evidência |
| --- | --- | --- | --- | --- |
| A1 | S2 | `Armario-Armario.bg.UI.LocalScript` + layout estático | Conteúdo fora do painel e sobreposições: a lista `UI` terminava em **471,2** com o painel terminando em **417**; `SelectedLabel`/`StatusLabel` tinham 646 px de largura e terminavam em **x=1005,6** (painel em 883, tela de 1006); `StatusLabel` (bottom 369) sobre os botões (top 357); `CountLabel` (bottom 426,8) abaixo do painel; `SearchBox` (y=47,5) sobre o título (30-62) | Medições de `AbsolutePosition`/`AbsoluteSize` em runtime |
| A2 | S2 | idem | Itens na metade de baixo da lista **não recebiam clique** (ficavam sob o HUD). `BTN_BOINA_BRANCA` em y=427 era inalcançável; reposicionado em y=271, funcionou | `GetGuiObjectsAtPosition` + clique real |
| A3 | S2 | `AdminBarGui.CommandInput` (AdminBarClient) | Os botões EQUIPAR/AUTO-EQUIP não respondiam para o dono (admin): o TextBox de 380×50 da barra de admin, invisível com a barra fechada (largura 0, `ClipsDescendants=false`), consumia o clique. Probe de `Activated` não disparava; com o TextBox oculto, disparou | `GetGuiObjectsAtPosition`, probe `Activated` |
| A4 | S3 | `bg.UI.LocalScript` | Na primeira abertura a lista vinha **rolada até o fim** (`CanvasPosition` no máximo: 156 / 1204 / 164) | Medição em runtime; `UINavigation` deixa o foco visível |
| A5 | S3 | `bg.UI.LocalScript` | `CountLabel` contava **todos** os `Accessory` do personagem (avatar padrão, `Radio`), divergindo do servidor, que conta só o catálogo | Código + comparação com `ArmarioService.countEquippedAccessories` |
| A6 | S3 | `ServerScriptService.ArmarioService` | **Auto-equip não idempotente**: `equipAccessory` alterna (equipa/desequipa) e `PatenteService` dispara `TriggerAutoEquip` em `loadingFinished`, `setupCharacter` (2×) e mudança de `Team` - o segundo disparo desequipava o que o primeiro equipou | `PatenteService:105,121,134,171` + `equipAccessory:281-285` |
| A7 | S3 | 24× `PROMPT.ProximityPrompt.LocalScript` | `player.PlayerGui["Armario-Armario"]` sem `WaitForChild` (F-02 do relatório de RP): erro se a GUI ainda não replicou | Código (24 cópias idênticas) |
| A8 | S4 | `bg.UI.LocalScript` | `BTN_FECHA` é 44×44 mas o script escrevia "FECHAR" (texto cortado); rotação do mostruário continuava em `RenderStepped` com a GUI fechada (QA-21); `WaitForChild("AutoEquip", 10)` no topo bloqueava a montagem inteira e o fallback criava uma pasta no cliente | Código + medição |
| A9 | S4 | 24× `Armario-armario.Part.Script` (billboard) | QA-43: `require(UITheme)` falha em thread sandboxed. **Já mitigado no código atual** (pcall + fallback de cores); 24/24 `ArmarioUI` foram criadas no playtest. Restam 24 avisos no Output (ambiente), sem erro funcional | Console do playtest + contagem de `BillboardGui` |

### 10.2 Correções aplicadas

| Script | Mudança | Verificação |
| --- | --- | --- |
| `StarterGui.Armario-Armario.bg.UI.LocalScript` | Layout responsivo por `AbsoluteSize` para `UI`, `SearchBox`, labels, `Mostruario` e botões; reset de rolagem ao abrir/recarregar; contagem espelhando o catálogo; `BTN_FECHA` de volta ao "✕" 18 px; rotação só com a GUI ativa; `AutoEquip` sem espera bloqueante e sem pasta no cliente; `CanvasSize` manual removido | `loadstring` OK |
| `ServerScriptService.ArmarioService` | `ensureEquipped` idempotente nos dois laços (`TriggerAutoEquip` e `CharacterAdded`); `onPlayerAdded` nomeada + laço de jogadores já presentes | `loadstring` OK |
| `StarterPlayer.StarterPlayerScripts.AdminBarClient` | `CommandInput.Active/Visible = isVisible` (correção transversal: sem ela, botões no terço inferior de qualquer GUI não recebem clique) | `loadstring` OK |
| 24× `Workspace.*.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` | `WaitForChild("PlayerGui")` + `FindFirstChild`/`WaitForChild` com timeout e `warn` | 24/24 compilam |

### 10.3 Verificação no playtest (pós-correção)

- **Layout medido**: `UI` bottom **401** ≤ painel **417**; título **62** < `SearchBox` **70**; `SelectedLabel` right **866** ≤ **883**; `StatusLabel` bottom **325** < botões **357**; `CountLabel` bottom **349** < **357**; `BTN_FECHA` = "✕".
- **Fluxos reais**: item clicado → EQUIPAR = "Desequipado." (8/9) → EQUIPAR = "Equipado." (9/9); AUTO-EQUIP = "Removido do auto-equip." (8) → "Adicionado ao auto-equip." (9); FECHAR fecha (`Enabled=false`); abertura pelo `ProximityPrompt` com a tecla E (`Enabled=true`); **24** `BillboardGui` "ArmarioUI"; `TriggerAutoEquip` disparado **2×** manteve **9/9** equipados (com o código antigo o segundo disparo desequiparia todos).
- **Busca e arrasto**: filtro "boina" → 2 itens visíveis, status "Filtro aplicado."; arrastar pelo título moveu o painel de (123, 22) para (243, 81).
- **PlayerData** (jogador de teste `thcruz`, UserId 416122579): antes `{version=1, Dinheiro=0}`; depois `{version=1, Dinheiro=0}`, sem `__sessionLock` - **sem perda**. Observação de transparência: uma leitura intermediária, durante outra sessão de playtest concorrente, mostrou `Dinheiro=123`, que não persistiu - atividade fora do armário.
- **AutoEquip_v2** (416122579): mesmos 9 itens antes e depois; a ordem original foi restaurada após o teste de toggle.
- **Snapshots** (`game-source/`, tamanho + Adler-32 do Source, iguais ao Studio): `Armario UI 18129|2265833751`, `ArmarioService 13611|1626928100`, `AdminBarClient 12597|3292330817`, `PROMPT 399|4072311191`; `Part 3604|363007493` e `DragScript 1638|3593416115` inalterados.

### 10.4 Não testado

- Gamepad físico/console, toque/mobile real e captura visual (imagens não inspecionáveis nesta sessão).
- As 24 cópias individuais em jogo: foram editadas por fonte idêntica (24/24) e verificadas por compilação; apenas uma foi exercitada pelo prompt no playtest.
- Compras, DataStore em servidor ao vivo e as demais GUIs fora do armário.

### 10.5 Observações para os donos

- A correção do `AdminBarClient` é **transversal** (não só do armário) e deve ser validada por quem cuida da barra de admin.
- `UIController` continua sobrescrevendo o tamanho do painel do armário (`0,96×0,9`, máx. 1100×650; QA-50). O layout novo se adapta a qualquer tamanho, mas a decisão de "quem manda no tamanho" segue aberta.
- QA-43, QA-46 e QA-21 do [[07 - Relatório de QA]] ficam endereçados por esta rodada; foco de gamepad (QA-20/QA-32) continua com o Rafael.
