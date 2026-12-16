local players = game:GetService("Players")
local ds = game:GetService("DataStoreService")
local store = ds:GetDataStore("PlayerData")
local Knit = require(game.ReplicatedStorage.Packages.Knit)

-- ==== Persistencia (D-01/D-02/D-04): UpdateAsync, retry e session lock leve ====
local SCHEMA_VERSION = 1
local SESSION_LOCK_TIMEOUT = 300 -- segundos ate um lock ser considerado obsoleto
local LOAD_RETRIES = 5
local SAVE_RETRIES = 5
local AUTOSAVE_INTERVAL = 180
local AUTOSAVE_DEBOUNCE = 15

local JOB_ID = tostring(game.JobId)
local LOCK_FIELD = "__sessionLock"

-- Estado POR SESSAO: um rejoin no mesmo servidor substitui a tabela, e threads
-- da sessao antiga nao conseguem mais bloquear nem sobrescrever a nova.
local sessions = {} -- [userId] = { claimed, saving, finalizado, encerrado }

local function backoff(attempt)
	return math.min(2 ^ attempt, 10) + math.random()
end

local function getLock(dados)
	if type(dados) ~= "table" then return nil end
	local lock = dados[LOCK_FIELD]
	if type(lock) == "table" and type(lock.jobId) == "string" and type(lock.time) == "number" then
		return lock
	end
	return nil
end

local function isLockFresh(lock)
	return lock ~= nil and (os.time() - lock.time) < SESSION_LOCK_TIMEOUT
end

local function migrate(dados)
	dados = type(dados) == "table" and dados or {}
	local versao = tonumber(dados.version) or 1
	-- Migracoes futuras entram aqui, em ordem:
	-- if versao < 2 then ... end
	if type(dados.Dinheiro) ~= "number" then
		dados.Dinheiro = tonumber(dados.Dinheiro) or 0
	end
	dados.version = SCHEMA_VERSION
	return dados
end

-- Carrega e reivindica o lock da sessao. Retorna os dados ou nil se nao conseguiu.
local function carregarDados(plr, session)
	for attempt = 1, LOAD_RETRIES do
		local ok, result = pcall(function()
			return store:UpdateAsync(plr.UserId, function(old)
				if old ~= nil and type(old) ~= "table" then
					return nil -- valor inesperado: nao sobrescreve
				end
				old = old or {}
				local lock = getLock(old)
				if lock and lock.jobId ~= JOB_ID and isLockFresh(lock) then
					return nil -- outra sessao ativa
				end
				old[LOCK_FIELD] = { jobId = JOB_ID, time = os.time() }
				return old
			end)
		end)
		if ok and result ~= nil then
			session.claimed = true
			return migrate(result)
		end
		if attempt < LOAD_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	return nil
end

-- Salva o saldo mantendo (ou liberando) o lock. Retorna true se persistiu.
local function salvarDados(plr, liberarLock, session)
	local eco = plr:FindFirstChild("Economia")
	local dinheiro = eco and eco:FindFirstChild("Dinheiro")
	if not dinheiro then return false end

	local uid = plr.UserId
	local valor = dinheiro.Value -- reserva para quando o jogador ja saiu

	for attempt = 1, SAVE_RETRIES do
		local ok, result = pcall(function()
			return store:UpdateAsync(uid, function(old)
				if old ~= nil and type(old) ~= "table" then
					return nil
				end
				if sessions[uid] ~= session then
					return nil -- sessao substituida (rejoin): nao sobrescreve a nova
				end
				old = old or {}
				if not liberarLock and (plr.Parent ~= players or session.encerrado) then
					return nil -- jogador saiu ou save final comecou: nao regrava o lock
				end
				local lock = getLock(old)
				if lock and lock.jobId ~= JOB_ID and isLockFresh(lock) then
					return nil -- outra sessao assumiu: nao sobrescreve
				end
				-- F-06: le o saldo no momento da escrita, nao o valor capturado antes do retry
				old.Dinheiro = (plr.Parent == players) and dinheiro.Value or valor
				old.version = SCHEMA_VERSION
				if liberarLock then
					old[LOCK_FIELD] = nil
				else
					old[LOCK_FIELD] = { jobId = JOB_ID, time = os.time() }
				end
				return old
			end)
		end)
		if ok and result ~= nil then
			if liberarLock then
				session.claimed = false
			end
			return true
		end
		if ok and result == nil then
			if liberarLock then
				warn("[Economia] Dados de", plr.Name, "estao em uso por outra sessao ou em formato inesperado; save ignorado.")
			end
			return false
		end
		if attempt < SAVE_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	warn("[Economia] Falha ao salvar dados de", plr.Name)
	return false
