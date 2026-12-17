# 01 - Pesquisa e Diretrizes

| Campo | Valor |
|---|---|
| Autora | Marcela Viana - UI/UX Researcher (agente 1) |
| Rodada | 1 - Investigação |
| Data | 16/12/2026 |
| Status | **Referência obrigatória** para os agentes 2-5 |
| Escopo | Pesquisa e diretrizes. Nenhuma edição foi feita no Studio. |
| Jogo | Exército Brasileiro [EB] - `studio_id f4086611-5482-4136-b54c-4a6a44edff81` |
| Inspeção | Studio em modo Edit, somente leitura, via `execute_luau` (Roblox Studio MCP) |
| Links | [[Brief do Redesign]] · [[Equipe de Revisão]] |

## 0. Como usar este documento

Este documento é a base comum da equipe. Ele é dividido em três partes:

1. **Diagnóstico** (§3): o que existe hoje no jogo, com evidência e caminho de cada afirmação.
2. **Princípios e diretrizes** (§4-§5): o que a documentação oficial e a prática da indústria recomendam, traduzido para propriedades concretas do Roblox.
3. **Direção e limites** (§6-§8): proposta de identidade para a Rodada 2, oportunidades priorizadas e proibições.

**Nenhuma GUI deve ser redesenhada sem consultar §5 e §8.**

### Legenda de evidência

| Marcador | Significado |
|---|---|
| **Confirmado** | Lido diretamente no DataModel (caminho citado) |
| **Inferido** | Deduzido de padrões encontrados; não verificado em playtest |
| **Desconhecido** | Só pode ser respondido com playtest/QA |
| **Oficial** | Recomendação da documentação oficial da Roblox |
| **Consenso** | Prática consolidada da indústria ou do DevForum |
| **Recomendação** | Opinião fundamentada da equipe, sujeita a teste |

## 1. Sumário executivo

O jogo não tem um sistema de UI: tem **quatro dialetos visuais concorrentes**, oito famílias de fonte e dezenas de tamanhos de texto, cores e raios sem token. O esforço de redesign é menos "pintar bonito" e mais **unificar**.

- **Confirmado:** `StarterGui` tem 10 `ScreenGui`s com estilos incompatíveis entre si: painéis verde-militares (`StarterGui.Prancheta`), cinza/branco utilitário (`StarterGui.ConfiguracoesUI`, `StarterGui.Loja`), botões verdes/vermelhos saturados (`StarterGui.TorreUI`) e o HUD do ACS branco (`ReplicatedStorage.ACS_Engine.HUD.StatusUI`, 253 fundos `#FFFFFF`).
- **Confirmado:** existem **7 famílias de fonte** em uso (Michroma, GothamSSm, LegacyArial, SourceSansPro, RobotoCondensed, Arial, Jura). A documentação da Roblox recomenda limitar variações de fonte e tamanho.
- **Confirmado:** o menor texto do jogo tem **8 px** (`StarterGui.ConfiguracoesUI.MainPanel.ListFrame.AutoJJS.ToggleBg`, `StarterGui.TorreUI.Frame.TextButton`, `StarterGui.ViagemRapidaGUI.MainFrame.BtnFechar`). A Roblox recomenda não usar texto abaixo de 9 e o mínimo legível em mobile é ~14.
- **Confirmado:** **60 objetos de texto usam `TextScaled = true`**, mas só existem 9 `UITextSizeConstraint` no total. `TextScaled` sem limite é um dos problemas de legibilidade mais citados na documentação.
- **Confirmado:** **zero `UIPadding`** em toda a `StarterGui`. O espaçamento interno é feito com Position/Size manual, o que explica o aperto visual e a inconsistência.
- **Confirmado:** 69 textos com fundo mensurável foram avaliados; **16 (23%) ficam abaixo de 4,5:1** de contraste WCAG AA. O pior caso é `#FFFFFF` sobre `#FFFFFF` (1,00:1) em `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Old.OtherAberto.TratarFeridasAberto.BloodBag`.
- **Confirmado:** **17 scripts usam `MouseButton1Click`** e apenas **2** usam `Activated` (`StarterGui.ConfiguracoesUI.ConfigLogic`, `StarterPlayer.StarterPlayerScripts.PrisaoClient`). `MouseButton1Click` **não dispara** com seleção por gamepad. Nenhum script trata `GuiService.SelectedObject`/`GuiNavigation`.
- **Confirmado:** já existe uma boa fundação em `ReplicatedStorage.UITheme`: paleta verde-militar escura, Gotham, raio 8, alvo de toque 44 px e breakpoints 900/500. Ela é usada por apenas 1 script. **A recomendação central é adotá-la como fonte única de tokens e estendê-la**, em vez de criar outro tema.

### As 10 regras de ouro

1. **Um token, um lugar.** Cor, fonte, raio e espaçamento vêm de `ReplicatedStorage.UITheme` (ou do design system que o substituir). Nunca hardcode hex em GUI.
2. **Duas famílias de fonte, no máximo.** Display (títulos) + body (texto). Sem exceções.
3. **Texto nunca abaixo de 10 px; em mobile, 14 px** para conteúdo interativo. Legendas podem ter 12 px no desktop.
4. **Familia de texto = escala fixa + `AutomaticSize`**; `TextScaled` só com `UITextSizeConstraint` e quando inevitável.
5. **Contraste mínimo 4,5:1** para texto e **3:1** para ícones/bordas de controles; nunca depender só de cor.
6. **Contêiner em Scale, conteúdo em Offset.** Botões de ~44 px e texto de 14 px são legíveis em qualquer tela; o painel se adapta.
7. **Toda interação usa `Activated`**, nunca `MouseButton1Click`; todo menu tem foco inicial e navegação por D-pad definidos.
8. **Espaçamento em grade de 4 px** (ritmo de 8): 4, 8, 12, 16, 24, 32. Use `UIPadding`/`UIListLayout.Padding`, não posição manual.
9. **Nenhum elemento decorativo sem função e nenhum interativo sem estado visível** (hover, pressed, selected, disabled).
10. **Testar em 4 tamanhos** (telefone, tablet, desktop, TV/console) e nos 3 inputs (toque, mouse/teclado, gamepad) antes de declarar pronto.

## 2. Metodologia e fontes

### 2.1 Inspeção no Studio (somente leitura)

