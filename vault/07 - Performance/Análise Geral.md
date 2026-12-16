---
tags: [performance, analise]
status: analisado
---

# Análise Geral de Performance

## Identificação

- **Objetivo:** mapear o custo de execução do jogo "Exército Brasileiro [EB]" — trabalho por frame, laços contínuos, conexões de eventos, geração de instâncias, replicação de rede, carga do mundo (partes/materiais/sombras), scripts carregados por serviço e configurações de renderização/física que afetam desempenho.
- **Área:** transversal (percorre ACS, HUDs, UI, bases, pacotes e scripts legados).
- **Ambiente analisado:** Roblox Studio em modo **Edit**; `studio_id` = `f4086611-5482-4136-b54c-4a6a44edff81`; placeId `121821352024962`; universeId `10150560129`. O Studio informou **602 MB de memória do servidor** no momento da conexão.
- **Natureza da análise:** 100% estática (leitura de código e do DataModel). **Não houve playtest**, portanto não há MicroProfiler, Script Profiler, FPS ou memória por categoria medidos. Tudo o que depende de execução em tempo real está marcado como **inferido** ou **Desconhecido**.

## Método

1. Varredura de padrões de risco no `Source` de todos os 307 scripts do DataModel com `execute_luau` (equivalente ao `script_grep`, mas sem o limite de 50 resultados): `while true`, `while wait`, `RunService`, `Heartbeat`, `RenderStepped`, `Stepped`, `BindToRenderStep`, `task.spawn/defer/delay`, `coroutine`, `GetDescendants`, `GetChildren`, `TweenService`, `wait(`, `spawn(`, `delay(`, `WaitForChild`, `Clone()`, `Destroy()`, `Instance.new`, `:Connect(`.
2. Leitura dirigida dos scripts pesados e/ou em laço, com recorte de trechos por linha quando o arquivo é grande: `ACS_Framework` (2.846 linhas), `ACS_Server`, `ACS_EventHandler`, `PranchetaManager`, `PrivateServerClient`, `UIController`, `StatusUI.Main`, `AntiCheatClient`, `LoadingUI`, `MobileGuiAdapter`, `MobileOptimizer`, `HD Admin.Core.Loader`, `RopeDamper`, `AnimatedFlag.Animate`, `GPS`, `CursorHandler`, `Stances`, `FomeSede`, `Thread`, `Spring`, `Hitmarker`, `CoreTextureSystem`.
3. Consultas agregadas no DataModel (somente leitura): descendentes por serviço, classes, partes ancoradas/não ancoradas, `CanCollide`/`CanQuery`/`CanTouch`/`CastShadow`, materiais, `RenderFidelity`, sons, GUIs, grupos de colisão, `StreamingEnabled` e propriedades de `Lighting`.
4. Classificação: **confirmado** = lido no código ou medido no DataModel; **inferido** = estimativa de impacto a partir do código; **Desconhecido** = exige execução/profiler.

## Panorama do DataModel

Total medido: **44.314 descendentes** (44.318 na remedição da Rodada 1).

| Serviço / contêiner | Descendentes | Observação |
|---|---:|---|
| `Workspace` | 39.115 | 88% do DataModel — mundo, bases, veículos de UI, HD Admin, TopbarPlus |
| `ReplicatedStorage` | 1.337 | `ACS_Engine` 684 · `Character` 465 · `Packages` 85 · `Gd` 53 · `Eventos` 22 |
| `Stats` | 1.192 | **somente Studio** (`StatsItem` × 1.108) |
| `PluginGuiService` | 698 | **somente Studio** (plugins Rojo/ThreeDText/etc.) |
| `StylingService` | 570 | 529 `StyleRule` — origem não determinada |
| `DebuggerManager` | 307 | **somente Studio** |
| `StarterGui` | 254 | 19 scripts |
| `MemStorageService` | 234 | **somente Studio** |
| `CoreGui` | 207 | **somente Studio/editor** |
| `ServerStorage` | 108 | 1 script |
| `StarterPlayer` | 58 | 20 scripts + 1 módulo |
| `ServerScriptService` | 34 | 26 scripts + 6 módulos |
| `VisualizationModeService` | 34 | **somente Studio** |
| `Teams` | 8 | |
| `TextChatService` | 8 | |
| `StarterPack` | 4 | 2 scripts |
| `Lighting` | 3 | Atmosphere, SunRays, ColorCorrection |

