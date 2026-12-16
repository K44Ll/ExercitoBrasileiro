---
tags: [revisao, rodada-2, rede, correcao]
status: concluido
---

# Rede - Rodrigo Pinheiro (Rodada 2 - Correção)

## Resumo

- **Correção aplicada por mim:** N-14 em `ServerScriptService.TorreServer` (clamp de duração, rate limit, geração anti-loop-antigo, limpeza de conexões/tabelas). Verificado por compilação estática (`loadstring` → sintaxe OK) e snapshot por hash; sem playtest.
- **Resolvidos pelos donos durante a rodada (verificado no código atual):** N-01 (`Heist_HackSubmit` agora decide no servidor), N-05 (`DoorEvent` com `isValidDoor` + distância + rate limit), N-07 (dano com LoS, distância, teto, `DamageMod` clampado e `ACS_Settings` do servidor), N-08 (`SegurarService` exige tool, distância, time/patente).
- **Patches propostos (donos aplicam):** N-04, N-06, N-09, N-10, N-11, N-12, N-15, N-16, N-18 - e N-07 residual.
- **Matriz dos 51 remotes consolidada** abaixo; nenhuma correção necessária nos documentos [[RemoteEvents]]/[[RemoteFunctions]]/[[Protocolos]] (inventário estático já estava correto: 47 RE + 4 RF).
- Atenção: o DataModel continua sendo editado em paralelo; os patches citam o caminho e a âncora de texto, e foram escritos contra as versões com os hashes indicados.

## Placar dos findings

| ID | Título curto | Ação nesta rodada | Dono sugerido | Status |
|----|--------------|-------------------|---------------|--------|
| N-01 | Heist_HackSubmit confia no cliente | Dono reescreveu: palavra gerada no servidor, tentativa validada | Helena Economides | **Resolvido pelo dono (verificado)** |
| N-02 | Códigos replicados + DEVTEST | Patch: mover tabela ao servidor, remover DEVTEST | Helena Economides / dono do CodigosModule | Aberto - patch abaixo |
| N-03 | AntiCheatClient morto | Patch: remover script ou criar módulos | Carla Bastos | Aberto - patch abaixo |
| N-04 | Relays ACS sem validação | Patch de código | Rui Tavares (ACS) | Aberto - patch abaixo |
| N-05 | DoorEvent sem controle | Dono adicionou validação | Rui Tavares | **Resolvido pelo dono (verificado)** |
| N-06 | Breach sempre kicka | Patch de código | Rui Tavares | Aberto - patch abaixo |
| N-07 | Damage confia no cliente | Dono endureceu (LoS, teto, clamp) | Rui Tavares | **Resolvido pelo dono; residual em patch** |
| N-08 | SegurarEvent sem permissão | Dono adicionou tool/distância/time | Dono do SegurarService | **Resolvido pelo dono (verificado)** |
| N-09 | Whizz/Suppression mirando qualquer um | Patch de código | Rui Tavares | Aberto - patch abaixo |
| N-10 | Equip confia em Settings/Anim | Patch de código | Rui Tavares | Aberto - patch abaixo |
| N-11 | AcessId não é segredo | Patch multi-arquivo | Rui Tavares | Aberto - patch abaixo |
| N-12 | LoadingFinished sem debounce | Patch de código | Beatriz Vasconcelos | Aberto - patch abaixo |
| N-13 | SolicitarAlvo sem distância / NPC quebra cela | Dono reescreveu: distância 15, LoS, tipo | Dono do PrisaoServer | **Resolvido pelo dono (verificado)** |
| N-14 | TorreEvent Start sem clamp | **Corrigido por mim** | Rodrigo Pinheiro | **Corrigido e verificado** |
| N-15 | RestrictedTeams `[Gd]` ≠ `[GD]` | Patch de dados | Dono do PrivateServer.Config | Aberto - patch abaixo |
| N-16 | Webhook secreto replicado | Patch de arquitetura | Dono do PrivateServer.Config + Carla Bastos | Aberto - patch abaixo |
| N-17 | 2xMoney sem efeito | Observação de economia | Helena Economides | Aberto (fora do patch de rede) |
| N-18 | BuyJammer cobra antes de entregar | Patch de código | Helena Economides | Aberto - patch abaixo |
| N-19..N-32 | Órfãos, contratos, anti-cheat, segredos | Matriz/inventário abaixo | Vários | Abertos (baixa/info) |

