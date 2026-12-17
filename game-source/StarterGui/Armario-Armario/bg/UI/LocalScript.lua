local Theme = require(game:GetService("ReplicatedStorage"):WaitForChild("UITheme"))
local C = Theme.Colors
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
local UINavigation = require(ReplicatedStorage:WaitForChild("UINavigation"))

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

local AutoEquip = player:FindFirstChild("AutoEquip")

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
	object.TextColor3 = C.Text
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

local TEAM_FOLDER_BY_KEY = { BAC = "AcessoriesBAC", PE = "AcessoriesPE", CIE = "AcessoriesCIE", FE = "AcessoriesFE" }

local function currentTeamKey()
	local teamName = player.Team and string.upper(player.Team.Name) or ""
	for key in pairs(TEAM_FOLDER_BY_KEY) do
		if string.find(teamName, key, 1, true) then
			return key
		end
	end
	return nil
end

-- Mesmo critério do ArmarioService: conta só acessórios do catálogo, não os do avatar padrão.
local function isCatalogAccessory(name)
	local common = characterFolder:FindFirstChild("Accessories")
	if common and common:FindFirstChild(name) then return true end
	local teamKey = currentTeamKey()
	local teamFolder = teamKey and characterFolder:FindFirstChild(TEAM_FOLDER_BY_KEY[teamKey])
	if teamFolder and teamFolder:FindFirstChild(name) then return true end
	local topLevel = characterFolder:FindFirstChild(name)
	return topLevel ~= nil and topLevel:IsA("Accessory")
end

local function equippedCount()
	local character = player.Character
	if not character then return 0 end
	local count = 0
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") and isCatalogAccessory(child.Name) then
			count += 1
		end
	end
	return count
end

local searchBox = ensureChild("TextBox", "SearchBox", frame)
searchBox.BackgroundColor3 = C.SurfaceRaised
searchBox.PlaceholderText = "Buscar acessorio"
searchBox.Text = ""
searchBox.ClearTextOnFocus = false
styleText(searchBox, 13, false)
setCorner(searchBox, 8)
setStroke(searchBox, C.Border, 1.2, 0.2)

local selectedLabel = ensureChild("TextLabel", "SelectedLabel", frame)
selectedLabel.BackgroundTransparency = 1
selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
styleText(selectedLabel, 15, true)
selectedLabel.Text = "Selecione um item"

local statusLabel = ensureChild("TextLabel", "StatusLabel", frame)
statusLabel.BackgroundTransparency = 1
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
styleText(statusLabel, 13, false)
statusLabel.TextColor3 = C.TextMuted
statusLabel.Text = "Pronto"

local countLabel = ensureChild("TextLabel", "CountLabel", frame)
countLabel.BackgroundTransparency = 1
countLabel.TextXAlignment = Enum.TextXAlignment.Center
styleText(countLabel, 12, false)
countLabel.TextColor3 = C.TextMuted

ui.BackgroundColor3 = C.SurfaceSunken
ui.ScrollBarThickness = 6
ui.ScrollingDirection = Enum.ScrollingDirection.Y
ui.AutomaticCanvasSize = Enum.AutomaticSize.Y
ui.CanvasSize = UDim2.new(0, 0, 0, 0)
setCorner(ui, 8)
setStroke(ui, C.Border, 1.5, 0)

local uiLayout = ui:FindFirstChildOfClass("UIListLayout") or Instance.new("UIListLayout")
uiLayout.FillDirection = Enum.FillDirection.Vertical
uiLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
uiLayout.SortOrder = Enum.SortOrder.LayoutOrder
uiLayout.Padding = UDim.new(0, 12)
uiLayout.Parent = ui

local function layout()
	local panel = frame.AbsoluteSize
	local w, h = panel.X, panel.Y
	if w <= 0 or h <= 0 then return end
	local margin = 16
	local gap = 16
	local leftW = math.clamp(w * 0.38, 170, 300)
	local rightX = margin + leftW + gap
	local rightW = math.max(w - rightX - margin, 100)
	local top = 48
	local listTop = top + 42
	local buttonH = 44
	local buttonY = h - margin - buttonH
	local halfW = math.max((rightW - 8) / 2, 60)

	searchBox.Position = UDim2.fromOffset(margin, top)
	searchBox.Size = UDim2.fromOffset(leftW, 34)

	ui.Position = UDim2.fromOffset(margin, listTop)
	ui.Size = UDim2.fromOffset(leftW, math.max(h - listTop - margin, 80))

	selectedLabel.Position = UDim2.fromOffset(rightX, top)
	selectedLabel.Size = UDim2.fromOffset(rightW, 28)

	mostruario.Position = UDim2.fromOffset(rightX, top + 36)
	mostruario.Size = UDim2.fromOffset(rightW, math.max(buttonY - (top + 36) - 64, 80))

	statusLabel.Position = UDim2.fromOffset(rightX, buttonY - 52)
	statusLabel.Size = UDim2.fromOffset(rightW, 20)

	countLabel.Position = UDim2.fromOffset(rightX, buttonY - 28)
	countLabel.Size = UDim2.fromOffset(rightW, 20)
	countLabel.TextXAlignment = Enum.TextXAlignment.Left

	btnAdd.AnchorPoint = Vector2.zero
	btnAdd.Position = UDim2.fromOffset(rightX, buttonY)
	btnAdd.Size = UDim2.fromOffset(halfW, buttonH)

	btnEquipa.AnchorPoint = Vector2.zero
	btnEquipa.Position = UDim2.fromOffset(rightX + halfW + 8, buttonY)
	btnEquipa.Size = UDim2.fromOffset(halfW, buttonH)
