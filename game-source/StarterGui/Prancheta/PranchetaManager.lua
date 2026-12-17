local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local screenGui = script.Parent
local pointerPosition = UserInputService:GetMouseLocation()
local isTouchDevice = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local UINavigation = require(game:GetService("ReplicatedStorage"):WaitForChild("UINavigation"))

local uiScale = screenGui:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
uiScale.Scale = 1
uiScale.Parent = screenGui
screenGui.IgnoreGuiInset = false

local function getTargetNameFromChar(charModel)
	if not charModel or not charModel:IsA("Model") then return nil end
	local p = Players:GetPlayerFromCharacter(charModel)
	if p then
		return (p == player) and nil or p.Name
	end
	if charModel:FindFirstChildOfClass("Humanoid") and charModel ~= player.Character then
		return charModel.Name
	end
	return nil
end

-- OCULTAR ELEMENTOS ANTIGOS
for _, n in ipairs({"Fundo","ListaPainel","BTN_Lista","Limpa","ExportFrame","POPUP_LISTA","Click"}) do
	local obj = screenGui:FindFirstChild(n)
	if obj then obj.Visible = false end
end

-- ESTADO
local clipboard = {}
local playerScores = {}
local clickActive = false
local clickSoundId = "rbxassetid://4676738150"

local function playSound()
	local s = Instance.new("Sound")
	s.SoundId = clickSoundId
	s.Volume = 0.4
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function() s:Destroy() end)
end

-- HIGHLIGHT
local highlight = Instance.new("Highlight")
highlight.FillColor = Color3.fromRGB(80, 210, 80)
highlight.FillTransparency = 0.45
highlight.OutlineColor = Color3.fromRGB(120, 255, 120)
highlight.OutlineTransparency = 0.0

-- TEMA
local BG     = Color3.fromRGB(12, 17, 14)
local PANEL  = Color3.fromRGB(21, 29, 24)
local CARD   = Color3.fromRGB(29, 40, 33)
local ACCENT = Color3.fromRGB(84, 169, 101)
local ACCDIM = Color3.fromRGB(45, 105, 60)
local RED    = Color3.fromRGB(198, 69, 69)
local GOLD   = Color3.fromRGB(211, 169, 75)
local TEXT   = Color3.fromRGB(238, 244, 239)
local TXTDIM = Color3.fromRGB(157, 173, 162)
local STROKE = Color3.fromRGB(49, 70, 57)

local function makeCorner(r, parent)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end

local function makeStroke(col, thick, parent, trans)
	local s = Instance.new("UIStroke")
	s.Color = col or STROKE
	s.Thickness = thick or 1.5
	s.Transparency = trans or 0
	s.Parent = parent
	return s
end

-- MAIN FRAME
local mainFrame = Instance.new("Frame")
mainFrame.Name = "PranchetaPanel"
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.Size = UDim2.new(0.9, 0, 0.9, 0)
mainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
local mainConstraint = Instance.new("UISizeConstraint")
mainConstraint.MinSize = Vector2.new(280, 300)
mainConstraint.MaxSize = Vector2.new(360, 440)
mainConstraint.Parent = mainFrame
mainFrame.BackgroundColor3 = BG
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = false
mainFrame.ZIndex = 2
mainFrame.Parent = screenGui
local mainStroke = makeStroke(STROKE, 1.5, mainFrame)
makeCorner(14, mainFrame)

-- HEADER (drag area)
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 52)
header.BackgroundColor3 = PANEL
header.BorderSizePixel = 0
header.ZIndex = 3
header.Parent = mainFrame
makeCorner(14, header)

local headerFix = Instance.new("Frame")
headerFix.Size = UDim2.new(1, 0, 0.5, 0)
headerFix.Position = UDim2.new(0, 0, 0.5, 0)
headerFix.BackgroundColor3 = PANEL
headerFix.BorderSizePixel = 0
headerFix.ZIndex = 3
headerFix.Parent = header

