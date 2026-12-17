---
agente: Juliana Reis
equipe: 7 - Performance e Otimização
papel: Medição de performance da camada de UI
rodada: EB Evolution - Fase 3/4 (medição)
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
data: 2026-12-16
status: concluído (somente leitura)
---

# 06 - Performance da UI

> [!info] Escopo e método
> Medição **somente leitura** do custo introduzido pela nova camada de UI (redesign + input/navegação) no Studio `f4086611-5482-4136-b54c-4a6a44edff81` (Exército Brasileiro [EB]). Nada foi editado no jogo durante esta medição; a otimização do G-01 pela Equipe 7 veio depois, com edição autorizada (§2.7).
> - **Contagens estáticas** via `execute_luau` no DataModel de Edição (propriedades, instâncias, `Source` dos scripts).
> - **Snapshot de runtime** aproveitando um playtest que outro agente iniciou durante a medição (Client lido em modo Play e depois encerrado). Esse snapshot é incidental: serve para contagem de instâncias vivas, não para tempo de frame.
> - **Sem MicroProfiler/Script Profiler**: não houve captura de tempo de CPU/GPU. Tudo que depende de tempo de execução está marcado como **[I] inferido**.
> Confiança: **[C]** confirmado por medição · **[I]** inferido · **[?]** desconhecido.

## 1. Resumo executivo

**A nova camada de UI não introduziu nenhum laço por frame.** `UINavigation` tem 0 `RenderStepped`/`Heartbeat`/`BindToRenderStep` e o `UIController` também. O custo novo é **event-driven e de renderização**:

| Número principal | Valor medido |
|---|---|
| `UINavigation.attach` | **13** chamadas em **10 scripts** (22 `require`s do módulo) |
| Conexões persistentes criadas pela navegação | **~150** [I]: 39 de painel + 2 por botão (~110 para ~55 botões) + 1 global (Escape) + 1 por `bindSlider` |
| Laços por frame novos da nova camada | **0** [C] |
| `TextScaled` na UI do jogo (StarterGui + HUD ACS) | **0** (era 60 em [[01 - Pesquisa e Diretrizes]] §3.3 e 82 no HUD desligados por [[06 - Redesign por GUI]] §8.1) |
| `TextScaled` em runtime no PlayerGui | 1.168 - **todos** no HD Admin (não é UI do time) |
| `MouseButton1Click` real no código do jogo | **0** (a única ocorrência é um comentário em `UIComponents:9`) |
| Adaptadores mobile ativos | **1** (`UIController`); `MobileOptimizer` e `MobileGuiAdapter` com `Enabled=false` |
| `TweenService` no código do jogo | 191 referências em 53 scripts (baseline documentado: 205 em 55) |
| `ReadVoxels` do HUD de posturas | **5 Hz** (`while task.wait(0.2)`), era por frame |

O que **não** melhorou (ainda): o `UIController` vaza uma conexão de `ViewportSize` a cada troca de câmera. O laço de render do `ACS_Framework` (G-01) foi otimizado pela Equipe 7 nesta rodada - 1,62 ms → 0,66 ms por frame no harness (§2.7).

## 2. Custo da nova camada de UI

### 2.1 UINavigation (`ReplicatedStorage.UINavigation`)

Medido no módulo: **337 linhas, 9.433 bytes**.

| Métrica do módulo | Valor |
|---|---:|
| `:Connect(` | 7 |
| `:Disconnect(` | 2 (só dentro de `handle.destroy`) |
| `GetPropertyChangedSignal` | 2 (`Visible` do painel, `Enabled` da ScreenGui) |
| `DescendantAdded` | 1 (por painel) |
| `SelectionGained` / `SelectionLost` | 2 / 2 (par por botão) |
| `ContextActionService:BindActionAtPriority` | 1 (ButtonB, prioridade 3000, só enquanto há painel aberto) |
| `RenderStepped` / `Heartbeat` / TweenService | **0 / 0 / 0** |
| `while` | 1 (`isShown` sobe a hierarquia, sem yield) |

