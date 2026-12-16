---
tags: [revisao, rodada-2, seguranca]
status: concluido
---

# Segurança - Carla Bastos (Rodada 2 - Correção)

## Resumo

Seis exploits de maior impacto foram corrigidos no Studio com patches cirúrgicos, sem renomear remotes nem mudar contratos existentes: dano arbitrário (S-01), código `DEVTEST` de R$ 1 bilhão (S-02), portas sem validação (S-03), imobilização sem Tool/permissão/distância (S-04), hack do heist decidido pelo cliente (S-05) e triagem de alvo da prisão (S-10). Cada script alterado foi recompilado sem executar (`loadstring` da fonte: 6/6 OK) e relido. Nenhum playtest foi rodado: os status abaixo são "corrigido estaticamente", não "testado em runtime". Nada saiu dos meus arquivos.

## Patches aplicados

### S-01 - Dano arbitrário via `Damage` (Crítica) - `ServerScriptService.ACS_Server`

**Antes**
```lua
if SKP_2.Parent then
	origPlayer = plr:GetPlayerFromCharacter(SKP_2.Parent)
end
...
local skp_0 = secureSettings(SKP_0,SKP_1, SKP_5)
CalculateDMG(SKP_0, SKP_2, SKP_3, SKP_4, SKP_5, SKP_6)  -- distância, zona, ModTable e WeaponData do cliente
```

**Depois** (trechos novos)
```lua
-- auto-dano (fall damage) tem caminho próprio e deixa de indexar SKP_2 nil
if SKP_7 then ... SKP_0.Character.Humanoid:TakeDamage(math.clamp(selfDamage, 0, 100)) return end
-- vítima real e viva
if typeof(SKP_2) ~= "Instance" or not SKP_2:IsA("Humanoid") then return end
local victimChar = SKP_2.Parent
if not victimChar or not victimChar:IsA("Model") or victimChar == SKP_0.Character then return end
-- dados do servidor, não do cliente
local serverData = SKP_5
local settingsModule = SKP_1:FindFirstChild("ACS_Settings")
if settingsModule and settingsModule:IsA("ModuleScript") then ... serverData = data end
local distance = (attackerRoot.Position - victimRoot.Position).Magnitude
if distance > ((serverData.Type == "Melee") and MAX_MELEE_RANGE or MAX_GUN_RANGE) then return end
if not hasLineOfSight(SKP_0.Character, victimChar) then return end
if not allowDamageSpike(SKP_0) then return end
local modTable = {
	DamageMod = math.clamp(tonumber(SKP_6 and SKP_6.DamageMod) or 1, 0, MAX_DAMAGE_MOD),
	minDamageMod = math.clamp(tonumber(SKP_6 and SKP_6.minDamageMod) or 1, 0, MAX_DAMAGE_MOD),
}
CalculateDMG(SKP_0, SKP_2, distance, zone, serverData, modTable)
```
Também: `hasLineOfSight` faz raycast servidor→vítima (exclui atacante, vítima, `ACS_WorkSpace`, HD Admin; respeita `CanCollide`; ignora vidro/decoração até 8 recasts); `CalculateDMG` ganhou teto por acerto (`maxHit = max(Head/Torso/Limb) * 1.25`); `secureSettings` roda em `pcall`; zona restrita a 1/2/3; token bucket de 20 chamadas com recarga de 12/s por jogador; `MAX_GUN_RANGE = 1500`, `MAX_MELEE_RANGE = 15`.

**Como verificar:** `loadstring` da fonte: OK. Em playtest: matar um NPC e um jogador a curta distância (deve funcionar); invocar `Damage` de um cliente modificado com vítima atrás de parede/longe/ModTable 1e9 (deve ser descartado sem erro); queda (fall damage) deve aplicar dano ≤ 100 sem erro no servidor.

**Status:** Corrigido estaticamente. Pendente de playtest.

