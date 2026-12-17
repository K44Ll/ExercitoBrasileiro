local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local loadingFinished = ReplicatedStorage:WaitForChild("LoadingFinished")

local controls = nil
pcall(function()
	local playerScripts = player:WaitForChild("PlayerScripts", 10)
	local playerModule = playerScripts and playerScripts:WaitForChild("PlayerModule", 10)
	if not playerModule then return end
	controls = require(playerModule):GetControls()
end)
local menuEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("MainMenuEvent")
local UINavigation = require(ReplicatedStorage:WaitForChild("UINavigation"))

local notifiedLoaded = false
local playPressed = false

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MainMenu"
screenGui.IgnoreGuiInset = false
screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
screenGui.ClipToDeviceSafeArea = true
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 1000
screenGui.Parent = playerGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.fromScale(1, 1)
mainFrame.BackgroundColor3 = Color3.fromRGB(8, 11, 8)
mainFrame.BorderSizePixel = 0
mainFrame.Parent = screenGui

local gradient = Instance.new("UIGradient")
gradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(7, 10, 8)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(20, 28, 18)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(6, 7, 6)),
})
gradient.Rotation = 25
gradient.Parent = mainFrame

local vignette = Instance.new("Frame")
vignette.Size = UDim2.fromScale(1, 1)
vignette.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
vignette.BackgroundTransparency = 0.68
vignette.BorderSizePixel = 0
vignette.Parent = mainFrame

local content = Instance.new("Frame")
content.AnchorPoint = Vector2.new(0.5, 0.5)
content.Position = UDim2.fromScale(0.5, 0.5)
content.Size = UDim2.fromScale(0.82, 0.68)
content.BackgroundTransparency = 1
content.Parent = mainFrame

local title = Instance.new("TextLabel")
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.fromScale(0.5, 0.04)
title.Size = UDim2.fromScale(1, 0.18)
title.BackgroundTransparency = 1
title.Text = "EXERCITO BRASILEIRO"
title.TextColor3 = Color3.fromRGB(234, 241, 223)
title.Font = Enum.Font.GothamBlack
title.TextScaled = true
title.Parent = content

local titleConstraint = Instance.new("UITextSizeConstraint")
titleConstraint.MinTextSize = 26
titleConstraint.MaxTextSize = 58
titleConstraint.Parent = title

local subtitle = Instance.new("TextLabel")
subtitle.AnchorPoint = Vector2.new(0.5, 0)
subtitle.Position = UDim2.fromScale(0.5, 0.22)
subtitle.Size = UDim2.fromScale(0.86, 0.08)
subtitle.BackgroundTransparency = 1
subtitle.Text = "CARREGANDO SISTEMAS"
subtitle.TextColor3 = Color3.fromRGB(166, 184, 153)
subtitle.Font = Enum.Font.GothamBold
subtitle.TextScaled = true
subtitle.Parent = content

local subtitleConstraint = Instance.new("UITextSizeConstraint")
subtitleConstraint.MinTextSize = 12
subtitleConstraint.MaxTextSize = 22
subtitleConstraint.Parent = subtitle

local progressShell = Instance.new("Frame")
progressShell.AnchorPoint = Vector2.new(0.5, 0)
progressShell.Position = UDim2.fromScale(0.5, 0.34)
progressShell.Size = UDim2.fromScale(0.56, 0.035)
progressShell.BackgroundColor3 = Color3.fromRGB(25, 33, 24)
progressShell.BorderSizePixel = 0
progressShell.Parent = content

local progressCorner = Instance.new("UICorner")
progressCorner.CornerRadius = UDim.new(1, 0)
progressCorner.Parent = progressShell

local progressStroke = Instance.new("UIStroke")
progressStroke.Color = Color3.fromRGB(88, 115, 75)
progressStroke.Thickness = 1
progressStroke.Transparency = 0.15
progressStroke.Parent = progressShell

local progressBar = Instance.new("Frame")
progressBar.Size = UDim2.fromScale(0, 1)
progressBar.BackgroundColor3 = Color3.fromRGB(100, 150, 77)
progressBar.BorderSizePixel = 0
progressBar.Parent = progressShell