local headerLine = Instance.new("Frame")
headerLine.Size = UDim2.new(0.8, 0, 0, 2)
headerLine.Position = UDim2.new(0.1, 0, 0, 0)
headerLine.BackgroundColor3 = ACCENT
headerLine.BorderSizePixel = 0
headerLine.ZIndex = 4
headerLine.Parent = header
makeCorner(1, headerLine)

local iconLbl = Instance.new("TextLabel")
iconLbl.Size = UDim2.new(0, 36, 1, 0)
iconLbl.Position = UDim2.new(0, 10, 0, 0)
iconLbl.BackgroundTransparency = 1
iconLbl.Text = "📋"
iconLbl.TextSize = 20
iconLbl.Font = Enum.Font.GothamBold
iconLbl.ZIndex = 4
iconLbl.Parent = header

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -200, 1, 0)
titleLbl.Position = UDim2.new(0, 48, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Text = "PRANCHETA"
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 14
titleLbl.TextColor3 = TEXT
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.ZIndex = 4
titleLbl.Parent = header

local modeBadge = Instance.new("Frame")
modeBadge.Size = UDim2.new(0, 38, 0, 18)
modeBadge.Position = UDim2.new(0, 48, 0.5, 4)
modeBadge.BackgroundColor3 = ACCDIM
modeBadge.ZIndex = 4
modeBadge.Parent = header
makeCorner(4, modeBadge)
local modeBadgeLbl = Instance.new("TextLabel")
modeBadgeLbl.Size = UDim2.new(1,0,1,0)
modeBadgeLbl.BackgroundTransparency = 1
modeBadgeLbl.Text = "OFF"
modeBadgeLbl.Font = Enum.Font.GothamBold
modeBadgeLbl.TextSize = 9
modeBadgeLbl.TextColor3 = TEXT
modeBadgeLbl.ZIndex = 5
modeBadgeLbl.Parent = modeBadge

local btnToggle = Instance.new("TextButton")
btnToggle.Name = "BtnToggle"
btnToggle.Size = UDim2.new(0, 44, 0, 44)
btnToggle.Position = UDim2.new(1, -144, 0.5, -22)
btnToggle.BackgroundColor3 = ACCDIM
btnToggle.Text = "🎯"
btnToggle.TextSize = 14
btnToggle.Font = Enum.Font.GothamBold
btnToggle.TextColor3 = Color3.new(1,1,1)
btnToggle.ZIndex = 4
btnToggle.Parent = header
makeCorner(8, btnToggle)

local btnLimpa = Instance.new("TextButton")
btnLimpa.Name = "BtnLimpa"
btnLimpa.Size = UDim2.new(0, 44, 0, 44)
btnLimpa.Position = UDim2.new(1, -96, 0.5, -22)
btnLimpa.BackgroundColor3 = Color3.fromRGB(80, 30, 30)
btnLimpa.Text = "🗑"
btnLimpa.TextSize = 14
btnLimpa.ZIndex = 4
btnLimpa.Parent = header
makeCorner(8, btnLimpa)

local btnHide = Instance.new("TextButton")
btnHide.Name = "BtnHide"
btnHide.Size = UDim2.new(0, 44, 0, 44)
btnHide.Position = UDim2.new(1, -48, 0.5, -22)
btnHide.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
btnHide.Text = "−"
btnHide.TextSize = 18
btnHide.Font = Enum.Font.GothamBold
btnHide.TextColor3 = Color3.new(1,1,1)
btnHide.ZIndex = 4
btnHide.Parent = header
makeCorner(8, btnHide)

-- CONTAGEM
local countLbl = Instance.new("TextLabel")
countLbl.Size = UDim2.new(1, -20, 0, 24)
countLbl.Position = UDim2.new(0, 10, 0, 58)
countLbl.BackgroundTransparency = 1
countLbl.Text = "Nenhum player na lista"
countLbl.Font = Enum.Font.Gotham
countLbl.TextSize = 11
countLbl.TextColor3 = TXTDIM
countLbl.TextXAlignment = Enum.TextXAlignment.Left
countLbl.ZIndex = 3
countLbl.Parent = mainFrame

local sep = Instance.new("Frame")
sep.Size = UDim2.new(1, -20, 0, 1)
sep.Position = UDim2.new(0, 10, 0, 84)
sep.BackgroundColor3 = STROKE
sep.BorderSizePixel = 0
sep.ZIndex = 3
sep.Parent = mainFrame

-- SCROLL DE CARDS
local cardScroll = Instance.new("ScrollingFrame")
cardScroll.Name = "CardScroll"
cardScroll.Size = UDim2.new(1, -10, 1, -140)
cardScroll.Position = UDim2.new(0, 5, 0, 88)
cardScroll.BackgroundTransparency = 1
cardScroll.ScrollBarThickness = 3
cardScroll.ScrollBarImageColor3 = ACCENT
cardScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
cardScroll.CanvasSize = UDim2.new(0,0,0,0)
cardScroll.ZIndex = 3
cardScroll.Parent = mainFrame

local listLayout = Instance.new("UIListLayout")
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 5)
listLayout.Parent = cardScroll

