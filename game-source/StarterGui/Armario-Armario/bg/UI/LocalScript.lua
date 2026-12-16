local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local frame = script.Parent.Parent
local ui = frame:WaitForChild("UI")
local mostruario = frame:WaitForChild("Mostruario")
local btnEquipa = frame:WaitForChild("BTN_EQUIPA")
local btnAdd = frame:WaitForChild("BTN_ADD")
local btnFecha = frame:WaitForChild("BTN_FECHA")

local characterFolder = ReplicatedStorage:WaitForChild("Character")
local ArmarioEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("ArmarioEvent")

local CATEGORY_CONFIG = {
	{ key = "EB", folder = "Accessories", image = "rbxassetid://109542655893452", always = true },
	{ key = "BAC", folder = "AcessoriesBAC", image = "rbxassetid://92250169499083" },
	{ key = "PE", folder = "AcessoriesPE", image = "rbxassetid://103291012426830" },
	{ key = "CIE", folder = "AcessoriesCIE", image = "rbxassetid://79791741132183" },
	{ key = "FE", folder = "AcessoriesFE", image = "rbxassetid://114326025498170" },
}

local MAX_ACCESSORIES = 9
local selectedAccessory = nil
local selectedButton = nil
local currentDisplayModel = nil
local buttonsByName = {}
local allItemRecords = {}
local rotation = 0

local AutoEquip = player:FindFirstChild("AutoEquip") or player:WaitForChild("AutoEquip", 10)
if not AutoEquip then
	AutoEquip = Instance.new("Folder")
	AutoEquip.Name = "AutoEquip"
	AutoEquip.Parent = player
end

local function ensureChild(className, name, parent)
	local child = parent:FindFirstChild(name)
	if child and child.ClassName == className then
		return child
	end
	if child then
		child:Destroy()
	end
	child = Instance.new(className)
	child.Name = name
	child.Parent = parent
	return child
end

local function styleText(object, size, bold)
	object.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
	object.TextSize = size
	object.TextWrapped = true
	object.TextColor3 = Color3.fromRGB(240, 244, 238)
end

local function setCorner(object, radius)
	local corner = ensureChild("UICorner", "UICorner", object)
	corner.CornerRadius = UDim.new(0, radius)
	return corner
end

local function setStroke(object, color, thickness, transparency)
	local stroke = ensureChild("UIStroke", "UIStroke", object)
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return stroke
end

local function prettifyName(name)
	return tostring(name):gsub("_", " ")
end

local function isInAutoEquip(name)
	return AutoEquip and AutoEquip:FindFirstChild(name) ~= nil
end

local function isEquipped(name)
	local character = player.Character
	return character and character:FindFirstChild(name) ~= nil
end

local function equippedCount()
	local character = player.Character
	if not character then return 0 end
	local count = 0
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") then
			count += 1
		end
	end
	return count
end

local searchBox = ensureChild("TextBox", "SearchBox", frame)
searchBox.Size = UDim2.new(0, 299, 0, 34)
searchBox.Position = UDim2.new(0.025151778, 0, 0.0646464676, 0)
searchBox.BackgroundColor3 = Color3.fromRGB(18, 22, 18)
searchBox.PlaceholderText = "Buscar acessorio"
searchBox.Text = ""
searchBox.ClearTextOnFocus = false
styleText(searchBox, 13, false)
setCorner(searchBox, 8)
setStroke(searchBox, Color3.fromRGB(86, 108, 76), 1.2, 0.2)

local selectedLabel = ensureChild("TextLabel", "SelectedLabel", frame)
selectedLabel.Size = UDim2.new(0, 646, 0, 28)
selectedLabel.Position = UDim2.new(0.31136167, 0, 0.074, 0)
selectedLabel.BackgroundTransparency = 1
selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
styleText(selectedLabel, 15, true)
selectedLabel.Text = "Selecione um item"

