--!nonstrict
--[[
	UIComponents v1 - biblioteca de componentes compartilhados de UI do EB.

	Fonte de tokens: ReplicatedStorage.UITheme (obrigatoria; nunca hardcode estilo).

	Contrato:
	  - Toda factory retorna uma instancia NAO parentada, salvo options.parent.
	  - Botoes usam Activated (mouse, toque, gamepad) - nunca MouseButton1Click.
	  - Hover so existe com mouse; foco de gamepad usa anel de 2 px (AccentStrong).
	  - Alvos interativos respeitam 44x44 px (UITheme.Spacing.TouchTarget).
	  - Texto usa tamanho fixo (UITheme.Typography.Sizes); nunca TextScaled.
	  - Animacoes respeitam GuiService.ReducedMotionEnabled.

	API:
	  UIComponents.Create(className, properties, children)   -> Instance
	  UIComponents.ConfigureScreen(screenGui, options)        -> ScreenGui
	  UIComponents.Button(options)                            -> TextButton
	  UIComponents.Panel(options)                             -> Frame
	  UIComponents.Card(options)                              -> Frame
	  UIComponents.Menu(options)                              -> { Instance, AddItem }
	  UIComponents.Bar(options)                               -> { Instance, SetProgress }
	  UIComponents.Notification(options)                      -> { Instance, Dismiss }
	  UIComponents.Tooltip(options)                           -> { Instance, Show, Hide, AttachTo }
	  UIComponents.Confirm(options)                           -> { Instance, Open, Close, Result }
	  UIComponents.Loading(options)                           -> { Instance, SetText, Destroy }

	Exemplo:
		local UI = require(ReplicatedStorage.UIComponents)
		local botao = UI.Button({
			parent = painel,
			text = "Confirmar",
			variant = "Primary",
			onActivated = function() print("confirmado") end,
		})
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage:WaitForChild("UITheme"))

local UIComponents = {}
UIComponents.Version = "1.0.0"

--==========================================================================
-- Utilitarios internos
--==========================================================================

local function motionTime(base)
	if GuiService.ReducedMotionEnabled then
		return 0
	end
	return base
end

local function tween(instance, duration, goals)
	local t = TweenService:Create(
		instance,
		TweenInfo.new(duration, Theme.Motion.Easing, Theme.Motion.EasingDirection),
		goals
	)
	t:Play()
	return t
end

local function addCorner(instance, radius)
	local corner = instance:FindFirstChildOfClass("UICorner")
	if not corner then
		corner = Instance.new("UICorner")
	end
	local value = radius or Theme.Radius.Control
	if value >= 999 then
		corner.CornerRadius = UDim.new(1, 0)
	else
		corner.CornerRadius = UDim.new(0, value)
	end
	corner.Parent = instance
	return corner
end

local function addStroke(instance, color, thickness, name)
	local stroke = instance:FindFirstChild(name or "ComponentStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Name = name or "ComponentStroke"
	end
	stroke.Color = color or Theme.Colors.Border
	stroke.Thickness = thickness or Theme.Stroke.Thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = instance
	return stroke
end

local function setPadding(instance, top, bottom, left, right)
	local padding = instance:FindFirstChild("ComponentPadding")
	if not padding then
		padding = Instance.new("UIPadding")
		padding.Name = "ComponentPadding"
	end
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingRight = UDim.new(0, right)
	padding.Parent = instance
	return padding
end

--==========================================================================
-- Utilitario publico
--==========================================================================

--[[
	Cria uma instancia generica com propriedades e filhos.
	UIComponents.Create("Frame", { BackgroundTransparency = 1 }, { filho1, filho2 })
]]
function UIComponents.Create(className, properties, children)
	local instance = Instance.new(className)
	for key, value in pairs(properties or {}) do
		instance[key] = value
	end
	for _, child in ipairs(children or {}) do
		child.Parent = instance
	end
	return instance
end

--[[
	Configura um ScreenGui com os defaults do sistema.
	options:
	  layer       "HUD" | "Panel" | "Modal" | "Popup" | "Toast" | "Overlay" (default "Panel")
	  fullBleed   boolean - true para fundos que cobrem a tela toda (ScreenInsets None)
	  resetOnSpawn boolean (default false)
	  displayOrder number - sobrescreve a camada
]]
function UIComponents.ConfigureScreen(screenGui, options)
	options = options or {}
	assert(
		typeof(screenGui) == "Instance" and screenGui:IsA("ScreenGui"),
		"ConfigureScreen espera um ScreenGui"
	)

	local reset = options.resetOnSpawn
	if reset == nil then
		reset = false
	end
	screenGui.ResetOnSpawn = reset
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = options.displayOrder
		or Theme.DisplayOrder[options.layer or "Panel"]
		or Theme.DisplayOrder.Panel
	screenGui.IgnoreGuiInset = options.fullBleed == true
	if options.fullBleed then
		screenGui.ScreenInsets = Enum.ScreenInsets.None
	else
		screenGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	end
	return screenGui
end

--==========================================================================
-- Botao
--==========================================================================

local function variantStyle(variant)
	if variant == "Primary" then
		return Theme.Colors.Accent, Theme.Colors.TextOnAccent, Theme.Colors.AccentStrong
	elseif variant == "Danger" then
		return Theme.Colors.Danger, Theme.Colors.Text, Theme.Colors.Danger:Lerp(Theme.Colors.Text, 0.25)
	elseif variant == "Ghost" then
		return Theme.Colors.Surface, Theme.Colors.Text, Theme.Colors.Border
	end
	return Theme.Colors.SurfaceRaised, Theme.Colors.Text, Theme.Colors.Border
end

--[[
	Cria um botao padronizado.
	options:
	  parent, name, text, icon
	  variant    "Primary" | "Secondary" (default) | "Ghost" | "Danger"
	  size       "Medium" (default) | "Large" | "Icon" | UDim2
	  width      number (usado quando size nao e UDim2)
	  layoutOrder, zIndex, disabled
	  onActivated function(button)
	Retorna: TextButton
]]
function UIComponents.Button(options)
	options = options or {}
	local background, foreground, border = variantStyle(options.variant)

	local height = Theme.Sizes.Button.Height
	if options.size == "Large" then
		height = Theme.Sizes.Button.HeightLarge
	elseif options.size == "Icon" then
		height = Theme.Sizes.Button.Icon
	end

	local buttonSize
	if typeof(options.size) == "UDim2" then
		buttonSize = options.size
	else
		local width = options.width or Theme.Sizes.Button.MinWidth
		if options.size == "Icon" then
			width = Theme.Sizes.Button.Icon
		end
		buttonSize = UDim2.fromOffset(width, height)
	end

	local button = Instance.new("TextButton")
	button.Name = options.name or "Btn"
	button.Text = options.text or ""
	button.Font = Theme.Fonts.Bold
	button.TextSize = Theme.Typography.Sizes.Body
	button.TextColor3 = foreground
	button.TextWrapped = false
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.BackgroundColor3 = background
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Selectable = true
	button.Size = buttonSize
	button.LayoutOrder = options.layoutOrder or 0
	button.ZIndex = options.zIndex or 1

	addCorner(button, Theme.Radius.Control)
	addStroke(button, border)
	setPadding(button, 0, 0, Theme.Spacing.M, Theme.Spacing.M)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(Theme.Spacing.TouchTarget, Theme.Spacing.TouchTarget)
	sizeConstraint.Parent = button

	local scale = Instance.new("UIScale")
	scale.Parent = button

	local focusRing = Instance.new("UIStroke")
	focusRing.Name = "FocusRing"
	focusRing.Color = Theme.Colors.Focus
	focusRing.Thickness = Theme.States.Focus.StrokeWidth
	focusRing.Enabled = false
	focusRing.Parent = button

	button.SelectionGained:Connect(function()
		focusRing.Enabled = true
	end)
	button.SelectionLost:Connect(function()
		focusRing.Enabled = false
	end)

	if options.icon then
		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.Image = options.icon
		icon.ImageColor3 = foreground
		icon.Size = UDim2.fromOffset(Theme.Sizes.Icon.Medium, Theme.Sizes.Icon.Medium)
		icon.Parent = button
		if options.text and options.text ~= "" then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, Theme.Spacing.M, 0.5, 0)
			local padding = button:FindFirstChild("ComponentPadding")
			if padding then
				padding.PaddingLeft = UDim.new(0, Theme.Spacing.M + Theme.Sizes.Icon.Medium + Theme.Spacing.S)
			end
		else
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Position = UDim2.fromScale(0.5, 0.5)
		end
	end

	-- hover: somente mouse
	button.MouseEnter:Connect(function()
		if not UserInputService.MouseEnabled then
			return
		end
		tween(button, motionTime(Theme.Motion.Fast), {
			BackgroundColor3 = background:Lerp(Color3.new(1, 1, 1), Theme.States.Hover.Lighten),
		})
	end)
	button.MouseLeave:Connect(function()
		tween(button, motionTime(Theme.Motion.Fast), { BackgroundColor3 = background })
	end)

	local function press()
		tween(scale, motionTime(Theme.Motion.Fast), { Scale = Theme.States.Pressed.Scale })
	end
	local function release()
		tween(scale, motionTime(Theme.Motion.Fast), { Scale = 1 })
	end

	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			press()
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			release()
		end
	end)

	if options.disabled then
		button.Active = false
		button.Selectable = false
		button.TextTransparency = Theme.States.Disabled.Transparency
		button.BackgroundTransparency = Theme.States.Disabled.Transparency
	else
		button.Activated:Connect(function()
			if options.onActivated then
				local ok, err = pcall(options.onActivated, button)
				if not ok then
					warn("[UIComponents] Button.onActivated falhou: " .. tostring(err))
				end
			end
		end)
	end

	if options.parent then
		button.Parent = options.parent
	end
	return button
