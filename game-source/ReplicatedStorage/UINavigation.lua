--!nonstrict
--[[
	UINavigation v1 - navegacao unificada (mouse, toque, gamepad, teclado) para menus do EB.

	Fonte de tokens: ReplicatedStorage.UITheme (Colors.Focus, States.Focus, Spacing.TouchTarget).
	Compativel com ReplicatedStorage.UIComponents: reaproveita o FocusRing ja existente nos botoes.

	O que faz:
	  - Marca Selectable/SelectionOrder dos botoes do painel (ordem visual).
	  - Cria anel de foco (UIStroke "FocusRing" com Theme.Colors.Focus) por SelectionGained/SelectionLost.
	  - Agrupa a selecao do painel (GuiService:AddSelectionParent + SelectionGroup).
	  - Define o foco inicial ao abrir e restaura o foco anterior ao fechar.
	  - Fecha o painel com ButtonB (via ContextActionService, sem conflitar com o ACS) e Escape.
	  - Mantem o botao selecionado visivel dentro de ScrollingFrames.

	API:
	  UINavigation.attach(panel, options) -> handle
	    panel   : GuiObject que contem os botoes do menu
	    options : { onClose: function?, initialButton: GuiButton?, autoOpen: boolean?, closeKeys: boolean? }
	    handle  : { open(), close(), refresh(), isOpen(), destroy() }

	  UINavigation.bindSlider(guiObject, options)
	    options : { get: function(): number, set: function(number), step: number?, keys: boolean? }
	    Ajusta o valor com D-pad esquerda/direita, setas do teclado, PageUp/PageDown, Home/End
	    quando o objeto esta selecionado no gamepad.

	  UINavigation.markOverlay(button)
	    Impede que um overlay de clique (fundo de modal) entre na navegacao.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage:WaitForChild("UITheme"))

local UINavigation = {}
UINavigation.Version = "1.0.0"

local BACK_ACTION = "EBNavigationBack"
local BACK_PRIORITY = 3000
local stack = {}
local handles = setmetatable({}, { __mode = "k" })
local sliderBindings = setmetatable({}, { __mode = "k" })
local connectSlider, disconnectSlider
local backBound = false
local nextGroupId = 0

local function isShown(object)
	local current = object
	while current do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		if current:IsA("LayerCollector") then
			return current.Enabled
		end
		current = current.Parent
	end
	return true
end

local function topOpen()
	for i = #stack, 1, -1 do
		local entry = stack[i]
		if entry.handle:isOpen() then
			return entry
		end
	end
	return nil
end

local function ensureBackBound()
	if backBound then
		return
	end
	backBound = true
	ContextActionService:BindActionAtPriority(BACK_ACTION, function(_, state)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local entry = topOpen()
		if not entry or GuiService.MenuIsOpen then
			return Enum.ContextActionResult.Pass
		end
		entry.handle:close()
		return Enum.ContextActionResult.Sink
	end, false, BACK_PRIORITY, Enum.KeyCode.ButtonB)
end

local function unbindBackIfEmpty()
	if backBound and #stack == 0 then
		backBound = false
		ContextActionService:UnbindAction(BACK_ACTION)
	end
end

-- Escape: a engine marca o evento como processado (abre o menu da Roblox), mas o painel deve
-- fechar mesmo assim - com ou sem o menu aberto. Nao usamos ContextActionService porque
-- Escape e uma tecla reservada e nunca chega a um bind de jogo.
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode ~= Enum.KeyCode.Escape then
		return
	end
	local entry = topOpen()
	if entry then
		entry.handle:close()
	end
end)

-- Fallback: se a engine abrir o menu da Roblox antes de entregar o Escape, fecha o painel do topo
GuiService.MenuOpened:Connect(function()
	local entry = topOpen()
	if entry then
		entry.handle:close()
	end
end)

local function ensureRing(button)
	local ring = button:FindFirstChild("FocusRing")
	if ring and ring:IsA("UIStroke") then
		return ring
	end
	ring = Instance.new("UIStroke")
	ring.Name = "FocusRing"
	ring.Color = Theme.Colors.Focus
	ring.Thickness = Theme.States.Focus.StrokeWidth
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Enabled = false
	ring:SetAttribute("UINavigationRing", true)
	ring.Parent = button
	return ring
