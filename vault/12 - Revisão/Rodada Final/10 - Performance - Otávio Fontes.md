---
tags: [revisao, rodada-final, performance]
status: concluido
---

# Performance - Otávio Fontes (Rodada Final · Verificação)

## Resumo

Remedi o DataModel inteiro no estado atual, depois das correções de todos os agentes. **Nenhuma regressão foi introduzida nos scripts que eu corrigi**: o `RopeDamper` continua com uma única implementação (4.706 bytes, hash 504125331) e as 13 bandeiras continuam com a nova lógica (hash 295482645), com 195 invisíveis projetando sombra no Workspace (todas bandeiras). O mapa ficou ~939 instâncias mais leve e perdeu 241 colisores. O único aumento relevante de custo é de **render**: as luzes subiram de 98 para 129 (+31) e as luzes com sombra de 39 para 47 (+8), concentradas em `Workspace.Iluminacao` (28 luzes, 6 com sombra) e `Workspace.PRISAO` (25 luzes, 24 com sombra) — é o item a confirmar com a Íris. Os patches de segurança acrescentaram custo controlado: 1 raycast de linha de visão (até 8 passos) por evento de dano, rate limits baratos nos relays, e um `Heartbeat` amostrado no `ACMovement`; o `ACClientSignals` tem 2 conexões por frame de corpo trivial.

**Veredito: sem findings novos de gravidade Alta. 1 aumento de custo a confirmar (luzes/sombras). Os findings remanescentes são os já documentados que ainda estão abertos.**

## Números antes/depois

### DataModel / Workspace

| Métrica | Rodada 1 | Rodada 2 (pós-correção) | Agora | Δ desde a R2 |
|---|---:|---:|---:|---:|
| Descendentes totais | 44.314 | 44.318 | **43.400** | ≈ -918 |
| Descendentes no Workspace | 39.115 | 39.115 | **38.176** | -939 |
| `BasePart` no Workspace | 23.745 | 23.745 | **23.772** | +27 |
| `CanCollide = true` | 22.914 | 22.914 | **22.673** | **-241** (melhora) |
| `CastShadow = true` | 23.332 | 22.692 | **22.691** | -1 |
| `CanQuery` / `CanTouch` | 23.620 / 23.478 | 23.620 / 23.478 | **23.619 / 23.477** | -1 |
| Invisíveis (`Transparency>=1`) no Workspace | 867 | 867 | **894** | +27 |
| Invisíveis que colidem | 724 | 724 | **496** | **-228** (melhora) |
| Invisíveis com sombra | 836 | **195** | **195** | 0 — só bandeiras |
| Partes não ancoradas (Workspace) | 42 | 42 | **40** | -2 (melhora) |
| `MeshPart` (RenderFidelity) | 740 (589/121/30) | 740 (589/121/30) | **740 (589/121/30)** | 0 — G-11 pendente |
| Sons (Workspace / total, ids) | 298 / 341, 46 | 298 / 341, 46 | **298 / 341, 46** | 0 — P-12 pendente |
| Luzes no Workspace | 98 | 98 | **129** | **+31** ⚠️ |
| Luzes com `Shadows = true` | 39 | 39 | **47** | **+8** ⚠️ |

As 5 bases e o `TAF-REC` caíram respectivamente de 4.890–5.010 e 2.993 para 4.827–4.950 e **2.342** (limpeza de ~939 instâncias, sobretudo `TAF-REC` -651, bases -63 cada, `Build-EB` -60, `Cerca-Rec` -36), com novos folders organizacionais (`Mapa-Legado`, `Mapa-Limites`, `Mapa-Pisos`, `Mapa-Ruas`).

### Scripts e laços