local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 3)
listPad.PaddingBottom = UDim.new(0, 3)
listPad.PaddingLeft = UDim.new(0, 3)
listPad.PaddingRight = UDim.new(0, 3)
listPad.Parent = cardScroll

-- FOOTER
local footer = Instance.new("Frame")
footer.Name = "Footer"
footer.Size = UDim2.new(1, 0, 0, 50)
footer.Position = UDim2.new(0, 0, 1, -50)
footer.BackgroundColor3 = PANEL
footer.BorderSizePixel = 0
footer.ZIndex = 3
footer.Parent = mainFrame
makeCorner(14, footer)

local footerFix = Instance.new("Frame")
footerFix.Size = UDim2.new(1, 0, 0.5, 0)
footerFix.BackgroundColor3 = PANEL
footerFix.BorderSizePixel = 0
footerFix.ZIndex = 3
footerFix.Parent = footer

local btnAprovados = Instance.new("TextButton")
btnAprovados.Name = "BtnAprovados"
btnAprovados.Size = UDim2.new(1, -14, 0, 44)
btnAprovados.Position = UDim2.new(0, 7, 0, 3)
btnAprovados.BackgroundColor3 = ACCDIM
btnAprovados.Text = "  ✅  VER APROVADOS"
btnAprovados.Font = Enum.Font.GothamBold
btnAprovados.TextSize = 13
btnAprovados.TextColor3 = Color3.new(1,1,1)
btnAprovados.TextXAlignment = Enum.TextXAlignment.Left
btnAprovados.ZIndex = 4
btnAprovados.Parent = footer
makeCorner(8, btnAprovados)
local btnAprovadosStroke = makeStroke(ACCENT, 1, btnAprovados, 0.6)

btnAprovados:SetAttribute("CustomHover", true)
btnAprovados.MouseEnter:Connect(function()
	TweenService:Create(btnAprovados, TweenInfo.new(0.15), {BackgroundColor3 = ACCENT}):Play()
	TweenService:Create(btnAprovadosStroke, TweenInfo.new(0.15), {Transparency = 0}):Play()
end)
btnAprovados.MouseLeave:Connect(function()
	TweenService:Create(btnAprovados, TweenInfo.new(0.15), {BackgroundColor3 = ACCDIM}):Play()
	TweenService:Create(btnAprovadosStroke, TweenInfo.new(0.15), {Transparency = 0.6}):Play()
end)

-- POPUP DE APROVADOS
local popup = Instance.new("Frame")
popup.Name = "PopupAprovados"
popup.AnchorPoint = Vector2.new(0.5, 0.5)
popup.Size = UDim2.new(0.9, 0, 0.9, 0)
popup.Position = UDim2.new(0.5, 0, 0.5, 0)
popup.BackgroundColor3 = BG
popup.BorderSizePixel = 0
popup.ZIndex = 10
popup.Visible = false
popup.Active = true
popup.Parent = screenGui
local popupConstraint = Instance.new("UISizeConstraint")
popupConstraint.MinSize = Vector2.new(260, 240)
popupConstraint.MaxSize = Vector2.new(340, 400)
popupConstraint.Parent = popup
UINavigation.attach(popup, {
	onClose = function()
		popup.Visible = false
	end,
})
makeCorner(14, popup)
makeStroke(ACCENT, 1.5, popup)