**Por `attach(panel)`** [C, lido no código]:
- 3 conexões de painel: `Visible`, `Enabled` da ScreenGui e `DescendantAdded`;
- 2 conexões por botão (`SelectionGained`/`SelectionLost`), protegidas pelo atributo `UINavigationHooked` (não duplica);
- um `UIStroke` "FocusRing" por botão (`Enabled=false` até o foco);
- `panel.SelectionGroup = true` e `GuiService:AddSelectionParent` ao abrir.

**Totais** [I, extrapolado dos botões estáticos]: 39 botões nos painéis estáticos attachados (RadioGUI 11, Prancheta 9, TorreUI 6, ConfiguracoesUI 4, Loja 4, Armario 3, Viagem 2) + painéis de runtime (LoadingUI, PrivateServer, Economia) → ~55 botões → ~110 conexões por botão. Mais 39 de painel (13 × 3), 1 global (`InputBegan` para Escape, permanente) e 1 por slider (`bindSlider` é chamado 1×, em `ConfigLogic`).

`markOverlay` é chamado 2× (PrivateServerClient). `handle.destroy()` **nunca é chamado** no jogo (0 sites), então as conexões de painel vivem a sessão inteira - aceitável por design (painéis duram a sessão), mas deve constar.

### 2.2 UIController × adaptadores

`StarterPlayer.StarterPlayerScripts.UIController`: **531 linhas, 9 conexões, 0 desconexões, 0 laços por frame**.

| Item | Valor |
|---|---|
| Telas gerenciadas (`managedScreens`) | 18 |
| `playerGui.ChildAdded` / `DescendantAdded` | 1 / 1 |
| `camera.ViewportSize` | 2 conexões no boot + **1 nova a cada mudança de `workspace.CurrentCamera`** (linha 526) |
| `workspace.CurrentCamera` | 1 |
| Botões com hover próprio | 4 conexões por botão (`MouseEnter/Leave/MouseButton1Down/Up`) |
| `TweenService` / `Instance.new` | 6 referências / 5 |
| `UIScale` criada em runtime | até 6 (`fitFixedPanel` em adaptRuntimeScreen). No playtest observado: 4 `UIScale` no total e 0 "UnifiedResponsiveScale" |

**Achado:** na linha 523-529, o handler de `CurrentCamera` conecta `viewportSize` da câmera nova sem desconectar a anterior. Cada respawn/troca de câmera acumula uma conexão extra de `adaptAll` - e `adaptAll` re-estiliza todas as 18 telas gerenciadas (`GetDescendants` + `styleObject` por descendente). Sem janela temporal de debounce (só `task.defer` coalescente dentro do frame).

`StarterGui.MobileOptimizer` e `StarterPlayerScripts.MobileGuiAdapter`: **`Enabled=false`** [C] - o G-13 (três adaptadores) está efetivamente resolvido em operação. Os scripts continuam no lugar para reversão.

### 2.3 UIScale e constraints

| Onde | UIScale | UISizeConstraint | UIAspectRatioConstraint | UITextSizeConstraint |
|---|---:|---:|---:|---:|
| StarterGui (10 ScreenGuis, 103 GuiObjects) | 1 (+ até 6 em runtime) | 11 | 3 | 9 |
| HUD ACS (292 GuiObjects) | 0 | 28 | 25 | 0 |
| PlayerGui em runtime (playtest) | 4 | - | - | 18 |

Nenhum `UIScale` no HUD; as constraints são custo de layout (não por frame). Os 25 `UIAspectRatioConstraint` do HUD e os 28 `UISizeConstraint` são herança do layout original - não há sinal de duplicação de `UIScale` no mesmo painel no snapshot observado, mas os 6 `fitFixedPanel` podem criar "UnifiedResponsiveScale" em painéis de runtime se o `styleScreen` os tocar.

### 2.4 TweenService

- **191 referências em 53 scripts** no código do jogo (excluindo `Packages` e `TopbarPlus`) - praticamente o baseline documentado de 205/55. A UI redesenhada usa tweens de abertura/fechamento (Viagem 11, Rádio 3, Config 6, Torre 4, Loja...), mas são por evento.
- **O custo por frame do ACS_Framework foi otimizado nesta rodada** (ver §2.7): o `RenderStepped` agora reutiliza um `RaycastParams`, faz no máximo 1 raycast de bipé a 20 Hz, não percorre a arma por frame e usa `PivotTo`. Antes: 3 `TS:Create` (2683/2693/2699), 1 `GetDescendants()` (2827), 1 `SetPrimaryPartCFrame` (2707) e 2 `FindPartOnRay` por frame.
- `UINavigation` não cria tween nenhum.