> **Nota:** somando os serviços que só existem no editor (`PluginGuiService` 698 + `Stats` 1.192 + `StylingService` 570 + `DebuggerManager` 307 + `MemStorageService` 234 + `CoreGui` 207 + `VisualizationModeService` 34 + `ControllerService` 1 + `ScriptEditorService` 1 = **3.244**), o DataModel "de jogo" fica em torno de **41.070 instâncias** (*inferido*). O número de 44.314 do inventário inclui o editor.

### Classes mais frequentes no Workspace (39.115)

| Classe | Qtd |
|---|---:|
| `Part` | 22.684 |
| `BlockMesh` | 6.640 |
| `SpecialMesh` | 2.336 |
| `Weld` | 1.491 |
| `Model` | 1.400 |
| `Decal` | 845 |
| `MeshPart` | 740 |
| `WeldConstraint` | 690 |
| `CylinderMesh` | 450 |
| `UnionOperation` | 161 |
| `Seat` | 127 |
| `RopeConstraint` | 107 |
| `Sound` | 298 |
| `ProximityPrompt` | 42 |

### Distribuição do mundo por área

| Área | Descendentes | BaseParts | Scripts |
|---|---:|---:|---:|
| `LADO DE FORA` | 7.152 | 6.253 | 3 |
| `Build-EB` | 5.010 | 2.631 | 18 |
| `Base-CIE` | 4.911 | 2.553 | 14 |
| `Base-PE` | 4.891 | 2.540 | 13 |
| `Base-BAC` | 4.891 | 2.540 | 13 |
| `Base-FE` | 4.890 | 2.539 | 13 |
| `TAF-REC` | 2.993 | 918 | 0 |
| `Spawn_Presidente` | 1.956 | 1.936 | 0 |
| `PRISAO` | 476 | 416 | 0 |
| `Refeitório` | 369 | 273 | 2 |
| Restante (Parkour, Torre, Scanner, HD Admin, TopbarPlus, ACS_WorkSpace, partes soltas…) | ~3.500 | ~1.200 | ~82 |

As cinco bases principais (`Build-EB`, `Base-CIE`, `Base-PE`, `Base-BAC`, `Base-FE`) somam **~24.600 descendentes / ~12.800 partes** com a mesma planta duplicada cinco vezes (contagens quase idênticas: 2.539–2.553 partes nas quatro bases).

### Scripts

- **307 instâncias de script**, **46.385 linhas**, **1.353.274 caracteres** de Luau (46.450 linhas e 1.356.499 caracteres na remedição da Rodada 1).
- Por serviço: `ReplicatedStorage` 117 (70 são pacotes em `Packages`), `Workspace` 115 (bases, HD Admin, TopbarPlus, módulos de arma), `ServerScriptService` 32, `StarterPlayer` 21, `StarterGui` 19, `StarterPack` 2, `ServerStorage` 1.
- Maiores: `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` (2.846), `ReplicatedStorage.Packages._Index.evaera_promise@4.0.0.promise` (2.069), `ServerScriptService.ACS_Server` (1.015), `StarterGui.Prancheta.PranchetaManager` (785), `StarterPlayer.StarterPlayerScripts.PrivateServerClient` (764), `StarterPlayer.StarterPlayerScripts.UIController` (525), `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` (506), `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` (502).

## Onde o trabalho por frame acontece

Laços contínuos confirmados no código do jogo (excluindo pacotes e arquivos `.spec`):

