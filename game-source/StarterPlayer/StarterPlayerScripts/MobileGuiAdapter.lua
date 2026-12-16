local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local isTouchDevice = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local function ensureScale(parent, scaleName)
	local scale = parent:FindFirstChild(scaleName)
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = scaleName
		scale.Parent = parent
	end
	return scale
end

local function clampScale(baseWidth, baseHeight, minScale)
	local vp = camera.ViewportSize
	return math.clamp(math.min((vp.X - 18) / baseWidth, (vp.Y - 48) / baseHeight), minScale, 1)
end

local function adaptArmario()
	local gui = playerGui:FindFirstChild("Armario-Armario")
	if not gui then return end
	local bg = gui:FindFirstChild("bg")
	if not bg then return end
	local scale = ensureScale(bg, "MobileAdapterScale")
	if isTouchDevice or camera.ViewportSize.X < 850 then
		bg.AnchorPoint = Vector2.new(0.5, 0.5)
		bg.Position = UDim2.fromScale(0.5, 0.5)
		if bg.Size.X.Scale > 0.5 or bg.Size.Y.Scale > 0.5 then
			scale.Scale = 1
		else
			scale.Scale = clampScale(1153, 495, 0.42)
		end
	else
		bg.AnchorPoint = Vector2.new(0, 0)
		bg.Position = UDim2.new(0.0730679929, 0, 0.0285171103, 0)
		scale.Scale = 1
	end
end

local function adaptLoja()
	local gui = playerGui:FindFirstChild("Loja")
	if not gui then return end
	local frame = gui:FindFirstChild("Frame")
	local openButton = gui:FindFirstChild("BTN_OPENLOJA")
	if frame then
		local scale = ensureScale(frame, "MobileAdapterScale")
		if isTouchDevice or camera.ViewportSize.X < 850 then
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Position = UDim2.fromScale(0.5, 0.5)
			if frame.Size.X.Scale > 0.5 or frame.Size.Y.Scale > 0.5 then
				scale.Scale = 1
			else
				scale.Scale = clampScale(850, 560, 0.58)
			end
		else
			scale.Scale = 1
		end
	end
	if openButton and (isTouchDevice or camera.ViewportSize.X < 850) then
		openButton.Size = UDim2.fromOffset(58, 58)
		openButton.Position = UDim2.new(0, 14, 1, -76)
	end
end

local function adaptRadio()
	local gui = playerGui:FindFirstChild("RadioGUI")
	if not gui then return end
	local panel = gui:FindFirstChild("GUI_RADIO")
	local button = gui:FindFirstChild("BTN_RADIO")
	if panel then
		local scale = ensureScale(panel, "MobileAdapterScale")
		if isTouchDevice or camera.ViewportSize.X < 850 then
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.fromScale(0.5, 0.5)
			if panel.Size.X.Scale > 0.4 or panel.Size.Y.Scale > 0.4 then
				scale.Scale = 1
			else
				scale.Scale = clampScale(520, 430, 0.72)
			end
		else
			scale.Scale = 1
		end
	end
	if button and (isTouchDevice or camera.ViewportSize.X < 850) then
		button.Size = UDim2.fromOffset(58, 58)
		button.Position = UDim2.new(1, -76, 1, -76)
	end
end

local function adaptMobileButton()
	local gui = playerGui:FindFirstChild("Mobile")
	if not gui then return end
	local runButton = gui:FindFirstChild("Correr")
	if runButton and (isTouchDevice or camera.ViewportSize.X < 850) then
		runButton.Size = UDim2.fromOffset(62, 62)
		runButton.Position = UDim2.new(1, -86, 1, -150)
	end
end

local function adaptAll()
	adaptArmario()
	adaptLoja()
	adaptRadio()
	adaptMobileButton()
end

playerGui.ChildAdded:Connect(function()
	task.defer(adaptAll)
end)

camera:GetPropertyChangedSignal("ViewportSize"):Connect(adaptAll)
task.defer(adaptAll)
