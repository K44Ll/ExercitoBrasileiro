---
tags: [eb, ui, arquitetura, redesign]
status: rodada-2
autor: Heitor Braga
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 03 - Arquitetura do Sistema de UI

> [!info] Papel deste documento
> Define o **sistema de UI** do Exército Brasileiro: tokens, componentes, responsividade, camadas, organização e migração. Construído sobre o [[02 - Inventário de GUIs]] (o que existe) e o [[01 - Pesquisa e Diretrizes]] (o que recomendam a Roblox, a indústria e a identidade EB).
> Este documento é a referência obrigatória da Rodada 3 (redesign por GUI) e da Rodada 4 (QA).

> [!success] O que já está implementado no jogo (Rodada 2)
> - `ReplicatedStorage.UITheme` **v2.0.0** - tokens estendidos, 100% compatíveis com a v1.
> - `ReplicatedStorage.UIComponents` **v1.0.0** - 11 funções de componente documentadas.
> - Verificação: `loadstring` OK, `require` OK, smoke test de todas as factories, snapshots conferidos por hash duplo (§9).
> Nenhuma GUI foi redesenhada e nenhuma lógica de gameplay foi tocada.

---

## 1. Objetivo, escopo e decisões

### 1.1 Objetivo

Transformar ~60 identidades de GUI, quatro dialetos visuais e três adaptadores responsivos concorrentes em **um sistema único**: um token por decisão, um componente por padrão, uma camada responsiva, um registry.

### 1.2 Escopo desta rodada

| Está no escopo | Não está no escopo (Rodada 3+) |
| --- | --- |
| Tokens e contrato de compatibilidade | Redesenhar GUIs individuais |
| Biblioteca de componentes base | Substituir `UIController` / adaptadores mobile |
| Regras de responsividade e input | Renomear GUIs existentes |
| Escala de `DisplayOrder` | Migrar o HUD do ACS para o tema EB |
| Arquitetura de pastas e registry | Criar o módulo `UIRegistry` (proposto em §7) |
| Plano de migração | Tocar em lógica de gameplay/remotes |

### 1.3 Abordagens consideradas

**Para o tema** (brainstorming registrado para auditoria):

| Abordagem | O que é | Trade-off | Veredito |
| --- | --- | --- | --- |
| A. Substituir `UITheme` por um design system novo | Reescrever tudo do zero | Quebra o único consumidor atual (`UIController`), ignora que a paleta já é a identidade EB | Rejeitada |
| **B. Estender `UITheme` mantendo compatibilidade** | Só adicionar campos; v1 intacta | Exige disciplina de não remover nada; doc carrega o peso | **Escolhida** |
| C. Criar `UITheme2` paralelo | Novo módulo ao lado | Dois temas = exatamente o problema que queremos resolver | Rejeitada |

**Para os componentes:**

| Abordagem | O que é | Trade-off | Veredito |
| --- | --- | --- | --- |
| **A. Um `ModuleScript` com namespace de factories** | `UIComponents.Button(...)` | Simples, sem dependências, fácil de adotar por GUI | **Escolhida para esta rodada** |
| B. Pasta com um módulo por componente | `UIPackages/Button.lua` etc. | Melhor escala, mas exige require-by-string/pacotes e mais infraestrutura | Fase futura, se passar de ~15 componentes |
| C. Framework declarativo (Fusion/React) | Estado reativo | Curva de aprendizado e refactor grande; a equipe não usa nenhum hoje | Rejeitada nesta fase |

**Para o registry:** lista central em `ModuleScript` (escolhida) × atributos/tags por GUI × manter as três listas atuais (rejeitada - é a causa raiz das divergências do inventário).

---

## 2. Princípios de arquitetura

