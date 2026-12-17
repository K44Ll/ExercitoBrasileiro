local rs = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RadioAction = rs:WaitForChild("Eventos"):WaitForChild("RadioAction")
local UINavigation = require(rs:WaitForChild("UINavigation"))

local GUI_RADIO = script.Parent
local txtId = GUI_RADIO:WaitForChild("TextBox")

-- TEMA
local BG     = Color3.fromRGB(10, 16, 10)
local PANEL  = Color3.fromRGB(18, 28, 18)
local ACCENT = Color3.fromRGB(72, 200, 72)
local ACCDIM = Color3.fromRGB(40, 110, 40)
local RED    = Color3.fromRGB(195, 45, 45)
local TEXT   = Color3.fromRGB(210, 230, 210)
local TXTDIM = Color3.fromRGB(120, 150, 120)
local STROKE = Color3.fromRGB(50, 90, 50)
local SELECTED_VOL  = Color3.fromRGB(40, 100, 190)
local SELECTED_SPD  = Color3.fromRGB(110, 60, 180)

local function makeCorner(r, parent)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end

local function applyTheme()
	GUI_RADIO.BackgroundColor3 = BG
	GUI_RADIO.BorderSizePixel = 0

	local existingStroke = GUI_RADIO:FindFirstChildOfClass("UIStroke")
	if existingStroke then
		existingStroke.Color = STROKE
		existingStroke.Thickness = 1.5
		existingStroke.Transparency = 0
	else
		local s = Instance.new("UIStroke")
		s.Color = STROKE
		s.Thickness = 1.5
		s.Parent = GUI_RADIO
	end

	local existingCorner = GUI_RADIO:FindFirstChildOfClass("UICorner")
	if existingCorner then
		existingCorner.CornerRadius = UDim.new(0, 14)
	else
		makeCorner(14, GUI_RADIO)
	end

	-- Linha decorativa no topo
	local hline = GUI_RADIO:FindFirstChild("HeaderLine")
	if not hline then
		hline = Instance.new("Frame")
		hline.Name = "HeaderLine"
		hline.Size = UDim2.new(0.8, 0, 0, 2)
		hline.Position = UDim2.new(0.1, 0, 0, 0)
		hline.BackgroundColor3 = ACCENT
		hline.BorderSizePixel = 0
		hline.ZIndex = 3
		hline.Parent = GUI_RADIO
		makeCorner(1, hline)
	end

	-- Titulo
	local title = GUI_RADIO:FindFirstChild("Title")
	if title then
		title.BackgroundTransparency = 1
		title.TextColor3 = TEXT
		title.Font = Enum.Font.GothamBlack
	end

	-- TextBox de ID
	txtId.BackgroundColor3 = PANEL
	txtId.TextColor3 = TEXT
	txtId.PlaceholderColor3 = TXTDIM
	txtId.Font = Enum.Font.GothamMedium
	local tbc = txtId:FindFirstChildOfClass("UICorner")
	if not tbc then makeCorner(8, txtId) end
	local tbs = txtId:FindFirstChildOfClass("UIStroke")
	if tbs then
		tbs.Color = STROKE
	else
		local s2 = Instance.new("UIStroke")
		s2.Color = STROKE
		s2.Thickness = 1
		s2.Parent = txtId
	end

	-- Estilizar labels secundarios
	for _, child in ipairs(GUI_RADIO:GetChildren()) do
		if child:IsA("TextLabel") and child.Name ~= "Title" then
			child.BackgroundTransparency = 1
			child.TextColor3 = TXTDIM
			child.Font = Enum.Font.Gotham
		end
	end

	-- Play/Pause buttons
	local btnPlay = GUI_RADIO:FindFirstChild("BTN_PLAY")
	if btnPlay then
		btnPlay.BackgroundColor3 = ACCDIM
		btnPlay.TextColor3 = TEXT
		btnPlay.Font = Enum.Font.GothamBold
		local bc = btnPlay:FindFirstChildOfClass("UICorner")
		if not bc then makeCorner(8, btnPlay) end
	end
	local btnPause = GUI_RADIO:FindFirstChild("BTN_PAUSE")
	if btnPause then
		btnPause.BackgroundColor3 = Color3.fromRGB(80, 30, 30)
		btnPause.TextColor3 = TEXT
		btnPause.Font = Enum.Font.GothamBold
		local bc = btnPause:FindFirstChildOfClass("UICorner")
		if not bc then makeCorner(8, btnPause) end
	end

	-- Vol buttons
	for i = 1, 3 do
		local btn = GUI_RADIO:FindFirstChild("BTN_VOL" .. i)
		if btn then
			btn.BackgroundColor3 = PANEL
			btn.TextColor3 = TEXT
			btn.Font = Enum.Font.GothamBold
			local bc = btn:FindFirstChildOfClass("UICorner")
			if not bc then makeCorner(6, btn) end
		end
	end

	-- Speed buttons
	for i = 1, 3 do
		local btn = GUI_RADIO:FindFirstChild("BTN_SPD" .. i)
		if btn then
			btn.BackgroundColor3 = PANEL
			btn.TextColor3 = TEXT
			btn.Font = Enum.Font.GothamBold
			local bc = btn:FindFirstChildOfClass("UICorner")
			if not bc then makeCorner(6, btn) end
		end
	end

	-- Mostrar/Esconder/Fechar
	local btnMostrar = GUI_RADIO:FindFirstChild("BTN_MOSTRAR")
	if btnMostrar then
		btnMostrar.BackgroundColor3 = ACCDIM
		btnMostrar.TextColor3 = TEXT
		btnMostrar.Font = Enum.Font.GothamBold
		local bc = btnMostrar:FindFirstChildOfClass("UICorner")
		if not bc then makeCorner(8, btnMostrar) end
	end
	local btnEsconder = GUI_RADIO:FindFirstChild("BTN_ESCONDER")
	if btnEsconder then
		btnEsconder.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
		btnEsconder.TextColor3 = TEXT
		btnEsconder.Font = Enum.Font.GothamBold
		local bc = btnEsconder:FindFirstChildOfClass("UICorner")
		if not bc then makeCorner(8, btnEsconder) end
	end
	local btnFecha = GUI_RADIO:FindFirstChild("BTN_FECHA")
	if btnFecha then
		btnFecha.BackgroundColor3 = RED
		btnFecha.TextColor3 = Color3.new(1,1,1)
		btnFecha.Font = Enum.Font.GothamBold
		local bc = btnFecha:FindFirstChildOfClass("UICorner")
		if not bc then makeCorner(8, btnFecha) end
	end