end

--==========================================================================
-- Painel e card
--==========================================================================

--[[
	Cria um painel (superficie + borda + padding + constraint).
	options:
	  parent, name, title, background, transparency, borderColor, radius, padding
	  size (UDim2), maxSize (Vector2), anchorPoint, position, zIndex
	  layout "List" | "Grid" | nil
	Retorna: Frame (com "Header" e "Content" quando title e informado)
]]
function UIComponents.Panel(options)
	options = options or {}
	local panel = Instance.new("Frame")
	panel.Name = options.name or "Panel"
	panel.BackgroundColor3 = options.background or Theme.Colors.Surface
	panel.BackgroundTransparency = options.transparency or 0
	panel.BorderSizePixel = 0
	panel.AnchorPoint = options.anchorPoint or Vector2.new(0.5, 0.5)
	panel.Position = options.position or UDim2.fromScale(0.5, 0.5)
	panel.Size = options.size or UDim2.fromScale(0.92, 0.86)
	panel.ZIndex = options.zIndex or 1

	local padding = options.padding or Theme.Spacing.Padding.Panel
	addCorner(panel, options.radius or Theme.Radius.Panel)
	addStroke(panel, options.borderColor or Theme.Colors.Border)
	setPadding(panel, padding, padding, padding, padding)

	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(240, 160)
	constraint.MaxSize = options.maxSize or Vector2.new(Theme.Sizes.Panel.MaxWidth, Theme.Sizes.Panel.MaxHeight)
	constraint.Parent = panel

	if options.title then
		local header = Instance.new("TextLabel")
		header.Name = "Header"
		header.BackgroundTransparency = 1
		header.Size = UDim2.new(1, 0, 0, 32)
		header.Font = Theme.Fonts.Heavy
		header.TextSize = Theme.Typography.Sizes.Subtitle
		header.TextColor3 = Theme.Colors.Text
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.TextTruncate = Enum.TextTruncate.AtEnd
		header.Text = options.title
		header.Parent = panel

		local content = Instance.new("Frame")
		content.Name = "Content"
		content.BackgroundTransparency = 1
		content.Position = UDim2.new(0, 0, 0, 40)
		content.Size = UDim2.new(1, 0, 1, -40)
		content.Parent = panel

		if options.layout == "List" then
			local list = Instance.new("UIListLayout")
			list.Padding = UDim.new(0, Theme.Spacing.S)
			list.Parent = content
		end
	end

	if options.parent then
		panel.Parent = options.parent
	end
	return panel
