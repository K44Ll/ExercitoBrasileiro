local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Theme = require(ReplicatedStorage:WaitForChild("UITheme"))

local managedScreens = {
	["RadioGUI"] = true,
	["Armario-Armario"] = true,
	["Loja"] = true,
	["Prancheta"] = true,
	["KillFeedGUI"] = true,
	["TorreUI"] = true,
	["ConfiguracoesUI"] = true,
	["EconomiaGUI"] = true,
	["ViagemRapidaGUI"] = true,
	["MainMenu"] = true,
	["PrisaoOficialGui"] = true,
	["PrisaoPresoGui"] = true,
	["PrivateServerGui"] = true,
	["HeistHUD"] = true,
	["HackMinigameGUI"] = true,
	["LojaKaliGUI"] = true,
	["PixGUI"] = true,
	["AdminBarGui"] = true,
}

local displayOrders = {
	EconomiaGUI = 40,
	KillFeedGUI = 60,
	RadioGUI = 100,
	Loja = 110,
	["Armario-Armario"] = 120,
	ViagemRapidaGUI = 125,
	TorreUI = 130,
	Prancheta = 140,
	ConfiguracoesUI = 150,
	HeistHUD = 200,
	LojaKaliGUI = 220,
	PixGUI = 230,
	HackMinigameGUI = 240,
	PrivateServerGui = 250,
	PrisaoOficialGui = 260,
	PrisaoPresoGui = 270,
	AdminBarGui = 300,
	MainMenu = 1000,
}

local ignoredAncestors = {
	HDAdminInterface = true,
	TopbarStandard = true,
	Chat = true,
}

local function colorKey(color)
	return string.format(
		"%d,%d,%d",
		math.round(color.R * 255),
		math.round(color.G * 255),
		math.round(color.B * 255)
	)
end

local colorMap = {}
local function mapColor(r, g, b, target)
	colorMap[string.format("%d,%d,%d", r, g, b)] = target
end

for _, entry in ipairs({
	{10, 16, 10, Theme.Colors.Background},
	{12, 8, 20, Theme.Colors.Background},
	{8, 11, 8, Theme.Colors.Background},
	{15, 15, 20, Theme.Colors.Background},
	{18, 19, 32, Theme.Colors.Background},
	{20, 20, 20, Theme.Colors.Background},
	{20, 20, 25, Theme.Colors.Background},
	{20, 25, 30, Theme.Colors.Background},
	{18, 28, 18, Theme.Colors.Surface},
	{22, 14, 38, Theme.Colors.Surface},
	{25, 27, 44, Theme.Colors.Surface},
	{25, 25, 30, Theme.Colors.Surface},
	{30, 30, 40, Theme.Colors.SurfaceRaised},
	{30, 40, 50, Theme.Colors.SurfaceRaised},
	{40, 40, 50, Theme.Colors.SurfaceRaised},
	{72, 200, 72, Theme.Colors.Accent},
	{100, 150, 77, Theme.Colors.Accent},
	{160, 90, 255, Theme.Colors.Accent},
	{59, 130, 246, Theme.Colors.Accent},
	{0, 255, 100, Theme.Colors.AccentStrong},
	{0, 150, 100, Theme.Colors.Accent},
	{0, 150, 50, Theme.Colors.AccentDim},
	{40, 110, 40, Theme.Colors.AccentDim},
	{90, 45, 160, Theme.Colors.AccentDim},
	{50, 90, 50, Theme.Colors.Border},
	{80, 50, 130, Theme.Colors.Border},
	{38, 42, 68, Theme.Colors.Border},
	{210, 230, 210, Theme.Colors.Text},
	{220, 210, 240, Theme.Colors.Text},
	{230, 232, 245, Theme.Colors.Text},
	{120, 150, 120, Theme.Colors.TextMuted},
	{140, 148, 180, Theme.Colors.TextMuted},
	{150, 150, 160, Theme.Colors.TextMuted},
	{195, 45, 45, Theme.Colors.Danger},
	{200, 50, 50, Theme.Colors.Danger},
	{180, 30, 30, Theme.Colors.Danger},
}) do
	mapColor(entry[1], entry[2], entry[3], entry[4])
end

local function getScreenGui(instance)
	if instance:IsA("ScreenGui") then
		return instance
	end
	return instance:FindFirstAncestorWhichIsA("ScreenGui")
end

local function shouldIgnore(instance)
	for name in pairs(ignoredAncestors) do
		if instance:FindFirstAncestor(name) then
			return true
		end
	end
	return false
end