local pHeader = Instance.new("Frame")
pHeader.Size = UDim2.new(1, 0, 0, 50)
pHeader.BackgroundColor3 = PANEL
pHeader.BorderSizePixel = 0
pHeader.ZIndex = 11
pHeader.Parent = popup
makeCorner(14, pHeader)

local pHeaderFix = Instance.new("Frame")
pHeaderFix.Size = UDim2.new(1, 0, 0.5, 0)
pHeaderFix.Position = UDim2.new(0, 0, 0.5, 0)
pHeaderFix.BackgroundColor3 = PANEL
pHeaderFix.BorderSizePixel = 0
pHeaderFix.ZIndex = 11
pHeaderFix.Parent = pHeader

local pHeaderLine = Instance.new("Frame")
pHeaderLine.Size = UDim2.new(0.7, 0, 0, 2)
pHeaderLine.Position = UDim2.new(0.15, 0, 0, 0)
pHeaderLine.BackgroundColor3 = ACCENT
pHeaderLine.BorderSizePixel = 0
pHeaderLine.ZIndex = 12
pHeaderLine.Parent = pHeader
makeCorner(1, pHeaderLine)

local pTitle = Instance.new("TextLabel")
pTitle.Size = UDim2.new(1, -50, 1, 0)
pTitle.Position = UDim2.new(0, 14, 0, 0)
pTitle.BackgroundTransparency = 1
pTitle.Text = "✅  APROVADOS"
pTitle.Font = Enum.Font.GothamBlack
pTitle.TextSize = 15
pTitle.TextColor3 = ACCENT
pTitle.TextXAlignment = Enum.TextXAlignment.Left
pTitle.ZIndex = 12
pTitle.Parent = pHeader

local pClose = Instance.new("TextButton")
pClose.Size = UDim2.new(0, 44, 0, 44)
pClose.Position = UDim2.new(1, -50, 0.5, -22)
pClose.BackgroundColor3 = RED
pClose.Text = "✕"
pClose.Font = Enum.Font.GothamBold
pClose.TextColor3 = Color3.new(1,1,1)
pClose.TextSize = 13
pClose.ZIndex = 12
pClose.Parent = pHeader
makeCorner(6, pClose)

local filterRow = Instance.new("Frame")
filterRow.Size = UDim2.new(1, -16, 0, 44)
filterRow.Position = UDim2.new(0, 8, 0, 58)
filterRow.BackgroundTransparency = 1
filterRow.ZIndex = 11
filterRow.Parent = popup

local filterLayout = Instance.new("UIListLayout")
filterLayout.FillDirection = Enum.FillDirection.Horizontal
filterLayout.Padding = UDim.new(0, 6)
filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
filterLayout.Parent = filterRow

local filterDefs = {
	{label = "Recrut. >=5.5", min = 5.5, color = ACCENT},
	{label = "Pracas >=5.0",  min = 5.0, color = ACCDIM},
	{label = "Grad. >=6.0",   min = 6.0, color = GOLD},
}

local resultBox = Instance.new("TextBox")
resultBox.Name = "ResultBox"
resultBox.Size = UDim2.new(1, -16, 1, -126)
resultBox.Position = UDim2.new(0, 8, 0, 108)
resultBox.BackgroundColor3 = CARD
resultBox.Text = "Selecione um filtro acima..."
resultBox.Font = Enum.Font.GothamMedium
resultBox.TextSize = 13
resultBox.TextColor3 = TEXT
resultBox.TextXAlignment = Enum.TextXAlignment.Left
resultBox.TextYAlignment = Enum.TextYAlignment.Top
resultBox.MultiLine = true
resultBox.ClearTextOnFocus = false
resultBox.ZIndex = 11
resultBox.Parent = popup
makeCorner(8, resultBox)
makeStroke(STROKE, 1, resultBox, 0.3)
local resultPad = Instance.new("UIPadding")
resultPad.PaddingTop = UDim.new(0, 8)
resultPad.PaddingBottom = UDim.new(0, 8)
resultPad.PaddingLeft = UDim.new(0, 8)
resultPad.PaddingRight = UDim.new(0, 8)
resultPad.Parent = resultBox