end

local function liberarLock(plr, session)
	if not session.claimed then return end
	session.claimed = false
	pcall(function()
		store:UpdateAsync(plr.UserId, function(old)
			if type(old) ~= "table" then return nil end
			if sessions[plr.UserId] ~= session then return nil end
			local lock = getLock(old)
			if lock and lock.jobId ~= JOB_ID then return nil end
			old[LOCK_FIELD] = nil
			return old
		end)
	end)
end

local function onPlayerAdded(plr)

	-- Nova sessao para este jogador: rejoin no mesmo servidor reseta o ciclo
	local session = { player = plr, claimed = false, saving = false, finalizado = false, encerrado = false }
	sessions[plr.UserId] = session

	local dados = carregarDados(plr, session)

	if not dados then
		plr:Kick("Problema ao carregar seus dados. Por favor, entre novamente em instantes.")
		return
	end

	if plr.Parent ~= players then
		liberarLock(plr, session)
		return
	end

	-- Pasta Economia deve existir independente de novos dados ou não
	local eco = plr:FindFirstChild("Economia") or Instance.new("Folder")
	eco.Name = "Economia"
	eco.Parent = plr

	local dinheiro = eco:FindFirstChild("Dinheiro") or Instance.new("IntValue")
	dinheiro.Name = "Dinheiro"
	dinheiro.Parent = eco

	-- Valores que devem existir para o jogador
	local function createValue(className, name, parent, defaultValue)
		local val = parent:FindFirstChild(name) or Instance.new(className)
		val.Name = name
		if not parent:FindFirstChild(name) and val:IsA("ValueBase") then
			val.Value = defaultValue
		end
		val.Parent = parent
		return val
	end

	createValue("BoolValue", "VIP", plr, false)
	createValue("BoolValue", "2xMoney", plr, false)
	createValue("BoolValue", "Radio", plr, false)
	createValue("Folder", "AutoEquip", plr)

	dinheiro.Value = dados.Dinheiro or 0

	-- Autosave (D-04): periodico e com debounce apos mudancas no saldo
	local pendingSave = false
	dinheiro:GetPropertyChangedSignal("Value"):Connect(function()
		if pendingSave then return end
		pendingSave = true
		task.delay(AUTOSAVE_DEBOUNCE, function()
			pendingSave = false
			if plr.Parent == players and sessions[plr.UserId] == session and not session.saving and not session.encerrado then
				session.saving = true
				salvarDados(plr, false, session)
				session.saving = false
			end
		end)
	end)

	task.spawn(function()
		local elapsed = 0
		while plr.Parent == players and sessions[plr.UserId] == session do
			task.wait(5)
			elapsed += 5
			if elapsed >= AUTOSAVE_INTERVAL then
				elapsed = 0
				if plr.Parent == players and sessions[plr.UserId] == session and not session.saving and not session.encerrado then
					session.saving = true
					salvarDados(plr, false, session)
					session.saving = false
				end
			end
		end
	end)
end

players.PlayerAdded:Connect(onPlayerAdded)

local function onPlayerRemoving(plr)
	local session = sessions[plr.UserId]
	-- a sessao precisa ser desta instancia de Player (PlayerRemoving atrasado de um join antigo nao pode afetar o novo)
	if not session or session.player ~= plr or session.finalizado then return end
	session.encerrado = true

	-- espera um save em andamento terminar antes do save final
	local waited = 0
	while session.saving and waited < 10 do
		task.wait(0.1)
		waited += 0.1
	end

	session.saving = true
	local ok = salvarDados(plr, true, session)
	session.saving = false

	if ok then
		session.finalizado = true
	else
		liberarLock(plr, session)
	end
end

players.PlayerRemoving:Connect(onPlayerRemoving)

game:BindToClose(function()
	local threads = {}
	for _, plr in ipairs(players:GetPlayers()) do
		table.insert(threads, task.spawn(function()
			onPlayerRemoving(plr)
		end))
	end

	-- Espera os saves de verdade (o servidor da ate 30 s no total)
	local deadline = os.clock() + 25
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

for _, plr in ipairs(players:GetPlayers()) do
	task.spawn(onPlayerAdded, plr)
end
