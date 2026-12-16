local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KillFeedEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("KillFeedEvent")

local WEBHOOK_URL = require(game:GetService("ServerScriptService"):WaitForChild("ServerSecrets")).WebhookUrl
local KALI_AVATAR = "https://cdn.discordapp.com/attachments/1498067971644330146/1502100828998336712/images.jpg?ex=6a41b869&is=6a4066e9&hm=50830af91d6c3e4b72a05b59401ccfb12e81ade9bc752f85149ac2c126814e7b"

-- Converte Color3 para Decimal (usado no Embed do Discord)
local function getDecColor(team)
	if not team then return 16777215 end -- Branco
	local c = team.TeamColor.Color
	return math.floor((c.R * 255) * 65536 + (c.G * 255) * 256 + (c.B * 255))
end

-- Gera URL da foto do jogador (Redireciona para imagem raw)
local function getHeadshot(userId)
	return "https://www.roblox.com/headshot-thumbnail/image?userId=" .. userId .. "&width=420&height=420&format=png"
end

-- Pega string limpa
local function getPlayerNamePat(plr)
	local ls = plr:FindFirstChild("leaderstats")
	local pat = ls and ls:FindFirstChild("Patente") and ls.Patente.Value or "[C]"
	return pat .. " " .. plr.Name
end

-- RichText para o GUI no jogo
local function getRichColor(team)
	if not team then return "#FFFFFF" end
	local color = team.TeamColor.Color
	return string.format("#%02X%02X%02X", math.floor(color.R*255), math.floor(color.G*255), math.floor(color.B*255))
end

local function getRichPlayerString(plr)
	local namePat = getPlayerNamePat(plr)
	local hex = getRichColor(plr.Team)
	return string.format('<font color="%s">%s</font>', hex, namePat)
end

-- Envia o Embed pro Discord
local function sendDiscordEmbed(killerPlr, victimPlr)
	local data = {
		username = "[Maj] Kali",
		avatar_url = KALI_AVATAR,
		embeds = {}
	}
	
	local embed = {
		color = 16777215
	}
	
	local victimName = getPlayerNamePat(victimPlr)
	local victimHeadshot = getHeadshot(victimPlr.UserId)
	
	if killerPlr then
		if killerPlr == victimPlr then
			-- Reset/Suicidio
			embed.color = getDecColor(victimPlr.Team)
			embed.author = {
				name = victimName,
				icon_url = victimHeadshot
			}
			embed.description = "💀 Cometeu suicídio."
		else
			-- PvP
			embed.color = getDecColor(killerPlr.Team)
			embed.author = {
				name = getPlayerNamePat(killerPlr),
				icon_url = getHeadshot(killerPlr.UserId)
			}
			embed.description = "🔫 Matou **" .. victimName .. "**"
			embed.thumbnail = {
				url = victimHeadshot
			}
		end
	else
		-- Kali (Morto naturalmente / Script)
		embed.color = 11163135 -- Roxo
		embed.author = {
			name = "[Maj] Kali",
			icon_url = KALI_AVATAR
		}
		embed.description = "⚡ Eliminou **" .. victimName .. "**"
		embed.thumbnail = {
			url = victimHeadshot
		}
	end
	
	table.insert(data.embeds, embed)
	
	pcall(function()
		HttpService:PostAsync(WEBHOOK_URL, HttpService:JSONEncode(data), Enum.HttpContentType.ApplicationJson)
	end)
end

local function onCharacterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid")
	
	humanoid.Died:Connect(function()
		local creator = humanoid:FindFirstChild("creator")
		local killer = nil
		
		if creator and creator.Value and creator.Value:IsA("Player") then
			killer = creator.Value
		end
		
		-- Dispara pro Discord
		sendDiscordEmbed(killer, player)
		
		-- Dispara pro GUI
		local victimRich = getRichPlayerString(player)
		if killer then
			if killer == player then
				KillFeedEvent:FireAllClients(victimRich .. " <font color='#AAAAAA'>se matou.</font>")
			else
				local killerRich = getRichPlayerString(killer)
				KillFeedEvent:FireAllClients(killerRich .. " <font color='#FF5555'>☠</font> " .. victimRich)
			end
		else
			KillFeedEvent:FireAllClients("<font color='#AA55FF'>Kali</font> <font color='#FF5555'>☠</font> " .. victimRich)
		end
	end)
end

Players.PlayerAdded:Connect(function(player)
	if player.Character then onCharacterAdded(player, player.Character) end
	player.CharacterAdded:Connect(function(char) onCharacterAdded(player, char) end)
end)

for _, p in ipairs(Players:GetPlayers()) do
	if p.Character then onCharacterAdded(p, p.Character) end
	p.CharacterAdded:Connect(function(char) onCharacterAdded(p, char) end)
end