local hintLbl = Instance.new("TextLabel")
hintLbl.Size = UDim2.new(1, -16, 0, 18)
hintLbl.Position = UDim2.new(0, 8, 1, -22)
hintLbl.BackgroundTransparency = 1
hintLbl.Text = "Clique na caixa e Ctrl+A para copiar"
hintLbl.Font = Enum.Font.Gotham
hintLbl.TextSize = 10
hintLbl.TextColor3 = TXTDIM
hintLbl.ZIndex = 11
hintLbl.Parent = popup

local filterBtns = {}
for _, fd in ipairs(filterDefs) do
	local btn = Instance.new("TextButton")
	btn.BackgroundColor3 = fd.color
	btn.Text = fd.label
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextWrapped = true
	btn.TextColor3 = Color3.new(1,1,1)
	btn.ZIndex = 12
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.Size = UDim2.new(0, 0, 1, 0)
	btn.Parent = filterRow
	makeCorner(6, btn)
	local bPad = Instance.new("UIPadding")
	bPad.PaddingLeft = UDim.new(0, 8)
	bPad.PaddingRight = UDim.new(0, 8)
	bPad.Parent = btn
	table.insert(filterBtns, btn)
	local minScore = fd.min
	btn.Activated:Connect(function()
		for _, fb in ipairs(filterBtns) do
			TweenService:Create(fb, TweenInfo.new(0.15), {BackgroundTransparency = 0.45}):Play()
		end
		TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundTransparency = 0}):Play()
		local lines = {}
		for _, name in ipairs(clipboard) do
			local score = playerScores[name] or 0
			if score >= minScore then
				table.insert(lines, name)
			end
		end
		if #lines == 0 then
			resultBox.Text = "Nenhum aprovado com nota >= " .. minScore
		else
			resultBox.Text = table.concat(lines, "\n")
		end
		playSound()
	end)
end

