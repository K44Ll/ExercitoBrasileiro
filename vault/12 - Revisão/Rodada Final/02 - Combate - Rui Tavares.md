---
tags: [revisao, rodada-final, combate, fechamento]
status: concluido
---

# Combate - Rui Tavares (Rodada Final - Fechamento)

## Veredito

**Área fechada: 17 findings revalidados no estado atual, 0 sem classificação.**
O `ACS_Server` mudou desde a última passada (integração do AntiCheat com `bindRemote`/`ACRuntime`, handlers nomeados e o segredo do webhook movido para `ServerSecrets`), e todas as minhas correções anteriores continuam presentes. No fechamento corrigi o último item seguro (validação de `ServerBullet`). O arquivo final compila via `loadstring` e o snapshot foi atualizado (`game-source/ServerScriptService/ACS_Server.lua`, 1192 linhas).

## Estado atual revalidado

- **Mudanças de terceiros no `ACS_Server` desde a rodada anterior:** os handlers foram extraídos para funções nomeadas (`handleHitEffect`, `handleServerBullet`, `handleStance`, `handleEquip`, `handleWhizz`, `handleSuppression`, `handleRefil`, `handleSVLaser`, `handleSVFlash`, `handleDoorEvent`) e registrados por `bindRemote(...)`; `ACRuntime` (AntiCheat) pode assumir as conexões; `WebhookModule.new(ServerSecrets.WebhookUrl)` substituiu a URL hard-coded.
- **Minhas correções preservadas no estado atual:** guarda do `Refil` em `SendWebhook`, `Surrender` apenas do próprio jogador, validação do `HitEffect` (incluindo NaN/inf), `getLog(SKP_0)`, limpeza em `PlayerRemoving`, cadência por `ShootRate`, `CombatLog.Push`, rate limits dos relays, `Breach` sem kick.
- **Dependência crítica conferida (leitura):** `ACRuntime.bindEvent` (`ServerScriptService.AntiCheat.src.ACRuntime`, L110-145) garante fallback `remote.OnServerEvent:Connect(handler)` quando o guard falha - a integração não deixa o combate sem handler. Observação: `awaitRegistration` pode esperar até 5 s por chave se o AntiCheat não registrar a chave; não verificado em runtime.
- **`ACS_Framework` e `ACS_EventHandler`:** conteúdo inalterado desde meus snapshots (comparação de comprimento exata - 85996 e 19215 caracteres).

## Tabela final de findings