| Métrica | Rodada 1 | Agora | Δ / leitura |
|---|---:|---:|---|
| Scripts (`LuaSourceContainer`) | 307 | **319** (medido; varia com edições concorrentes) | +12 |
| Linhas / caracteres | 46.450 / 1.356.499 | **53.375 / 1.570.834** | +6.925 linhas |
| `RenderStepped` (ocorrências) | 24 | **24** | 0 |
| `BindToRenderStep` | 16 | **16** | 0 |
| `Heartbeat` (texto bruto) | 43 | **40** | -3 |
| `while true` | 24 | **23** | -1 |
| `while wait` | 2 | **0** | **-2** (Stances usa `task.wait(0.2)`; FomeSede inalterado) |
| `:Connect(` / `:connect(` | 691 / 54 | **717 / 45** | +26 / -9 |
| `wait(` | 418 | **433** | +15 |
| `task.spawn` / `spawn(` / `delay(` | 51 / 51 / 60 | **55 / 57 / 63** | +4 / +6 / +3 |
| `Instance.new` / `Clone()` / `Destroy()` | 742 / 79 / 182 | **743 / 78 / 178** | +1 / -1 / -4 |
| `GetDescendants()` | 36 | **34** | -2 |
| `TweenService` | 205 | **204** | -1 |
| `FireAllClients` | 14 | **14** | 0 |

O +6.925 de linhas vem quase todo do novo AntiCheat: **14 scripts no servidor (6.949 linhas)** + `StarterPlayer.StarterPlayerScripts.ACClientSignals` (976 linhas).

### RopeDamper e bandeiras (re-medição)

| Item | Rodada 2 | Agora | Evidência |
|---|---|---|---|
| `RopeDamper` | 4.706 bytes, hash 504125331, 130 linhas | **idêntico** | 1 `Heartbeat:Connect` (linha 96), 1 `DescendantAdded` (72), 1 `while true` (89). A varredura bruta acusa `Heartbeat=2` porque conta também o comentário da linha 95 — não é regressão |
| Parts amortecidas | 39 | **39** | `RopeConstraint` = 107; 39 `BasePart` não ancoradas nas pontas |
| Bandeiras com hash novo | 13 | **13 de 13** | hash 295482645 |
| Escritas das bandeiras | ≈544/s | **≈544/s** | 2 escritas/passo × 20 passos/s × 13 |

## Custo dos patches de segurança

| Patch | Custo adicionado | Avaliação |
|---|---|---|
| `Damage` (ACS_Server 280–410): validação de tipos, distância, `hasLineOfSight`, `allowDamageSpike`, cadência, `require` do ACS_Settings | 1 `RaycastParams.new()` + tabela de ignore + **até 8 raycasts** por evento de dano (137–173); `coroutine.create` e `Random.new()` por dano; `pcall(require)` (módulo já cacheado) | **Aceitável** em uso normal: o número de danos é limitado pela cadência de tiro. Observação: o LOS roda **antes** da checagem de cadência (382 antes de 387) — mover a cadência para antes reduz o custo de invocações repetidas do remote |
| Rate limits nos relays (`allowRelay` em HitEffect/GunStance/ServerBullet) | Algumas comparações numéricas por evento | **Aceitável (trivial)** |
| `ACMovement` (servidor, 941 linhas) | **1 `Heartbeat`** (775) que percorre os jogadores e amostra a `sampleHz`, com raycasts limitados a 2 Hz e `pcall` por amostra | **Aceitável**: trabalho por frame proporcional a jogadores e limitado por throttle |
| `ACClientSignals` (cliente, 976 linhas) | `RenderStepped` (904) só acumula dt/contagem para FPS; `Heartbeat` (915) acumula dt e faz `os.clock()` por frame, amostrando movimento a 2 Hz; loop de 1 s para checagens a 2–10 s | **Aceitável**: nenhum trabalho pesado por frame |
| `AntiCheatReport`/remotes | 22 eventos no folder `Eventos` (mesma contagem da Rodada 1), 22 em `ACS_Engine.Events` | Sem aumento de contrato de rede visível |

## Regressões procuradas

