--!nonstrict
--[[
	Platform - adaptador Roblox do IdentityService (server-only).

	Nao e carregado nos testes Lune (depende de Players/Teams). Mantem toda a
	manipulacao de instancias fora do IdentityService, que fica puro.

	Espelhos mantidos por compatibilidade com o legado:
	  leaderstats: Patente, Divisão, Subdivisão, Curso, Dispositivo, Ready
	  atributos:   leaderstats.Ready e Player.EB_Ready
	  Player:      Team, VIP, 2xMoney, Radio
]]

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")

local Config = require(script.Parent.Config)
local Policy = require(script.Parent.Policy)

local Platform = {}

local ICONS = Config.Identity.DeviceIcons

local function ensureLeaderstats(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end
	return leaderstats
end

local function ensureValue(parent, className, name, value)
	local instance = parent:FindFirstChild(name)
	if not instance then
		instance = Instance.new(className)
		instance.Name = name
		instance.Value = value
		instance.Parent = parent
	end
	return instance
end

function Platform.isPlayer(player)
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == Players
end

function Platform.getPlayers()
	return Players:GetPlayers()
end

function Platform.onPlayerAdded(callback)
	return Players.PlayerAdded:Connect(callback)
end

function Platform.onPlayerRemoving(callback)
	return Players.PlayerRemoving:Connect(callback)
end

function Platform.createLoadingMirrors(player)
	local leaderstats = ensureLeaderstats(player)
	ensureValue(leaderstats, "StringValue", "Patente", "CARREGANDO...")
	ensureValue(leaderstats, "StringValue", "Divisão", "CARREGANDO...")
	ensureValue(leaderstats, "StringValue", "Subdivisão", "CARREGANDO...")
	ensureValue(leaderstats, "StringValue", "Curso", "CARREGANDO...")
	ensureValue(leaderstats, "StringValue", "Dispositivo", "-")
	ensureValue(leaderstats, "BoolValue", "Ready", false)
end

function Platform.applyIdentity(player, identity)
	Platform.createLoadingMirrors(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Patente.Value = identity.patente
		leaderstats["Divisão"].Value = identity.division
		leaderstats["Subdivisão"].Value = identity.subdivision
		leaderstats.Curso.Value = identity.course
		leaderstats.Dispositivo.Value = if identity.device then (ICONS[identity.device] or "-") else "-"
		leaderstats.Ready.Value = true
		leaderstats:SetAttribute("Ready", true)
	end
	player:SetAttribute("EB_Ready", true)

	local team = Teams:FindFirstChild(identity.teamName) or Teams:FindFirstChild(Config.Identity.DefaultTeam)
	if team then
		player.Team = team
	end

	ensureValue(player, "BoolValue", "VIP", identity.perks.vip).Value = identity.perks.vip
	ensureValue(player, "BoolValue", "2xMoney", identity.perks.doubleMoney).Value = identity.perks.doubleMoney
	ensureValue(player, "BoolValue", "Radio", identity.perks.radio).Value = identity.perks.radio
end

function Platform.applyTeam(player, teamName)
	local team = Teams:FindFirstChild(teamName)
	if not team then
		return false
	end
	player.Team = team
	return true
end

function Platform.hasTeam(teamName)
	return type(teamName) == "string" and Teams:FindFirstChild(teamName) ~= nil
end

function Platform.setDevice(player, code)
	local leaderstats = player:FindFirstChild("leaderstats")
	local device = leaderstats and leaderstats:FindFirstChild("Dispositivo")
	if device then
		device.Value = ICONS[code] or "-"
	end
end

-- Grupo Roblox: 0 enquanto Policy.Group estiver desligado (Q1).
function Platform.getGroupRank(player)
	local group = Policy.Group
	if not group.Enabled or group.Id <= 0 then
		return 0
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroup(group.Id)
	end)
	return if ok then rank else 0
end

function Platform.sleep(seconds)
	task.wait(seconds)
end

function Platform.spawn(callback)
	task.spawn(callback)
end

return Platform
