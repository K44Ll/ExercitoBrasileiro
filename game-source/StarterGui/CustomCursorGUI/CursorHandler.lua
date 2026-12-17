local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

-- Desabilita o cursor customizado no mobile (nao tem mouse)
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
	script.Parent.Enabled = false
	return
end

-- No gamepad nao existe ponteiro: mantem o cursor do sistema ate o mouse voltar
if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
	script.Parent.Enabled = false
	UserInputService.MouseIconEnabled = true
end

local localPlayer = Players.LocalPlayer
local mouse = localPlayer:GetMouse()

local gui = script.Parent
local dot = gui:WaitForChild("CursorDot")
local nameTag = gui:WaitForChild("NameTag")

-- Em dispositivos hibridos, alterna entre o cursor custom e o do sistema
UserInputService.LastInputTypeChanged:Connect(function(inputType)
	if inputType == Enum.UserInputType.Touch then
		gui.Enabled = false
		UserInputService.MouseIconEnabled = true
	elseif string.find(inputType.Name, "Gamepad") then
		-- No gamepad nao existe ponteiro: desliga o cursor custom
		gui.Enabled = false
		UserInputService.MouseIconEnabled = true
	elseif inputType == Enum.UserInputType.MouseMovement
		or inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.Keyboard then
		gui.Enabled = true
		UserInputService.MouseIconEnabled = false
	end
end)

local COLOR_WHITE = Color3.fromRGB(255, 255, 255)
local COLOR_GREEN = Color3.fromRGB(0, 255, 0)
local COLOR_RED = Color3.fromRGB(255, 0, 0)

-- Mantem o cursor do sistema oculto (o cursor custom e o unico), sem escrever todo frame
local function hideSystemCursor()
	if not gui.Enabled then return end
	if UserInputService.MouseIconEnabled then
		UserInputService.MouseIconEnabled = false
	end
end
hideSystemCursor()
UserInputService:GetPropertyChangedSignal("MouseIconEnabled"):Connect(hideSystemCursor)

local function updateCursor()
	if not gui.Enabled then return end
	local pos = UserInputService:GetMouseLocation()
	local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local tagX = math.clamp(pos.X + 12, 0, math.max(0, viewport.X - nameTag.AbsoluteSize.X - 4))
	dot.Position = UDim2.new(0, pos.X, 0, pos.Y)
	nameTag.Position = UDim2.new(0, tagX, 0, pos.Y)
	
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
end

RunService.RenderStepped:Connect(updateCursor)
