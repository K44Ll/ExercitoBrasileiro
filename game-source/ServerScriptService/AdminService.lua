local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local ADMIN_COMMAND_COOLDOWN = 30
local ALLOWED_COMMANDS = {
	kick = true, ban = true, team = true, kill = true, heal = true,
	to = true, goto = true, bring = true, speed = true, jump = true,
	freeze = true, thaw = true, unfreeze = true,
}

local AdminEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("AdminEvent")

local ADMIN_IDS = {
	416122579,
	4315636604,
	8162835602,
}

local function isAdmin(player)
	-- ID do grupo, troque o 0 pelo seu ID caso queira usar ranks (ex: >= 200)
	return table.find(ADMIN_IDS, player.UserId) ~= nil or player:GetRankInGroup(0) >= 200
end

AdminEvent.OnServerEvent:Connect(function(player, command, targetName, extra)

	if not isAdmin(player) then
		warn(player.Name .. " tentou usar admin sem permissão.")
		return
	end

	command = TextSafety.ValidateIdentifier(command, 12, "^[a-z]+$")
	targetName = TextSafety.ValidateIdentifier(targetName, 20, "^[%w_]+$")
	if not command or not targetName or not ALLOWED_COMMANDS[command] then return end

	if extra ~= nil then
		extra = TextSafety.ValidateIdentifier(extra, 20, "^[%w_%-]+$")
		if not extra then return end
	end

	local allowed = TextSafety.CheckRateLimit(player, "AdminCommand", ADMIN_COMMAND_COOLDOWN)
	if not allowed then return end

	local target = Players:FindFirstChild(targetName)

	---------------------------------------------------
	-- KICK
	---------------------------------------------------
	if command == "kick" then
		if target then
			target:Kick("You have been kicked by an administrator.")
			print("[Admin] " .. player.Name .. " kicked " .. targetName)
		else
			warn("Target não encontrado (kick)")
		end

		---------------------------------------------------
		-- BAN
		---------------------------------------------------
	elseif command == "ban" then
		if target then
			pcall(function()
				Players:BanAsync({
					UserIds = {target.UserId},
					Duration = -1,
					DisplayReason = "You have been banned by an administrator.",
					PrivateReason = "Banned by " .. player.Name
				})
			end)
			target:Kick("You have been banned from this server.")
			print("[Admin] " .. player.Name .. " banned " .. targetName)
		else
			warn("Target não encontrado (ban)")
		end

		---------------------------------------------------
		-- TEAM (FIXADO 100%)
		---------------------------------------------------
	elseif command == "team" then

		if not target then
			return warn("Target não encontrado (team)")
		end

		if not extra then
			return warn("Abreviação não especificada")
		end

		local input = extra:upper():gsub("%s+", "")

		local foundTeam = nil

		for _, team in ipairs(Teams:GetChildren()) do

			local code = string.match(team.Name, "%[(.-)%]")

			if code then
				code = code:upper():gsub("%s+", "")

				if code == input then
					foundTeam = team
					break
				end
			end
		end

		if not foundTeam then
			return warn("Team não encontrado para código:", input)
		end

		target.Team = foundTeam

		print("[Admin] " .. player.Name .. " setou " .. targetName .. " para " .. foundTeam.Name)

	---------------------------------------------------
	-- KILL
	---------------------------------------------------
	elseif command == "kill" then
		if target and target.Character then
			local hum = target.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Health = 0
				print("[Admin] " .. player.Name .. " matou " .. targetName)
			end
		end

	---------------------------------------------------
	-- HEAL
	---------------------------------------------------
	elseif command == "heal" then
		if target and target.Character then
			local hum = target.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Health = hum.MaxHealth
				print("[Admin] " .. player.Name .. " curou " .. targetName)
			end
		end

	---------------------------------------------------
	-- TO / GOTO
	---------------------------------------------------
	elseif command == "to" or command == "goto" then
		if target and target.Character and player.Character then
			local tRoot = target.Character:FindFirstChild("HumanoidRootPart")
			local pRoot = player.Character:FindFirstChild("HumanoidRootPart")
			if tRoot and pRoot then
				pRoot.CFrame = tRoot.CFrame * CFrame.new(0, 0, 3)
				print("[Admin] " .. player.Name .. " foi até " .. targetName)
			end
		end

	---------------------------------------------------
	-- BRING
	---------------------------------------------------
	elseif command == "bring" then
		if target and target.Character and player.Character then
			local tRoot = target.Character:FindFirstChild("HumanoidRootPart")
			local pRoot = player.Character:FindFirstChild("HumanoidRootPart")
			if tRoot and pRoot then
				tRoot.CFrame = pRoot.CFrame * CFrame.new(0, 0, -3)
				print("[Admin] " .. player.Name .. " trouxe " .. targetName)
			end
		end

	---------------------------------------------------
	-- SPEED
	---------------------------------------------------
	elseif command == "speed" then
		if target and target.Character then
			local hum = target.Character:FindFirstChildOfClass("Humanoid")
			local spd = tonumber(extra)
			if hum and spd then
				hum.WalkSpeed = spd
				print("[Admin] " .. player.Name .. " setou a speed de " .. targetName .. " para " .. spd)
			end
		end

	---------------------------------------------------
	-- JUMP
	---------------------------------------------------
	elseif command == "jump" then
		if target and target.Character then
			local hum = target.Character:FindFirstChildOfClass("Humanoid")
			local jmp = tonumber(extra)
			if hum and jmp then
				hum.UseJumpPower = true
				hum.JumpPower = jmp
				print("[Admin] " .. player.Name .. " setou o jump de " .. targetName .. " para " .. jmp)
			end
		end

	---------------------------------------------------
	-- FREEZE
	---------------------------------------------------
	elseif command == "freeze" then
		if target and target.Character then
			local root = target.Character:FindFirstChild("HumanoidRootPart")
			if root then
				root.Anchored = true
				print("[Admin] " .. player.Name .. " congelou " .. targetName)
			end
		end

	---------------------------------------------------
	-- THAW (DESCONGELAR)
	---------------------------------------------------
	elseif command == "thaw" or command == "unfreeze" then
		if target and target.Character then
			local root = target.Character:FindFirstChild("HumanoidRootPart")
			if root then
				root.Anchored = false
				print("[Admin] " .. player.Name .. " descongelou " .. targetName)
			end
		end

	end
end)
