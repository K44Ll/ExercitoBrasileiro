local rs = game:GetService("ReplicatedStorage")
local UINavigation = require(rs:WaitForChild("UINavigation"))
local TweenService = game:GetService("TweenService")
local event = rs:WaitForChild("TorreEvent")
local screenGui = script.Parent
local frame = screenGui:WaitForChild("Frame")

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

local function makeStroke(col, thick, parent, trans)
	local s = Instance.new("UIStroke")
	s.Color = col or STROKE
	s.Thickness = thick or 1.5
	s.Transparency = trans or 0
	s.Parent = parent
	return s
end

-- Aplicar tema ao frame principal
frame.BackgroundColor3 = BG
frame.BorderSizePixel = 0

local existingCorner = frame:FindFirstChildOfClass("UICorner")
if existingCorner then
	existingCorner.CornerRadius = UDim.new(0, 14)
else
	makeCorner(14, frame)
end

local existingStroke = frame:FindFirstChildOfClass("UIStroke")
if existingStroke then
	existingStroke:Destroy()
end
makeStroke(STROKE, 1.5, frame)

-- Linha decorativa no topo
local headerLine = Instance.new("Frame")
headerLine.Name = "HeaderLine"
headerLine.Size = UDim2.new(0.8, 0, 0, 2)
headerLine.Position = UDim2.new(0.1, 0, 0, 0)
headerLine.BackgroundColor3 = ACCENT
headerLine.BorderSizePixel = 0
headerLine.ZIndex = 3
headerLine.Parent = frame
makeCorner(1, headerLine)

-- Estilizar o titulo
local titleLabel = frame:FindFirstChildOfClass("TextLabel")
if titleLabel then
	titleLabel.BackgroundTransparency = 1
	titleLabel.TextColor3 = TEXT
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextSize = 16
end

-- Salvar template e botao fechar, destruir botoes antigos hardcoded
local torreTimes = {10, 15, 20, 25, 30}
local parkourTimes = {30, 40, 45, 50, 60, 100, 130}

local template = nil
local close = nil

for _, child in pairs(frame:GetChildren()) do
	if child:IsA("TextButton") then
		if child.Text == "X" or child.Name == "CloseBtn" then
			close = child
			-- Estilizar botao fechar
			child.BackgroundColor3 = RED
			child.TextColor3 = Color3.new(1,1,1)
			child.Font = Enum.Font.GothamBold
			local cc = child:FindFirstChildOfClass("UICorner")
			if not cc then makeCorner(8, child) end
		elseif not template then
			template = child:Clone()
			template.Name = "TimeTemplate"
			template.Visible = false
			-- Estilizar template
			template.BackgroundColor3 = ACCDIM
			template.TextColor3 = TEXT
			template.Font = Enum.Font.GothamBold
			local tc = template:FindFirstChildOfClass("UICorner")
			if not tc then makeCorner(8, template) end
			child:Destroy()
		else
			child:Destroy()
		end
	elseif child.Name == "ButtonsContainer" then
		child:Destroy()
	end
end

if close then
	close.Activated:Connect(function()
		frame.Visible = false
	end)
end

-- Container com scroll
local container = Instance.new("ScrollingFrame")
container.Name = "ButtonsContainer"
container.Size = UDim2.new(1, -20, 1, -60)
container.Position = UDim2.new(0, 10, 0, 50)
container.BackgroundTransparency = 1
container.ScrollBarThickness = 4
container.ScrollBarImageColor3 = ACCENT
container.AutomaticCanvasSize = Enum.AutomaticSize.Y
container.CanvasSize = UDim2.new(0, 0, 0, 0)
container.Parent = frame

local grid = Instance.new("UIGridLayout")
if template then
	grid.CellSize = template.Size
else
	grid.CellSize = UDim2.new(0, 100, 0, 40)
end
grid.CellPadding = UDim2.new(0, 10, 0, 10)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = container

event.OnClientEvent:Connect(function(action, courseName)
	if action == "OpenGui" then
		for _, c in pairs(container:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end

		local times = torreTimes
		if courseName then
			local lowerName = string.lower(courseName)
			if string.find(lowerName, "parkour") or string.find(lowerName, "parkur") then
				times = parkourTimes
			end
		end

		for i, t in ipairs(times) do
			local btn = template and template:Clone() or Instance.new("TextButton")
			btn.Name = "Btn_" .. t
			btn.Text = t .. "s"
			btn.Visible = true
			btn.LayoutOrder = i
			btn.BackgroundColor3 = ACCDIM
			btn.TextColor3 = TEXT
			btn.Font = Enum.Font.GothamBold
			btn:SetAttribute("CustomHover", true)
			btn.Parent = container
			local bc = btn:FindFirstChildOfClass("UICorner")
			if not bc then makeCorner(8, btn) end

			btn.MouseEnter:Connect(function()
				TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundColor3 = ACCENT}):Play()
			end)
			btn.MouseLeave:Connect(function()
				TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundColor3 = ACCDIM}):Play()
			end)

			btn.Activated:Connect(function()
				event:FireServer("Start", t)
				frame.Visible = false
			end)
		end

		frame.Visible = true
	end
end)

UINavigation.attach(frame, {
	onClose = function()
		frame.Visible = false
	end,
})