| O que foi inspecionado | Como | Resultado |
|---|---|---|
| `StarterGui` (10 `ScreenGui`s, 68+ descendentes interativos) | `execute_luau` no DataModel Edit | §3 |
| `ReplicatedStorage.UITheme` | leitura do `ModuleScript.Source` | §3.8 |
| `ReplicatedStorage.ACS_Engine.HUD` (`StatusUI`, `GPShud`, `CombatLog`, `CrossHair`, `DoorTag`, `BreachTag`, `TeamTagUI`) | contagem de propriedades e tokens | §3.1 |
| Eventos de input nos scripts de UI | varredura de `Source` por `MouseButton1Click`, `Activated`, `MouseEnter`, `PreferredInput` etc. | §3.5 |
| Contraste texto/fundo | cálculo de luminância relativa (WCAG) no ancestral opaco mais próximo | §3.6 |

Nenhum playtest foi executado nesta rodada (Read-only). Comportamento em jogo é marcado como **Desconhecido**.

### 2.2 Fontes externas

Foram consultadas documentação oficial da Roblox, o DevForum e material de UX de jogos. A lista completa com links está em §11.

## 3. Diagnóstico do estilo atual

### 3.1 Visão geral: quatro dialetos visuais

| Dialeto | Onde | Evidência (Confirmado) | Leitura |
|---|---|---|---|
| **Verde-militar escuro** | `StarterGui.Prancheta`, `ReplicatedStorage.UITheme` | `Prancheta`: fundos `#2D693C` x5, `#1D2821` x4, `#151D18` x3; Gotham; 14 `UIStroke` `#314639` | É o estilo mais coerente e mais próximo da identidade EB |
| **Cinza/branco utilitário** | `StarterGui.ConfiguracoesUI`, `StarterGui.Loja`, `StarterGui.ViagemRapidaGUI`, `StarterGui.KillFeedGUI` | `ConfiguracoesUI`: `#A3A2A5` x6 e `#FFFFFF` x3; `Loja`: `#FFFFFF` x10; `KillFeedGUI`: frame `#A3A2A5` | `#A3A2A5` é a cor padrão de Frame do Studio: sinal de elemento não estilizado |
| **Arcade saturado** | `StarterGui.TorreUI`, `StarterGui.ViagemRapidaGUI`, badges da `Loja` | `TorreUI`: `#329632` x5, `#C83232` x1; `Loja`: badges `#F0B428`, `#28C864`, `#B446DC` | Verde/vermelho puros competem com o HUD e falham contraste |
| **HUD ACS claro** | `ReplicatedStorage.ACS_Engine.HUD.StatusUI` e demais | `#FFFFFF` x253; SourceSansPro x53; cantos totalmente redondos x14 | Não conversa com nenhuma GUI do `StarterGui` |

**Inferido:** cada GUI foi construída em um momento diferente, por mãos diferentes, sem um sistema compartilhado. Isso não é um problema estético pontual; é ausência de design system.

### 3.2 Tipografia atual

| Fonte | Ocorrências | Onde / problema |
|---|---|---|
| Michroma (Regular/Bold) | 33 objetos em `StarterGui` | `StarterGui.RadioGUI.GUI_RADIO.*` em 14 px (fonte display larga usada como body); `StarterGui.RadioGUI.BTN_RADIO` em 60 px |
| GothamSSm (Bold/Medium/Heavy) | 31 em `StarterGui` + 15 no ACS | Base informal do jogo |
| LegacyArial | 3 | `StarterGui.ConfiguracoesUI.MainPanel.ListFrame.AutoJJS.ToggleBg`, `...Volume.SliderBg`, `...Radios.ToggleBg` - fonte legada |
| SourceSansPro | 53 | `ReplicatedStorage.ACS_Engine.HUD.StatusUI` |
| RobotoCondensed | 10 | ACS |
| Arial | 4 | ACS |
| Jura | 1 | ACS |

**Confirmado:** os tamanhos de texto vão de **8 a 60 px** em `StarterGui` (8, 14, 16, 18, 20, 22, 24, 25, 26, 39, 40, 53, 54, 60) e de **10 a 48 px** no ACS. Só 9 `UITextSizeConstraint` existem, todos em `StarterGui.Prancheta`.

**Oficial (Roblox):** a documentação orienta priorizar legibilidade, evitar fontes decorativas ou finas em excesso, manter poucas variações de fonte/tamanho e usar `UITextSizeConstraint` quando `TextScaled` estiver ativo.

### 3.3 Cor atual

- **Confirmado:** 19 fundos `#FFFFFF` e 18 `#A3A2A5` no `StarterGui`; no ACS, 253 `#FFFFFF`.
- **Confirmado:** 37 textos `#FFFFFF` no `StarterGui` - branco puro é a cor de texto padrão, não uma decisão de paleta.
- **Confirmado:** a paleta do `UITheme` (verde escuro + acento `#54A965`) já representa a identidade EB, mas convive com cinza padrão, branco e verde/vermelho saturados.
- **Confirmado:** 13 cores distintas de `UIStroke` no `StarterGui` (31 strokes; só 14 usam a borda oficial `#314639`).
- **Confirmado:** nenhum `UIGradient` no `StarterGui`; 3 no ACS (`StatusUI`).

**Oficial (Roblox):** limitar o tema de cores a funções; não distinguir elementos só por cor; garantir contraste contra o fundo do mundo 3D.

### 3.4 Forma, profundidade e espaçamento

| Token | Valores encontrados (Confirmado) | Avaliação |
|---|---|---|
| `UICorner` | 5, 6, 8, 10, 12, 15, 16 e cantos 100% arredondados x8 | 8 raios distintos; sem escala |
| `UIStroke.Thickness` | 1,0 / 1,5 / 2,0 | Três espessuras sem regra |
| `UIPadding` | **0 instâncias em `StarterGui`** | Pior achado estrutural: texto encostado nas bordas |
| `UIListLayout` | 7 no total (padding 5, 6, 10, 15) | Layouts manuais predominam |
| `UIScale` | 1 (`StarterGui.Prancheta.UIScale`, `Scale = 1`) | Sem efeito prático |
| `TextScaled` | 60 objetos | Escala inconsistente entre labels irmãos |

**Consenso:** a ausência de padding e a mistura de raios/espessuras são as causas mais visíveis de "cara de amador" em UI da Roblox.

### 3.5 Estados, feedback e input

