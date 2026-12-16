--[[
	PrivateServerService
	Script — ServerScriptService > PrivateServerService

	Responsabilidades:
	  • Criar estrutura de RemoteEvents/RemoteFunctions ao iniciar
	  • Validar permissões de criação via Team do jogador
	  • Gerar códigos únicos e persistir no MemoryStore
	  • Teleportar jogadores para servidores privados
	  • Validar e resolver códigos na entrada
	  • Enviar webhook ao Discord para treinamentos de patente
	  • Auto-deletar mensagem do webhook após 60 segundos (persistente no teleporte)

	SEGURANCA: toda validação ocorre neste script (server-side).
	O cliente nunca recebe o accessCode diretamente.
--]]

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local TeleportService    = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService        = game:GetService("HttpService")
local RunService         = game:GetService("RunService")
local Teams              = game:GetService("Teams")

-- ─── Configuração ────────────────────────────────────────────────────────────────────────────

local PS_FOLDER_NAME = "PrivateServer"
local EVENTS_FOLDER  = "Events"

local configFolder = ReplicatedStorage:WaitForChild(PS_FOLDER_NAME, 10)
if not configFolder then
	error("[PrivateServerService] Pasta '" .. PS_FOLDER_NAME .. "' nao encontrada em ReplicatedStorage!")
end

local Config = require(configFolder:WaitForChild("Config", 10))
local ServerSecrets = require(game:GetService("ServerScriptService"):WaitForChild("ServerSecrets"))

-- [SEGURANCA] Valida RestrictedTeams por igualdade exata contra os times reais.
-- Lista invalida bloqueia a criacao (fail-closed) em vez de falhar aberta.
local restrictedTeamsValid = true
for _, teamName in ipairs(Config.RestrictedTeams) do
	if not Teams:FindFirstChild(teamName) then
		restrictedTeamsValid = false
		warn("[PrivateServerService] RestrictedTeams contem time inexistente:", teamName)
	end
end
if not restrictedTeamsValid then
	warn("[PrivateServerService] Criacao de servidor privado bloqueada ate corrigir RestrictedTeams (fail-closed).")
end

-- ─── Criacao dos Remotes ───────────────────────────────────────────────────────────────────────
local eventsFolder = configFolder:FindFirstChild(EVENTS_FOLDER)
if not eventsFolder then
	eventsFolder = Instance.new("Folder")
	eventsFolder.Name = EVENTS_FOLDER
	eventsFolder.Parent = configFolder
end

local function getOrCreateRemote(className, name)
	local existing = eventsFolder:FindFirstChild(name)
	if existing then return existing end
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = eventsFolder
	return remote
end

local CreateServerFunc = getOrCreateRemote("RemoteFunction", "CreateServer")
local JoinServerFunc   = getOrCreateRemote("RemoteFunction", "JoinServer")

-- ─── MemoryStore ────────────────────────────────────────────────────────────────────────────────
local isStudio = RunService:IsStudio()
local localCodeStore = {}

local codeStore
if not isStudio then
	local ok, result = pcall(function()
		return MemoryStoreService:GetHashMap(Config.MemoryStoreName)
	end)
	if ok then
		codeStore = result
	else
		warn("[PrivateServerService] MemoryStore indisponivel, usando tabela local.")
	end
end

local warnedMemoryStore = false
local function warnMemoryStore()
	if warnedMemoryStore then return end
	warnedMemoryStore = true
	warn("[PrivateServerService] MemoryStore indisponivel: codigos de servidor privado nao funcionam entre servidores.")
end

local function storeCode(shortCode, accessCode)
	if isStudio then
		localCodeStore[shortCode] = accessCode
		return true
	end
	if not codeStore then
		warnMemoryStore()
		return false
	end
	local ok, err = pcall(function()
		codeStore:SetAsync(shortCode, accessCode, Config.CodeExpiry)
	end)
	if not ok then
		warn("[PrivateServerService] Erro ao salvar codigo no MemoryStore:", err)
	end
	return ok
end

local function retrieveCode(shortCode)
	if isStudio then
		return localCodeStore[shortCode]
	end
	if not codeStore then
		warnMemoryStore()
		return nil
	end
	local ok, result = pcall(function()
		return codeStore:GetAsync(shortCode)
	end)
	if not ok then
		warn("[PrivateServerService] Erro ao buscar codigo no MemoryStore:", result)
		return nil
	end
	return result
end

