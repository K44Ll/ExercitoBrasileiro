local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Teams = game:GetService("Teams")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local eventos = ReplicatedStorage.Eventos

-- A Joalheria e a Kali ficam em Workspace["LADO DE FORA"]: procurar com timeout
-- (WaitForChild sem timeout em caminho inexistente travava este script para sempre).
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

local joalheria = esperarModelo("Joalheria", 10)
if not joalheria then
	warn("[Heist] Joalheria não encontrada em Workspace nem em Workspace.LADO DE FORA - prompts do assalto não serão criados.")
end

local r_HackStart = eventos:WaitForChild("Heist_HackStart")
local r_HackSubmit = eventos:WaitForChild("Heist_HackSubmit")
local r_BuyJammer = eventos:WaitForChild("Heist_BuyJammer")
local r_BuyFAL = eventos:WaitForChild("Heist_BuyFAL")
local r_SellJewels = eventos:WaitForChild("Heist_SellJewels")
local r_Alarm = eventos:WaitForChild("Heist_Alarm")
local r_HUD = eventos:WaitForChild("Heist_HUD")
local r_Notification = eventos:WaitForChild("Heist_Notification")

local COOLDOWN_TIME = 600
local JAMMER_PRICE = 2000
local FAL_PRICE = 2000
local JAMMER_DELAY = 30

local state = {
	isRobberyActive = false,
	isDoorHacked = false,
	jammerUsed = false,
	robbers = {},
	startTime = 0,
	alarmSound = nil
}

-- [SEGURANCA] desafio do hack fica no servidor: o cliente so envia a tentativa.
local HACK_WORDS = {"JOIA", "DIAMANTE", "ESMERALDA", "RICO", "DINHEIRO", "MILIONARIO"}
local HACK_TIME_LIMIT = 30
local HACK_MAX_ATTEMPTS = 3
local hackChallenge = nil -- { word, player, expires, attempts }

local militaryTeams = {
	"[PE] Polícia do Exército", "[FE] Forças Especiais", "[BAC] Comandos",
	"[CIE] Centro de Inteligência do Exército", "[OF] Oficiais", "[GD] Graduados", "[PR] Praças", "Black Team"
}

local botaoMain, porta1, porta2, porta2Forcefield, sirene
if joalheria then
	botaoMain = joalheria:FindFirstChild("Botão") or joalheria:FindFirstChild("Botao")
	porta1 = joalheria:FindFirstChild("Porta")
	porta2 = joalheria:FindFirstChild("Porta 2")
	porta2Forcefield = joalheria:FindFirstChild("Porta 2 ForceField")
	sirene = joalheria:FindFirstChild("Sirene")
end

-- Nao vamos destruir o prompt manual da Kali. O Client system vai usar o que ja existe ou criar.
if not esperarModelo("Kali", 10) then
	warn("[Heist] Kali não encontrada em Workspace nem em Workspace.LADO DE FORA - o prompt da Kali fica a cargo do cliente.")
end

local function getPromptParent(instance)
	if not instance then return nil end
	if instance:IsA("BasePart") then return instance end
	if instance:IsA("Model") then
		if instance.PrimaryPart then return instance.PrimaryPart end
		return instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return instance
end

local bParent = getPromptParent(botaoMain)
if bParent then
	for _, p in ipairs(bParent:GetChildren()) do if p:IsA("ProximityPrompt") then p:Destroy() end end
	local mainPrompt = Instance.new("ProximityPrompt")
	mainPrompt.Name = "MainPrompt"
	mainPrompt.ActionText = "Iniciar Assalto"
	mainPrompt.HoldDuration = 2
	mainPrompt.RequiresLineOfSight = false
	mainPrompt.MaxActivationDistance = 15
	mainPrompt.Parent = bParent
end

local hackPrompt
local pParent = getPromptParent(porta2)
if pParent then
	for _, p in ipairs(pParent:GetChildren()) do if p:IsA("ProximityPrompt") then p:Destroy() end end
	hackPrompt = Instance.new("ProximityPrompt")
	hackPrompt.ActionText = "Hackear Porta de Aço"
	hackPrompt.HoldDuration = 1
	hackPrompt.RequiresLineOfSight = false
	hackPrompt.MaxActivationDistance = 15
	hackPrompt.Enabled = false
	hackPrompt.Parent = pParent
end

local function modifyParts(instance, func)
	if not instance then return end
	if instance:IsA("BasePart") then func(instance) end
	for _, part in ipairs(instance:GetDescendants()) do
		if part:IsA("BasePart") then func(part) end
	end
end

