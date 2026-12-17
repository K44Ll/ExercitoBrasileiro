-- EconomiaGUI LocalScript
-- Exibe o dinheiro do jogador com notacao K/M/B/T/Qd
-- Botao + abre popup draggavel de codigos
-- Paleta compartilhada: grafite e verde militar | canto inferior esquerdo

local Players          = game:GetService("Players")
local RS               = game:GetService("ReplicatedStorage")
local TweenService     = game:GetService("TweenService")
local UIS              = game:GetService("UserInputService")
local isMobile         = UIS.PreferredInput == Enum.PreferredInput.Touch or (workspace.CurrentCamera ~= nil and workspace.CurrentCamera.ViewportSize.X <= 900)

local plr    = Players.LocalPlayer
local gui    = script.Parent -- ScreenGui
local UINavigation = require(RS:WaitForChild("UINavigation"))

-- ===================================================
-- PALETA PADRAO
-- ===================================================
local BG      = Color3.fromRGB(12, 17, 14)
local PANEL   = Color3.fromRGB(21, 29, 24)
local ACCENT  = Color3.fromRGB(84, 169, 101)
local ACCDIM  = Color3.fromRGB(45, 105, 60)
local RED     = Color3.fromRGB(198, 69, 69)
local TEXT    = Color3.fromRGB(238, 244, 239)
local STROKE  = Color3.fromRGB(49, 70, 57)
local GOLD    = Color3.fromRGB(211, 169, 75)
local FONT    = Enum.Font.GothamBold

-- ===================================================
-- HELPERS
-- ===================================================
local function fmt(n)
	n = math.floor(tonumber(n) or 0)
	if n >= 1e15 then
		return string.format("%.2fQd", n / 1e15)
	elseif n >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.2fK", n / 1e3)
	else
		return tostring(n)
	end
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = parent
	return c
end

local function uiStroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or STROKE
	s.Thickness = thickness or 1.5
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

-- Draggable apenas pelo header, para nao bloquear cliques nos botoes filhos
local function makeDraggableByHeader(frame, headerEl)
	headerEl.Active = true
	local UIS = game:GetService("UserInputService")
	local dragging, dragStart, startPos = false, nil, nil
	headerEl.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
		   or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.MouseMovement
		   or input.UserInputType == Enum.UserInputType.Touch) and dragging then
			local delta = input.Position - dragStart
			frame.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

-- ===================================================
-- HUD PRINCIPAL - canto inferior esquerdo com margem de 15px
-- ===================================================
local hudFrame = Instance.new("Frame")
hudFrame.Name = "HUD_Economia"
if isMobile then
	hudFrame.Size = UDim2.new(0, 184, 0, 48)
	-- Acima da zona do joystick virtual e abaixo do GPS/Esquadrao (canto superior esquerdo)
	hudFrame.Position = UDim2.new(0.01, 0, 0.46, 0)
	hudFrame.AnchorPoint = Vector2.new(0, 0)
else
	hudFrame.Size = UDim2.new(0, 220, 0, 50)
	hudFrame.Position = UDim2.new(0, 15, 1, -15)
	hudFrame.AnchorPoint = Vector2.new(0, 1)
end
hudFrame.BackgroundColor3 = BG
hudFrame.BorderSizePixel = 0
hudFrame.ZIndex = 5
hudFrame.Parent = gui
corner(hudFrame, isMobile and 8 or 12)
uiStroke(hudFrame, STROKE, isMobile and 1 or 2)

-- Badge $ roxo
local badge = Instance.new("Frame")
badge.Name = "Badge"
badge.Size = isMobile and UDim2.new(0, 40, 0, 40) or UDim2.new(0, 40, 1, -8)
badge.Position = isMobile and UDim2.new(0, 4, 0, 4) or UDim2.new(0, 5, 0, 4)
badge.BackgroundColor3 = ACCDIM
badge.BorderSizePixel = 0
badge.ZIndex = 6
badge.Parent = hudFrame
corner(badge, isMobile and 6 or 8)
uiStroke(badge, ACCENT, 1)

local badgeLbl = Instance.new("TextLabel")
badgeLbl.Size = UDim2.new(1, 0, 1, 0)
badgeLbl.BackgroundTransparency = 1
badgeLbl.Text = "$"
badgeLbl.TextColor3 = GOLD
badgeLbl.Font = FONT
badgeLbl.TextSize = isMobile and 20 or 22
badgeLbl.ZIndex = 7
badgeLbl.Parent = badge

-- Valor do dinheiro
local moneyLabel = Instance.new("TextLabel")
moneyLabel.Name = "MoneyLabel"
moneyLabel.Size = isMobile and UDim2.new(1, -100, 1, 0) or UDim2.new(1, -98, 1, 0)
moneyLabel.Position = isMobile and UDim2.new(0, 50, 0, 0) or UDim2.new(0, 52, 0, 0)
moneyLabel.BackgroundTransparency = 1
moneyLabel.Text = "$0"
moneyLabel.TextColor3 = GOLD
moneyLabel.Font = FONT
moneyLabel.TextSize = isMobile and 15 or 17
moneyLabel.TextXAlignment = Enum.TextXAlignment.Left
moneyLabel.ZIndex = 6
moneyLabel.Parent = hudFrame