local statusLabel = ensureChild("TextLabel", "StatusLabel", frame)
statusLabel.Size = UDim2.new(0, 646, 0, 28)
statusLabel.Position = UDim2.new(0.31136167, 0, 0.808, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
styleText(statusLabel, 13, false)
statusLabel.TextColor3 = Color3.fromRGB(180, 194, 174)
statusLabel.Text = "Pronto"

local countLabel = ensureChild("TextLabel", "CountLabel", frame)
countLabel.Size = UDim2.new(0, 165, 0, 24)
countLabel.Position = UDim2.new(0.804, 0, 0.872727275, 36)
countLabel.BackgroundTransparency = 1
countLabel.TextXAlignment = Enum.TextXAlignment.Center
styleText(countLabel, 12, false)
countLabel.TextColor3 = Color3.fromRGB(180, 194, 174)

ui.Position = UDim2.new(0.025151778, 0, 0.145, 0)
ui.Size = UDim2.new(0, 299, 0, 392)
ui.BackgroundColor3 = Color3.fromRGB(8, 10, 8)
ui.ScrollBarThickness = 6
ui.ScrollingDirection = Enum.ScrollingDirection.Y
ui.AutomaticCanvasSize = Enum.AutomaticSize.Y
ui.CanvasSize = UDim2.new(0, 0, 0, 0)
setCorner(ui, 8)
setStroke(ui, Color3.fromRGB(55, 74, 52), 1.5, 0)

local uiLayout = ui:FindFirstChildOfClass("UIListLayout") or Instance.new("UIListLayout")
uiLayout.FillDirection = Enum.FillDirection.Vertical
uiLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
uiLayout.SortOrder = Enum.SortOrder.LayoutOrder
uiLayout.Padding = UDim.new(0, 12)
uiLayout.Parent = ui

mostruario.BackgroundColor3 = Color3.fromRGB(6, 8, 6)
mostruario.LightColor = Color3.fromRGB(255, 255, 255)
mostruario.Ambient = Color3.fromRGB(145, 155, 140)
setCorner(mostruario, 8)
setStroke(mostruario, Color3.fromRGB(58, 82, 53), 1.5, 0)

for _, button in ipairs({ btnEquipa, btnAdd, btnFecha }) do
	button.BackgroundColor3 = Color3.fromRGB(22, 28, 20)
	button.AutoButtonColor = true
	button.TextColor3 = Color3.fromRGB(240, 244, 238)
	button.TextSize = 13
	button.Font = Enum.Font.GothamBold
	button.TextWrapped = true
	setCorner(button, 8)
	setStroke(button, Color3.fromRGB(86, 108, 76), 1.3, 0)
end
btnEquipa.Text = "EQUIPAR"
btnAdd.Text = "AUTO-EQUIP"
btnFecha.Text = "FECHAR"

local viewportCamera = mostruario:FindFirstChildOfClass("Camera") or Instance.new("Camera")
viewportCamera.Name = "ArmarioCamera"
viewportCamera.Parent = mostruario
mostruario.CurrentCamera = viewportCamera

local function setStatus(message, ok)
	statusLabel.Text = message or ""
	statusLabel.TextColor3 = ok == false and Color3.fromRGB(255, 130, 112) or Color3.fromRGB(180, 194, 174)
end

local function updateActionButtons()
	local hasSelection = selectedAccessory ~= nil
	btnEquipa.Active = hasSelection
	btnAdd.Active = hasSelection
	btnEquipa.AutoButtonColor = hasSelection
	btnAdd.AutoButtonColor = hasSelection
	btnEquipa.TextTransparency = hasSelection and 0 or 0.45
	btnAdd.TextTransparency = hasSelection and 0 or 0.45

	if not selectedAccessory then
		btnEquipa.Text = "EQUIPAR"
		btnAdd.Text = "AUTO-EQUIP"
	else
		btnEquipa.Text = isEquipped(selectedAccessory) and "DESEQUIPAR" or "EQUIPAR"
		btnAdd.Text = isInAutoEquip(selectedAccessory) and "REMOVER AUTO" or "AUTO-EQUIP"
	end
	countLabel.Text = string.format("%d/%d equipados", equippedCount(), MAX_ACCESSORIES)
end

local function updateButtonVisual(button, name)
	local equipped = isEquipped(name)
	local auto = isInAutoEquip(name)
	local selected = selectedButton == button
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if selected then
		button.BackgroundColor3 = Color3.fromRGB(70, 92, 55)
		if stroke then stroke.Color = Color3.fromRGB(180, 220, 140) end
	elseif equipped then
		button.BackgroundColor3 = Color3.fromRGB(38, 61, 40)
		if stroke then stroke.Color = Color3.fromRGB(96, 176, 96) end
	elseif auto then
		button.BackgroundColor3 = Color3.fromRGB(46, 44, 28)
		if stroke then stroke.Color = Color3.fromRGB(195, 172, 92) end
	else
		button.BackgroundColor3 = Color3.fromRGB(18, 22, 18)
		if stroke then stroke.Color = Color3.fromRGB(55, 74, 52) end
	end
	local suffix = ""
	if equipped then suffix ..= "  [EQ]" end
	if auto then suffix ..= "  [AUTO]" end
	button.Text = prettifyName(name) .. suffix
end

local function refreshAllButtons()
	for name, button in pairs(buttonsByName) do
		updateButtonVisual(button, name)
	end
	updateActionButtons()
end

local function clearViewport()
	if currentDisplayModel then
		currentDisplayModel:Destroy()
		currentDisplayModel = nil
	end
end

local function updateMostruario(accessory, button)
	clearViewport()
	selectedAccessory = accessory.Name
	selectedButton = button
	selectedLabel.Text = prettifyName(accessory.Name)

	local model = Instance.new("Model")
	model.Name = "DisplayModel"
	model.Parent = mostruario

	local clone = accessory:Clone()
	clone.Parent = model
	local handle = clone:FindFirstChild("Handle")
	if handle and handle:IsA("BasePart") then
		handle.Anchored = true
		handle.CFrame = CFrame.new(0, 0, 0)
	end

	local _, size = model:GetBoundingBox()
	local maxDim = math.max(size.X, size.Y, size.Z, 1)
	local distance = math.clamp(maxDim * 2.4, 4, 14)
	viewportCamera.CFrame = CFrame.lookAt(Vector3.new(distance, distance * 0.35, distance), Vector3.new(0, 0, 0))
	currentDisplayModel = model
	rotation = 0

	setStatus("Item selecionado.", true)
	refreshAllButtons()
end

RunService.RenderStepped:Connect(function(dt)
	if currentDisplayModel then
		rotation += dt * 0.75
		currentDisplayModel:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, rotation, 0))
	end
