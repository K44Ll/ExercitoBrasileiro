local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local autoEquipStore = DataStoreService:GetDataStore("AutoEquip_v2")
local ArmarioEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("ArmarioEvent")
local characterFolder = ReplicatedStorage:WaitForChild("Character")

local sessionData = {}
local reading = {}
local pendingSaves = {}
local READ_RETRIES = 4
local SAVE_RETRIES = 4

local MAX_ACCESSORIES = 9
local COMMON_FOLDERS = { "Accessories" }
local TEAM_FOLDERS = {
	BAC = "AcessoriesBAC",
	PE = "AcessoriesPE",
	CIE = "AcessoriesCIE",
	FE = "AcessoriesFE",
}

local function isCivil(player)
	return player.Team and player.Team.Name == "[C] Civil"
end

local function normalize(text)
	return string.upper(tostring(text or ""))
end

local function playerTeamKey(player)
	local teamName = player.Team and normalize(player.Team.Name) or ""
	for key in pairs(TEAM_FOLDERS) do
		if string.find(teamName, key, 1, true) then
			return key
		end
	end
	return nil
end

local function findAccessoryInFolder(folderName, accessoryName)
	local folder = characterFolder:FindFirstChild(folderName)
	if not folder then
		return nil
	end
	local accessory = folder:FindFirstChild(accessoryName)
	if accessory and accessory:IsA("Accessory") then
		return accessory
	end
	return nil
end

local function resolveAccessoryForPlayer(player, accessoryName)
	if type(accessoryName) ~= "string" or accessoryName == "" then
		return nil, "InvalidName"
	end

	for _, folderName in ipairs(COMMON_FOLDERS) do
		local accessory = findAccessoryInFolder(folderName, accessoryName)
		if accessory then
			return accessory, folderName
		end
	end

	local teamKey = playerTeamKey(player)
	local teamFolder = teamKey and TEAM_FOLDERS[teamKey]
	if teamFolder then
		local accessory = findAccessoryInFolder(teamFolder, accessoryName)
		if accessory then
			return accessory, teamFolder
		end
	end

	local topLevel = characterFolder:FindFirstChild(accessoryName)
	if topLevel and topLevel:IsA("Accessory") then
		return topLevel, "Character"
	end

	return nil, "NotAllowed"
end

-- Classificacao por TOKENS do nome (evita "CAPA" virar capacete).
-- Heuristica: o catalogo nao expoe um campo de tipo, entao o nome e a unica pista.
local HEAD_TOKENS = { cap = true, capacete = true, helm = true, boina = true, gorro = true, chapeu = true, bone = true }
local HEAD_PREFIXES = { "capacete", "helm", "boina", "gorro", "chapeu", "bone" }
local VEST_TOKENS = { colete = true, vest = true }
local VEST_PREFIXES = { "colete" }

