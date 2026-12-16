local HttpService 	= game:GetService("HttpService")
local PhysicsService= game:GetService("PhysicsService")
local TS 			= game:GetService('TweenService')
local Debris 		= game:GetService("Debris")
local PhysicsService= game:GetService("PhysicsService")
local Run 			= game:GetService("RunService")
local RS 			= game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local plr 			= game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local TextSafety		= require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

-- [ANTI-CHEAT] Runtime compartilhado: quando presente, o guard vira o dono
-- das conexoes dos remotes abaixo; sem ele, o caminho antigo continua.
local ACRuntime = nil
do
	local antiCheat = game:GetService("ServerScriptService"):FindFirstChild("AntiCheat")
	local src = antiCheat and antiCheat:FindFirstChild("src")
	local module = src and src:FindFirstChild("ACRuntime")
	if module then
		local ok, result = pcall(require, module)
		if ok then ACRuntime = result end
	end
end

local function bindRemote(key, remote, handler, isFunction)
	if ACRuntime then
		if isFunction then
			ACRuntime.bindFunction(key, remote, handler)
		else
			ACRuntime.bindEvent(key, remote, handler)
		end
	elseif isFunction then
		remote.OnServerInvoke = handler
	else
		remote.OnServerEvent:Connect(handler)
	end
end

local ACS_Workspace = workspace:WaitForChild("ACS_WorkSpace")
local Engine 		= RS:WaitForChild("ACS_Engine")
local Evt 			= Engine:WaitForChild("Events")
local Mods 			= Engine:WaitForChild("Modules")
local ArmModel 		= Engine:WaitForChild("ArmModel")
local GunModels 	= Engine:WaitForChild("GunModels")
local SVGunModels 	= Engine:WaitForChild("GrenadeModels")
local HUDs 			= Engine:WaitForChild("HUD")
local AttModels 	= Engine:WaitForChild("AttModels")
local AttModules  	= Engine:WaitForChild("AttModules")
local Rules			= Engine:WaitForChild("GameRules")

local gameRules		= require(Rules:WaitForChild("Config"))
local CombatLog		= require(Rules:WaitForChild("CombatLog"))
local SpringMod 	= require(Mods:WaitForChild("Spring"))
local HitMod 		= require(Mods:WaitForChild("Hitmarker"))
local Ultil			= require(Mods:WaitForChild("Utilities"))
local Ragdoll		= require(Mods:WaitForChild("Ragdoll"))

local WebhookModule = require(script:WaitForChild('Webhook', 95))
local KickMessage 	= require(script:WaitForChild('kick_message', 95))
local ServerSecrets = require(game:GetService("ServerScriptService"):WaitForChild("ServerSecrets"))

local Webhook 		= WebhookModule.new(ServerSecrets.WebhookUrl)
local ACS_0 		= HttpService:GenerateGUID(true)
local Backup 		= 0

local VectorFilters = {
	'nan',
	'inf'
}

_G.TempBannedPlayers = {} --Local ban list

local Explosion = {"287390459"; "287390954"; "287391087"; "287391197"; "287391361"; "287391499"; "287391567";}
local CD_WEBHOOK = {}
local LogDamage = {}
-----------------------------------------------------------------

game.StarterPlayer.CharacterWalkSpeed = gameRules.NormalWalkSpeed

local function SendWebhook(Player, Reason, Description, Fields)
	if Reason == 'REFIL_REMOTE' then return end -- [FECHAMENTO] ack de munição legítimo não deve expulsar
	Player:Kick(KickMessage[Reason] or '?/?/?')
	if not CD_WEBHOOK[Player.UserId] then
		CD_WEBHOOK[Player.UserId] = true
		task.delay(0.8, function() CD_WEBHOOK[Player.UserId] = nil end)
		return Webhook:Post({
			['embeds'] = {
				{
					['title'] = ('%s (%d)'):format(Player.Name, Player.UserId),
					['color'] = 16737894,
					['description'] = Description or 'NIL',
					['url'] = 'https://roblox.com/users/'..Player.UserId..'/profile',
					['fields'] = Fields,
					['thumbnail'] = {
						['url'] = "https://www.roblox.com/headshot-thumbnail/image?userId=" .. Player.UserId.."&width=420&height=420&format=png"
					},
					['footer'] = {
						['text'] = '- CDA AC REVISION ACS',
					}
				}
			}
		})
	end
end

local function getLog(player)
	if not LogDamage[player] then LogDamage[player] = {} end
	local Counts = 0;
	local Ticks = {};
	for i,v in next, LogDamage[player] do
		if v[1] then
			Counts += 1
			table.insert(Ticks, v[2])
		end
	end
	return Counts, Ticks
end

local function AccessID(SKP_0,SKP_1)
	if SKP_0.UserId ~= SKP_1 then
		SKP_0:kick("Exploit Protocol");
		warn(SKP_0.Name.." - Potential Exploiter! Case 0-A: Client Tried To Access Server Code");
		table.insert(_G.TempBannedPlayers, SKP_0);
	end;
	return ACS_0;
end;

Evt.AcessId.OnServerInvoke = AccessID

--Glenn's Anti-Exploit System (GAE for short). This code is very ugly, but does job done
local function compareTables(arr1, arr2)
	if	arr1.gunName==arr2.gunName 				and 
		arr1.Type==arr2.Type 					and
		arr1.ShootRate==arr2.ShootRate 			and
		arr1.Bullets==arr2.Bullets				and
		arr1.LimbDamage[1]==arr2.LimbDamage[1]	and
		arr1.LimbDamage[2]==arr2.LimbDamage[2]	and
		arr1.TorsoDamage[1]==arr2.TorsoDamage[1]and
		arr1.TorsoDamage[2]==arr2.TorsoDamage[2]and
		arr1.HeadDamage[1]==arr2.HeadDamage[1]	and
		arr1.HeadDamage[2]==arr2.HeadDamage[2]
	then return true; end;
	return false;
end;

local function secureSettings(Player,Gun,Module)
	local PreNewModule = Gun:FindFirstChild("ACS_Settings");
	if not Gun or not PreNewModule then
		Player:kick("Exploit Protocol");
		warn(Player.Name.." - Potential Exploiter! Case 2: Missing Gun And Module")	;
		return false;
	end;

	local NewModule = require(PreNewModule);
	if (compareTables(Module, NewModule) == false) then
		Player:kick("Exploit Protocol");
		warn(Player.Name.." - Potential Exploiter! Case 4: Exploiting Gun Stats")	;
		table.insert(_G.TempBannedPlayers, Player);
		return false;
	end;
	return true;
