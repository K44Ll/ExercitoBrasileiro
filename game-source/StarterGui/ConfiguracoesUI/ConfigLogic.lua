local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local gui = script.Parent
local openBtn = gui:WaitForChild("OpenConfigBtn")
local panel = gui:WaitForChild("MainPanel")
local closeBtn = panel:WaitForChild("CloseBtn")
local list = panel:WaitForChild("ListFrame")

-- TEMA
local BG     = Color3.fromRGB(10, 16, 10)
local PANEL  = Color3.fromRGB(18, 28, 18)
local ACCENT = Color3.fromRGB(72, 200, 72)
local ACCDIM = Color3.fromRGB(40, 110, 40)
local RED    = Color3.fromRGB(195, 45, 45)
local TEXT   = Color3.fromRGB(210, 230, 210)
local TXTDIM = Color3.fromRGB(120, 150, 120)
local STROKE = Color3.fromRGB(50, 90, 50)

local function makeCorner(r, parent)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end

local function applyTheme()
	-- Painel principal
	panel.BackgroundColor3 = BG
	panel.BorderSizePixel = 0
	local pc = panel:FindFirstChildOfClass("UICorner")
	if pc then pc.CornerRadius = UDim.new(0, 14) else makeCorner(14, panel) end
	local ps = panel:FindFirstChildOfClass("UIStroke")
	if ps then
		ps.Color = STROKE
		ps.Thickness = 1.5
		ps.Transparency = 0
	else
		local s = Instance.new("UIStroke")
		s.Color = STROKE
		s.Thickness = 1.5
		s.Parent = panel
	end

	-- Linha decorativa
	local hline = panel:FindFirstChild("HeaderLine")
	if not hline then
		hline = Instance.new("Frame")
		hline.Name = "HeaderLine"
		hline.Size = UDim2.new(0.8, 0, 0, 2)
		hline.Position = UDim2.new(0.1, 0, 0, 0)
		hline.BackgroundColor3 = ACCENT
		hline.BorderSizePixel = 0
		hline.ZIndex = 3
		hline.Parent = panel
		makeCorner(1, hline)
	end

	-- Titulo
	local title = panel:FindFirstChild("Title")
	if title then
		title.BackgroundTransparency = 1
		title.TextColor3 = TEXT
		title.Font = Enum.Font.GothamBlack
	end

	-- Botao fechar
	closeBtn.BackgroundColor3 = RED
	closeBtn.TextColor3 = Color3.new(1,1,1)
	closeBtn.Font = Enum.Font.GothamBold
	local cc = closeBtn:FindFirstChildOfClass("UICorner")
	if not cc then makeCorner(8, closeBtn) end

	-- Botao abrir revertido para o original (as propriedades originais estão setadas na UI, nao precisamos alterar via script aqui)
	openBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 25) -- Aproximacao do original
	openBtn.TextColor3 = Color3.fromRGB(27, 42, 53)
	openBtn.Font = Enum.Font.GothamBold
	local os2 = openBtn:FindFirstChildOfClass("UIStroke")
	if os2 then
		os2:Destroy()
	end

	-- ListFrame
	list.BackgroundTransparency = 1
	list.ScrollBarImageColor3 = ACCENT
	list.ScrollBarThickness = 3
end

applyTheme()

-- O UIAspectRatioConstraint do template (1.8) contradiz o painel vertical (350x450).
-- Normaliza para a proporcao real do painel para os tweens de tamanho funcionarem.
local panelAspect = panel:FindFirstChildOfClass("UIAspectRatioConstraint")
if panelAspect then
	panelAspect.AspectRatio = 350 / 450
	panelAspect.AspectType = Enum.AspectType.FitWithinMaxSize
	panelAspect.DominantAxis = Enum.DominantAxis.Width
end

-- Mobile Detection
local OnMobile = player:WaitForChild("PlayerScripts"):WaitForChild("Data"):WaitForChild("OnMobile", 5)
local isMobile = OnMobile and OnMobile.Value or false

if _G.ConfigIcon then
	pcall(function() _G.ConfigIcon:destroy() end)
	_G.ConfigIcon = nil
end

local isOpen = false
local autoJJS = player:GetAttribute("Config_AutoJJS")
if autoJJS == nil then autoJJS = false end
local muteRadios = player:GetAttribute("Config_MuteRadios")
if muteRadios == nil then muteRadios = false end
local volume = player:GetAttribute("Config_Volume")
if volume == nil then volume = 0.5 end

player:SetAttribute("Config_AutoJJS", autoJJS)
player:SetAttribute("Config_MuteRadios", muteRadios)
player:SetAttribute("Config_Volume", volume)