### 2.5 GUIs ativas por tela

**No spawn (Edit, estado salvo):**
- StarterGui: **8 ScreenGuis habilitadas** de 10 (Radio, Loja, Cursor, KillFeed, Torre, Config, Economia, Viagem), mas apenas **5 GuiObjects efetivamente visíveis** de 103 (botão da Loja, ponto do cursor, KillFeed, engrenagem de Config...). Os painéis principais estão `Visible=false`; Armário e Prancheta estão desabilitadas.
- HUD ACS: **3 ScreenGuis habilitadas** (StatusUI order 1, GPShud 2, CombatLog 5) + 3 BillboardGuis habilitadas (DoorTag, BreachTag, CrossHair; TeamTagUI desabilitada) → **45 GuiObjects efetivamente visíveis** de 292.

**Em runtime (snapshot do playtest) [C]:**
- **21 ScreenGuis** no PlayerGui, **19 habilitadas** ao mesmo tempo (MainMenu, 4 Topbar, Freecam, HD Admin, StatusUI + menus do jogo).
- **4.554 GuiObjects**, **1.860 GuiButtons**, 1.168 `TextScaled`, 111 `UIStroke` (110 habilitados), 56 ScrollingFrames.
- O **HD Admin domina**: 4.055 GuiObjects (89%), 3.011 visíveis, 1.719 botões e **1.168 TextScaled**. A UI do time no runtime soma ~500 GuiObjects (StatusUI 262, Armário 53, Prancheta 49, Loja 21, Rádio 20, Config 20, Economia 13, Viagem 5, Torre 4, KillFeed 1, cursor 2).

### 2.6 HUD do ACS - efeito do lote 2

| Métrica | Antes (doc) | Agora [C] |
|---|---:|---:|
| `TextScaled` | 82 desligados no lote 2 (0 restantes) | **0** |
| Fontes | mistura | Gotham 51 · GothamBold 7 · GothamMedium 25 (83/83) |
| Menor `TextSize` | abaixo de 12 | **12** |
| GuiObjects | 292 | 292 |
| Botões | - | 58 (56 `Selectable`), 0 `SelectionGroup` |
| `UIStroke` | - | 1 |
| DoorTag/BreachTag `MaxDistance` | infinito | **80** |
| CrossHair `MaxDistance` | infinito | infinito (mantido) |
| TeamTagUI | desabilitada | desabilitada |

Desligar `TextScaled` troca re-layout de texto por tamanho fixo: ganho de legibilidade previsível e custo de layout menor; em TV/4K o texto pode ficar pequeno (o `UITextSizeConstraint` é 0 no HUD) - é um compromisso de design, não regressão de performance.

### 2.7 G-01 - Laço de render do `ACS_Framework` (otimizado)

> [!success] Correção autorizada (Equipe 7)
> Edição autorizada no Studio do place **Exército Brasileiro [EB]** (placeId 121821352024962). A instância MCP conectada nesta rodada foi `0fe4df79-cd99-41a1-a8a4-56f0f9d523da` - o id `f4086611-5482-4136-b54c-4a6a44edff81` do brief não estava mais conectado.
> Script: `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`. `loadstring` do fonte final: **OK** (88.000 bytes). Snapshot em `game-source/StarterPlayer/StarterCharacterScripts/ACS_Client/`: `ACS_Framework.before-G01.lua` (antes, checksum 1244635069) e `ACS_Framework.lua` (depois, checksum 2889996457 - verificado idêntico ao Studio).

**O que mudou no bloco `Run.RenderStepped:Connect` (linha 2687):**