1. **Um token, um lugar.** Cor, fonte, raio, espaçamento e tempo vêm de `ReplicatedStorage.UITheme`. Hex solto em GUI é proibido.
2. **Aditivo, nunca destrutivo.** O tema e os componentes evoluem por acréscimo; campos/APIs antigos só saem depois de uma rodada de depreciação documentada.
3. **Componente puro.** `UIComponents` não conhece gameplay, remotes nem estado global: recebe opções, devolve instância.
4. **Uma camada responsiva.** Um único adaptador (futuro `UIAdapter`) decide layout; os três atuais serão desligados, não empilhados.
5. **Camada por função.** `DisplayOrder` segue uma escala documentada (§6), não valores ad hoc.
6. **Interação por `Activated`.** Mouse, toque e gamepad no mesmo evento; hover é complemento, nunca requisito.
7. **Foco visível.** Todo controle selecionável mostra anel de foco no gamepad e tem ordem previsível.
8. **Texto fixo, não elástico.** Tamanho vem da escala tipográfica; `TextScaled` só com `UITextSizeConstraint`.

---

## 3. Tokens - `UITheme` v2.0.0

> [!note] Contrato de compatibilidade
> Todos os campos da v1 (`Colors`, `Fonts`, `Radius`, `Spacing`, `Breakpoints`) continuam existindo **com os mesmos valores**. A v2 apenas acrescenta. O `return table.freeze(Theme)` foi mantido.

### 3.1 Cores (`Theme.Colors`)

| Token | Valor | Uso |
| --- | --- | --- |
| `Background` | `#0C110E` | fundo de app/tela |
| `Surface` | `#151D18` | painel padrão |
| `SurfaceRaised` | `#1D2821` | card, item, toast |
| `SurfaceSunken` | `#111713` | **[v2]** trilha de barra, campo de input |
| `Border` | `#314639` | borda 1 px |
| `Accent` | `#54A965` | ação primária/seleção |
| `AccentStrong` | `#70CF82` | foco, hover, destaque |
| `AccentDim` | `#2D693C` | acento apagado |
| `Text` | `#EEF4EF` | texto primário |
| `TextMuted` | `#9DADA2` | texto secundário |
| `TextOnAccent` | `#0A100B` | **[v2]** texto sobre `Accent` (contraste 6,63:1) |
| `Danger` | `#C64545` | erro, ação destrutiva |
| `Warning` | `#D3A94B` | atenção |
| `Success` | `#46B56A` | confirmação |
| `Info` | `#5894C4` | **[v2]** informação neutra |
| `Disabled` | `#606C63` | **[v2]** texto/elemento desabilitado |
| `Focus` | `#70CF82` | **[v2]** anel de foco (gamepad) |
| `Overlay` | `#040705` | **[v2]** fundo de modal (usar com `Opacity.Overlay`) |

Regras: dourado/âmbar é reservado a patente, medalha e aviso; verde é ação/positivo; vermelho é perigo/destrutivo. Nunca os três como decoração no mesmo grupo. Contraste mínimo 4,5:1 para texto e 3:1 para ícones.

### 3.2 Tipografia (`Theme.Typography` + `Theme.Fonts`)

| Token | Valor | Uso |
| --- | --- | --- |
| `Typography.Family.Display` | `Michroma` | títulos curtos ≥ 20 px |
| `Typography.Family.Body` | `Gotham` | corpo |
| `Typography.Family.BodyMedium` | `GothamMedium` | corpo médio |
| `Typography.Family.BodyBold` | `GothamBold` | ênfase |
| `Typography.Sizes.Caption` | 12 | legenda |
| `Typography.Sizes.Body` | 14 | corpo padrão |
| `Typography.Sizes.BodyStrong` | 16 | corpo forte |
| `Typography.Sizes.Subtitle` | 18 | subtítulo |
| `Typography.Sizes.Title` | 24 | título de painel |
| `Typography.Sizes.Display` | 32 | display de tela |
| `Typography.MinReadable` | 10 | piso absoluto |
| `Typography.MinInteractive` | 14 | piso em mobile para conteúdo interativo |

`Fonts` (v1) mantido como atalho: `Regular`, `Medium`, `Bold`, `Heavy`. Máximo de 2 famílias em uso: **Michroma (display) + Gotham (body)**.

### 3.3 Espaçamento (`Theme.Spacing`)

| Token | Valor | Token | Valor |
| --- | --- | --- | --- |
| `TouchTarget` | 44 | `S` | 8 |
| `ScreenMargin` | 12 | `M` | 12 |
| `XXS` | 2 | `L` | 16 |
| `XS` | 4 | `XL` | 24 |
| `Padding.Panel` | 16 | `XXL` | 32 |
| `Padding.PanelMobile` | 12 | `Padding.List` | 8 |

