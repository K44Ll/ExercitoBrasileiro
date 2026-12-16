---
tags: [sistema, combate, acs, servidor]
status: analisado
---

# ACS - Servidor

## Identificação
- **Objetivo:** lado servidor do ACS: validar remotas de combate, calcular/aplicar dano, montar o modelo da arma no personagem, animar posturas por juntas, portas, granadas, rendição, arrasto, esquadrão e log de combate; e conter o anti-exploit "CDA AC REVISION ACS".
- **Localização (instâncias):** `ServerScriptService.ACS_Server` (Script, 1014 linhas) com filhos `Webhook` (ModuleScript) e `kick_message` (ModuleScript).
- **Arquivos/scripts envolvidos:** `ServerScriptService.ACS_Server`, `ServerScriptService.ACS_Server.Webhook`, `ServerScriptService.ACS_Server.kick_message`; módulos `ReplicatedStorage.ACS_Engine.GameRules.Config`, `...GameRules.CombatLog`, `...Modules.Spring`, `...Modules.Hitmarker`, `...Modules.Utilities`, `...Modules.Ragdoll`; `ServerScriptService.TextSafety` (externo ao ACS).

## Funcionamento

### Inicialização
1. Requer módulos e define `Webhook` apontando para um webhook Discord **hard-coded** (ID/token omitidos aqui) que o módulo `Webhook` reescreve para um proxy `hooks.hyra.io`.
2. Gera `ACS_0 = HttpService:GenerateGUID(true)` — o "segredo" de sessão do servidor usado nos tokens anti-exploit.
3. `game.StarterPlayer.CharacterWalkSpeed = gameRules.NormalWalkSpeed` (12).
4. Cria o comando de chat `/acslog` (`TextChatCommand` `ACSCombatLogCommand`) se não existir.
5. `Players.PlayerAdded`: verifica banimentos temporários (`_G.TempBannedPlayers`), blacklist por UserId, restrição de idade; conecta `CharacterAdded` → `SetupCharacter` com um failsafe (`repeat wait() until player.Character`).

### SetupCharacter(player, char)
- Cria `TeamTagUI` no Head se `gameRules.TeamTags` (chave **ausente** no Config → não acontece).
- `Humanoid.BreakJointsOnDeath = false` e `Died` → grava `CombatLog` (`UpdateLog`) e aplica `Ragdoll(char)` em `pcall`.
- Garante que Tools com `ACS_Settings` recebam um `StringValue owner` = nome do dono (no Character, Backpack e StarterGear). Na checagem de Backpack/StarterGear usa `plr.Name` (o serviço Players, cujo nome é "Players") em vez de `player.Name` — condição sempre verdadeira; funcionalmente corrige o dono, mas é um bug de intenção.

### Contratos das remotas (lado servidor)