| Antes | Depois |
|---|---|
| `TS:Create(...)` do ícone do bipé a cada frame (3 variantes) | Tween criado só na mudança de estado do bipé |
| `WeaponInHand:SetPrimaryPartCFrame(...)` | `WeaponInHand:PivotTo(...)` (offset Handle→pivot pré-calculado na equipagem) |
| `WeaponInHand:GetDescendants()` por frame no bloco do laser | `LaserPointPart` cacheado na equipagem/ativação |
| `FindPartOnRayWithIgnoreList` (bipé + laser) | `workspace:Raycast` com um único `RaycastParams` reutilizado |
| Raycast do bipé a cada frame | 20 Hz (50 ms) |
| Raycast do laser a cada frame | só quando origem/direção mudam (>0,01 studs / >0,002 rad) |
| `RecoilSpring.p` / `cameraspring.p` lidos 3× cada por frame | 1 leitura por mola por frame (`p` é leitura pura) |
| Escritas de Crosshair/SightMark a cada frame | só quando o valor muda |

**Medição (harness em `execute_luau`, Edit, sem playtest):** 600 frames por variante × 3 execuções, FN FAL real com 88 descendentes, bipé acoplado, laser ativo, ADS.

| Métrica (por 600 frames = 10 s a 60 fps) | Antes | Depois | Equivalente por segundo |
|---|---:|---:|---|
| Tweens criados | 600 | 0 (steady state) | 60/s → 0/s |
| Instâncias visitadas (`GetDescendants`) | 52.800 | 0 | 5.280/s → 0/s |
| Raycasts | 1.200 (legados) | 760 (modernos) | 120/s → 76/s |
| `SetPrimaryPartCFrame` / `PivotTo` | 600 | 600 | 60/s |
| Avaliações de mola (`.p`) | 6.000 | 2.400 | 600/s → 240/s |
| Escritas em GUI | 4.200 | 1.200 | 420/s → 120/s |
| Tempo de frame (média) | 1,62 ms | 0,66 ms | **−59%** |
| Tempo de frame (mínimo) | 1,39 ms | 0,54 ms | **−61%** |

Micro-custos medidos (µs/chamada): `TS:Create+Play` 21,4 · `GetDescendants` 14,2 · ray legado 7,5 vs moderno 5,5 · `SetPrimaryPartCFrame` 81,8 vs `PivotTo` 58,6 · leitura de mola 1,3.

**Preservação visual:** mesma matemática de sway/FOV/mira (as leituras de mola só foram deduplicadas - `Spring.p` é leitura pura, sem avançar estado). `PivotTo` validado no Studio: o Handle termina exatamente no CFrame alvo (diferença 0). `SetFOV` não mudou (já criava tween só quando o alvo muda).

**Não verificável sem playtest:** sensação do sway/mira com menos escritas de GUI; latência percebida do ícone do bipé (máx. 50 ms); armas com `SightMark` sem `SurfaceGui.Border.Scope` (antes geravam erro por frame, agora são ignoradas).

## 3. Laços por frame da UI (inventário atual)

| Script | Laço | Trabalho por iteração | Estado |
|---|---|---|---|
| `ACS_Framework` (2865 L → 2916 L) | `RenderStepped` (2687) + `BindToRenderStep` | PivotTo, raycast moderno com params reutilizados, sem varredura da arma por frame | **otimizado** (G-01, §2.7) |
| `StatusUI.Main` (399 L) | `RenderStepped` (290) | 3 `FindPartOnRayWithIgnoreList` (267/321/373), `Players:FindFirstChild` (297-298) | **parcial**: 0 clones/frame (antes 2) |
| `GPShud.GPS` (147 L) | `RenderStepped` (45) | itera jogadores, clona/destrói blips | **inerte** (`EnableGPS` não existe no Config) |
| `StatusUI.Stances` (240 L) | `BindToRenderStep` + `while task.wait(0.2)` | shake de câmera por frame; `ReadVoxels` (208) a **5 Hz** | **melhorou** (era por frame) |
| `StatusUI.FomeSede` (79 L) | `while` | barras de fome/sede | inalterado |
| `CustomCursorGUI.CursorHandler` (93 L) | `RenderStepped` (92) | `mouse.Target` (64) + posição | **parcial**: `MouseIconEnabled` só por evento |
| `Prancheta.PranchetaManager` (824 L) | `RenderStepped` condicional (763) | raycast quando ativo | inalterado (G-17) |
| `Armario...UI.LocalScript` (502 L) | `RenderStepped` (1) | câmera do mostruário | inalterado |
| `Gd.Segurar.Segurar` (75 L) | `RenderStepped` + `while` | segurar objeto | inalterado |
| `ACClientSignals` (976 L) | `RenderStepped` + `Heartbeat` + 2 `while` | sinais/anti-cheat cliente | inalterado |

