local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local gui = script.Parent
local openBtn = gui:WaitForChild("OpenConfigBtn")
local panel = gui:WaitForChild("MainPanel")
local closeBtn = panel:WaitForChild("CloseBtn")
local list = panel:WaitForChild("ListFrame")

-- TEMA (tokens: ReplicatedStorage.UITheme)
local GuiService = game:GetService("GuiService")
local Theme = require(game:GetService("ReplicatedStorage"):WaitForChild("UITheme"))
local UINavigation = require(game:GetService("ReplicatedStorage"):WaitForChild("UINavigation"))
local C = Theme.Colors
local R = Theme.Radius

local function makeCorner(r, parent)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end

local function applyTheme()
	panel.BackgroundColor3 = C.Surface
	panel.BorderSizePixel = 0
	local pc = panel:FindFirstChildOfClass("UICorner")
	if pc then pc.CornerRadius = UDim.new(0, R.Panel) else makeCorner(R.Panel, panel) end
	local ps = panel:FindFirstChildOfClass("UIStroke")
	if ps then
		ps.Color = C.Border
		ps.Thickness = Theme.Stroke.Thickness
		ps.Transparency = 0
	end

	local hline = panel:FindFirstChild("HeaderLine")
	if not hline then
		hline = Instance.new("Frame")
		hline.Name = "HeaderLine"
		hline.Size = UDim2.new(1, -32, 0, 1)
		hline.Position = UDim2.fromOffset(16, 48)
		hline.BackgroundColor3 = C.Border
		hline.BorderSizePixel = 0
		hline.ZIndex = 3
		hline.Parent = panel
		makeCorner(1, hline)
	end

	local title = panel:FindFirstChild("Title")
	if title then
		title.BackgroundTransparency = 1
		title.TextColor3 = C.Text
		title.Font = Theme.Typography.Family.Display
		title.TextSize = 20
	end

	closeBtn.BackgroundColor3 = C.SurfaceRaised
	closeBtn.TextColor3 = C.Danger
	closeBtn.Font = Theme.Fonts.Bold
	local cc = closeBtn:FindFirstChildOfClass("UICorner")
	if cc then cc.CornerRadius = UDim.new(0, R.Control) else makeCorner(R.Control, closeBtn) end

	openBtn.BackgroundColor3 = C.SurfaceRaised
	openBtn.TextColor3 = C.Text
	openBtn.Font = Theme.Fonts.Bold
	openBtn.TextSize = 24

	list.BackgroundTransparency = 1
	list.ScrollBarImageColor3 = C.Border
	list.ScrollBarThickness = 4
end

applyTheme()

-- UIAspectRatioConstraint removido: painel responsivo (Scale + UISizeConstraint).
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
		local startSize  = UDim2.fromScale(0.8, 0.7)
		local targetSize = UDim2.fromScale(0.9, 0.8)
		local dur = GuiService.ReducedMotionEnabled and 0 or Theme.Motion.Base
		panel.Size = startSize
		TweenService:Create(panel, TweenInfo.new(dur, Theme.Motion.Easing, Theme.Motion.EasingDirection), {Size = targetSize}):Play()
		if _G.ConfigIcon and not _G.ConfigIcon.isSelected then
			_G.ConfigIcon:select()
		end
	else
		local targetSize = UDim2.fromScale(0.8, 0.7)
		local dur = GuiService.ReducedMotionEnabled and 0 or Theme.Motion.Fast
		local tw = TweenService:Create(panel, TweenInfo.new(dur, Theme.Motion.Easing, Enum.EasingDirection.In), {Size = targetSize})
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

	-- Tema do toggle (tokens)
	btn.BackgroundColor3 = Theme.Colors.SurfaceSunken
	btn.TextColor3 = Theme.Colors.TextMuted

	local function updateVisuals()
		local targetX = state and UDim2.new(1, -24, 0.5, -11) or UDim2.new(0, 2, 0.5, -11)
		local targetColor = state and Theme.Colors.Accent or Theme.Colors.SurfaceSunken
		local dur = GuiService.ReducedMotionEnabled and 0 or Theme.Motion.Fast
		btn.Text = state and "LIGADO" or "DESLIGADO"
		btn.TextColor3 = state and Theme.Colors.TextOnAccent or Theme.Colors.TextMuted
		btn.TextXAlignment = state and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
		TweenService:Create(knob, TweenInfo.new(dur), {Position = targetX}):Play()
		TweenService:Create(btn, TweenInfo.new(dur), {BackgroundColor3 = targetColor}):Play()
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

-- Tema slider (tokens)
fill.BackgroundColor3 = Theme.Colors.Accent
local sc = sliderBg:FindFirstChildOfClass("UICorner")
if sc then sc.CornerRadius = UDim.new(1, 0) else makeCorner(1, sliderBg) end
local fc = fill:FindFirstChildOfClass("UICorner")
if fc then fc.CornerRadius = UDim.new(1, 0) else makeCorner(1, fill) end

local dragging = false

local function setSliderVisual(percent)
	fill.Size = UDim2.new(percent, 0, 0, 6)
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

-- Gamepad/teclado: D-pad e setas ajustam o volume quando o slider esta selecionado
UINavigation.bindSlider(sliderBg, {
	step = 0.05,
	get = function()
		return player:GetAttribute("Config_Volume") or 0.5
	end,
	set = function(value)
		setSliderVisual(value)
		player:SetAttribute("Config_Volume", value)
	end,
})

UINavigation.attach(panel)