Grade de 4 px, ritmo de 8 px. Use `UIPadding`/`UIListLayout.Padding` - nunca posição manual para espaçar.

### 3.4 Raios, bordas e profundidade (`Theme.Radius`, `Theme.Stroke`)

| Token | Valor | Uso |
| --- | --- | --- |
| `Radius.Small` | 6 | chips, tags |
| `Radius.Chip` | 4 | **[v2]** badge |
| `Radius.Control` | 8 | botão, input |
| `Radius.Panel` | 8 | painel |
| `Radius.Modal` | 12 | **[v2]** modal |
| `Radius.Pill` | 999 | **[v2]** pílula/avatar (vira `UDim.new(1,0)` no componente) |
| `Stroke.Thickness` | 1 | borda padrão |
| `Stroke.Emphasis` | 2 | **[v2]** foco/destaque |

Profundidade por níveis de superfície (`Background` → `Surface` → `SurfaceRaised`), não por sombras pesadas. No máximo 1 `UIStroke` por elemento, salvo o anel de foco.

### 3.5 Tamanhos (`Theme.Sizes`)

| Token | Valor | Token | Valor |
| --- | --- | --- | --- |
| `Button.Height` | 44 | `Panel.MaxWidth` | 720 |
| `Button.HeightLarge` | 48 | `Panel.MaxHeight` | 520 |
| `Button.MinWidth` | 88 | `Tooltip.MaxWidth` | 280 |
| `Button.Icon` | 44 | `Toast.Width` | 320 |
| `Input.Height` | 44 | `Toast.MinHeight` | 56 |
| `Header` | 48 | `Icon.Small/Medium/Large` | 16/20/24 |

### 3.6 Estados (`Theme.States`)

| Estado | Token | Aplicação |
| --- | --- | --- |
| Default | - | superfície + borda |
| Hover | `Hover.Lighten = 0.08` | **só mouse** |
| Pressed | `Pressed.Darken = 0.12`, `Pressed.Scale = 0.97` | mouse e toque (`UIScale`) |
| Focus | `Focus.StrokeWidth = 2` | anel `AccentStrong` no gamepad |
| Disabled | `Disabled.Transparency = 0.5` | + ícone/rótulo, nunca só cor |
| Loading | - | spinner + texto (§4.9) |

### 3.7 Movimento (`Theme.Motion`) e acessibilidade

| Token | Valor |
| --- | --- |
| `Motion.Fast` | 0,12 s |
| `Motion.Base` | 0,18 s |
| `Motion.Slow` | 0,28 s |
| `Motion.Easing` | `Quad` |
| `Motion.EasingDirection` | `Out` |

Toda animação consulta `GuiService.ReducedMotionEnabled` (helper `motionTime` no `UIComponents`): com movimento reduzido, duração vira 0. Transparência do jogador (`GuiService.PreferredTransparency`) deve ser multiplicada pelos painéis de texto na Rodada 3.

### 3.8 Breakpoints (`Theme.Breakpoints`)

| Token | Valor | Uso |
| --- | --- | --- |
| `SmallWidth` | 900 | abaixo: layout compacto/mobile |
| `ShortHeight` | 500 | abaixo: altura curta (paisagem de telefone) |
| `MediumWidth` | 1280 | **[v2]** desktop padrão |
| `LargeWidth` | 1920 | **[v2]** TV/4K |

### 3.9 Opacidade (`Theme.Opacity`)

`Overlay = 0.5` (fundo de modal) · `Disabled = 0.5` · `HudIdle = 0.9` (HUD em repouso).

---

## 4. Componentes - `UIComponents` v1.0.0

### 4.1 Contrato

- Local: `ReplicatedStorage.UIComponents` (`ModuleScript`), requer `ReplicatedStorage.UITheme`.
- Toda factory retorna a instância **não parentada** (salvo `options.parent`).
- Nenhum componente conhece gameplay, remotes ou estado global.
- Versão exposta em `UIComponents.Version` (semver manual).

