local frame = script.Parent.Parent:WaitForChild("Frame")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(ReplicatedStorage:WaitForChild("UITheme"))
local UINavigation = require(ReplicatedStorage:WaitForChild("UINavigation"))

local function applyTheme()
	local frame = script.Parent.Parent:WaitForChild("Frame")
	local C = Theme.Colors

	frame.BackgroundColor3 = C.Surface
	frame.BorderSizePixel = 0
	local c = frame:FindFirstChildOfClass("UICorner")
	if c then c.CornerRadius = UDim.new(0, Theme.Radius.Panel) end
	local s = frame:FindFirstChildOfClass("UIStroke")
	if s then s.Color = C.Border s.Thickness = Theme.Stroke.Thickness end

	local title = frame:FindFirstChild("LojaTitle")
	if title then
		title.TextColor3 = C.Text
		title.Font = Theme.Typography.Family.Display
		title.TextSize = Theme.Typography.Sizes.Title
	end

	local fechar = frame:FindFirstChild("BTN_FECHA")
	if fechar then
		fechar.BackgroundColor3 = C.SurfaceRaised
		fechar.TextColor3 = C.Text
		fechar.Font = Theme.Fonts.Bold
		fechar.TextSize = Theme.Typography.Sizes.Body
		local fc = fechar:FindFirstChildOfClass("UICorner")
		if fc then fc.CornerRadius = UDim.new(0, Theme.Radius.Control) end
	end

	for _, childName in ipairs({"VIP", "RADIO", "DINHEIRO2X"}) do
		local item = frame:FindFirstChild(childName)
		if item then
			item.BackgroundColor3 = C.SurfaceRaised
			local ic = item:FindFirstChildOfClass("UICorner")
			if ic then ic.CornerRadius = UDim.new(0, Theme.Radius.Panel) end
			local is = item:FindFirstChildOfClass("UIStroke")
			if is then is.Color = C.Border is.Thickness = Theme.Stroke.Thickness end
			for _, child in ipairs(item:GetChildren()) do
				if child:IsA("TextLabel") then
					if child.Name == "Description" then
						child.TextColor3 = C.TextMuted
					else
						child.TextColor3 = C.Text
					end
				elseif child:IsA("TextButton") then
					child.BackgroundColor3 = C.Accent
					child.TextColor3 = C.TextOnAccent
					child.Font = Theme.Fonts.Bold
					local bc = child:FindFirstChildOfClass("UICorner")
					if bc then bc.CornerRadius = UDim.new(0, Theme.Radius.Control) end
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
	btn.Activated:Connect(function()
		frame.Visible = true
	end)
end

UINavigation.attach(frame, {
	onClose = function()
		frame.Visible = false
	end,
})
