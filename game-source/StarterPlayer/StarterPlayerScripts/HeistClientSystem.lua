local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")
local eventos = ReplicatedStorage:WaitForChild("Eventos")

local alarmSound = Instance.new("Sound")
alarmSound.SoundId = "rbxassetid://140047654906018"
alarmSound.Looped = true
alarmSound.Volume = 1
alarmSound.Parent = Workspace

local tenseMusic = Instance.new("Sound")
tenseMusic.SoundId = "rbxassetid://1840884617"
tenseMusic.Looped = true
tenseMusic.Volume = 0.5
tenseMusic.Parent = Workspace

local hudGui = Instance.new("ScreenGui")
hudGui.Name = "HeistHUD"
hudGui.ResetOnSpawn = false
hudGui.DisplayOrder = 100
hudGui.Parent = PlayerGui

local hudFrame = Instance.new("Frame")
hudFrame.Size = UDim2.new(0, 200, 0, 50)
hudFrame.Position = UDim2.new(1, -220, 1, -70)
hudFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
hudFrame.Visible = false
hudFrame.Parent = hudGui
Instance.new("UICorner", hudFrame)

local hudText = Instance.new("TextLabel")
hudText.Size = UDim2.new(1, 0, 1, 0)
hudText.BackgroundTransparency = 1
hudText.Text = "💎 Joias: 0"
hudText.TextColor3 = Color3.new(1,1,1)
hudText.Font = Enum.Font.GothamBold
hudText.TextSize = 20
hudText.Parent = hudFrame

local hackGui = Instance.new("ScreenGui")
hackGui.Name = "HackMinigameGUI"
hackGui.ResetOnSpawn = false
hackGui.DisplayOrder = 100
hackGui.Parent = PlayerGui

local hackFrame = Instance.new("Frame")
hackFrame.Size = UDim2.new(0, 400, 0, 300)
hackFrame.Position = UDim2.new(0.5, -200, 0.5, -150)
hackFrame.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
hackFrame.Visible = false
hackFrame.Parent = hackGui
Instance.new("UICorner", hackFrame)

local hackTitle = Instance.new("TextLabel")
hackTitle.Size = UDim2.new(1, 0, 0, 50)
hackTitle.BackgroundTransparency = 1
hackTitle.Text = "DECODIFIQUE O ANAGRAMA"
hackTitle.TextColor3 = Color3.fromRGB(0, 255, 100)
hackTitle.Font = Enum.Font.Code
hackTitle.TextSize = 24
hackTitle.Parent = hackFrame

local hackTimer = Instance.new("TextLabel")
hackTimer.Size = UDim2.new(1, 0, 0, 40)
hackTimer.Position = UDim2.new(0, 0, 0, 50)
hackTimer.BackgroundTransparency = 1
hackTimer.Text = "Tempo: 30s"
hackTimer.TextColor3 = Color3.fromRGB(255, 50, 50)
hackTimer.Font = Enum.Font.Code
hackTimer.TextSize = 20
hackTimer.Parent = hackFrame

local hackAnagram = Instance.new("TextLabel")
hackAnagram.Size = UDim2.new(1, 0, 0, 80)
hackAnagram.Position = UDim2.new(0, 0, 0, 90)
hackAnagram.BackgroundTransparency = 1
hackAnagram.Text = "XXXX"
hackAnagram.TextColor3 = Color3.new(1,1,1)
hackAnagram.Font = Enum.Font.Code
hackAnagram.TextSize = 40
hackAnagram.Parent = hackFrame

local hackInput = Instance.new("TextBox")
hackInput.Size = UDim2.new(0.8, 0, 0, 50)
hackInput.Position = UDim2.new(0.1, 0, 0, 180)
hackInput.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
hackInput.TextColor3 = Color3.new(1,1,1)
hackInput.Font = Enum.Font.Code
hackInput.TextSize = 24
hackInput.Text = ""
hackInput.PlaceholderText = "DIGITE AQUI"
hackInput.Parent = hackFrame
Instance.new("UICorner", hackInput)

local hackSubmit = Instance.new("TextButton")
hackSubmit.Size = UDim2.new(0.5, 0, 0, 40)
hackSubmit.Position = UDim2.new(0.25, 0, 0, 240)
hackSubmit.BackgroundColor3 = Color3.fromRGB(0, 150, 50)
hackSubmit.Text = "CONFIRMAR"
hackSubmit.TextColor3 = Color3.new(1,1,1)
hackSubmit.Font = Enum.Font.GothamBold
hackSubmit.TextSize = 18
hackSubmit.Parent = hackFrame
Instance.new("UICorner", hackSubmit)