end

--[[
	Card de conteudo: superficie elevada com titulo e corpo opcionais.
	options: parent, name, title, body, size (UDim2), layoutOrder
	Retorna: Frame com "Title" e "Body" quando informados
]]
function UIComponents.Card(options)
	options = options or {}
	local card = Instance.new("Frame")
	card.Name = options.name or "Card"
	card.BackgroundColor3 = Theme.Colors.SurfaceRaised
	card.BorderSizePixel = 0
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Size = options.size or UDim2.new(1, 0, 0, 0)
	card.LayoutOrder = options.layoutOrder or 0

	addCorner(card, Theme.Radius.Control)
	addStroke(card, Theme.Colors.Border)
	setPadding(card, Theme.Spacing.L, Theme.Spacing.L, Theme.Spacing.L, Theme.Spacing.L)

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, Theme.Spacing.S)
	list.Parent = card

	if options.title then
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0, Theme.Typography.Sizes.BodyStrong + 4)
		title.Font = Theme.Fonts.Bold
		title.TextSize = Theme.Typography.Sizes.BodyStrong
		title.TextColor3 = Theme.Colors.Text
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = options.title
		title.Parent = card
	end

	if options.body then
		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Size = UDim2.new(1, 0, 0, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.Font = Theme.Typography.Family.Body
		body.TextSize = Theme.Typography.Sizes.Body
		body.TextColor3 = Theme.Colors.TextMuted
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextWrapped = true
		body.Text = options.body
		body.Parent = card
	end

	if options.parent then
		card.Parent = options.parent
	end
	return card
end

--==========================================================================
-- Menu, barra
--==========================================================================

--[[
	Lista vertical rolavel de botoes.
	options: parent, name, size (UDim2), zIndex
	Retorna: { Instance = ScrollingFrame, AddItem(text, onActivated, icon) }
]]
function UIComponents.Menu(options)
	options = options or {}
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = options.name or "Menu"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = options.size or UDim2.new(1, 0, 1, 0)
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.Accent
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ZIndex = options.zIndex or 1

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, Theme.Spacing.S)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll

	local padding = Instance.new("UIPadding")
	padding.PaddingRight = UDim.new(0, Theme.Spacing.S)
	padding.Parent = scroll

	if options.parent then
		scroll.Parent = options.parent
	end

	local order = 0
	local function AddItem(text, onActivated, icon)
		order += 1
		return UIComponents.Button({
			parent = scroll,
			name = "Item",
			text = text,
			icon = icon,
			variant = "Ghost",
			size = UDim2.new(1, 0, 0, Theme.Sizes.Button.Height),
			layoutOrder = order,
			onActivated = onActivated,
		})
	end

	return { Instance = scroll, AddItem = AddItem }
