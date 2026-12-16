local frame = script.Parent.Parent:WaitForChild("Frame")

local function applyTheme()
	local BG     = Color3.fromRGB(10, 16, 10)
	local PANEL  = Color3.fromRGB(18, 28, 18)
	local ACCENT = Color3.fromRGB(72, 200, 72)
	local ACCDIM = Color3.fromRGB(40, 110, 40)
	local RED    = Color3.fromRGB(195, 45, 45)
	local TEXT   = Color3.fromRGB(210, 230, 210)
	local STROKE = Color3.fromRGB(50, 90, 50)

	-- Frame principal
	frame.BackgroundColor3 = BG
	frame.BorderSizePixel = 0
	local c = frame:FindFirstChildOfClass("UICorner")
	if c then c.CornerRadius = UDim.new(0, 14) end
	local s = frame:FindFirstChildOfClass("UIStroke")
	if s then s.Color = STROKE s.Thickness = 1.5 end
	
	-- Linha decorativa
	local hline = frame:FindFirstChild("HeaderLine")
	if not hline then
		hline = Instance.new("Frame")
		hline.Name = "HeaderLine"
		hline.Size = UDim2.new(0.8, 0, 0, 2)
		hline.Position = UDim2.new(0.1, 0, 0, 0)
		hline.BackgroundColor3 = ACCENT
		hline.BorderSizePixel = 0
		hline.ZIndex = 3
		hline.Parent = frame
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(0, 1)
		hc.Parent = hline
	end

	-- Titulo
	local title = frame:FindFirstChild("LojaTitle")
	if title then
		title.TextColor3 = TEXT
		title.Font = Enum.Font.GothamBlack
	end

	-- Fechar
	local fechar = frame:FindFirstChild("BTN_FECHA")
	if fechar then
		fechar.BackgroundColor3 = RED
		fechar.TextColor3 = Color3.new(1,1,1)
		fechar.Font = Enum.Font.GothamBold
		local fc = fechar:FindFirstChildOfClass("UICorner")
		if not fc then
			fc = Instance.new("UICorner")
			fc.CornerRadius = UDim.new(0, 8)
			fc.Parent = fechar
		end
	end

	-- Items
	for _, childName in ipairs({"VIP", "RADIO", "DINHEIRO2X"}) do
		local item = frame:FindFirstChild(childName)
		if item then
			item.BackgroundColor3 = PANEL
			local ic = item:FindFirstChildOfClass("UICorner")
			if ic then ic.CornerRadius = UDim.new(0, 12) end
			local is = item:FindFirstChildOfClass("UIStroke")
			if is then is.Color = STROKE is.Thickness = 1.5 end
			
			for _, child in ipairs(item:GetChildren()) do
				if child:IsA("TextLabel") then
					child.TextColor3 = TEXT
					child.Font = Enum.Font.GothamBold
				elseif child:IsA("TextButton") then
					child.BackgroundColor3 = ACCDIM
					child.TextColor3 = Color3.new(1,1,1)
					child.Font = Enum.Font.GothamBold
					local bc = child:FindFirstChildOfClass("UICorner")
					if not bc then
						bc = Instance.new("UICorner")
						bc.CornerRadius = UDim.new(0, 8)
						bc.Parent = child
					else
						bc.CornerRadius = UDim.new(0, 8)
					end
				end
			end
		end
	end
end
applyTheme()
local btn = script.Parent

local players = game:GetService("Players")
local plr = players.LocalPlayer
local dataFolder = plr:WaitForChild("PlayerScripts"):WaitForChild("Data", 10)
local OnMobile = dataFolder and dataFolder:WaitForChild("OnMobile", 5)
local isMobile = OnMobile and OnMobile.Value or false

if _G.LojaIcon then
	pcall(function() _G.LojaIcon:destroy() end)
	_G.LojaIcon = nil
end

if isMobile then
	btn.Visible = false -- Esconde o botão físico no mobile
	
	-- Organiza o layout da loja verticalmente para caber na tela do celular
	if not frame:FindFirstChild("MobileScroll") then
		local scrollingFrame = Instance.new("ScrollingFrame")
		scrollingFrame.Name = "MobileScroll"
		scrollingFrame.Size = UDim2.new(1, 0, 1, -50)
		scrollingFrame.Position = UDim2.new(0, 0, 0, 50)
		scrollingFrame.BackgroundTransparency = 1
		scrollingFrame.BorderSizePixel = 0
		scrollingFrame.ScrollBarThickness = 4
		scrollingFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
		scrollingFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scrollingFrame.ZIndex = 8
		scrollingFrame.Parent = frame
		
		local listLayout = Instance.new("UIListLayout")
		listLayout.Padding = UDim.new(0, 10)
		listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Parent = scrollingFrame
		
		-- Reparenta os itens para o scrollingFrame e ajusta largura responsiva
		for _, childName in ipairs({"VIP", "RADIO", "DINHEIRO2X"}) do
			local item = frame:FindFirstChild(childName)
			if item then
				item.Parent = scrollingFrame
				item.Size = UDim2.new(0.9, 0, 0, 180) -- largura responsiva, altura 180
				item.Position = UDim2.new(0, 0, 0, 0) -- limpa posição manual
			end
		end
		
		-- Centraliza a tela principal da loja de forma responsiva
		frame.Size = UDim2.new(0.9, 0, 0.85, 0)
		frame.Position = UDim2.new(0.5, 0, 0.5, 0)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		
		-- Reposiciona o botão fechar original
		local btnFecha = frame:FindFirstChild("BTN_FECHA")
		if btnFecha then
			btnFecha.Position = UDim2.new(1, -90, 0, 10)
		end
	end
	
	-- Cria o ícone da TopBar
	local Icon = require(game.Workspace.TopbarPlus.Icon)
	local topbarIcon = Icon.new()
		:setLabel("🛒 Loja")
		:setOrder(4)
	_G.LojaIcon = topbarIcon
	
	topbarIcon.selected:Connect(function()
		frame.Visible = true
	end)
	topbarIcon.deselected:Connect(function()
		frame.Visible = false
	end)
	
	-- Fecha o topbar icon se fechar pelo botão do painel
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible and topbarIcon.isSelected then
			topbarIcon:deselect()
		end
	end)
else
	btn.MouseButton1Click:Connect(function()
		frame.Visible = true
	end)
end