end)

local function createItemButton(accessory, parent)
	local button = Instance.new("TextButton")
	button.Name = "BTN_" .. accessory.Name
	button.Size = UDim2.new(1, -10, 0, 42)
	button.BackgroundColor3 = Color3.fromRGB(18, 22, 18)
	button.BorderSizePixel = 0
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.TextWrapped = true
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.TextColor3 = Color3.fromRGB(240, 244, 238)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 12
	button.Parent = parent
	setCorner(button, 7)
	setStroke(button, Color3.fromRGB(55, 74, 52), 1, 0.15)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = button

	button.MouseEnter:Connect(function()
		if selectedButton ~= button then
			TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(28, 36, 27) }):Play()
		end
	end)
	button.MouseLeave:Connect(function()
		updateButtonVisual(button, accessory.Name)
	end)
	button.MouseButton1Click:Connect(function()
		updateMostruario(accessory, button)
	end)

	buttonsByName[accessory.Name] = button
	table.insert(allItemRecords, { name = accessory.Name, button = button, category = parent.Parent })
	updateButtonVisual(button, accessory.Name)
	return button
end

local function createCategory(config, order)
	local folder = characterFolder:FindFirstChild(config.folder)
	if not folder then return end

	local container = Instance.new("Frame")
	container.Name = "Fundo_" .. config.key
	container.LayoutOrder = order
	container.Size = UDim2.new(1, -10, 0, 260)
	container.BackgroundColor3 = Color3.fromRGB(12, 15, 12)
	container.BorderSizePixel = 0
	container.Parent = ui
	setCorner(container, 8)
	setStroke(container, Color3.fromRGB(45, 66, 43), 1, 0.15)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -58, 0, 48)
	title.Position = UDim2.new(0, 12, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = config.key
	title.TextXAlignment = Enum.TextXAlignment.Left
	styleText(title, 20, true)
	title.Parent = container

	local image = Instance.new("ImageLabel")
	image.Size = UDim2.new(0, 34, 0, 34)
	image.Position = UDim2.new(1, -44, 0, 7)
	image.BackgroundTransparency = 1
	image.Image = config.image
	image.Parent = container

	local scrolling = Instance.new("ScrollingFrame")
	scrolling.Name = "Scrolling"
	scrolling.Size = UDim2.new(1, -10, 1, -58)
	scrolling.Position = UDim2.new(0, 5, 0, 52)
	scrolling.BackgroundTransparency = 1
	scrolling.BorderSizePixel = 0
	scrolling.ScrollBarThickness = 4
	scrolling.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scrolling.CanvasSize = UDim2.new(0, 0, 0, 0)
	scrolling.Parent = container

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.Name
	list.Parent = scrolling

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 2)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = scrolling

	local accessories = {}
	for _, item in ipairs(folder:GetChildren()) do
		if item:IsA("Accessory") then
			table.insert(accessories, item)
		end
	end
	table.sort(accessories, function(a, b)
		return a.Name < b.Name
	end)
	for _, item in ipairs(accessories) do
		createItemButton(item, scrolling)
	end
