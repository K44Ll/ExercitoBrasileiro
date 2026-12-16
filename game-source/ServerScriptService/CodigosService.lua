-- CodigosService (ServerScriptService)
-- Ouve o RemoteEvent "ResgataCode" e valida/recompensa o jogador
-- Codigos sao persistidos por conta via DataStore (1 uso por conta)

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local DS      = game:GetService("DataStoreService")
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local CODE_COOLDOWN = 30
local MAX_CODE_LENGTH = 32

local CodigosModule = require(RS:WaitForChild("CodigosModule"))

-- DataStore exclusivo para codigos resgatados
local codesStore = DS:GetDataStore("CodigosUsados_v1")

-- Cache em memoria: evita multiplas leituras ao DS na mesma sessao
-- cache[userId] = { CODIGO1 = true, CODIGO2 = true, ... }
-- So existe depois de uma leitura bem-sucedida: nunca gravamos cache vazio por falha.
local cache = {}
local carregados = {}
local carregando = {}
local gravando = {}

local LOAD_RETRIES = 4
local SAVE_RETRIES = 4

local function backoff(attempt)
	return math.min(2 ^ attempt, 10) + math.random()
end

local function carregarCodigos(player)
	local uid = tostring(player.UserId)
	if carregados[uid] or carregando[uid] then return carregados[uid] end
	carregando[uid] = true
	for attempt = 1, LOAD_RETRIES do
		local ok, data = pcall(function()
			return codesStore:GetAsync(uid)
		end)
		if ok then
			cache[uid] = type(data) == "table" and data or {}
			carregados[uid] = true
			carregando[uid] = nil
			if player.Parent ~= Players then
				cache[uid] = nil
				carregados[uid] = nil
			end
			return true
		end
		warn("[CodigosService] Erro ao carregar codigos de", player.Name, ":", data)
		if attempt < LOAD_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	carregando[uid] = nil
	return false
end

-- Persiste a marcacao com UpdateAsync de forma idempotente:
-- se o codigo ja estiver marcado (outra sessao), nao premia de novo.
-- Retorna "ok", "jaUsado" ou "falha".
local function marcarCodigo(uid, codigo)
	gravando[uid] = (gravando[uid] or 0) + 1
	local resultado = "falha"
	for attempt = 1, SAVE_RETRIES do
		local ok, ret = pcall(function()
			return codesStore:UpdateAsync(uid, function(old)
				old = type(old) == "table" and old or {}
				if old[codigo] then
					return nil -- ja marcado: cancela a escrita
				end
				old[codigo] = true
				return old
			end)
		end)
		if ok then
			resultado = ret ~= nil and "ok" or "jaUsado"
			break
		end
		if attempt < SAVE_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	gravando[uid] -= 1
	if gravando[uid] <= 0 then gravando[uid] = nil end
	return resultado
end

-- Desfaz a marcacao se a recompensa falhar (best-effort).
local function desmarcarCodigo(uid, codigo)
	pcall(function()
		codesStore:UpdateAsync(uid, function(old)
			if type(old) ~= "table" then return nil end
			old[codigo] = nil
			return old
		end)
	end)
end

-- Cria pasta de eventos se nao existir
local Eventos = RS:FindFirstChild("Eventos") or Instance.new("Folder", RS)
Eventos.Name = "Eventos"

local resgataEvent = Eventos:FindFirstChild("ResgataCode")
if not resgataEvent then
	resgataEvent = Instance.new("RemoteEvent")
	resgataEvent.Name = "ResgataCode"
	resgataEvent.Parent = Eventos
end

local codeResult = Eventos:FindFirstChild("CodeResult")
if not codeResult then
	codeResult = Instance.new("RemoteEvent")
	codeResult.Name = "CodeResult"
	codeResult.Parent = Eventos
end

-- ===================================================
-- Carrega os codigos ja usados do DataStore ao entrar
-- ===================================================
Players.PlayerAdded:Connect(function(player)
	task.spawn(carregarCodigos, player)
end)