```mermaid
flowchart TD
  subgraph Por frame (RenderStepped / BindToRenderStep)
    A[ACS_Framework<br/>viewmodel, sway, FOV, GetDescendants]
    B[StatusUI.Main<br/>getNearest + 2 clones/frame]
    C[GPShud.GPS<br/>radar de jogadores]
    D[CustomCursorGUI.CursorHandler<br/>mouse.Target + MouseIconEnabled]
    E[PranchetaManager<br/>raycast quando ativo]
    F[Armario UI.LocalScript]
    G[Gd.Segurar.Segurar]
    H[StatusUI.Stances<br/>ReadVoxels de terreno]
  end
  subgraph Heartbeat / laços
    I[RopeDamper x2 versões<br/>+ 2 varreduras do Workspace/5s]
    J[AnimatedFlag.Animate x13<br/>while true + 16 waits]
    K[ACS bullet loops<br/>Heartbeat:Wait por bala]
    L[AntiCheatClient 3s]
    M[Stances/FomeSede while wait]
  end
```

| Script | Tipo de laço | O que faz a cada iteração |
|---|---|---|
| `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` | `RenderStepped` | sway/recoil/câmera, `TweenService:Create` no FOV **todo frame**, `WeaponInHand:GetDescendants()` **todo frame**, `SetPrimaryPartCFrame` todo frame |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` | `RenderStepped` | chama `getNearest()`, que clona `DoorTag` e `BreachTag` **todo frame**, faz raycast e varre `mouse.Target` |
| `ReplicatedStorage.ACS_Engine.HUD.GPShud.GPS` | `RenderStepped` (`:connect` legado) | percorre todos os jogadores, clona/derruba blips, percorre filhos do radar — **inerte hoje**: `EnableGPS` não existe no `GameRules.Config`, então o GPShud nunca é clonado (o path do Config e o `RANGE` já foram corrigidos pelo Rui na Rodada 2; ver G-03) |
| `StarterGui.CustomCursorGUI.CursorHandler` | `RenderStepped` | `mouse.Target` (raycast) e `MouseIconEnabled = false` todo frame |
| `StarterGui.Prancheta.PranchetaManager` | `RenderStepped` | quando a prancheta está ativa: `RaycastParams.new()` + raycast por frame |
| `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Stances` | `while wait()` + `BindToRenderStep` | `Terrain:ReadVoxels` em região todo frame (afogamento) + shake de câmera |
| `ServerScriptService.RopeDamper` | 2× `Heartbeat` + 2× `while true` | duas versões do mesmo sistema no mesmo script; varredura completa do Workspace a cada 5 s |
| `Workspace.*.Flag.AnimatedFlag.Animate` (13 cópias) | `while true` | 13 × `wait(0.05)` alternando transparência das mesh parts |
| `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` / `ACS_Framework` | `while Bullet do Heartbeat:Wait()` | raycast passo a passo por bala, com recursão e `Ignore_Model` crescente |

## Carga de instâncias e conexões (contagem estática no código)

| Métrica | Total | Scripts |
|---|---:|---:|
| `:Connect(` | 691 | 158 |
| `:connect(` (legado) | 54 | 10 |
| `wait(` | 418 | 74 |
| `wait()` sem argumento | 64 | 18 |
| `spawn(` (legado) | 51 | 30 |
| `delay(` (legado) | 60 | 25 |
| `task.spawn` | 51 | 30 |
| `task.defer` | 48 | 25 |
| `task.delay` | 35 | 20 |
| `tick()` | 41 | 12 |
| `repeat wait` | 8 | 6 |
| `Instance.new` | 742 | 104 |
| `Destroy()` | 182 | 66 |
| `Clone()` | 72 | 27 |
| `TweenService` | 205 | 55 |
| `GetDescendants` | 36 | 20 |
| `GetChildren` | 91 | 49 |
| `WaitForChild` | 400 | 72 |
| `SetPrimaryPartCFrame` | 10 | 2 |
| `FindPartOnRay*` | 7 | 2 |
| `Ray.new` | 7 | 2 |
| `BindToRenderStep` | 16 | 5 |

Esses números são **caminhos de código**, não conexões simultâneas: o total em execução depende de quantas vezes cada bloco roda (por personagem, por arma equipada, por tiro etc.).

## Replicação de rede

- `ACS_Server` faz `FireAllClients` por tiro em `Atirar` (linha 716), `HitEffect` (294), `GunStance` (298), `ServerBullet` (317), `HeadRot` (712), `SVLaser` (764) e `SVFlash` (768). Cada disparo de qualquer jogador gera tráfego para **todos** os clientes.
- `SVLaser` é disparado pelo cliente a cada "meio passo" enquanto a mira laser está ativa e reenviado a todos pelo servidor.
- `KillLogService` e `HeistJoalheriaV2` também usam `FireAllClients`, mas em eventos raros.

## Configuração de renderização e física

| Item | Valor medido | Avaliação |
|---|---|---|
| `Workspace.StreamingEnabled` | **true** | favorável |
| `StreamingTargetRadius` / `MinRadius` | 1024 / 64 | raio-alvo amplo; raio mínimo pequeno |
| `StreamingIntegrityMode` | `PauseOutsideLoadedArea` | adequado |
| `Gravity` / `FallenPartsDestroyHeight` | 196.2 / -500 | padrão |
| Partes com `CanCollide=true` | 22.914 de 23.745 (96,5%) | alto |
| Partes com `CastShadow=true` | 23.332 de 23.745 (98,3%) | alto |
| Partes com `CanQuery` / `CanTouch` | 23.620 / 23.478 | alto |
| Partes invisíveis (`Transparency=1`) | 927 no DataModel / 867 no Workspace (Rodada 1) — no Workspace: 724 ainda colidem, 847 consultáveis, 845 tocáveis, 836 projetam sombra | auditar, não apagar: a maioria das que colidem é funcional (cerca, assento, spawn); o desperdício real é a sombra das invisíveis |
| `MeshPart` no Workspace | 740 — `Precise` 589, `Automatic` 121, `Performance` 30 | maioria em alta fidelidade |
| Materiais | Grass 6.429, Concrete 3.515, Plastic 3.044, SmoothPlastic 2.945, Brick 2.347, Asphalt 1.937, Wood 1.831, Neon 72 | |
| `Lighting.GlobalShadows` | true (ShadowSoftness 0.2) | |
| Luzes (`Light`) no Workspace | 98 (58 `PointLight`) — 39 com `Shadows = true` (33 PointLight, 6 SpotLight) | sombra de luz é cara; limitar |
| Grupos de colisão | só `Default` | sem separação decorativa/sólida |
| Sons | 341 instâncias, **46 SoundIds únicos**, 298 no Workspace, 4 em loop, 0 tocando (Edit) — 235 instâncias são o mesmo id (217 no TAF-REC) | muita duplicação |
| GUIs (`LayerCollector`) | 68 (inclui 17 widgets de plugin do Studio) | |

## Partes não ancoradas (42)

| Local | Qtd |
|---|---:|
| `Workspace.TAF-REC.REC-P1.Part` | 21 |
| `Workspace.Parkour 1.Part` | 11 |
| `Workspace.Parkour 4.Part` | 7 |
| `Workspace.Part` e `Workspace.chao_planalto` | 2 |

Todas com `CanCollide=true` e `Massless=false`; nenhuma está em `Massless`.

## Estado

**Analisado quanto ao que é possível sem executar o jogo.** O quadro estático está completo (métricas do DataModel + leitura dirigida dos scripts críticos). A confirmação de custo real de frame (tempo de CPU por script, GPU, memória) depende de um playtest com MicroProfiler/Script Profiler, que não foi autorizado nesta missão.

## Rastreabilidade

- `Workspace` → total de descendentes → consulta `#workspace:GetDescendants()` = 39.115.
- `ServerScriptService.RopeDamper` → duas versões concatenadas → `Heartbeat:Connect` aparece 2× no mesmo `Source` de 259 linhas.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → laço principal → `Run.RenderStepped:Connect(function(step)` e `TS:Create(cam,AimTween,{FieldOfView = 70}):Play()` dentro dele.
- `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` → `getNearest()` → `Engine.HUD.DoorTag:Clone()` / `Engine.HUD.BreachTag:Clone()` chamados a cada frame.
- `ServerScriptService.ACS_Server` → broadcast de tiro → `Evt.Atirar:FireAllClients(...)`.

## Links

[[Gargalos]] · [[Recomendações]] · [[ACS Framework]]