end

local function visibleTeamCategories()
	local teamName = player.Team and string.upper(player.Team.Name) or ""
	local categories = {}
	for _, config in ipairs(CATEGORY_CONFIG) do
		if config.always or string.find(teamName, config.key, 1, true) then
			table.insert(categories, config)
		end
	end
	return categories
end

local function clearCategories()
	for _, child in ipairs(ui:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	buttonsByName = {}
	allItemRecords = {}
	selectedButton = nil
	selectedAccessory = nil
	selectedLabel.Text = "Selecione um item"
	clearViewport()
end

local function applySearch()
	local query = string.lower(searchBox.Text)
	local anyVisible = false
	local categoryVisible = {}
	for _, record in ipairs(allItemRecords) do
		local visible = query == "" or string.find(string.lower(record.name), query, 1, true) ~= nil
		record.button.Visible = visible
		if visible then
			anyVisible = true
			categoryVisible[record.category] = true
		end
	end
	for _, record in ipairs(allItemRecords) do
		record.category.Visible = categoryVisible[record.category] == true
	end
	if query ~= "" and not anyVisible then
		setStatus("Nenhum item encontrado.", false)
	elseif query ~= "" then
		setStatus("Filtro aplicado.", true)
	else
		setStatus("Pronto", true)
	end
end

local function loadCategories()
	clearCategories()
	local categories = visibleTeamCategories()
	for index, config in ipairs(categories) do
		createCategory(config, index)
	end
	task.defer(function()
		ui.CanvasSize = UDim2.new(0, 0, 0, uiLayout.AbsoluteContentSize.Y + 16)
		applySearch()
		refreshAllButtons()
	end)
end

btnEquipa.MouseButton1Click:Connect(function()
	if not selectedAccessory then
		setStatus("Selecione um item primeiro.", false)
		return
	end
	setStatus("Aplicando item...", true)
	ArmarioEvent:FireServer("Equip", selectedAccessory)
end)

btnAdd.MouseButton1Click:Connect(function()
	if not selectedAccessory then
		setStatus("Selecione um item primeiro.", false)
		return
	end
	setStatus("Atualizando auto-equip...", true)
	ArmarioEvent:FireServer("Add", selectedAccessory)
end)

btnFecha.MouseButton1Click:Connect(function()
	frame.Parent.Enabled = false
end)

ArmarioEvent.OnClientEvent:Connect(function(action, payload)
	if action ~= "Result" or type(payload) ~= "table" then return end
	setStatus(payload.message or "Atualizado.", payload.ok)
	task.delay(0.1, refreshAllButtons)
end)

searchBox:GetPropertyChangedSignal("Text"):Connect(applySearch)
player:GetPropertyChangedSignal("Team"):Connect(function()
	loadCategories()
	ArmarioEvent:FireServer("Sync")
end)
if AutoEquip then
	AutoEquip.ChildAdded:Connect(refreshAllButtons)
	AutoEquip.ChildRemoved:Connect(refreshAllButtons)
end
player.CharacterAdded:Connect(function(character)
	character.ChildAdded:Connect(refreshAllButtons)
	character.ChildRemoved:Connect(refreshAllButtons)
	task.delay(0.4, refreshAllButtons)
end)
if player.Character then
	player.Character.ChildAdded:Connect(refreshAllButtons)
	player.Character.ChildRemoved:Connect(refreshAllButtons)
end

ArmarioEvent:FireServer("Sync")
loadCategories()
updateActionButtons()