### 4.2 API

| Componente | Assinatura | Retorna | Opções principais |
| --- | --- | --- | --- |
| Utilitário | `Create(className, properties?, children?)` | `Instance` | classe, tabela de propriedades, filhos |
| Tela | `ConfigureScreen(screenGui, options?)` | `ScreenGui` | `layer`, `fullBleed`, `resetOnSpawn`, `displayOrder` |
| Botão | `Button(options?)` | `TextButton` | `text`, `icon`, `variant`, `size`, `width`, `disabled`, `onActivated` |
| Painel | `Panel(options?)` | `Frame` | `title`, `size`, `maxSize`, `padding`, `layout` |
| Card | `Card(options?)` | `Frame` | `title`, `body`, `size` |
| Menu | `Menu(options?)` | `{ Instance, AddItem }` | `size` |
| Barra | `Bar(options?)` | `{ Instance, Fill, SetProgress }` | `value`, `height`, `color` |
| Notificação | `Notification(options?)` | `{ Instance, Dismiss }` | `title`, `body`, `severity`, `duration`, `closable` |
| Tooltip | `Tooltip(options?)` | `{ Instance, Show, Hide, AttachTo }` | `text` |
| Confirmação | `Confirm(options)` | `{ Instance, Open, Close, Result, Panel }` | `parent` (obrigatório), `title`, `message`, `destructive` |
| Loading | `Loading(options?)` | `{ Instance, SetText, Destroy }` | `text`, `size` |

### 4.3 Botão

- **Variantes:** `Primary` (acento), `Secondary` (superfície elevada), `Ghost` (superfície + borda), `Danger`.
- **Tamanhos:** `Medium` (44 px), `Large` (48 px), `Icon` (44×44) ou `UDim2` explícito.
- **Estados implementados:** default, hover (mouse), pressed (`UIScale 0.97`), focus (`FocusRing` 2 px), disabled.
- **Regras:** `Activated` para clique; `UISizeConstraint` mínimo 44×44; `AutoButtonColor = false`; texto com `TextTruncate = AtEnd`.
- **Erro de callback:** `onActivated` roda em `pcall` e emite `warn` sem derrubar a GUI.

### 4.4 Painel e Card

- `Panel`: superfície `Surface`, raio `Panel`, borda 1 px, `UIPadding` de 16, `UISizeConstraint` (240×160 mín., 720×520 máx. por padrão). Com `title`, cria `Header` e `Content` (com `UIListLayout` se `layout = "List"`).
- `Card`: `SurfaceRaised`, raio de controle, `AutomaticSize.Y`, `UIListLayout`, `Title`/`Body` opcionais. Ideal para itens de lista.

### 4.5 Menu e Barra

- `Menu`: `ScrollingFrame` com `UIListLayout`, `AutomaticCanvasSize = Y`, itens via `AddItem(text, onActivated, icon)` (botões `Ghost` de largura total).
- `Bar`: trilha `SurfaceSunken` + preenchimento `Accent`, ambos em pílula; `SetProgress(0-1)` anima com `Motion.Base`.

### 4.6 Notificação

- `CanvasGroup` com borda na cor da severidade (`Info`/`Success`/`Warning`/`Danger`), título com glifo (✓ ! × i) + corpo.
- `duration` padrão 5 s; `false` = persistente. `Dismiss()` faz fade (`GroupTransparency`) e destrói.
- Fecha por botão `×` quando `closable`.

### 4.7 Tooltip

- Frame com texto, `AutomaticSize.Y`, largura máxima 280.
- `AttachTo(target)` liga hover (mouse) e foco (gamepad).
- O parent deve ser um container de tela cheia: o posicionamento usa `AbsolutePosition`.

### 4.8 Confirmação

- Overlay `TextButton` modal (bloqueia clique atrás) + painel centrado com título, mensagem e ações.
- `Open()` guarda a seleção anterior, define foco inicial (`Confirmar` por padrão; `Cancelar` quando `destructive`) e escuta `ButtonB`/`Escape`.
- `Close(confirmed)` restaura o foco, dispara `Result:Fire(confirmed)` e chama `onConfirm`/`onCancel`.

