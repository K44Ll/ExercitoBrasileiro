local part = script.Parent
local players = game:GetService("Players")
local teams = game:GetService("Teams")

part.Touched:Connect(function(hit)
	local char = hit.Parent
	local plr = players:GetPlayerFromCharacter(char)
	if plr.Team ~= teams["[PE] Polícia do Exército"] then
		char.Humanoid.Health = 0
	end
end)
