local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UITheme = require(ReplicatedStorage:WaitForChild("UITheme"))
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer
local AdminEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("AdminEvent")

-- Configurable Admin User IDs (Sync with Server)
local ADMIN_IDS = {
	416122579,
	4315636604,
	8162835602,
}

local function isAdmin(player)
	return table.find(ADMIN_IDS, player.UserId) ~= nil or player:GetRankInGroup(0) >= 200
end

if not isAdmin(player) then return end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AdminBarGui"
screenGui.ResetOnSpawn = false
screenGui.Parent = player:WaitForChild("PlayerGui")

-- MAIN FRAME
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, 0, 0, 50) -- Começa fechado (0 de largura)
mainFrame.Position = UDim2.new(0.5, 0, 1, -80) -- Centralizado
mainFrame.BackgroundColor3 = UITheme.Colors.Surface
mainFrame.BackgroundTransparency = 1 -- Transparente no inicio
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = false -- Sugestoes ficam acima da barra e precisam aparecer
mainFrame.Parent = screenGui

local uiCorner = Instance.new("UICorner")
uiCorner.CornerRadius = UDim.new(0, 8)
uiCorner.Parent = mainFrame

local uiStroke = Instance.new("UIStroke")
uiStroke.Color = UITheme.Colors.Text
uiStroke.Transparency = 1
uiStroke.Thickness = 1.5
uiStroke.Parent = mainFrame

local uiPadding = Instance.new("UIPadding")
uiPadding.PaddingLeft = UDim.new(0, 15)
uiPadding.PaddingRight = UDim.new(0, 15)
uiPadding.Parent = mainFrame

local icon = Instance.new("TextLabel")
icon.Size = UDim2.new(0, 30, 1, 0)
icon.BackgroundTransparency = 1
icon.Text = "⚡"
icon.Font = Enum.Font.GothamBold
icon.TextSize = 22
icon.TextColor3 = UITheme.Colors.Warning
icon.TextTransparency = 1
icon.Parent = mainFrame

local textBox = Instance.new("TextBox")
textBox.Name = "CommandInput"
textBox.Size = UDim2.new(0, 380, 1, 0)
textBox.Position = UDim2.new(0, 35, 0, 0)
textBox.BackgroundTransparency = 1
textBox.TextXAlignment = Enum.TextXAlignment.Left
textBox.TextColor3 = UITheme.Colors.Text
textBox.PlaceholderColor3 = UITheme.Colors.TextMuted
textBox.PlaceholderText = "Digite um comando... (ex: kill thcruz)"
textBox.Text = ""
textBox.Font = Enum.Font.GothamMedium
textBox.TextSize = 18
textBox.TextTransparency = 1
textBox.ClearTextOnFocus = false
-- Barra fechada (largura 0) nao pode capturar clique: o TextBox de 380 px
-- continua na tela por ClipsDescendants=false e bloqueia botoes de outras GUIs.
textBox.Active = false
textBox.Visible = false
textBox.Parent = mainFrame

-- SUGGESTIONS CONTAINER (DROPDOWN)
local suggContainer = Instance.new("Frame")
suggContainer.Name = "Suggestions"
suggContainer.Size = UDim2.new(1, 0, 0, 0)
suggContainer.Position = UDim2.new(0, 0, 0, -10)
suggContainer.AnchorPoint = Vector2.new(0, 1)
suggContainer.BackgroundColor3 = UITheme.Colors.SurfaceRaised
suggContainer.BackgroundTransparency = 0.1
suggContainer.ClipsDescendants = true
suggContainer.Parent = mainFrame

local suggCorner = Instance.new("UICorner")
suggCorner.CornerRadius = UDim.new(0, 8)
suggCorner.Parent = suggContainer

local suggStroke = Instance.new("UIStroke")
suggStroke.Color = UITheme.Colors.Text
suggStroke.Transparency = 1
suggStroke.Thickness = 1
suggStroke.Parent = suggContainer

local suggLayout = Instance.new("UIListLayout")
suggLayout.SortOrder = Enum.SortOrder.LayoutOrder
suggLayout.Padding = UDim.new(0, 2)
suggLayout.Parent = suggContainer

local suggPadding = Instance.new("UIPadding")
suggPadding.PaddingTop = UDim.new(0, 5)
suggPadding.PaddingBottom = UDim.new(0, 5)
suggPadding.PaddingLeft = UDim.new(0, 5)
suggPadding.PaddingRight = UDim.new(0, 5)
suggPadding.Parent = suggContainer

local commands = {"kick", "ban", "team", "kill", "heal", "to", "goto", "bring", "speed", "jump", "freeze", "thaw", "unfreeze"}
local isVisible = false
local currentSuggestions = {}
local selectedIndex = 1