### S-02 - `DEVTEST` de R$ 1 bilhão (Crítica) - `ReplicatedStorage.CodigosModule`

**Antes**
```lua
["DEVTEST"] = { rewardType = 'money', amount = 10^9, description = "Teste de Dev" },
```
**Depois**
```lua
-- ["DEVTEST"] removido na Rodada 2 (Seguranca): codigo de teste com 10^9 nao pode existir em producao.
```
O catálogo `BEMVINDO`/`MILITAR100` e as funções `money`/`item` ficaram intactas.

**Como verificar:** `loadstring`: OK. Em playtest: resgatar `BEMVINDO` (funciona) e `DEVTEST` (deve responder "Codigo invalido!"). **Importante:** dinheiro já resgatado por `DEVTEST` continua salvo em `PlayerData` - precisa de limpeza manual coordenada com a Débora.

**Status:** Corrigido. Ressalva de dados históricos.

### S-03 - `DoorEvent` sem validação (Alta) - `ServerScriptService.ACS_Server`

**Antes**
```lua
elseif Mode == 4 then
	if Door:FindFirstChild("Locked") ~= nil and Door.Locked.Value == true then
		Door.Locked.Value = false
	end
end
```
**Depois**
```lua
local function isValidDoor(Door)
	if typeof(Door) ~= "Instance" then return false end
	if not Door:IsA("Model") then return false end
	if not Door:IsDescendantOf(workspace) then return false end
	local doorModel = Door:FindFirstChild("Door")
	if not doorModel or not doorModel:IsA("Model") then return false end
	if not doorModel:FindFirstChild("Hinge") then return false end
	local locked = Door:FindFirstChild("Locked")
	if locked and not locked:IsA("BoolValue") then return false end
	return true
end
...
if not isValidDoor(Door) then return end
if (root.Position - Door:GetPivot().Position).Magnitude > MAX_DOOR_DISTANCE then return end
if not TextSafety.CheckRateLimit(Player, "ACSDoor", 0.2) then return end
...
elseif Mode == 4 then
	-- Lockpick sem item/charge: negado.
	return
end
```
Mode 1 passou a usar `Door.RequiresKey.Value` (não o `Key` do cliente); Mode 3 alterna o cadeado só com a chave do servidor; `MAX_DOOR_DISTANCE = 12` (a HUD usa 5 studs).

**Como verificar:** `loadstring`: OK. Em playtest: abrir porta comum sem chave (Mode 2); porta com `RequiresKey` usando a chave (Mode 1/3); cliente modificado tentando Mode 4 ou porta distante (deve ser ignorado).

**Status:** Corrigido estaticamente. Nota: durante o patch confirmei que os botões de porta da HUD enviam `nil` hoje porque `ACS_WorkSpace.Doors` não existe (S-38) - o patch server-side é a única barreira válida.

### S-04 - `SegurarEvent` sem Tool/permissão/distância (Alta) - `ServerScriptService.services.SegurarService`

**Antes**
```lua
if targetChar and targetChar ~= player.Character and not heldBy[targetChar] then
	grab(player, targetChar)
end
```
**Depois**
```lua
local tool = player.Character:FindFirstChild("Segurar")
if not tool or not tool:IsA("Tool") then return end
...
if targetEntity:IsA("Model") and Players:GetPlayerFromCharacter(targetEntity) then return end
if not targetHum or not targetRoot or targetHum.Health <= 0 then return end
if (myRoot.Position - targetRoot.Position).Magnitude > MAX_GRAB_DISTANCE then return end
if not isAllowedToGrab(player) then return end
grab(player, targetChar)
task.delay(MAX_HOLD_SECONDS, function() if holding[player] == targetChar then release(player) end end)
```
`MAX_GRAB_DISTANCE = 12`, `MAX_HOLD_SECONDS = 30`, permissão = não-Civil e patente ≠ `[C]`; webhook do Discord limitado a 1 por 5 s por autor.