if isMobile then
	local sizeConstraint = panel:FindFirstChild("UISizeConstraint")
	if not sizeConstraint then
		sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MaxSize = Vector2.new(350, 420)
		sizeConstraint.Parent = panel
	end
	panel.Size = UDim2.new(0.9, 0, 0.85, 0)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
end

local function togglePanel()
	isOpen = not isOpen
	if isOpen then
		panel.Visible = true
		local startSize  = isMobile and UDim2.new(0.8, 0, 0.75, 0) or UDim2.new(0, 300, 0, 400)
		local targetSize = isMobile and UDim2.new(0.9, 0, 0.85, 0) or UDim2.new(0, 350, 0, 450)
		panel.Size = startSize
		TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Size = targetSize}):Play()
		if _G.ConfigIcon and not _G.ConfigIcon.isSelected then
			_G.ConfigIcon:select()
		end
	else
		local targetSize = isMobile and UDim2.new(0.8, 0, 0.75, 0) or UDim2.new(0, 300, 0, 400)
		local tw = TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = targetSize})
		tw:Play()
		tw.Completed:Wait()
		panel.Visible = false
		if _G.ConfigIcon and _G.ConfigIcon.isSelected then
			_G.ConfigIcon:deselect()
		end
	end
end

if isMobile then
	openBtn.Visible = false
	local Icon = require(game.Workspace.TopbarPlus.Icon)
	local topbarIcon = Icon.new()
		:setLabel("Config")
		:setOrder(5)
	_G.ConfigIcon = topbarIcon
	topbarIcon.selected:Connect(function()
		if not isOpen then togglePanel() end
	end)
	topbarIcon.deselected:Connect(function()
		if isOpen then togglePanel() end
	end)
else
	openBtn.Activated:Connect(togglePanel)
end

closeBtn.Activated:Connect(togglePanel)

-- Toggles
local function setupToggle(frame, varName, attributeName)
	local btn = frame:WaitForChild("ToggleBg")
	local knob = btn:WaitForChild("Knob")
	local state = player:GetAttribute(attributeName) == true

	-- Aplicar tema ao toggle
	btn.BackgroundColor3 = PANEL
	local bs = btn:FindFirstChildOfClass("UIStroke")
	if bs then bs.Color = STROKE end

	local function updateVisuals()
		local targetX = state and UDim2.new(1, -24, 0.5, -11) or UDim2.new(0, 2, 0.5, -11)
		local targetColor = state and ACCENT or Color3.fromRGB(40, 40, 50)
		TweenService:Create(knob, TweenInfo.new(0.2), {Position = targetX}):Play()
		TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = targetColor}):Play()
	end

	btn.Activated:Connect(function()
		state = not state
		player:SetAttribute(attributeName, state)
		updateVisuals()
	end)

	-- Mantem o visual sincronizado se o atributo mudar por outro sistema
	player:GetAttributeChangedSignal(attributeName):Connect(function()
		local value = player:GetAttribute(attributeName) == true
		if value ~= state then
			state = value
			updateVisuals()
		end
	end)

	updateVisuals()
end

setupToggle(list:WaitForChild("AutoJJS"), "autoJJS", "Config_AutoJJS")
setupToggle(list:WaitForChild("Radios"), "muteRadios", "Config_MuteRadios")

-- Slider
local volumeFrame = list:WaitForChild("Volume")
local sliderBg = volumeFrame:WaitForChild("SliderBg")
local fill = sliderBg:WaitForChild("Fill")

-- Tema slider
sliderBg.BackgroundColor3 = PANEL
fill.BackgroundColor3 = ACCENT
local sc = sliderBg:FindFirstChildOfClass("UICorner")
if not sc then makeCorner(4, sliderBg) end
local fc = fill:FindFirstChildOfClass("UICorner")
if not fc then makeCorner(4, fill) end

local dragging = false

local function setSliderVisual(percent)
	fill.Size = UDim2.new(percent, 0, 1, 0)
end

local function updateSlider(input)
	local absPos = sliderBg.AbsolutePosition.X
	local absSize = sliderBg.AbsoluteSize.X
	local mouseX = input.Position.X
	local percent = math.clamp((mouseX - absPos) / absSize, 0, 1)
	setSliderVisual(percent)
	player:SetAttribute("Config_Volume", percent)
end

-- Sincroniza o visual do slider com o atributo (inclusive mudancas externas)
setSliderVisual(player:GetAttribute("Config_Volume") or 0.5)
player:GetAttributeChangedSignal("Config_Volume"):Connect(function()
	local value = player:GetAttribute("Config_Volume")
	if value and not dragging then
		setSliderVisual(value)
	end
end)

sliderBg.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		updateSlider(input)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		updateSlider(input)
	end
end)