- **Confirmado:** `MouseButton1Click` em 17 scripts; `Activated` em 2.
- **Confirmado:** `MouseEnter`/`MouseLeave` em 9 scripts (`StarterGui.Armario-Armario.bg.UI.LocalScript`, `StarterGui.Prancheta.PranchetaManager`, `StarterPlayer.StarterPlayerScripts.UniversalHoverEffect` etc.) - hover não existe em toque nem em gamepad.
- **Confirmado:** `SelectionGroup = true` em 7 contêineres (`StarterGui.Armario-Armario.bg.UI`, `StarterGui.Prancheta.Fundo`, `StarterGui.Prancheta.ListaPainel`, `StarterGui.Prancheta.POPUP_LISTA`, `StarterGui.Prancheta.POPUP_LISTA.Selecao`, `StarterGui.ConfiguracoesUI.MainPanel.ListFrame`, `StarterGui.ViagemRapidaGUI.MainFrame.ListFrame`). É uma boa base, mas **nenhum script define `SelectedObject` ou responde a `SelectionGained`/`SelectionLost`**.
- **Confirmado:** `PreferredInput` só aparece em `StarterPlayer.StarterPlayerScripts.Data.LocalScript` (5 ocorrências), não no layout.
- **Confirmado:** todos os 10 `ScreenGui`s usam `ScreenInsets = DeviceSafeInsets` e `IgnoreGuiInset = true`.
- **Desconhecido:** se os menus aparecem corretamente ou cobrem o topo no mobile; se há foco visível ao navegar com controle.

**Oficial (Roblox):** `GuiButton.Activated` funciona para mouse, toque e gamepad; `SelectionGroup` + `GuiService.SelectedObject`/`Select()` são o caminho suportado para consoles; em UI interativa, use `CoreUISafeInsets` e só use `DeviceSafeInsets`/`None` para fundos full-bleed.

### 3.6 Acessibilidade medida

Contraste calculado para 69 textos com fundo opaco identificável (WCAG: mínimo 4,5:1 para texto normal, 3:1 para texto grande e componentes):

| Contraste | Texto | Fundo | Caminho |
|---|---|---|---|
| **1,00:1** | `#FFFFFF` | `#FFFFFF` | `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Old.OtherAberto.TratarFeridasAberto.BloodBag` ("BloodBag") |
| **1,25:1** | `#1B2A35` | `#141419` | `StarterGui.ConfiguracoesUI.OpenConfigBtn` ("⚙️") |
| **1,86:1** | `#FFFFFF` | `#F0B428` | `StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA` ("Comprar") |
| **2,20:1** | `#FFFFFF` | `#28C864` | `StarterGui.Loja.Frame.DINHEIRO2X.BTN_2X_COMPRA` ("Comprar") |
| **2,68:1** | `#FFFFFF` | `#C89628` | `StarterGui.RadioGUI.GUI_RADIO.BTN_PAUSE` ("⏸ PAUSE") |
| **2,72:1** | `#FFFFFF` | `#28B450` | `StarterGui.RadioGUI.GUI_RADIO.BTN_PLAY` ("▶ PLAY") |
| **3,79:1** | `#FFFFFF` | `#329632` | `StarterGui.TorreUI.Frame.TextButton` (5 botões "10s"-"30s") |
| **4,32:1** | `#FFFFFF` | `#5078C8` | `StarterGui.RadioGUI.GUI_RADIO.BTN_SPD2`, `...BTN_VOL2` |
| **4,34:1** | `#EEF4EF` | `#C64545` | `StarterGui.Prancheta.ExportFrame.BtnClose` ("FECHAR") |

**Caveat:** o cálculo usa o ancestral opaco mais próximo; gradientes, transparências e imagens de fundo podem alterar o valor efetivo. Ainda assim, os casos de branco sobre branco e branco sobre verde claro são **Confirmados** por natureza.

**Oficial (Roblox):** a página de acessibilidade recomenda texto legível em todas as telas, contraste suficiente e nunca depender só de cor. Os settings do jogador (`PreferredTransparency`, `PreferredTextSize`, `ReducedMotionEnabled`) devem ser respeitados.

### 3.7 Performance e manutenção (sinais)

- **Confirmado:** 60 `TextScaled` sem constraint → re-layout mais caro (o DevForum da Roblox relata ~10x o custo de layout de `TextScaled`).
- **Confirmado:** 7 famílias e dezenas de tamanhos → pressão na font atlas, com risco de flicker em mobile.
- **Confirmado:** 3 adaptadores mobile concorrentes (`StarterGui.MobileOptimizer`, `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter`, `StarterPlayer.StarterPlayerScripts.UIController`) - arquitetura duplicada.
- **Desconhecido:** custo por frame real; exige MicroProfiler em playtest.

### 3.8 `ReplicatedStorage.UITheme`: a fundação que já existe

O módulo já define (Confirmado, lido do `Source`):

```lua
Colors = {
  Background  = #0C110E, Surface = #151D18, SurfaceRaised = #1D2821,
  Accent      = #54A965, AccentStrong = #70CF82, AccentDim = #2D693C,
  Text        = #EEF4EF, TextMuted = #9DADA2, Border = #314639,
  Danger      = #C64545, Warning = #D3A94B, Success = #46B56A,
}
Fonts  = { Regular = Gotham, Medium = GothamMedium, Bold = GothamBold, Heavy = GothamBlack }
Radius = { Panel = 8, Control = 8, Small = 6 }
Spacing = { TouchTarget = 44, ScreenMargin = 12 }
Breakpoints = { SmallWidth = 900, ShortHeight = 500 }
```

**Recomendação:** esta é a base do design system. Ela está alinhada com a identidade militar/institucional do jogo e com as recomendações da Roblox. O problema não é o tema; é a adoção. Na Rodada 2, estender (não substituir) este módulo com tipografia, espaçamento, opacidade, motion e estilos semânticos.

## 4. Princípios fundamentais

Os princípios abaixo vêm da página oficial **UI and UX design** da Roblox (Oficial) e são complementados por prática de indústria (Consenso).

### 4.1 Hierarquia de informação

A UI deve compartilhar o mais importante primeiro. Pergunte, para cada tela:

- O que o jogador está fazendo agora?
- O que ele precisa saber ou acessar imediatamente?
- Quais decisões ele tem que tomar e que informação sustenta cada uma?
- Com que frequência?

**Aplicação no EB:** durante o combate, HUD de vida/munição/reticle são nível 1; killfeed e rádio são nível 2; loja, armário e configurações são nível 3 (sob demanda). Não deixe Loja e Rádio competindo com o HUD de combate.

### 4.2 Atenção

