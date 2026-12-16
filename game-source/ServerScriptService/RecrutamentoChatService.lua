local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TextSafety = require(ServerScriptService:WaitForChild("TextSafety"))

local REMOTE_NAME = "RecrutamentoChatGate"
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

-- Resolve a lista de falas para o jogador. O modulo e puro (recebe o nome) e pode rodar no servidor.
local function getFalas(player)
	local gd = ReplicatedStorage:FindFirstChild("Gd")
	local tool = gd and gd:FindFirstChild("Recrutamento")
	local localScript = tool and tool:FindFirstChild("LocalScript")
	local falasModule = localScript and localScript:FindFirstChild("Falas")
	if not falasModule then return nil end
	local ok, result = pcall(function()
		return require(falasModule)(player.Name)
	end)
	if not ok or type(result) ~= "table" then
		warn("[RecrutamentoChatService] Falha ao carregar Falas:", result)
		return nil
	end
	return result
end

gate.OnServerInvoke = function(player, lineIndex, msg)
	if type(lineIndex) ~= "number" or lineIndex % 1 ~= 0 then
		return false
	end
	if not hasRecruitmentTool(player) then
		return false
	end

	local falas = getFalas(player)
	local expected = falas and falas[lineIndex]
	if type(expected) ~= "string" then return false end
	-- Cabecalhos nao sao enviaveis
	if string.match(expected, "^%s*#") then return false end
	-- [SEGURANCA] o texto enviado precisa ser exatamente a fala canonica do indice
	if type(msg) ~= "string" or msg ~= expected then
		return false
	end

	local allowed = TextSafety.CheckRateLimit(player, "RecruitmentChat", COOLDOWN)
	return allowed
end