end

--[[
	Barra de progresso.
	options: parent, name, size (UDim2), height, color, value (0-1), zIndex
	Retorna: { Instance, Fill, SetProgress(value) }
]]
function UIComponents.Bar(options)
	options = options or {}
	local track = Instance.new("Frame")
	track.Name = options.name or "Bar"
	track.BackgroundColor3 = Theme.Colors.SurfaceSunken
	track.BorderSizePixel = 0
	track.Size = options.size or UDim2.new(1, 0, 0, options.height or 8)
	track.ZIndex = options.zIndex or 1

	addCorner(track, Theme.Radius.Pill)
	addStroke(track, Theme.Colors.Border)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = options.color or Theme.Colors.Accent
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(math.clamp(options.value or 0, 0, 1), 1)
	fill.ZIndex = 2
	fill.Parent = track

	addCorner(fill, Theme.Radius.Pill)

	local function SetProgress(value)
		local clamped = math.clamp(value or 0, 0, 1)
		tween(fill, motionTime(Theme.Motion.Base), { Size = UDim2.fromScale(clamped, 1) })
	end

	if options.parent then
		track.Parent = options.parent
	end
	return { Instance = track, Fill = fill, SetProgress = SetProgress }
end

--==========================================================================
-- Notificacao
--==========================================================================