**Como verificar:** `loadstring`: OK. Em playtest: com a Tool equipada e alvo próximo (funciona); sem a Tool ou alvo a 50 studs (ignorado); soltura automática após 30 s.

**Status:** Corrigido estaticamente.

### S-05 - Heist: hack decidido pelo cliente (Alta) - `ServerScriptService.HeistJoalheriaV2` + `StarterPlayer.StarterPlayerScripts.HeistClientSystem`

**Antes (servidor)**
```lua
r_HackSubmit.OnServerEvent:Connect(function(player, success)
	if not state.isRobberyActive then return end
	if success and not state.isDoorHacked then
		state.isDoorHacked = true
```
**Depois (servidor)**
```lua
local HACK_WORDS = {"JOIA", "DIAMANTE", "ESMERALDA", "RICO", "DINHEIRO", "MILIONARIO"}
local HACK_TIME_LIMIT = 30
local HACK_MAX_ATTEMPTS = 3
local hackChallenge = nil
...
hackChallenge = { word = word, player = player, expires = os.time() + HACK_TIME_LIMIT, attempts = 0 }
r_HackStart:FireClient(player, shuffleWord(word))
...
r_HackSubmit.OnServerEvent:Connect(function(player, attempt)
	if not hackChallenge or hackChallenge.player ~= player then return end
	if os.time() > hackChallenge.expires then hackChallenge = nil ... return end
	if type(attempt) ~= "string" or #attempt > 32 then return end
	hackChallenge.attempts += 1
	local normalized = string.upper(attempt:gsub("%s+", ""))
	if normalized ~= hackChallenge.word then ... return end
	hackChallenge = nil
	state.isDoorHacked = true
	...
	r_HUD:FireClient(player, "Hacked")
```
No cliente: `Heist_HackStart` agora exibe o anagrama vindo do servidor, o botão envia `string.upper(hackInput.Text)` (não mais `true`), o timeout envia `""`, e `Heist_HUD("Hacked")` fecha a janela. Nenhum remote foi renomeado; `Heist_HUD` só ganhou a ação nova `"Hacked"` (as existentes `Start/Stop/Update` não mudaram).

**Como verificar:** `loadstring` dos dois: OK. Em playtest: iniciar assalto, errar 3 vezes (mensagem e bloqueio), resolver o anagrama (porta abre e HUD fecha); cliente modificado enviando `true` (rejeitado).

**Status:** Corrigido estaticamente.

### S-10 - `SolicitarAlvo` arbitrário (Alta) - `ServerScriptService.PrisaoServer`

**Antes**
```lua
if typeof(alvo) == "Instance" and alvo:IsA("Model") and not alvo:IsA("Player") then
	aguardandoConfirmacao[oficial.UserId] = alvo; AbrirGUI:FireClient(oficial, alvo.Name, 0); return
end; if alvo == oficial then return end
```
**Depois**
```lua
if alvo == oficial then return end
if not alvo or typeof(alvo) ~= "Instance" then return end
local oficialRoot = oficial.Character and oficial.Character:FindFirstChild("HumanoidRootPart")
...
if alvo:IsA("Player") then
	if alvo.Parent ~= Players then return end
	alvoRoot = alvo.Character and alvo.Character:FindFirstChild("HumanoidRootPart")
elseif alvo:IsA("Model") then
	if Players:GetPlayerFromCharacter(alvo) then return end  -- personagem de jogador nunca por Model
	local hum = alvo:FindFirstChildOfClass("Humanoid")
	alvoRoot = alvo:FindFirstChild("HumanoidRootPart") or alvo.PrimaryPart
	if not hum or not alvoRoot then return end
else return end
if (oficialRoot.Position - alvoRoot.Position).Magnitude > MAX_PRISON_DISTANCE then return end
if not hasClearPath(oficialRoot, alvoRoot) then return end
```
`MAX_PRISON_DISTANCE = 15`; `hasClearPath` faz raycast com `RespectCanCollide` (ignora vidro). O protocolo de `AbrirGUI(nome, userId)` foi preservado (NPC continua com userId 0).