local function applyResponsiveLayout()
	local vp = camera.ViewportSize
	local mobile = vp.X <= 760 or vp.Y <= 500 or isTouchDevice
	uiScale.Scale = 1

	if mobile then
		local panelWidth = math.min(380, math.max(280, vp.X - 20))
		local panelHeight = math.min(520, math.max(280, vp.Y - 24))
		mainFrame.Size = UDim2.fromOffset(panelWidth, panelHeight)
		mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		mainFrame.Position = UDim2.fromScale(0.5, 0.5)
		header.Size = UDim2.new(1, 0, 0, 60)
		btnToggle.Size = UDim2.fromOffset(44, 44)
		btnToggle.Position = UDim2.new(1, -148, 0.5, -22)
		btnLimpa.Size = UDim2.fromOffset(44, 44)
		btnLimpa.Position = UDim2.new(1, -98, 0.5, -22)
		btnHide.Size = UDim2.fromOffset(44, 44)
		btnHide.Position = UDim2.new(1, -48, 0.5, -22)
		countLbl.Position = UDim2.new(0, 12, 0, 66)
		sep.Position = UDim2.new(0, 12, 0, 94)
		cardScroll.Position = UDim2.new(0, 7, 0, 100)
		cardScroll.Size = UDim2.new(1, -14, 1, -164)
		cardScroll.ScrollBarThickness = 5
		footer.Size = UDim2.new(1, 0, 0, 60)
		footer.Position = UDim2.new(0, 0, 1, -60)
		btnAprovados.Size = UDim2.new(1, -16, 0, 44)
		btnAprovados.Position = UDim2.new(0, 8, 0, 8)
		btnAprovados.TextSize = 13
		popup.Size = UDim2.fromOffset(
			math.min(430, math.max(300, vp.X - 22)),
			math.min(460, math.max(300, vp.Y - 20))
		)
		popup.AnchorPoint = Vector2.new(0.5, 0.5)
		popup.Position = UDim2.fromScale(0.5, 0.5)
		pClose.Size = UDim2.fromOffset(44, 44)
		pClose.Position = UDim2.new(1, -48, 0.5, -22)
		filterRow.Size = UDim2.new(1, -16, 0, 144)
		filterLayout.FillDirection = Enum.FillDirection.Vertical
		filterLayout.Padding = UDim.new(0, 6)
		for _, btn in ipairs(filterBtns) do
			btn.AutomaticSize = Enum.AutomaticSize.None
			btn.Size = UDim2.new(1, 0, 0, 44)
			btn.TextSize = 11
		end
		resultBox.Position = UDim2.new(0, 8, 0, 210)
		resultBox.Size = UDim2.new(1, -16, 1, -230)
		hintLbl.Text = "Toque na caixa para selecionar/copiar"
	else
		mainFrame.AnchorPoint = Vector2.new(0, 0)
		mainFrame.Size = UDim2.fromOffset(310, 470)
		mainFrame.Position = UDim2.new(0, 20, 0.5, -235)
		header.Size = UDim2.new(1, 0, 0, 52)
		btnToggle.Size = UDim2.fromOffset(34, 28)
		btnToggle.Position = UDim2.new(1, -112, 0.5, -14)
		btnLimpa.Size = UDim2.fromOffset(34, 28)
		btnLimpa.Position = UDim2.new(1, -72, 0.5, -14)
		btnHide.Size = UDim2.fromOffset(30, 28)
		btnHide.Position = UDim2.new(1, -36, 0.5, -14)
		countLbl.Position = UDim2.new(0, 10, 0, 58)
		sep.Position = UDim2.new(0, 10, 0, 84)
		cardScroll.Position = UDim2.new(0, 5, 0, 88)
		cardScroll.Size = UDim2.new(1, -10, 1, -140)
		cardScroll.ScrollBarThickness = 3
		footer.Size = UDim2.new(1, 0, 0, 50)
		footer.Position = UDim2.new(0, 0, 1, -50)
		btnAprovados.Size = UDim2.new(1, -14, 0, 34)
		btnAprovados.Position = UDim2.new(0, 7, 0, 8)
		popup.Size = UDim2.fromOffset(340, 400)
		pClose.Size = UDim2.fromOffset(30, 28)
		pClose.Position = UDim2.new(1, -36, 0.5, -14)
		popup.AnchorPoint = Vector2.new(0, 0)
		popup.Position = UDim2.new(0.5, -170, 0.5, -200)
		filterRow.Size = UDim2.new(1, -16, 0, 44)
		filterLayout.FillDirection = Enum.FillDirection.Horizontal
		filterLayout.Padding = UDim.new(0, 6)
		for _, btn in ipairs(filterBtns) do
			btn.AutomaticSize = Enum.AutomaticSize.X
			btn.Size = UDim2.new(0, 0, 1, 0)
			btn.TextSize = 11
		end
		resultBox.Position = UDim2.new(0, 8, 0, 98)
		resultBox.Size = UDim2.new(1, -16, 1, -116)
		hintLbl.Text = "Clique na caixa e Ctrl+A para copiar"
	end
end

camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveLayout)
applyResponsiveLayout()

-- DRAG
local dragging = false
local dragStart = nil
local startPos = nil

local function isDragInput(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

header.InputBegan:Connect(function(input)
	if isDragInput(input) then
		pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
		dragging = true
		dragStart = input.Position
		startPos = mainFrame.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
				dragging = false
			end
		end)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
	end
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		mainFrame.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end
end)

-- RENDER CARDS
local function updateCount()
	if #clipboard == 0 then
		countLbl.Text = "Nenhum player na lista"
	elseif #clipboard == 1 then
		countLbl.Text = "1 player na lista"
	else
		countLbl.Text = #clipboard .. " players na lista"
	end
end