local kaliGui = Instance.new("ScreenGui")
kaliGui.Name = "LojaKaliGUI"
kaliGui.ResetOnSpawn = false
kaliGui.DisplayOrder = 100
kaliGui.Parent = PlayerGui

local kaliFrame = Instance.new("Frame")
kaliFrame.Size = UDim2.new(0, 300, 0, 300)
kaliFrame.Position = UDim2.new(0.5, -150, 0.5, -150)
kaliFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
kaliFrame.Visible = false
kaliFrame.Parent = kaliGui
Instance.new("UICorner", kaliFrame)

local kaliTitle = Instance.new("TextLabel")
kaliTitle.Size = UDim2.new(1, 0, 0, 50)
kaliTitle.BackgroundTransparency = 1
kaliTitle.Text = "KALI - LOJA"
kaliTitle.TextColor3 = Color3.new(1,1,1)
kaliTitle.Font = Enum.Font.GothamBold
kaliTitle.TextSize = 22
kaliTitle.Parent = kaliFrame

local kaliSell = Instance.new("TextButton")
kaliSell.Size = UDim2.new(0.8, 0, 0, 50)
kaliSell.Position = UDim2.new(0.1, 0, 0, 60)
kaliSell.BackgroundColor3 = Color3.fromRGB(0, 180, 50)
kaliSell.Text = "VENDER JOIAS"
kaliSell.TextColor3 = Color3.new(1,1,1)
kaliSell.Font = Enum.Font.GothamBold
kaliSell.TextSize = 18
kaliSell.Parent = kaliFrame
Instance.new("UICorner", kaliSell)

local kaliBuy = Instance.new("TextButton")
kaliBuy.Size = UDim2.new(0.8, 0, 0, 50)
kaliBuy.Position = UDim2.new(0.1, 0, 0, 120)
kaliBuy.BackgroundColor3 = Color3.fromRGB(0, 100, 255)
kaliBuy.Text = "COMPRAR JAMMER ($2K)"
kaliBuy.TextColor3 = Color3.new(1,1,1)
kaliBuy.Font = Enum.Font.GothamBold
kaliBuy.TextSize = 16
kaliBuy.Parent = kaliFrame
Instance.new("UICorner", kaliBuy)

local kaliFAL = Instance.new("TextButton")
kaliFAL.Size = UDim2.new(0.8, 0, 0, 50)
kaliFAL.Position = UDim2.new(0.1, 0, 0, 180)
kaliFAL.BackgroundColor3 = Color3.fromRGB(150, 100, 0)
kaliFAL.Text = "COMPRAR FN FAL ($2K)"
kaliFAL.TextColor3 = Color3.new(1,1,1)
kaliFAL.Font = Enum.Font.GothamBold
kaliFAL.TextSize = 16
kaliFAL.Parent = kaliFrame
Instance.new("UICorner", kaliFAL)

local kaliClose = Instance.new("TextButton")
kaliClose.Size = UDim2.new(0.8, 0, 0, 40)
kaliClose.Position = UDim2.new(0.1, 0, 0, 240)
kaliClose.BackgroundColor3 = Color3.fromRGB(150, 50, 50)
kaliClose.Text = "FECHAR"
kaliClose.TextColor3 = Color3.new(1,1,1)
kaliClose.Font = Enum.Font.GothamBold
kaliClose.TextSize = 18
kaliClose.Parent = kaliFrame
Instance.new("UICorner", kaliClose)

local palavras = {"JOIA", "DIAMANTE", "ESMERALDA", "RICO", "DINHEIRO", "MILIONARIO"}
local currentWord = ""
local hackActive = false
local timeLimit = 30

local function shuffle(str)
	local chars = {}
	for i = 1, #str do table.insert(chars, str:sub(i,i)) end
	for i = #chars, 2, -1 do
		local j = math.random(i)
		chars[i], chars[j] = chars[j], chars[i]
	end
	return table.concat(chars)
end

eventos:WaitForChild("Heist_HackStart").OnClientEvent:Connect(function(anagram)
	hackActive = true
	hackFrame.Visible = true
	-- [SEGURANCA] a palavra fica no servidor; o cliente so mostra o anagrama recebido.
	hackAnagram.Text = anagram or "????"
	hackInput.Text = ""
	
	task.spawn(function()
		local t = timeLimit
		while hackActive and t > 0 do
			hackTimer.Text = "Tempo: " .. t .. "s"
			task.wait(1)
			t = t - 1
		end
		if hackActive then
			hackActive = false
			hackFrame.Visible = false
			eventos:WaitForChild("Heist_HackSubmit"):FireServer("")
			StarterGui:SetCore("SendNotification", {Title="Falha", Text="O tempo esgotou!"})
		end
	end)
end)