end;

-- [SEGURANCA] Linha de visão server-side: bloqueia dano através de paredes.
local function hasLineOfSight(attackerChar, victimChar)
	local originPart = attackerChar and (attackerChar:FindFirstChild("Head") or attackerChar:FindFirstChild("HumanoidRootPart"))
	local targetRoot = victimChar and victimChar:FindFirstChild("HumanoidRootPart")
	if not originPart or not targetRoot then return false end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local ignore = { attackerChar, victimChar, ACS_Workspace }
	local hdAdmin = workspace:FindFirstChild("HD Admin")
	if hdAdmin then table.insert(ignore, hdAdmin) end
	params.FilterDescendantsInstances = ignore

	local origin = originPart.Position
	local target = targetRoot.Position
	local dir = target - origin
	if dir.Magnitude < 0.1 then return true end

	for _ = 1, 8 do
		if dir.Magnitude < 0.1 then return true end
		local result = workspace:Raycast(origin, dir, params)
		if not result then return true end
		local inst = result.Instance
		local name = inst.Name
		local parentName = inst.Parent and inst.Parent.Name or ""
		if name == "Glass" or name == "Ignorable" or name == "Ignore" or parentName == "Top" or parentName == "Helmet" or parentName == "Vest" or parentName == "Chest" or parentName == "Waist" or parentName == "Back" or parentName == "Belt" then
			table.insert(ignore, inst)
			params.FilterDescendantsInstances = ignore
			origin = result.Position + dir.Unit * 0.05
			dir = target - origin
		else
			return false
		end
	end
	return false
end

local MAX_GUN_RANGE = 1500
local MAX_MELEE_RANGE = 15
local MAX_DAMAGE_MOD = 1.25

-- [SEGURANCA] token bucket por jogador: limita a rajada de chamadas de dano.
local damageBuckets = {}
local LastShot = {}
local relayBuckets = {}
local function allowRelay(player, name, maxPerSec, burst)
	local now = os.clock()
	local byName = relayBuckets[player]
	if not byName then
		byName = {}
		relayBuckets[player] = byName
	end
	local bucket = byName[name]
	if not bucket then
		bucket = { tokens = burst, last = now }
		byName[name] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * maxPerSec)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end