-- ===================================================
-- Salva e limpa ao sair
-- ===================================================
Players.PlayerRemoving:Connect(function(player)
	local uid = tostring(player.UserId)
	cache[uid] = nil
	carregados[uid] = nil
	carregando[uid] = nil
end)

-- Espera marcacoes em andamento ao fechar (cada resgate ja persiste na hora)
game:BindToClose(function()
	local deadline = os.clock() + 10
	while os.clock() < deadline do
		local busy = false
		for _ in pairs(gravando) do
			busy = true
			break
		end
		if not busy then break end
		task.wait(0.1)
	end
end)

-- ===================================================
-- Resgate de codigo
-- ===================================================
resgataEvent.OnServerEvent:Connect(function(player, codigo)
	if type(codigo) ~= "string" then return end
	codigo = string.upper(string.gsub(codigo, "%s+", ""))
	if #codigo > MAX_CODE_LENGTH then return end

	local validatedCode = TextSafety.ValidateIdentifier(codigo, MAX_CODE_LENGTH, "^[A-Z0-9_-]+$")
	if not validatedCode then return end
	codigo = validatedCode

	local uid = tostring(player.UserId)

	-- Cache so existe apos leitura bem-sucedida (nunca apos falha)
	if not cache[uid] then
		task.spawn(carregarCodigos, player)
		codeResult:FireClient(player, false, "Aguarde, dados carregando...", "loading")
		return
	end

	-- Verifica se o codigo existe
	local data = CodigosModule.Codigos[codigo]
	if not data then
		codeResult:FireClient(player, false, "Codigo invalido!", "invalid")
		return
	end

	-- Verifica se ja foi usado (persistente por conta)
	if cache[uid][codigo] then
		codeResult:FireClient(player, false, "Voce ja usou esse codigo!", "used")
		return
	end

	-- Rate limit so consome quando ha um resgate real para processar
	local allowed, remaining = TextSafety.CheckRateLimit(player, "RedeemCode", CODE_COOLDOWN)
	if not allowed then
		codeResult:FireClient(player, false, ("Aguarde %ds para tentar outro codigo."):format(remaining), "cooldown")
		return
	end

	-- Pre-checagem: nao consome o codigo se a recompensa nao puder ser aplicada
	if data.rewardType == "money" then
		local eco = player:FindFirstChild("Economia")
		if not (eco and eco:FindFirstChild("Dinheiro")) then
			codeResult:FireClient(player, false, "Aguarde, economia carregando...", "loading")
			return
		end
	elseif data.rewardType == "item" and not player:FindFirstChild("Backpack") then
		codeResult:FireClient(player, false, "Aguarde, personagem carregando...", "loading")
		return
	end

	-- Marca como usado no DataStore ANTES de aplicar a recompensa (idempotente)
	local marca = marcarCodigo(uid, codigo)
	if marca == "jaUsado" then
		cache[uid][codigo] = true
		codeResult:FireClient(player, false, "Voce ja usou esse codigo!", "used")
		return
	elseif marca ~= "ok" then
		codeResult:FireClient(player, false, "Erro ao salvar. Tente novamente.", "error")
		return
	end
	if not cache[uid] then
		-- jogador saiu durante a persistencia: devolve o codigo
		desmarcarCodigo(uid, codigo)
		return
	end
	cache[uid][codigo] = true

	-- Aplica a recompensa (o saldo e persistido pela Economia, escritor unico de PlayerData)
	local ok = false
	if data.rewardType == "money" then
		ok = CodigosModule.money(player, data.amount)
	elseif data.rewardType == "item" then
		ok = CodigosModule.item(player, data.location)
	end

	if not ok then
		if cache[uid] then
			cache[uid][codigo] = nil
		end
		desmarcarCodigo(uid, codigo)
		codeResult:FireClient(player, false, "Erro ao aplicar recompensa. Codigo nao consumido.", "error")
		return
	end
	codeResult:FireClient(player, true, data.description, "ok")
	print(string.format("[CodigosService] %s resgatou '%s'", player.Name, codigo))
end)

-- Pre-carrega jogadores ja conectados (caso o script recarregue)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(carregarCodigos, player)
end