local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

-- Desabilita o cursor customizado no mobile (nao tem mouse)
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
	script.Parent.Enabled = false
	return
end

local localPlayer = Players.LocalPlayer
local mouse = localPlayer:GetMouse()

local gui = script.Parent
local dot = gui:WaitForChild("CursorDot")
local nameTag = gui:WaitForChild("NameTag")

local COLOR_WHITE = Color3.fromRGB(255, 255, 255)
local COLOR_GREEN = Color3.fromRGB(0, 255, 0)
local COLOR_RED = Color3.fromRGB(255, 0, 0)

RunService.RenderStepped:Connect(function()
	-- Força a ocultar o mouse padrão
	UserInputService.MouseIconEnabled = false
	
	local pos = UserInputService:GetMouseLocation()
	dot.Position = UDim2.new(0, pos.X, 0, pos.Y)
	nameTag.Position = UDim2.new(0, pos.X + 12, 0, pos.Y)
	
	local target = mouse.Target
	local foundPlayer = nil
	
	if target then
		local model = target:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChild("Humanoid") then
			foundPlayer = Players:GetPlayerFromCharacter(model)
		end
	end
	
	if foundPlayer and foundPlayer ~= localPlayer then
		if localPlayer.Team and foundPlayer.Team == localPlayer.Team then
			-- Aliado
			dot.BackgroundColor3 = COLOR_GREEN
			nameTag.Text = foundPlayer.Name
			nameTag.Visible = true
		else
			-- Inimigo
			dot.BackgroundColor3 = COLOR_RED
			nameTag.Visible = false
		end
	else
		-- Nao esta apontando para um player
		dot.BackgroundColor3 = COLOR_WHITE
		nameTag.Visible = false
	end
end)