Fora dos laços, o custo per-frame restante vem de conexões de evento: `ACS_Framework` tem **32 `:Connect` + 4 `:connect` e 0 desconexões**; `StatusUI.Main` tem **6 + 15 legados**; `PranchetaManager` 22; `PrivateServerClient` 25; `Armario` 17; `Viagem` 13. Em nenhum script de UI há `:Disconnect(` fora do `UINavigation` - a maioria é intencionalmente vitalícia, mas é um ponto cego para vazamentos.

## 4. Comparação com os gargalos documentados (G-01..G-20)

O brief chama os itens de P-01..P-20; o vault os documenta como G-01..G-20 em [[Gargalos]].

| Item | Tema | Status agora |
|---|---|---|
| G-01 | Laço do ACS (tween/GetDescendants/CFrame por frame) | ✅ **corrigido nesta rodada**: ver §2.7 (1,62 ms → 0,66 ms/frame no harness) |
| G-02 | HUD de interação clona 2 GUIs/frame | 🟡 **parcial**: 0 clones [C]; raycasts e `FindFirstChild` por frame permanecem |
| G-03 | Radar GPS por frame | ⚪ sem mudança (inerte) [C] |
| G-04 | RopeDamper com 2 versões | ✅ **corrigido**: 130 linhas, 1 `Heartbeat:Connect` (linha 96), era 259 linhas/2 [C] |
| G-05 | `ReadVoxels` por frame | 🟡 **grande melhoria**: 5 Hz [C]; shake de câmera por frame permanece |
| G-06 | `Ignore_Model` crescente | ⚪ não remedido nesta rodada |
| G-07 | Laço por bala | ⚪ não remedido (fora do escopo de UI) |
| G-08 | Broadcast por tiro | ⚪ não remedido (fora do escopo de UI) |
| G-09 | 13 bandeiras `while true` | ⚪ não remedido nesta rodada |
| G-10 | Cursor por frame | 🟡 **parcial**: `MouseIconEnabled` por evento [C]; `RenderStepped`/`Target` continuam |
| G-11 | Carga do mundo | ⚪ não remedido nesta rodada |
| G-12 | 42 partes soltas | ⚪ não remedido nesta rodada |
| G-13 | 3 sistemas de UI concorrentes | ✅ **corrigido em operação**: 1 adaptador ativo [C] |
| G-14 | `Thread:Spawn` cria BindableEvent | ⚪ não remedido |
| G-15 | Efeitos de impacto | ⚪ não remedido |
| G-16 | Arrasto escreve CFrame no servidor | ⚪ não remedido |
| G-17 | Prancheta: raycast/rebuild | ⚪ sem mudança [C] |
| G-18 | APIs legadas | 🟡 **parcial**: `MouseButton1Click` real = 0 [C]; `wait`/`:connect` legados continuam no ACS |
| G-19 | Sons duplicados | ⚪ não remedido nesta rodada |
| G-20 | Organização do mundo | ⚪ não remedido nesta rodada |

**Melhorou:** G-04, G-13, G-05, G-02 (clones), G-10 (cursor), G-18 (input), G-01 (§2.7).
**Sem mudança / piora:** nenhum item piorou em relação ao baseline documentado; a UI ganhou conexões persistentes e `UIStroke`s novos (ver §5). O G-01 deixou de ser o maior custo por frame da lista.

## 5. Findings por gravidade

### Alta

