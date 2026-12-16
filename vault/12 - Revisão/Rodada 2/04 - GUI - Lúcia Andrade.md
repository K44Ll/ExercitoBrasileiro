---
tags: [revisao, rodada-2, gui]
status: concluido
---

# GUI - Lúcia Andrade (Rodada 2 - Correção)

## Resumo

Rodada de correção autorizada pelo dono do jogo. Fiz 18 operações `multi_edit` em 14 scripts da área de GUI, todas verificadas por compilação (`loadstring` via `execute_luau` - sem executar) e releitura. Nenhum script de outro dono foi editado no jogo; o único arquivo fora da minha árvore de snapshots foi o `StarterGui/Loja/Frame/DragScript.lua` do `game-source/`, atualizado porque o `DragScript` da Loja estava na minha lista de correções (U-14). Sem playtest, conforme as regras.

## Correções

| ID | Finding | Gravidade | Script | Mudança | Verificação | Status |
|----|---------|-----------|--------|---------|-------------|--------|
| U-02 | Dropdown de sugestões clipado | Média | `AdminBarClient` | `mainFrame.ClipsDescendants = true` → `false` (linha 34). Os textos dos filhos já nascem transparentes, então nada mais aparece fora da barra durante a animação de abertura. | Leitura pós-edição (linha 34) + `loadstring` OK | Corrigido |
| U-03 | Cursor briga com o ACS por `MouseIconEnabled` | Média | `CustomCursorGUI.CursorHandler` | Removida a escrita a cada `RenderStepped`. O cursor do sistema é ocultado uma vez e re-ocultado por `GetPropertyChangedSignal("MouseIconEnabled")` (orientado a evento, sem custo por frame). Na 1ª tentativa eu havia apenas "soltado" o cursor - ao inspecionar o `ACS_Framework` vi que ele seta `MouseIconEnabled = true` no spawn e ao desequipar arma, o que geraria **dois cursores visíveis**; por isso o refinamento. | `loadstring` OK; fonte relida | Corrigido (com nota: o ACS continua tentando reexibir; o cursor custom segue sendo o único, agora sem loop por frame) |
| U-04 | Adaptadores móveis escrevem as mesmas propriedades | Média | `MobileGuiAdapter` | Removidas as escritas de `AnchorPoint`/`Position`/`Size` de painéis e botões que o `UIController` gerencia; mantida apenas a `UIScale` de fallback (agora só age se o painel for baseado em offset). Removida a função `adaptMobileButton` (morta: a GUI `Mobile` não existe). | `loadstring` OK; `adaptMobileButton` ausente no snapshot (grep) | Corrigido (parte do U-04; o `MobileOptimizer` continua escrevendo tamanhos de botão - ver U-09/adiados) |
| U-05 | `UIController` re-centralizava painéis a cada descendente | Média | `UIController` | `playerGui.DescendantAdded` não chama mais `adaptAll()`; o descendente novo continua sendo estilizado por `styleObject`. O layout estático agora roda só na carga, em `ChildAdded` de ScreenGui e em mudança de `ViewportSize`/câmera. | `loadstring` OK; trecho relido (linhas 509-517) | Corrigido |
| U-06 | Aspect ratio 1.8 anula o tween do painel de Configurações | Média | `ConfiguracoesUI.ConfigLogic` | Ao iniciar, normaliza o `UIAspectRatioConstraint` do `MainPanel` para `350/450` (FitWithinMaxSize, DominantAxis Width) - o painel abre exatamente no tamanho do tween (350×450) no desktop. | `loadstring` OK; trecho relido (linhas 93-100) | Corrigido |
| U-09 | `MobileOptimizer` destruía `UIAspectRatioConstraint` | Média | `MobileOptimizer` | Os 5 `aspect:Destroy()` foram substituídos pelo helper `applyPanelLayout(panel, size)`: aplica o tamanho mobile e **fixa o ratio no tamanho aplicado**, sem destruir a constraint. | `loadstring` OK; 5 blocos relidos | Corrigido |
| U-10 | AdminBar inacessível no mobile / gate de rank morto | Média | `AdminBarClient` | Adicionado botão ⚡ 44×44 (topo esquerdo) que chama `toggleAdminBar`, criado só quando `TouchEnabled and not KeyboardEnabled`. O gate `GetRankInGroup(0)` **não foi alterado** - ver adiados. | `loadstring` OK; trecho relido (linhas 163-181) | Parcial |
| U-13 | Torre sem canvas no ScrollingFrame | Média | `TorreUI.TorreClient` | `container.AutomaticCanvasSize = Enum.AutomaticSize.Y` e `CanvasSize = 0`. | `loadstring` OK; trecho relido (linhas 120-121) | Corrigido |
| U-14 | Painéis arrastáveis podem ser perdidos fora da tela | Média | `DragScript` de Armário, Rádio e Loja (3 cópias) | `update()` agora clampa a posição absoluta: mínimo de 60 px do painel visível na horizontal e cabeçalho sempre alcançável na vertical (`MIN_VISIBLE`, usando `startAbs` capturado no `InputBegan`). | `loadstring` OK nos 3; `MIN_VISIBLE` presente nos 3 snapshots | Corrigido |
| U-15 | Dois sistemas de hover concorrentes | Baixa | `UniversalHoverEffect` + `UIController` | Cada um verifica o atributo do outro (`HoverHooked` × `UnifiedHoverHooked`): quem aplicar primeiro no botão vence e não há efeito duplo. Editei o `UIController` também (1 linha) porque a correção exige a checagem nos dois lados - ambos são meus. | `loadstring` OK nos dois | Corrigido |
| U-16 | `UIController` desligava todos os UIGradients | Baixa | `UIController` | Gradientes dentro da ScreenGui `MainMenu` são preservados; os demais continuam normalizados. | `loadstring` OK; trecho relido (197-204) | Corrigido |
| U-18 | Toggles/slider não ressincronizam | Baixa | `ConfiguracoesUI.ConfigLogic` | Valores iniciais agora vêm dos atributos existentes (sem sobrescrever com `nil`); `setupToggle` e o slider escutam `GetAttributeChangedSignal` e atualizam o visual quando outro sistema muda o atributo. | `loadstring` OK; trechos relidos | Corrigido |
| U-19 | `DeathCameraTween` ignorava personagem já existente | Baixa | `DeathCameraTween` | O corpo virou `setupCharacter(character)` com tabela `hookedCharacters` (evita conexão dupla); conecta em `CharacterAdded` **e** no `player.Character` atual. | `loadstring` OK; arquivo relido inteiro | Corrigido |
| U-20 | Detalhes do cursor | Baixa | `CustomCursorGUI.CursorHandler` | `NameTag` clampada ao viewport; `LastInputTypeChanged` alterna cursor custom × sistema em dispositivos híbridos; `RenderStepped` ignora quando a GUI está desabilitada. `DisplayOrder = 9999` mantido (cursor deve ficar acima de tudo - decisão registrada). | `loadstring` OK; fonte relida | Corrigido (DisplayOrder mantido de propósito) |
| U-23 | Fade fixo da Viagem Rápida | Baixa | `ViagemRapidaMainFrame.ViagemRapidaClient` | Após o `FireServer`, aguarda a posição do `HumanoidRootPart` mudar (>5 studs) com timeout de 3 s antes de desfazer o fade. A tabela `DESTINOS` foi **mantida de propósito** - o próprio código explica que o StreamingEnabled pode esconder as parts. | `loadstring` OK; trecho relido (147-158) | Parcial (fade corrigido; lista estática justificada) |
| U-26 | Textos sem acentuação | Baixa | `KillFeedGUI.KillFeedClient` | O KillFeed não tem textos próprios (mensagens vêm do servidor); adicionei guarda `if not lbl.Parent then return end` antes do tween de fade. Os textos ("EXERCITO", "CREDITOS", "RESGATAR CODIGO") estão em `LoadingUI` e `EconomiaGUI`, de outros donos nesta rodada. | `loadstring` OK; trecho relido | Parcial |

