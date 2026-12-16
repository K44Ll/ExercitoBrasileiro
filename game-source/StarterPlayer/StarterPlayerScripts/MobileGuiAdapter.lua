local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local isTouchDevice = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local function ensureScale(parent, scaleName)
	local scale = parent:FindFirstChild(scaleName)
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = scaleName
		scale.Parent = parent
	end
	return scale
end

local function clampScale(baseWidth, baseHeight, minScale)
	local vp = camera.ViewportSize
	return math.clamp(math.min((vp.X - 18) / baseWidth, (vp.Y - 48) / baseHeight), minScale, 1)
end

local function adaptArmario()
	local gui = playerGui:FindFirstChild("Armario-Armario")
	if not gui then return end
	local bg = gui:FindFirstChild("bg")
	if not bg then return end
	-- So escala quando o painel e baseado em offset; posicao/ancoragem sao do UIController.
	local scale = ensureScale(bg, "MobileAdapterScale")
	if (isTouchDevice or camera.ViewportSize.X < 850)
		and bg.Size.X.Scale <= 0.5 and bg.Size.Y.Scale <= 0.5 then
		scale.Scale = clampScale(1153, 495, 0.42)
	else
		scale.Scale = 1
	end
end

local function adaptLoja()
	local gui = playerGui:FindFirstChild("Loja")
	if not gui then return end
	local frame = gui:FindFirstChild("Frame")
	if frame then
		local scale = ensureScale(frame, "MobileAdapterScale")
		if (isTouchDevice or camera.ViewportSize.X < 850)
			and frame.Size.X.Scale <= 0.5 and frame.Size.Y.Scale <= 0.5 then
			scale.Scale = clampScale(850, 560, 0.58)
		else
			scale.Scale = 1
		end
	end
	-- BTN_OPENLOJA e posicionado pelo UIController; nao duplicar aqui.
end

local function adaptRadio()
	local gui = playerGui:FindFirstChild("RadioGUI")
	if not gui then return end
	local panel = gui:FindFirstChild("GUI_RADIO")
	if panel then
		local scale = ensureScale(panel, "MobileAdapterScale")
		if (isTouchDevice or camera.ViewportSize.X < 850)
			and panel.Size.X.Scale <= 0.4 and panel.Size.Y.Scale <= 0.4 then
			scale.Scale = clampScale(520, 430, 0.72)
		else
			scale.Scale = 1
		end
	end
	-- BTN_RADIO e posicionado pelo UIController; nao duplicar aqui.
end

local function adaptAll()
	adaptArmario()
	adaptLoja()
	adaptRadio()
end

playerGui.ChildAdded:Connect(function()
	task.defer(adaptAll)
end)

camera:GetPropertyChangedSignal("ViewportSize"):Connect(adaptAll)
task.defer(adaptAll)