local function isManaged(instance)
	local screenGui = getScreenGui(instance)
	return screenGui and managedScreens[screenGui.Name] == true and not shouldIgnore(instance)
end

local function ensureCorner(object, radius)
	local corner = object:FindFirstChildOfClass("UICorner")
	if not corner then
		corner = Instance.new("UICorner")
		corner.Parent = object
	end
	if corner.CornerRadius.Scale == 0 then
		corner.CornerRadius = UDim.new(0, math.min(radius, Theme.Radius.Control))
	end
	return corner
end

local function ensurePanelStroke(object)
	local stroke = object:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Parent = object
	end
	stroke.Color = Theme.Colors.Border
	stroke.Thickness = 1
	stroke.Transparency = 0.15
	return stroke
end

local function hookButton(button)
	if button:GetAttribute("CustomHover") then return end
	if button:GetAttribute("UnifiedHoverHooked") then return end
	if button:GetAttribute("HoverHooked") then return end
	if button.BackgroundTransparency >= 1 then return end
	if button.Name == "Overlay" or button.Name == "Header" or button.Name == "ToggleBg" then return end

	button:SetAttribute("UnifiedHoverHooked", true)
	button.AutoButtonColor = false

	local baseColor = button.BackgroundColor3
	local hoverTween = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	button.MouseEnter:Connect(function()
		if button:GetAttribute("CustomHover") then return end
		if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then return end
		baseColor = button.BackgroundColor3
		TweenService:Create(button, hoverTween, {
			BackgroundColor3 = baseColor:Lerp(Color3.new(1, 1, 1), 0.1),
		}):Play()
	end)

	button.MouseLeave:Connect(function()
		if button:GetAttribute("CustomHover") then return end
		TweenService:Create(button, hoverTween, {BackgroundColor3 = baseColor}):Play()
	end)

	button.MouseButton1Down:Connect(function()
		baseColor = button.BackgroundColor3
		TweenService:Create(button, hoverTween, {
			BackgroundColor3 = baseColor:Lerp(Color3.new(0, 0, 0), 0.12),
		}):Play()
	end)

	button.MouseButton1Up:Connect(function()
		TweenService:Create(button, hoverTween, {BackgroundColor3 = baseColor}):Play()
	end)
end

local function styleObject(object)
	if not isManaged(object) then return end

	if object:IsA("UIGradient") then
		-- Mantem gradientes intencionais do menu principal; normaliza o resto
		local screen = getScreenGui(object)
		if not (screen and screen.Name == "MainMenu") then
			object.Enabled = false
		end
		return
	end

	if object:IsA("UIStroke") then
		object.Color = colorMap[colorKey(object.Color)] or object.Color
		object.Thickness = math.min(object.Thickness, 1.5)
		return
	end

	if object:IsA("UICorner") then
		if object.CornerRadius.Scale == 0 and object.CornerRadius.Offset > Theme.Radius.Panel then
			object.CornerRadius = UDim.new(0, Theme.Radius.Panel)
		end
		return
	end

	if not object:IsA("GuiObject") then return end
	object.BorderSizePixel = 0

	local mappedBackground = colorMap[colorKey(object.BackgroundColor3)]
	if mappedBackground then
		object.BackgroundColor3 = mappedBackground
	end

	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		local mappedText = colorMap[colorKey(object.TextColor3)]
		if mappedText then
			object.TextColor3 = mappedText
		end

		if object.Font == Enum.Font.Michroma or object.Font == Enum.Font.Code then
			object.Font = object:IsA("TextButton") and Theme.Fonts.Bold or Theme.Fonts.Medium
		elseif object:IsA("TextButton") then
			object.Font = Theme.Fonts.Bold
		elseif object:IsA("TextBox") then
			object.Font = Theme.Fonts.Medium
		end

		if object.TextSize > 0 and object.TextSize < 12 then
			object.TextSize = 12
		end
	end

	if object:IsA("TextBox") then
		object.PlaceholderColor3 = Theme.Colors.TextMuted
		if object.BackgroundTransparency < 1 then
			ensureCorner(object, Theme.Radius.Control)
		end
	elseif object:IsA("GuiButton") then
		if object.BackgroundTransparency < 1 then
			ensureCorner(object, Theme.Radius.Control)
		end
		hookButton(object)
	elseif object:IsA("ScrollingFrame") then
		object.ScrollBarImageColor3 = Theme.Colors.Accent
		object.ScrollBarThickness = math.clamp(object.ScrollBarThickness, 3, 6)
	end
end

local function ensureMaxSize(object, maxSize)
	local constraint = object:FindFirstChild("UnifiedMaxSize")
	if not constraint then
		constraint = Instance.new("UISizeConstraint")
		constraint.Name = "UnifiedMaxSize"
		constraint.Parent = object
	end
	constraint.MaxSize = maxSize
	return constraint
