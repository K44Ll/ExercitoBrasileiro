---
tags: [revisao, rodada-2, combate, correcao]
status: concluido
---

# Combate - Rui Tavares (Rodada 2 - Correção)

## Resumo

Nesta rodada corrigi os findings de combate que vivem nos scripts de cliente/HUD sob minha responsabilidade: `ACS_Framework`, `ACS_EventHandler`, `StatusUI.Main/Stances/FomeSede/InteractionMenu/MobileGunUI/MobileUI`, `GPShud.GPS`, `CombatLog.CLS`, `ACS_Client.FX` e o módulo inerte embutido no AK. O `ServerScriptService.ACS_Server` **não foi tocado** (pertence à Carla nesta rodada); para os findings dele há patches propostos abaixo. Não houve playtest: a verificação foi releitura integral dos alterados + checagem de referências/campos, conforme a skill `verification-before-completion` (evidência antes da afirmação).

## Finding -> Mudança -> Verificação -> Status

| Finding (R1) | Mudança aplicada | Verificação | Status |
|---|---|---|---|
| C-06 `Main.getNearest` stub / clones por frame | `getNearest` agora percorre `ACS_WS.Doors` (nil-safe, exige `Door.Door.Knob` e `Character.Torso`) e retorna a porta mais próxima; clones de `DoorTag`/`BreachTag` a cada frame removidos; bloco de porta do `RenderStepped` protegido por `FindFirstChild("Destroyed"/"Locked"/"Door")`; `Abrir.Visible` corrigido no toggle | Releitura do `Main` inteiro; conferido que `ResetGui` continua definido mesmo sem `Doors` e que a variável usada é `ACS_WS` (não `ACS_Workspace`) | Corrigido (pendente de teste em jogo) |
| C-07 `FomeSede`/`GPS` nunca rodam | `FomeSede`: caminho corrigido para `GameRules.Config`, `task.wait`, `:Connect`, default `HungerWaitTime or 25`. `GPS`: caminho corrigido, `ACS_Client` (com timeout 10 s) em vez de `Saude`, `GPSdistance or 200`, `Camera.CFrame` | Releitura dos dois scripts; grep confirma que não restou `ServerConfigs`/`Saude`; `GPS` continua inativo por padrão (`EnableGPS` ausente no Config, decisão do dono) | Corrigido (GPS desabilitado por configuração - ver Perguntas) |
| C-13 Detecção de fly contornável | Parênteses na condição (`(BodyGyro or BodyVelocity) and not whitelist`) | Releitura do trecho no `ACS_Framework` | Parcial: a precedência foi corrigida; a detecção continua no cliente (server-side depende de outro sistema) |
| C-14 `Ignore_Model` desatualizado | `Ignore_Model` reconstruído por personagem (`refreshIgnoreModel` + `CharacterAdded`), sem buraco `nil` no array | Releitura do topo do `ACS_EventHandler` | Corrigido |
| C-15 Afogamento no cliente | Loop trocado para `while task.wait(0.2)` com taxas equivalentes (9/s de consumo, 30/s de recuperação) e `math.min/max`; morte por `Health = 0` mantida no cliente | Releitura do `Stances`; aritmética conferida (0.15/frame a 60 fps ≈ 1.8/0.2 s; 0.5/frame ≈ 6/0.2 s) | Parcial: custo por frame resolvido; autoridade do servidor depende do `ACS_Server` |
| C-16 Relays sem validação | `HitEffect`: valida `Position/Normal` (Vector3), `HitPart` (Instance no workspace), `Material` (EnumItem) e `Settings` (table), e sanitiza `Settings = {CanBreachDoor = false}`; `SVLaser`: valida `Cor` (Color3) e `Position` (Vector3); `GunStance`: valida `Data` e os CFrames exigidos por stance; `Suppression`: `Tempo` convertido em número finito e limitado a 0.1-10 s | Releitura do `ACS_EventHandler`; decisão registrada: `CanBreachDoor` forçado a `false` porque as duas armas atuais têm `CanBreachDoor = false` (sem mudança de comportamento hoje) | Parcial: validação local feita; rate limit no servidor é patch P-10 |
| C-17 Trabalho por frame | `SetFOV` só cria o tween de FOV quando o alvo muda; `SightMarks` é coletado no `setup` e reutilizado (sem `GetDescendants()` por frame) | Releitura dos trechos no `ACS_Framework`; grep confirma `SetFOV` no lugar dos tweens diretos | Parcial: os raycasts por frame (bipé/laser) foram adiados (ver Adiados) |
| C-18 `Ignore_Model` cresce sem limite | `CastRay` guarda `IgnoreCount = #Ignore_Model` e restaura a tabela ao terminar (no `ACS_Framework` e no `ACS_EventHandler`) | Releitura dos dois `CastRay`; a recursão tem contagem própria, então a limpeza aninhada restaura corretamente | Corrigido |
| C-19 Erros `nil` no `Main` | `Sis.Visible` removido; `Human(Part)` implementada (procura Humanoid no pai/neto) antes do `RenderStepped` | Releitura do `Main`; `Human` é local declarada antes do callback que a usa | Corrigido |
| C-20 Botão de Rappel | Guard: se `Evt.Rappel` não existe, avisa e retorna (sem erro) | Releitura do `Main` | Mitigado (criar o remote/servidor é decisão de produto) |
| C-25 `InteractionMenu` `className` | `Guis:IsA("LocalScript")` + checagem de `Botao`/`CirculoSelecao`; `:connect` -> `:Connect` | Releitura do script | Corrigido |
| C-26 Sway eixo Z | `CFrame.Angles(YSSWY,XSSWY,TSWAY)` (`TSWAY = swayVec.z` já existia) | Releitura do trecho | Corrigido |
| C-27 Blur negativo/divisão | `Hurt` protegido por `CurrentHealth > 0`; `BlurEffect.Size` com `math.max(0, ...)` | Releitura do `FX` | Corrigido |
| C-28 `CoreTextureSystem` | `require(WaitForChild(...):GetAttribute("Version"))` substituído por comentário (o valor era inutilizado) | Releitura da linha | Mitigado: não erra mais se for requerido, mas o código segue morto no modelo (remover é decisão) |
| C-30 `Stances` assinatura/globais | `StateChanged:Connect(function(_, state)`; `maxAir/air/lastHealth/lastHealth2/maxWidth` viraram locais; `Camera.CoordinateFrame` -> `Camera.CFrame` | Releitura do `Stances` | Corrigido |
| C-31 `Main` botão de porta | `Porta.Abrir.Visible = false` no ramo de fechamento | Releitura do `Main` | Corrigido |
| C-32 `FomeSede` redundâncias | `local hungerValue` duplicado removido; `:connect` -> `:Connect`; `task.wait` | Releitura do `FomeSede` | Parcial: os `IntValue` continuam no cliente (não replicam) - depende do servidor |
| C-29 Ragdoll | Não editado (módulo do Davi) | - | Adiado (dono: Davi) |
| C-21 Munição infinita/calibre do AK | Não editado (`ReplicatedStorage.Armas` é somente documentação nesta rodada) | - | Adiado (owner: dono do jogo) |
| C-22 APIs legadas | Migrações pontuais onde toquei (`task.wait`, `:Connect`, `FilterType.Exclude`, `Camera.CFrame`); migração em massa não feita | Releitura; ainda restam `wait/delay/spawn`, `Ray`+`FindPartOnRayWithIgnoreList`, `SetPrimaryPartCFrame` | Adiado (backlog; precisa playtest para validar timing) |
| C-33 `Surrender` alheio / C-34 `AcessId` / C-35 `Equip` | Não editados (`ACS_Server`) | - | Adiado -> patches P-13/P-14/P-15 |