### 4.9 Loading

- Spinner (anel + ponto orbitando, `TweenService` infinito) + texto.
- Com `ReducedMotionEnabled`, o ponto fica estático.
- `Destroy()` cancela o tween e remove a instância (sem vazamento de conexão).

### 4.10 Exemplo de uso

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(ReplicatedStorage.UIComponents)

local screen = UI.ConfigureScreen(Instance.new("ScreenGui"), { layer = "Modal" })
screen.Parent = game.Players.LocalPlayer:WaitForChild("PlayerGui")

local panel = UI.Panel({ parent = screen, title = "Configurações", layout = "List" })
local menu = UI.Menu({ parent = panel.Content, size = UDim2.new(1, 0, 1, 0) })
menu.AddItem("Fechar", function() screen.Enabled = false end)

local confirm = UI.Confirm({
	parent = screen,
	title = "Sair da conta?",
	message = "Você será desconectado.",
	destructive = true,
})
confirm.Result.Event:Connect(function(confirmed)
	if confirmed then screen.Enabled = false end
end)
confirm.Open()
```

---

## 5. Responsividade e multiplataforma

### 5.1 Contêiner em Scale, conteúdo em Offset

| Parte | Unidade | Regra |
| --- | --- | --- |
| Contêiner (painel, overlay, HUD) | Scale + `UISizeConstraint` | ocupa a tela, com mínimo/máximo legíveis |
| Conteúdo (botão, texto, ícone, célula) | Offset | 44 px de alvo, 14 px de texto |

Offset puro em UI de tela cheia e Scale puro em texto/ícone são proibidos.

### 5.2 Breakpoints

| Faixa | Referência | Layout |
| --- | --- | --- |
| < 900 px | `SmallWidth` | compacto, 1 coluna, padding 12, painel em Scale ~0.92 |
| 900-1280 px | `MediumWidth` | 2 colunas quando fizer sentido, padding 16 |
| 1280-1920 px | `LargeWidth` | layout confortável, painéis com `MaxSize` |
| > 1920 px (TV) | `LargeWidth` | margens maiores, texto maior, foco de gamepad obrigatório |

### 5.3 Área segura

| Tipo de UI | `ScreenInsets` | `IgnoreGuiInset` |
| --- | --- | --- |
| Interativa (menus, modais, HUD de botões) | `CoreUISafeInsets` | `false` |
| Full-bleed (vinheta, fade de teleporte, fundo do menu) | `None` | `true` |
| HUD puramente decorativo sobre o mundo | `CoreUISafeInsets` | `false` |

O comportamento atual do projeto (todos com `DeviceSafeInsets` + `IgnoreGuiInset = true`) é o perfil de full-bleed e será corrigido GUI a GUI na Rodada 3. `UIComponents.ConfigureScreen` já aplica a regra nova por padrão.

### 5.4 Input

- Detectar com `UserInputService.PreferredInput` (`KeyboardAndMouse`/`Touch`/`Gamepad`), nunca só `TouchEnabled`.
- Todo botão usa `Activated`.
- Ao abrir menu: `GuiService.SelectedObject` no primeiro controle; em modal, `GuiService:AddSelectionParent`/`RemoveSelectionGroup`.
- `ButtonB` fecha modal (já implementado em `UIComponents.Confirm`).
- Hover só com `MouseEnabled`; tooltip também responde a `SelectionGained`.
- Alvos ≥ 44×44 (48 para ação primária), longe das zonas de joystick/jump.

### 5.5 Texto

- Tamanho fixo da escala (`Typography.Sizes`), `AutomaticSize` quando o texto varia.
- `TextScaled` só com `UITextSizeConstraint` (14 mínimo no interativo).
- Uma cor de texto por função; nunca só cor para indicar estado.

---

## 6. Escala de `DisplayOrder`

### 6.1 Escala-alvo (`Theme.DisplayOrder`)

| Camada | Valor | O que entra |
| --- | --- | --- |
| `World` | 0 | `SurfaceGui`/`BillboardGui` do mundo |
| `Overlay` | 5 | vinheta, fade, escurecimento |
| `HUD` | 10 | vida, munição, killfeed, status, barra de preso |
| `Panel` | 20 | menus sob demanda (loja, armário, rádio, config, prancheta, torre, viagem) |
| `Modal` | 30 | prisão, PIX, heist, recrutamento, confirmações |
| `Popup` | 40 | dropdown, tooltip, minigame de hack |
| `Toast` | 50 | notificações |
| `System` | 100 | loading, menu principal, shutdown |
| `Cursor` | 9999 | cursor customizado |

Dentro de uma família, use `família + n` (ex.: `HUD + 2` para killfeed).

### 6.2 Mapeamento legado → alvo

| GUI | Hoje (estático) | Hoje (runtime `UIController`) | Alvo |
| --- | --- | --- | --- |
| `MainMenu` | - | 1000 | `System` (100) |
| `SoftShutdownUI` | - | 99999 | `System` (100) |
| `ViagemTransition` | - | 999 | `System` (100) |
| `PrisaoOficialGui` | 50 | 260 | `Modal` (30) |
| `PrisaoPresoGui` | 100 | 270 | `HUD` (10) |
| `HeistHUD` | 100 | 200 | `HUD` (10) |
| `HackMinigameGUI` | 100 | 240 | `Popup` (40) |
| `LojaKaliGUI` | 100 | 220 | `Modal` (30) |
| `PixGUI` | 110 | 230 | `Modal` (30) |
| `AdminBarGui` | - | 300 | `HUD` (10) |
| `PrivateServerGui` | - | 250 | `Panel` (20) |
| `RecrutamentoGUI` | - | não gerenciada | `Modal` (30) |
| `KillFeedGUI` | 0 | 60 | `HUD + 2` (12) |
| `ACS.StatusUI` | 1 | - | `HUD` (10) |
| `ACS.GPShud` | 2 | - | `HUD + 1` (11) |
| `ACS.CombatLog` | 5 | - | `HUD + 3` (13) |
| `Loja`, `ConfiguracoesUI`, `RadioGUI`, `Armario-Armario`, `Prancheta`, `TorreUI`, `ViagemRapidaGUI`, `EconomiaGUI` | 0 | 40-150 | `Panel` (20-29) |
| `CustomCursorGUI` | 9999 | - | `Cursor` (9999) |

> [!warning] Durante a migração
> Não alterar `DisplayOrder` estático de uma GUI antes de desligar o override do `UIController` para ela - senão a ordem final muda duas vezes. A Fase 2 (§8) trata disso.

---

## 7. Pastas, nomenclatura e registry

### 7.1 Estrutura-alvo

```
ReplicatedStorage/
  UITheme            (ModuleScript)  -- tokens (v2.0.0)
  UIComponents       (ModuleScript)  -- componentes (v1.0.0)
  UIRegistry         (ModuleScript)  -- FUTURO: fonte única de metadados das GUIs
  UIPackages/        (Folder)        -- FUTURO: se UIComponents passar de ~15 itens