-- Botao + codigos
local btnPlus = Instance.new("TextButton")
btnPlus.Name = "BTN_Plus"
btnPlus.Size = isMobile and UDim2.new(0, 44, 0, 44) or UDim2.new(0, 38, 0, 38)
btnPlus.Position = isMobile and UDim2.new(1, -46, 0.5, -22) or UDim2.new(1, -44, 0.5, -19)
btnPlus.BackgroundColor3 = ACCDIM
btnPlus.BorderSizePixel = 0
btnPlus.Text = "+"
btnPlus.TextColor3 = Color3.new(1, 1, 1)
btnPlus.Font = FONT
btnPlus.TextSize = isMobile and 22 or 24
btnPlus.ZIndex = 7
btnPlus.Parent = hudFrame
corner(btnPlus, isMobile and 7 or 10)
uiStroke(btnPlus, ACCENT, isMobile and 1 or 1.5)

-- POPUP DE CODIGOS - abre acima do HUD com espaçamento
local POPUP_H = isMobile and 216 or 200
local popup = Instance.new("Frame")
popup.Name = "Popup_Codigos"
popup.Size = isMobile and UDim2.new(0, 280, 0, POPUP_H) or UDim2.new(0, 320, 0, POPUP_H)
popup.Position = isMobile and UDim2.new(0, 12, 1, -68) or UDim2.new(0, 15, 1, -(15 + 50 + 8))
popup.AnchorPoint = Vector2.new(0, 1)
popup.BackgroundColor3 = BG
popup.BorderSizePixel = 0
popup.Visible = false
popup.ZIndex = 20
popup.Parent = gui

UINavigation.attach(popup, {
	onClose = function()
		popup.Visible = false
	end,
})
corner(popup, 8)
uiStroke(popup, STROKE, 2)

-- Header (drag zone)
local header = Instance.new("TextButton") -- TextButton p/ ser draggavel sem bloquear filhos
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, isMobile and 48 or 44)
header.Position = UDim2.new(0, 0, 0, 0)
header.BackgroundColor3 = PANEL
header.BorderSizePixel = 0
header.Text = "RESGATAR CODIGO"
header.TextColor3 = ACCENT
header.Font = FONT
header.TextSize = 13
header.ZIndex = 21
header.AutoButtonColor = false
header.Parent = popup
do
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, 8)
	hc.Parent = header
end

-- Linha decorativa abaixo do header
local hline = Instance.new("Frame")
hline.Name = "HeaderLine"
hline.Size = UDim2.new(1, 0, 0, 2)
hline.Position = UDim2.new(0, 0, 0, isMobile and 48 or 44)
hline.BackgroundColor3 = STROKE
hline.BorderSizePixel = 0
hline.ZIndex = 21
hline.Parent = popup

-- Linha roxa fina de destaque no topo
local accentLine = Instance.new("Frame")
accentLine.Size = UDim2.new(0.5, 0, 0, 2)
accentLine.Position = UDim2.new(0.25, 0, 0, 0)
accentLine.BackgroundColor3 = ACCENT
accentLine.BorderSizePixel = 0
accentLine.ZIndex = 22
accentLine.Parent = popup
corner(accentLine, 1)

-- Botao X fechar (no header)
local btnFecha = Instance.new("TextButton")
btnFecha.Name = "BTN_Fecha"
btnFecha.Size = isMobile and UDim2.new(0, 40, 0, 40) or UDim2.new(0, 28, 0, 28)
btnFecha.Position = isMobile and UDim2.new(1, -44, 0, 4) or UDim2.new(1, -36, 0, 8)
btnFecha.BackgroundColor3 = RED
btnFecha.BorderSizePixel = 0
btnFecha.Text = "X"
btnFecha.TextColor3 = Color3.new(1, 1, 1)
btnFecha.Font = FONT
btnFecha.TextSize = 13
btnFecha.ZIndex = 23
btnFecha.Parent = popup
corner(btnFecha, 6)

-- Input do codigo (largura total com padding)
local inputBox = Instance.new("TextBox")
inputBox.Name = "InputCode"
inputBox.Size = UDim2.new(1, -24, 0, isMobile and 44 or 40)
inputBox.Position = UDim2.new(0, 12, 0, isMobile and 60 or 56)
inputBox.BackgroundColor3 = PANEL
inputBox.BorderSizePixel = 0
inputBox.PlaceholderText = "Digite o codigo aqui..."
inputBox.PlaceholderColor3 = Color3.fromRGB(157, 173, 162)
inputBox.Text = ""
inputBox.TextColor3 = TEXT
inputBox.Font = FONT
inputBox.TextSize = 14
inputBox.ClearTextOnFocus = false  -- false para nao apagar ao focar
inputBox.ZIndex = 22
inputBox.Parent = popup
corner(inputBox, 8)