local function setPortasAco(fechada)
	for _, p in ipairs({porta1, porta2}) do
		modifyParts(p, function(part)
			if fechada then
				part.Material = Enum.Material.DiamondPlate
				part.BrickColor = BrickColor.new("Dark stone grey")
				part.Transparency = 0
				part.CanCollide = true
			else
				part.Material = Enum.Material.Glass
				part.BrickColor = BrickColor.new("Cyan")
				part.Transparency = 0
				part.CanCollide = true
			end
		end)
	end
	if porta2Forcefield then
		if fechada then
			porta2Forcefield.Transparency = 0
			porta2Forcefield.CanCollide = true
		else
			porta2Forcefield.Transparency = 1
			porta2Forcefield.CanCollide = false
		end
	end
end

local function triggerAlarm()
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Team and table.find(militaryTeams, p.Team.Name) then
			r_Alarm:FireClient(p, true)
			r_Notification:FireClient(p, "ALERTA: Joalheria sob ataque!")
		end
	end
	
	if sirene then
		local sParent = getPromptParent(sirene)
		if sParent then
			if not state.alarmSound then
				state.alarmSound = Instance.new("Sound")
				state.alarmSound.SoundId = "rbxassetid://140047654906018"
				state.alarmSound.Looped = true
				state.alarmSound.Volume = 2
				state.alarmSound.RollOffMaxDistance = 200
				state.alarmSound.RollOffMinDistance = 20
				state.alarmSound.Parent = sParent
			end
			state.alarmSound:Play()
		end
	end
end

local function stopRobbery()
	state.isRobberyActive = false
	state.isDoorHacked = false
	state.jammerUsed = false
	state.robbers = {}
	hackChallenge = nil
	
	if bParent and bParent:FindFirstChild("MainPrompt") then bParent.MainPrompt.Enabled = true end
	if hackPrompt then hackPrompt.Enabled = false end
	
	setPortasAco(false)
	r_Alarm:FireAllClients(false)
	r_HUD:FireAllClients("Stop")
	
	if state.alarmSound then
		state.alarmSound:Stop()
	end
	
	for _, stand in ipairs(joalheria and joalheria:GetChildren() or {}) do
		if stand.Name == "JoiasStand" then
			local v = stand:FindFirstChild("Vidro")
			local j = stand:FindFirstChild("Joias")
			if v then v.Transparency = 0.5 v.CanCollide = true end
			if j then
				modifyParts(j, function(part) part.Transparency = 0 end)
			end
			local standPrompt = stand:FindFirstChild("QuebrarPrompt", true)
			if standPrompt then standPrompt.Enabled = false end
		end
	end
end

if bParent and bParent:FindFirstChild("MainPrompt") then
	bParent.MainPrompt.Triggered:Connect(function(player)
		if state.isRobberyActive then return end
		if player.Team and table.find(militaryTeams, player.Team.Name) then
			r_Notification:FireClient(player, "Militares não podem assaltar a joalheria!")
			return
		end
		
		state.isRobberyActive = true
		state.startTime = tick()
		state.robbers[player.UserId] = true
		bParent.MainPrompt.Enabled = false
		
		local char = player.Character
		if char then
			local hum = char:FindFirstChild("Humanoid")
			if hum then
				hum.Died:Connect(function()
					state.robbers[player.UserId] = nil
					local hasRobber = false
					for k, v in pairs(state.robbers) do hasRobber = true break end
					if not hasRobber then stopRobbery() end
				end)
			end
		end
		
		setPortasAco(true)
		if hackPrompt then hackPrompt.Enabled = true end
		
		if state.jammerUsed then
			task.delay(JAMMER_DELAY, triggerAlarm)
		else
			triggerAlarm()
		end
		
		r_HUD:FireClient(player, "Start")
		r_Notification:FireClient(player, "Assalto Iniciado! Suba para o 2º Andar e hackeie a porta!")
		
		task.delay(COOLDOWN_TIME, function()
			if state.isRobberyActive and state.startTime + (COOLDOWN_TIME - 10) <= tick() then
				stopRobbery()
			end
		end)
	end)
end

local function shuffleWord(word)
	local chars = {}
	for i = 1, #word do table.insert(chars, word:sub(i, i)) end
	for i = #chars, 2, -1 do
		local j = math.random(i)
		chars[i], chars[j] = chars[j], chars[i]
	end
	return table.concat(chars)
end