hackSubmit.MouseButton1Click:Connect(function()
	if not hackActive then return end
	-- [SEGURANCA] envia a tentativa; quem decide o sucesso e o servidor.
	eventos:WaitForChild("Heist_HackSubmit"):FireServer(string.upper(hackInput.Text))
	hackInput.Text = ""
	hackInput.PlaceholderText = "VERIFICANDO..."
end)

eventos:WaitForChild("Heist_HUD").OnClientEvent:Connect(function(action, val)
	if action == "Start" then
		hudFrame.Visible = true
		hudText.Text = "💎 Joias: 0"
		tenseMusic:Play()
	elseif action == "Stop" then
		hudFrame.Visible = false
		tenseMusic:Stop()
	elseif action == "Update" then
		hudText.Text = "💎 Joias: " .. tostring(val)
	elseif action == "Hacked" then
		hackActive = false
		hackFrame.Visible = false
		StarterGui:SetCore("SendNotification", {Title="Sucesso", Text="Porta Hackeada!"})
	end
end)

eventos:WaitForChild("Heist_Alarm").OnClientEvent:Connect(function(status)
	if status then
		alarmSound:Play()
	else
		alarmSound:Stop()
	end
end)

eventos:WaitForChild("Heist_Notification").OnClientEvent:Connect(function(msg)
	StarterGui:SetCore("SendNotification", {
		Title = "🚨 ALERTA",
		Text = msg,
		Duration = 10,
	})
end)

kaliSell.MouseButton1Click:Connect(function()
	eventos:WaitForChild("Heist_SellJewels"):FireServer()
end)

kaliBuy.MouseButton1Click:Connect(function()
	eventos:WaitForChild("Heist_BuyJammer"):FireServer()
end)

kaliFAL.MouseButton1Click:Connect(function()
	eventos:WaitForChild("Heist_BuyFAL"):FireServer()
end)

kaliClose.MouseButton1Click:Connect(function()
	kaliFrame.Visible = false
end)

-- A Kali fica em Workspace["LADO DE FORA"]: procurar com timeout para não travar o cliente.
local function esperarModelo(nome, timeout)
	local function procurar()
		local direto = Workspace:FindFirstChild(nome)
		if direto then return direto end
		local lado = Workspace:FindFirstChild("LADO DE FORA")
		if lado then
			local dentro = lado:FindFirstChild(nome)
			if dentro then return dentro end
		end
		return nil
	end
	local modelo = procurar()
	local esperado = 0
	while not modelo and esperado < (timeout or 10) do
		task.wait(0.5)
		esperado += 0.5
		modelo = procurar()
	end
	return modelo
end

local kaliModel = esperarModelo("Kali", 10)
if not kaliModel then
	warn("[HeistClient] Kali não encontrada em Workspace nem em Workspace.LADO DE FORA - a loja da Kali ficará inativa; o resto do heist continua.")
end
local ProximityPromptService = game:GetService("ProximityPromptService")

ProximityPromptService.PromptTriggered:Connect(function(prompt, plr)
	if plr == player and kaliModel and prompt:IsDescendantOf(kaliModel) then
		kaliFrame.Visible = true
	end
end)

task.spawn(function()
	if not kaliModel then return end
	task.wait(2)
	local foundPrompt = false
	for _, p in ipairs(kaliModel:GetDescendants()) do
		if p:IsA("ProximityPrompt") then
			p.ActionText = "Falar com Kali"
			p.RequiresLineOfSight = false
			p.MaxActivationDistance = 30
			p.Enabled = true
			foundPrompt = true
		end
	end
	
	if not foundPrompt then
		local root = kaliModel:FindFirstChild("Torso") 
			or kaliModel:FindFirstChild("UpperTorso", true) 
			or kaliModel:FindFirstChild("HumanoidRootPart", true) 
			or kaliModel:FindFirstChildWhichIsA("BasePart", true)
			
		if root then
			local kPrompt = Instance.new("ProximityPrompt")
			kPrompt.ActionText = "Falar com Kali"
			kPrompt.RequiresLineOfSight = false
			kPrompt.MaxActivationDistance = 30
			kPrompt.Parent = root
		end
	end
end)
