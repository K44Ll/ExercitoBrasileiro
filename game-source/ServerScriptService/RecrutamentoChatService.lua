local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TextSafety = require(ServerScriptService:WaitForChild("TextSafety"))

local REMOTE_NAME = "RecrutamentoChatGate"
local MAX_LINE_INDEX = 70
local COOLDOWN = 30

local gate = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if not gate then
	gate = Instance.new("RemoteFunction")
	gate.Name = REMOTE_NAME
	gate.Parent = ReplicatedStorage
end

local function hasRecruitmentTool(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	return (backpack and backpack:FindFirstChild("Recrutamento") ~= nil)
		or (character and character:FindFirstChild("Recrutamento") ~= nil)
end

gate.OnServerInvoke = function(player, lineIndex)
	if type(lineIndex) ~= "number" or lineIndex % 1 ~= 0 then
		return false
	end
	if lineIndex < 1 or lineIndex > MAX_LINE_INDEX then
		return false
	end
	if not hasRecruitmentTool(player) then
		return false
	end

	local allowed = TextSafety.CheckRateLimit(player, "RecruitmentChat", COOLDOWN)
	return allowed
end