## Correção aplicada: N-14 - TorreServer

**Local:** `ServerScriptService.TorreServer` (versão original 6475 chars; corrigida 7354 chars, hash de conteúdo 3846365176).
**Donos:** Rodrigo Pinheiro (Rede).

Edições aplicadas com `multi_edit` (7 hunks):

1. Constantes novas após `local courseEditing = {}`:
```lua
local MAX_TEST_DURATION = 180 -- segundos (maior prova oferecida pela UI: 130s)
local START_COOLDOWN = 5 -- segundos entre Starts do mesmo jogador
local lastStart = {}
```
2. Rate limit por jogador logo após resolver `courseData[cName]`:
```lua
        local now = os.clock()
        if lastStart[plr] and now - lastStart[plr] < START_COOLDOWN then return end
        lastStart[plr] = now
```
3. Validação e clamp da duração (era `if not duration then return end`):
```lua
        local duration = tonumber(value)
        if not duration or duration ~= duration then return end
        duration = math.clamp(math.floor(duration), 1, MAX_TEST_DURATION)
```
4. Geração por prova, para um loop antigo não sobrescrever a prova nova:
```lua
        data.generation = (data.generation or 0) + 1
        local generation = data.generation
```
5. Guarda da conexão `Touched` da geração:
```lua
                if not data.activeTest or data.generation ~= generation then return end
```
6. Loop e fechamento presos à geração, com desconexão do `Touched` no fim:
```lua
            while os.time() <= data.testEndTime and data.activeTest and data.generation == generation do
                ...
            end
            if data.activeTest and data.generation == generation then
                data.activeTest = false
                if data.fim then data.fim.Color = data.oldColor end
                if data.connectionFim then
                    data.connectionFim:Disconnect()
                    data.connectionFim = nil
                end
                updateSurfaceGui(data)
            end
```
7. Limpeza ao sair:
```lua
game.Players.PlayerRemoving:Connect(function(plr)
    lastStart[plr] = nil
    courseEditing[plr] = nil
end)
```

**Verificação:** releitura integral da fonte editada, `loadstring` no Studio retornou `SINTAXE OK` (sem executar), e o snapshot `game-source/ServerScriptService/TorreServer.lua` bate byte a byte com a fonte (7354:3846365176). Não rodei playtest (proibido).

---

## Patches propostos

> Formato: caminho → âncora → ANTES/DEPOIS. Reancorar pelo texto, pois os donos editaram os arquivos durante a rodada. Os trechos "ANTES" foram copiados das versões lidas nesta rodada.

### N-02 - Códigos de recompensa no cliente (`ReplicatedStorage.CodigosModule`)
Dono sugerido: Helena Economides / dono do CodigosModule.
```lua
-- ANTES (ReplicatedStorage/CodigosModule, ~linha 19)
CodigosModule.Codigos = {
	["BEMVINDO"] = { rewardType = "money", amount = 500, ... },
	["MILITAR100"] = { ... },
	["DEVTEST"] = { rewardType = 'money', amount = 10^9, description = "Teste de Dev" },
}

-- DEPOIS
-- 1) Mover a tabela `Codigos` para um ModuleScript em ServerScriptService (ex.: ServerScriptService.CodigosTabela),
--    mantendo em ReplicatedStorage apenas as funções utilitárias que o servidor usa.
-- 2) Remover `DEVTEST` ou gate por admin:
local function isAdmin(player)
	return table.find({416122579, 4315636604, 8162835602}, player.UserId) ~= nil
end
if data.adminOnly and not isAdmin(player) then
	codeResult:FireClient(player, false, "Codigo invalido!", "invalid")
	return
end
```

### N-03 - AntiCheatClient morto (`StarterPlayer.StarterPlayerScripts.AntiCheatClient`)
Dono sugerido: Carla Bastos.
```lua
-- ANTES (AntiCheatClient:7-8)
local AntiCheatConfig = require(ReplicatedStorage:WaitForChild("AntiCheatConfig") :: ModuleScript)
local AntiCheatRemote = require(ReplicatedStorage:WaitForChild("AntiCheatRemote") :: ModuleScript)

-- OPÇÃO A (remover): apagar o LocalScript inteiro - não existe AntiCheatConfig, AntiCheatRemote nem handler servidor.
-- OPÇÃO B (ativar): criar em ReplicatedStorage os dois ModuleScripts, um RemoteEvent servidor com rate limit
--   e validação dos campos (tipo string, tamanho máximo) e um handler que NUNCA banir por dados do cliente.
```

