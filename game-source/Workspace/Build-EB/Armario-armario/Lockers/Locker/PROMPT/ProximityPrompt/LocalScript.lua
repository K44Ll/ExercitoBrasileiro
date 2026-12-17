local player = game.Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local prompt = script.Parent

prompt.Triggered:Connect(function()
	local armarioGUI = playerGui:FindFirstChild("Armario-Armario") or playerGui:WaitForChild("Armario-Armario", 5)
	if armarioGUI then
		armarioGUI.Enabled = true
	else
		warn("[Armario] GUI Armario-Armario nao carregou no PlayerGui.")
	end
end)