local function toggleAdminBar()
	isVisible = not isVisible
	textBox.Active = isVisible
	textBox.Visible = isVisible
	if isVisible then
		-- ANIMAÇÃO DE ABRIR A LINHA
		TweenService:Create(mainFrame, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundTransparency = 0.1}):Play()
		TweenService:Create(uiStroke, TweenInfo.new(0.15), {Transparency = 0.4}):Play()
		
		-- Estica a barra a partir do centro
		local tw = TweenService:Create(mainFrame, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.new(0, 450, 0, 50),
			Position = UDim2.new(0.5, -225, 1, -80)
		})
		tw:Play()
		
		-- Faz os textos aparecerem gradualmente
		tw.Completed:Connect(function()
			if not isVisible then return end
			TweenService:Create(icon, TweenInfo.new(0.2), {TextTransparency = 0}):Play()
			TweenService:Create(textBox, TweenInfo.new(0.2), {TextTransparency = 0}):Play()
			textBox:CaptureFocus()
		end)
	else
		-- ANIMAÇÃO DE FECHAR A LINHA
		suggContainer.Size = UDim2.new(1, 0, 0, 0)
		suggStroke.Transparency = 1
		
		TweenService:Create(icon, TweenInfo.new(0.1), {TextTransparency = 1}):Play()
		TweenService:Create(textBox, TweenInfo.new(0.1), {TextTransparency = 1}):Play()
		textBox:ReleaseFocus()
		
		task.wait(0.1)
		
		-- Encolhe a barra de volta pro centro
		local tw = TweenService:Create(mainFrame, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = UDim2.new(0, 0, 0, 50),
			Position = UDim2.new(0.5, 0, 1, -80)
		})
		tw:Play()
		
		tw.Completed:Connect(function()
			if isVisible then return end
			TweenService:Create(mainFrame, TweenInfo.new(0.1), {BackgroundTransparency = 1}):Play()
			TweenService:Create(uiStroke, TweenInfo.new(0.1), {Transparency = 1}):Play()
		end)
	end
end

-- Acesso por toque: a tecla P nao existe no mobile
local isTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
if isTouchOnly then
	local adminToggle = Instance.new("TextButton")
	adminToggle.Name = "AdminToggle"
	adminToggle.Size = UDim2.fromOffset(44, 44)
	adminToggle.Position = UDim2.new(0, 8, 0, 8)
	adminToggle.BackgroundColor3 = UITheme.Colors.SurfaceRaised
	adminToggle.BackgroundTransparency = 0.2
	adminToggle.Text = "⚡"
	adminToggle.TextSize = 20
	adminToggle.Font = Enum.Font.GothamBold
	adminToggle.TextColor3 = UITheme.Colors.Warning
	adminToggle.Parent = screenGui
	local adminToggleCorner = Instance.new("UICorner")
	adminToggleCorner.CornerRadius = UDim.new(0, 8)
	adminToggleCorner.Parent = adminToggle
	adminToggle.Activated:Connect(toggleAdminBar)
end

local function clearSuggestions()
	for _, child in ipairs(suggContainer:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	currentSuggestions = {}
end

local function createSuggestionItem(text, subText, imageId)
	local item = Instance.new("Frame")
	item.Size = UDim2.new(1, 0, 0, 40)
	item.BackgroundColor3 = UITheme.Colors.Border
	item.BackgroundTransparency = 1
	item.BorderSizePixel = 0
	
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = item
	
	if imageId then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.new(0, 30, 0, 30)
		img.Position = UDim2.new(0, 5, 0.5, -15)
		img.BackgroundTransparency = 1
		img.Image = imageId
		img.Parent = item
		
		local imgCorner = Instance.new("UICorner")
		imgCorner.CornerRadius = UDim.new(1, 0)
		imgCorner.Parent = img
	end
	
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, imageId and -45 or -10, 1, 0)
	title.Position = UDim2.new(0, imageId and 40 or 10, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = text
	title.Font = Enum.Font.GothamMedium
	title.TextSize = 16
	title.TextColor3 = UITheme.Colors.Text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = item
	
	if subText then
		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(0, 100, 1, 0)
		sub.Position = UDim2.new(1, -110, 0, 0)
		sub.BackgroundTransparency = 1
		sub.Text = subText
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 12
		sub.TextColor3 = UITheme.Colors.TextMuted
		sub.TextXAlignment = Enum.TextXAlignment.Right
		sub.Parent = item
	end
	
	return item
end

local function renderSuggestions()
	for i, frame in ipairs(currentSuggestions) do
		if i == selectedIndex then
			TweenService:Create(frame, TweenInfo.new(0.15), {BackgroundTransparency = 0}):Play()
		else
			TweenService:Create(frame, TweenInfo.new(0.15), {BackgroundTransparency = 1}):Play()
		end
		frame.Parent = suggContainer
	end
	
	if #currentSuggestions > 0 then
		local totalHeight = (#currentSuggestions * 42) + 10
		TweenService:Create(suggContainer, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Size = UDim2.new(1, 0, 0, totalHeight)}):Play()
		TweenService:Create(suggStroke, TweenInfo.new(0.2), {Transparency = 0.8}):Play()
	else
		TweenService:Create(suggContainer, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Size = UDim2.new(1, 0, 0, 0)}):Play()
		TweenService:Create(suggStroke, TweenInfo.new(0.15), {Transparency = 1}):Play()
	end