### N-04 - Relays ACS (`ServerScriptService.ACS_Server`, versão 40015:1915299263)
Dono sugerido: Rui Tavares (ACS), revisão de Carla Bastos.
```lua
-- ANTES (ACS_Server, linhas 398-404)
Evt.HitEffect.OnServerEvent:Connect(function(Player, Position, HitPart, Normal, Material, Settings)
	Evt.HitEffect:FireAllClients(Player, Position, HitPart, Normal, Material, Settings)
end)

Evt.GunStance.OnServerEvent:Connect(function(Player,stance,Data)
	Evt.GunStance:FireAllClients(Player,stance,Data)
end)

-- DEPOIS
Evt.HitEffect.OnServerEvent:Connect(function(Player, Position, HitPart, Normal, Material, Settings)
	if typeof(Position) ~= "Vector3" or typeof(Normal) ~= "Vector3" or typeof(HitPart) ~= "Instance"
		or typeof(Material) ~= "EnumItem" or type(Settings) ~= "table" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSHitEffect", 0.1) then return end
	Evt.HitEffect:FireAllClients(Player, Position, HitPart, Normal, Material, Settings)
end)

Evt.GunStance.OnServerEvent:Connect(function(Player,stance,Data)
	if type(stance) ~= "number" or type(Data) ~= "table" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSGunStance", 0.05) then return end
	Evt.GunStance:FireAllClients(Player,stance,Data)
end)
```
```lua
-- ANTES (ACS_Server, linha ~421, dentro de Evt.ServerBullet)
	Evt.ServerBullet:FireAllClients(Player,Origin,Direction,WeaponData,ModTable)

-- DEPOIS (inserir antes do FireAllClients)
	if typeof(Origin) ~= "Vector3" or typeof(Direction) ~= "Vector3"
		or type(WeaponData) ~= "table" or type(ModTable) ~= "table" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSServerBullet", 0.05) then return end
	Evt.ServerBullet:FireAllClients(Player,Origin,Direction,WeaponData,ModTable)
```
```lua
-- ANTES (ACS_Server, linhas 820-822)
Evt.Atirar.OnServerEvent:Connect(function(Player, Arma, Suppressor, FlashHider)
	Evt.Atirar:FireAllClients(Player, Arma, Suppressor, FlashHider)
end)

-- DEPOIS
Evt.Atirar.OnServerEvent:Connect(function(Player, Arma, Suppressor, FlashHider)
	if typeof(Arma) ~= "Instance" or not Arma:IsA("Tool") then return end
	if type(Suppressor) ~= "boolean" or type(FlashHider) ~= "boolean" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSAtirar", 0.05) then return end
	Evt.Atirar:FireAllClients(Player, Arma, Suppressor, FlashHider)
end)
```
```lua
-- ANTES (ACS_Server, linhas 868-874)
Evt.SVLaser.OnServerEvent:Connect(function(Player,Position,Modo,Cor,IRmode,Arma)
	Evt.SVLaser:FireAllClients(Player,Position,Modo,Cor,IRmode,Arma)
end)

Evt.SVFlash.OnServerEvent:Connect(function(Player,Arma,Mode)
	Evt.SVFlash:FireAllClients(Player,Arma,Mode)
end)

-- DEPOIS
Evt.SVLaser.OnServerEvent:Connect(function(Player,Position,Modo,Cor,IRmode,Arma)
	if Position ~= nil and typeof(Position) ~= "Vector3" then return end
	if Modo ~= 1 and Modo ~= 2 then return end
	if Cor ~= nil and typeof(Cor) ~= "Color3" then return end
	if typeof(IRmode) ~= "boolean" or typeof(Arma) ~= "Instance" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSSVLaser", 0.05) then return end
	Evt.SVLaser:FireAllClients(Player,Position,Modo,Cor,IRmode,Arma)
end)

Evt.SVFlash.OnServerEvent:Connect(function(Player,Arma,Mode)
	if typeof(Arma) ~= "Instance" or not Arma:IsA("Tool") then return end
	if type(Mode) ~= "boolean" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSSVFlash", 0.2) then return end
	Evt.SVFlash:FireAllClients(Player,Arma,Mode)
end)
```
```lua
-- ANTES (ACS_Server, linhas 816-818)
Evt.HeadRot.OnServerEvent:connect(function(Player, CF)
	Evt.HeadRot:FireAllClients(Player, CF)
end)

-- DEPOIS (não há emissor legítimo; opção segura)
Evt.HeadRot.OnServerEvent:connect(function(Player, CF)
	if typeof(CF) ~= "CFrame" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSHeadRot", 0.1) then return end
	Evt.HeadRot:FireAllClients(Player, CF)
end)
```

