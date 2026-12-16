---
tags: [revisao, rodada-final, combate]
status: concluido
---

# Combate - Rui Tavares (Rodada Final)

## Veredito

**Núcleo de combate íntegro, com correções aplicadas.** Nenhuma regressão de terceiros foi encontrada nos meus arquivos (comparação exata de conteúdo contra os snapshots: só `ACS_Server`, `Modules.Spring` e `Modules.Thread` mudaram, todos por outros donos). O `ACS_Server` foi endurecido pela Carla (linha de visão, alcance, token bucket, clamp de dano, portas) e eu apliquei os patches restantes seguros, incluindo K-07, N-04 e N-06. Todos os 45 scripts da área compilam (`loadstring`, 0 falhas). Restam itens de gravidade Média/Baixa e pendências que só um playtest resolve.

## Findings remanescentes

| ID | Gravidade | Título | Status | Evidência |
|----|-----------|--------|--------|-----------|
| RF-01 | Média | Zona de acerto (cabeça/torso/membro) ainda vem do cliente | Aberto | `Damage` valida `zone ∈ {1,2,3}` mas aceita a zona enviada; um cliente pode declarar headshot acertando o pé (150 vs 35 de dano). Fechar exige raycast server-side com a parte atingida. |
| RF-02 | Média | `Refil` ainda expulsa o ack de munição legítimo | Aberto (decisão) | `Evt.Refil.OnServerEvent` → `SendWebhook` (kick) quando `Args[1]` é `*Value`. O `ACS_Framework` (L2831+) ainda responde com `Evt.Refil:FireServer(Stored, NewStored)`; nenhum script dispara o `OnClientEvent` hoje, então está dormente - mas é armadilha. |
| RF-03 | Média | `Surrender` aceita vítima arbitrária | Aberto | `Evt.Surrender.OnServerEvent` limpa o atributo `Surrender` de qualquer jogador passado como `Victim`, sem distância/estado. |
| RF-04 | Média | Relay `HitEffect` ainda repassa `HitPart`/`Settings` do cliente | Mitigado | O servidor segue repassando; o cliente agora valida tipos, exige `HitPart` no workspace e força `Settings = {CanBreachDoor = false}` (o `Hitmarker` do Davi ainda destrói vidro localmente). Fechar no servidor exige validar o HitPart contra o tiro. |
| RF-05 | Alta | Webhook Discord com segredo hard-coded | Aberto (dono) | `ACS_Server` L35 + `Webhook.formatUrl` → proxy `hooks.hyra.io`. Token deve ser revogado e movido para secret. |
| RF-06 | Baixa | `AcessId` entrega o token ao próprio cliente | Aberto | `AccessID` retorna `ACS_0` para quem envia o próprio `UserId`; o token não autentica nada. |
| RF-07 | Baixa | `Equip` ainda usa CFrames de `Anim` do cliente | Mitigado | Tipos agora validados (`typeof(Anim.SV_RightArmPos) == "CFrame"`, etc.); os valores em si continuam do cliente (self-only). |
| RF-08 | Baixa | Filtro `nan/inf` do `ServerBullet` é baseado em string | Aberto | `VectorFilters` compara `tostring(Origin)`; tabelas/strings arbitrárias passam e podem quebrar os clientes que recebem. |
| RF-09 | Média | Munição não é validada no servidor | Patch documentado, não aplicado | O servidor não tem estado de munição nem evento de recarga (`Reload` é 100% cliente). Validar sem sincronizar recarga bloquearia tiro legítimo após o primeiro carregador - não é seguro sem playtest. Cadência já foi aplicada (abaixo). |
| RF-10 | Média | `StoredAmmo = math.huge` e calibre `5.56x45mm` no AK | Aberto (dono) | `ReplicatedStorage.Armas.golden AK-47.ACS_Settings` L16/L18/L84 (`Armas` é somente documentação nesta rodada). |
| RF-11 | Baixa | Ragdoll duplica constraint na cabeça (R6) e ignora `EnableRagdoll` | Aberto (Davi) | `Modules.Ragdoll` L102-124. |
| RF-12 | Média | Modernização de APIs legadas | Backlog | Ainda restam `wait/delay/spawn`, `Ray`+`FindPartOnRayWithIgnoreList`, `SetPrimaryPartCFrame` (ver Rodada 2). |
| RF-13 | Média | Portas do ACS inoperantes | Aberto (conteúdo) | `ACS_WorkSpace.Doors` não existe; nenhuma instância com `Locked`/`RequiresKey`/`HingeConstraint` no Workspace. HUD e interação agora têm guarda e não erram. |
| RF-14 | Info | `hasLineOfSight` pode gerar falso negativo | Observação | Raycast da cabeça do atirador ao HRP da vítima: cobertura parcial, veículo ou vítima deitada em rampa podem bloquear um tiro legítimo. |
| RF-15 | Info | Heurística "kill all" passou a funcionar | Observação | Com `getLog(SKP_0)` corrigido, 5 vítimas distintas em <1 s acionam webhook + kick; multi-kill legítimo é improvável, mas precisa playtest. |
| RF-16 | Info | `CombatLog` agora tem janela deslizante | Observação | `Push` mantém as 50 entradas mais recentes em vez de zerar o log (o código antigo fazia `CombatLog = {}` e desconectava o módulo). |
| RF-17 | Info | Módulo `CombatLog` define `Push`/`Clear` sem `self` | Observação | Chamar `CombatLog:Push(x)` (dois-pontos) descartaria o argumento; o correto é `CombatLog.Push(x)` (ponto), como aplicado. |