Ferramentas de atenção, segundo a Roblox: **cor**, **tamanho**, **espaço**, **proximidade** e **movimento**. Use com moderação: se tudo pisca, nada chama atenção.

### 4.3 Linguagem visual

Conjunto deliberado e consistente de forma, cor e estilo que comunicam função, estado e associação. Ícones de uma mesma família devem compartilhar paleta e geometria. Botões devem parecer botões (container, contraste, profundidade sutil).

### 4.4 Convenções

Padrões que jogadores trazem de outros jogos: X fecha no canto superior direito; cinza = indisponível; cadeado = bloqueado; verde = vida, vermelho = dano. Convenções reduzem o custo de aprendizado - só as quebre com justificativa.

### 4.5 Consistência

Vida é sempre verde; o mesmo botão de fechar aparece no mesmo lugar e com o mesmo aspecto; preço inacessível é sempre vermelho. Consistência gera memória muscular.

### 4.6 HUD: "legível quando ignorado"

**Consenso (UI/UX de jogos):** um bom HUD é lido de relance, com visão periférica, sem interromper a ação. Se o jogador precisa parar e ler, o HUD falhou. Prefira posição, tamanho, forma e cor - processados pré-atentivamente - a texto. Separe o que é:

| Camada | Conteúdo | Regra |
|---|---|---|
| **Sempre visível** | Vida, munição, reticle | Posições estáveis e aprendidas |
| **Contextual** | Prompt de interação, hitmarker, notificações, combo | Aparece quando relevante e some |
| **Sob demanda** | Inventário, mapa, loja, configurações | Vai para a pilha de menus, não para o HUD |

### 4.7 Feedback

O jogador precisa saber **o que aconteceu, por que e o que mudou**: hover/pressed/selected, cooldown que termina, dano recebido, compra concluída, cooldown bloqueado (com som/háptico no console). Feedback deve ser proporcional à importância do evento.

### 4.8 Divulgação progressiva (progressive disclosure)

Mostrar o básico primeiro e esconder o avançado em uma tela secundária. É a melhor forma de despoluir, especialmente no console, onde navegar entre telas é mais rápido do que caber tudo em uma só.

### 4.9 Acessibilidade

- Contraste suficiente e texto legível em todas as telas.
- Nunca depender só de cor (acrescente ícone, forma, texto ou animação).
- Respeitar preferências do jogador: transparência, tamanho de texto, movimento reduzido.
- Áudio não pode ser o único canal de informação.

### 4.10 Cross-platform como requisito

Roblox é inerentemente multiplataforma. A UI deve funcionar com toque, mouse/teclado e gamepad, e se adaptar a tamanho e orientação. "Depois a gente vê mobile" não é aceitável neste projeto (regra 4 do Brief).

## 5. Diretrizes práticas para Roblox

Cada subseção tem regra, justificativa e exemplo de propriedades.

### 5.1 Estrutura de containers

| Regra | Propriedade |
|---|---|
| UI de tela vive em `StarterGui` como `ScreenGui`; menus sob demanda começam **desabilitados** e o controller habilita | `ScreenGui.Enabled = false` |
| UI interativa deve limpar a top bar e notch | `ScreenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets` |
| Fundo full-bleed (vinheta, overlay) pode ignorar insets | `ScreenInsets = Enum.ScreenInsets.None` + `IgnoreGuiInset = true` |
| Definir camadas por `DisplayOrder` por família de UI | HUD 10 · painéis 20 · modais 30 · popups 40 · toasts 50 · cursor 9999 |
| UI de HUD sobrevive à morte | `ResetOnSpawn = false` para HUD/menus; `true` só se deve recriar |
| Nomear por função, não por autor | `HUD_Status`, `Menu_Loja`, `Modal_Config` |

> Hoje todos os `ScreenGui`s usam `DeviceSafeInsets` + `IgnoreGuiInset = true` (Confirmado). É o perfil de "fundo full-bleed", não de UI interativa.

### 5.2 Layout e responsividade

**Regra de ouro (Consenso reforçado pela Roblox):** o **contêiner** usa Scale; o **conteúdo** usa Offset. Texto de 14 px e botão de 44 px são legíveis em qualquer tela; o painel se adapta ao espaço.

```lua
-- Contêiner: ocupa a tela, mas não passa de um tamanho máximo
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.92, 0.86)

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(280, 240)
sizeConstraint.MaxSize = Vector2.new(720, 520)
sizeConstraint.Parent = panel

-- Conteúdo: tamanho fixo, layout automático
local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Vertical
list.Padding = UDim.new(0, 8)
list.HorizontalFlex = Enum.UIFlexAlignment.Fill
list.Parent = panel

local padding = Instance.new("UIPadding")
padding.PaddingTop = UDim.new(0, 16)
padding.PaddingBottom = UDim.new(0, 16)
padding.PaddingLeft = UDim.new(0, 16)
padding.PaddingRight = UDim.new(0, 16)
padding.Parent = panel

button.Size = UDim2.fromOffset(160, 44) -- alvo de toque
```

| Necessidade | Use |
|---|---|
| Lista/coluna adaptável | `UIListLayout` (`Padding`, `HorizontalFlex = Fill`, `Wraps`) |
| Um item cresce para preencher | `UIFlexItem` com `FlexMode = Enum.UIFlexMode.Fill` |
| Grade/inventário | `UIGridLayout` dentro de `ScrollingFrame` com `AutomaticCanvasSize` |
| Carrossel/abas | `UIPageLayout` |
| Manter proporção (ícone quadrado) | `UIAspectRatioConstraint` (`AspectRatio = 1`) |
| Limitar tamanho | `UISizeConstraint` (`MinSize`/`MaxSize`) |
| Crescer com o conteúdo | `AutomaticSize` |
| Escalar o grupo inteiro | `UIScale` |
| Adaptar por tipo de tela | `GuiService.ViewportDisplaySize` (`Small`/`Medium`/`Large`) ou Style Queries |

**Evite:** `Offset` puro em posição de tela cheia; `Scale` puro em tamanho de texto/ícone; tamanhos em Scale para células de grade.

### 5.3 Tipografia

