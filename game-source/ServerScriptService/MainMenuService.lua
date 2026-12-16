local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local eventos = ReplicatedStorage:WaitForChild("Eventos")
local menuEvent = eventos:WaitForChild("MainMenuEvent")
local loadingFinished = ReplicatedStorage:WaitForChild("LoadingFinished")
local resetDebounce = {}
local playerLoaded = {}
local playerPlayed = {}

loadingFinished.OnServerEvent:Connect(function(player)
	-- Rate limit por jogador: o cliente pode disparar LoadingFinished repetidamente;
	-- só a primeira ocorrência tem efeito (idempotente).
	if not player:IsA("Player") then return end
	if playerLoaded[player] then return end
	playerLoaded[player] = true
end)

menuEvent.OnServerEvent:Connect(function(player, action)
	if action ~= "Play" then return end
	if not playerLoaded[player] then return end
	if playerPlayed[player] then return end
	if resetDebounce[player] then return end

	resetDebounce[player] = true
	task.delay(4, function()
		resetDebounce[player] = nil
	end)

	if player.Parent == Players then
		local ok, err = pcall(function()
			player:LoadCharacter()
		end)
		if ok then
			playerPlayed[player] = true
		else
			warn("[MainMenuService] Falha ao carregar personagem de " .. player.Name .. ": " .. tostring(err))
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	resetDebounce[player] = nil
	playerLoaded[player] = nil
	playerPlayed[player] = nil
end)
