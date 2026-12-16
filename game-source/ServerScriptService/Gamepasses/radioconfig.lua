local Knit = require(game:GetService("ReplicatedStorage").Packages.Knit)
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))
local rs = game:GetService("ReplicatedStorage")

local RADIO_PLAY_COOLDOWN = 30
local MAX_AUDIO_ID_LENGTH = 20
local radioAction = rs:WaitForChild("Eventos"):WaitForChild("RadioAction")
local ev_id = rs:WaitForChild("Eventos"):WaitForChild("ID") -- keep old for compatibility if needed

local players = game:GetService("Players")
local http = game:GetService("HttpService")

local acs = rs:WaitForChild("Character"):WaitForChild("Radio")
local webhook = require(game:GetService("ServerScriptService"):WaitForChild("ServerSecrets")).WebhookUrl

local function SendWebhook(plr, id)
	local data = {
		["username"] = "[Maj] Kali",
		["avatar_url"] = "https://cdn.discordapp.com/attachments/1498067971644330146/1502100828998336712/images.jpg?ex=6a0b0229&is=6a09b0a9&hm=da57d888a84269071e2fb87579da3fce124c04f0499bead6430443b66e70976d",
		["embeds"] = {{
			["title"] = "📻 Rádio",
			["color"] = 8388736,
			["author"] = { ["name"] = plr.Name },
			["fields"] = {
				{ ["name"] = "🎵 Música", ["value"] = tostring(id), ["inline"] = false }
			},
			["footer"] = { ["text"] = "[Maj] Kali" }
		}}
	}

	local jsonData = http:JSONEncode(data)
	pcall(function()
		http:PostAsync(webhook, jsonData, Enum.HttpContentType.ApplicationJson)
	end)
end

local function EquipRadio(plr, char)
	local lic = plr:FindFirstChild("Radio")
	if not lic or not lic.Value then return end

	if char:FindFirstChild("Radio") then return end

	local acsclone = acs:Clone()
	acsclone.Name = "Radio"
	acsclone.Parent = char

	local sound = Instance.new("Sound")
	sound.Name = "Sound"
	sound.Parent = acsclone
	print("[RadioConfig] Rádio equipado em", plr.Name)
end

players.PlayerAdded:Connect(function(plr)
	local lic = plr:WaitForChild("Radio", 10)
	if not lic then return end

	plr.CharacterAdded:Connect(function(char)
		task.wait(2)
		EquipRadio(plr, char)
	end)

	lic:GetPropertyChangedSignal("Value"):Connect(function()
		if lic.Value and plr.Character then
			EquipRadio(plr, plr.Character)
		end
	end)
end)

local function getRadioData(plr)
	if not plr:FindFirstChild("Radio") or not plr.Radio.Value then return nil, nil end
	local char = plr.Character
	if not char then return nil, nil end
	local radio = char:FindFirstChild("Radio")
	if not radio then return nil, nil end
	
	local sound = radio:FindFirstChild("Sound")
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "Sound"
		sound.Parent = radio
	end
	
	return radio, sound
end

radioAction.OnServerEvent:Connect(function(plr, action, value)
	local radio, sound = getRadioData(plr)
	if not radio or not sound then return end

	if action == "Play" then
		if type(value) ~= "string" and type(value) ~= "number" then return end
		local id = tostring(value):gsub("rbxassetid://", "")
		id = TextSafety.ValidateIdentifier(id, MAX_AUDIO_ID_LENGTH, "^%d+$")
		if not id or tonumber(id) == 0 then return end

		local allowed = TextSafety.CheckRateLimit(plr, "RadioPlay", RADIO_PLAY_COOLDOWN)
		if not allowed then return end

		sound.SoundId = "rbxassetid://" .. id
		sound:Play()
		SendWebhook(plr, id)
		
	elseif action == "Pause" then
		sound:Pause()
		
	elseif action == "Volume" then
		-- Map 1, 2, 3 to actual volumes
		local v = tonumber(value)
		if v == 1 then sound.Volume = 0.33
		elseif v == 2 then sound.Volume = 0.66
		elseif v == 3 then sound.Volume = 1
		end
		
	elseif action == "Speed" then
		-- Map 1, 2, 3 to pitch multipliers
		local s = tonumber(value)
		if s == 1 then sound.PlaybackSpeed = 0.5
		elseif s == 2 then sound.PlaybackSpeed = 1
		elseif s == 3 then sound.PlaybackSpeed = 1.5
		end
		
	elseif action == "Hide" then
		local handle = radio:FindFirstChild("Handle")
		if handle then handle.Transparency = 1 end
		
	elseif action == "Show" then
		local handle = radio:FindFirstChild("Handle")
		if handle then handle.Transparency = 0 end
	end
end)

ev_id.OnServerEvent:Connect(function(plr, id)
	-- Fallback antigo: aplica as mesmas validacoes do evento principal.
	local radio, sound = getRadioData(plr)
	if not radio or not sound then return end
	if type(id) ~= "string" and type(id) ~= "number" then return end

	id = tostring(id):gsub("rbxassetid://", "")
	id = TextSafety.ValidateIdentifier(id, MAX_AUDIO_ID_LENGTH, "^%d+$")
	if not id or tonumber(id) == 0 then return end

	local allowed = TextSafety.CheckRateLimit(plr, "RadioPlay", RADIO_PLAY_COOLDOWN)
	if not allowed then return end

	sound.SoundId = "rbxassetid://" .. id
	sound:Play()
	SendWebhook(plr, id)
end)