### N-06 - Breach sempre kicka (`ACS_Server:991-1004`)
Dono sugerido: Rui Tavares.
```lua
-- ANTES
Evt.Breach.OnServerInvoke = function(Player, ...)
	SendWebhook(Player, 'BREACH_REMOTE', 'Possível tentou criar Instance no jogo.', {
		{ ['name'] = '**Remote:**', ['value'] = Evt.Breach.Name, ['inline'] = true, },
		{ ['name'] = '**Argumentos:**', ['value'] = '```json\n' .. HttpService:JSONEncode({...}) .. '\n```', ['inline'] = true, }
	})
end

-- DEPOIS (mínimo: nunca kickar por um RF que a HUD legítima invoca)
Evt.Breach.OnServerInvoke = function(Player, ...)
	-- TODO: implementar breach autoritativo (dano à porta + consumo de BreachCharges) ou remover o botão da HUD.
	warn("[ACS] Breach invocado por", Player.Name)
	return nil
end
```
Complemento no cliente (`ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main`, botão Breach): remover o `Evt.Breach:InvokeServer(...)` ou ligar a uma implementação real.

### N-07 residual - `minDamageMod` do cliente (`ACS_Server:374-377`)
Dono sugerido: Rui Tavares.
```lua
-- ANTES
			local modTable = {
				DamageMod = math.clamp(tonumber(SKP_6 and SKP_6.DamageMod) or 1, 0, MAX_DAMAGE_MOD),
				minDamageMod = math.clamp(tonumber(SKP_6 and SKP_6.minDamageMod) or 1, 0, MAX_DAMAGE_MOD),
			}

-- DEPOIS (ModTable do cliente não deve influenciar o dano; usar os AttModules do servidor)
			local modTable = {
				DamageMod = 1,
				minDamageMod = 1,
			}
			-- Se os modificadores forem necessários, recalcular a partir dos anexos equipados no servidor.
```

### N-09 - Whizz/Suppression (`ACS_Server:824-830`)
Dono sugerido: Rui Tavares.
```lua
-- ANTES
Evt.Whizz.OnServerEvent:Connect(function(Player, Victim)
	Evt.Whizz:FireClient(Victim)
end)

Evt.Suppression.OnServerEvent:Connect(function(Player,Victim,Mode,Intensity,Time)
	Evt.Suppression:FireClient(Victim,Mode,Intensity,Time)
end)

-- DEPOIS
Evt.Whizz.OnServerEvent:Connect(function(Player, Victim)
	if typeof(Victim) ~= "Instance" or not Victim:IsA("Player") or Victim == Player then return end
	if not TextSafety.CheckRateLimit(Player, "ACSWhizz", 0.25) then return end
	Evt.Whizz:FireClient(Victim)
end)

Evt.Suppression.OnServerEvent:Connect(function(Player,Victim,Mode,Intensity,Time)
	if typeof(Victim) ~= "Instance" or not Victim:IsA("Player") or Victim == Player then return end
	if typeof(Mode) ~= "number" or typeof(Intensity) ~= "number" then return end
	if Time ~= nil and (type(Time) ~= "number" or Time ~= Time or Time < 0 or Time > 5) then return end
	if Mode == 2 and type(Time) ~= "number" then return end
	if not TextSafety.CheckRateLimit(Player, "ACSSuppression", 0.25) then return end
	Evt.Suppression:FireClient(Victim,Mode,Intensity,Time)
end)
```
> Observação: o cliente legítimo chama `Evt.Suppression:FireServer(plyr,1,nil,nil)` - por isso `Intensity`/`Time` nulos são aceitos; `Time` numérico é limitado a 5 s.

