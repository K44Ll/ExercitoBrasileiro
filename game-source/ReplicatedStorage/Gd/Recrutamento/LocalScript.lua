local tool = script.Parent
local player = game.Players.LocalPlayer
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local chatGate = ReplicatedStorage:WaitForChild("RecrutamentoChatGate")
local falas = require(script:WaitForChild("Falas"))(player.Name)

local guiName = "RecrutamentoGUI"
local screenGui = nil
local scroll = nil
local lastSent = 0
local savedScrollPos = Vector2.new(0, 0)

local function sendChatMessage(lineIndex, msg)
	if type(msg) ~= "string" or msg == "" or #msg > 500 then return false end

	local gateOk, approved = pcall(function()
		return chatGate:InvokeServer(lineIndex, msg)
	end)
	if not gateOk or not approved then return false end

	local tcs = game:GetService("TextChatService")
	if tcs.ChatVersion ~= Enum.ChatVersion.TextChatService then return false end

	local channels = tcs:FindFirstChild("TextChannels")
	local channel = channels and channels:FindFirstChild("RBXGeneral")
	if not channel then return false end
	local ok, err = pcall(function()
		channel:SendAsync(msg)
	end)
	if not ok then
		warn("[Recrutamento] Falha ao enviar mensagem pelo TextChatService:", err)
		return false
	end
	return true
end

local function buildGUI()
	local playerGui = player:WaitForChild("PlayerGui")

	-- Reutiliza GUI se ja existir (nao destroi para preservar o scroll)
	local existing = playerGui:FindFirstChild(guiName)
	if existing then
		screenGui = existing
		local mf = screenGui:FindFirstChildOfClass("Frame")
		if mf then
			scroll = mf:FindFirstChildOfClass("ScrollingFrame")
		end
		return
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = guiName
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local mainFrame = Instance.new("Frame")
	mainFrame.Size = UDim2.new(0, 400, 0, 500)
	mainFrame.Position = UDim2.new(0.5, -200, 0.5, -250)
	mainFrame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	mainFrame.Active = true
	mainFrame.Draggable = true
	mainFrame.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = mainFrame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 40)
	title.BackgroundTransparency = 1
	title.Text = "SCRIPT DE RECRUTAMENTO"
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextSize = 18
	title.Parent = mainFrame

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 30, 0, 30)
	closeBtn.Position = UDim2.new(1, -35, 0, 5)
	closeBtn.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
	closeBtn.Text = "X"
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 14
	closeBtn.Parent = mainFrame
	Instance.new("UICorner").Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		if scroll then
			savedScrollPos = scroll.CanvasPosition
		end
		screenGui.Enabled = false
	end)

	scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -20, 1, -60)
	scroll.Position = UDim2.new(0, 10, 0, 50)
	scroll.BackgroundTransparency = 1
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = mainFrame

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = scroll

	for i, fala in ipairs(falas) do
		local itemFrame = Instance.new("Frame")
		itemFrame.Size = UDim2.new(1, -10, 0, 60)
		itemFrame.LayoutOrder = i
		itemFrame.Parent = scroll

		local itemCorner = Instance.new("UICorner")
		itemCorner.CornerRadius = UDim.new(0, 6)
		itemCorner.Parent = itemFrame

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.TextWrapped = true
		lbl.Parent = itemFrame

		if string.match(fala, "^%s*#") then
			itemFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
			itemFrame.Size = UDim2.new(1, -10, 0, 30)
			lbl.Size = UDim2.new(1, -10, 1, 0)
			lbl.Position = UDim2.new(0, 5, 0, 0)
			local displayName = string.gsub(fala, "^%s*#%s*", "")
			lbl.Text = displayName
			lbl.Font = Enum.Font.GothamBlack
			lbl.TextColor3 = Color3.fromRGB(255, 200, 100)
			lbl.TextSize = 14
			lbl.TextXAlignment = Enum.TextXAlignment.Center
			lbl.TextYAlignment = Enum.TextYAlignment.Center
		else
			itemFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
			lbl.Size = UDim2.new(1, -90, 1, -10)
			lbl.Position = UDim2.new(0, 5, 0, 5)
			lbl.Text = fala
			lbl.Font = Enum.Font.Gotham
			lbl.TextColor3 = Color3.fromRGB(220, 220, 220)
			lbl.TextSize = 12
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextYAlignment = Enum.TextYAlignment.Top

			local btnSend = Instance.new("TextButton")
			btnSend.Size = UDim2.new(0, 75, 0, 30)
			btnSend.Position = UDim2.new(1, -80, 0.5, -15)
			btnSend.BackgroundColor3 = Color3.fromRGB(50, 150, 80)
			btnSend.Text = "Enviar."
			btnSend.Font = Enum.Font.GothamBold
			btnSend.TextColor3 = Color3.fromRGB(255, 255, 255)
			btnSend.TextSize = 14
			btnSend.Parent = itemFrame

			local sendCorner = Instance.new("UICorner")
			sendCorner.CornerRadius = UDim.new(0, 6)
			sendCorner.Parent = btnSend

			btnSend.MouseButton1Click:Connect(function()
				local now = os.time()
				if now - lastSent >= 30 then
					if sendChatMessage(i, fala) then
						lastSent = now
						btnSend.Text = "OK!"
						btnSend.BackgroundColor3 = Color3.fromRGB(100, 150, 100)
					else
						btnSend.Text = "Negado."
						btnSend.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
					end
					task.delay(1, function()
						if btnSend and btnSend.Parent then
							btnSend.Text = "Enviar."
							btnSend.BackgroundColor3 = Color3.fromRGB(50, 150, 80)
						end
					end)
				else
					local left = 30 - (now - lastSent)
					btnSend.Text = left .. "s"
					btnSend.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
					task.delay(1, function()
						if btnSend and btnSend.Parent then
							btnSend.Text = "Enviar."
							btnSend.BackgroundColor3 = Color3.fromRGB(50, 150, 80)
						end
					end)
				end
			end)
		end
	end
end

tool.Equipped:Connect(function()
	buildGUI()
	if screenGui then
		screenGui.Enabled = true
		-- Restaura posicao do scroll salva
		if scroll then
			task.defer(function()
				scroll.CanvasPosition = savedScrollPos
			end)
		end
	end
end)

tool.Unequipped:Connect(function()
	if screenGui then
		-- Salva posicao do scroll antes de esconder
		if scroll then
			savedScrollPos = scroll.CanvasPosition
		end
		screenGui.Enabled = false
	end
end)