## O que corrigi nesta rodada

| Item | Mudança | Evidência |
|---|---|---|
| K-07 | `UpdateLog` usa `CombatLog.Push(String)`; removido o bloco que fazia `warn(tabela)` e `CombatLog = {}` (rebind que desconectava o módulo) | `ACS_Server.UpdateLog` (Died/Killed) |
| P-04 / C-08 | `getLog(SKP_0)` em vez de `getLog(LogDamage[SKP_0])`; `PlayerRemoving` limpa `LogDamage`, `damageBuckets`, `relayBuckets`, `LastShot` e `CD_WEBHOOK` | `ACS_Server.Damage`; handler `Players.PlayerRemoving` |
| P-05 / C-09 | Checagem de ban temporário aceita `Player`, nome ou UserId (`v == player or v == player.Name or v == player.UserId`) | `Players.PlayerAdded` |
| P-03 / C-05 | `CalculateDMG` compara `Team` diretamente (sem `Faction`/`Neutral`); aliado só recebe dano com `TeamKill`, multiplicado por `TeamDmgMult` | `ACS_Server.CalculateDMG` |
| P-08 / C-12 | Removida a função morta `Equip()` que continha o kick "lol random" (nunca era chamada) | `Evt.Equip.OnServerEvent` |
| P-15 / C-35 | `Equip` valida `Settings`/`Anim` (tabelas) e os CFrames usados (`SV_RightArmPos`, `SV_LeftArmPos`, `SV_GunPos`) | `Evt.Equip.OnServerEvent` |
| P-07 / C-11 | `Stance` com rate limit (`TextSafety.CheckRateLimit`, 20/s) e `:Connect`; `Drag` exige `Torso` de autor e vítima, protege o desancoramento e reseta `Dragging` ao terminar | `Evt.Stance`, `Evt.Drag` |
| N-04 | Token bucket `allowRelay` por jogador/relay: Atirar 20/s, GunStance 15/s, ServerBullet 15/s, HitEffect 25/s, SVLaser 10/s, SVFlash 5/s, HeadRot 5/s, Whizz 20/s, Suppression 20/s (bursts generosos, acima da cadência real do AK de 13,3/s) | `allowRelay` + handlers `Evt.*` |
| N-06 | `Evt.Breach.OnServerInvoke` não expulsa mais; retorna nil (sem lógica de breach no servidor) | `Evt.Breach.OnServerInvoke` |
| Cadência | `LastShot` por jogador com `ShootRate` do módulo da arma (`serverData.ShootRate`): intervalo mínimo `60/ShootRate * 0.85` | `ACS_Server.Damage` (após `allowDamageSpike`) |
| Portas | Já corrigido na Rodada 2: `Main.getNearest` percorre `ACS_Workspace.Doors` com guarda e `ACS_EventHandler.getNearest` retorna nil sem `Doors` | `StatusUI.Main.getNearest`, `ACS_EventHandler.getNearest` |