local function startsWithAny(token, prefixes)
	for _, prefix in ipairs(prefixes) do
		if string.sub(token, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function accessoryKind(accessoryName)
	local lowerName = string.lower(tostring(accessoryName))
	for token in string.gmatch(lowerName, "[%a]+") do
		if HEAD_TOKENS[token] or startsWithAny(token, HEAD_PREFIXES) then
			return "Head"
		end
		if VEST_TOKENS[token] or startsWithAny(token, VEST_PREFIXES) then
			return "Vest"
		end
	end
	return "Other"
end

local function isSameExclusiveKind(kind, childName)
	if kind == "Head" then
		return accessoryKind(childName) == "Head"
	elseif kind == "Vest" then
		return accessoryKind(childName) == "Vest"
	end
	return false
end

local function getAutoEquipFolder(player)
	local folder = player:FindFirstChild("AutoEquip")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "AutoEquip"
		folder.Parent = player
	end
	return folder
end

local function backoff(attempt)
	return math.min(2 ^ attempt, 10) + math.random()
end

local function readSaved(player)
	local userId = player.UserId
	local entry = sessionData[userId]
	if entry then return entry.list end
	if reading[userId] then return {} end
	reading[userId] = true
	local success, saved
	for attempt = 1, READ_RETRIES do
		success, saved = pcall(function()
			return autoEquipStore:GetAsync(tostring(userId))
		end)
		if success then break end
		warn("[ArmarioService] Erro ao carregar AutoEquip_v2 de", player.Name, ":", saved)
		if attempt < READ_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	reading[userId] = nil
	if success then
		local list = type(saved) == "table" and saved or {}
		sessionData[userId] = { list = list, loaded = true }
		return list
	end
	-- Falha de leitura: NAO grava por cima. Alteracoes ficam bloqueadas.
	warn("[ArmarioService] Auto-equip nao carregado para", player.Name, "; alteracoes bloqueadas nesta sessao")
	sessionData[userId] = { list = {}, loaded = false }
	return sessionData[userId].list
end

local function writeSaved(player, saved)
	local entry = sessionData[player.UserId]
	if not entry or not entry.loaded then
		return false
	end
	entry.list = saved
	return true
end

local function salvarAutoEquip(userId, list)
	for attempt = 1, SAVE_RETRIES do
		local ok = pcall(function()
			autoEquipStore:SetAsync(tostring(userId), list)
		end)
		if ok then return true end
		if attempt < SAVE_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	return false
end

local function cleanSavedList(player, list)
	local clean = {}
	local seen = {}
	for _, name in ipairs(list) do
		if type(name) == "string" and not seen[name] and #clean < MAX_ACCESSORIES then
			local accessory = resolveAccessoryForPlayer(player, name)
			if accessory then
				seen[name] = true
				table.insert(clean, name)
			end
		end
	end
	return clean
end

local function syncAutoEquipFolder(player, saved)
	local autoFolder = getAutoEquipFolder(player)
	autoFolder:ClearAllChildren()
	for _, name in ipairs(saved) do
		local accessory = resolveAccessoryForPlayer(player, name)
		if accessory then
			local marker = Instance.new("BoolValue")
			marker.Name = name
			marker.Value = true
			marker.Parent = autoFolder
		end
	end
end

local function applyBuffs(player)
	local character = player.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local hasHelmet = false
	local hasVest = false
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") then
			local kind = accessoryKind(child.Name)
			if kind == "Head" then
				hasHelmet = true
			elseif kind == "Vest" then
				hasVest = true
			end
		end
	end

	local multiplier = 1
	if hasHelmet then multiplier += 0.15 end
	if hasVest then multiplier += 0.15 end

	-- Base original do personagem (nao fixa em 100): preserva MaxHealth de outros sistemas.
	local base = humanoid:GetAttribute("ArmarioBaseMaxHealth")
	if type(base) ~= "number" then
		base = humanoid.MaxHealth
		humanoid:SetAttribute("ArmarioBaseMaxHealth", base)
	end
	local newMaxHealth = base * multiplier
	humanoid.MaxHealth = newMaxHealth
	humanoid.Health = math.min(humanoid.Health, newMaxHealth)
end

-- Conta apenas acessorios gerenciados pelo sistema (catalogo), nao o avatar padrao.
local function countEquippedAccessories(player, character)
	local count = 0
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") and resolveAccessoryForPlayer(player, child.Name) then
			count += 1
		end
	end
	return count
end

local function attachAccessory(humanoid, character, clone)
	local success = pcall(function()
		humanoid:AddAccessory(clone)
	end)
	if not success then
		clone.Parent = character
	end
end

local function equipAccessory(player, accessoryName)
	if isCivil(player) then return false, "Civis não podem usar auto-equip.", "NotAllowed" end
	local character = player.Character
	if not character then return false, "Personagem nao carregado." end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return false, "Humanoid nao encontrado." end

	local accessoryTemplate, reason = resolveAccessoryForPlayer(player, accessoryName)
	if not accessoryTemplate then
		return false, reason == "NotAllowed" and "Item indisponivel para seu time." or "Item invalido."
	end

	local existing = character:FindFirstChild(accessoryName)
	if existing and existing:IsA("Accessory") then
		existing:Destroy()
		task.defer(applyBuffs, player)
		return true, "Desequipado.", "Unequipped"
	end

	local kind = accessoryKind(accessoryName)
	if kind == "Head" or kind == "Vest" then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Accessory") and isSameExclusiveKind(kind, child.Name) then
				child:Destroy()
			end
		end
	elseif countEquippedAccessories(player, character) >= MAX_ACCESSORIES then
		return false, "Limite de acessorios atingido.", "LimitReached"
	end

	local clone = accessoryTemplate:Clone()
	attachAccessory(humanoid, character, clone)
	task.defer(applyBuffs, player)
	return true, "Equipado.", "Equipped"
end

-- Auto-equip precisa ser idempotente: equipar de novo um item já presente o DESEQUIPARIA
-- (equipAccessory alterna). PatenteService dispara TriggerAutoEquip várias vezes por spawn.
local function ensureEquipped(player, accessoryName)
	local character = player.Character
	if character and character:FindFirstChild(accessoryName) then
		return
	end
	equipAccessory(player, accessoryName)
end

local function setAutoEquip(player, accessoryName)
	if isCivil(player) then return false, "Civis não podem usar auto-equip.", "NotAllowed" end
	local accessoryTemplate, reason = resolveAccessoryForPlayer(player, accessoryName)
	if not accessoryTemplate then
		return false, reason == "NotAllowed" and "Item indisponivel para seu time." or "Item invalido."
	end

	local saved = cleanSavedList(player, readSaved(player))
	local foundIndex = nil
	for index, name in ipairs(saved) do
		if name == accessoryName then
			foundIndex = index
			break
		end
	end

	local status
	local message
	if foundIndex then
		table.remove(saved, foundIndex)
		status = "AutoRemoved"
		message = "Removido do auto-equip."
	else
		if #saved >= MAX_ACCESSORIES then
			return false, "Limite do auto-equip atingido.", "AutoLimitReached"
		end
		table.insert(saved, accessoryName)
		status = "AutoAdded"
		message = "Adicionado ao auto-equip."
	end

	if not writeSaved(player, saved) then
		return false, "Dados indisponiveis no momento. Tente novamente mais tarde.", "DataUnavailable"
	end
	syncAutoEquipFolder(player, saved)
	return true, message, status
end

local function sendResult(player, action, ok, message, status, itemName)
	ArmarioEvent:FireClient(player, "Result", {
		action = action,
		ok = ok,
		message = message,
		status = status,
		itemName = itemName,
	})
end

local triggerAutoEquip = ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip") or Instance.new("BindableEvent")
triggerAutoEquip.Name = "TriggerAutoEquip"
triggerAutoEquip.Parent = ReplicatedStorage.Eventos

triggerAutoEquip.Event:Connect(function(player)
	if not isCivil(player) then
		local refreshed = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, refreshed)
		for _, accName in ipairs(refreshed) do
			ensureEquipped(player, accName)
		end
	end
end)