**Como verificar:** `loadstring`: OK. Em playtest: oficial próximo de um jogador (abre GUI e prende); alvo a 100 studs ou através de parede (ignorado); cliente enviando um Model de personagem de jogador (ignorado).

**Status:** Corrigido estaticamente.

### S-07 (parcial) - `CDA Revision AC` indexa `plr.Banned`, que não existe (Alta) - `ServerScriptService.CDA Revision AC`

**Antes**
```lua
if plr.Banned.Value then
	plr:Kick("Você foi banido por: "..script.Name)
end
...
plr.Banned.Value = true
plr:Kick("Você foi banido por: "..script.Name)
```
**Depois**
```lua
-- punicao automatica desativada; sinal do cliente nao e prova
local LOG_COOLDOWN = 10
local lastLog = {}
rmt.OnServerEvent:Connect(function(plr)
	local now = os.clock()
	if lastLog[plr] and now - lastLog[plr] < LOG_COOLDOWN then return end
	lastLog[plr] = now
	warn(("[CDA-AC] sinal Eventos.Ok de %s (%d) - apenas log, sem punicao"):format(plr.Name, plr.UserId))
end)
```
**Por que desativar em vez de banir:** `plr.Banned` nunca existiu (o `Banned` do grep é o `Settings` do HD Admin, não uma propriedade do Player) - o erro confirmado em playtest é `Banned is not a valid member of Player`. Além disso, `Eventos.Ok` é disparado pelo `ACS_Framework` no **cliente**, e o detector de fly tem falso-positivo (BodyGyro legítimo). Banir por esse sinal puniria inocentes e seria trivialmente abusável (o próprio executor escolhe quando disparar). O ban real e persistente do jogo é o nativo do Roblox: `AdminService` usa `Players:BanAsync` e `Players.BanningEnabled` está `true` no lugar. Até a equipe de anti-cheat entregar validação server-side, o CDA fica só como log.

**Como verificar:** `loadstring`: OK. Em playtest: disparar `Eventos.Ok` não deve mais gerar erro nem kick; deve aparecer no Output no máximo um warn a cada 10 s por jogador.

**Status:** Corrigido estaticamente (log-only, sem punição).

## Verificação executada

- Compilação sem execução (`loadstring(source)` em Edit mode): `ACS_Server` OK, `SegurarService` OK, `PrisaoServer` OK, `HeistJoalheriaV2` OK, `HeistClientSystem` OK, `CodigosModule` OK, `CDA Revision AC` OK.
- Snapshots em `game-source/` sincronizados por substituição textual: `ServerScriptService/ACS_Server.lua`, `ServerScriptService/services/SegurarService.lua`, `ReplicatedStorage/CodigosModule.lua`.
- Checagem de integridade dos snapshots contra o Studio por hash polinomial (mod 1e9+7, segredo normalizado): `SegurarService` e `CodigosModule` idênticos byte a byte; `ACS_Server` idêntico após correção de uma linha só com tab e remoção do newline final (`39903|557580813` nos dois lados).
- Nova passada por erros do mesmo tipo (membro inexistente/API morta) nos scripts tocados, checada no DataModel: `BasePart.Massless` existe, `RaycastParams.RespectCanCollide` existe, `Model.GetPivot` existe, `Humanoid.PlatformStand`/`JumpPower`/`Health` existem, `Tool` ok, `Players.BanAsync` existe (`BanningEnabled = true`), `StarterPlayer.CharacterWalkSpeed` existe. Nenhuma outra propriedade inexistente encontrada; o único `.Banned` restante no projeto é o `Settings` do HD Admin (config de rank, não propriedade de Player).
- **Não** foi feito playtest (proibido nesta rodada): nenhum dos patches foi exercitado em runtime.

## Nova passada de segurança (achados da releitura)