end

local function scrollIntoView(button)
	local scroll = button:FindFirstAncestorWhichIsA("ScrollingFrame")
	if not scroll then
		return
	end
	local window = scroll.AbsoluteWindowSize
	if window.Y <= 0 then
		return
	end
	local rel = button.AbsolutePosition - scroll.AbsolutePosition + scroll.CanvasPosition
	local pad = Theme.Spacing.S
	local top = rel.Y - pad
	local bottom = rel.Y + button.AbsoluteSize.Y + pad
	local y = scroll.CanvasPosition.Y
	if top < y then
		scroll.CanvasPosition = Vector2.new(scroll.CanvasPosition.X, math.max(0, top))
	elseif bottom > y + window.Y then
		scroll.CanvasPosition = Vector2.new(scroll.CanvasPosition.X, bottom - window.Y)
	end
end

function UINavigation.attach(panel, options)
	assert(typeof(panel) == "Instance" and panel:IsA("GuiObject"), "UINavigation.attach espera um GuiObject")
	options = options or {}
	if handles[panel] then
		return handles[panel]
	end

	nextGroupId += 1
	local groupName = "EBNavGroup" .. nextGroupId
	local handle = {}
	local buttons = {}
	local opened = false
	local previousSelection = nil
	local focused = false
	local entry = { handle = handle }
	local connections = {}
	local buttonConnections = {}
	local touched = {}

	local function refresh()
		buttons = {}
		for _, descendant in ipairs(panel:GetDescendants()) do
			if descendant:IsA("GuiButton") then
				if not descendant:GetAttribute("UINavigationHooked") then
					descendant:SetAttribute("UINavigationHooked", true)
					touched[descendant] = true
					table.insert(buttonConnections, descendant.SelectionGained:Connect(function()
						ensureRing(descendant).Enabled = true
						scrollIntoView(descendant)
					end))
					table.insert(buttonConnections, descendant.SelectionLost:Connect(function()
						local ring = descendant:FindFirstChild("FocusRing")
						if ring and ring:IsA("UIStroke") then
							ring.Enabled = false
						end
					end))
					-- Submenus que aparecem depois (ex.: equipes do InteractionMenu) entram na ordem
					table.insert(buttonConnections, descendant:GetPropertyChangedSignal("Visible"):Connect(function()
						if opened then
							task.defer(refresh)
						end
					end))
				end
				if descendant.Selectable and descendant.Active and isShown(descendant) then
					table.insert(buttons, descendant)
				end
			end
		end
		table.sort(buttons, function(a, b)
			local pa, pb = a.AbsolutePosition, b.AbsolutePosition
			if math.abs(pa.Y - pb.Y) > 6 then
				return pa.Y < pb.Y
			end
			return pa.X < pb.X
		end)
		for index, button in ipairs(buttons) do
			button.SelectionOrder = index
			if not button:FindFirstChild("FocusRing") then
				ensureRing(button)
			end
		end
		panel.SelectionGroup = true
	end

	local function open()
		if opened then
			return
		end
		opened = true
		refresh()
		for guiObject, binding in pairs(sliderBindings) do
			if guiObject:IsDescendantOf(panel) then
				connectSlider(binding)
			end
		end
		previousSelection = GuiService.SelectedObject
		table.insert(stack, entry)
		ensureBackBound()
		pcall(function()
			GuiService:AddSelectionParent(groupName, panel)
		end)
		local target = options.initialButton or buttons[1]
		if target and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = target
			scrollIntoView(target)
			focused = true
		end
	end

	local function close()
		if not opened then
			return
		end
		opened = false
		local index = table.find(stack, entry)
		if index then
			table.remove(stack, index)
		end
		unbindBackIfEmpty()
		for guiObject, binding in pairs(sliderBindings) do
			if guiObject:IsDescendantOf(panel) then
				disconnectSlider(binding)
			end
		end
		pcall(function()
			GuiService:RemoveSelectionGroup(groupName)
		end)
		if options.onClose then
			options.onClose()
		else
			panel.Visible = false
		end
		if focused then
			if previousSelection and previousSelection.Parent and isShown(previousSelection) then
				GuiService.SelectedObject = previousSelection
			else
				GuiService.SelectedObject = nil
			end
			focused = false
		end
		previousSelection = nil
	end

	handle.open = open
	handle.close = close
	handle.refresh = refresh
	handle.isOpen = function()
		return opened
	end
	handle.destroy = function()
		close()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		for _, connection in ipairs(buttonConnections) do
			connection:Disconnect()
		end
		for button in pairs(touched) do
			button:SetAttribute("UINavigationHooked", nil)
			button.SelectionOrder = 0
			local ring = button:FindFirstChild("FocusRing")
			if ring and ring:GetAttribute("UINavigationRing") then
				ring:Destroy()
			end
		end
		for guiObject, binding in pairs(sliderBindings) do
			if guiObject:IsDescendantOf(panel) then
				disconnectSlider(binding)
				sliderBindings[guiObject] = nil
			end
		end
		pcall(function()
			GuiService:RemoveSelectionGroup(groupName)
		end)
		panel.SelectionGroup = false
		handles[panel] = nil
	end
	handles[panel] = handle

	if options.autoOpen ~= false then
		local function sync()
			if isShown(panel) then
				open()
			else
				close()
			end
		end
		table.insert(connections, panel:GetPropertyChangedSignal("Visible"):Connect(sync))
		local screen = panel:FindFirstAncestorWhichIsA("ScreenGui")
		if screen then
			table.insert(connections, screen:GetPropertyChangedSignal("Enabled"):Connect(sync))
		end
		table.insert(connections, panel.DescendantAdded:Connect(function(descendant)
			if opened and descendant:IsA("GuiButton") then
				task.defer(refresh)
			end
		end))
		if isShown(panel) then
			open()
		end
	end
	return handle