**F-01 · O laço de render do ACS continua alocando Tweens e varrendo a arma por frame (G-01)** - **resolvido nesta rodada (§2.7)**: tweens só na mudança de estado, sem `GetDescendants` por frame, `PivotTo` e `RaycastParams` reutilizado; 1,62 ms → 0,66 ms por frame no harness.
`StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`: `RenderStepped` na linha 2652; depois dele, `TS:Create` em 2683/2693/2699, `SetPrimaryPartCFrame` em 2707, `GetDescendants()` em 2827, 2 `FindPartOnRay`, 0 `RaycastParams`. 47 referências de tween e 15 `InputBegan` no script, nenhuma desconexão. **[C código / I impacto]** - é o maior consumidor provável de CPU de UI por frame.

**F-02 · `UIController` acumula conexões de `ViewportSize` e re-estiliza O(n) por evento**
`UIController:523-529`: cada troca de `CurrentCamera` conecta um novo listener sem desconectar o anterior; `adaptAll` → `styleScreen` percorre `GetDescendants` das 18 telas gerenciadas. Debounce é só `task.defer` (dentro do frame), sem janela temporal. Cresce com respawns e redimensionamentos. **[C]**

### Média

**F-03 · `StatusUI.Main` ainda faz 3 raycasts legados e busca por nome de jogador por frame**
Linha 290 `RenderStepped`; 267/321/373 `FindPartOnRayWithIgnoreList`; 297-298 `game.Players:FindFirstChild(mouse.Target.Parent.Name)`. Os clones por frame e o `Human(Hit)` foram resolvidos (0 `:Clone()`, `FindFirstChildOfClass("Humanoid")` na 286), mas o custo por frame permanece. **[C código / I impacto]**

**F-04 · `UINavigation.refresh()` é O(n) a cada `DescendantAdded` com painel aberto**
`refresh()` = `panel:GetDescendants()` + `table.sort` + `ensureRing` por botão, agendado com `task.defer` a cada descendente novo. Em listas dinâmicas (Torre clona botões, Prancheta reconstrói cards) vira O(n²) de eventos enquanto aberto. Sem debounce temporal. **[C]**

**F-05 · Dois sistemas de hover concorrem pelos mesmos botões**
`UniversalHoverEffect` (5 conexões por botão: `ChildAdded` + `MouseEnter/Leave/Down/Up`, cria `HoverOverlay` + clona `UICorner`) × `UIController.hookButton` (4 conexões por botão). As guardas `HoverHooked`/`UnifiedHoverHooked` impedem duplicação na mesma instância, mas quem ganha é indefinido pela ordem de execução. No snapshot de runtime: `HoverOverlay=0` → o UIController venceu. **[C]**

**F-06 · `UIStroke` em 52% dos elementos do StarterGui**
54 `UIStroke`, todos habilitados, para 103 GuiObjects (mais ~1 por painel adaptado em runtime). Cada stroke habilitado é uma passada de desenho extra; o "FocusRing" da navegação só liga no foco. Reduzir stroke decorativo é ganho de render barato. **[C contagem / I custo de GPU]**

**F-07 · GPS com `RenderStepped` + clone/destroy continua um risco se reativado**
`GPShud.GPS:45` `RenderStepped`; `:Clone()` em 82/105/107; `:Destroy()` em 73/96. Hoje inerte porque `EnableGPS` não existe no Config. Não religar sem corrigir. **[C]**

### Baixa

**F-08 · `PranchetaManager` concentra conexões e tweens** - 824 linhas, 22 conexões, 17 tweens, 45 `Instance.new`, 0 desconexões; rebuild O(n²) de cards (G-17). Só custa com a prancheta em uso. **[C]**

**F-09 · `PrivateServerClient` com 25 conexões e 35 referências de tween** - 776 linhas, 41 `Instance.new`; GUIs só de demanda. **[C]**

**F-10 · `UINavigation.handle.destroy()` nunca é chamado** - 0 sites; as conexões de painel duram a sessão inteira e as conexões por botão não são rastreadas no handle (dependem da destruição da instância). Documentar ou usar em painéis recriados. **[C]**

**F-11 · HD Admin domina o PlayerGui em runtime** - 4.055 GuiObjects, 1.168 `TextScaled`, 1.719 botões, 2 `UIScale`. Não é UI do time, mas é 89% do custo de instâncias de UI do cliente; desabilitar a interface até o uso é o maior ganho isolado. **[C contagem / I impacto]**