end

local function ensureTouchTarget(button)
	if not button or not button:IsA("GuiButton") then return end
	local constraint = button:FindFirstChild("UnifiedTouchTarget")
	if not constraint then
		constraint = Instance.new("UISizeConstraint")
		constraint.Name = "UnifiedTouchTarget"
		constraint.Parent = button
	end
	constraint.MinSize = Vector2.new(44, 44)
end

local function centerResponsivePanel(panel, mobileSize, maxSize)
	if not panel then return end
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = mobileSize
	ensureMaxSize(panel, maxSize)
	ensureCorner(panel, Theme.Radius.Panel)
	ensurePanelStroke(panel)
end

local function getCamera()
	return workspace.CurrentCamera
end

local function isSmallScreen()
	local camera = getCamera()
	if not camera then return UserInputService.TouchEnabled end
	local viewport = camera.ViewportSize
	return UserInputService.TouchEnabled
		or viewport.X < Theme.Breakpoints.SmallWidth
		or viewport.Y < Theme.Breakpoints.ShortHeight
end

local function ensureScale(panel, name)
	local scale = panel:FindFirstChild(name)
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = name
		scale.Parent = panel
	end
	return scale
end

local function fitFixedPanel(panel, baseWidth, baseHeight, placement)
	local camera = getCamera()
	if not panel or not camera then return end

	local viewport = camera.ViewportSize
	local scale = ensureScale(panel, "UnifiedResponsiveScale")
	local target = math.min(
		1,
		(viewport.X - Theme.Spacing.ScreenMargin * 2) / baseWidth,
		(viewport.Y - 56) / baseHeight
	)
	scale.Scale = math.clamp(target, 0.68, 1)

	if placement == "bottom" then
		panel.AnchorPoint = Vector2.new(0.5, 1)
		panel.Position = UDim2.fromScale(0.5, 0.96)
	elseif placement == "bottomRight" then
		panel.AnchorPoint = Vector2.new(1, 1)
		panel.Position = UDim2.fromScale(0.98, 0.96)
	else
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.5)
	end

	ensureCorner(panel, Theme.Radius.Panel)
	ensurePanelStroke(panel)
end

local function findFixedFrame(screenGui, width, height)
	for _, descendant in ipairs(screenGui:GetDescendants()) do
		if descendant:IsA("Frame")
			and descendant.Size.X.Scale == 0
			and descendant.Size.Y.Scale == 0
			and math.abs(descendant.Size.X.Offset - width) <= 2
			and math.abs(descendant.Size.Y.Offset - height) <= 2
		then
			return descendant
		end
	end
end

local function applySafeArea(screenGui)
	if screenGui.Name == "MainMenu" or screenGui.Name == "PrivateServerGui" then return end
	screenGui.IgnoreGuiInset = false
	pcall(function()
		screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		screenGui.ClipToDeviceSafeArea = true
	end)
end