| Regra | Detalhe |
|---|---|
| Máximo **2 famílias**: 1 display + 1 body | ex.: Michroma (só títulos) + GothamSSm |
| Escala fixa de tamanhos | 12 caption · 14 body · 16 body strong · 18 subtitle · 24 title · 32 display |
| Piso absoluto | 10 px em qualquer lugar; 14 px em mobile para texto interativo |
| `TextScaled` só com `UITextSizeConstraint` | `MinTextSize >= 14`, `MaxTextSize <= 32` |
| Prefira `AutomaticSize` | Mantém o mesmo tamanho de fonte entre labels irmãos |
| Uma cor de texto por função | primário, secundário/muted, danger, success, warning |
| Não use fonte decorativa em body | Michroma em 14 px é o caso atual (Confirmado) |

```lua
label.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
label.TextSize = 14
label.TextScaled = false
label.TextWrapped = true
label.AutomaticSize = Enum.AutomaticSize.XY

-- Quando TextScaled for inevitável (ex.: BillboardGui):
local constraint = Instance.new("UITextSizeConstraint")
constraint.MinTextSize = 14
constraint.MaxTextSize = 32
constraint.Parent = label
```

**Proibido:** `LegacyArial`; texto 8 px; `TextScaled` + `AutomaticSize` no mesmo label; tween de `TextSize`.

### 5.4 Cor e contraste

| Regra | Referência |
|---|---|
| Texto normal ≥ **4,5:1**; texto grande (≥ 24 px regular ou 18,7 px bold) e ícones/bordas ≥ **3:1** | WCAG 2.2 AA |
| Semântica fixa | Success verde · Warning âmbar · Danger vermelho · Info azul · Accent institucional |
| Nunca só cor | + ícone, rótulo, forma ou animação |
| Testar sobre cena clara, escura e poluída | O HUD fica sobre o mundo 3D |
| Respeitar transparência preferida | `GuiService.PreferredTransparency` |

```lua
local Theme = require(ReplicatedStorage.UITheme)

frame.BackgroundColor3 = Theme.Colors.Surface
frame.BorderSizePixel = 0

local stroke = Instance.new("UIStroke")
stroke.Color = Theme.Colors.Border
stroke.Thickness = 1
stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
stroke.Parent = frame

-- verificação automática de contraste
local ratio = Theme.Colors.Text:GetContrastRatio(Theme.Colors.Surface) -- alvo >= 4.5
```

**Proibido:** branco puro como fundo de painel no HUD; texto branco sobre verde/amarelo claro; `#A3A2A5` como cor final de painel (é o default do Studio).

**Nota sobre tema claro × escuro:** a UI do jogo é predominantemente escura e o `UITheme` já é escuro. O consenso para games é que HUDs escuros com texto claro se integram melhor ao mundo e cansam menos a visão. Manter o tema escuro como padrão.

### 5.5 Espaçamento e composição

- Grade base de **4 px**, ritmo de **8 px**: 4, 8, 12, 16, 24, 32.
- Padding de painel: 16 (desktop) / 12 (mobile). Gap entre itens: 8. Margem de tela: 16/12.
- Agrupe com **proximidade**: itens da mesma função mais próximos; grupos diferentes mais afastados.
- Alinhe tudo a uma grade vertical comum; nada de "olhômetro".
- Alvo de toque: **44×44 px mínimo** (o `UITheme` já tem `Spacing.TouchTarget = 44`), 48 para ação primária.
- Não coloque elementos importantes nas zonas reservadas do mobile (joystick e jump, cantos inferiores).

```lua
local padding = Instance.new("UIPadding")
padding.PaddingLeft = UDim.new(0, 16)   -- tokens de 4/8/12/16/24/32
padding.PaddingRight = UDim.new(0, 16)
padding.PaddingTop = UDim.new(0, 12)
padding.PaddingBottom = UDim.new(0, 12)
padding.Parent = panel
```

### 5.6 Formas, bordas e profundidade

| Elemento | Regra |
|---|---|
| Raio | Escala curta: 4 (chip/badge) · 8 (controle/painel) · 12 (modal) · 100% só em pílula/avatar |
| Borda | 1 px `UIStroke` na cor `Border`; usar `BorderStrokePosition.Inner` para não invadir o layout |
| Profundidade | Prefira níveis de superfície (Background/Surface/SurfaceRaised) a sombras pesadas |
| Gradiente | Só com função (profundidade ou estado); nunca em todo painel |
| Espessura de stroke | Uma só (1 px) para UI; 2 px reservado a destaque de estado |

**Confirmado hoje:** 8 raios distintos, strokes de 1/1,5/2 px e 13 cores de borda → normalizar.

### 5.7 Estados e feedback

Todo controle interativo precisa de, no mínimo:

| Estado | Como | Observação |
|---|---|---|
| Default | Superfície + borda | |
| Hover | Clarear 8-12% ou borda accent | **Só** mouse |
| Pressed | Escurecer / `UIScale` 0.97 | Toque e mouse |
| Selected/Focused | Anel de 2 px `AccentStrong` + ícone | **Gamepad/D-pad** |
| Disabled | `TextTransparency` + ícone de cadeado, não só cor | |
| Loading | Spinner/skeleton, nunca sumir sem feedback | |

```lua
button.Activated:Connect(function()
  -- funciona em mouse, toque e gamepad (A/Cross)
end)

-- foco visível no gamepad
local ring = Instance.new("UIStroke")
ring.Name = "FocusRing"
ring.Thickness = 2
ring.Color = Theme.Colors.AccentStrong
ring.Enabled = false
ring.Parent = button
button.SelectionGained:Connect(function() ring.Enabled = true end)
button.SelectionLost:Connect(function() ring.Enabled = false end)
```

Evite depender de `MouseEnter`/`MouseLeave` para estados essenciais (Confirmado hoje em 9 scripts).

### 5.8 Navegação por input (PC, mobile e console)

```lua
-- 1) Detectar input preferido (não inferir só por TouchEnabled)
local UserInputService = game:GetService("UserInputService")
local input = UserInputService.PreferredInput -- KeyboardAndMouse | Touch | Gamepad
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
  -- trocar prompts e layout
end)

-- 2) Foco inicial ao abrir um menu
local GuiService = game:GetService("GuiService")
GuiService.SelectedObject = lojaFrame.BTN_FECHAR

-- 3) Restringir a navegação ao menu aberto
GuiService:AddSelectionParent("MenuLoja", lojaFrame)
-- ao fechar:
GuiService:RemoveSelectionGroup("MenuLoja")
```

