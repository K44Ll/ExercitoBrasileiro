---
tags: [performance, recomendacoes]
status: analisado
---

# Recomendações

Plano priorizado a partir de [[Gargalos]]. As referências entre parênteses são os itens do documento de gargalos.
Princípio: nenhuma recomendação exige mudar a jogabilidade; todas reduzem custo ou eliminam trabalho duplicado.

## Fase 0 · Correções imediatas de baixo risco (1–3 h)

| # | Ação | Gargalo | Evidência de sucesso |
|---|---|---|---|
| 0.1 | Deixar **uma** versão do `RopeDamper` (a primeira, em português) e trocar a varredura periódica por `DescendantAdded` + varredura única | G-04 | `Heartbeat:Connect` = 1 no script; sem varredura de 39 mil descendentes a cada 5 s |
| 0.2 | Remover os `DoorTag:Clone()`/`BreachTag:Clone()` de `getNearest()` e devolver `nearest` | G-02 | 0 clones/frame; menu de porta volta a funcionar |
| 0.3 | Corrigir `Human(Hit)` → `Hit:FindFirstChildOfClass("Humanoid")` (ou `Players:GetPlayerFromCharacter`) e remover `Sis.Visible` | G-02 | 0 erros no Output ao abrir o menu de interação |
| 0.4 | `UserInputService.MouseIconEnabled = false` uma única vez no `CursorHandler` | G-10 | 1 escrita por sessão em vez de 60/s |
| 0.5 | Animar bandeiras por uma única thread (ou cliente/sprite) em vez de 16 `while true` | G-09 | 16 threads → 1 |
| 0.6 | Ancorar `Workspace.chao_planalto` e as `Part` estáticas soltas | G-12 | 42 → ~39 partes não ancoradas (só as de parkour propositais) |

## Fase 1 · Drenar os laços por frame (maior ganho por esforço)

### 1.1 ACS_Framework (G-01)
- Criar **um** Tween de FOV por arma/estado e reutilizá-lo; só mudar `ModTable.ZoomValue`/`70` quando o estado de mira mudar (hoje um Tween novo por frame).
- Cachear `SightMark` e `LaserPoint` ao equipar/receber a arma (`ToolEquip`) em variáveis; remover os dois `GetDescendants()` do laço de render.
- `SetPrimaryPartCFrame` → `Model:PivotTo`.
- Reaproveitar `RaycastParams` do bipé/laser.
```lua
-- antes (por frame)
TS:Create(cam, AimTween, {FieldOfView = 70}):Play()
for _, p in pairs(WeaponInHand:GetDescendants()) do ... end

-- depois
local sightMarks = {} -- preenchido em toolEquip()
local fovTween
local function setFov(v)
  if not fovTween or fovTween.PlaybackState == Enum.PlaybackState.Completed then
    fovTween = TS:Create(cam, AimTween, {FieldOfView = v}); fovTween:Play()
  end
end
```

### 1.2 StatusUI.Main (G-02)
- Buscar porta em `Heartbeat` limitado a 10 Hz (ou somente com o menu aberto), via `workspace:Raycast` e um `RaycastParams` persistente.
- Substituir `game.Players:FindFirstChild(nome)` por correspondência direta via `Player.Name` do alvo do mouse.

### 1.3 GPS (G-03)
- Criar blips em `PlayerAdded` e removê-los em `PlayerRemoving`; no frame, só `Position`/`Rotation`/`Visible`.
- Rodar a atualização a 15–20 Hz (`Heartbeat` + acumulador de tempo) em vez de `RenderStepped`.
- Evitar `:Destroy()`/`:Clone()` no laço.

### 1.4 Cursor, Prancheta, Stances (G-10, G-17, G-05)
- Cursor: atualizar em `InputChanged` e fazer o raycast a 10 Hz.
- Prancheta: `RaycastParams` reaproveitado; inserir/remover apenas o card alterado.
- Stances: checar afogamento a 5 Hz ou em `StateChanged` de `Swimming`; nunca `ReadVoxels` por frame.

## Fase 2 · Projéteis e rede

### 2.1 Servidor autoritativo de tiro por raycast único (G-07)
Hoje cada bala é uma `Part` com física, um laço `Heartbeat:Wait()` e uma thread por acerto ignorado.
```lua
-- no servidor, por tiro:
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { workspace.ACS_WorkSpace.Server, workspace.ACS_WorkSpace.Client }
local origin, dir = muzzle.Position, (muzzle.Position - targetPos).Unit * 2000
local hit = workspace:Raycast(origin, dir, params)
-- dano aplicado uma vez; o cliente desenha o traço (pool de beams)
```

### 2.2 Escopo da replicação (G-08)
- Emitir eventos cosméticos (`Atirar`, `SVLaser`, `SVFlash`, `HeadRot`, `ServerBullet`) só para clientes a ≤ 200–300 studs do emissor.
- Laser a 10 Hz (ou só quando algum jogador tem NVG/laser ativo).
- Efeitos puramente cosméticos em `UnreliableRemoteEvent`; dano sempre no servidor.
- `Ignore_Model` local por tiro, sem recursão (G-06).