| ID | Gravidade | Título | Classificação final | Evidência / justificativa |
|----|-----------|--------|---------------------|---------------------------|
| RF-01 | Média | Zona de acerto vem do cliente | **RISCO ACEITO** | Servidor já valida token, Tool, vítima, settings do módulo, alcance (1500), linha de visão, cadência, rate e teto de dano; a zona (1/2/3) ainda vem do cliente. Fechar exige raycast server-side com a parte atingida - redesign documentado em [[Combate]]/[[ACS - Servidor]]. |
| RF-02 | Média | `Refil` expulsava o ack legítimo | **CORRIGIDO** | `SendWebhook` retorna antes de `Player:Kick` para `REFIL_REMOTE`; nenhuma chamada do remote expulsa mais (o handler antigo é inerte). |
| RF-03 | Média | `Surrender` aceitava vítima arbitrária | **CORRIGIDO** | `if Victim ~= nil and Victim ~= Player then return end` - só a própria rendição é alternada; "Liberar" em outro jogador não tem efeito. |
| RF-04 | Média | Relay `HitEffect` repassava dados do cliente | **CORRIGIDO** | `handleHitEffect` valida `Position`/`Normal` (Vector3, sem NaN/inf), `HitPart` (BasePart no workspace), `Material` (EnumItem) e distância ≤ `MAX_GUN_RANGE`; retransmite `{CanBreachDoor = false}` fixo. O `Destroy` de vidro no módulo `Hitmarker` é do Davi (fora da minha edição). |
| RF-05 | Alta | Webhook com segredo hard-coded | **AÇÃO DO DONO** | O hard-code saiu do `ACS_Server` (agora `ServerSecrets.WebhookUrl`, por outro agente), mas o token continua existindo e precisa ser rotacionado/revogado e confirmado pelo dono. |
| RF-06 | Baixa | `AcessId` entrega o token ao próprio cliente | **RISCO ACEITO** | O token não é a defesa primária: o servidor já valida Tool/vítima/settings/alcance/LOS/cadência. Corrigir exige nonce por sessão por jogador - redesign. |
| RF-07 | Baixa | `Equip` usa CFrames de `Anim` do cliente | **RISCO ACEITO** | Tipos agora validados (`SV_RightArmPos`, `SV_LeftArmPos`, `SV_GunPos`); afeta só o próprio personagem (self-only). |
| RF-08 | Baixa | Filtro `nan/inf` do `ServerBullet` era só string | **CORRIGIDO** | `handleServerBullet` agora exige `typeof(Origin/Direction) == "Vector3"` e rejeita NaN/inf antes do filtro de string. |
| RF-09 | Média | Munição não validada no servidor | **RISCO ACEITO** | O servidor não tem estado de munição nem evento de recarga (`Reload` é 100% cliente). Validar sem sincronizar recarga bloquearia tiro legítimo - redesign documentado. Cadência já é validada. |
| RF-10 | Média | `StoredAmmo = math.huge` e calibre `5.56x45mm` no AK | **AÇÃO DO DONO** | `ReplicatedStorage.Armas.golden AK-47.ACS_Settings` L16/L18/L84 - munição infinita é balanceamento (arma VIP/gamepass plausível); riscos: HUD "inf" e `inf - inf = nan` no refil; calibre de AK-47 seria 7.62x39mm. `Armas` não foi editado. |
| RF-11 | Baixa | Ragdoll duplica constraint e ignora `EnableRagdoll` | **AÇÃO DO DONO** | `Modules.Ragdoll` é do Davi; corrigir no módulo dele (fora da minha edição). |
| RF-12 | Média | Modernização de APIs legadas | **RISCO ACEITO** | `wait/delay/spawn`, `Ray`+`FindPartOnRayWithIgnoreList`, `SetPrimaryPartCFrame` seguem funcionais; migração em massa exige playtest para validar timing. Backlog documentado na Rodada 2. |
| RF-13 | Média | Portas do ACS inoperantes | **AÇÃO DO DONO** | `ACS_WorkSpace.Doors` não existe e nenhuma instância compatível existe no Workspace (varredura: 0 `Locked`/`RequiresKey`/`DoorHinge`/`HingeConstraint`/`Knob`/`Destroyed`; único prompt é `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt`, que não usa o HUD do ACS). O código morto dos botões de porta do HUD foi removido; o `DoorEvent` continua usado pela tecla G no `ACS_EventHandler`. Falta conteúdo (portas) por decisão do dono. |
| RF-14 | Info | `hasLineOfSight` pode gerar falso negativo | **RISCO ACEITO** | Cobertura parcial, veículo ou vítima deitada em rampa podem bloquear tiro legítimo; calibrar exige playtest. |
| RF-15 | Info | Heurística "kill all" funcional | **RISCO ACEITO** | 5 vítimas distintas em <1 s acionam webhook + kick; multi-kill legítimo é improvável, mas confirmar em playtest. |
| RF-16 | Info | `CombatLog` com janela deslizante | **CORRIGIDO** | K-07: `Push` mantém as 50 entradas mais recentes (antes o log era zerado por rebind). |
| RF-17 | Info | `CombatLog.Push/Clear` sem `self` | **CORRIGIDO** | Uso correto aplicado com ponto (`CombatLog.Push(x)`); a API do módulo pertence ao Davi. |

## Contagem final

| Classificação | Quantidade | Itens |
|---|---|---|
| **CORRIGIDO** | **6** | RF-02, RF-03, RF-04, RF-08, RF-16, RF-17 |
| **RISCO ACEITO** | **7** | RF-01, RF-06, RF-07, RF-09, RF-12, RF-14, RF-15 |
| **AÇÃO DO DONO** | **4** | RF-05, RF-10, RF-11, RF-13 |
| **ABERTOS SEM CLASSIFICAÇÃO** | **0** | - |