local function allowDamageSpike(player)
	local now = os.clock()
	local bucket = damageBuckets[player]
	if not bucket then
		bucket = { tokens = 20, last = now }
		damageBuckets[player] = bucket
	end
	bucket.tokens = math.min(20, bucket.tokens + (now - bucket.last) * 12)
	bucket.last = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function CalculateDMG(SKP_0, SKP_1, SKP_2, SKP_4, SKP_5, SKP_6)

	local skp_0	= plr:GetPlayerFromCharacter(SKP_1.Parent) or nil
	local skp_1 = 0
	local skp_2 = SKP_5.MinDamage * SKP_6.minDamageMod

	if SKP_4 == 1 then
		local skp_3 = math.random(SKP_5.HeadDamage[1], SKP_5.HeadDamage[2])
		skp_1 = math.max(skp_2 ,(skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)
	elseif SKP_4 == 2 then
		local skp_3 = math.random(SKP_5.TorsoDamage[1], SKP_5.TorsoDamage[2])
		skp_1 = math.max(skp_2 ,(skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)
	else
		local skp_3 = math.random(SKP_5.LimbDamage[1], SKP_5.LimbDamage[2])
		skp_1 = math.max(skp_2 ,(skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)
	end

	-- [SEGURANCA] teto de dano por acerto, baseado nos dados do servidor.
	local maxHit = math.max(SKP_5.HeadDamage[2] or 0, SKP_5.TorsoDamage[2] or 0, SKP_5.LimbDamage[2] or 0) * MAX_DAMAGE_MOD
	skp_1 = math.clamp(skp_1, 0, maxHit)

	if SKP_1.Parent:FindFirstChild("ACS_Client") and not SKP_5.IgnoreProtection then

		local skp_4 = SKP_1.Parent.ACS_Client.Protecao.VestProtect
		local skp_5 = SKP_1.Parent.ACS_Client.Protecao.HelmetProtect

		if SKP_4 == 1 then
			if SKP_5.BulletPenetration < skp_5.Value  then
				skp_1 = math.max(.5 ,skp_1 * (SKP_5.BulletPenetration/skp_5.Value))
			end
		else
			if SKP_5.BulletPenetration < skp_4.Value  then
				skp_1 = math.max(.5 ,skp_1 * (SKP_5.BulletPenetration/skp_4.Value))
			end
		end
	end		

	if skp_0 then
		if skp_0.Team ~= nil and skp_0.Team == SKP_0.Team then
			if not gameRules.TeamKill then return; end;
			skp_1 = skp_1 * gameRules.TeamDmgMult
		end
		local skp_t    = Instance.new("ObjectValue")
		skp_t.Name    = "creator"
		skp_t.Value    = SKP_0
		skp_t.Parent= SKP_1
		game.Debris:AddItem(skp_t, 1)
		SKP_1:TakeDamage(skp_1)
		return;
	end

	local skp_t	= Instance.new("ObjectValue")
	skp_t.Name	= "creator"
	skp_t.Value	= SKP_0
	skp_t.Parent= SKP_1
	game.Debris:AddItem(skp_t, 1)

	SKP_1:TakeDamage(skp_1)
	return;
end

local function Damage(SKP_0, SKP_1, SKP_2, SKP_3, SKP_4, SKP_5, SKP_6, SKP_7, SKP_8, SKP_9)
	if not SKP_0 or not SKP_0.Character then return; end;
	if not SKP_0.Character:FindFirstChild("Humanoid") or SKP_0.Character.Humanoid.Health <= 0 then return; end;

	-- [SEGURANCA] auto-dano (fall damage): sem vítima, caminho separado.
	if SKP_7 then
		local selfDamage = tonumber(SKP_8)
		if selfDamage and selfDamage > 0 then
			SKP_0.Character.Humanoid:TakeDamage(math.clamp(selfDamage, 0, 100))
		end
		return
	end

	-- [SEGURANCA] valida a vítima antes de qualquer indexação.
	if not SKP_1 or not SKP_2 then return end
	if typeof(SKP_1) ~= "Instance" or not SKP_1:IsA("Tool") then return end
	if typeof(SKP_2) ~= "Instance" or not SKP_2:IsA("Humanoid") then return end
	local victimChar = SKP_2.Parent
	if not victimChar or not victimChar:IsA("Model") or victimChar == SKP_0.Character then return end
	local victimRoot = victimChar:FindFirstChild("HumanoidRootPart")
	if not victimRoot or SKP_2.Health <= 0 then return end
	local attackerRoot = SKP_0.Character:FindFirstChild("HumanoidRootPart") or SKP_0.Character:FindFirstChild("Head")
	if not attackerRoot then return end

	if not LogDamage[SKP_0] then LogDamage[SKP_0] = {} end;
	local RNG = Random.new()
	local WEAPON_NAME = SKP_1.Name
	local OWNER_TOOL = (SKP_1:FindFirstChild('owner') and SKP_1:FindFirstChild('owner').Value) or 'UNKNOWN'
	local origPlayer = plr:GetPlayerFromCharacter(victimChar)
	local function notif()
		if OWNER_TOOL == SKP_0.Name then return end
		SendWebhook(SKP_0, 'DAMAGE_TRY_REMOTE', 'O ' .. SKP_0.Name.. ' tentou damage com arma não confirmado pelo servidor.', {
			{
				['name'] = '**Remote:**',
				['value'] = Evt.Damage.Name,
				['inline'] = true,
			},
			{
				['name'] = '**Arma/Owner:**',
				['value'] = tostring(WEAPON_NAME) .. ' (' .. tostring(OWNER_TOOL) .. ')',
				['inline'] = true,
			}
		})
	end
	if SKP_1 == nil then
		notif()
		return
	elseif SKP_1 ~= nil and not SKP_0.Character:FindFirstChild(SKP_1.Name) then
		notif()
		return
	end
	local _Tick = tick()
	if SKP_9 == (ACS_0.."-"..SKP_0.UserId) then
		coroutine.resume(coroutine.create(function()
			if not origPlayer then return end
			local Counts, Ticks = getLog(SKP_0)
			if Counts > 4 then
				SendWebhook(SKP_0, 'DAMAGE_REMOTE', 'O ' .. SKP_0.Name.. ' tentou dar kill all.', {
					{
						['name'] = '**Remote:**',
						['value'] = Evt.Damage.Name,
						['inline'] = true,
					},
					{
						['name'] = '**Arma/Owner:**',
						['value'] = tostring(WEAPON_NAME) .. ' (' .. OWNER_TOOL .. ')',
						['inline'] = true,
					},
					{
						['name'] = '**Pontos (Tentativa por kills/ms):**',
						['value'] = tostring(Counts) .. ' [' .. table.concat(Ticks, ',') .. ']',
						['inline'] = true,
					}
				})
				LogDamage[SKP_0] = nil
				return
			elseif not LogDamage[SKP_0][origPlayer] then
				LogDamage[SKP_0][origPlayer] = {true, tick()-_Tick}
				task.wait(RNG:NextNumber(0.3, 0.5))
				LogDamage[SKP_0][origPlayer] = nil
			end
		end))
		if SKP_7 then
			SKP_0.Character.Humanoid:TakeDamage(math.max(SKP_8, 0))
			return;
		end

		if SKP_1 then
			local okSecure, skp_0 = pcall(secureSettings, SKP_0, SKP_1, SKP_5)
			if not okSecure or not skp_0 or not SKP_2 then return; end;

			-- [SEGURANCA] usa os dados do servidor e limita os modificadores do cliente.
			local serverData = SKP_5
			local settingsModule = SKP_1:FindFirstChild("ACS_Settings")
			if settingsModule and settingsModule:IsA("ModuleScript") then
				local ok, data = pcall(require, settingsModule)
				if ok and type(data) == "table" then serverData = data end
			end

			local distance = (attackerRoot.Position - victimRoot.Position).Magnitude
			local maxRange = (serverData.Type == "Melee") and MAX_MELEE_RANGE or MAX_GUN_RANGE
			if distance > maxRange then return end
			if not hasLineOfSight(SKP_0.Character, victimChar) then return end
			if not allowDamageSpike(SKP_0) then return end
			local now = os.clock()
			local shootRate = tonumber(serverData.ShootRate) or 0
			local cadence = shootRate > 0 and (60 / shootRate) * 0.85 or 0.1
			if LastShot[SKP_0] and now - LastShot[SKP_0] < cadence then return end
			LastShot[SKP_0] = now

			local modTable = {
				DamageMod = math.clamp(tonumber(SKP_6 and SKP_6.DamageMod) or 1, 0, MAX_DAMAGE_MOD),
				minDamageMod = math.clamp(tonumber(SKP_6 and SKP_6.minDamageMod) or 1, 0, MAX_DAMAGE_MOD),
			}
			local zone = SKP_4
			if zone ~= 1 and zone ~= 2 and zone ~= 3 then zone = 3 end

			CalculateDMG(SKP_0, SKP_2, distance, zone, serverData, modTable)
			return;
		end

		SKP_0:kick("Exploit Protocol")
		warn(SKP_0.Name.." - Potential Exploiter! Case 1: Tried To Access Damage Event")
		table.insert(_G.TempBannedPlayers, SKP_0)
		return;
	end
	SKP_0:kick("Exploit Protocol")
	warn(SKP_0.Name.." - Potential Exploiter! Case 0-B: Wrong Permission Code")
	table.insert(_G.TempBannedPlayers, SKP_0)
	return;
end

bindRemote("acs.damage", Evt.Damage, Damage, true)

local function handleHitEffect(Player, Position, HitPart, Normal, Material, Settings)
	if not allowRelay(Player, "HitEffect", 25, 50) then return end
	-- [FECHAMENTO] valida antes de retransmitir e nunca repassa Settings do cliente.
	if typeof(Position) ~= "Vector3" or typeof(Normal) ~= "Vector3" then return end
	if Position ~= Position or Normal ~= Normal then return end -- NaN
	if Position.Magnitude == math.huge or Normal.Magnitude == math.huge then return end -- inf
	if typeof(HitPart) ~= "Instance" or not HitPart:IsA("BasePart") or not HitPart:IsDescendantOf(workspace) then return end
	if Material ~= nil and typeof(Material) ~= "EnumItem" then return end
	local attacker = Player.Character
	if not attacker or not attacker:FindFirstChild("HumanoidRootPart") then return end
	if (HitPart.Position - attacker.HumanoidRootPart.Position).Magnitude > MAX_GUN_RANGE then return end
	Evt.HitEffect:FireAllClients(Player, Position, HitPart, Normal, Material, {CanBreachDoor = false})
end
bindRemote("acs.hitEffect", Evt.HitEffect, handleHitEffect)

Evt.GunStance.OnServerEvent:Connect(function(Player,stance,Data)
	if not allowRelay(Player, "GunStance", 15, 30) then return end
	Evt.GunStance:FireAllClients(Player,stance,Data)
end)

local function handleServerBullet(Player,Origin,Direction,WeaponData,ModTable)
	if not allowRelay(Player, "ServerBullet", 15, 30) then return end
	-- [FECHAMENTO] valida tipos e finitude antes do filtro de string.
	if typeof(Origin) ~= "Vector3" or typeof(Direction) ~= "Vector3" then return end
	if Origin ~= Origin or Direction ~= Direction then return end -- NaN
	if Origin.Magnitude == math.huge or Direction.Magnitude == math.huge then return end -- inf
	-- this is trash i know
	local _origin = string.lower(tostring(Origin))
	local _direction = string.lower(tostring(Direction))
	for i,v in next, VectorFilters do
		if string.find(_origin, v) or string.find(_direction, v) then
			SendWebhook(Player, 'SVBULLET_REMOTE', 'O ' .. Player.Name.. ' tentou crashar server.', {
				{
					['name'] = '**Remote:**',
					['value'] = Evt.Damage.Name,
					['inline'] = true,
				},
			})
			return
		end
	end
	Evt.ServerBullet:FireAllClients(Player,Origin,Direction,WeaponData,ModTable)
end
bindRemote("acs.serverBullet", Evt.ServerBullet, handleServerBullet)


local function handleStance(Player, Stance, Virar)
	if not TextSafety.CheckRateLimit(Player, "ACSStance", 0.05) then return; end; --// limita spam de tweens

	if not Player or not Player.Character then return; end; --// Player or Character doesn't exist
	if not Player.Character:FindFirstChild("Humanoid") or Player.Character.Humanoid.Health <= 0 then return; end; --// Player is dead

	local ACS_Client= Player.Character:FindFirstChild("ACS_Client")
	if not ACS_Client then return; end;

	local Torso 	= Player.Character:FindFirstChild("Torso")
	local RootPart 	= Player.Character:FindFirstChild("HumanoidRootPart")

	if not Torso or not RootPart then return; end; --// Essential bodyparts doesn't exist in this character

	local RootJoint = RootPart:FindFirstChild("RootJoint")
	local RS 		= Torso:FindFirstChild("Right Shoulder")
	local LS 		= Torso:FindFirstChild("Left Shoulder")
	local RH 		= Torso:FindFirstChild("Right Hip")
	local LH 		= Torso:FindFirstChild("Left Hip")

	if not RootJoint or not RS or not LS or not RH or not LH then return; end; --// Joints doesn't exist

	if Stance == 2 then
		TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(0,1.5,2.45) * CFrame.Angles(math.rad(0),math.rad(0),math.rad(180))} ):Play()
		TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,1,0)* CFrame.Angles(math.rad(-5),math.rad(90),math.rad(0))} ):Play()
		TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,1,0)* CFrame.Angles(math.rad(-5),math.rad(-90),math.rad(0))} ):Play()
	end
	if Virar == 1 then
		if Stance == 0 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(-1,-0,0) * CFrame.Angles(math.rad(-90),math.rad(-15),math.rad(-180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,1,0)* CFrame.Angles(math.rad(0),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,1,0)* CFrame.Angles(math.rad(0),math.rad(-90),math.rad(0))} ):Play()

		elseif Stance == 1 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(-1,.75,0.25)* CFrame.Angles(math.rad(-80),math.rad(-15),math.rad(-180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(-90),math.rad(0))} ):Play()

		end
	elseif Virar == -1 then
		if Stance == 0 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(1,0,0) * CFrame.Angles(math.rad(-90),math.rad(15),math.rad(180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,1,0)* CFrame.Angles(math.rad(0),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,1,0)* CFrame.Angles(math.rad(0),math.rad(-90),math.rad(0))} ):Play()

		elseif Stance == 1 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(1,.75,0.25)* CFrame.Angles(math.rad(-80),math.rad(15),math.rad(180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(-90),math.rad(0))} ):Play()
		end
	elseif Virar == 0 then
		if Stance == 0 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(0,0,0)* CFrame.Angles(math.rad(-90),math.rad(0),math.rad(180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,1,0)* CFrame.Angles(math.rad(0),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,1,0)* CFrame.Angles(math.rad(0),math.rad(-90),math.rad(0))} ):Play()

		elseif Stance == 1 then
			TS:Create(RootJoint, TweenInfo.new(.3), {C1 = CFrame.new(0,1,0.25)* CFrame.Angles(math.rad(-80),math.rad(0),math.rad(180))} ):Play()
			TS:Create(RH, TweenInfo.new(.3), {C1 = CFrame.new(.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(90),math.rad(0))} ):Play()
			TS:Create(LH, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0,0.4)* CFrame.Angles(math.rad(20),math.rad(-90),math.rad(0))} ):Play()
		end
	end

	if ACS_Client:GetAttribute("Surrender") then
		TS:Create(RS, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0.95,0)* CFrame.Angles(math.rad(-175),math.rad(90),math.rad(0))} ):Play()
		TS:Create(LS, TweenInfo.new(.3), {C1 = CFrame.new(.5,0.95,0)* CFrame.Angles(math.rad(-175),math.rad(-90),math.rad(0))} ):Play()
	elseif Stance == 2 then
		TS:Create(RS, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0.95,0)* CFrame.Angles(math.rad(-175),math.rad(90),math.rad(0))} ):Play()
		TS:Create(LS, TweenInfo.new(.3), {C1 = CFrame.new(.5,0.95,0)* CFrame.Angles(math.rad(-175),math.rad(-90),math.rad(0))} ):Play()
	else
		--p1.CFrame:inverse() * p2.CFrame
		TS:Create(RS, TweenInfo.new(.3), {C1 = CFrame.new(-.5,0.5,0)* CFrame.Angles(math.rad(0),math.rad(90),math.rad(0))} ):Play()
		TS:Create(LS, TweenInfo.new(.3), {C1 = CFrame.new(.5,0.5,0)* CFrame.Angles(math.rad(0),math.rad(-90),math.rad(0))} ):Play()
	end