### N-10 - Equip (`ACS_Server:646-780`)
Dono sugerido: Rui Tavares.
```lua
-- ANTES (início do ramo Mode == 1)
	if Mode == 1 then
		local GunModel = GunModels:FindFirstChild(Arma.Name)

-- DEPOIS
	if Mode == 1 then
		if type(Settings) ~= "table" or type(Anim) ~= "table" then return end
		if typeof(Anim.SV_RightArmPos) ~= "CFrame" or typeof(Anim.SV_LeftArmPos) ~= "CFrame"
			or typeof(Anim.SV_GunPos) ~= "CFrame" then return end
		local settingsModule = Arma:FindFirstChild("ACS_Settings")
		if not settingsModule or not settingsModule:IsA("ModuleScript") then return end
		local serverSettings = require(settingsModule)
		for _, k in ipairs({"SightAtt", "BarrelAtt", "UnderBarrelAtt", "OtherAtt"}) do
			if Settings[k] ~= serverSettings[k] then return end
			if Settings[k] ~= "" and not AttModels:FindFirstChild(Settings[k]) then return end
		end
		local GunModel = GunModels:FindFirstChild(Arma.Name)
```

### N-11 - AcessId (`ACS_Server:36, 91-98` + `ACS_Framework:1456, 1669, 1833, 2516` + comparações em `Damage`/`Grenade`)
Dono sugerido: Rui Tavares (coordenar cliente e servidor).
```lua
-- ANTES (ACS_Server:36)
local ACS_0 		= HttpService:GenerateGUID(true)

-- DEPOIS
local ACS_SESSION = {} -- [Player] = token

-- ANTES (ACS_Server:91-98)
local function AccessID(SKP_0,SKP_1)
	if SKP_0.UserId ~= SKP_1 then
		SKP_0:kick("Exploit Protocol");
		...
	end;
	return ACS_0;
end;

-- DEPOIS
local function AccessID(SKP_0,SKP_1)
	if SKP_0.UserId ~= SKP_1 then
		SKP_0:kick("Exploit Protocol");
		warn(SKP_0.Name.." - Potential Exploiter! Case 0-A: Client Tried To Access Server Code");
		table.insert(_G.TempBannedPlayers, SKP_0);
		return nil;
	end;
	if not ACS_SESSION[SKP_0] then
		ACS_SESSION[SKP_0] = HttpService:GenerateGUID(true);
	end
	return ACS_SESSION[SKP_0];
end;
game.Players.PlayerRemoving:Connect(function(p) ACS_SESSION[p] = nil end)

-- ANTES (ACS_Server, comparações)
	if SKP_9 == (ACS_0.."-"..SKP_0.UserId) then
	if SKP_6 ~= (ACS_0.."-"..SKP_0.UserId) then

-- DEPOIS
	if SKP_9 == ACS_SESSION[SKP_0] then
	if SKP_6 ~= ACS_SESSION[SKP_0] then

-- ANTES (ACS_Framework, 4 ocorrências: 1456, 1669, 1833, 2516)
	local SKP_02 = SKP_01.."-"..plr.UserId

-- DEPOIS
	local SKP_02 = SKP_01
```
> Continuidade: o token continua recuperável pelo cliente (é devolvido a ele). O ganho é que ele é único por jogador/sessão e não compartilhável entre servidores; não substitui a validação real de dano.

### N-12 - LoadingFinished (`PatenteService:96`, `GamepassesService:90`)
Dono sugerido: Beatriz Vasconcelos (dono dos services) com Helena (Gamepasses).
```lua
-- ANTES (PatenteService)
	loadingFinished.OnServerEvent:Connect(function(plr)
		playerLoaded[plr.UserId] = true

-- DEPOIS
	loadingFinished.OnServerEvent:Connect(function(plr)
		if playerLoaded[plr.UserId] then return end
		playerLoaded[plr.UserId] = true
```
```lua
-- ANTES (GamepassesService)
	loadingFinished.OnServerEvent:Connect(function(plr)
		playerLoaded[plr.UserId] = true

-- DEPOIS
	loadingFinished.OnServerEvent:Connect(function(plr)
		if playerLoaded[plr.UserId] then return end
		playerLoaded[plr.UserId] = true
```