- **Novos laços por frame:** nenhum laço por frame novo de custo relevante. O único `Heartbeat` novo em código do jogo é o do `ACMovement` (throttled, acima). `RenderStepped` e `BindToRenderStep` ficaram iguais (24/16).
- **Conexões:** `:Connect(` +26, explicado pelos scripts novos do AntiCheat; `:connect(` caiu 9 com a migração de APIs legadas.
- **Clones/instâncias:** estáveis (`Clone()` 79→78, `Instance.new` 742→743, `Destroy()` 182→178).
- **Tabelas/estado acumulado:** `Ignore_Model` agora é aparado ao fim de cada `CastRay` (`IgnoreCount`, ACS_Framework 1472–1474 e ACS_EventHandler 339–341); `Thread` virou shim sobre `task.*` (fim do `BindableEvent` por chamada).
- **Render (regressão a confirmar):** luzes +31 e sombras +8. Distribuição atual: `Iluminacao` 28 (6 sombras), `LADO DE FORA` 16 (14), `PRISAO` 25 (24), `Spawn_Presidente` 19 (0), bases 36 (1), demais 5 (0). O folder `Workspace.Iluminacao` cresceu de 4 para 61 descendentes desde a Rodada 1; recomendo à Íris confirmar se as 47 luzes com sombra são intencionais em mobile.
- **Mundo:** os números melhoraram (`CanCollide` -241, não ancoradas -2, invisíveis colidindo -228, descendentes -939).
- **Nenhuma parte invisível fora das bandeiras projeta sombra no Workspace** (0), confirmando que a correção P-11 se manteve.

## Findings remanescentes

| ID | Gravidade | Status agora | Evidência atual |
|---|---|---|---|
| P-01 | Alta | **Parcial** (Rui já corrigiu FOV e `SightMarks`) | Ainda: `WeaponInHand:SetPrimaryPartCFrame` por frame (2707), `GetDescendants()` no laser (2827), 3 `TS:Create` do bipé por frame (2683/2693/2699) |
| P-02 | Alta | **Parcial** (clones, `return nearest`, `Human`, `Sis` corrigidos) | Ainda: busca de portas a cada frame no `RenderStepped` (365–367), 5 pares `Ray.new`/`FindPartOnRayWithIgnoreList` (323, 341, 372, 446, 498), `mouse.Target` por frame |
| P-03 | Alta | **Parcial** (Rui: 5 Hz via `task.wait(0.2)`, `Camera.CFrame`) | Ainda: dano de afogamento setado no cliente (`Humanoid.Health = 0`) e variável morta `Nadando` |
| P-05 | Alta | **Aberto** | `FireAllClients` = 14 (7 no ACS_Server); cada cliente ainda cria Part física + `BodyForce` + Trail + `CastRay` por bala alheia (`ACS_EventHandler` 345–428) |
| P-06 | Alta | **Parcial** (crescimento aparado) | Recursão do `CastRay` permanece (ACS_Framework 3 blocos, ACS_EventHandler 3 chamadas) |
| P-07 | Média | **Aberto** | `BindToRenderStep("Camera Update", 200, ...)` duplicado em ACS_Framework 2093 e Stances 199 |
| P-08 | Média | **Documentado, sem edição** | `portaconfig` com `Heartbeat` por abertura; `Workspace.LADO DE FORA.Joalheria.Porta` é `Model` → `porta.Touched` aborta o registro |
| P-12 | Média | **Aberto** | 341 sons / 46 ids / 235 cópias do mesmo id (217 no `TAF-REC`) |
| P-15 | Baixa | **Aberto** | `Segurar` com `RenderStepped` perpétuo |
| P-16 | Baixa | **Aberto** | `Armario` girando viewport após fechar |
| P-17 | Baixa | **Aberto** | Sirene da Base-CIE em `while true` |
| P-18 | Baixa | **Aberto** | `CoreTextureSystem` de 465 linhas embutido na golden AK-47 |
| P-14 | Média | **Resolvido** (Davi) | `Thread` agora é shim de `task.wait/task.spawn/task.delay` |
| P-04/P-11/P-13 | Alta/Média/Média | **Resolvidos e verificados** | hashes acima |

## Verificação

Todas as medições foram feitas por consultas somente-leitura no Studio de Edição (`f4086611-5482-4136-b54c-4a6a44edff81`) e comparadas com as medições das rodadas anteriores. Nada foi editado nesta rodada. Sem playtest, os custos em FPS/GPU continuam **inferidos**: os números acima são contagens de instâncias, laços e propriedades, não tempo de frame.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Análise Geral]] · [[Gargalos]] · [[Recomendações]] · [[10 - Performance - Otávio Fontes]]
