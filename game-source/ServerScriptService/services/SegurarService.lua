local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local SegurarEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("SegurarEvent")

local WEBHOOK_URL = "<segredo>"

local holding = {} -- [Player] = TargetCharacter
local heldBy = {}  -- [TargetCharacter] = Player

local function getDecColor(team)
	if not team then return 16777215 end -- Branco
	local c = team.TeamColor.Color
	return math.floor((c.R * 255) * 65536 + (c.G * 255) * 256 + (c.B * 255))
end

local function getHeadshot(userId)
	return "https://www.roblox.com/headshot-thumbnail/image?userId=" .. userId .. "&width=420&height=420&format=png"
end

local function getPlayerNamePat(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local pat = ls and ls:FindFirstChild("Patente") and ls.Patente.Value or "[C]"
	return pat .. " " .. plr.Name
end

local lastWebhook = {}
local function sendWebhook(grabber, targetChar)
	-- [SEGURANCA] rate limit do webhook (evita spam e derrubada do Discord)
	if os.clock() - (lastWebhook[grabber.UserId] or 0) < 5 then return end
	lastWebhook[grabber.UserId] = os.clock()
	local targetPlayer = Players:GetPlayerFromCharacter(targetChar)
	
	local data = {
		username = "[Maj] Kali",
		avatar_url = "https://cdn.discordapp.com/attachments/1498067971644330146/1502100828998336712/images.jpg?ex=6a426129&is=6a410fa9&hm=6c6aae3e5b677b86c2bb9e4ec16ec25c6b7f9defd52c18a7ea66a3fd1c061edd",
		embeds = {}
	}
	
	local victimName = targetPlayer and getPlayerNamePat(targetPlayer) or "[NPC] " .. targetChar.Name
	local victimHeadshot = targetPlayer and getHeadshot(targetPlayer.UserId) or nil
	
	local embed = {
		color = getDecColor(grabber.Team),
		author = {
			name = getPlayerNamePat(grabber),
			icon_url = getHeadshot(grabber.UserId)
		},
		description = "🔗 Algemou **" .. victimName .. "**"
	}
	
	if victimHeadshot then
		embed.thumbnail = {
			url = victimHeadshot
		}
	end
	
	table.insert(data.embeds, embed)
	
	pcall(function()
		HttpService:PostAsync(WEBHOOK_URL, HttpService:JSONEncode(data), Enum.HttpContentType.ApplicationJson)
	end)
end

local function release(player)
	local targetChar = holding[player]
	if targetChar then
		holding[player] = nil
		heldBy[targetChar] = nil
		
		-- Destroy weld
		local char = player.Character
		if char and char:FindFirstChild("HumanoidRootPart") then
			local weld = char.HumanoidRootPart:FindFirstChild("SegurarWeld")
			if weld then weld:Destroy() end
		end
		
		-- Restore target
		if targetChar then
			for _, part in ipairs(targetChar:GetDescendants()) do
				if part:IsA("BasePart") then
					if part:GetAttribute("WasMassless") ~= nil then
						part.Massless = part:GetAttribute("WasMassless")
						part:SetAttribute("WasMassless", nil)
					end
					if part:GetAttribute("WasCanCollide") ~= nil then
						part.CanCollide = part:GetAttribute("WasCanCollide")
						part:SetAttribute("WasCanCollide", nil)
					end
				end
			end
			local hum = targetChar:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.WalkSpeed = 16
				hum.JumpPower = 50
				hum.PlatformStand = false
			end
		end
	end
end

local function grab(player, targetChar)
	if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then return end
	if not targetChar or not targetChar:FindFirstChild("HumanoidRootPart") then return end
	
	holding[player] = targetChar
	heldBy[targetChar] = player
	
	local weld = Instance.new("Weld")
	weld.Name = "SegurarWeld"
	weld.Part0 = player.Character.HumanoidRootPart
	weld.Part1 = targetChar:FindFirstChild("HumanoidRootPart")
	weld.C0 = CFrame.new(0, 0, -3) -- 3 studs in front
	weld.Parent = player.Character.HumanoidRootPart
	
	-- Target becomes massless, immobilized, and noclip
	for _, part in ipairs(targetChar:GetDescendants()) do
		if part:IsA("BasePart") then
			part:SetAttribute("WasMassless", part.Massless)
			part.Massless = true
			
			part:SetAttribute("WasCanCollide", part.CanCollide)
			part.CanCollide = false
		end
	end
	
	local hum = targetChar:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 0
		hum.JumpPower = 0
		hum.PlatformStand = true
	end
	
	-- Send Webhook
	task.spawn(function()
		sendWebhook(player, targetChar)
	end)
end

local MAX_GRAB_DISTANCE = 12
local MAX_HOLD_SECONDS = 30

local function isAllowedToGrab(player)
	if player.Team and player.Team.Name == "[C] Civil" then return false end
	local ls = player:FindFirstChild("leaderstats")
	local pat = ls and ls:FindFirstChild("Patente")
	if pat and pat.Value == "[C]" then return false end
	return true
end

SegurarEvent.OnServerEvent:Connect(function(player, action, targetEntity)
	if action ~= "Toggle" then return end
	if not player.Character then return end

	-- [SEGURANCA] exige a Tool Segurar equipada
	local tool = player.Character:FindFirstChild("Segurar")
	if not tool or not tool:IsA("Tool") then return end

	local myRoot = player.Character:FindFirstChild("HumanoidRootPart")
	if not myRoot then return end

	if holding[player] then
		release(player)
		return
	end

	if typeof(targetEntity) ~= "Instance" then return end

	local targetChar = nil
	if targetEntity:IsA("Player") then
		if targetEntity.Parent ~= Players then return end
		targetChar = targetEntity.Character
	elseif targetEntity:IsA("Model") then
		-- personagem de jogador deve ser enviado como Player
		if Players:GetPlayerFromCharacter(targetEntity) then return end
		targetChar = targetEntity
	else
		return
	end

	if not targetChar or targetChar == player.Character then return end
	local targetHum = targetChar:FindFirstChildOfClass("Humanoid")
	local targetRoot = targetChar:FindFirstChild("HumanoidRootPart")
	if not targetHum or not targetRoot or targetHum.Health <= 0 then return end
	if heldBy[targetChar] then return end
	if (myRoot.Position - targetRoot.Position).Magnitude > MAX_GRAB_DISTANCE then return end
	if not isAllowedToGrab(player) then return end

	grab(player, targetChar)
	task.delay(MAX_HOLD_SECONDS, function()
		if holding[player] == targetChar then
			release(player)
		end
	end)
end)

local function onCharacterRemoving(char)
	for p, tChar in pairs(holding) do
		if tChar == char then
			release(p)
		end
		if p.Character == char then
			release(p)
		end
	end
end

Players.PlayerRemoving:Connect(function(player)
	if holding[player] then release(player) end
	if player.Character and heldBy[player.Character] then
		release(heldBy[player.Character])
	end
end)

Players.PlayerAdded:Connect(function(p)
	p.CharacterRemoving:Connect(onCharacterRemoving)
end)
for _, p in ipairs(Players:GetPlayers()) do
	p.CharacterRemoving:Connect(onCharacterRemoving)
end