-- ─── Geracao de codigo ────────────────────────────────────────────────────────────────────────────
local function generateCode()
	local charset = Config.CodeCharset
	local length  = Config.CodeLength
	local code    = {}
	for i = 1, length do
		local idx = math.random(1, #charset)
		code[i] = charset:sub(idx, idx)
	end
	return table.concat(code)
end

local function generateUniqueCode()
	for _ = 1, 20 do
		local code = generateCode()
		if not retrieveCode(code) then
			return code
		end
	end
	return generateCode()
end

-- ─── Verificacao de permissao ──────────────────────────────────────────────────────────────────────
local function canCreateServer(player)
	local team = player.Team
	-- [SEGURANCA] fail-closed: sem time ou time desconhecido nao cria servidor
	if not team then
		return false
	end
	local teamName = team.Name
	if not Teams:FindFirstChild(teamName) then
		return false
	end
	if not restrictedTeamsValid then
		return false
	end
	for _, restricted in ipairs(Config.RestrictedTeams) do
		if teamName == restricted then
			return false
		end
	end
	return true
end

-- ─── Rate limiting ─────────────────────────────────────────────────────────────────────────────────
local lastAction = {}

local function checkCooldown(player)
	local userId = player.UserId
	local last   = lastAction[userId]
	local now    = tick()
	if last and (now - last) < Config.ActionCooldown then
		local remaining = math.ceil(Config.ActionCooldown - (now - last))
		return false, ("Aguarde %d segundo(s) antes de tentar novamente."):format(remaining)
	end
	lastAction[userId] = now
	return true
end

Players.PlayerRemoving:Connect(function(player)
	lastAction[player.UserId] = nil
end)

-- ─── Função de Deletar Webhook com tratativa de erros ──────────────────────────────────────────────
local function queueWebhookDeletion(messageId, delayTime)
	task.delay(delayTime or Config.WebhookDeleteDelay, function()
		local deleteUrl = ServerSecrets.TrainingWebhookUrl .. "/messages/" .. messageId
		local deleteOk, response = pcall(function()
			return HttpService:RequestAsync({ Url = deleteUrl, Method = "DELETE" })
		end)
		if deleteOk and (response.StatusCode == 204 or response.Success) then
			print("[PrivateServerService] Webhook deletado com sucesso. ID:", messageId)
		else
			local errInfo = not deleteOk and tostring(response) or string.format("Status: %d, Body: %s", response.StatusCode, response.Body)
			warn("[PrivateServerService] Falha ao deletar webhook:", errInfo)
		end
	end)
end

-- ─── Webhook de Treinamento ───────────────────────────────────────────────────────────────────────
local function sendTrainingWebhook(player, shortCode, trainingType)
	local typeConfig = Config.TrainingTypes[trainingType]
	if not typeConfig then
		warn("[PrivateServerService] Tipo de treinamento invalido:", trainingType)
		return nil
	end

	local avatarUrl  = string.format(Config.AvatarUrlTemplate, player.UserId)
	local displayCode = shortCode:sub(1, 4) .. " " .. shortCode:sub(5)
	local timestamp  = os.date("!%Y-%m-%dT%H:%M:%SZ")

	local embed = {
		title       = typeConfig.Emoji .. "  Treinamento de " .. typeConfig.Label,
		description = string.format(
			"Um treinamento de patente foi aberto!\n\n" ..
			"**Instrutor:** %s\n" ..
			"**Tipo:** %s\n" ..
			"**Codigo do Servidor:** `%s`\n\n" ..
			"*Digite o codigo na interface de Servidores Privados do jogo para entrar.*",
			player.Name, typeConfig.Label, displayCode
		),
		color     = typeConfig.Color,
		footer    = { text = "Esta mensagem sera deletada em " .. Config.WebhookDeleteDelay .. " segundos" },
		timestamp = timestamp,
	}

	-- Menção do cargo específico fora do embed (para efetuar o ping)
	local contentString = ""
	if typeConfig.RoleId then
		contentString = "<@&" .. typeConfig.RoleId .. ">"
	end

	local payload = HttpService:JSONEncode({
		content    = contentString,
		username   = player.Name,
		avatar_url = avatarUrl,
		embeds     = { embed },
	})

	local sendUrl = ServerSecrets.TrainingWebhookUrl .. "?wait=true"
	local sendOk, response = pcall(function()
		return HttpService:PostAsync(sendUrl, payload, Enum.HttpContentType.ApplicationJson)
	end)

	if not sendOk then
		warn("[PrivateServerService] Falha ao enviar webhook:", response)
		return nil
	end

	local messageData
	local parseOk, parseErr = pcall(function()
		messageData = HttpService:JSONDecode(response)
	end)

	if not parseOk or not messageData or not messageData.id then
		warn("[PrivateServerService] Falha ao parsear resposta do webhook:", parseErr)
		return nil
	end

	local messageId = messageData.id
	local createdTime = os.time()
	print(("[PrivateServerService] Webhook enviado (ID: %s). Deletando em %ds."):format(messageId, Config.WebhookDeleteDelay))

	-- Inicia a deleção local no servidor de origem (caso continue aberto)
	queueWebhookDeletion(messageId, Config.WebhookDeleteDelay)

	return messageId, createdTime
end

-- ─── Handler: Criar Servidor ───────────────────────────────────────────────────────────────────────
CreateServerFunc.OnServerInvoke = function(player, trainingInfo)
	local ok, cooldownErr = checkCooldown(player)
	if not ok then return { success = false, error = cooldownErr } end

	if not canCreateServer(player) then
		return { success = false, error = "Voce nao tem permissao para criar servidores privados." }
	end

	local trainingType = nil
	if trainingInfo ~= nil then
		if type(trainingInfo) ~= "table" or type(trainingInfo.type) ~= "string" then
			return { success = false, error = "Dados de treinamento invalidos." }
		end
		if not Config.TrainingTypes[trainingInfo.type] then
			return { success = false, error = "Tipo de treinamento invalido." }
		end
		trainingType = trainingInfo.type
	end

	local accessCode
	local reserveOk, reserveErr = pcall(function()
		accessCode = select(1, TeleportService:ReserveServer(Config.PlaceId))
	end)

	if not reserveOk or not accessCode then
		warn("[PrivateServerService] ReserveServer falhou:", reserveErr)
		if isStudio then
			accessCode = "STUDIO_FAKE_ACCESS_CODE"
		else
			return { success = false, error = "Falha ao reservar servidor. Tente novamente." }
		end
	end

	local shortCode = generateUniqueCode()

	if not isStudio then
		local saveOk = storeCode(shortCode, accessCode)
		if not saveOk then
			return { success = false, error = "Falha ao registrar o servidor. Tente novamente." }
		end
	else
		storeCode(shortCode, accessCode)
	end

	-- Envia o webhook de forma síncrona para obter o ID e data de criação
	local webhookMessageId, webhookCreatedTime
	if trainingType and not isStudio then
		local sendOk, msgId, tTime = pcall(function()
			return sendTrainingWebhook(player, shortCode, trainingType)
		end)
		if sendOk then
			webhookMessageId = msgId
			webhookCreatedTime = tTime
		end
	elseif trainingType and isStudio then
		print(("[PrivateServerService] Studio: webhook simulado - Treinamento de %s | Codigo: %s"):format(trainingType, shortCode))
	end

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerAccessCode = accessCode
	teleportOptions:SetTeleportData({
		serverCode         = shortCode,
		isCreator          = true,
		trainingType       = trainingType,
		webhookMessageId   = webhookMessageId,
		webhookCreatedTime = webhookCreatedTime,
	})

	if not isStudio then
		local tpOk, tpErr = pcall(function()
			TeleportService:TeleportAsync(Config.PlaceId, { player }, teleportOptions)
		end)
		if not tpOk then
			warn("[PrivateServerService] TeleportAsync falhou:", tpErr)
			return { success = false, error = "Falha ao teleportar. Tente novamente." }
		end
	else
		warn("[PrivateServerService] Studio: teleporte simulado. Codigo:", shortCode, "| Treinamento:", tostring(trainingType))
		return { success = true, code = shortCode, studio = true, trainingType = trainingType }
	end

	return { success = true, code = shortCode }
end

-- ─── Handler: Entrar em Servidor ─────────────────────────────────────────────────────────────────────
JoinServerFunc.OnServerInvoke = function(player, rawCode)
	if type(rawCode) ~= "string" then
		return { success = false, error = "Codigo invalido." }
	end

	local code = rawCode:upper():gsub("%s+", "")
	if #code == 0 then return { success = false, error = "Digite um codigo antes de entrar." } end
	if #code > 20 then return { success = false, error = "Codigo muito longo." } end

	local ok, cooldownErr = checkCooldown(player)
	if not ok then return { success = false, error = cooldownErr } end

	local accessCode = retrieveCode(code)
	if not accessCode then
		return { success = false, error = "Codigo invalido, expirado ou servidor nao encontrado." }
	end

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerAccessCode = accessCode

	if not isStudio then
		local tpOk, tpErr = pcall(function()
			TeleportService:TeleportAsync(Config.PlaceId, { player }, teleportOptions)
		end)
		if not tpOk then
			warn("[PrivateServerService] TeleportAsync (join) falhou:", tpErr)
			return { success = false, error = "Nao foi possivel conectar ao servidor. Ele pode ter expirado." }
		end
	else
		warn("[PrivateServerService] Studio: join simulado para codigo:", code)
		return { success = true, studio = true }
	end

	return { success = true }
end

-- ─── Monitora novos players no servidor (para delegar a exclusão do webhook) ───────────────────────
Players.PlayerAdded:Connect(function(player)
	task.spawn(function()
		local joinData = player:GetJoinData()
		if joinData and joinData.TeleportData then
			local tpData = joinData.TeleportData
			if tpData.webhookMessageId and tpData.webhookCreatedTime then
				local elapsed = os.time() - tpData.webhookCreatedTime
				local remaining = math.max(0, Config.WebhookDeleteDelay - elapsed)
				print("[PrivateServerService] Detectado webhook pendente no player join. Deletando em", remaining, "segundos. ID:", tpData.webhookMessageId)
				queueWebhookDeletion(tpData.webhookMessageId, remaining)
			end
		end
	end)
end)

print("[PrivateServerService] Carregado com sucesso.")