local function renderCards()
	for _, c in ipairs(cardScroll:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	for idx, name in ipairs(clipboard) do
		local p = Players:FindFirstChild(name)
		local thumb = p and ("rbxthumb://type=AvatarHeadShot&id=" .. p.UserId .. "&w=48&h=48") or ""
		local card = Instance.new("Frame")
		card.Name = "Card_" .. name
		card.Size = UDim2.new(1, -4, 0, isTouchDevice and 64 or 54)
		card.LayoutOrder = idx
		card.BackgroundColor3 = CARD
		card.BorderSizePixel = 0
		card.ZIndex = 4
		card.Parent = cardScroll
		makeCorner(8, card)
		local cStroke = makeStroke(STROKE, 1, card, 0.6)
		local avatar = Instance.new("ImageLabel")
		avatar.Size = UDim2.new(0, isTouchDevice and 42 or 36, 0, isTouchDevice and 42 or 36)
		avatar.Position = UDim2.new(0, 9, 0.5, isTouchDevice and -21 or -18)
		avatar.BackgroundColor3 = PANEL
		avatar.Image = thumb
		avatar.ZIndex = 5
		avatar.Parent = card
		makeCorner(18, avatar)
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, isTouchDevice and -176 or -160, 1, 0)
		nameLbl.Position = UDim2.new(0, isTouchDevice and 60 or 53, 0, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Text = name
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextSize = 13
		nameLbl.TextColor3 = TEXT
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.ZIndex = 5
		nameLbl.Parent = card
		local notaLbl = Instance.new("TextLabel")
		notaLbl.Size = UDim2.new(0, 36, 0, 14)
		notaLbl.Position = UDim2.new(1, -99, 0, 6)
		notaLbl.BackgroundTransparency = 1
		notaLbl.Text = "NOTA"
		notaLbl.Font = Enum.Font.Gotham
		notaLbl.TextSize = 9
		notaLbl.TextColor3 = TXTDIM
		notaLbl.ZIndex = 5
		notaLbl.Parent = card
		local scoreBox = Instance.new("TextBox")
		scoreBox.Size = UDim2.new(0, isTouchDevice and 52 or 46, 0, isTouchDevice and 34 or 26)
		scoreBox.Position = UDim2.new(1, isTouchDevice and -112 or -101, 0.5, isTouchDevice and -2 or 4)
		scoreBox.BackgroundColor3 = PANEL
		scoreBox.Text = playerScores[name] and tostring(playerScores[name]) or "0"
		scoreBox.PlaceholderText = "0"
		scoreBox.Font = Enum.Font.GothamBold
		scoreBox.TextColor3 = GOLD
		scoreBox.TextSize = 15
		scoreBox.ZIndex = 5
		scoreBox.Parent = card
		makeCorner(6, scoreBox)
		makeStroke(STROKE, 1, scoreBox, 0.3)
		scoreBox.FocusLost:Connect(function()
			-- Aceita virgula decimal (teclado pt-BR): "5,5" -> "5.5"
			local texto = scoreBox.Text:gsub(",", "."):gsub("%s", "")
			local val = tonumber(texto)
			playerScores[name] = val or 0
			if not val then scoreBox.Text = "0" end
		end)
		local btnRem = Instance.new("TextButton")
		btnRem.Size = UDim2.new(0, isTouchDevice and 40 or 28, 0, isTouchDevice and 40 or 28)
		btnRem.Position = UDim2.new(1, isTouchDevice and -46 or -34, 0.5, isTouchDevice and -20 or -14)
		btnRem.BackgroundColor3 = RED
		btnRem.Text = "X"
		btnRem.Font = Enum.Font.GothamBold
		btnRem.TextColor3 = Color3.new(1,1,1)
		btnRem.TextSize = 12
		btnRem.ZIndex = 5
		btnRem.Parent = card
		makeCorner(6, btnRem)
		btnRem:SetAttribute("CustomHover", true)
		btnRem.MouseEnter:Connect(function()
			TweenService:Create(btnRem, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(230, 65, 65)}):Play()
		end)
		btnRem.MouseLeave:Connect(function()
			TweenService:Create(btnRem, TweenInfo.new(0.12), {BackgroundColor3 = RED}):Play()
		end)
		btnRem.Activated:Connect(function()
			local i = table.find(clipboard, name)
			if i then table.remove(clipboard, i) end
			playerScores[name] = nil
			playSound()
			renderCards()
		end)
		card:SetAttribute("CustomHover", true)
		card.MouseEnter:Connect(function()
			TweenService:Create(card, TweenInfo.new(0.15), {BackgroundColor3 = Color3.fromRGB(28, 44, 28)}):Play()
			TweenService:Create(cStroke, TweenInfo.new(0.15), {Transparency = 0.1}):Play()
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(card, TweenInfo.new(0.15), {BackgroundColor3 = CARD}):Play()
			TweenService:Create(cStroke, TweenInfo.new(0.15), {Transparency = 0.6}):Play()
		end)
	end
	updateCount()