### Regressões introduzidas e corrigidas durante a revisão

1. No primeiro patch do `Main`, `getNearest` usou `ACS_Workspace`, que não existe nesse script (o nome é `ACS_WS`) -> corrigido antes de qualquer snapshot.
2. O guard de `DoorsFolder` tinha ficado antes da definição de `ResetGui`, que é chamado por vários botões; sem `Doors`, `ResetGui` ficaria `nil` -> guard movido para dentro do bloco de porta, mantendo `ResetGui` sempre definido.

## Verificação executada

- Releitura integral/por trecho de todos os 12 scripts alterados direto do Studio após as edições.
- Conferência de referências: `SightMarks`, `CheckingMag`, `IsStanced`, `SetFOV`, `Human`, `refreshIgnoreModel` (declaração antes de qualquer uso).
- Snapshot atualizado em `game-source/` para todos os alterados (12 + 4 atualizações finais).
- **Não executado:** playtest, teste de sintaxe com toolchain Luau (não há `luau`, `stylua`, `selene` ou `lune` instalados nesta máquina) e teste de comportamento em runtime. Os scripts foram revisados por leitura; a validação final exige o dono rodar o jogo.

## Patches propostos para o `ACS_Server` (para a Carla)

> Referência de funções: `Damage`, `CalculateDMG`, `secureSettings`, `compareTables`, `getLog`, `SetupCharacter`, handler `Evt.Stance`, `Evt.Drag`, `Evt.HitEffect`, `Evt.Refil`, `Evt.Breach`.

