local UserInputService = game:GetService("UserInputService")
local gui = script.Parent
gui.Active = true -- Ensure it can catch inputs

local dragging = false
local dragInput, dragStart, startPos, startAbs

-- Mantem pelo menos esta quantidade de pixels do painel visivel na tela
local MIN_VISIBLE = 60

local function update(input)
	local delta = input.Position - dragStart
	local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local size = gui.AbsoluteSize
	-- Mantem o painel dentro da tela: pelo menos MIN_VISIBLE px visiveis
	local targetX = math.clamp(startAbs.X + delta.X, MIN_VISIBLE - size.X, viewport.X - MIN_VISIBLE)
	local targetY = math.clamp(startAbs.Y + delta.Y, 0, viewport.Y - MIN_VISIBLE)
	gui.Position = UDim2.new(
		startPos.X.Scale, startPos.X.Offset + (targetX - startAbs.X),
		startPos.Y.Scale, startPos.Y.Offset + (targetY - startAbs.Y)
	)
end

gui.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = gui.Position
		startAbs = gui.AbsolutePosition
		
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)

gui.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		dragInput = input
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if input == dragInput and dragging then
		update(input)
	end
end)