end

-- BOTOES
btnToggle.Activated:Connect(function()
	clickActive = not clickActive
	if clickActive then
		btnToggle.BackgroundColor3 = ACCENT
		modeBadge.BackgroundColor3 = ACCENT
		modeBadgeLbl.Text = "ON"
		TweenService:Create(mainStroke, TweenInfo.new(0.3), {Color = ACCENT}):Play()
	else
		btnToggle.BackgroundColor3 = ACCDIM
		modeBadge.BackgroundColor3 = ACCDIM
		modeBadgeLbl.Text = "OFF"
		highlight.Parent = nil
		TweenService:Create(mainStroke, TweenInfo.new(0.3), {Color = STROKE}):Play()
	end
end)

btnLimpa.Activated:Connect(function()
	clipboard = {}
	playerScores = {}
	playSound()
	renderCards()
end)

btnHide.Activated:Connect(function()
	mainFrame.Visible = false
end)

screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if screenGui.Enabled then
		mainFrame.Visible = true
		clickActive = false
		btnToggle.BackgroundColor3 = ACCDIM
		modeBadge.BackgroundColor3 = ACCDIM
		modeBadgeLbl.Text = "OFF"
		highlight.Parent = nil
		TweenService:Create(mainStroke, TweenInfo.new(0.3), {Color = STROKE}):Play()
	end
end)

btnAprovados.Activated:Connect(function()
	if popup.Visible then
		popup.Visible = false
	else
		resultBox.Text = "Selecione um filtro acima..."
		for _, fb in ipairs(filterBtns) do
			fb.BackgroundTransparency = 0
		end
		popup.Visible = true
	end
end)

pClose.Activated:Connect(function()
	popup.Visible = false
end)

-- RAYCAST / CLICK TO ADD
RunService.RenderStepped:Connect(function()
	if not screenGui.Enabled or not clickActive then
		highlight.Parent = nil
		return
	end
	local ray = camera:ViewportPointToRay(pointerPosition.X, pointerPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = player.Character and {player.Character} or {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	if result and result.Instance then
		local char = result.Instance:FindFirstAncestorOfClass("Model")
		local targetName = char and getTargetNameFromChar(char)
		if targetName then
			highlight.Parent = char
			return
		end
	end
	highlight.Parent = nil
end)

local function addCharacter(char)
	local targetName = char and getTargetNameFromChar(char)
	if not targetName then return end
	if table.find(clipboard, targetName) then
		warn("[Prancheta] " .. targetName .. " ja esta na lista")
	else
		table.insert(clipboard, targetName)
		playerScores[targetName] = 0
		playSound()
		renderCards()
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not screenGui.Enabled or not clickActive then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if processed then return end
		pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
		addCharacter(highlight.Parent)
	elseif input.KeyCode == Enum.KeyCode.ButtonY then
		-- Console: mira no centro da tela e captura com Y
		local viewport = camera.ViewportSize
		local ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = player.Character and {player.Character} or {}
		local result = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		if result and result.Instance then
			addCharacter(result.Instance:FindFirstAncestorOfClass("Model"))
		end
	end
end)

UINavigation.attach(mainFrame, {
	onClose = function()
		mainFrame.Visible = false
	end,
})

renderCards()