### P-01 (C-01) - Limitar cadência, alcance e zona em `Damage`
```lua
local LastShot = {}
local ValidZones = { [1] = true, [2] = true, [3] = true }

-- dentro de Damage, logo após a checagem de token:
if not ValidZones[SKP_4] then return end
if typeof(SKP_3) ~= "number" or SKP_3 ~= SKP_3 or SKP_3 < 0 or SKP_3 > 7000 then return end
local now = os.clock()
local cadence = (60 / (SKP_5.ShootRate or 600)) * 0.9
local last = LastShot[SKP_0]
if last and now - last < cadence then return end
LastShot[SKP_0] = now
local shooter, victim = SKP_0.Character, SKP_2 and SKP_2.Parent
if not shooter or not victim or not victim:FindFirstChildOfClass("Humanoid") then return end
local dist = (shooter.HumanoidRootPart.Position - victim.HumanoidRootPart.Position).Magnitude
if dist > 7000 then return end
```
Ideal (fase seguinte): fazer o raycast no servidor da boca da arma até a posição reportada e só aceitar a vítima se ela for o primeiro Humanoid atingido.

### P-02 (C-02) - Fechar campos não comparados
```lua
-- em compareTables, acrescentar:
and arr1.MinDamage == arr2.MinDamage
and arr1.IgnoreProtection == arr2.IgnoreProtection
and arr1.DamageFallOff == arr2.DamageFallOff
and arr1.BulletPenetration == arr2.BulletPenetration
```
Validar também `SKP_6` (ModTable) contra faixas aceitáveis (ex.: `DamageMod` 0.1-2, `minDamageMod` 0.5-1.5) ou recalcular no servidor a partir dos acessórios reais.

### P-03 (C-05) - Lógica de time sem depender de `Faction`
```lua
if skp_0 then
	if skp_0.Team ~= SKP_0.Team then
		-- dano normal: cria creator e TakeDamage(skp_1)
	else
		if not gameRules.TeamKill then return end
		-- cria creator e TakeDamage(skp_1 * gameRules.TeamDmgMult)
	end
	return
end
```

### P-04 (C-08) - `getLog` e limpeza
```lua
local Counts, Ticks = getLog(SKP_0)          -- era getLog(LogDamage[SKP_0])
plr.PlayerRemoving:Connect(function(p)
	LogDamage[p] = nil
	CD_WEBHOOK[p.UserId] = nil
end)
```

### P-05 (C-09) - Ban temporário por UserId
```lua
table.insert(_G.TempBannedPlayers, SKP_0.UserId)
-- no PlayerAdded:
if table.find(_G.TempBannedPlayers, player.UserId) then player:Kick("Blacklisted") end
```

### P-06 (C-10) - Conexões uma vez por jogador
Mover os `StarterGear.ChildAdded` / `Backpack.ChildAdded` de `SetupCharacter` para o `PlayerAdded` (fora do `CharacterAdded`), guardando as conexões.

### P-07 (C-11) - Rate limit e reset de estado
- `Stance`: limite por jogador (ex.: 5 chamadas/s) antes de criar tweens.
- `Drag`: resetar `Dragging`/`DragPlayer` no `Died` do autor e da vítima e no `PlayerRemoving`.

### P-08 (C-12) - Remover o kick "lol random"
Trocar o critério `i > 75` por contagem real de `AnimBase` (ou simplesmente remover; `BreakJointsOnDeath` já é tratado).