| Plataforma | Regras |
|---|---|
| **PC (mouse/teclado)** | Hover e tooltip fazem sentido; atalhos visíveis; cursor custom só se não atrapalhar |
| **Mobile (toque)** | Sem hover; alvos ≥ 44 px; botões perto dos polegares; sem ação destrutiva sem confirmação; respeitar safe areas |
| **Console (gamepad)** | Tudo alcançável com D-pad + A/Cross + B/Circle; foco visível; poucos movimentos para ações-chave; sem chat; hints de botão via `UserInputService:GetStringForKeyCode()`/`GetImageForKeyCode()` ou `InputActionLabel` |

**Confirmado hoje:** `SelectionGroup` em 7 contêineres é uma boa semente, mas sem foco inicial, sem estado visual de foco e com `MouseButton1Click` dominante. Trocar para `Activated` é pré-requisito para console.

**Checklist de console:**
- Abrir o menu deve selecionar algo previsível (`GuiService:Select(menuFrame)` ou `SelectedObject`).
- Fechar deve devolver o foco ao que abriu.
- `SelectionGroup` + `SelectionBehaviorUp/Down/Left/Right = Stop` em popups modais (impede o foco de vazar para o fundo).
- Botão B fecha o modal.
- Hint de botão acompanha o input (`PreferredInput`).

### 5.9 Mobile

- **Zonas reservadas:** canto inferior esquerdo (joystick) e direito (jump) pertencem aos controles nativos. Não coloque botões importantes ali.
- **Thumb zones:** ações frequentes perto dos cantos inferiores; no tablet a zona confortável é menor proporcionalmente.
- **Safe insets:** notch, barra superior da Roblox, recortes → `CoreUISafeInsets`.
- **Contextual:** use `ProximityPrompt` em vez de botão permanente quando a ação depende de proximidade.
- **Escala:** texto ≥ 14, botão ≥ 44, nada de hover.
- **Teste no Device Simulator** em telefone retrato/paisagem, tablet.

### 5.10 Console (10-foot UI)

- TV-safe area: margens maiores; não encostar nas bordas.
- UI maior e mais espaçada; usar `UISizeConstraint`/escala por `ViewportDisplaySize = Large`.
- Navegação sequencial: reduzir profundidade de menus (divulgação progressiva).
- Feedbacks de áudio e háptico (`HapticEffect`) para confirmar seleção e limites de lista.
- Testar no Controller Emulator do Studio.

### 5.11 Acessibilidade

| Recurso do jogador | Propriedade | Obrigação da UI |
|---|---|---|
| Transparência do fundo | `GuiService.PreferredTransparency` | Multiplicar `BackgroundTransparency` dos painéis de texto |
| Tamanho do texto | `GuiService.PreferredTextSize` | Evitar `TextScaled` (ignora a preferência); preferir `AutomaticSize` + `UITextSizeConstraint` |
| Movimento reduzido | `GuiService.ReducedMotionEnabled` | Animações de posição → fade ou duração 0 |
| Contraste | - | ≥ 4,5:1 texto; ≥ 3:1 ícones |
| Daltonismo | - | Ícone/forma/rótulo junto da cor |

```lua
local GuiService = game:GetService("GuiService")
local tweenTime = if GuiService.ReducedMotionEnabled then 0 else 0.18
panel.BackgroundTransparency = 0.15 * GuiService.PreferredTransparency
```

### 5.12 Performance

| Risco | Regra |
|---|---|
| `TextScaled` sem constraint | 60 objetos hoje; converter para `AutomaticSize` + tamanho fixo |
| Muitos pares fonte/tamanho | 2 famílias × 6 tamanhos no máximo |
| Tween de `TextSize`/`UIStroke.Thickness` em texto | Proibido (re-rasteriza glifos) |
| Excesso de `UIStroke` | < ~300 na tela; usar 1 por elemento |
| `CanvasGroup` sempre visível | Só em painéis que precisam de fade; consome memória |
| `BillboardGui` distante | Definir `MaxDistance` |
| Atualizar texto/propriedade a cada frame | Atualizar só quando o valor muda |
| Menus fechados | `Visible = false` / `Enabled = false`, não destruir e recriar |
| Listas grandes | Lazy/virtualizar |

### 5.13 Organização e nomenclatura

```
StarterGui/
  HUD_Status           (ScreenGui, ResetOnSpawn=false)
  HUD_KillFeed
  Menu_Loja
  Menu_Configuracoes
  Menu_Prancheta
  Menu_Armario
  Menu_Radio
  Menu_Torre
  Menu_ViagemRapida
  Modal_Confirmacao
  Toast_Notificacao
  Cursor

Componentes (dentro de cada GUI ou em uma pasta de componentes):
  Btn_Primary / Btn_Secondary / Btn_Ghost / Btn_Danger / Btn_IconClose
  Toggle / Slider / TextField / Dropdown / Tab
  Panel / Modal / Tooltip / Badge / Row
```

Regras:
- Prefixo = função (`HUD_`, `Menu_`, `Modal_`, `Popup_`, `Toast_`, `Btn_`, `Txt_`, `Icon_`, `Panel_`).
- Um componente = uma estrutura replicável; variações por propriedade, não por cópia.
- Scripts não referenciam elementos por índice (`Children[3]`), e sim por nome estável.

## 6. Direção de identidade visual EB (proposta para a Rodada 2)

**Recomendação** (a ser validada com o desenvolvedor e refinada com Luna na Rodada 2). Não é token final.

### 6.1 Personalidade

Institucional, sóbria, funcional, disciplinada. Inspiração: sinalização militar, painéis de comando, fichas e documentos oficiais. Não é "jogo arcade"; é a interface de uma instituição.

| É | Não é |
|---|---|
| Sóbrio | Apagado |
| Hierárquico | Decorativo |
| Legível | Cheio de detalhes |
| Preciso | Arredondado demais |

### 6.2 Paleta (partindo do `UITheme` atual)

| Função | Token | Valor atual | Uso |
|---|---|---|---|
| Fundo de app | `Background` | `#0C110E` | Tela/modal |
| Superfície | `Surface` | `#151D18` | Painel |
| Superfície elevada | `SurfaceRaised` | `#1D2821` | Card, item |
| Borda | `Border` | `#314639` | 1 px inner stroke |
| Acento institucional | `Accent` | `#54A965` | Ação primária, seleção |
| Acento forte | `AccentStrong` | `#70CF82` | Foco gamepad, hover |
| Texto | `Text` | `#EEF4EF` | Títulos e corpo |
| Texto muted | `TextMuted` | `#9DADA2` | Secundário/legendas |
| Sucesso | `Success` | `#46B56A` | Vida cheia, confirmação |
| Aviso | `Warning` | `#D3A94B` | Atenção, custo alto |
| Perigo | `Danger` | `#C64545` | Vida baixa, ação destrutiva |