StarterGui/
  HUD_*              -- sempre visíveis durante o jogo
  Menu_*             -- menus sob demanda
  Modal_*            -- bloqueiam o fundo
  Popup_*            -- efêmeros
  Toast_*            -- notificações
  Cursor

StarterPlayer/StarterPlayerScripts/
  UIAdapter          -- FUTURO: único adaptador responsivo
  UIController       -- LEGADO: a desativar
  MobileGuiAdapter   -- LEGADO: a desativar
  MobileOptimizer    -- LEGADO (hoje em StarterGui): a desativar
```

### 7.2 Nomenclatura

- Prefixo = função: `HUD_`, `Menu_`, `Modal_`, `Popup_`, `Toast_`, `Btn_`, `Panel_`, `Txt_`, `Icon_`.
- Nome descreve propósito, não autor (`Menu_Loja`, não `Loja2`).
- Nada de `Frame`, `Frame1`, `TextButton2` em elementos novos.
- Rótulos do jogador em português; nomes técnicos internos podem ficar em inglês, mas não misturados no mesmo elemento.

### 7.3 Schema proposto do `UIRegistry`

```lua
-- ReplicatedStorage.UIRegistry (proposta; criar na Fase 3)
return {
	Loja = {
		className = "ScreenGui",
		layer = "Panel",
		order = 21,
		safeArea = "Interactive",
		resetOnSpawn = false,
		owner = "StarterGui.Loja",
		platforms = { "PC", "Mobile", "Console" },
		legacyDisplayOrder = 110,
	},
	StatusUI = {
		className = "ScreenGui",
		layer = "HUD",
		order = 10,
		safeArea = "Interactive",
		resetOnSpawn = false,
		owner = "ReplicatedStorage.ACS_Engine.HUD.StatusUI",
		platforms = { "PC", "Mobile", "Console" },
	},
}
```

Consumidores do registry: scripts criadores, `UIAdapter`, `ACClientSignals.GUI_ALLOWLIST` (gerada a partir dele) e QA (valida que toda GUI em `PlayerGui` está registrada).

---

## 8. Plano de migração sem quebrar consumidores

### Regras de ouro da migração

1. **`UITheme` nunca perde campo.** Depreciação = alias + comentário `-- DEPRECATED:` por pelo menos uma rodada.
2. **`UIComponents` evolui por adição.** Mudar comportamento de uma factory exige nota de versão em `UIComponents.Version` e no changelog deste documento.
3. **Uma GUI por vez.** Cada GUI migrada é um commit lógico com antes/depois documentado em `06 - Redesign por GUI`.
4. **Não editar o mesmo script em dois lugares.** Ou Studio, ou snapshot; nunca os dois ao mesmo tempo.
5. **Desligar um adaptador só depois de o substituto cobrir as GUIs que ele tocava.**

### Fases

| Fase | Quando | O que | Critério de saída |
| --- | --- | --- | --- |
| **0. Fundação** | Rodada 2 (feita) | `UITheme` v2 + `UIComponents` v1; nenhum consumidor alterado | loadstring/require OK; v1 intacta (§9) |
| **1. Adoção por GUI** | Rodada 3 (Luna, por GUI) | Cada GUI usa só tokens + componentes; corrigir contraste, texto, padding, estados | Checklist da §9 do [[01 - Pesquisa e Diretrizes]] |
| **2. Camada responsiva única** | Rodada 3/4 | Criar `UIAdapter`; migrar GUIs uma a uma; desligar `MobileOptimizer` → `MobileGuiAdapter` → `UIController` | Nenhuma GUI é tocada por mais de um adaptador |
| **3. Registry e camadas** | Rodada 4 | Criar `UIRegistry`; gerar allowlist do AC; aplicar escala de `DisplayOrder`; unificar safe area | `UIRegistry` cobre 100% das GUIs de `PlayerGui` |
| **4. QA e acessibilidade** | Rodada 4 (Camila/Rafael) | Contraste, foco gamepad, toque, 4 tamanhos, 3 inputs | Relatório `07 - Relatório de QA` sem P0/P1 |

### Compatibilidade durante a Fase 1

- `UIController` continua rodando até a Fase 2. Como ele reescreve cores e tamanhos, uma GUI redesenhada com tokens pode ser "repintada" por ele por matching de RGB. Mitigação: registrar a GUI em `UIController.managedScreens` **não** basta; na Fase 2, adicionar um `ignored` por atributo (`SetAttribute("SkipUnifiedStyling", true)`) ou remover a GUI do mapa antes do redesign. [Inferido: precisa validar em playtest]
- `ACClientSignals.GUI_ALLOWLIST` deve ser atualizada ao criar/renomear GUI, senão G-01 falso-positivo.
- `RecrutamentoGUI` já hoje está fora da allowlist e do `UIController` - regularizar na Fase 3.

---

## 9. Verificação (o que foi de fato conferido)

> [!success] Evidência coletada no Studio (Edit) em 2026-12-16
> Nenhum playtest foi executado nesta rodada.

| Verificação | Resultado |
| --- | --- |
| Sintaxe via `loadstring` - `UITheme` | OK |
| Sintaxe via `loadstring` - `UIComponents` | OK |
| `require(UITheme)` | OK, `Version = 2.0.0` |
| Campos v1 presentes (`Colors`, `Fonts`, `Radius`, `Spacing`, `Breakpoints`) | Todos presentes |
| Valores v1 intactos (amostra: `Background`, `Radius.Panel`, `Spacing.TouchTarget`, `Breakpoints.SmallWidth`) | Todos iguais aos originais |
| Campos v2 presentes (`Typography`, `Stroke`, `Sizes`, `States`, `Motion`, `Opacity`, `DisplayOrder`) | Todos presentes |
| Contraste `Text` × `Surface` | 15,42:1 |
| Contraste `TextOnAccent` × `Accent` | 6,63:1 |
| `require(UIComponents)` | OK, `Version = 1.0.0` |
| Smoke test `Button` | `TextButton`, `MinSize = 44×44`, `Activated` presente, `FocusRing` presente |
| Smoke test `Panel` | `Frame` com `Header` e `Content` |
| Smoke test `Card` | `Frame`, `AutomaticSize = Y` |
| Smoke test `Notification` | `CanvasGroup` com 6 filhos |
| Smoke test `Bar` | `Frame`, fill em 0,5 |
| Smoke test `Menu` | `ScrollingFrame` + item `TextButton` |
| Smoke test `Tooltip` | `Frame`, `Visible = false` |
| Smoke test `Loading` | `Frame` |
| Smoke test `Confirm` | overlay `TextButton`, `Panel`, `Result` (BindableEvent) |
| Smoke test `ConfigureScreen(Modal)` | `DisplayOrder = 30`, `CoreUISafeInsets`, `ResetOnSpawn = false` |
| Snapshots `game-source/ReplicatedStorage/UITheme.lua` × Studio | Idênticos: `len=4111`, 185 linhas, `h1=3944509735`, `h2=576619369` |
| Snapshots `game-source/ReplicatedStorage/UIComponents.lua` × Studio | Idênticos: `len=30317`, 977 linhas, `h1=2240248306`, `h2=1500642855` |

> [!note] Sobre o `require` em sessão longa
> O `require` do Studio cacheia módulos já carregados na sessão. Depois de editar `UITheme`, a checagem de `DisplayOrder.System` foi refeita com `loadstring(Source)()` (carregamento novo) e confirmou `System = 100`. Em uma sessão/playtest novo o cache não existe.

---

## 10. Riscos e questões abertas

| # | Risco / questão | Impacto | Próximo passo |
| --- | --- | --- | --- |
| 1 | `UIController` repinta GUIs redesenhadas por matching de RGB | Alto - desfaz o redesign | Fase 2: atributo de opt-out por GUI |
| 2 | Três adaptadores ainda ativos até a Fase 2 | Alto - layout imprevisível | Um por vez, com matriz de qual adaptador toca qual GUI |
| 3 | `RecrutamentoGUI` fora da allowlist do anti-cheat | Médio - G-01 falso-positivo | Registrar ou incluir no `UIRegistry` |
| 4 | `EconomiaGUI` usa remotes inexistentes (`ResgataCode`, `CodeResult`) | Médio - fluxo quebrado | Decidir: criar remotes ou remover fluxo |
| 5 | `Mobile` citada pelo `UIController` não existe | Baixo - código morto | Remover na Fase 2 |
| 6 | HUD do ACS é 70% dos `GuiObject`s e tem tema próprio | Alto - esforço de redesign | Decidir na Rodada 3 se entra no tema EB |
| 7 | `TextScaled` em 154 objetos | Médio - legibilidade/perf | Substituir por escala fixa + `AutomaticSize` nas GUIs migradas |
| 8 | Sem suporte a gamepad nas GUIs do projeto | Alto - console | Rafael na Rodada 3/4 + `UIComponents` já entrega foco |
| 9 | `Confirm` usa `Modal` em `pcall` (propriedade pode variar por versão) | Baixo | QA valida em playtest |
| 10 | Componentes ainda não têm Dropdown/Toggle/Slider/Tabs/Input | Médio | Adicionar na Fase 1 conforme a necessidade das GUIs |

---

## 11. Links

[[Brief do Redesign]] · [[01 - Pesquisa e Diretrizes]] · [[02 - Inventário de GUIs]] · [[Equipe de Revisão]] · [[Home]]
