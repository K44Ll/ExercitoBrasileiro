local players = game:GetService("Players")
local ds = game:GetService("DataStoreService")
local store = ds:GetDataStore("PlayerData")
local Knit = require(game.ReplicatedStorage.Packages.Knit)

-- ==== Persistencia (D-01/D-02/D-04): UpdateAsync, retry e session lock leve ====
local SCHEMA_VERSION = 1
-- Lease do session lock: o dono renova o lock enquanto a sessao vive. Se o
-- servidor morrer sem release (crash / Stop do Studio), o lock expira em
-- SESSION_LOCK_TIMEOUT e o rejoin assume - nunca fica preso por 300 s.
local SESSION_LOCK_TIMEOUT = 45
local LOCK_REFRESH = 15
local LOCK_SKEW = 60
-- Cobre SESSION_LOCK_TIMEOUT + folga: um lock orfao expira durante as
-- tentativas e o rejoin entra sozinho; um lock de servidor vivo (renovado)
-- continua barrando ate o fim das tentativas.
local LOAD_RETRIES = 7
local SAVE_RETRIES = 5
local AUTOSAVE_INTERVAL = 180
local AUTOSAVE_DEBOUNCE = 15
local SHUTDOWN_DEADLINE = 25

local JOB_ID = tostring(game.JobId)
local LOCK_FIELD = "__sessionLock"

-- Estado POR SESSAO: um rejoin no mesmo servidor substitui a tabela, e threads
-- da sessao antiga nao conseguem mais bloquear nem sobrescrever a nova.
local sessions = {} -- [userId] = { claimed, saving, finalizado, finalizando, encerrado }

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

-- Validade em tempo de parede. Lock com timestamp absurdo (formato antigo ou
-- relogio adiantado demais) expira em vez de prender o jogador.
local function isLockFresh(lock)
	if lock == nil or type(lock.time) ~= "number" then return false end
	local age = os.time() - lock.time
	if age < -LOCK_SKEW then return false end
	return age < SESSION_LOCK_TIMEOUT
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
		local claimed = false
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
				claimed = true
				return old
			end)
		end)
		-- UpdateAsync devolve o valor antigo quando o transform aborta; so
		-- claimed=true prova que a gravacao (e o lock) foi nossa.
		if ok and claimed then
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
		local wrote = false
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
				wrote = true
				return old
			end)
		end)
		-- wrote=true prova que o transform gravou; o valor antigo devolvido
		-- quando ele aborta NAO pode ser confundido com sucesso.
		if ok and wrote then
			if liberarLock then
				session.claimed = false
			end
			return true
		end
		if ok and not wrote then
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

-- Melhor esforco com retry: remove o lock mesmo sem save final. Um lock que
-- nao puder ser liberado agora expira pelo lease (SESSION_LOCK_TIMEOUT).
local function liberarLock(plr, session)
	if not session.claimed then return true end
	for attempt = 1, SAVE_RETRIES do
		local done = false
		local ok = pcall(function()
			local result = store:UpdateAsync(plr.UserId, function(old)
				if type(old) ~= "table" then return nil end
				if sessions[plr.UserId] ~= session then return nil end
				local lock = getLock(old)
				if lock and lock.jobId ~= JOB_ID then return nil end
				old[LOCK_FIELD] = nil
				return old
			end)
			local lock = getLock(result)
			done = lock == nil or lock.jobId ~= JOB_ID
		end)
		if ok and done then
			session.claimed = false
			return true
		end
		if attempt < SAVE_RETRIES then
			task.wait(backoff(attempt))
		end
	end
	warn("[Economia] Nao foi possivel liberar o lock de", plr.Name)
	return false
end

-- Renova o lease do lock sem tocar nos dados. Best effort: se outra sessao
-- tomou a conta (ou a sessao esta encerrando), nao sobrescreve.
local function renovarLock(plr, session)
	if sessions[plr.UserId] ~= session or session.encerrado then return end
	pcall(function()
		store:UpdateAsync(plr.UserId, function(old)
			if type(old) ~= "table" then return nil end
			if sessions[plr.UserId] ~= session or session.encerrado then return nil end
			local lock = getLock(old)
			if lock and lock.jobId ~= JOB_ID then return nil end
			old[LOCK_FIELD] = { jobId = JOB_ID, time = os.time() }
			return old
		end)
	end)
end

local function onPlayerAdded(plr)

	-- Nova sessao para este jogador: rejoin no mesmo servidor reseta o ciclo
	local session = { player = plr, claimed = false, saving = false, finalizado = false, finalizando = false, encerrado = false }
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

	-- Autosave + heartbeat do lease: o lock e renovado bem antes de expirar
	-- enquanto a sessao estiver viva.
	task.spawn(function()
		local elapsed = 0
		local sinceRefresh = 0
		while plr.Parent == players and sessions[plr.UserId] == session do
			task.wait(5)
			if sessions[plr.UserId] ~= session or session.encerrado then break end
			elapsed += 5
			sinceRefresh += 5
			if sinceRefresh >= LOCK_REFRESH and not session.saving then
				sinceRefresh = 0
				renovarLock(plr, session)
			end
			if elapsed >= AUTOSAVE_INTERVAL then
				elapsed = 0
				if not session.saving then
					session.saving = true
					salvarDados(plr, false, session)
					session.saving = false
				end
			end
		end
	end)
end

players.PlayerAdded:Connect(onPlayerAdded)

-- Finalizacao unica da sessao: PlayerRemoving e BindToClose podem chamar ao
-- mesmo tempo no Stop; so um executa o save final + release (o outro espera).
local function finalizarSessao(plr, session)
	if session == nil or session.player ~= plr or session.finalizado then return true end

	local waited = 0
	while session.finalizando and not session.finalizado and waited < 10 do
		task.wait(0.1)
		waited += 0.1
	end
	if session.finalizado then return true end
	session.finalizando = true
	session.encerrado = true

	-- espera um save em andamento terminar antes do save final
	waited = 0
	while session.saving and waited < 10 do
		task.wait(0.1)
		waited += 0.1
	end

	session.saving = true
	local ok = salvarDados(plr, true, session)
	session.saving = false

	if not ok then
		ok = liberarLock(plr, session)
	end
	if ok then
		session.finalizado = true
	end
	session.finalizando = false
	return ok
end

local function onPlayerRemoving(plr)
	finalizarSessao(plr, sessions[plr.UserId])
end

players.PlayerRemoving:Connect(onPlayerRemoving)

game:BindToClose(function()
	local threads = {}
	for _, plr in ipairs(players:GetPlayers()) do
		table.insert(threads, task.spawn(function()
			finalizarSessao(plr, sessions[plr.UserId])
		end))
	end

	-- Espera os saves de verdade (o servidor da ate 30 s no total)
	local deadline = os.clock() + SHUTDOWN_DEADLINE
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