if hackPrompt then
	hackPrompt.Triggered:Connect(function(player)
		if state.isDoorHacked then return end
		if not state.robbers[player.UserId] then state.robbers[player.UserId] = true end
		local word = HACK_WORDS[math.random(1, #HACK_WORDS)]
		hackChallenge = {
			word = word,
			player = player,
			expires = os.time() + HACK_TIME_LIMIT,
			attempts = 0,
		}
		r_HackStart:FireClient(player, shuffleWord(word))
	end)
end

r_HackSubmit.OnServerEvent:Connect(function(player, attempt)
	if not state.isRobberyActive then return end
	if state.isDoorHacked then return end
	if not hackChallenge or hackChallenge.player ~= player then return end

	-- [SEGURANCA] o servidor decide o sucesso; o cliente so envia a tentativa.
	if os.time() > hackChallenge.expires then
		hackChallenge = nil
		r_Notification:FireClient(player, "Tempo esgotado para decodificar.")
		return
	end
	if type(attempt) ~= "string" or #attempt > 32 then return end

	hackChallenge.attempts += 1
	local normalized = string.upper(attempt:gsub("%s+", ""))
	if normalized ~= hackChallenge.word then
		if hackChallenge.attempts >= HACK_MAX_ATTEMPTS then
			hackChallenge = nil
			r_Notification:FireClient(player, "Você errou demais. Reative o painel para tentar de novo.")
		else
			r_Notification:FireClient(player, "Código incorreto. Tente novamente.")
		end
		return
	end

	hackChallenge = nil
	state.isDoorHacked = true
	if hackPrompt then hackPrompt.Enabled = false end
	
	if porta2 then
		modifyParts(porta2, function(part)
			part.Transparency = 1
			part.CanCollide = false
		end)
	end
	if porta2Forcefield then
		porta2Forcefield.Transparency = 1
		porta2Forcefield.CanCollide = false
	end
	
	r_Notification:FireClient(player, "Porta destrancada! Quebre os vidros no térreo.")
	r_HUD:FireClient(player, "Hacked")
	
	for _, stand in ipairs(joalheria and joalheria:GetChildren() or {}) do
		if stand.Name == "JoiasStand" then
			local standPrompt = stand:FindFirstChild("QuebrarPrompt", true)
			if standPrompt then standPrompt.Enabled = true end
		end
	end
end)

for _, stand in ipairs(joalheria and joalheria:GetChildren() or {}) do
	if stand.Name == "JoiasStand" then
		local promptPart = stand:FindFirstChild("promptPart") or stand:FindFirstChild("Vidro")
		if promptPart then
			for _, c in ipairs(promptPart:GetChildren()) do
				if c:IsA("ProximityPrompt") then c:Destroy() end
			end
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "QuebrarPrompt"
			prompt.ActionText = "Quebrar Vidro e Roubar"
			prompt.HoldDuration = 2
			prompt.RequiresLineOfSight = false
			prompt.MaxActivationDistance = 15
			prompt.Enabled = false
			prompt.Parent = promptPart
			
			local vidro = stand:FindFirstChild("Vidro")
			local joias = stand:FindFirstChild("Joias")
			local breakSound = stand:FindFirstChild("breakSound")
			
			prompt.Triggered:Connect(function(player)
				if not state.isDoorHacked then return end
				if player.Team and table.find(militaryTeams, player.Team.Name) then return end
				
				prompt.Enabled = false
				if vidro then vidro.Transparency = 1 vidro.CanCollide = false end
				if joias then
					modifyParts(joias, function(part) part.Transparency = 1 end)
				end
				if breakSound then breakSound:Play() end
				
				local current = player:GetAttribute("Joias") or 0
				player:SetAttribute("Joias", current + 1)
				r_HUD:FireClient(player, "Update", current + 1)
			end)
		end
	end
end

if sirene then
	local sParent = getPromptParent(sirene)
	if sParent then
		for _, p in ipairs(sParent:GetChildren()) do if p:IsA("ProximityPrompt") then p:Destroy() end end
		local jammerPrompt = Instance.new("ProximityPrompt")
		jammerPrompt.ActionText = "Atrasar Alarme (Jammer)"
		jammerPrompt.HoldDuration = 3
		jammerPrompt.RequiresLineOfSight = false
		jammerPrompt.MaxActivationDistance = 15
		jammerPrompt.Parent = sParent
		
		jammerPrompt.Triggered:Connect(function(player)
			if state.jammerUsed or state.isRobberyActive then return end
			local char = player.Character
			local backpack = player:FindFirstChild("Backpack")
			local tool = (char and char:FindFirstChild("Jammer")) or (backpack and backpack:FindFirstChild("Jammer"))
			
			if tool then
				state.jammerUsed = true
				tool:Destroy()
				r_Notification:FireClient(player, "Jammer ativado! O alarme vai atrasar 30s.")
			end
		end)
	end
end

-- [SEGURANCA] As compras/venda da Kali so valem com o jogador perto do NPC e com entrega garantida.
local KALI_MAX_DISTANCE = 35

local function isNearKali(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local kaliModel = esperarModelo("Kali", 0)
	if not kaliModel then return false end
	local kaliRoot = kaliModel:FindFirstChild("HumanoidRootPart") or kaliModel.PrimaryPart or kaliModel:FindFirstChildWhichIsA("BasePart", true)
	if not kaliRoot then return false end
	return (hrp.Position - kaliRoot.Position).Magnitude <= KALI_MAX_DISTANCE
end

r_BuyJammer.OnServerEvent:Connect(function(player)
	if not isNearKali(player) then return end
	local eco = player:FindFirstChild("Economia")
	local money = eco and eco:FindFirstChild("Dinheiro")
	local backpack = player:FindFirstChildOfClass("Backpack")
	local jammer = ServerStorage:FindFirstChild("Jammer")
	if not money or not backpack or not jammer then
		r_Notification:FireClient(player, "Não foi possível comprar o Jammer agora.")
		return
	end
	if money.Value < JAMMER_PRICE then
		r_Notification:FireClient(player, "Dinheiro insuficiente para o Jammer ($2k).")
		return
	end

	-- Debito + entrega atomicos: se a entrega falhar, estorna
	money.Value = money.Value - JAMMER_PRICE
	local ok = pcall(function()
		jammer:Clone().Parent = backpack
	end)
	if not ok then
		money.Value = money.Value + JAMMER_PRICE
		r_Notification:FireClient(player, "Falha ao entregar o Jammer. Valor estornado.")
		return
	end
	r_Notification:FireClient(player, "Jammer Comprado!")
end)

r_BuyFAL.OnServerEvent:Connect(function(player)
	if not isNearKali(player) then return end
	local eco = player:FindFirstChild("Economia")
	local money = eco and eco:FindFirstChild("Dinheiro")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not money or not backpack then
		r_Notification:FireClient(player, "Não foi possível comprar a FAL agora.")
		return
	end

	local weapon = nil
	local armasFolder = ReplicatedStorage:FindFirstChild("Armas") or ReplicatedStorage:FindFirstChild("armas")
	if armasFolder then
		weapon = armasFolder:FindFirstChild("FN FAL") or armasFolder:FindFirstChild("FAL") or armasFolder:FindFirstChild("fn fal") or armasFolder:FindFirstChild("FN Fal")
	end
	if not weapon then weapon = ServerStorage:FindFirstChild("FN FAL") or ReplicatedStorage:FindFirstChild("FN FAL") end

	if not weapon or not weapon:IsA("Tool") then
		r_Notification:FireClient(player, "Erro: Arma FAL não encontrada no formato Tool em ReplicatedStorage.Armas")
		return
	end
	if money.Value < FAL_PRICE then
		r_Notification:FireClient(player, "Dinheiro insuficiente para a FAL ($2k).")
		return
	end

	-- Debito + entrega atomicos: se a entrega falhar, estorna
	money.Value = money.Value - FAL_PRICE
	local ok = pcall(function()
		weapon:Clone().Parent = backpack
	end)
	if not ok then
		money.Value = money.Value + FAL_PRICE
		r_Notification:FireClient(player, "Falha ao entregar a FAL. Valor estornado.")
		return
	end
	r_Notification:FireClient(player, "FN FAL Comprada com sucesso!")
end)

r_SellJewels.OnServerEvent:Connect(function(player)
	if not isNearKali(player) then return end
	local joias = player:GetAttribute("Joias") or 0
	if type(joias) ~= "number" or joias <= 0 then return end

	-- Só zera a posse depois de confirmar que há onde pagar
	local eco = player:FindFirstChild("Economia")
	local money = eco and eco:FindFirstChild("Dinheiro")
	if not money then
		r_Notification:FireClient(player, "Não foi possível vender as joias agora.")
		return
	end

	local totalGanhos = 0
	for i = 1, joias do totalGanhos = totalGanhos + math.random(1000, 3000) end

	player:SetAttribute("Joias", 0)
	r_HUD:FireClient(player, "Update", 0)
	money.Value = money.Value + totalGanhos
	r_Notification:FireClient(player, "Você vendeu joias por $"..totalGanhos)

	state.robbers[player.UserId] = nil
	local hasRobber = false
	for k, v in pairs(state.robbers) do hasRobber = true break end
	if not hasRobber and state.isRobberyActive then
		stopRobbery()
	end
end)