end

local KEY_STEP = {
	[Enum.KeyCode.DPadLeft] = -1,
	[Enum.KeyCode.DPadRight] = 1,
	[Enum.KeyCode.Left] = -1,
	[Enum.KeyCode.Right] = 1,
	[Enum.KeyCode.A] = -1,
	[Enum.KeyCode.D] = 1,
	[Enum.KeyCode.PageDown] = -5,
	[Enum.KeyCode.PageUp] = 5,
}

connectSlider = function(binding)
	if binding.connection then
		return
	end
	local guiObject = binding.guiObject
	local options = binding.options
	local step = options.step or 0.05
	local get = options.get or function()
		return 0
	end
	local set = options.set or function() end

	binding.connection = UserInputService.InputBegan:Connect(function(input, processed)
		local isGamepad = string.find(input.UserInputType.Name, "Gamepad") ~= nil
		if (processed and not isGamepad) or GuiService.SelectedObject ~= guiObject then
			return
		end
		local multiplier = KEY_STEP[input.KeyCode]
		if multiplier then
			set(math.clamp((get() or 0) + step * multiplier, 0, 1))
		elseif input.KeyCode == Enum.KeyCode.Home then
			set(0)
		elseif input.KeyCode == Enum.KeyCode.End then
			set(1)
		end
	end)
end

disconnectSlider = function(binding)
	if binding.connection then
		binding.connection:Disconnect()
		binding.connection = nil
	end
end

function UINavigation.bindSlider(guiObject, options)
	assert(typeof(guiObject) == "Instance" and guiObject:IsA("GuiObject"), "UINavigation.bindSlider espera um GuiObject")
	options = options or {}
	-- D-pad pode chegar marcado como processado pela navegacao; aceitamos no gamepad
	pcall(function()
		guiObject.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
		guiObject.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	end)
	local binding = { guiObject = guiObject, options = options }
	sliderBindings[guiObject] = binding
	connectSlider(binding)
	return { disconnect = function()
		disconnectSlider(binding)
		sliderBindings[guiObject] = nil
	end }
end

function UINavigation.markOverlay(button)
	if button and button:IsA("GuiButton") then
		button.Selectable = false
		button.SelectionOrder = 0
	end
	return button
end

return table.freeze(UINavigation)