end

local function updateAutofill()
    local input = textBox.Text:lower()
    clearSuggestions()

    if input == "" then
		renderSuggestions()
		return 
	end

    local parts = string.split(input, " ")
    local cmdPart = parts[1]
    local namePart = parts[2]
	
	selectedIndex = 1

    if #parts == 1 then
        for _, cmd in ipairs(commands) do
            if cmd:sub(1, #cmdPart) == cmdPart then
				local item = createSuggestionItem(cmd, "Comando")
				item:SetAttribute("Value", cmd .. " ")
				table.insert(currentSuggestions, item)
            end
        end
    elseif #parts >= 2 then
        local foundCommand = false
        for _, cmd in ipairs(commands) do
            if cmd == cmdPart then
                foundCommand = true
                break
            end
        end

        if foundCommand then
            for _, p in ipairs(Players:GetPlayers()) do
                local name = p.Name:lower()
                local disp = p.DisplayName:lower()
                if name:sub(1, #namePart) == namePart or disp:sub(1, #namePart) == namePart then
					local thumb = "rbxthumb://type=AvatarHeadShot&id=" .. p.UserId .. "&w=48&h=48"
					local item = createSuggestionItem(p.Name, "@" .. p.DisplayName, thumb)
					item:SetAttribute("Value", cmdPart .. " " .. p.Name .. " ")
					table.insert(currentSuggestions, item)
                end
            end
        end
    end
	
	while #currentSuggestions > 5 do
		local popped = table.remove(currentSuggestions)
		popped:Destroy()
	end

	renderSuggestions()
end

textBox:GetPropertyChangedSignal("Text"):Connect(updateAutofill)

UserInputService.InputBegan:Connect(function(input, processed)
	if not isVisible then
		if input.KeyCode == Enum.KeyCode.P and not processed then
			toggleAdminBar()
		end
		return
	end

    if input.KeyCode == Enum.KeyCode.Down then
		if #currentSuggestions > 0 then
			selectedIndex = math.min(selectedIndex + 1, #currentSuggestions)
			renderSuggestions()
		end
	elseif input.KeyCode == Enum.KeyCode.Up then
		if #currentSuggestions > 0 then
			selectedIndex = math.max(selectedIndex - 1, 1)
			renderSuggestions()
		end
	elseif input.KeyCode == Enum.KeyCode.Tab then
		if #currentSuggestions > 0 and currentSuggestions[selectedIndex] then
			textBox.Text = currentSuggestions[selectedIndex]:GetAttribute("Value")
			textBox.CursorPosition = #textBox.Text + 1
			task.wait()
			textBox:CaptureFocus()
		end
    end
end)

textBox.FocusLost:Connect(function(enterPressed)
	if not enterPressed then return end

	local text = textBox.Text
	local parts = string.split(text, " ")
	if #parts == 1 and #currentSuggestions > 0 then
		text = currentSuggestions[selectedIndex]:GetAttribute("Value")
		parts = string.split(text, " ")
	end

	local cmd = parts[1] and parts[1]:lower()
	local target = parts[2]
	local extra = parts[3]

	if not cmd or cmd == "" then
		toggleAdminBar()
		return
	end

	if cmd == "team" or cmd == "speed" or cmd == "jump" then
		if target and extra then
			AdminEvent:FireServer(cmd, target, extra)
			print("[AdminBar] Executed " .. cmd .. " on " .. target .. " -> " .. extra)
		else
			warn("Uso: " .. cmd .. " <player> <extra>")
		end
	else
		if target then
			AdminEvent:FireServer(cmd, target)
			print("[AdminBar] Executed " .. cmd .. " on " .. target)
		end
	end

	textBox.Text = ""
	clearSuggestions()
	toggleAdminBar()
end)