Regras: dourado/âmbar é reservado a patente, medalha e aviso (não a botão genérico); verde é ação/positivo; vermelho é perigo/destrutivo; nunca usar os três ao mesmo tempo no mesmo grupo como decoração.

### 6.3 Tipografia

- **Display:** Michroma - apenas títulos curtos ≥ 20 px (ideal 24+), caixa alta, com tracking livre.
- **Body:** GothamSSm Regular/Medium/Bold - todo o resto.
- **Alternativa a avaliar:** fonte condensada da biblioteca Roblox (ex.: Oswald, Roboto Condensed, Titillium Web) para títulos, caso a Michroma pareça larga demais em telas pequenas.
- **Números:** sempre tabulares/centralizados em contadores; evitar fontes decorativas em valores monetários.

### 6.4 Escala e espaçamento

| Token | Valor |
|---|---|
| `space-1` | 4 |
| `space-2` | 8 |
| `space-3` | 12 |
| `space-4` | 16 |
| `space-6` | 24 |
| `space-8` | 32 |
| `radius-sm` | 4 |
| `radius-md` | 8 |
| `radius-lg` | 12 |
| `touch-target` | 44 (mín.) / 48 (primário) |
| `stroke` | 1 px |

### 6.5 Formas e iconografia

- Cantos discretos (4-12), nada de pílula exceto tags/avatares.
- Ícones outline, 1 único conjunto, 20-24 px, mesma espessura de traço.
- Símbolos institucionais (brasão, patente) só com autorização e asset oficial - não inventar.

### 6.6 Tom de voz

Rótulos curtos e diretos, em português do Brasil institucional: "Confirmar", "Cancelar", "Equipar", "Comprar", "Fechar", "Salvar". Sem gírias e sem inglês misturado (hoje há "PAUSE", "PLAY", "Spd 2", "Vol 2" - Confirmado). Números de moeda abreviados (`404,2 mil`, `1,8 mi`) para não estourar o contêiner.

## 7. Oportunidades priorizadas

| Prioridade | Oportunidade | Por quê | Dono sugerido |
|---|---|---|---|
| **P0** | Adotar `UITheme` como token único e eliminar cores/fontes hardcoded | 7 famílias, 17 bordas, 8 raios | Heitor + Luna |
| **P0** | Eliminar texto 8 px e `LegacyArial` | Ilegível, fonte legada | Luna |
| **P0** | Corrigir contrastes < 4,5:1 (mínimo os 8 piores casos de §3.6) | Acessibilidade e legibilidade | Luna + Rafael |
| **P0** | Trocar `MouseButton1Click` por `Activated` e adicionar foco gamepad | Console e acessibilidade | Rafael |
| **P0** | `UIPadding` + layouts em todas as GUIs | Zero padding hoje | Heitor/Luna |
| **P1** | Unificar HUD ACS ao tema EB (fundo branco → superfícies do tema) | 253 fundos brancos | Luna |
| **P1** | Substituir `TextScaled` sem constraint por tamanho fixo + `AutomaticSize` | 60 objetos | Luna |
| **P1** | Responsividade real: Scale no contêiner, Offset no conteúdo, `UISizeConstraint`, `UITextSizeConstraint` | Quebra em mobile/4K | Rafael |
| **P1** | `ScreenInsets = CoreUISafeInsets` em UI interativa | Hoje all DeviceSafeInsets | Rafael |
| **P1** | Consolidar os 3 adaptadores mobile em 1 | Arquitetura duplicada | Heitor |
| **P2** | Motion consistente (120-200 ms) com `ReducedMotionEnabled` | Polimento | Luna |
| **P2** | Ícones em família única e hints de input por plataforma | Consistência | Luna |
| **P2** | Normalizar nomes de instâncias e componentes | Manutenção | Heitor |

## 8. Proibições (o que evitar)

1. **Texto abaixo de 10 px** (hoje: 8 px em 5 objetos). Em mobile, abaixo de 14 px em conteúdo interativo.
2. **`LegacyArial`** ou qualquer fonte legada.
3. **`TextScaled = true` sem `UITextSizeConstraint`** (60 objetos hoje).
4. **`TextScaled` + `AutomaticSize`** no mesmo label.
5. **Mais de 2 famílias de fonte** no jogo inteiro.
6. **Hardcode de cor/fonte/raio**: sempre token do `UITheme`.
7. **Branco puro como fundo de painel** no HUD (o ACS tem 253).
8. **Texto branco sobre verde/amarelo claro** (contraste 1,86-2,72:1 medidos).
9. **Cor como único indicador** de estado, raridade ou perigo.
10. **`MouseButton1Click` em novos botões** - usar `Activated`.
11. **Depender de hover** (`MouseEnter`/`MouseLeave`) para informação essencial.
12. **Elemento interativo sem estado visual** de hover/pressed/selected/disabled.
13. **Botão decorativo sem evento** (regra 3 do Brief).
14. **`Offset` puro para posicionar UI de tela cheia** ou **`Scale` puro para conteúdo** (texto, ícone, botão).
15. **`TextScaled` sem limite**, tween de `TextSize` ou de `UIStroke.Thickness` em texto.
16. **Botões interativos nas zonas do joystick/jump** ou fora das thumb zones.
17. **Chat visível no console**.
18. **`IgnoreGuiInset = true` + `DeviceSafeInsets` como default** em UI interativa.
19. **Mais de 1 `UIStroke` por elemento** sem motivo (limite ~300 no total).
20. **Gradiente/CanvasGroup em todos os painéis** "porque fica bonito".
21. **`GuiObject.Draggable` legado** - usar `UIDragDetector`.
22. **Destruir e recriar menus fechados** a cada frame - usar `Visible`/`Enabled`.
23. **Nomes genéricos** (`Frame`, `Frame1`, `TextButton2`) em novos elementos.
24. **Misturar inglês e português** em rótulos do jogador.
25. **Inventar brasões, insígnias ou cores oficiais do Exército** sem asset autorizado.

## 9. Checklist rápido para os agentes

Antes de entregar qualquer GUI:

