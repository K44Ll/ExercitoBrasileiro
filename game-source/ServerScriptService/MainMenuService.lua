local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local eventos = ReplicatedStorage:WaitForChild("Eventos")
local menuEvent = eventos:WaitForChild("MainMenuEvent")
local resetDebounce = {}

menuEvent.OnServerEvent:Connect(function(player, action)
	if action ~= "Play" then return end
	if resetDebounce[player] then return end

	resetDebounce[player] = true
	task.delay(4, function()
		resetDebounce[player] = nil
	end)

	if player.Parent == Players then
		player:LoadCharacter()
	end
end)

Players.PlayerRemoving:Connect(function(player)
	resetDebounce[player] = nil
end)
