local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local UINavigation = require(ReplicatedStorage:WaitForChild("UINavigation"))

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent
local scrollList = gui:WaitForChild("ListFrame")
local templateBtn = scrollList:WaitForChild("TemplateButton")
local btnFechar = gui:WaitForChild("BtnFechar")

local eventos = ReplicatedStorage:WaitForChild("Eventos")
local viagemEvent = eventos:WaitForChild("ViagemRapidaEvent")
local pastaViagem = Workspace:WaitForChild("Viagem Rapida")

local debounce = false
local locaisAtuais = {}

local lastDamageTime = 0
local COMBAT_TIMEOUT = 15

local defaultColor = Color3.fromRGB(29, 40, 33)
local hoverColor = Color3.fromRGB(45, 105, 60)
local clickColor = Color3.fromRGB(21, 29, 24)

-- Tabela fixa para evitar problemas com o StreamingEnabled (parts sumindo por distancia)
local DESTINOS = {
	{Name = "PORTÃO", Exclusive = ""},
	{Name = "BASE-EB", Exclusive = ""},
	{Name = "ZONA-RECRUTAMENTO", Exclusive = ""},
	{Name = "ZONA-TREINO", Exclusive = ""},
	{Name = "PERCURSOS", Exclusive = ""},
	{Name = "PE_BASE", Exclusive = "[PE] Polícia do Exército"},
	{Name = "CIE_BASE", Exclusive = "[CIE] Centro de Inteligência do Exército"},
	{Name = "FE_BASE", Exclusive = "[FE] Forças Especiais"},
	{Name = "BAC_BASE", Exclusive = "[BAC] Comandos"}
}

player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then
		local lastHealth = hum.Health
		hum.HealthChanged:Connect(function(health)
			if health < lastHealth then
				lastDamageTime = tick()
			end
			lastHealth = health
		end)
	end
end)

if player.Character then
	local hum = player.Character:FindFirstChild("Humanoid")
	if hum then
		local lastHealth = hum.Health
		hum.HealthChanged:Connect(function(health)
			if health < lastHealth then
				lastDamageTime = tick()
			end
			lastHealth = health
		end)
	end
end

local function ApplyHover(btn)
	btn:SetAttribute("CustomHover", true)
	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = hoverColor}):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.2), {BackgroundColor3 = defaultColor}):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), {BackgroundColor3 = clickColor}):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), {BackgroundColor3 = hoverColor}):Play()
	end)
end

local function OpenGUI(origemPartName)
	if gui.Visible then return end

	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local small = UserInputService.TouchEnabled or viewport.X < 900 or viewport.Y < 500
	local startSize = small and UDim2.fromScale(0.84, 0.74) or UDim2.fromOffset(380, 280)
	local targetSize = small and UDim2.fromScale(0.92, 0.82) or UDim2.fromOffset(400, 300)

	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Position = UDim2.fromScale(0.5, 0.5)
	gui.Size = startSize
	gui.Visible = true
	TweenService:Create(gui, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = targetSize,
		Position = UDim2.fromScale(0.5, 0.5),
	}):Play()
	
	for _, child in ipairs(scrollList:GetChildren()) do
		if child:IsA("TextButton") and child ~= templateBtn then
			child:Destroy()
		end
	end
	
	for _, destino in ipairs(DESTINOS) do
		if destino.Name ~= origemPartName then
			
			-- Checking Exclusivity
			local authorized = true
			if destino.Exclusive ~= "" then
				if not player.Team or player.Team.Name ~= destino.Exclusive then
					authorized = false
				end
			end
			
			if authorized then
				local btn = templateBtn:Clone()
				btn.Name = destino.Name
				btn.Text = destino.Name
				btn.BackgroundColor3 = defaultColor
				btn.Visible = true
				btn.Parent = scrollList
				
				ApplyHover(btn)
				
				btn.Activated:Connect(function()
					gui.Visible = false
					
					local fadeFrame = Instance.new("Frame")
					fadeFrame.Size = UDim2.new(1, 0, 1, 0)
					fadeFrame.BackgroundColor3 = Color3.new(0, 0, 0)
					fadeFrame.BackgroundTransparency = 1
					fadeFrame.ZIndex = 999
					
					local fadeGui = Instance.new("ScreenGui")
					fadeGui.Name = "ViagemTransition"
					fadeGui.IgnoreGuiInset = true
					fadeGui.DisplayOrder = 999
					fadeFrame.Parent = fadeGui
					fadeGui.Parent = PlayerGui
					
					TweenService:Create(fadeFrame, TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {BackgroundTransparency = 0}):Play()
					task.wait(0.4)
					
					local startPos = player.Character
						and player.Character:FindFirstChild("HumanoidRootPart")
						and player.Character.HumanoidRootPart.Position
					viagemEvent:FireServer(destino.Name)

					-- Aguarda o teleport concluir (posicao mudar) com timeout de 3s
					local deadline = tick() + 3
					while tick() < deadline do
						local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
						if hrp and startPos and (hrp.Position - startPos).Magnitude > 5 then break end
						task.wait(0.1)
					end
					
					task.wait(0.5)
					
					TweenService:Create(fadeFrame, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {BackgroundTransparency = 1}):Play()
					task.wait(0.6)
					fadeGui:Destroy()
				end)
			end
		end
	end
end

local function SetupToucho(part)
	if locaisAtuais[part] then return end
	locaisAtuais[part] = true
	
	part.Touched:Connect(function(hit)
		if debounce then return end
		local character = player.Character
		if character and hit:IsDescendantOf(character) then
			if player.Team and player.Team.Name == "[C] Civil" then return end
			
			local excl = part:FindFirstChild("ExclusiveTeam")
			if excl and excl.Value ~= "" then
				if not player.Team or player.Team.Name ~= excl.Value then
					return
				end
			end
			
			local humanoid = character:FindFirstChild("Humanoid")
			if humanoid and humanoid.Health > 0 then
				if (tick() - lastDamageTime) < COMBAT_TIMEOUT then
					debounce = true
					StarterGui:SetCore("SendNotification", {
						Title = "EM COMBATE!",
						Text = "Você não pode usar a viagem rápida enquanto estiver em combate.",
						Duration = 3,
					})
					task.wait(3)
					debounce = false
					return
				end

				debounce = true
				OpenGUI(part.Name)
				task.wait(2)
				debounce = false
			end
		end
	end)
end

-- Como o jogo usa StreamingEnabled, parts distantes não existirão no cliente no momento em que o script roda.
-- Usamos o ChildAdded na pasta, mas também procuramos pelas parts da tabela DESTINOS.
local function TrySetupParts()
	for _, part in ipairs(pastaViagem:GetChildren()) do
		if part:IsA("BasePart") then
			SetupToucho(part)
		end
	end
end

TrySetupParts()
pastaViagem.ChildAdded:Connect(function(child)
	if child:IsA("BasePart") then
		SetupToucho(child)
	end
end)

btnFechar:SetAttribute("CustomHover", true)
btnFechar.MouseEnter:Connect(function()
	TweenService:Create(btnFechar, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(255, 80, 80)}):Play()
end)
btnFechar.MouseLeave:Connect(function()
	TweenService:Create(btnFechar, TweenInfo.new(0.2), {BackgroundColor3 = Color3.fromRGB(200, 50, 50)}):Play()
end)

btnFechar.Activated:Connect(function()
	gui.Visible = false
end)

UINavigation.attach(gui, {
	onClose = function()
		gui.Visible = false
	end,
})