end
bindRemote("acs.stance", Evt.Stance, handleStance)

Evt.Surrender.OnServerEvent:Connect(function(Player,Victim)
	if not Player or not Player.Character then return; end;

	local PClient 	= nil
	-- [FECHAMENTO] Só o próprio jogador altera a própria rendição; o menu "Liberar" não age mais em outro.
	if Victim ~= nil and Victim ~= Player then return end

	PClient = Player.Character:FindFirstChild("ACS_Client")
	if not PClient then return; end;

	if not PClient:GetAttribute("Surrender") then
		PClient:SetAttribute("Surrender",true)
	end
end)

Evt.Grenade.OnServerEvent:Connect(function(SKP_0, SKP_1, SKP_2, SKP_3, SKP_4, SKP_5, SKP_6)
	if not SKP_0 or not SKP_0.Character then return; end;
	if not SKP_0.Character:FindFirstChild("Humanoid") or SKP_0.Character.Humanoid.Health <= 0 then return; end;

	if SKP_6 ~= (ACS_0.."-"..SKP_0.UserId) then
		SKP_0:kick("Exploit Protocol")
		warn(SKP_0.Name.." - Potential Exploiter! Case 0-B: Wrong Permission Code")
		table.insert(_G.TempBannedPlayers, SKP_0)
		return;
	end

	if not SKP_1 or not SKP_2 then
		SKP_0:kick("Exploit Protocol")
		warn(SKP_0.Name.." - Potential Exploiter! Case 3: Tried To Access Grenade Event")
		return;
	end

	local skp_0 = secureSettings(SKP_0, SKP_1, SKP_2)
	if not skp_0 or SKP_2.Type ~= "Grenade" then return; end;

	if not SVGunModels:FindFirstChild(SKP_2.gunName) then warn("ACS_Server Couldn't Find "..SKP_2.gunName.." In Grenade Model Folder"); return; end;

	local skp_0 = SVGunModels[SKP_2.gunName]:Clone()

	for SKP_Arg0, SKP_Arg1 in pairs(SKP_0.Character:GetChildren()) do
		if not SKP_Arg1:IsA('BasePart') then continue; end;
		local skp_1 = Instance.new("NoCollisionConstraint")
		skp_1.Parent= skp_0
		skp_1.Part0 = skp_0.PrimaryPart
		skp_1.Part1 = SKP_Arg1
	end

	local skp_1	= Instance.new("ObjectValue")
	skp_1.Name	= "creator"
	skp_1.Value	= SKP_0
	skp_1.Parent= skp_0.PrimaryPart

	skp_0.Parent 	= ACS_Workspace.Server
	skp_0.PrimaryPart.CFrame = SKP_3
	skp_0.PrimaryPart:ApplyImpulse(SKP_4 * SKP_5 * skp_0.PrimaryPart:GetMass())
	skp_0.PrimaryPart:SetNetworkOwner(nil)
	skp_0.PrimaryPart.Damage.Disabled = false

	SKP_1:Destroy()
end)