## Adiados / não corrigidos nesta rodada

| ID | Motivo |
|----|--------|
| U-01 | `LoadingUI` - Beatriz está corrigindo nesta rodada (script de outro dono). |
| U-07 | `Armario-Armario.bg.UI.LocalScript` - Sofia é a dona nesta rodada. O layout interno fixo continua; precisa de rework junto com o redesign mobile do Armário. |
| U-08 | `EconomiaGUI` - Helena/Sofia. |
| U-10 (parte do rank) | `AdminService` (servidor) usa exatamente o mesmo `GetRankInGroup(0)` do cliente. Corrigir só o cliente faria a barra aparecer para quem o servidor rejeita - pior UX. Precisa de correção coordenada do dono do servidor (Carla). |
| U-11, U-12 | `LoadingUI` - Beatriz. |
| U-17 | Ainda existem duas `UIScale` possíveis (MobileAdapterScale × UnifiedResponsiveScale); mitigado ao remover as demais escritas do `MobileGuiAdapter`, mas a unificação completa depende de consolidar os adaptadores. |
| U-21 | `BTN_RADIO` não estava na lista desta rodada. |
| U-22, U-28 | `EconomiaGUI` - Helena/Sofia. |
| U-24, U-25 | `PranchetaManager` - Sofia. |
| U-27 | `UIController` aplica fonte do tema só a Button/TextBox; estender a TextLabel muda a tipografia de todas as telas - decisão de design, não um bug claro. |
| U-29, U-30 | Info - sem ação. |

