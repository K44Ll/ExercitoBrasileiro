local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local autoEquipStore = DataStoreService:GetDataStore("AutoEquip_v2")
local ArmarioEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("ArmarioEvent")
local characterFolder = ReplicatedStorage:WaitForChild("Character")

local sessionData = {}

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

local function accessoryKind(accessoryName)
	local lowerName = string.lower(accessoryName)
	if string.find(lowerName, "cap") or string.find(lowerName, "helm") or string.find(lowerName, "boina") or string.find(lowerName, "gorro") or string.find(lowerName, "chapeu") or string.find(lowerName, "bone") then
		return "Head"
	end
	if string.find(lowerName, "colt") or string.find(lowerName, "vest") or string.find(lowerName, "colete") then
		return "Vest"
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

local function readSaved(player)
	if sessionData[player.UserId] then return sessionData[player.UserId] end
	local success, saved = pcall(function()
		return autoEquipStore:GetAsync(tostring(player.UserId))
	end)
	if success and type(saved) == "table" then
		sessionData[player.UserId] = saved
		return saved
	end
	sessionData[player.UserId] = {}
	return {}
end

local function writeSaved(player, saved)
	sessionData[player.UserId] = saved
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

	local newMaxHealth = 100 * multiplier
	humanoid.MaxHealth = newMaxHealth
	humanoid.Health = math.min(humanoid.Health, newMaxHealth)
end

local function countEquippedAccessories(character)
	local count = 0
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory") then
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
	elseif countEquippedAccessories(character) >= MAX_ACCESSORIES then
		return false, "Limite de acessorios atingido.", "LimitReached"
	end

	local clone = accessoryTemplate:Clone()
	attachAccessory(humanoid, character, clone)
	task.defer(applyBuffs, player)
	return true, "Equipado.", "Equipped"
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

	writeSaved(player, saved)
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
			equipAccessory(player, accName)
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

Players.PlayerAdded:Connect(function(player)
	local saved = cleanSavedList(player, readSaved(player))
	syncAutoEquipFolder(player, saved)

	player:GetPropertyChangedSignal("Team"):Connect(function()
		local refreshed = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, refreshed)
	end)

	player.CharacterAdded:Connect(function()
		task.wait(1)
		local refreshed = cleanSavedList(player, readSaved(player))
		syncAutoEquipFolder(player, refreshed)
		for _, accName in ipairs(refreshed) do
			equipAccessory(player, accName)
		end
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	debounce[player] = nil
	local data = sessionData[player.UserId]
	if data then
		pcall(function()
			autoEquipStore:SetAsync(tostring(player.UserId), data)
		end)
		sessionData[player.UserId] = nil
	end
end)

game:BindToClose(function()
	for userId, data in pairs(sessionData) do
		pcall(function()
			autoEquipStore:SetAsync(tostring(userId), data)
		end)
	end
end)