### N-13 - SolicitarAlvo / NPC (`PrisaoServer`) - RESOLVIDO PELO DONO
Dono sugerido: dono do PrisaoServer.
Verificado na versão atual (17967:3694025365): `MAX_PRISON_DISTANCE = 15`, `hasClearPath` (raycast), rejeição de personagem de jogador no ramo `Model`, exigência de `Humanoid` + raiz, e o ramo NPC tem loop próprio sem tocar `preso.UserId`/`LiberarPreso` (que agora só recebem Player). Sem patch necessário; resta só a observação de que o NPC preso não recebe HUD nem aviso de libertação (por design).

### N-15 / N-16 - `ReplicatedStorage.PrivateServer.Config`
Dono sugerido: dono do PrivateServer.Config + Carla Bastos.
```lua
-- ANTES (Config.RestrictedTeams)
	"[Gd] Graduados",

-- DEPOIS
	"[GD] Graduados", -- nome exato do time (LS.datime usa "[GD] Graduados")
```
```lua
-- ANTES (Config)
Config.TrainingWebhookUrl = "<segredo>"

-- DEPOIS
-- Remover a linha do módulo replicado. Criar ServerScriptService.PrivateServerSecrets (ModuleScript) com
-- TrainingWebhookUrl e trocar no PrivateServerService:
--   local Secrets = require(game.ServerScriptService.PrivateServerSecrets)
--   local deleteUrl = Secrets.TrainingWebhookUrl .. "/messages/" .. messageId
--   local sendUrl = Secrets.TrainingWebhookUrl .. "?wait=true"
```
> O valor real não é reproduzido neste relatório (regra de segredos).

### N-18 - `Heist_BuyJammer` (`HeistJoalheriaV2:369-382`, versão 13877:1045390093)
Dono sugerido: Helena Economides.
```lua
-- ANTES
r_BuyJammer.OnServerEvent:Connect(function(player)
	local eco = player:FindFirstChild("Economia")
	if eco then
		local money = eco:FindFirstChild("Dinheiro")
		if money and money.Value >= JAMMER_PRICE then
			money.Value = money.Value - JAMMER_PRICE
			local jammer = ServerStorage:FindFirstChild("Jammer")
			if jammer then
				jammer:Clone().Parent = player.Backpack
				r_Notification:FireClient(player, "Jammer Comprado!")
			end
		end
	end
end)

-- DEPOIS
r_BuyJammer.OnServerEvent:Connect(function(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then return end
	local jammer = ServerStorage:FindFirstChild("Jammer")
	if not jammer then return end
	local eco = player:FindFirstChild("Economia")
	local money = eco and eco:FindFirstChild("Dinheiro")
	if not money or money.Value < JAMMER_PRICE then return end
	money.Value = money.Value - JAMMER_PRICE
	jammer:Clone().Parent = backpack
	r_Notification:FireClient(player, "Jammer Comprado!")
end)
```

---

## Matriz de contrato dos 51 remotes

Legenda: C = cliente, S = servidor, → direção. "Validação atual" foi lida do código nesta rodada; "Alvo" é o contrato recomendado.