Por gravidade: 1 Alta (RF-05), 8 Média (RF-01,02,03,04,09,10,12,13), 4 Baixa (RF-06,07,08,11), 4 Info (RF-14..17).

## O que corrigi nesta rodada

| Item | Mudança | Evidência |
|---|---|---|
| RF-08 | `handleServerBullet` valida `Origin`/`Direction` como `Vector3` e rejeita NaN/inf antes do filtro string | `ACS_Server.handleServerBullet` |
| Revalidação | Conferi no estado atual cada correção anterior (Refil, Surrender, HitEffect, getLog, PlayerRemoving, cadência, CombatLog.Push, relays) - todas presentes | leitura integral do `ACS_Server` atual |
| Compilação | `loadstring(ACS_Server.Source)` após a edição | `ACS_Server compila: OK` |

Nenhuma correção nova foi possível para RF-01, RF-06, RF-07, RF-09, RF-10, RF-11, RF-12, RF-13 sem tocar em scripts de outros donos ou sem redesign/playtest.

## Sistema de portas da HUD (última pendência - fechado)

**Decisão: remover o código morto dos botões de porta da HUD em `StatusUI.Main`; manter o remote `DoorEvent` e a UI (inacessível).**

Evidência:
- Varredura do DataModel (Workspace/ServerStorage/ReplicatedStorage): **0** instâncias `Locked`, `RequiresKey`, `DoorHinge`, `HingeConstraint`, `Knob` ou `Destroyed` que o HUD espera; nenhum Model "Door" com Hinge. O único `ProximityPrompt` de porta é `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt` (script próprio do portão, não usa o HUD do ACS).
- `DoorEvent` **não foi removido**: é usado por `ACS_EventHandler` (interação G com portas que exigem chave) e registrado pelo AntiCheat (`ACRemoteRegistry`/`ACRuntime`).
- Antes (grep): 27 referências `InteractionMenu.Porta` no `Main`, além de `getNearest`, `PortaAtivo`, `InteractDoor` e o bloco de porta do `RenderStepped` (~52 linhas).
- Depois (grep no snapshot final): **0** referências a `PortaAtivo|DoorEvent|getNearest|Porta.|OpenDoor` no `Main`.
- `loadstring(Main.Source)` -> **Main compila: OK**.
- A UI `InteractionMenu.Porta` (Visible=false) e o botão mobile `OpenDoor` (Visible=false) permanecem no template, porém inacessíveis; não foram destruídos porque a remoção de instâncias não é um canal de edição verificável por `loadstring` nesta rodada.
- Melhoria adicional: `ResetGui()` antes era uma função vazia (os resets rodavam a cada frame dentro de `getNearest`); agora os resets vivem dentro de `ResetGui`, o comportamento que os chamadores esperavam.
- Snapshot atualizado: `game-source/ReplicatedStorage/ACS_Engine/HUD/StatusUI/Main.lua` (399 linhas).

## Pendências que exigem playtest (risco aceito)

1. `hasLineOfSight` pode bloquear tiros legítimos (cobertura parcial, veículo, deitado).
2. Calibração dos rate limits e token bucket em fogo sustentado real (AK 800 RPM).
3. Cadência por tiro bloqueia múltiplas balas no mesmo disparo (armas futuras com `Bullets > 1`).
4. Heurística "kill all" pode dar falso positivo em multi-kill.
5. Afogamento: se a morte atribuída no cliente (`Humanoid.Health = 0` em `StatusUI.Stances`) realmente reflete no servidor.
6. Serialização de `AnimData` (contém funções) no `Evt.GunStance`.
7. `StoredAmmo = math.huge` no AK: HUD "inf" e refil `nan`.
8. Integração `bindRemote`/`ACRuntime` do AntiCheat: confirmar que os handlers ACS rodam com o guard ativo.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[Combate]]