local progressBarCorner = Instance.new("UICorner")
progressBarCorner.CornerRadius = UDim.new(1, 0)
progressBarCorner.Parent = progressBar

local buttonHolder = Instance.new("Frame")
buttonHolder.AnchorPoint = Vector2.new(0.5, 0)
buttonHolder.Position = UDim2.fromScale(0.5, 0.47)
buttonHolder.Size = UDim2.fromOffset(280, 132)
buttonHolder.BackgroundTransparency = 1
buttonHolder.Visible = false
buttonHolder.Parent = content

local buttonLayout = Instance.new("UIListLayout")
buttonLayout.Padding = UDim.new(0, 14)
buttonLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
buttonLayout.SortOrder = Enum.SortOrder.LayoutOrder
buttonLayout.Parent = buttonHolder

local function makeButton(name, text, layoutOrder, fillColor)
	local button = Instance.new("TextButton")
	button.Name = name
	button.LayoutOrder = layoutOrder
	button.Size = UDim2.new(1, 0, 0, 54)
	button.BackgroundColor3 = fillColor
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Text = text
	button.TextColor3 = Color3.fromRGB(245, 248, 238)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 18
	button.Parent = buttonHolder

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(175, 205, 135)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.18
	stroke.Parent = button

	return button
end

local playButton = makeButton("PlayButton", "PLAY", 1, Color3.fromRGB(42, 84, 40))
local creditsButton = makeButton("CreditsButton", "CREDITOS", 2, Color3.fromRGB(25, 31, 24))

local creditsPanel = Instance.new("Frame")
creditsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
creditsPanel.Position = UDim2.fromScale(0.5, 0.54)
creditsPanel.Size = UDim2.fromOffset(420, 220)
creditsPanel.BackgroundColor3 = Color3.fromRGB(12, 17, 12)
creditsPanel.BorderSizePixel = 0
creditsPanel.Visible = false
creditsPanel.Parent = content

local creditsCorner = Instance.new("UICorner")
creditsCorner.CornerRadius = UDim.new(0, 8)
creditsCorner.Parent = creditsPanel

local creditsStroke = Instance.new("UIStroke")
creditsStroke.Color = Color3.fromRGB(95, 120, 80)
creditsStroke.Thickness = 1.5
creditsStroke.Parent = creditsPanel

local creditsTitle = Instance.new("TextLabel")
creditsTitle.Size = UDim2.new(1, -70, 0, 48)
creditsTitle.Position = UDim2.fromOffset(20, 8)
creditsTitle.BackgroundTransparency = 1
creditsTitle.Text = "CREDITOS"
creditsTitle.TextColor3 = Color3.fromRGB(235, 241, 226)
creditsTitle.Font = Enum.Font.GothamBlack
creditsTitle.TextSize = 22
creditsTitle.TextXAlignment = Enum.TextXAlignment.Left
creditsTitle.Parent = creditsPanel

local creditsText = Instance.new("TextLabel")
creditsText.Size = UDim2.new(1, -40, 1, -76)
creditsText.Position = UDim2.fromOffset(20, 58)
creditsText.BackgroundTransparency = 1
creditsText.Text = "Exercito Brasileiro [EB]\nDesenvolvimento e sistemas: Equipe EB\nObrigado por jogar."
creditsText.TextColor3 = Color3.fromRGB(190, 205, 176)
creditsText.Font = Enum.Font.Gotham
creditsText.TextSize = 17
creditsText.TextWrapped = true
creditsText.TextXAlignment = Enum.TextXAlignment.Left
creditsText.TextYAlignment = Enum.TextYAlignment.Top
creditsText.Parent = creditsPanel

local closeCredits = Instance.new("TextButton")
closeCredits.AnchorPoint = Vector2.new(1, 0)
closeCredits.Position = UDim2.new(1, -12, 0, 12)
closeCredits.Size = UDim2.fromOffset(38, 34)
closeCredits.BackgroundColor3 = Color3.fromRGB(38, 48, 35)
closeCredits.BorderSizePixel = 0
closeCredits.Text = "X"
closeCredits.TextColor3 = Color3.fromRGB(245, 248, 238)
closeCredits.Font = Enum.Font.GothamBold
closeCredits.TextSize = 16
closeCredits.Parent = creditsPanel

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 8)
closeCorner.Parent = closeCredits