**F-12 · Listener global de Escape permanente** - `UINavigation` conecta `UserInputService.InputBegan` no load do módulo e nunca desconecta. Custo desprezível (1 callback por tecla), mas é estado global. **[C]**

## 6. Recomendações priorizadas

1. **Fechar o G-01** (F-01): ✅ feito nesta rodada - tween do bipé só na mudança de estado; `SightMark`/`LaserPoint` cacheados na equipagem; `PivotTo` no lugar de `SetPrimaryPartCFrame`; `RaycastParams` reaproveitado (§2.7).
2. **`UIController`** (F-02): guardar a conexão de `ViewportSize` e desconectar a antiga ao trocar de câmera; debounce temporal (`task.delay(0.2)` coalescente) em `adaptAll`/`styleScreen`; parar de re-estilizar descendentes já estilizados (marca por atributo).
3. **`StatusUI.Main`** (F-03): mover a busca de alvo para `Heartbeat` a 10 Hz (ou só com menu aberto), `workspace:Raycast` com `RaycastParams` persistente e `Players:GetPlayerFromCharacter` em vez de busca por nome.
4. **`UINavigation`** (F-04): debounce do `refresh()` (ex.: `task.delay(0.1)` coalescente) e guardar todas as conexões no handle para `destroy()`.
5. **Hover único** (F-05): escolher um sistema (UniversalHoverEffect ou UIController) e desligar o outro; a guarda por atributo mascarou a duplicação, não a resolveu.
6. **Strokes** (F-06): manter `UIStroke` só para foco/borda de estado; remover o decorativo.
7. **GPS** (F-07): antes de religar, blips em `PlayerAdded/PlayerRemoving` e atualização a 15-20 Hz.
8. **HD Admin** (F-11): desabilitar a interface até uso de staff.

## 7. Limitações

- Sem `MicroProfiler`/`Script Profiler`: não há tempo de CPU por script, FPS, GPU ou memória por categoria. Todos os custos "por frame" são inferidos do código.
- O snapshot de runtime veio de um playtest incidental (não autorizado nesta missão como playtest de QA) - serve para contagens de instâncias, não para conclusões de tempo.
- Contagens de conexões por botão do `UINavigation` são extrapoladas dos botões estáticos (39); os painéis criados em runtime (LoadingUI, PrivateServer, Economia) não foram medidos em Edit.
- Custo de render de `UIStroke`/sombras de texto é estimativa sem captura de GPU.
- Não foi medido o tempo de abertura/fechamento dos painéis redesenhados.

## 8. Evidências

- `ReplicatedStorage.UINavigation` - módulo v1.0.0, 337 linhas, 9.433 bytes; `attach` 13× em 10 scripts; `bindSlider` 1× (`ConfiguracoesUI.ConfigLogic`); `markOverlay` 2× (`PrivateServerClient`).
- `StarterPlayer.StarterPlayerScripts.UIController` - 531 linhas; `managedScreens` com 18 telas (linhas 10-29); conexão de `ViewportSize` em 521/526; `UIScale` em 310; `hookButton` em 170-191.
- `StarterPlayer.StarterPlayerScripts.UniversalHoverEffect` - 83 linhas, overlay + 5 conexões por botão.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` - linhas 2652/2683/2693/2699/2707/2827.
- `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` - linha 290; 267/321/373; 297-298.
- `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Stances` - linha 208 (`ReadVoxels`), 199 (`BindToRenderStep`), 201 (`while task.wait(0.2)`).
- `ServerScriptService.RopeDamper` - 130 linhas, único `Heartbeat:Connect` na linha 96.
- Contagens de GUI: StarterGui 103 GuiObjects/10 ScreenGuis (8 habilitadas); HUD ACS 292 GuiObjects/3 ScreenGuis habilitadas + 3 BillboardGuis; snapshot de runtime 4.554 GuiObjects/21 ScreenGuis (19 habilitadas).

## Links

[[Brief da Operacao]] · [[Gargalos]] · [[Análise Geral]] · [[Recomendações]] · [[06 - Redesign por GUI]] · [[05 - Auditoria Multiplataforma]] · [[03 - Arquitetura do Sistema de UI]]