local debounce = {}
ArmarioEvent.OnServerEvent:Connect(function(player, action, data)
	if debounce[player] and tick() - debounce[player] < 0.5 then return end
	debounce[player] = tick()

	if action == "Equip" then
		local ok, message, status = equipAccessory(player, data)
		sendResult(player, action, ok, message, status, data)
	elseif action == "Add" then
		local ok, message, status = setAutoEquip(player, data)
		sendResult(player, action, ok, message, status, data)
	elseif action == "Sync" then
		local saved = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, saved)
		sendResult(player, action, true, "Armario sincronizado.", "Synced", nil)
	end
end)

local function onPlayerAdded(player)
	local saved = cleanSavedList(player, readSaved(player))
	syncAutoEquipFolder(player, saved)

	player:GetPropertyChangedSignal("Team"):Connect(function()
		local refreshed = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, refreshed)
	end)

	player.CharacterAdded:Connect(function(character)
		task.wait(1)
		local refreshed = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, refreshed)
		for _, accName in ipairs(refreshed) do
			ensureEquipped(player, accName)
		end

		-- Recalcula o buff quando um acessorio e removido por outro sistema (ex.: PatenteService.LimpaCorpo)
		character.ChildRemoved:Connect(function(child)
			if child:IsA("Accessory") then
				task.defer(applyBuffs, player)
			end
		end)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	debounce[player] = nil
	local entry = sessionData[player.UserId]
	if not entry then return end
	sessionData[player.UserId] = nil
	if not entry.loaded then return end
	if not salvarAutoEquip(player.UserId, entry.list) then
		warn("[ArmarioService] Falha ao salvar AutoEquip_v2 de", player.Name, "; tentando no BindToClose")
		pendingSaves[player.UserId] = entry.list
	end
end)

game:BindToClose(function()
	for userId, entry in pairs(sessionData) do
		if entry.loaded then
			pendingSaves[userId] = entry.list
		end
	end

	local threads = {}
	for userId, list in pairs(pendingSaves) do
		table.insert(threads, task.spawn(function()
			salvarAutoEquip(userId, list)
		end))
	end

	local deadline = os.clock() + 20
	while os.clock() < deadline do
		local alive = false
		for _, thread in ipairs(threads) do
			if coroutine.status(thread) ~= "dead" then
				alive = true
				break
			end
		end
		if not alive then break end
		task.wait(0.1)
	end
end)
