---
tags: [interface, menus, topbarplus]
status: parcial
---

# Menus

## Identificação

- **Objetivo:** catalogar todos os menus/overlays do jogo - o que é estático no StarterGui, o que é gerado em runtime, como abrem/fecham e em que ordem aparecem.
- **Localização (instâncias):** `StarterGui` (10 ScreenGuis estáticas), `PlayerGui` (menus de runtime) e `Workspace.TopbarPlus` (barra superior).
- **Arquivos/scripts envolvidos:** `LoadingUI`, `PrivateServerClient`, `UIController`, `UniversalHoverEffect`, `ConfiguracoesUI.ConfigLogic`, `RadioGUI.*`, `Loja.*`, demais scripts de menu de cada sistema.

## Funcionamento

### Menu principal

- `MainMenu` é **gerado por código** (`LoadingUI`) e ocupa a tela inteira (`DisplayOrder = 1000`, `IgnoreGuiInset`).
- Conteúdo: título, subtítulo, barra de progresso, botões **PLAY** e **CREDITOS**, painel de créditos com X.
- PLAY dispara `MainMenuEvent("Play")` (o servidor dá `LoadCharacter`), reabilita a Backpack e destrói o menu; CREDITOS só troca os botões pelo painel.
- A `ScreenGui` `MainMenu` é registrada no `UIController` (`managedScreens`), mas a área segura é deliberadamente **não** aplicada a ela.

### Barra superior (`TopbarPlus`)

O módulo `Workspace.TopbarPlus.Icon` cria as ScreenGuis `TopbarStandard`/`TopbarCentered` em runtime. Ícones identificados neste conjunto:

| Ícone | Ordem | Quem cria | Quando |
|---|---|---|---|
| "Privado" | 1 | `PrivateServerClient` | Sempre (desktop e mobile) |
| "📻 Rádio" | 3 | `RadioGUI.BTN_RADIO.LocalScript` | Mobile + gamepass de rádio |
| "🛒 Loja" | 4 | `Loja.BTN_OPENLOJA.OPENLOJA` | Mobile |
| "Config" | 5 | `ConfiguracoesUI.ConfigLogic` | Mobile |

Outros ícones (administração, prisão etc.) podem ser criados por sistemas fora desta área.

### Menus estáticos no StarterGui

| ScreenGui | Enabled | ResetOnSpawn | Papel | Documento |
|---|---|---|---|---|
| `RadioGUI` | true | true | Rádio (painel + botão) | [[Rádio]] |
| `Armario-Armario` | false | false | Armário de fardas/equipamentos | [[Armário]] |
| `Loja` | true | true | Loja de gamepasses | [[Loja e Gamepasses]] |
| `Prancheta` | false | true | Prancheta de recrutamento/aprovação | [[Prancheta]] |
| `CustomCursorGUI` | true | false | Cursor customizado | [[HUD]] |
| `KillFeedGUI` | true | false | Kill feed | [[HUD]] |
| `TorreUI` | true | false | Controle da torre | [[Torres]] |
| `ConfiguracoesUI` | true | false | Configurações | [[Configurações]] |
| `EconomiaGUI` | true | true | HUD de dinheiro/códigos | [[HUD]] |
| `ViagemRapidaGUI` | true | false | Viagem rápida | [[Viagem Rápida]] |

Todas têm `IgnoreGuiInset = true` no template (o `UIController` depois força área segura na maioria), `DisplayOrder = 0` exceto `CustomCursorGUI` (9999), e `ZIndexBehavior` variado (Sibling ou Global).

Não existe `ReplicatedStorage.Resources` nem pasta dedicada de assets de UI no DataModel: as imagens das interfaces são `ImageLabel`/`ImageButton` embutidos nas próprias GUIs, e a única referência de asset compartilhada é `ReplicatedStorage.TopbarPlusReference` (ObjectValue → `Workspace.TopbarPlus.Icon`).

### Menus de runtime

Criados no `PlayerGui` por outros sistemas e gerenciados pelo `UIController`: `PrisaoOficialGui`, `PrisaoPresoGui`, `HeistHUD`, `HackMinigameGUI`, `LojaKaliGUI`, `PixGUI`, `AdminBarGui`, `PrivateServerGui` (este por `PrivateServerClient`).

### Ordem de exibição (UIController)

```
MainMenu (1000)
 AdminBarGui (300)
  PrisaoPresoGui (270)
   PrisaoOficialGui (260)
    PrivateServerGui (250)
     HackMinigameGUI (240)
      PixGUI (230)
       LojaKaliGUI (220)
        HeistHUD (200)
         ConfiguracoesUI (150)
          Prancheta (140)
           TorreUI (130)
            ViagemRapidaGUI (125)
             Armario-Armario (120)
              Loja (110)
               RadioGUI (100)
                KillFeedGUI (60)
                 EconomiaGUI (40)
```

### Mecânica de abrir/fechar