| Remote | Tipo | Assinatura recebida | Validação no servidor | Ação |
|---|---|---|---|---|
| `AcessId` | RemoteFunction | `(userId)` | `Player.UserId ~= userId` → kick "Exploit Protocol" | Retorna `ACS_0` (GUID do servidor) ao cliente. |
| `Damage` | RemoteFunction | `(tool, humanoid, dist, zona, WeaponData, ModTable, fallFlag, fallDamage, token)` | Token `ACS_0.."-"..UserId`; `tool` deve ser filho do Character com o mesmo nome; `secureSettings` compara `WeaponData` com `tool.ACS_Settings` | Calcula e aplica dano (`CalculateDMG`), ou aplica dano de queda quando `fallFlag` é true. |
| `Equip` | RemoteEvent | `(tool, mode, settings, anim)` | Modo ≠ 2: `tool` deve ser filho do Character; dono da Tool conferido; loop até 4 tentativas; se houver `AnimBase` no índice > 75 do descendentes → kick "lol random" | Modo 1: clona `GunModels[tool.Name]` como `S<tool.Name>` no personagem, cria `AnimBase` com `RAW`/`LAW`, solda peças, cria Motor6D `Handle` na mão direita e desativa `Right Shoulder`/`Left Shoulder`. Modo 2: destrói `S<tool.Name>` e `AnimBase`, reativa shoulders. |
| `Atirar` | RemoteEvent | `(tool, suppressor, flashHider)` | Nenhuma | `FireAllClients(Player, tool, suppressor, flashHider)` (som/efeito do tiro dos outros). |
| `HitEffect` | RemoteEvent | `(position, hitPart, normal, material, settings)` | Nenhuma | `FireAllClients(...)` — todos os clientes executam `Hitmarker.HitEffect` com os dados do atirador. |
| `GunStance` | RemoteEvent | `(stance, animData)` | Nenhuma | `FireAllClients(Player, stance, animData)` — os clientes tweenam as juntas do atirador. |
| `ServerBullet` | RemoteEvent | `(origin, direction, weaponData, modTable)` | Filtro de `nan`/`inf` em `tostring(origin)`/`tostring(direction)` (crash do servidor) → webhook + kick | `FireAllClients(...)` para simular a bala visual nos outros clientes. |
| `Stance` | RemoteEvent | `(stance, virar)` | Personagem vivo + juntas R6 existentes | Tween de `RootJoint`, shoulders e hips (posturas 0/1/2 e orientação -1/0/1; pose de rendição quando `Surrender` = true). |
| `Surrender` | RemoteEvent | `(victim?)` | Verifica `Player.Character` e `ACS_Client` (sem validar o `victim`) | Alterna atributo `Surrender` em `ACS_Client` (se `victim` for passado, desativa rendição da vítima; ignora a si próprio). |
| `Grenade` | RemoteEvent | `(tool, weaponData, cframe, direction, power, token)` | Token correto; `weaponData.Type == "Grenade"`; `secureSettings`; modelo existente em `GrenadeModels` | Clona modelo, cria NoCollisionConstraint contra o corpo, marca `creator`, parenta em `ACS_WorkSpace.Server`, aplica impulso, `SetNetworkOwner(nil)`, habilita `Damage` e **destrói a Tool**. |
| `Squad` | RemoteEvent | `(squadName)` | `ACS_Client` presente; string; nome em `AllowedSquads` (Alpha/Bravo/Charlie/Delta/""); rate limit `TextSafety.CheckRateLimit(Player,"SquadSelection",30)` | Define `FireTeam.SquadName` e `SquadColor`. |
| `HeadRot` | RemoteEvent | `(cframe)` | Nenhuma | `FireAllClients(Player, CF)` (nenhum cliente dispara; morto). |
| `Whizz` | RemoteEvent | `(victim)` | Nenhuma | `FireClient(victim)` (som de bala passando). |
| `Suppression` | RemoteEvent | `(victim, mode, intensity, time)` | Nenhuma | `FireClient(victim, mode, intensity, time)`. |
| `Refil` | RemoteEvent | `(...)` | **Qualquer** chamada com ≤2 args onde `args[1]` é Instance `*Value` (ou mais de 2 args) é tratada como exploit | `SendWebhook(...)` → **kick** (`CDA | REFIL EXPLOIT DETECT`). Não há caminho legítimo. |
| `SVLaser` | RemoteEvent | `(position, modo, cor, irMode, tool)` | Nenhuma | `FireAllClients(...)`. |
| `SVFlash` | RemoteEvent | `(tool, mode)` | Nenhuma | `FireAllClients(...)`. |
| `DoorEvent` | RemoteEvent | `(door, mode, key)` | Apenas lógica de `Locked`/`RequiresKey` no servidor; `door` é instância arbitrária vinda do cliente (sem checar distância/tipo) | Modo 1 abre (se destrancada), 2 alterna, 3 trava/destranca com chave, 4 destranca. `ToggleDoor` gira `HingeConstraint.TargetAngle` 0/-90. |
| `Drag` | RemoteEvent | `(victim?)` | `ACS_Client` do autor; vítima precisa estar `Collapsed` | Define atributos `DragPlayer`/`Dragging`; no servidor ancora o Torso da vítima e o posiciona à frente do autor em loop. |
| `Breach` | RemoteFunction | `(...)` | Nenhuma (toda chamada é tratada como exploit) | Envia webhook e **kick** (`CDA | BREACH EXPLOIT DETECT`). |
| `CombatLog` | RemoteEvent | — | Só servidor→cliente | `/acslog` (dono/grupo ou Studio, rate limit) envia a tabela `CombatLog` ao cliente. |
| `NVG` | BindableEvent | — | Local no cliente | Liga/desliga o estado de NVG no `ACS_EventHandler`. |

```mermaid
sequenceDiagram
  participant C as Cliente ACS_Framework
  participant S as ACS_Server
  participant V as Cliente (todos)
  C->>S: AcessId:InvokeServer(UserId)
  S-->>C: ACS_0 (GUID)
  C->>S: Atirar(tool, sup, flash)
  S->>V: Atirar(Player, tool, sup, flash)
  C->>S: Damage:InvokeServer(tool, humanoid, dist, zona, WeaponData, ModTable, nil, nil, token)
  S->>S: token? tool? secureSettings? CalculateDMG -> TakeDamage
  C->>S: HitEffect(pos, part, normal, material, WeaponData)
  S->>V: HitEffect(...) (sem validação)
```