-- Botao Resgatar (largura total com padding)
local btnResgatar = Instance.new("TextButton")
btnResgatar.Name = "BTN_Resgatar"
btnResgatar.Size = UDim2.new(1, -24, 0, isMobile and 44 or 40)
btnResgatar.Position = UDim2.new(0, 12, 0, isMobile and 112 or 106)
btnResgatar.BackgroundColor3 = ACCDIM
btnResgatar.BorderSizePixel = 0
btnResgatar.Text = "RESGATAR"
btnResgatar.TextColor3 = Color3.new(1, 1, 1)
btnResgatar.Font = FONT
btnResgatar.TextSize = 14
btnResgatar.ZIndex = 22
btnResgatar.Parent = popup
corner(btnResgatar, 8)
uiStroke(btnResgatar, ACCENT, 1.5)

-- Label de feedback
local feedbackLabel = Instance.new("TextLabel")
feedbackLabel.Name = "Feedback"
feedbackLabel.Size = UDim2.new(1, -24, 0, isMobile and 42 or 40)
feedbackLabel.Position = UDim2.new(0, 12, 0, isMobile and 162 or 150)
feedbackLabel.BackgroundColor3 = PANEL
feedbackLabel.BorderSizePixel = 0
feedbackLabel.Text = ""
feedbackLabel.TextColor3 = TEXT
feedbackLabel.Font = FONT
feedbackLabel.TextSize = 13
feedbackLabel.TextWrapped = true
feedbackLabel.ZIndex = 22
feedbackLabel.Visible = false
feedbackLabel.Parent = popup
corner(feedbackLabel, 8)
uiStroke(feedbackLabel, STROKE, 1)

-- Arrastar pelo header
makeDraggableByHeader(popup, header)

-- ===================================================
-- LOGICA
-- ===================================================
-- Timeout defensivo: a Economia só cria esses valores depois do carregamento do DataStore
-- (com retries, pode demorar). Sem timeout o LocalScript ficava em yield infinito.
local eco      = plr:WaitForChild("Economia", 30)
local dinheiro = eco and eco:WaitForChild("Dinheiro", 30)
if not dinheiro then
	warn("[EconomiaGUI] Economia/Dinheiro não carregou em 30 s - HUD e resgate de códigos inativos nesta sessão.")
	return
end

local function atualizaMoney(valor)
	moneyLabel.Text = "$" .. fmt(valor)
end
atualizaMoney(dinheiro.Value)
dinheiro:GetPropertyChangedSignal("Value"):Connect(atualizaMoney)

-- Toggle popup
btnPlus.Activated:Connect(function()
	popup.Visible = not popup.Visible
	if popup.Visible then
		feedbackLabel.Visible = false
		feedbackLabel.Text = ""
		inputBox.Text = ""
	end
end)
btnFecha.Activated:Connect(function()
	popup.Visible = false
end)

-- Hover no +
btnPlus:SetAttribute("CustomHover", true)
btnPlus.MouseEnter:Connect(function()
	TweenService:Create(btnPlus, TweenInfo.new(0.15), {BackgroundColor3 = ACCENT}):Play()
end)
btnPlus.MouseLeave:Connect(function()
	TweenService:Create(btnPlus, TweenInfo.new(0.15), {BackgroundColor3 = ACCDIM}):Play()
end)

-- Hover no Resgatar
btnResgatar.MouseEnter:Connect(function()
	TweenService:Create(btnResgatar, TweenInfo.new(0.15), {BackgroundColor3 = ACCENT}):Play()
end)
btnResgatar.MouseLeave:Connect(function()
	TweenService:Create(btnResgatar, TweenInfo.new(0.15), {BackgroundColor3 = ACCDIM}):Play()
end)

-- Eventos
local Eventos    = RS:WaitForChild("Eventos")
local resgataEvt = Eventos:WaitForChild("ResgataCode")
local resultEvt  = Eventos:WaitForChild("CodeResult")

local function showFeedback(msg, isOk)
	local prefix = isOk and "[OK] " or "[X] "
	feedbackLabel.Text = prefix .. msg
	feedbackLabel.TextColor3 = isOk and ACCENT or RED
	feedbackLabel.Visible = true
	feedbackLabel.TextTransparency = 0
	task.delay(4, function()
		TweenService:Create(feedbackLabel, TweenInfo.new(0.6), {TextTransparency = 1}):Play()
		task.wait(0.6)
		feedbackLabel.Visible = false
		feedbackLabel.TextTransparency = 0
	end)
end

btnResgatar.Activated:Connect(function()
	local code = inputBox.Text
	if code == "" then return end
	resgataEvt:FireServer(code)
	inputBox.Text = ""
end)

resultEvt.OnClientEvent:Connect(function(success, msg)
	showFeedback(msg, success)
end)

inputBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		local code = inputBox.Text
		if code ~= "" then
			resgataEvt:FireServer(code)
			inputBox.Text = ""
		end
	end
end)