## Verificação

- **Compilação estática (sem executar):** os 14 scripts editados foram lidos do Studio e compilados com `loadstring` via `execute_luau` → todos `OK`. Depois da última edição do `CursorHandler`, compilado de novo → `OK`.
- **Marcadores nos snapshots:** grep em disco confirmou cada mudança (`MIN_VISIBLE` nos 3 DragScripts, `AutomaticCanvasSize`, `deadline`, `AdminToggle`, `ClipsDescendants = false`, `Nao reaplicar o layout`, `screen.Name == "MainMenu"`, `adaptMobileButton` ausente, `applyPanelLayout`, `panelAspect`, `setSliderVisual`, `if not lbl.Parent`, `UnifiedHoverHooked`, `hookedCharacters`, `GetPropertyChangedSignal("MouseIconEnabled")`).
- **Snapshots:** 14 arquivos atualizados em `game-source/` a partir do conteúdo exato do Studio; `CursorHandler` ressincronizado após o refinamento.
- **Limite desta verificação:** sem playtest (proibido), não há prova de comportamento visual. Os pontos abaixo são riscos residuais que precisam de playtest.

## Riscos residuais (precisam de playtest)

1. `UIController`: `adaptRuntimeScreen` agora roda só na criação da ScreenGui e em mudança de viewport. Se algum sistema criar o frame escalável **depois** de parentear a GUI, ele não será escalado.
2. `MobileOptimizer`: o ratio é fixado uma única vez pelo tamanho aplicado; girar o celular não recalcula (o script já roda uma vez só).
3. `DeathCameraTween`: `hookedCharacters` usa chaves fortes (referência aos personagens antigos fica retida até o fim da sessão) - vazamento pequeno e limitado.
4. `CursorHandler`: o ACS ainda tenta reexibir o cursor; a re-ocultação orientada a evento mantém o cursor custom como único, mas o "desejo" do ACS de mostrar a seta não é honrado (comportamento anterior preservado).
5. `AdminBar`: o dropdown agora pode desenhar acima da barra; em telas muito baixas pode sair da parte superior - não verificado visualmente.

## Links

[[Home]] · [[Equipe de Revisão]] · [[04 - GUI - Lúcia Andrade]]