### Cálculo de dano (`CalculateDMG`)
Assinatura interna: `CalculateDMG(attacker, victimHumanoid, distance, hitZone, weaponData, modTable)`.

1. `base = math.random(weaponData.{Head|Torso|Limb}Damage[1], [2])` conforme `hitZone` (1=cabeça, 2=torso, 3=membros).
2. `minFloor = weaponData.MinDamage * modTable.minDamageMod`.
3. `dano = math.max(minFloor, base * modTable.DamageMod - (distance/25) * weaponData.DamageFallOff)`.
4. **Proteção balística:** se a vítima tem `ACS_Client` e `not weaponData.IgnoreProtection`:
   - cabeça (`hitZone == 1`) → compara `weaponData.BulletPenetration` com `Protecao.HelmetProtect.Value`;
   - resto → compara com `Protecao.VestProtect.Value`;
   - se penetração < proteção: `dano = math.max(0.5, dano * (penetração / proteção))`.
5. **Time:** `attacker.Team ~= victim.Team` (e facções diferentes) ou vítima `Neutral` → aplica dano integral; se mesmo time: sem `TeamKill` não aplica; com `TeamKill` aplica `dano * TeamDmgMult` (Config: 1).
6. Cria `ObjectValue "creator"` (valor = atacante) no Humanoid da vítima por 1 s (usado pelo CombatLog na morte) e chama `Humanoid:TakeDamage(dano)`.

### Anti-exploit embutido
- **Token de permissão** (`ACS_0.."-"..UserId`) exigido por `Damage` e `Grenade`; o `ACS_0` é entregue ao cliente via `AcessId` (ou seja, não é segredo para um cliente malicioso).
- **`secureSettings`**: compara `gunName, Type, ShootRate, Bullets, LimbDamage, TorsoDamage, HeadDamage` entre `WeaponData` do cliente e o módulo `ACS_Settings` da Tool. Campos como `DamageFallOff, MinDamage, IgnoreProtection, BulletPenetration` **não** são comparados.
- **Dono da Tool** verificado no `Equip`/`Damage` (webhook + kick se divergir).
- **Filtro nan/inf** em `ServerBullet`.
- **Heurística de "kill all"** em `Damage`: `getLog`/`LogDamage` (ver limitações) e webhook `DAMAGE_REMOTE`.
- **Detecção de fly** no cliente (`BodyGyro`/`BodyVelocity` inesperados → `ReplicatedStorage.Eventos.Ok:FireServer()`), tratada fora do ACS.
- **Blacklist** de 4 UserIds (`Config.Blacklist`), lista temporária `_G.TempBannedPlayers` e restrição de idade.
- **Webhook Discord** para cada kick, com nome, UserId, descrição e campos.

## Dependências
- **Módulos utilizados:** `Config`, `CombatLog`, `Spring`, `Hitmarker`, `Utilities`, `Ragdoll`, `Webhook`, `kick_message`, `TextSafety`.
- **Eventos recebidos:** todas as remotas da tabela acima.
- **Eventos enviados:** `Atirar`, `HitEffect`, `GunStance`, `ServerBullet`, `SVLaser`, `SVFlash`, `HeadRot`, `Whizz` (para vítima), `Suppression` (para vítima), `CombatLog` (para o jogador).
- **Dados consumidos:** `ACS_Settings` das Tools, atributos e values do `ACS_Client`, `GunModels`, `GrenadeModels`, `AttModels`, `HUD.TeamTagUI`, `Config`.
- **Dados produzidos:** dano, `creator`, `CombatLog`, atributos `Surrender`/`DragPlayer`/`Dragging`, `S<arma>`/`AnimBase` no personagem, objetos de granada.

## Integrações
- **Sistemas relacionados:** saúde/morte do personagem (Humanoid), portas em `ACS_WorkSpace.Doors`, `TextSafety`, lojas/patentes que entregam as Tools, sistema de ban/blacklist.
- **Como se comunicam:** remotes `ACS_Engine.Events`, atributos do `ACS_Client`, Tools e Humanoid.
- **O que acontece se a dependência falhar:** sem `TextSafety` o script quebra ao requerer no topo (todo o ACS servidor deixa de carregar); sem `GunModels` o equipar falha; sem `ACS_Settings` a Tool é ignorada; sem modelos de granada a granada nunca é criada.

