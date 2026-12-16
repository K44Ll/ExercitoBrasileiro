local view = script.Parent
local luz = script.Parent.Parent.luz
local players = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")
local guns = rs.Armas
local teams = game:GetService("Teams")
local som = luz.Sound

local bl = {
	["FN FAL"] = true,
	["golden AK-47"] = true
}

view.Touched:Connect(function(hit)
	local char = hit.Parent
	local plr = players:GetPlayerFromCharacter(char)

	if not plr then
		return
	end

	if plr.Team ~= teams["[C] Civil"] then
		return
	end

	local backpack = plr:WaitForChild("Backpack")
	local encontrou = false

	for _, tool in ipairs(backpack:GetChildren()) do
		if bl[tool.Name] then
			tool:Destroy()
			encontrou = true
		end
	end

	luz.BrickColor = BrickColor.new("Bright red")
	task.wait(1)
	luz.BrickColor = BrickColor.new("Bright green")

	if encontrou then
		som:Play()
		task.wait(2)
		som:Stop()
	end
end)