### 2.3 `Thread` (G-14)
`Thread:Spawn(f)` → `task.spawn(f)`; `Thread:Delay(t,f)` → `task.delay(t,f)`.

## Fase 3 · Mundo e renderização (G-11)

1. **Sombras:** `CastShadow = false` em paredes internas, decoração, vidros opacos pequenos, textos 3D e partes invisíveis; manter só em grandes volumes e personagens.
2. **Colisão:** `Workspace:GetDescendants()` em `execute_luau` de edição (ou um plugin) para marcar decoração como `CanCollide=false` + `CanTouch=false` + grupo de colisão `Decor` (hoje só existe `Default`).
3. **Invisíveis:** auditar as 927 do DataModel (867 no Workspace; 724 ainda colidem) por nome/categoria em vez de apagar em massa — cerca, assento e spawn são funcionais; desligar `CastShadow` das que não precisam projetar sombra (Rodada 2: 640 partes do Workspace ajustadas).
4. **MeshParts:** `RenderFidelity = Performance` nos distantes (589 `Precise` → manter `Precise` só em armas/HUD).
5. **Streaming:** testar `StreamingTargetRadius` 512–640 (hoje 1024) e `StreamingMinRadius` ≥ 128; validar em mobile.
6. **Bases duplicadas:** transformar uma base em template e instanciar as demais (redução de retrabalho de correções; impacto de memória só com streaming/instanciação dinâmica).

## Fase 4 · UI e dívida técnica

- **Unificar os três sistemas de UI** (G-13): manter `UIController` + tema, desligar `MobileGuiAdapter` e `MobileOptimizer` (ou absorver o que eles fazem de útil). Nada de `Destroy()` de `UIAspectRatioConstraint` em runtime.
- **Debounce temporal** no re-estilo por `DescendantAdded`: `task.delay(0.2)` coalescente em vez de `task.defer`.
- **Migrar APIs legadas** (G-18) de forma incremental: `wait`→`task.wait`, `:connect`→`:Connect`, `FindPartOnRayWithIgnoreList`→`Workspace:Raycast`, `tick()`→`os.clock`, `SetPrimaryPartCFrame`→`PivotTo`. Começar pelos 7 laços `RenderStepped` identificados.
- **Hitmarker** (G-15): pool de efeitos e `Debris` em vez de criar/destruir por impacto.
- **Sons** (G-19): consolidar em um módulo de áudio com 46 ids.

## Como medir depois (sem isso as próximas decisões são cegas)

1. Abrir o lugar em playtest e usar **MicroProfiler** (`F9` → MicroProfiler) para comparar antes/depois dos blocos de frame.
2. **Script Profiler** (`F9` → Script Profiler) para ranquear os scripts por tempo de CPU; espera-se ver `ACS_Framework`, `GPS`, `StatusUI.Main` e `Stances` no topo antes das correções.
3. **Developer Stats** (`F9` → Performance/Network): observar FPS, memória do cliente, ping e taxa de envio.
4. **Scene Analysis** (`rbx-scene-analysis`): contagem de partes, materiais e renderização do lugar.
5. Teste controlado: servidor com 1 jogador e com o número máximo esperado de jogadores; antes/depois de cada fase.

## Metas sugeridas (a validar com profiler)

| Métrica | Hoje | Meta |
|---|---|---|
| Laços por frame (código do jogo) | 7 `RenderStepped` + 2 `BindToRenderStep` + 2 `while wait()` | ≤ 2 (1 câmera + 1 HUD consolidado) |
| `TweenService:Create` por frame | dezenas (FOV + bipé) | 0 |
| `GetDescendants()` por frame | 2+ | 0 |
| `Instance.new`/`Clone` por frame | 2 (StatusUI.Main) | 0 |
| `Heartbeat:Connect` em `RopeDamper` | 2 | 1 |
| Partes com `CastShadow` | 23.332 | reduzir decoração |
| Partes invisíveis que colidem | 724 | 0 |
| `FireAllClients` por tiro | 7 eventos | eventos cosméticos só por proximidade |

## Riscos e cuidados

- Mexer em `ACS_Framework` pode quebrar mira/animação: fazer mudanças por partes, com teste manual de arma equipada, mira, reload, bipé e laser.
- Desligar `CanTouch`/`CanCollide` em massa pode quebrar portas, elevadores e sistemas de captura (`Touched`) que ainda existem em ~15 scripts: revisar quem depende de `Touched` antes.
- Streamagem mais agressiva pode afetar scripts que assumem partes distantes presentes: revisar `WaitForChild`/`FindFirstChild` em código de cliente.
- Não alterar o servidor autoritativo de dano sem o agente de segurança: a fronteira entre performance e exploit é delicada.

## Links

[[Análise Geral]] · [[Gargalos]] · [[ACS Framework]]
