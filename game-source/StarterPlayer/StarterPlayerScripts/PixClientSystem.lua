local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local Knit
local success, err = pcall(function()
	Knit = require(ReplicatedStorage.Packages.Knit)
end)
if not success then
	warn("Knit nao encontrado no PixClientSystem. Verifique o caminho.")
end

local pixGui = Instance.new("ScreenGui")
pixGui.Name = "PixGUI"
pixGui.ResetOnSpawn = false
pixGui.DisplayOrder = 110
pixGui.Parent = PlayerGui

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 350, 0, 400)
mainFrame.Position = UDim2.new(0.5, -175, 0.5, -200)
mainFrame.BackgroundColor3 = Color3.fromRGB(20, 25, 30)
mainFrame.Visible = false
mainFrame.Parent = pixGui
Instance.new("UICorner", mainFrame)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 60)
title.BackgroundTransparency = 1
title.Text = "🏦 CAIXA ELETRÔNICO (PIX)"
title.TextColor3 = Color3.new(1, 1, 1)
title.Font = Enum.Font.GothamBold
title.TextSize = 22
title.Parent = mainFrame

local nameInput = Instance.new("TextBox")
nameInput.Size = UDim2.new(0.8, 0, 0, 50)
nameInput.Position = UDim2.new(0.1, 0, 0, 80)
nameInput.BackgroundColor3 = Color3.fromRGB(30, 40, 50)
nameInput.TextColor3 = Color3.new(1,1,1)
nameInput.Font = Enum.Font.Gotham
nameInput.TextSize = 18
nameInput.Text = ""
nameInput.PlaceholderText = "Nome do Jogador"
nameInput.Parent = mainFrame
Instance.new("UICorner", nameInput)

local amountInput = Instance.new("TextBox")
amountInput.Size = UDim2.new(0.8, 0, 0, 50)
amountInput.Position = UDim2.new(0.1, 0, 0, 150)
amountInput.BackgroundColor3 = Color3.fromRGB(30, 40, 50)
amountInput.TextColor3 = Color3.new(1,1,1)
amountInput.Font = Enum.Font.Gotham
amountInput.TextSize = 18
amountInput.Text = ""
amountInput.PlaceholderText = "Valor ($)"
amountInput.ClearTextOnFocus = true
amountInput.Parent = mainFrame
Instance.new("UICorner", amountInput)

-- Only allow numbers in amount
amountInput.FocusLost:Connect(function()
	local text = amountInput.Text
	local num = tonumber(text)
	if not num or num ~= num or num == math.huge or num <= 0 then
		amountInput.Text = ""
	else
		amountInput.Text = tostring(math.floor(num))
	end
end)

local sendBtn = Instance.new("TextButton")
sendBtn.Size = UDim2.new(0.8, 0, 0, 50)
sendBtn.Position = UDim2.new(0.1, 0, 0, 230)
sendBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 100)
sendBtn.Text = "ENVIAR PIX"
sendBtn.TextColor3 = Color3.new(1,1,1)
sendBtn.Font = Enum.Font.GothamBold
sendBtn.TextSize = 18
sendBtn.Parent = mainFrame
Instance.new("UICorner", sendBtn)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0.8, 0, 0, 50)
closeBtn.Position = UDim2.new(0.1, 0, 0, 300)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
closeBtn.Text = "SAIR"
closeBtn.TextColor3 = Color3.new(1,1,1)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
closeBtn.Parent = mainFrame
Instance.new("UICorner", closeBtn)

ProximityPromptService.PromptTriggered:Connect(function(prompt, plr)
	if plr == player and prompt.Name == "PixPrompt" then
		mainFrame.Visible = true
		nameInput.Text = ""
		amountInput.Text = ""
	end
end)

closeBtn.MouseButton1Click:Connect(function()
	mainFrame.Visible = false
end)

local isProcessing = false

sendBtn.MouseButton1Click:Connect(function()
	if isProcessing then return end
	if not Knit then
		StarterGui:SetCore("SendNotification", {Title="Erro", Text="Serviço indisponível (Knit)"})
		return
	end
	
	local targetName = nameInput.Text
	local amount = tonumber(amountInput.Text)
	
	if targetName == "" or not amount or amount ~= amount or amount == math.huge or amount <= 0 then
		StarterGui:SetCore("SendNotification", {Title="Erro", Text="Preencha todos os campos corretamente."})
		return
	end
	
	isProcessing = true
	sendBtn.Text = "PROCESSANDO..."
	sendBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 100)
	
	Knit.OnStart():andThen(function()
		local MoneyService = Knit.GetService("MoneyService")
		MoneyService:SendPix(targetName, amount):andThen(function(sucesso, msg)
			if type(sucesso) ~= "boolean" then sucesso = false end
			if type(msg) ~= "string" then msg = "Resposta inválida do servidor." end
			StarterGui:SetCore("SendNotification", {Title = sucesso and "Sucesso" or "Erro", Text = msg})
			if sucesso then
				mainFrame.Visible = false
			end
			isProcessing = false
			sendBtn.Text = "ENVIAR PIX"
			sendBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 100)
		end):catch(function(err)
			StarterGui:SetCore("SendNotification", {Title="Erro", Text="Falha na transação: "..tostring(err)})
			isProcessing = false
			sendBtn.Text = "ENVIAR PIX"
			sendBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 100)
		end)
	end):catch(function()
		isProcessing = false
		sendBtn.Text = "ENVIAR PIX"
		sendBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 100)
	end)
end)