end

local function resetScroll()
	task.defer(function()
		ui.CanvasPosition = Vector2.zero
		for _, child in ipairs(ui:GetChildren()) do
			local scrolling = child:FindFirstChild("Scrolling")
			if scrolling and scrolling:IsA("ScrollingFrame") then
				scrolling.CanvasPosition = Vector2.zero
			end
		end
	end)
end

frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
frame.Parent:GetPropertyChangedSignal("Enabled"):Connect(function()
	if frame.Parent.Enabled then
		layout()
		resetScroll()
	end
end)
layout()

mostruario.BackgroundColor3 = C.Background
mostruario.LightColor = Color3.fromRGB(255, 255, 255)
mostruario.Ambient = Color3.fromRGB(145, 155, 140)
setCorner(mostruario, 8)
setStroke(mostruario, C.Border, 1.5, 0)

for _, button in ipairs({ btnEquipa, btnAdd, btnFecha }) do
	button.BackgroundColor3 = C.SurfaceRaised
	button.AutoButtonColor = true
	button.TextColor3 = C.Text
	button.TextSize = Theme.Typography.Sizes.Body
	button.Font = Enum.Font.GothamBold
	button.TextWrapped = true
	setCorner(button, 8)
	setStroke(button, C.Border, 1.3, 0)
end
btnEquipa.Text = "EQUIPAR"
btnAdd.Text = "AUTO-EQUIP"
btnFecha.Text = "✕"
btnFecha.TextSize = 18
btnFecha.TextWrapped = false

local viewportCamera = mostruario:FindFirstChildOfClass("Camera") or Instance.new("Camera")
viewportCamera.Name = "ArmarioCamera"
viewportCamera.Parent = mostruario
mostruario.CurrentCamera = viewportCamera

local function setStatus(message, ok)
	statusLabel.Text = message or ""
	statusLabel.TextColor3 = ok == false and C.Danger or C.TextMuted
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
		button.BackgroundColor3 = C.AccentDim
		if stroke then stroke.Color = C.AccentStrong end
	elseif equipped then
		button.BackgroundColor3 = C.AccentDim
		if stroke then stroke.Color = C.Accent end
	elseif auto then
		button.BackgroundColor3 = C.SurfaceRaised
		if stroke then stroke.Color = C.Warning end
	else
		button.BackgroundColor3 = C.SurfaceRaised
		if stroke then stroke.Color = C.Border end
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
	if currentDisplayModel and frame.Parent.Enabled then
		rotation += dt * 0.75
		currentDisplayModel:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, rotation, 0))
	end
end)

local function createItemButton(accessory, parent)
	local button = Instance.new("TextButton")
	button.Name = "BTN_" .. accessory.Name
	button.Size = UDim2.new(1, -10, 0, 44)
	button.BackgroundColor3 = C.SurfaceRaised
	button.BorderSizePixel = 0
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.TextWrapped = true
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.TextColor3 = C.Text
	button.Font = Enum.Font.GothamBold
	button.TextSize = Theme.Typography.Sizes.Body
	button.Parent = parent
	setCorner(button, 7)
	setStroke(button, C.Border, 1, 0.15)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = button

	button:SetAttribute("CustomHover", true)
	button.MouseEnter:Connect(function()
		if selectedButton ~= button then
			TweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = C.AccentDim }):Play()
		end
	end)
	button.MouseLeave:Connect(function()
		updateButtonVisual(button, accessory.Name)
	end)
	button.Activated:Connect(function()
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
	container.BackgroundColor3 = C.Surface
	container.BorderSizePixel = 0
	container.Parent = ui
	setCorner(container, 8)
	setStroke(container, C.Border, 1, 0.15)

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
		applySearch()
		refreshAllButtons()
		resetScroll()
	end)
end

btnEquipa.Activated:Connect(function()
	if not selectedAccessory then
		setStatus("Selecione um item primeiro.", false)
		return
	end
	setStatus("Aplicando item...", true)
	ArmarioEvent:FireServer("Equip", selectedAccessory)
end)

btnAdd.Activated:Connect(function()
	if not selectedAccessory then
		setStatus("Selecione um item primeiro.", false)
		return
	end
	setStatus("Atualizando auto-equip...", true)
	ArmarioEvent:FireServer("Add", selectedAccessory)
end)

btnFecha.Activated:Connect(function()
	frame.Parent.Enabled = false
end)

UINavigation.attach(frame, {
	onClose = function()
		frame.Parent.Enabled = false
	end,
})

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
local function bindAutoEquip()
	if not AutoEquip then return end
	AutoEquip.ChildAdded:Connect(refreshAllButtons)
	AutoEquip.ChildRemoved:Connect(refreshAllButtons)
end
if AutoEquip then
	bindAutoEquip()
else
	task.spawn(function()
		AutoEquip = player:WaitForChild("AutoEquip", 10)
		if AutoEquip then
			bindAutoEquip()
			refreshAllButtons()
		end
	end)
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