end

applyTheme()

-- BOTOES PLAY/PAUSE
GUI_RADIO:WaitForChild("BTN_PLAY").Activated:Connect(function()
	local id = tonumber(txtId.Text) or tonumber(txtId.PlaceholderText)
	if id then
		RadioAction:FireServer("Play", id)
	end
end)

GUI_RADIO:WaitForChild("BTN_PAUSE").Activated:Connect(function()
	RadioAction:FireServer("Pause")
end)

-- Volume Controls
for i = 1, 3 do
	local btn = GUI_RADIO:WaitForChild("BTN_VOL" .. i)
	btn.Activated:Connect(function()
		RadioAction:FireServer("Volume", i)
		for j = 1, 3 do
			local b = GUI_RADIO["BTN_VOL" .. j]
			TweenService:Create(b, TweenInfo.new(0.15), {
				BackgroundColor3 = (i == j) and SELECTED_VOL or PANEL
			}):Play()
		end
	end)
end

-- Speed Controls
for i = 1, 3 do
	local btn = GUI_RADIO:WaitForChild("BTN_SPD" .. i)
	btn.Activated:Connect(function()
		RadioAction:FireServer("Speed", i)
		for j = 1, 3 do
			local b = GUI_RADIO["BTN_SPD" .. j]
			TweenService:Create(b, TweenInfo.new(0.15), {
				BackgroundColor3 = (i == j) and SELECTED_SPD or PANEL
			}):Play()
		end
	end)
end

-- Visibility
GUI_RADIO:WaitForChild("BTN_MOSTRAR").Activated:Connect(function()
	RadioAction:FireServer("Show")
end)

GUI_RADIO:WaitForChild("BTN_ESCONDER").Activated:Connect(function()
	RadioAction:FireServer("Hide")
end)

-- Fechar
GUI_RADIO:WaitForChild("BTN_FECHA").Activated:Connect(function()
	GUI_RADIO.Visible = false
end)

UINavigation.attach(GUI_RADIO)