function loadAttachment(weapon,WeaponData)
	if not weapon or not WeaponData or not weapon:FindFirstChild("Nodes") then return; end;
	--load sight Att
	if weapon.Nodes:FindFirstChild("Sight") and WeaponData.SightAtt ~= "" then

		local SightAtt = AttModels[WeaponData.SightAtt]:Clone()
		SightAtt.Parent = weapon
		SightAtt:SetPrimaryPartCFrame(weapon.Nodes.Sight.CFrame)

		for index, key in pairs(weapon:GetChildren()) do
			if not key:IsA('BasePart') or key.Name ~= "IS" then continue; end;
			key.Transparency = 1
		end

		for index, key in pairs(SightAtt:GetChildren()) do
			if key.Name == "SightMark" or key.Name == "Main" then key:Destroy(); continue; end;
			if not key:IsA('BasePart') then continue; end;
			Ultil.Weld(weapon:WaitForChild("Handle"), key )
			key.Anchored = false
			key.CanCollide = false
		end

	end

	--load Barrel Att
	if weapon.Nodes:FindFirstChild("Barrel") and WeaponData.BarrelAtt ~= "" then

		local BarrelAtt = AttModels[WeaponData.BarrelAtt]:Clone()
		BarrelAtt.Parent = weapon
		BarrelAtt:SetPrimaryPartCFrame(weapon.Nodes.Barrel.CFrame)

		if BarrelAtt:FindFirstChild("BarrelPos") then
			weapon.Handle.Muzzle.WorldCFrame = BarrelAtt.BarrelPos.CFrame
		end

		for index, key in pairs(BarrelAtt:GetChildren()) do
			if not key:IsA('BasePart') then continue; end;
			Ultil.Weld(weapon:WaitForChild("Handle"), key )
			key.Anchored = false
			key.CanCollide = false
		end
	end

	--load Under Barrel Att
	if weapon.Nodes:FindFirstChild("UnderBarrel") and WeaponData.UnderBarrelAtt ~= "" then

		local UnderBarrelAtt = AttModels[WeaponData.UnderBarrelAtt]:Clone()
		UnderBarrelAtt.Parent = weapon
		UnderBarrelAtt:SetPrimaryPartCFrame(weapon.Nodes.UnderBarrel.CFrame)


		for index, key in pairs(UnderBarrelAtt:GetChildren()) do
			if not key:IsA('BasePart') then continue; end;
			Ultil.Weld(weapon:WaitForChild("Handle"), key )
			key.Anchored = false
			key.CanCollide = false
		end
	end

	if weapon.Nodes:FindFirstChild("Other") and WeaponData.OtherAtt ~= "" then

		local OtherAtt = AttModels[WeaponData.OtherAtt]:Clone()
		OtherAtt.Parent = weapon
		OtherAtt:SetPrimaryPartCFrame(weapon.Nodes.Other.CFrame)

		for index, key in pairs(OtherAtt:GetChildren()) do
			if not key:IsA('BasePart') then continue; end;
			Ultil.Weld(weapon:WaitForChild("Handle"), key )
			key.Anchored = false
			key.CanCollide = false

		end
	end