| # | Remote | Caminho | Emissor → Receptor | Args | Validação atual | Alvo |
|---|--------|---------|--------------------|------|-----------------|------|
| 1 | Atirar (RE) | ACS.Events | C→S, S→todos | Tool, bool, bool | nenhuma | tipo + rate 20 Hz |
| 2 | ServerBullet (RE) | ACS.Events | C→S, S→todos | Vector3, Vector3, table, table | filtra nan/inf | tipo + rate 20 Hz |
| 3 | HitEffect (RE) | ACS.Events | C→S, S→todos | Vector3, Instance, Vector3, Enum, table | nenhuma | tipo + rate 10 Hz |
| 4 | GunStance (RE) | ACS.Events | C→S, S→todos | number, table | nenhuma | tipo + rate 20 Hz |
| 5 | Stance (RE) | ACS.Events | C→S | number, -1/0/1 | personagem vivo + juntas | manter; ignorar 3º arg |
| 6 | SVLaser (RE) | ACS.Events | C→S, S→todos | Vector3?, 1/2, Color3?, bool, Tool | nenhuma | tipo + rate 20 Hz |
| 7 | SVFlash (RE) | ACS.Events | C→S, S→todos | Tool, bool | nenhuma | tipo + rate 5 Hz |
| 8 | HeadRot (RE) | ACS.Events | sem emissor → todos | CFrame | nenhuma | remover ou tipo + rate |
| 9 | Surrender (RE) | ACS.Events | C→S | Player? | personagem | só o próprio personagem |
| 10 | Whizz (RE) | ACS.Events | C→S, S→vítima | Player | nenhuma | Player válido ≠ autor + rate |
| 11 | Suppression (RE) | ACS.Events | C→S, S→vítima | Player, number, number?, number? | nenhuma | validar + clamp 5 s |
| 12 | Squad (RE) | ACS.Events | C→S | string, Color3 | whitelist + 30 s | manter (ignorar cor) |
| 13 | CombatLog (RE) | ACS.Events | S→C | table | /acslog autorizado | manter |
| 14 | Equip (RE) | ACS.Events | C→S | Tool, 1/2, table, table | nome da arma no personagem | validar Settings/Anim |
| 15 | Refil (RE) | ACS.Events | armadilha | Value, number | kick por webhook | remover |
| 16 | Grenade (RE) | ACS.Events | C→S | Tool, table, CFrame, Vector3, number, string | código + secureSettings + Type | manter + rate |
| 17 | DoorEvent (RE) | ACS.Events | C→S | Door, 1-4, string? | **novo:** isValidDoor + distância + 0,2 s | manter (ignorar Key) |
| 18 | Drag (RE) | ACS.Events | C→S | Player? | `Collapsed` nunca setado | escrever `Collapsed` + tipo |
| 19 | AcessId (RF) | ACS.Events | C→S→C | UserId → GUID | compara UserId | token por jogador |
| 20 | Damage (RF) | ACS.Events | C→S→C | Tool, Humanoid, number, 1/2/3, table, table, bool?, number?, string | **novo:** código + secureSettings + LoS + distância + teto | manter |
| 21 | Breach (RF) | ACS.Events | C→S→C | variádico | **kicka** | não kickar / implementar |
| 22 | Ok (RE) | Eventos | C (ACS_Framework) → S (CDA) | nenhum | nenhuma; `Banned` não existe | remover ou implementar |
| 23 | ID (RE) | Eventos | sem emissor → S (rádio) | string/number | dígitos ≤20 + 30 s | legado: remover |
| 24 | ArmarioEvent (RE) | Eventos | C↔S | action, dado / "Result", table | whitelist por time + 0,5 s | manter |
| 25 | AdminEvent (RE) | Eventos | C→S | cmd, alvo, extra? | admin + regex + whitelist + 30 s | manter |
| 26 | EnviarDevice (RE) | Eventos | C→S | "M"/"P"/"C" | whitelist | manter + rate |
| 27 | MainMenuEvent (RE) | Eventos | C→S | "Play" | "Play" + 4 s + `playerLoaded` | manter |
| 28 | SegurarEvent (RE) | Eventos | C→S | "Toggle", Player/Model | **novo:** tool + distância + time | manter |
| 29 | RadioAction (RE) | Eventos | C→S | action, valor | Play: dígitos + 30 s; demais sem rate | rate em todas |
| 30 | KillFeedEvent (RE) | Eventos | S→C | string RichText | só servidor emite | manter |
| 31 | ViagemRapidaEvent (RE) | Eventos | C→S | string destino | time + ExclusiveTeam + combate 15 s | manter + rate |
| 32 | AbreUIs (RE) | Eventos | sem referência | - | - | remover |
| 33 | JoalheriaAlarme (RE) | Eventos | sem referência | - | - | remover |
| 34 | Heist_HackStart (RE) | Eventos | S→C | () | só servidor | manter |
| 35 | Heist_HackSubmit (RE) | Eventos | C→S | string tentativa | **novo:** servidor decide | manter |
| 36 | Heist_BreakGlass (RE) | Eventos | sem referência | - | - | remover |
| 37 | Heist_BuyJammer (RE) | Eventos | C→S | () | saldo | cobrar após entrega |
| 38 | Heist_SellJewels (RE) | Eventos | C→S | () | atributo `Joias` do servidor | manter |
| 39 | Heist_Alarm (RE) | Eventos | S→C | bool | só servidor | manter |
| 40 | Heist_HUD (RE) | Eventos | S→C | tag, n? | só servidor | manter |
| 41 | Heist_Notification (RE) | Eventos | S→C | string | só servidor | manter |
| 42 | Heist_BuyFAL (RE) | Eventos | C→S | () | saldo + arma existente | manter |
| 43 | Check (RF) | Eventos | sem emissor, sem handler | desconhecido | - | remover |
| 44 | AbrirGUI (RE) | PrisaoRemotes | S→C | nome, userId | só servidor | manter (userId sem uso) |
| 45 | ConfirmarPrisao (RE) | PrisaoRemotes | C→S | motivo, minutos | oficial + filtro + 30 s + clamp 1-60 | manter |
| 46 | CancelarPrisao (RE) | PrisaoRemotes | C→S | () | oficial | manter |
| 47 | UpdateCountdown (RE) | PrisaoRemotes | S→C | tempo, motivo, oficial, cela | só servidor | manter |
| 48 | LiberarPreso (RE) | PrisaoRemotes | S→C | () | só servidor | validar Player |
| 49 | SolicitarAlvo (RE) | PrisaoRemotes | C→S | Player/Model | oficial + distância 15 + LoS + tipo | manter |
| 50 | LoadingFinished (RE) | RS raiz | C→S | () | nenhuma | debounce por jogador |
| 51 | TorreEvent (RE) | RS raiz | C↔S | ("Start", n) / ("OpenGui", nome) | **novo:** clamp 180 s + 5 s + geração | manter |

