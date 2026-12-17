local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local TWEEN_INFO = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function shouldIgnore(instance)
	return instance:FindFirstAncestor("HDAdminInterface")
		or instance:FindFirstAncestor("TopbarStandard")
		or instance:FindFirstAncestor("Chat")
end

local function applyHover(button)
	-- Apenas TextButtons e ImageButtons
	if shouldIgnore(button) then return end
	if not button:IsA("TextButton") and not button:IsA("ImageButton") then return end
	if button:GetAttribute("CustomHover") then return end
	if button:GetAttribute("HoverHooked") then return end
	if button:GetAttribute("UnifiedHoverHooked") then return end
	if button.BackgroundTransparency >= 1 and not button:IsA("ImageButton") then return end
	
	button:SetAttribute("HoverHooked", true)
	
	-- Remove o escurecimento padrao feio do Roblox
	button.AutoButtonColor = false
	
	-- Cria uma camada de "Luz" por cima
	local overlay = Instance.new("Frame")
	overlay.Name = "HoverOverlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.new(1, 1, 1) -- Branco
	overlay.BackgroundTransparency = 1 -- Totalmente invisivel padrao
	overlay.BorderSizePixel = 0
	overlay.ZIndex = button.ZIndex + 1
	
	-- Copia o arredondamento se existir
	local corner = button:FindFirstChildWhichIsA("UICorner")
	if corner then
		corner:Clone().Parent = overlay
	end
	
	-- Se o botao arredondar dps
	button.ChildAdded:Connect(function(child)
		if child:IsA("UICorner") and not overlay:FindFirstChildWhichIsA("UICorner") then
			child:Clone().Parent = overlay
		end
	end)
	
	overlay.Parent = button
	
	-- Animacoes
	button.MouseEnter:Connect(function()
		if button:GetAttribute("CustomHover") then
			return
		end
		if not UserInputService.MouseEnabled then
			return
		end
		TweenService:Create(overlay, TWEEN_INFO, {BackgroundTransparency = 0.85}):Play()
	end)
	
	button.MouseLeave:Connect(function()
		if button:GetAttribute("CustomHover") then
			return
		end
		TweenService:Create(overlay, TWEEN_INFO, {BackgroundTransparency = 1}):Play()
	end)
	
	button.MouseButton1Down:Connect(function()
		TweenService:Create(overlay, TWEEN_INFO, {BackgroundTransparency = 0.6}):Play()
	end)
	
	button.MouseButton1Up:Connect(function()
		TweenService:Create(overlay, TWEEN_INFO, {BackgroundTransparency = 0.85}):Play()
	end)
end

-- Aplica nos existentes
for _, gui in ipairs(PlayerGui:GetDescendants()) do
	applyHover(gui)
end

-- Aplica nos que forem criados dinamicamente
PlayerGui.DescendantAdded:Connect(function(descendant)
	applyHover(descendant)
end)