end

local function handleEquip(Player,Arma,Mode,Settings,Anim)
	if not Player or not Player.Character then return; end;
	local Count		= 0;
	local Ignored	= false;

	local Head 		= Player.Character:FindFirstChild('Head')
	local Torso 	= Player.Character:FindFirstChild('Torso')
	local LeftArm 	= Player.Character:FindFirstChild('Left Arm')
	local RightArm 	= Player.Character:FindFirstChild('Right Arm')

	if not Head or not Torso or not LeftArm or not RightArm then return; end;
	local RS 		= Torso:FindFirstChild("Right Shoulder")
	local LS 		= Torso:FindFirstChild("Left Shoulder")
	if not RS or not LS then return; end;
	if Mode ~= 2 and (typeof(Settings) ~= "table" or typeof(Anim) ~= "table") then return end;
	if Mode == 1 and (typeof(Anim.SV_RightArmPos) ~= "CFrame" or typeof(Anim.SV_LeftArmPos) ~= "CFrame" or typeof(Anim.SV_GunPos) ~= "CFrame") then return end;
	repeat
		task.wait()
		Count += 1
	until Arma ~= nil and Player.Character:FindFirstChild(Arma.Name) or Count >= 4;
	--// Check
	
	
	
	local function Notify()
		Ignored = true;
		local WEAPON_NAME = Arma ~= nil and Arma.Name or 'UNKNOWN'
		local OWNER_TOOL = Arma ~= nil and (Arma:FindFirstChild('owner') and Arma:FindFirstChild('owner').Value) or 'UNKNOWN'
		if OWNER_TOOL == Player.Name then return end
		SendWebhook(Player, 'EQUIP_REMOTE', Player.Name.. ' tentou equipar arma diferente/ou não confirmado pelo servidor.', {
			{
				['name'] = '**Remote:**',
				['value'] = Evt.Equip.Name,
				['inline'] = true,
			},
			{
				['name'] = '**Arma/Owner:**',
				['value'] = tostring(WEAPON_NAME) .. ' (' .. tostring(OWNER_TOOL) .. ')',
				['inline'] = true,
			}
		})
	end

	if Arma == nil and Mode ~= 2 then
		Notify()
	elseif Arma ~= nil and not Player.Character:FindFirstChild(Arma.Name) and Mode ~= 2 then
		Notify()
	end

	--// EQUIP
	if Ignored then return end
	if Mode == 1 then
		local GunModel = GunModels:FindFirstChild(Arma.Name)
		if not GunModel then warn(Player.Name..": Couldn't load Server-side weapon model") return; end;

		local ServerGun = GunModel:Clone()
		ServerGun.Name = 'S' .. Arma.Name

		local AnimBase = Instance.new("Part", Player.Character)
		AnimBase.FormFactor = "Custom"
		AnimBase.CanCollide = false
		AnimBase.Transparency = 1
		AnimBase.Anchored = false
		AnimBase.Name = "AnimBase"
		AnimBase.Size = Vector3.new(0.1, 0.1, 0.1)

		local AnimBaseW = Instance.new("Motor6D")
		AnimBaseW.Part0 = Head
		AnimBaseW.Part1 = AnimBase
		AnimBaseW.Parent = AnimBase
		AnimBaseW.Name = "AnimBaseW"
		--AnimBaseW.C0 = CFrame.new(0,-1.25,0)

		local ruaw = Instance.new("Motor6D")
		ruaw.Name = "RAW"
		ruaw.Part0 = RightArm
		ruaw.Part1 = AnimBase
		ruaw.Parent = AnimBase
		ruaw.C0 = Anim.SV_RightArmPos
		RS.Enabled = false

		local luaw = Instance.new("Motor6D")
		luaw.Name = "LAW"
		luaw.Part0 = LeftArm
		luaw.Part1 = AnimBase
		luaw.Parent = AnimBase
		luaw.C0 = Anim.SV_LeftArmPos
		LS.Enabled = false

		ServerGun.Parent = Player.Character

		loadAttachment(ServerGun,Settings)

		if ServerGun:FindFirstChild("Nodes") ~= nil then
			ServerGun.Nodes:Destroy()
		end

		for SKP_001, SKP_002 in pairs(ServerGun:GetDescendants()) do
			if SKP_002.Name ~= "SightMark" then continue; end;
			SKP_002:Destroy()
		end

		for SKP_001, SKP_002 in pairs(ServerGun:GetDescendants()) do
			if not SKP_002:IsA('BasePart') or SKP_002.Name == 'Handle' then continue; end;
			Ultil.WeldComplex(ServerGun:WaitForChild("Handle"), SKP_002, SKP_002.Name)
		end

		local SKP_004 = Instance.new('Motor6D')
		SKP_004.Name = 'Handle'
		SKP_004.Parent = ServerGun.Handle
		SKP_004.Part0 = RightArm
		SKP_004.Part1 = ServerGun.Handle
		SKP_004.C1 = Anim.SV_GunPos:inverse()

		for L_74_forvar1, L_75_forvar2 in pairs(ServerGun:GetDescendants()) do
			if not L_75_forvar2:IsA('BasePart') then continue; end;
			L_75_forvar2.Anchored = false
			L_75_forvar2.CanCollide = false
		end
		return;
	end;
	--// UNEQUIP
	if Mode == 2 then
		if Arma and Player.Character:FindFirstChild('S' .. Arma.Name) then
			Player.Character['S' .. Arma.Name]:Destroy()
			Player.Character.AnimBase:Destroy()
		end

		RS.Enabled = true
		LS.Enabled = true
	end
	return;
end
bindRemote("acs.equip", Evt.Equip, handleEquip)

local AllowedSquads = {
	Alpha = Color3.fromRGB(255, 89, 89),
	Bravo = Color3.fromRGB(75, 151, 75),
	Charlie = Color3.fromRGB(0, 143, 156),
	Delta = Color3.fromRGB(245, 205, 48),
	[""] = Color3.fromRGB(255, 255, 255),
}

Evt.Squad.OnServerEvent:Connect(function(Player, SquadName)
	if not Player or not Player.Character then return end
	if not Player.Character:FindFirstChild("ACS_Client") then return end
	if type(SquadName) ~= "string" then return end

	local SquadColor = AllowedSquads[SquadName]
	if not SquadColor then return end

	local allowed = TextSafety.CheckRateLimit(Player, "SquadSelection", 30)
	if not allowed then return end

	Player.Character.ACS_Client.FireTeam.SquadName.Value = SquadName
	Player.Character.ACS_Client.FireTeam.SquadColor.Value = SquadColor
end)