local function adaptStaticScreens()
	local small = isSmallScreen()

	local radio = playerGui:FindFirstChild("RadioGUI")
	if radio then
		local panel = radio:FindFirstChild("GUI_RADIO")
		if small then
			centerResponsivePanel(panel, UDim2.fromScale(0.86, 0.88), Vector2.new(360, 600))
		end
		local button = radio:FindFirstChild("BTN_RADIO")
		if button and small then
			button.Size = UDim2.fromOffset(56, 56)
			button.Position = UDim2.fromScale(0.02, 0.24)
		end
	end

	local armario = playerGui:FindFirstChild("Armario-Armario")
	if armario and small then
		centerResponsivePanel(armario:FindFirstChild("bg"), UDim2.fromScale(0.96, 0.9), Vector2.new(1100, 650))
	end

	local loja = playerGui:FindFirstChild("Loja")
	if loja then
		if small then
			centerResponsivePanel(loja:FindFirstChild("Frame"), UDim2.fromScale(0.96, 0.9), Vector2.new(920, 620))
		end
		local button = loja:FindFirstChild("BTN_OPENLOJA")
		if button and small then
			button.Size = UDim2.fromOffset(56, 56)
			button.Position = UDim2.fromScale(0.02, 0.39)
		end
		if small then
			ensureTouchTarget(loja:FindFirstChild("BTN_FECHA", true))
		end
	end

	local prancheta = playerGui:FindFirstChild("Prancheta")
	if prancheta and small then
		for _, name in ipairs({"BTN_Lista", "Limpa", "Click", "Confirmar"}) do
			ensureTouchTarget(prancheta:FindFirstChild(name, true))
		end
		local popup = prancheta:FindFirstChild("POPUP_LISTA")
		if popup then
			ensureTouchTarget(popup:FindFirstChildWhichIsA("TextButton"))
		end
	end

	local config = playerGui:FindFirstChild("ConfiguracoesUI")
	if config and small then
		centerResponsivePanel(config:FindFirstChild("MainPanel"), UDim2.fromScale(0.92, 0.88), Vector2.new(520, 560))
		ensureTouchTarget(config:FindFirstChild("CloseBtn", true))
	end

	local viagem = playerGui:FindFirstChild("ViagemRapidaGUI")
	if viagem and small then
		centerResponsivePanel(viagem:FindFirstChild("MainFrame"), UDim2.fromScale(0.92, 0.82), Vector2.new(620, 520))
		ensureTouchTarget(viagem:FindFirstChild("BtnFechar", true))
	end

	local torre = playerGui:FindFirstChild("TorreUI")
	if torre and small then
		centerResponsivePanel(torre:FindFirstChild("Frame"), UDim2.fromScale(0.82, 0.78), Vector2.new(360, 420))
		ensureTouchTarget(torre:FindFirstChildWhichIsA("TextButton", true))
	end

	local killFeed = playerGui:FindFirstChild("KillFeedGUI")
	if killFeed then
		local list = killFeed:FindFirstChild("ListFrame")
		if list and small then
			list.AnchorPoint = Vector2.new(1, 0)
			list.Position = UDim2.fromScale(0.98, 0.03)
			list.Size = UDim2.fromScale(0.44, 0.25)
			ensureMaxSize(list, Vector2.new(350, 220))
		end
	end

	local mobile = playerGui:FindFirstChild("Mobile")
	local runButton = mobile and mobile:FindFirstChild("Correr")
	if runButton and small then
		runButton.Size = UDim2.fromOffset(64, 64)
		runButton.Position = UDim2.new(1, -86, 1, -150)
	end
end

local function adaptRuntimeScreen(screenGui)
	local name = screenGui.Name

	if name == "PrisaoOficialGui" then
		fitFixedPanel(findFixedFrame(screenGui, 420, 300), 420, 300)
	elseif name == "PixGUI" then
		fitFixedPanel(findFixedFrame(screenGui, 350, 400), 350, 400)
	elseif name == "HackMinigameGUI" then
		fitFixedPanel(findFixedFrame(screenGui, 400, 300), 400, 300)
	elseif name == "LojaKaliGUI" then
		fitFixedPanel(findFixedFrame(screenGui, 300, 300), 300, 300)
	elseif name == "AdminBarGui" then
		fitFixedPanel(screenGui:FindFirstChild("MainFrame"), 450, 50, "bottom")
	elseif name == "HeistHUD" then
		fitFixedPanel(screenGui:FindFirstChildOfClass("Frame"), 200, 50, "bottomRight")
	end
end

local function styleScreen(screenGui)
	if not managedScreens[screenGui.Name] then return end
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = displayOrders[screenGui.Name] or screenGui.DisplayOrder
	applySafeArea(screenGui)
	for _, descendant in ipairs(screenGui:GetDescendants()) do
		styleObject(descendant)
	end
	adaptRuntimeScreen(screenGui)
end

local layoutQueued = false
local function adaptAll()
	if layoutQueued then return end
	layoutQueued = true
	task.defer(function()
		layoutQueued = false
		for _, child in ipairs(playerGui:GetChildren()) do
			if child:IsA("ScreenGui") and managedScreens[child.Name] then
				styleScreen(child)
			end
		end
		adaptStaticScreens()
	end)
end

for _, child in ipairs(playerGui:GetChildren()) do
	if child:IsA("ScreenGui") then
		styleScreen(child)
	end
end

playerGui.ChildAdded:Connect(function(child)
	if not child:IsA("ScreenGui") then return end
	task.defer(function()
		styleScreen(child)
		adaptAll()
	end)
end)

playerGui.DescendantAdded:Connect(function(descendant)
	if isManaged(descendant) then
		task.defer(function()
			styleObject(descendant)
			-- Nao reaplicar o layout estatico aqui: cada label/botao novo
			-- re-centralizava paineis e resetava tamanhos (ver relatorio U-05).
		end)
	end
end)

local camera = getCamera()
if camera then
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(adaptAll)
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local current = getCamera()
	if current then
		current:GetPropertyChangedSignal("ViewportSize"):Connect(adaptAll)
	end
	adaptAll()
end)

task.delay(1, adaptAll)