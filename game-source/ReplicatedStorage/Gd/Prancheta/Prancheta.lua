local tool = script.Parent
local players = game:GetService("Players")
local plr = players.LocalPlayer
tool.Activated:Connect(function()
	
	plr.PlayerGui.Prancheta.Enabled = true
	
end)

tool.Unequipped:Connect(function()
	plr.PlayerGui.Prancheta.Enabled = false
end)
