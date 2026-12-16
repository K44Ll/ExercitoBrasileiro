local player = game.Players.LocalPlayer

local armarioGUI = player.PlayerGui["Armario-Armario"]

script.Parent.Triggered:Connect(function()
	armarioGUI.Enabled = true
end)
