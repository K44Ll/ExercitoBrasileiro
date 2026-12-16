local door = script.Parent
local teams = game:GetService("Teams")
local players = game:GetService("Players")

door.Touched:Connect(function(hit)
	local char = hit.Parent
	local plr = players:GetPlayerFromCharacter(char)

	if plr and plr.Team == teams["[CIE] Centro de Inteligência do Exército"] then
		door.CanCollide = false
		wait(1)
		door.CanCollide = true
	end
end)