| ID | Gravidade | Achado | Status |
|----|-----------|--------|--------|
| S-38 | Média | `StatusUI.Main.getNearest()` está implementado (percorre `ACS_WS.Doors`, atribui `nearest` e retorna), mas começa com `local DoorsFolder = ACS_WS:FindFirstChild("Doors")` e `if not DoorsFolder ... then return nil end`. `Workspace.ACS_WorkSpace` só tem `Client` e `Server`: a pasta `Doors` não existe, então todo botão de porta da HUD envia `nil` (interação de porta morta para o jogador legítimo). Confirmado por leitura e por inspeção do DataModel. | **Não corrigido** (fora do escopo; depende de decidir onde as portas devem morar) |
| S-39 | Baixa | `SegurarService.release` restaura `WalkSpeed = 16`/`JumpPower = 50` fixos, ignorando valores que o jogador tinha antes (ex.: velocidade de ACS/admin). | Não corrigido (cosmético de gameplay) |
| S-40 | Baixa | `Damage` continua confiando no cliente para o momento do tiro: com LOS, alcance e dano server-side, um cliente modificado ainda consegue invocar 20 acertos em rajada (token bucket) sem atirar. Mitigado, não eliminado. | Aceito como risco residual da arquitetura atual |
| S-41 | Info | O modo Lockpick (Mode 4) fica negado; como a HUD nunca mostra o botão (linha 379 só esconde), nenhuma funcionalidade legítima é perdida. | Aceito |

## Findings adiados (justificativa)

- **S-06 (DataStores, Alta):** dono é a Débora; instrução explícita de não mexer nesta rodada.
- **S-07 (anti-cheat inerte, Alta):** parcialmente tratado - o `CDA Revision AC` agora é log-only (seção acima); `AntiCheatClient` segue intocado porque outra equipe está construindo o anti-cheat novo.
- **S-08 (segredos/webhooks, Alta):** etapa coordenada; nada foi rotacionado nem removido.
- **S-09 (fuga da prisão, Alta):** depende de `MainMenuService`/`LoadingUI` (Beatriz) e de `ViagemRapidaEvent` (não listado nesta rodada). Recomendo corrigir junto com a revisão de prisão: bloquear respawn/teleporte/grab para quem está em `celaState`.
- **S-11 a S-24, S-25 a S-37:** não autorizados nesta rodada (assédio via Whizz/Suppression, relays ACS, granada, Equip, Torre, honeypots, PIX, compras, LoadingFinished, HD Admin, servidor privado, ViagemRapida, gate de Recrutamento, AcessId, ban temporário, Surrender, Drag, remotes órfãos, admin, detector de fly).

## Erros na documentação existente

- [[Autoridade do Servidor]] ainda diz que a prisão é "Server-authoritative"; a contenção continua escapável (S-09) mesmo após o patch de S-10.
- [[Vulnerabilidades Potenciais]] M-15 está confirmado: o botão Breach da HUD invoca o remote que dá kick.
- Nada novo contradito nesta rodada; os documentos 04/08 descreviam corretamente os contratos.

## Perguntas em aberto

1. `MAX_GUN_RANGE = 1500` studs é suficiente para os tiros legítimos mais longos do mapa? (ajustável em uma linha)
2. Anexos podem legitimamente aumentar o dano acima de 1,25x? Hoje o teto corta em 1,25x.
3. O Lockpick (Mode 4) deve existir? Hoje está negado e sem item/charge no jogo.
4. NPCs devem poder ser presos? Mantive o ramo Model para NPC Humanoid; posso removê-lo.
5. Qual é a política de uso do `Segurar` (rank, duração, alvo)? Fixei 12 studs/30 s/não-Civil.
6. Confirmar com a Débora a limpeza de dinheiro do `DEVTEST` já resgatado.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[RemoteEvents]] · [[Administração]] · [[07 - Segurança - Carla Bastos]]