local function notifyLoadedOnce()
	if notifiedLoaded then return end
	notifiedLoaded = true
	loadingFinished:FireServer()
end

local function showMenu()
	if controls then
		controls:Disable()
	end
	subtitle.Text = "PRONTO PARA ENTRAR"
	progressShell.Visible = false
	buttonHolder.Visible = true
	for _, item in ipairs(buttonHolder:GetDescendants()) do
		if item:IsA("TextButton") then
			item.TextTransparency = 1
			item.BackgroundTransparency = 1
			TweenService:Create(item, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0, BackgroundTransparency = 0 }):Play()
		elseif item:IsA("UIStroke") then
			item.Transparency = 1
			TweenService:Create(item, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.18 }):Play()
		end
	end
end

local function fadeOutAndDestroy()
	local tweenInfo = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fade = TweenService:Create(mainFrame, tweenInfo, { BackgroundTransparency = 1 })
	for _, item in ipairs(mainFrame:GetDescendants()) do
		if item:IsA("GuiObject") then
			TweenService:Create(item, tweenInfo, { BackgroundTransparency = 1 }):Play()
			if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
				TweenService:Create(item, tweenInfo, { TextTransparency = 1 }):Play()
			elseif item:IsA("ImageLabel") or item:IsA("ImageButton") then
				TweenService:Create(item, tweenInfo, { ImageTransparency = 1 }):Play()
			end
		elseif item:IsA("UIStroke") then
			TweenService:Create(item, tweenInfo, { Transparency = 1 }):Play()
		end
	end
	fade:Play()
	fade.Completed:Wait()
	screenGui:Destroy()
end

playButton.Activated:Connect(function()
	if playPressed then return end
	playPressed = true
	playButton.Text = "ENTRANDO..."
	playButton.AutoButtonColor = false
	creditsButton.Active = false
	notifyLoadedOnce()
	menuEvent:FireServer("Play")
	if controls then
		pcall(function()
			controls:Enable()
		end)
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
	end)
	fadeOutAndDestroy()
end)

creditsButton.Activated:Connect(function()
	-- Esconde a holder antes de abrir os creditos: o foco do gamepad vai para o painel novo
	buttonHolder.Visible = false
	creditsPanel.Visible = true
end)

closeCredits.Activated:Connect(function()
	creditsPanel.Visible = false
	buttonHolder.Visible = true
end)

UINavigation.attach(buttonHolder, {
	onClose = function() end,
})

UINavigation.attach(creditsPanel, {
	onClose = function()
		creditsPanel.Visible = false
		buttonHolder.Visible = true
	end,
})

for i = 1, 90 do
	task.wait(0.01)
	progressBar.Size = UDim2.fromScale(i / 100, 1)
end

local leaderstats = player:WaitForChild("leaderstats", 15)
if leaderstats then
	local patente = leaderstats:WaitForChild("Patente", 15)
	if patente then
		local patenteDeadline = os.clock() + 20
		while patente.Value == "CARREGANDO..." and os.clock() < patenteDeadline do
			task.wait(0.1)
		end
		if patente.Value == "CARREGANDO..." then
			warn("[LoadingUI] Patente não chegou em 20 s; liberando o menu mesmo assim.")
		end
	end

	local function isReady()
		if leaderstats:GetAttribute("Ready") == true then return true end
		local readyValue = leaderstats:FindFirstChild("Ready")
		return readyValue ~= nil and readyValue:IsA("BoolValue") and readyValue.Value
	end

	local readyDeadline = os.clock() + 30
	while not isReady() and os.clock() < readyDeadline do
		task.wait(0.1)
	end
	if not isReady() then
		warn("[LoadingUI] Servidor não sinalizou Ready em 30 s; liberando o menu mesmo assim.")
	end
end

for i = 91, 100 do
	task.wait(0.01)
	progressBar.Size = UDim2.fromScale(i / 100, 1)
end

notifyLoadedOnce()
task.wait(0.25)
showMenu()