--[[
	Notificacao (toast) com severidade.
	options:
	  parent, name, title, body
	  severity "Info" (default) | "Success" | "Warning" | "Danger"
	  duration number | false (default 5 s; false = persistente)
	  closable boolean (default true), size (UDim2), zIndex
	Retorna: { Instance = CanvasGroup, Dismiss() }
]]
function UIComponents.Notification(options)
	options = options or {}
	local severity = options.severity or "Info"
	local accent = Theme.Colors[severity] or Theme.Colors.Info

	local toast = Instance.new("CanvasGroup")
	toast.Name = options.name or "Toast"
	toast.BackgroundColor3 = Theme.Colors.SurfaceRaised
	toast.BorderSizePixel = 0
	toast.Size = options.size or UDim2.fromOffset(Theme.Sizes.Toast.Width, Theme.Sizes.Toast.MinHeight)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.ZIndex = options.zIndex or 20

	addCorner(toast, Theme.Radius.Panel)
	local stroke = addStroke(toast, accent, Theme.Stroke.Thickness)

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, Theme.Spacing.M)
	padding.PaddingBottom = UDim.new(0, Theme.Spacing.M)
	padding.PaddingLeft = UDim.new(0, Theme.Spacing.L)
	padding.PaddingRight = UDim.new(0, Theme.Spacing.M)
	padding.Parent = toast

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, Theme.Spacing.XS)
	list.Parent = toast

	local dismissed = false
	local function dismiss()
		if dismissed then
			return
		end
		dismissed = true
		local duration = motionTime(Theme.Motion.Base)
		tween(toast, duration, { GroupTransparency = 1 })
		tween(stroke, duration, { Transparency = 1 })
		task.delay(duration, function()
			toast:Destroy()
		end)
	end

	local iconGlyph = ({ Success = "✓", Warning = "!", Danger = "×", Info = "i" })[severity] or "i"

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 24)

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -28, 1, 0)
	title.Font = Theme.Fonts.Bold
	title.TextSize = Theme.Typography.Sizes.BodyStrong
	title.TextColor3 = Theme.Colors.Text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = iconGlyph .. "  " .. (options.title or severity)
	title.Parent = header

	if options.closable ~= false then
		local close = Instance.new("TextButton")
		close.Name = "Close"
		close.AnchorPoint = Vector2.new(1, 0)
		close.Position = UDim2.fromScale(1, 0)
		close.Size = UDim2.fromOffset(24, 24)
		close.BackgroundTransparency = 1
		close.Text = "×"
		close.Font = Theme.Fonts.Bold
		close.TextSize = Theme.Typography.Sizes.Subtitle
		close.TextColor3 = Theme.Colors.TextMuted
		close.AutoButtonColor = false
		close.Selectable = true
		close.Activated:Connect(dismiss)
		close.Parent = header
	end

	header.Parent = toast

	if options.body then
		local body = Instance.new("TextLabel")
		body.Name = "Body"
		body.BackgroundTransparency = 1
		body.Size = UDim2.new(1, 0, 0, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.Font = Theme.Typography.Family.Body
		body.TextSize = Theme.Typography.Sizes.Body
		body.TextColor3 = Theme.Colors.TextMuted
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextWrapped = true
		body.Text = options.body
		body.Parent = toast
	end

	local duration = options.duration
	if duration == nil then
		duration = 5
	end
	if duration and duration > 0 then
		task.delay(duration, dismiss)
	end

	if options.parent then
		toast.Parent = options.parent
	end
	return { Instance = toast, Dismiss = dismiss }
end

--==========================================================================
-- Tooltip
--==========================================================================

--[[
	Tooltip simples. O parent deve ser um container de tela cheia para o
	posicionamento por AbsolutePosition funcionar.
	options: parent, name, text, zIndex
	Retorna: { Instance, Show(target), Hide(), AttachTo(target) }
]]
function UIComponents.Tooltip(options)
	options = options or {}
	local tooltip = Instance.new("Frame")
	tooltip.Name = options.name or "Tooltip"
	tooltip.BackgroundColor3 = Theme.Colors.SurfaceRaised
	tooltip.BorderSizePixel = 0
	tooltip.Size = UDim2.fromOffset(Theme.Sizes.Tooltip.MaxWidth, 0)
	tooltip.AutomaticSize = Enum.AutomaticSize.Y
	tooltip.Visible = false
	tooltip.ZIndex = options.zIndex or 100

	addCorner(tooltip, Theme.Radius.Small)
	addStroke(tooltip, Theme.Colors.Border)
	setPadding(tooltip, Theme.Spacing.XS, Theme.Spacing.XS, Theme.Spacing.S, Theme.Spacing.S)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Font = Theme.Typography.Family.Body
	label.TextSize = Theme.Typography.Sizes.Caption
	label.TextColor3 = Theme.Colors.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Text = options.text or ""
	label.Parent = tooltip

	if options.parent then
		tooltip.Parent = options.parent
	end

	local function Show(target)
		if not tooltip.Parent then
			return
		end
		if target and target:IsA("GuiObject") and tooltip.Parent:IsA("GuiObject") then
			local parentPos = tooltip.Parent.AbsolutePosition
			local targetPos = target.AbsolutePosition
			local targetSize = target.AbsoluteSize
			tooltip.Position = UDim2.fromOffset(
				targetPos.X - parentPos.X,
				targetPos.Y - parentPos.Y + targetSize.Y + Theme.Spacing.XS
			)
		end
		tooltip.Visible = true
	end

	local function Hide()
		tooltip.Visible = false
	end

	local function AttachTo(target)
		target.MouseEnter:Connect(function()
			if UserInputService.MouseEnabled then
				Show(target)
			end
		end)
		target.MouseLeave:Connect(Hide)
		target.SelectionGained:Connect(function()
			Show(target)
		end)
		target.SelectionLost:Connect(Hide)
	end

	return { Instance = tooltip, Show = Show, Hide = Hide, AttachTo = AttachTo }
end

--==========================================================================
-- Confirmacao
--==========================================================================

--[[
	Modal de confirmacao.
	options:
	  parent (obrigatorio: ScreenGui ou frame de tela cheia)
	  title, message, confirmText, cancelText, destructive
	  onConfirm(), onCancel()
	Retorna: { Instance = TextButton (overlay), Open(), Close(confirmed), Result (BindableEvent) }
]]
function UIComponents.Confirm(options)
	options = options or {}
	local parent = options.parent
	assert(parent, "Confirm precisa de options.parent (ScreenGui ou frame de tela cheia)")

	local overlay = Instance.new("TextButton")
	overlay.Name = "ConfirmOverlay"
	overlay.Text = ""
	overlay.AutoButtonColor = false
	overlay.Active = true
	overlay.BackgroundColor3 = Theme.Colors.Overlay
	overlay.BackgroundTransparency = 1 - Theme.Opacity.Overlay
	overlay.BorderSizePixel = 0
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Visible = false
	overlay.ZIndex = 100
	overlay.Parent = parent
	pcall(function()
		overlay.Modal = true
	end)

	local panel = UIComponents.Panel({
		parent = overlay,
		name = "ConfirmPanel",
		size = UDim2.new(0.9, 0, 0, 240),
		maxSize = Vector2.new(420, 260),
		padding = Theme.Spacing.L,
		zIndex = 101,
	})
	panel.Active = true

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 28)
	title.Font = Theme.Fonts.Heavy
	title.TextSize = Theme.Typography.Sizes.Subtitle
	title.TextColor3 = Theme.Colors.Text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = options.title or "Confirmar"
	title.Parent = panel

	local message = Instance.new("TextLabel")
	message.Name = "Message"
	message.BackgroundTransparency = 1
	message.Position = UDim2.new(0, 0, 0, 36)
	message.Size = UDim2.new(1, 0, 1, -96)
	message.Font = Theme.Typography.Family.Body
	message.TextSize = Theme.Typography.Sizes.Body
	message.TextColor3 = Theme.Colors.TextMuted
	message.TextXAlignment = Enum.TextXAlignment.Left
	message.TextYAlignment = Enum.TextYAlignment.Top
	message.TextWrapped = true
	message.Text = options.message or ""
	message.Parent = panel

	local row = Instance.new("Frame")
	row.Name = "Actions"
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0, 1)
	row.Position = UDim2.new(0, 0, 1, 0)
	row.Size = UDim2.new(1, 0, 0, Theme.Sizes.Button.Height)
	row.Parent = panel

	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.Padding = UDim.new(0, Theme.Spacing.S)
	rowList.Parent = row

	local cancel = UIComponents.Button({
		parent = row,
		name = "Cancel",
		text = options.cancelText or "Cancelar",
		variant = "Secondary",
		size = UDim2.fromOffset(120, Theme.Sizes.Button.Height),
	})
	local confirm = UIComponents.Button({
		parent = row,
		name = "Confirm",
		text = options.confirmText or "Confirmar",
		variant = options.destructive and "Danger" or "Primary",
		size = UDim2.fromOffset(120, Theme.Sizes.Button.Height),
	})

	local result = Instance.new("BindableEvent")
	result.Name = "Result"
	result.Parent = overlay

	local previousSelection = nil
	local inputConnection = nil

	local function Close(confirmed)
		overlay.Visible = false
		if inputConnection then
			inputConnection:Disconnect()
			inputConnection = nil
		end
		GuiService.SelectedObject = previousSelection
		result:Fire(confirmed)
		if confirmed and options.onConfirm then
			options.onConfirm()
		elseif not confirmed and options.onCancel then
			options.onCancel()
		end
	end

	cancel.Activated:Connect(function()
		Close(false)
	end)
	confirm.Activated:Connect(function()
		Close(true)
	end)

	local function Open()
		previousSelection = GuiService.SelectedObject
		overlay.Visible = true
		if options.destructive then
			GuiService.SelectedObject = cancel
		else
			GuiService.SelectedObject = confirm
		end
		inputConnection = UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Escape then
				Close(false)
			end
		end)
	end

	return { Instance = overlay, Open = Open, Close = Close, Result = result, Panel = panel }