### Remotes criados em runtime (fora dos 51)

| Remote | Criado por | Emissor → Receptor | Args | Validação atual |
|--------|-----------|--------------------|------|-----------------|
| ResgataCode (RE) | CodigosService | C→S | string | tipo/tamanho + regex + 30 s |
| CodeResult (RE) | CodigosService | S→C | bool, string, string? | só servidor (cliente ignora o 3º) |
| CompraArmaKali (RE) | KaliShopService | **sem emissor** | string | preço whitelist + saldo |
| CompraArmaKaliResult (RE) | KaliShopService | S→C | bool, string | **sem consumidor** |
| RecrutamentoChatGate (RF) | RecrutamentoChatService | C→S | number | inteiro 1-70 + tool + 30 s |
| CreateServer (RF) | PrivateServerService | C→S | table? | cooldown + time + TrainingTypes |
| JoinServer (RF) | PrivateServerService | C→S | string | string ≤20 + cooldown + MemoryStore |
| Knit MoneyService.RF.SendPix (RF) | Knit/comm | C→S | string, number | tipo + NaN/inf + nome + saldo + 30 s |

## Erros/observações novos ao reler o que mudou

1. `ACS_Server.secureSettings` (linha ~119) ainda faz `Gun:FindFirstChild` antes de `if not Gun`; se `Gun` for nil o handler erra em vez de retornar. Baixa.
2. `ACS_Server.Damage`: o caminho de auto-dano (`SKP_7`) usa `SKP_8` do cliente (`TakeDamage(math.max(SKP_8, 0))`) - só afeta o próprio autor. Info.
3. `ACS_Server.hasLineOfSight` verifica obstrução, mas não que a mira do atacante estava na vítima; um cliente pode ferir qualquer vítima visível e próxima. Residual do N-07.
4. `TorreServer` corrigido: sem erros novos na releitura; `loadstring` compilou sem erro.
5. A edição concorrente continua: `ACS_Server` 34867→40015, `HeistJoalheriaV2` 12331→13877, `SegurarService` 5385→6782, `ACS_Framework` também mudou. Patches devem ser reancorados pelo texto.

## Snapshot atualizado

- `game-source/ServerScriptService/TorreServer.lua` - versão corrigida, verificada por hash (7354:3846365176) contra a fonte no Studio.
- Snapshots da Rodada 1 preservados (versões anteriores aos patches dos donos).

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Protocolos]] · [[Comunicação Cliente-Servidor]] · [[08 - Rede - Rodrigo Pinheiro]]