### Research pedido pela Carla: cadência e munição

- **Cadência:** sim, o servidor já recebe `ShootRate` no módulo `ACS_Settings` da Tool (`serverData.ShootRate`: FAL 525, AK 800). Aplicado (acima), com tolerância de 15% para o arredondamento de frame do `wait` do cliente.
- **Munição:** não. O servidor não tem contador de munição nem é avisado de recarga (`Reload` não tem remote). Validar no servidor exigiria um contrato novo (recarga autorizada, sincronização de munição) - **não aplicado** por não ser seguro sem playtest.

## Verificação

- **Compilação Luau (evidência objetiva):** `loadstring(script.Source)` via `execute_luau` (consulta pura) em todos os 45 scripts da área -> **45 compilados, 0 falhas**; rechecagem final dos 28 scripts relevantes após as últimas edições -> **28 compilados, 0 falhas**.
- **Regressões de terceiros nos meus arquivos:** comparação de comprimento/conteúdo entre o Studio atual e os snapshots de `game-source/` -> somente `ServerScriptService.ACS_Server` (+ Carla), `Modules.Spring` (+1 caractere), `Modules.Thread` (shim `task.*`) e `AttModules.Base` (+1 caractere de espaçamento) diferem - os três últimos do Davi, sem impacto funcional. `Thread` mantém a API pública (`Wait/Spawn/Delay`) sobre `task.wait/spawn/delay`, comportamento equivalente.
- **Revisão do ACS_Server atual:** li o arquivo inteiro (1148 linhas após as correções). Os patches da Carla (linha de visão, alcance 1500/15, clamp `MAX_DAMAGE_MOD = 1.25`, token bucket, validação de vítima, auto-dano separado, hardening de portas) foram conferidos e não quebram o fluxo legítimo por leitura: `Equip` ainda monta `S<arma>`/`AnimBase`, `Damage` ainda aplica via `CalculateDMG`, `Atirar`/HUD seguem ligados.
- **Playtest:** havia um playtest de terceiros em andamento no Studio durante a varredura. Eu **não interagi** com ele; apenas li o output pelo `get_console_output` (read-only): `ACS 2.0.1 - R6` carregado, sem erros do ACS nessa janela. Isso prova boot íntegro, não combate.
- **Limite:** nenhuma ferramenta de execução foi usada para validar combate (sem playtest, por regra); a validação de comportamento fica pendente do dono.

## Pendências que exigem playtest

1. `hasLineOfSight` pode bloquear tiros legítimos em cobertura parcial, veículos ou alvo deitado (falso negativo).
2. Valores dos rate limits dos relays e do token bucket vs. fogo sustentado real (AK 800 RPM).
3. Cadência por tiro bloqueia múltiplas balas no mesmo disparo (armas futuras com `Bullets > 1`).
4. Heurística "kill all" (agora funcional) pode dar falso positivo em multi-kill?
5. Afogamento: se a morte aplicada no cliente (`Humanoid.Health = 0` em `StatusUI.Stances`) realmente reflete no servidor.
6. Serialização de `AnimData` (contém funções) no `Evt.GunStance:FireServer` - comportamento não verificado.
7. `StoredAmmo = math.huge` no AK: o HUD mostra "inf"? O refil gera `nan`?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[Combate]]