## Implementação
- **Funções importantes:** `SendWebhook`, `AccessID`, `compareTables`, `secureSettings`, `CalculateDMG`, `Damage`, `loadAttachment`, `ToggleDoor`, `UpdateLog`, `SetupCharacter`, handlers `Evt.*`.
- **Variáveis relevantes:** `ACS_0` (GUID de sessão), `_G.TempBannedPlayers`, `LogDamage`, `CD_WEBHOOK`, `Backup`/`CombatLog`, `AllowedSquads`, `VectorFilters = {'nan','inf'}`.
- **Algoritmos:** raycast não acontece no servidor; o servidor confia na posição/zona/distância enviadas pelo cliente e só recalcula o dano.
- **Regras de negócio:** TeamKill ligado; dano de time igual ao normal; colete/capacete reduzem por razão de penetração; proteção só existe se o personagem tiver `ACS_Client`.

### Limitações e problemas conhecidos (com gravidade)
1. **Alta - confiança no cliente para hit/mira:** o servidor não faz raycast, não valida linha de visão, distância, zona de acerto nem cadência de tiro; a única barreira é o token (público) e a comparação parcial de settings.
2. **Alta - `ModTable` não validado:** `DamageMod`, `minDamageMod` vêm do cliente; um modificador arbitrário multiplica o dano no servidor.
3. **Alta - campos de `WeaponData` não comparados:** `IgnoreProtection` (desativa colete/capacete), `DamageFallOff`, `MinDamage`, `BulletPenetration` podem ser alterados pelo cliente.
4. **Alta - sem limite de cadência no servidor:** múltiplas invocações de `Damage` são aceitas (o controle `LogDamage` está quebrado: `getLog(LogDamage[SKP_0])` passa uma tabela onde `getLog` espera um Player, então `Counts` é sempre 0 e o webhook de "kill all" nunca dispara).
5. **Alta - `HeadRot`, `Atirar`, `HitEffect`, `GunStance`, `Whizz`, `Suppression`, `SVLaser`, `SVFlash`, `DoorEvent`, `Squad` sem validação de origem:** qualquer cliente pode reproduzir sons/efeitos nos demais, tweenar juntas do seu personagem e destruir visualmente portas/vidros nos outros clientes (`HitEffect` executa `HitPart:Destroy()` para Glass/DoorHinge/Knob).
6. **Média - `Breach` e `Refil` expulsam quem os chama:** o caminho legítimo da HUD (`Breach`) e qualquer ack de munição (`Refil`) resultam em kick. O `Refil.OnClientEvent` não é disparado por nenhum script deste place → funcionalidade dormente, mas armadilha.
7. **Média - token não secreto:** `AcessId` entrega o GUID a qualquer cliente autenticado.
8. **Média - dano de queda quebrado:** o cliente invoca `Damage` com `SKP_2 = nil` (humanoid) quando é dano de queda; o handler faz `SKP_2.Parent` antes de checar `SKP_7` → erro no servidor. `EnableFallDamage = false` no Config mascara o problema.
9. **Média - atribuição de kill frágil:** `creator` é removido em 1 s; mortes mais lentas (sangramento, queda, fogo) ficam sem autor no CombatLog.
10. **Média - webhook externo:** dados de jogadores (nome, UserId, motivo do kick) são enviados a um Discord via proxy de terceiro (`hooks.hyra.io`); URL/token hard-coded no script.
11. **Baixa - `Equip` kick "lol random"** quando existe `AnimBase` em índice > 75 dos descendentes do personagem (critério arbitrário de "crash").
12. **Baixa - dead code:** `Explosion` local nunca usado; chaves `Essential`/`TeamTags` referenciadas mas ausentes.
13. **Baixa - `CalculateDMG`:** `AttackerFaction`/`VictimFaction` são lidos dos jogadores invertidos em relação ao nome (vítima/atacante); a condição `(victim.Team ~= attacker.Team and VictimFaction ~= AttackerFaction) or victim.Neutral` funciona por acidente para times diferentes.

## Estado
**Parcialmente implementado / adaptado.** Núcleo de dano e equip funcionando; várias validações são cosméticas e dois remotes legítimos expulsam o jogador. A auditoria de segurança completa é de outro agente; aqui fica registrado o contrato e os riscos evidentes.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `Damage`/`CalculateDMG`/`secureSettings` → validação por token e comparação parcial.
- `ServerScriptService.ACS_Server` → `getLog` → `for i,v in next, LogDamage[player]` (recebe tabela).
- `ServerScriptService.ACS_Server` → `Evt.Refil.OnServerEvent` → `SendWebhook(Player, 'REFIL_REMOTE', ...)`.
- `ServerScriptService.ACS_Server` → `Evt.Breach.OnServerInvoke` → `SendWebhook(Player, 'BREACH_REMOTE', ...)`.
- `ServerScriptService.ACS_Server.Webhook` → `formatUrl` → reescreve para `https://hooks.hyra.io/api/webhooks/...`.

## Links
[[ACS Framework]] · [[ACS - Cliente]] · [[Combate]] · [[ACS - Armas e Modelos]]