Evt.HeadRot.OnServerEvent:Connect(function(Player, CF)
	if not allowRelay(Player, "HeadRot", 5, 10) then return end
	Evt.HeadRot:FireAllClients(Player, CF)
end)

Evt.Atirar.OnServerEvent:Connect(function(Player, Arma, Suppressor, FlashHider)
	if not allowRelay(Player, "Atirar", 20, 40) then return end
	Evt.Atirar:FireAllClients(Player, Arma, Suppressor, FlashHider)
end)

local function handleWhizz(Player, Victim)
	if not allowRelay(Player, "Whizz", 20, 40) then return end
	Evt.Whizz:FireClient(Victim)
end
bindRemote("acs.whizz", Evt.Whizz, handleWhizz)

local function handleSuppression(Player,Victim,Mode,Intensity,Time)
	if not allowRelay(Player, "Suppression", 20, 40) then return end
	Evt.Suppression:FireClient(Victim,Mode,Intensity,Time)
end
bindRemote("acs.suppression", Evt.Suppression, handleSuppression)

local function handleRefil(Player, ...)
	local Args = {...}
	if #Args <= 2 then
		if typeof(Args[1]) == 'Instance' and Args[1].ClassName:match('Value') then
			local Fields = {
				[1] = {
					['name'] = '**Remote:**',
					['value'] = Evt.Refil.Name,
					['inline'] = true,
				}
			}
			if (Args[1]:IsA('IntValue') or Args[1]:IsA('NumberValue')) and typeof(Args[2]) == 'number' then
				table.insert(Fields, {
					['name'] = '**Tentativa de alteração:**',
					['value'] = '`' .. Args[1].Value .. '`** => **`' .. Args[1].Value - Args[2] .. '`',
					['inline'] = true,
				})
			end
			SendWebhook(Player, 'REFIL_REMOTE', 'Tentou alterar **' .. Args[1].Name .. '** com valor **' .. tostring(Args[2]) .. '**', Fields)
		end
	else
		SendWebhook(Player, 'REFIL_REMOTE', 'Argumentos não confirmado.', {
			{
				['name'] = '**Remote:**',
				['value'] = Evt.Refil.Name,
				['inline'] = true,
			},
			{
				['name'] = '**Argumentos:**',
				['value'] = '```json\n' .. HttpService:JSONEncode(Args) .. '\n```',
				['inline'] = true,
			}
		})
	end
end
bindRemote("acs.refil", Evt.Refil, handleRefil)

local function handleSVLaser(Player,Position,Modo,Cor,IRmode,Arma)
	if not allowRelay(Player, "SVLaser", 10, 20) then return end
	Evt.SVLaser:FireAllClients(Player,Position,Modo,Cor,IRmode,Arma)
end
bindRemote("acs.svLaser", Evt.SVLaser, handleSVLaser)

local function handleSVFlash(Player,Arma,Mode)
	if not allowRelay(Player, "SVFlash", 5, 10) then return end
	Evt.SVFlash:FireAllClients(Player,Arma,Mode)
end
bindRemote("acs.svFlash", Evt.SVFlash, handleSVFlash)

----------------------------------------------------------------
--\\DOORS & BREACHING SYSTEM
----------------------------------------------------------------

local DoorsFolder 		= ACS_Workspace:FindFirstChild("Doors")

function ToggleDoor(Door)
	local Hinge = Door.Door:FindFirstChild("Hinge")
	if not Hinge then return end
	local HingeConstraint = Hinge.HingeConstraint

	if HingeConstraint.TargetAngle == 0 then
		HingeConstraint.TargetAngle = -90
	elseif HingeConstraint.TargetAngle == -90 then
		HingeConstraint.TargetAngle = 0
	end	
end

local MAX_DOOR_DISTANCE = 12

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

local function hasDoorKey(Player, keyName)
	if type(keyName) ~= "string" or keyName == "" then return false end
	local Character = Player.Character
	if Character and Character:FindFirstChild(keyName) then return true end
	if Player:FindFirstChild("Backpack") and Player.Backpack:FindFirstChild(keyName) then return true end
	return false
end

local function handleDoorEvent(Player,Door,Mode,Key)
	if not Player.Character then return end
	local root = Player.Character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	if not isValidDoor(Door) then return end
	if (root.Position - Door:GetPivot().Position).Magnitude > MAX_DOOR_DISTANCE then return end
	if not TextSafety.CheckRateLimit(Player, "ACSDoor", 0.2) then return end

	local locked = Door:FindFirstChild("Locked")

	if Mode == 1 then
		if locked ~= nil and locked.Value == true then
			local requiresKey = Door:FindFirstChild("RequiresKey")
			if requiresKey and hasDoorKey(Player, requiresKey:IsA("StringValue") and requiresKey.Value or nil) then
				locked.Value = false
				ToggleDoor(Door)
			end
		else
			ToggleDoor(Door)
		end
	elseif Mode == 2 then
		if locked == nil or locked.Value == false then
			ToggleDoor(Door)
		end
	elseif Mode == 3 then
		local requiresKey = Door:FindFirstChild("RequiresKey")
		if requiresKey and hasDoorKey(Player, requiresKey:IsA("StringValue") and requiresKey.Value or nil) then
			if locked ~= nil then
				locked.Value = not locked.Value
			end
		end
	elseif Mode == 4 then
		-- [SEGURANCA] Lockpick sem item/charge: negado. O botão da HUD nunca fica visível hoje.
		return
	end
end
bindRemote("acs.doorEvent", Evt.DoorEvent, handleDoorEvent)

-- MedSys removed