### P-09 (C-23) - Dano de queda
Mover o bloco `if SKP_7 then SKP_0.Character.Humanoid:TakeDamage(math.max(SKP_8, 0)) return end` para antes de `if SKP_2.Parent`, e clampar `SKP_8` (ex.: 0-100).

### P-10 (C-04/C-16) - Hardening dos relays
Para `HitEffect`, `Atirar`, `GunStance`, `ServerBullet`, `SVLaser`, `SVFlash`, `Whizz`, `Suppression`: checar tipos (`typeof`), exigir `Victim:IsA("Player")`, limitar taxa por jogador (ex.: 20/s) e **não repassar tabelas do cliente** (`Settings`/`AnimData`) - o servidor deve reconstruir a partir do Tool/ACS_Settings. Sugestão de esqueleto:
```lua
local Budget, Window = {}, {}
local MAX_PER_SEC = 20
local function allow(p)
	local now = os.clock()
	if not Window[p] or now - Window[p] > 1 then Window[p], Budget[p] = now, 0 end
	Budget[p] = (Budget[p] or 0) + 1
	return Budget[p] <= MAX_PER_SEC
end
```

### P-11 (C-03) - Segredo do webhook
Revogar o token atual, recriar o webhook e ler a URL de um secret (Studio Secrets/Open Cloud), nunca hard-coded. Confirmar com o dono se o proxy `hooks.hyra.io` deve continuar.

### P-12 (C-24) - `Refil`/`Breach`
Não kickar por um remote de gameplay: implementar o contrato (ou desabilitar os botões/handlers). Se mantiver a armadilha, no mínimo redigir o webhook e nunca aceitar instâncias do cliente.

### P-13 (C-33) - `Surrender`
Validar `Victim`: jogador existente, `Victim.Character`, distância e estado (ex.: só o próprio ou um alvo próximo/rendido), em vez de limpar a rendição de qualquer um.

### P-14 (C-34) - `AcessId`
O token `ACS_0.."-"..UserId` é obtível por qualquer cliente. Se a intenção é autenticar, gerar um nonce por sessão por jogador e validar no servidor (sem entregar o segredo ao cliente).

### P-15 (C-35) - `Equip`
Validar `Anim`/`Settings` contra `ACS_Animations`/`ACS_Settings` da Tool (mesmos CFrames e campos) antes de usá-los em `Motor6D.C0` e `loadAttachment`.

## Adiados (com justificativa)

- **C-01/C-02 (autoridade de acerto):** exige decisão de arquitetura (mudaria o feel do tiro). O patch mínimo P-01/P-02 reduz o dano arbitrário sem reescrever o hitreg.
- **C-15 (morte por afogamento no servidor):** depende de estado de oxigênio no servidor - cruza com o `ACS_Server` (Carla).
- **C-17 (raycasts por frame):** exige reorganizar o render loop; só o FOV e o loop de SightMark foram otimizados.
- **C-22 (modernização completa):** `Ray`+`FindPartOnRayWithIgnoreList` -> `workspace:Raycast`, `SetPrimaryPartCFrame` -> `PivotTo`, `wait/spawn/delay` -> `task.*`, `:connect` -> `:Connect`. Funcional hoje; precisa playtest para validar timing e não há ferramenta de replace_all confiável nesta rodada (cada ocorrência vira uma edição manual).
- **C-28:** remover o `CoreTextureSystem` do modelo é uma mudança destrutiva de instâncias; deixado inerte.
- **C-29 (Ragdoll):** módulo do Davi.
- **C-36 (duplicações no ACS_Server):** junto com a Carla.

## Perguntas em aberto

1. Habilitar o GPS? (`EnableGPS` ausente no Config; o script já foi corrigido.)
2. `CanBreachDoor` deve voltar a ser confiado no efeito visual quando houver uma arma que quebra portas? Hoje foi forçado a `false` no cliente.
3. A arquitetura client-authoritative do hitreg será mantida? Isso define se P-01 é um paliativo ou o início de uma migração.
4. O AK golden deve mesmo ter reserva infinita (`math.huge`)? O HUD mostra "inf".

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[Combate]]