end

--==========================================================================
-- Loading
--==========================================================================

--[[
	Indicador de carregamento (spinner + texto).
	options: parent, name, size (UDim2), text
	Retorna: { Instance, SetText(text), Destroy() }
]]
function UIComponents.Loading(options)
	options = options or {}
	local frame = Instance.new("Frame")
	frame.Name = options.name or "Loading"
	frame.BackgroundTransparency = 1
	frame.Size = options.size or UDim2.fromOffset(240, 40)

	local spinner = Instance.new("Frame")
	spinner.Name = "Spinner"
	spinner.BackgroundTransparency = 1
	spinner.AnchorPoint = Vector2.new(0, 0.5)
	spinner.Position = UDim2.new(0, 0, 0.5, 0)
	spinner.Size = UDim2.fromOffset(28, 28)
	spinner.Parent = frame

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.Size = UDim2.fromScale(1, 1)
	ring.Parent = spinner
	addCorner(ring, Theme.Radius.Pill)
	addStroke(ring, Theme.Colors.Border)

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Theme.Colors.AccentStrong
	dot.BorderSizePixel = 0
	dot.Parent = spinner
	addCorner(dot, Theme.Radius.Pill)

	local spinTween = nil
	if not GuiService.ReducedMotionEnabled then
		spinTween = TweenService:Create(
			spinner,
			TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
			{ Rotation = 360 }
		)
		spinTween:Play()
	end

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(36, 0)
	label.Size = UDim2.new(1, -36, 1, 0)
	label.Font = Theme.Typography.Family.BodyMedium
	label.TextSize = Theme.Typography.Sizes.Body
	label.TextColor3 = Theme.Colors.TextMuted
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = options.text or "Carregando..."
	label.Parent = frame

	local function SetText(text)
		label.Text = text
	end

	local function Destroy()
		if spinTween then
			spinTween:Cancel()
		end
		frame:Destroy()
	end

	if options.parent then
		frame.Parent = options.parent
	end
	return { Instance = frame, SetText = SetText, Destroy = Destroy }
end

return UIComponents