Evt.Drag.OnServerEvent:Connect(function(player,Victim)
	if not player or not player.Character then return; end;

	local P1_Client = player.Character:FindFirstChild("ACS_Client")
	local Human 	= player.Character:FindFirstChild("Humanoid")

	if not P1_Client then return; end;

	if Victim then
		P1_Client:SetAttribute("DragPlayer",Victim.Name)
	else
		P1_Client:SetAttribute("DragPlayer","")
		P1_Client:SetAttribute("Dragging",false)
	end

	local target = P1_Client:GetAttribute("DragPlayer")

	if P1_Client:GetAttribute("Collapsed") or target == "" then return; end;

	local player2 = game.Players:FindFirstChild(target)
	if not player2 or not player2.Character then return; end;

	local PlHuman = player2.Character:FindFirstChild("Humanoid")
	local P2_Client = player2.Character:FindFirstChild("ACS_Client")
	if not PlHuman or not P2_Client then return; end;

	if P1_Client:GetAttribute("Dragging") then return; end;
	if not P2_Client:GetAttribute("Collapsed") then return; end;
	if not player2.Character:FindFirstChild("Torso") or not player.Character:FindFirstChild("Torso") then return; end;
	P1_Client:SetAttribute("Dragging",true)	
	while P1_Client:GetAttribute("Dragging") and target ~= "" and P2_Client:GetAttribute("Collapsed") and PlHuman.Health > 0 and Human.Health > 0 and not P1_Client:GetAttribute("Collapsed") do wait() 
		player2.Character.Torso.Anchored = true
		player2.Character.Torso.CFrame = Human.Parent.Torso.CFrame*CFrame.new(0,0.75,1.5)*CFrame.Angles(math.rad(0), math.rad(0), math.rad(90))
	end
	if player2.Character and player2.Character:FindFirstChild("Torso") then
		player2.Character.Torso.Anchored = false
	end
	P1_Client:SetAttribute("Dragging", false)		
end)

Evt.Breach.OnServerInvoke = function(Player, ...)
	-- N-06: o botão legítimo da HUD usa este remote; sem lógica de breach no servidor,
	-- respondemos sem punir. (Antes: webhook + kick em toda chamada.)
	return nil
end

function UpdateLog(Player,humanoid)

	local tag = humanoid:findFirstChild("creator")

	if tag ~= nil then
		local current_time = os.date("*t")
		local hours = current_time["hour"]
		local mins = current_time["min"]
		local sec = current_time["sec"]
		local TagType = tag:findFirstChild("type")

		if tag.Value.Name == Player.Name then
			local String = Player.Name.." Died | "..hours..":"..mins..":"..sec
			CombatLog.Push(String)
		else
			local String = tag.Value.Name.." Killed "..Player.Name.." | "..hours..":"..mins..":"..sec
			CombatLog.Push(String)
		end
	end
end

function SetupCharacter(player, char)

	if gameRules.TeamTags then
		local L_17_ = HUDs:WaitForChild('TeamTagUI'):clone()
		L_17_.Parent = char
		L_17_.Adornee = char.Head
	end

	char.Humanoid.BreakJointsOnDeath = false
	char.Humanoid.Died:Connect(function()
		UpdateLog(player,char.Humanoid)
		pcall(function()
			Ragdoll(char)
		end)
	end)

	repeat wait() until player:FindFirstChild("Backpack")
	repeat wait() until player:FindFirstChild("StarterGear")

	-- Set up listeners for future tools
	char.ChildAdded:Connect(function(newChild)
		if newChild:IsA("Tool") and newChild:FindFirstChild("ACS_Settings") and not newChild:FindFirstChild('owner') then
			local owner = Instance.new('StringValue')
			owner.Name = 'owner'
			owner.Value = player.Name
			owner.Parent = newChild
		end
	end)
	player.StarterGear.ChildAdded:Connect(function(newChild)
		if newChild:IsA("Tool") and newChild:FindFirstChild("ACS_Settings") and newChild:FindFirstChild('owner') and newChild:FindFirstChild('owner').Value ~= plr.Name then
			newChild:FindFirstChild('owner').Value = player.Name
		end
	end)
	player.Backpack.ChildAdded:Connect(function(newChild)
		if newChild:IsA("Tool") and newChild:FindFirstChild("ACS_Settings") and newChild:FindFirstChild('owner') and newChild:FindFirstChild('owner').Value ~= plr.Name then
			newChild:FindFirstChild('owner').Value = player.Name
		end
	end)
end


local combatLogCommand = TextChatService:FindFirstChild("ACSCombatLogCommand")
if not combatLogCommand then
	combatLogCommand = Instance.new("TextChatCommand")
	combatLogCommand.Name = "ACSCombatLogCommand"
	combatLogCommand.PrimaryAlias = "/acslog"
	combatLogCommand.AutocompleteVisible = false
	combatLogCommand.Parent = TextChatService
end

combatLogCommand.Triggered:Connect(function(originTextSource)
	if not originTextSource then return end
	local player = plr:GetPlayerByUserId(originTextSource.UserId)
	if not player then return end

	local authorized = false
	if Run:IsStudio() then
		authorized = true
	elseif game.CreatorType == Enum.CreatorType.User then
		authorized = player.UserId == game.CreatorId
	elseif game.CreatorType == Enum.CreatorType.Group then
		authorized = player:IsInGroup(game.CreatorId)
	end
	if not authorized then return end

	local allowed = TextSafety.CheckRateLimit(player, "ACSCombatLog", 30)
	if not allowed then return end
	Evt.CombatLog:FireClient(player, CombatLog)
end)

plr.PlayerRemoving:Connect(function(player)
	LogDamage[player] = nil
	damageBuckets[player] = nil
	relayBuckets[player] = nil
	LastShot[player] = nil
	CD_WEBHOOK[player.UserId] = nil
end)

plr.PlayerAdded:Connect(function(player)

	for i,v in ipairs(_G.TempBannedPlayers) do
		if v == player or v == player.Name or v == player.UserId then
			player:Kick('Blacklisted')
			warn(player.Name.." (Temporary Banned) tried to join to server")
			break
		end
	end

	for i,v in ipairs(gameRules.Blacklist) do
		if v == player.UserId then
			player:Kick('Blacklisted')
			warn(player.Name.." (Blacklisted) tried to join to server")
			break
		end
	end

	if gameRules.AgeRestrictEnabled and not Run:IsStudio() then
		if player.AccountAge < gameRules.AgeLimit then
			player:Kick('Age restricted server! Please wait: '..(gameRules.AgeLimit - player.AccountAge)..' Days')
		end
	end

	local setupWorked = false
	player.CharacterAdded:Connect(function(char)
		setupWorked = true
		SetupCharacter(player,char)
	end)

	-- Character setup failsafe
	repeat wait() until player.Character
	if not setupWorked then SetupCharacter(player,player.Character) end
end)

print(gameRules.Version)