- **Não há um gerenciador central de menus**: cada sistema controla `Visible`/`Enabled` da sua GUI (ex.: `RadioGUI` alterna `GUI_RADIO.Visible`; `Loja` alterna `Frame.Visible`; `ConfiguracoesUI` alterna `MainPanel.Visible`; `PrivateServerClient` anima `CanvasGroup.GroupTransparency`).
- Menus não são modais: nada fecha os outros ao abrir - várias GUIs podem ficar visíveis ao mesmo tempo (só `MainMenu` cobre tudo).
- `Armario-Armario` é aberto por um `ProximityPrompt` no mundo via `StarterPlayerScripts.AbreGUI` (o script liga `ScreenGui.Enabled = true`).
- `ReplicatedStorage.Eventos.AbreUIs` (RemoteEvent) existe mas **nenhum script o referencia** - aparentemente legado/abandonado.
- Fechamento: botão X de cada painel, clique no overlay (Private Server), `Esc` (Private Server).

### Estilo

Há três camadas de aparência convivendo:

1. **Tema por script de cada GUI** (`RadioGUI`, `Loja`, `ConfiguracoesUI`, `PrivateServerClient` aplicam suas próprias paletas - quase todas iguais: fundo 10,16,10 / painel 18,28,18 / verde 72,200,72).
2. **`UIController`** - normaliza cores para `ReplicatedStorage.UITheme`, força cantos/strokes/fontes, adiciona hover e alvos de toque, define DisplayOrder e área segura.
3. **`UniversalHoverEffect`** - adiciona um `Frame` branco `HoverOverlay` a todo `TextButton`/`ImageButton` do PlayerGui, com fade no hover/click.

`HDAdminInterface`, `TopbarStandard` e `Chat` são excluídos das três camadas.

## Dependências

- **Módulos utilizados:** `ReplicatedStorage.UITheme`; `Workspace.TopbarPlus.Icon`; `ReplicatedStorage.PrivateServer.Config`.
- **Eventos recebidos:** `MainMenuEvent`, `PlayerGui.ChildAdded/DescendantAdded`, `ViewportSize`, cliques/`Activated`.
- **Eventos enviados:** `MainMenuEvent("Play")`, `RadioAction`, `CreateServer`/`JoinServer`, `ResgataCode`.
- **Dados consumidos:** `OnMobile`, `leaderstats.Patente`, `plr.Radio`, `plr.Economia.Dinheiro`.
- **Dados produzidos:** `MainMenu`, `PrivateServerGui`, ícones da topbar, popups.

## Integrações

- **Sistemas relacionados:** [[Loading]], [[Configurações]], [[Rádio]], [[Private Server]], [[Loja e Gamepasses]], [[Armário]], [[Prancheta]], [[Viagem Rápida]], [[Torres]], [[Prisão]], [[HUD]], [[Mobile]].
- **Como se comunicam:** `Visible`/`Enabled` das GUIs, remotes específicos de cada sistema e a barra TopbarPlus.
- **O que acontece se a dependência falhar:** sem `TopbarPlus`, menus de mobile não abrem (o `require` falha); sem `UIController`, cada GUI mantém seu estilo original; sem `OnMobile`, os botões físicos aparecem.

## Implementação

- **Funções importantes:** `styleScreen`, `applySafeArea`, `adaptRuntimeScreen` (UIController); `openGui`/`closeGui`/`showCodePopup` (PrivateServerClient); `togglePanel` (ConfigLogic); `applyHover` (UniversalHoverEffect).
- **Variáveis relevantes:** `managedScreens`, `displayOrders`, `ignoredAncestors`; `_G.ConfigIcon`, `_G.RadioIcon`, `_G.LojaIcon`.
- **Estruturas de dados:** tabelas de nome→bool e nome→ordem.
- **Regras de negócio:** menus de topo ficam abaixo do MainMenu; GUIs de administração acima de tudo; menus móveis viram ícones.
- **Limitações conhecidas:**
  - Sem estado exclusivo entre menus (abrir um não fecha outro).
  - Três sistemas de estilo e dois de hover sobrepostos.
  - `AbreUIs` morto.
  - Várias GUIs `Enabled = true` o tempo todo (só o conteúdo interno fica invisível).
  - O `UIController` depende de nomes exatos das ScreenGuis; renomear quebra a padronização.

## Estado

**Parcialmente implementado.** A experiência de menus existe e cobre loja, rádio, configurações, servidor privado, armário, prancheta etc., mas com camadas concorrentes e sem um framework único de navegação. Inventário estático completo; o comportamento interno de menus de outros sistemas é documentado nos respectivos documentos.

## Rastreabilidade

- `StarterPlayer.StarterPlayerScripts.UIController` → `managedScreens` / `displayOrders`.
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `Instance.new("ScreenGui")` `MainMenu`.
- `StarterPlayer.StarterPlayerScripts.PrivateServerClient` → `topbarIcon = Icon.new()` / `topbarIcon:setLabel("Privado")`.
- `StarterGui.ConfiguracoesUI.ConfigLogic` → `if isMobile then openBtn.Visible = false` + `_G.ConfigIcon`.
- `StarterPlayer.StarterPlayerScripts.UniversalHoverEffect` → `applyHover` → `overlay.Name = "HoverOverlay"`.
- `StarterPlayer.StarterPlayerScripts.AbreGUI` → `prompt.Triggered` → `screenGui.Enabled = true`.

## Links

[[Loading]] · [[Configurações]] · [[Rádio]] · [[Private Server]] · [[HUD]] · [[Mobile]] · [[Loja e Gamepasses]] · [[Armário]] · [[Prancheta]] · [[Fluxos de Interface]]