- [ ] Todas as cores/fontes/raios vêm de `UITheme` (sem hex solto).
- [ ] Nenhum texto < 10 px; mobile ≥ 14 px no interativo.
- [ ] Todo texto tem contraste ≥ 4,5:1 contra o fundo efetivo (e ≥ 3:1 para ícones).
- [ ] `UIPadding` presente; espaçamentos múltiplos de 4.
- [ ] Botões ≥ 44×44; alvos não se sobrepõem.
- [ ] `Activated` (não `MouseButton1Click`); foco inicial definido; `SelectionGroup` em modais.
- [ ] Funciona via D-pad (foco visível), toque (sem hover) e mouse (hover).
- [ ] `ScreenInsets` correto; nada sob o notch/top bar/joystick.
- [ ] Sem `TextScaled` sem constraint; sem `TextScaled` + `AutomaticSize`.
- [ ] Estados default/hover/pressed/selected/disabled/loading definidos.
- [ ] Nenhum elemento decorativo sem função; nenhum interativo sem evento.
- [ ] Testado no Device Simulator (telefone, tablet, console/TV) e no Controller Emulator.
- [ ] Nomeado por função e sem duplicar lógica de outro adaptador.

## 10. Perguntas abertas (para playtest/QA)

| # | Pergunta | Precisa de |
|---|---|---|
| 1 | Qual HUD aparece em cada estado de jogo (combate, prisão, torre, rádio)? | Playtest |
| 2 | Textos longos (localização) quebram os painéis atuais? | Teste com string longa |
| 3 | Qual o FPS/memória com 60 `TextScaled` e ACS StatusUI visíveis? | MicroProfiler |
| 4 | O foco gamepad atual funciona nos menus? Onde se perde? | Controller Emulator |
| 5 | Os menus com `Enabled = true` aparecem no spawn (Loja, Rádio, Torre, Viagem, Economia, Configurações)? | Playtest |
| 6 | As GUIs de ferramentas (`ServerStorage.Prisão.ToolClient`, `TorreUI`, `ViagemRapidaGUI`) herdam algum estilo? | Inventário do Heitor |
| 7 | Quais assets institucionais (brasão, insígnias) são autorizados? | Desenvolvedor |
| 8 | O jogo tem ícones próprios ou são emojis misturados? | Inventário |

## 11. Referências

Acessadas em 16/12/2026.

### Documentação oficial Roblox

1. User interface - https://create.roblox.com/docs/ui
2. UI and UX design - https://create.roblox.com/docs/production/game-design/ui-ux-design
3. Adaptive design guidelines - https://create.roblox.com/docs/production/publishing/adaptive-design
4. Cross-platform development - https://create.roblox.com/docs/projects/cross-platform
5. Position and size UI objects - https://create.roblox.com/docs/ui/position-and-size
6. Console development guidelines - https://create.roblox.com/docs/production/publishing/console-guidelines
7. Accessibility guidelines - https://create.roblox.com/docs/production/publishing/accessibility
8. UI styling - https://create.roblox.com/docs/ui/styling
9. UI design curriculum (wireframes, art style, interaction order, text system) - https://create.roblox.com/docs/tutorials/curriculums/user-interface-design
10. `GuiService` (GuiNavigationEnabled, SelectedObject, Select, AddSelectionParent) - https://create.roblox.com/docs/reference/engine/classes/GuiService
11. `GuiBase2d` (SelectionGroup, SelectionBehavior, SelectionChanged) - https://create.roblox.com/docs/reference/engine/classes/GuiBase2d
12. `SelectionBehavior` - https://create.roblox.com/docs/reference/engine/enums/SelectionBehavior
13. `TextLabel` (TextScaled, min size 9) - https://create.roblox.com/docs/reference/engine/classes/TextLabel
14. `UIStroke` - https://create.roblox.com/docs/reference/engine/classes/UIStroke
15. Device Simulator - https://create.roblox.com/docs/studio/device-simulator

### DevForum Roblox (comunidade, alto consenso)

16. All About Text - Best Practices - https://devforum.roblox.com/t/all-about-text-best-practices/1515743
17. Specific details about UI scaling best practices - https://devforum.roblox.com/t/specific-details-about-ui-scaling-best-practices/3888004
18. New Gamepad UI Selection APIs - https://devforum.roblox.com/t/new-gamepad-ui-selection-apis/1791278
19. Improvements to Directional UI Selection on Gamepad (2025) - https://devforum.roblox.com/t/introducing-improvements-to-directional-ui-selection-on-gamepad/3864317
20. UIStroke Improvements: Scaling, Offsets, and More - https://devforum.roblox.com/t/full-release-uistroke-improvements-scaling-offsets-and-more/3958036

### Acessibilidade

21. WCAG 2.2 - Contrast Minimum - https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
22. WCAG 2.2 - Target Size Minimum - https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html

### UX de jogos e indústria

23. Justinmind - Game UI: design principles, best practices, and examples - https://www.justinmind.com/ui-design/game
24. Generalist Programmer - Game UI Design: Complete Interface Guide 2025 - https://generalistprogrammer.com/tutorials/game-ui-design-complete-interface-guide-2025
25. Andrew's Notebook - Game Dev: UI/UX & Menu Architecture - https://andrewaltimit.github.io/Documentation/docs/gamedev/ui-design.html
26. Lynda McDonald - Game HUD Design Checklist - https://lyndamcdonald.com/game-hud-design-checklist/
27. IEEE Access - Immersion Versus Interaction Cost (HUD em smartphone) - https://ieeexplore.ieee.org/document/11197475
28. Developing Effective UX Guidelines for HUD Design (Springer, 2025) - https://doi.org/10.1007/978-3-031-92578-8_6

### Jogos Roblox reconhecidos por qualidade de UI (opinião/portfólio)

29. Toxigon - Top Roblox Games with Amazing UIs - https://toxigon.com/top-roblox-games-with-amazing-uis
30. Jack Benoit - Be God, Roblox UI/UX Case Study - https://jackbenoit.framer.website/work/be-god/
31. metatablesnow - UI/UX Design Portfolio - https://devforum.roblox.com/t/open-metatablesnow-uiux-design-portfolio-2-years-of-experience/3656083

> Nota: exemplos citados pela própria documentação Roblox (Winds of Fortune, BotClash Simulator, DOORS, Dragon Adventures, Arcane Odyssey) e nomes como Phantom Forces, Jailbreak, Bloxburg e Adopt Me! aparecem em material secundário. A qualidade é subjetiva; o que deve ser copiado são os **princípios**, não o estilo.

### Recursos internos

32. `ReplicatedStorage.UITheme` (tema atual do jogo)
33. Skill interna `roblox-ui` - `C:\Users\Dell\ExercitoBrasileiro\.agents\skills\roblox-ui`
