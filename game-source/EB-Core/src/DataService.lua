--!strict
--[[
	DataService - dono unico da persistencia por jogador e de stores globais.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md, secao 7.3.
	Responsabilidade unica: perfil por jogador (namespaces versionados, session
	lock, autosave/flush) e stores globais de dono unico, com retry/backoff e sem
	perda silenciosa.

	Nao faz: regra de negocio, fila de casos, evidencia do anti-cheat,
	MemoryStore de servidor privado, banimento.

	Regras aplicadas:
	- Um escritor por estado: so este modulo chama o DataStore.
	- Session lock herdado do Economia: UpdateAsync com { sessionId, time },
	  validade de 300 s. Rejoin substitui a sessao; a antiga recebe
	  SESSION_REPLACED e nao grava mais.
	- Falha de leitura NUNCA vira perfil vazio gravado por cima.
	- Fila por jogador: no maximo 1 save em voo e profundidade 5; o excedente
	  retorna THROTTLED.
	- Dependencias injetadas (Stores, Clock, Sleep, IsPlayer) para testes puros
	  em Lune. Nenhum servico do Roblox e tocado nos testes.

	Protocolo de servico: new(deps) -> Start() -> Stop(); Reset() so em testes.
	GenerateId (unico por servidor) e obrigatorio para Start: jobId/sessionId
	nunca derivam de relogio.
]]

export type NamespaceSpec = {
	version: number,
	default: any,
	migrate: ((old: any, fromVersion: number) -> any)?,
	validate: ((value: any) -> (boolean, string?))?,
}

export type Profile = {
	schemaVersion: number,
	userId: number,
	sessionId: string,
	loadedAt: number,
	namespaces: { [string]: any },
}

-- Codigos de erro estaveis (migram para EBCore.Types na integracao).
-- INVALID_ARG, NOT_LOADED, ALREADY_STARTED, LOCKED, STORE_UNAVAILABLE,
-- THROTTLED, SAVE_FAILED, SCHEMA_UNSUPPORTED, TIMEOUT, UNKNOWN_NAMESPACE,
-- SESSION_REPLACED

local PROFILE_STORE = "profile_v2"
local PROFILE_KEY = "profile_v2/%d"
local SCHEMA_VERSION = 2
-- Lease do session lock: o dono renova enquanto a sessao vive (RefreshLock ou
-- qualquer save). Servidor morto sem Release perde o lock em LOCK_TTL e o
-- rejoin assume; um servidor vivo nunca expira porque renova a cada
-- LOCK_REFRESH. O driver de integracao DEVE chamar RefreshLock nesse intervalo
-- e Release/ReleaseAll no PlayerRemoving e no BindToClose.
local LOCK_TTL = 45
local LOCK_REFRESH = 15
local LOCK_SKEW = 60
-- Locks antigos gravavam os.clock (segundos de CPU, incomparavel entre
-- servidores). Qualquer timestamp abaixo de um epoch plausivel e tratado como
-- expirado: nunca trava um jogador para sempre.
local MIN_WALL_TIME = 1000000000
local SAVE_ATTEMPTS = 3
local BACKOFF_BASE = 0.5
local MAX_QUEUE_DEPTH = 5
local DEFAULT_TIMEOUT = 10
local AWAIT_STEP = 0.1
local DRAIN_STEP = 0.05

-- Types compartilhado (PR-18). No Roblox: script.Parent.Types; no Lune: caminho
-- relativo, mantendo o modulo puro e testavel sem sandbox.
local function loadTypes(): any
	local current: any = script
	if current ~= nil then
		return require(current.Parent.Types)
	end
	return (require :: any)("./Types")
end

local Types = loadTypes()
local isFiniteNumber = Types.isFiniteNumber
local isInteger = Types.isInteger
local deepCopy = Types.deepCopy
local freezeCopy = Types.freezeCopy

-- Roblox: Player e Instance. Em Lune os testes injetam IsPlayer.
local function defaultIsPlayer(value: any): boolean
	local globals: any = getfenv(0)
	local typeofFn = globals.typeof
	if typeofFn == nil then
		return type(value) == "table" and type((value :: any).UserId) == "number"
	end
	return typeofFn(value) == "Instance" and (value :: any):IsA("Player")
end

-- Fora dos testes o Bootstrap injeta task.wait; nunca usamos wait/spawn legados.
local function platformSleep(seconds: number): ()
	local globals: any = getfenv(0)
	local taskLib = globals.task
	if taskLib ~= nil and taskLib.wait ~= nil then
		taskLib.wait(seconds)
	end
end

-- Acesso padrao ao DataStore: so este servico pode chamar GetDataStore.
-- Em Lune (sem `game`) devolve nil e os testes injetam Stores.
local function defaultStores(): any?
	local globals: any = getfenv(0)
	local gameGlobal = globals.game
	if gameGlobal == nil then
		return nil
	end
	local dataStoreService = gameGlobal:GetService("DataStoreService")
	return {
		GetStore = function(_self: any, name: string): any
			return dataStoreService:GetDataStore(name)
		end,
	}
end

local function withRetry(service: any, fn: () -> any, attempts: number?, deadline: number?): (boolean, any)
	local total = attempts or SAVE_ATTEMPTS
	local lastError: any = nil
	for attempt = 1, total do
		-- Orcamento de tempo real (PR-12): nunca dorme alem do deadline.
		if deadline ~= nil and service._deps.Clock() >= deadline then
			return false, "TIMEOUT"
		end
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < total then
			local pause = BACKOFF_BASE * (2 ^ (attempt - 1))
			if deadline ~= nil and service._deps.Clock() + pause > deadline then
				return false, "TIMEOUT"
			end
			service._deps.Sleep(pause)
		end
	end
	return false, lastError
end

local function emit(service: any, name: string, payload: any): ()
	local events = service._deps.Events
	if events ~= nil and type(events.Emit) == "function" then
		events:Emit(name, payload)
	end
end

local function isPlayer(service: any, player: any): boolean
	return service._deps.IsPlayer(player) == true
end

local function getProfileStore(service: any): any?
	local stores = service._deps.Stores
	if stores == nil or type(stores.GetStore) ~= "function" then
		return nil
	end
	return stores:GetStore(PROFILE_STORE)
end

local function getLock(profile: any): any?
	if type(profile) ~= "table" or type(profile.__meta) ~= "table" then
		return nil
	end
	return profile.__meta.sessionLock
end

-- Validade do lock em tempo de parede (compartilhado entre servidores), nunca
-- com os.clock. Clocks adiantados/atrasados nao podem prender nem liberar cedo
-- demais: skew pequeno conta como fresco; anomalia grande expira.
local function lockIsActive(lock: any, wallNow: number): boolean
	if lock == nil or type(lock.time) ~= "number" then
		return false
	end
	if lock.time < MIN_WALL_TIME then
		return false
	end
	local age = wallNow - lock.time
	if age < -LOCK_SKEW then
		return false
	end
	if age < 0 then
		return true
	end
	return age < LOCK_TTL
end

-- Constroi o perfil em memoria a partir do valor persistido, aplicando
-- migracoes por namespace. Um fixture legado cru (ex.: PlayerData = {Dinheiro})
-- alimenta o migrate de cada namespace com fromVersion = 0.
-- Retorna (profile, nil, nil) ou (nil, codigo, detalhe) quando o dado e
-- invalido - nunca sobrescreve valor corrompido com default (PR-20).
local function prepareProfile(service: any, userId: number, old: any): (any?, string?, any?)
	if old ~= nil and type(old) ~= "table" then
		return nil, "SCHEMA_UNSUPPORTED", { reason = "perfil persistido nao e tabela", kind = type(old) }
	end

	local values: { [string]: any } = {}
	local versions: { [string]: number } = {}

	local oldNamespaces: any = nil
	local oldVersions: any = nil
	local oldLock: any = nil
	if type(old) == "table" then
		if old.namespaces ~= nil and type(old.namespaces) ~= "table" then
			return nil, "SCHEMA_UNSUPPORTED", { reason = "namespaces invalido", kind = type(old.namespaces) }
		end
		if old.__meta ~= nil and type(old.__meta) ~= "table" then
			return nil, "SCHEMA_UNSUPPORTED", { reason = "__meta invalido", kind = type(old.__meta) }
		end
		oldNamespaces = old.namespaces
		if type(old.__meta) == "table" then
			oldVersions = old.__meta.namespaceVersions
			oldLock = old.__meta.sessionLock
		end
	end

	for name, spec in pairs(service._namespaces) do
		if old == nil then
			values[name] = deepCopy(spec.default)
			versions[name] = spec.version
		elseif oldNamespaces == nil then
			if spec.migrate ~= nil then
				values[name] = spec.migrate(deepCopy(old), 0)
			else
				values[name] = deepCopy(spec.default)
			end
			versions[name] = spec.version
		else
			local value = oldNamespaces[name]
			if value == nil then
				values[name] = deepCopy(spec.default)
				versions[name] = spec.version
			else
				local fromVersion = (oldVersions and oldVersions[name]) or spec.version
				if fromVersion < spec.version and spec.migrate ~= nil then
					value = spec.migrate(value, fromVersion)
				end
				values[name] = value
				versions[name] = spec.version
			end
		end
		if spec.validate ~= nil then
			local valid, reason = spec.validate(values[name])
			if not valid then
				return nil, "SCHEMA_UNSUPPORTED", { namespace = name, reason = reason }
			end
		end
	end

	return {
		schemaVersion = SCHEMA_VERSION,
		userId = userId,
		loadedAt = service._deps.Clock(),
		namespaces = values,
		__meta = {
			version = SCHEMA_VERSION,
			namespaceVersions = versions,
			-- preserva o lock existente para a checagem de sessao ativa
			sessionLock = oldLock,
		},
	}, nil, nil
end

-- Payload que vai para o DataStore (nunca inclui o objeto publico congelado).
local function serialize(service: any, userId: number): any
	local profile = service._profiles[userId]
	local versions: { [string]: number } = {}
	for name in pairs(profile.namespaces) do
		local spec = service._namespaces[name]
		versions[name] = if spec ~= nil then spec.version else 1
	end
	return {
		schemaVersion = SCHEMA_VERSION,
		userId = userId,
		namespaces = deepCopy(profile.namespaces),
		__meta = {
			version = SCHEMA_VERSION,
			namespaceVersions = versions,
		},
	}
end

local function publicProfile(service: any, userId: number): any?
	local profile = service._profiles[userId]
	local session = service._sessions[userId]
	if profile == nil or session == nil then
		return nil
	end
	return {
		schemaVersion = profile.schemaVersion,
		userId = userId,
		sessionId = session.sessionId,
		loadedAt = profile.loadedAt,
		namespaces = freezeCopy(profile.namespaces),
	}
end

local Service = {}
Service.__index = Service

function Service.new(deps: any?): any
	local self = setmetatable({
		_deps = {
			Clock = os.clock,
			WallClock = os.time,
			Sleep = platformSleep,
			IsPlayer = defaultIsPlayer,
		},
		_namespaces = {},
		_profiles = {},
		_loaded = {},
		_sessions = {},
		_saveState = {},
		_globalStores = {},
		_started = false,
		_jobId = nil,
		_sessionCounter = 0,
	}, Service)
	self:_configure(deps)
	return self
end

-- Interno: chamado apenas por new(deps).
function Service._configure(self: any, deps: any?): ()
	deps = deps or {}
	self._deps = {
		Events = deps.Events,
		Stores = deps.Stores or defaultStores(),
		-- Clock: medicao local (timeouts, backoff). WallClock: tempo de parede
		-- global, usado SO no session lock (compartilhado entre servidores).
		Clock = deps.Clock or os.clock,
		WallClock = deps.WallClock or os.time,
		Sleep = deps.Sleep or platformSleep,
		IsPlayer = deps.IsPlayer or defaultIsPlayer,
		GenerateId = deps.GenerateId,
	}
	-- Sem GenerateId nao ha jobId unico; Start recusa (nunca deriva de relogio).
	self._jobId = if deps.GenerateId ~= nil then deps.GenerateId() else nil
end

function Service.Start(self: any): (boolean, string?)
	if self._jobId == nil then
		return false, "INVALID_ARG"
	end
	self._started = true
	return true, nil
end

function Service.Stop(self: any): ()
	self._started = false
end

-- Apenas testes: limpa todo o estado.
function Service.Reset(self: any): ()
	self._namespaces = {}
	self._profiles = {}
	self._loaded = {}
	self._sessions = {}
	self._saveState = {}
	self._globalStores = {}
	self._started = false
end

function Service.RegisterNamespace(self: any, name: string, spec: any): (boolean, string?)
	if self._started then
		return false, "ALREADY_STARTED"
	end
	if type(name) ~= "string" or name == "" or #name > 40 then
		return false, "INVALID_ARG"
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG"
	end
	if not isInteger(spec.version) or spec.version < 1 then
		return false, "INVALID_ARG"
	end
	if spec.default == nil then
		return false, "INVALID_ARG"
	end
	if spec.migrate ~= nil and type(spec.migrate) ~= "function" then
		return false, "INVALID_ARG"
	end
	if spec.validate ~= nil and type(spec.validate) ~= "function" then
		return false, "INVALID_ARG"
	end
	if self._namespaces[name] ~= nil then
		return false, "INVALID_ARG"
	end
	self._namespaces[name] = {
		version = spec.version,
		default = spec.default,
		migrate = spec.migrate,
		validate = spec.validate,
	}
	return true, nil
end

-- Carrega o perfil reivindicando o session lock. API de ciclo de vida chamada
-- pelo Bootstrap (que depois usa AwaitProfile). `deadline` (Clock local) e o
-- orcamento maximo de tempo para o carregamento (PR-12).
function Service.LoadProfile(self: any, player: any, deadline: number?): (boolean, string?)
	if not isPlayer(self, player) then
		return false, "INVALID_ARG"
	end
	if self._jobId == nil then
		return false, "INVALID_ARG"
	end
	local userId = player.UserId
	if self._profiles[userId] ~= nil then
		local existingSession = self._sessions[userId]
		if existingSession ~= nil and existingSession.player == player then
			return true, nil
		end
		-- Rejoin no mesmo servidor com outro objeto Player: finaliza a sessao
		-- antiga (save final + libera lock) antes de reivindicar a nova.
		if existingSession ~= nil then
			local currentStore = getProfileStore(self)
			if currentStore ~= nil then
				self:_finalizeRelease(userId, currentStore, existingSession)
			else
				self:_clearPlayerState(userId)
			end
		end
	end
	local store = getProfileStore(self)
	if store == nil then
		return false, "STORE_UNAVAILABLE"
	end

	local wallNow = self._deps.WallClock()
	local key = string.format(PROFILE_KEY, userId)
	self._sessionCounter += 1
	local session = {
		sessionId = string.format("%s-%d-%d", self._jobId, userId, self._sessionCounter),
		startedAt = wallNow,
		key = key,
		jobId = self._jobId,
		player = player,
	}

	emit(self, "Data.Loading", { userId = userId })

	local claimed: any = nil
	local blocked: any = nil
	local ok, result = withRetry(self, function()
		return store:UpdateAsync(key, function(old: any): any
			blocked = nil
			local incoming, schemaCode, schemaDetail = prepareProfile(self, userId, old)
			if incoming == nil then
				-- Dado corrompido/invalido: aborta o claim e NUNCA grava default
				-- por cima (PR-20).
				blocked = { code = schemaCode or "SCHEMA_UNSUPPORTED", detail = schemaDetail }
				claimed = nil
				return nil
			end
			local lock = getLock(incoming)
			if lock ~= nil and lock.sessionId ~= session.sessionId and lockIsActive(lock, wallNow) then
				claimed = nil
				return nil -- aborta: a sessao ativa e de outro servidor
			end
			incoming.__meta = incoming.__meta or {}
			incoming.__meta.sessionLock = {
				sessionId = session.sessionId,
				jobId = self._jobId,
				time = wallNow,
			}
			claimed = incoming
			return incoming
		end)
	end, SAVE_ATTEMPTS, deadline)

	if not ok then
		if result == "TIMEOUT" then
			emit(self, "Data.LoadFailed", { userId = userId, reason = "TIMEOUT" })
			return false, "TIMEOUT"
		end
		emit(self, "Data.LoadFailed", { userId = userId, error = tostring(result) })
		return false, "STORE_UNAVAILABLE"
	end
	if blocked ~= nil then
		emit(self, "Data.LoadFailed", { userId = userId, reason = blocked.code, detail = blocked.detail })
		return false, blocked.code
	end
	if claimed == nil then
		emit(self, "Data.LoadFailed", { userId = userId, reason = "LOCKED" })
		return false, "LOCKED"
	end

	claimed.sessionId = session.sessionId
	claimed.loadedAt = wallNow
	self._profiles[userId] = claimed
	self._sessions[userId] = session
	self._loaded[userId] = true
	emit(self, "Data.Loaded", { userId = userId, sessionId = session.sessionId })
	return true, nil
end

function Service.AwaitProfile(self: any, player: any, timeout: number?): any?
	if not isPlayer(self, player) then
		return nil
	end
	local userId = player.UserId
	if self._profiles[userId] ~= nil then
		return publicProfile(self, userId)
	end

	local total = if isFiniteNumber(timeout) and timeout >= 0 then timeout else DEFAULT_TIMEOUT
	local deadline = self._deps.Clock() + total
	self:LoadProfile(player, deadline)
	if self._profiles[userId] ~= nil then
		return publicProfile(self, userId)
	end

	while self._deps.Clock() < deadline do
		self._deps.Sleep(AWAIT_STEP)
		if self._profiles[userId] ~= nil then
			return publicProfile(self, userId)
		end
	end
	return nil
end

function Service.GetProfile(self: any, player: any): any?
	if not isPlayer(self, player) then
		return nil
	end
	return publicProfile(self, player.UserId)
end

function Service.IsLoaded(self: any, player: any): boolean
	if not isPlayer(self, player) then
		return false
	end
	return self._loaded[player.UserId] == true
end

function Service.Get(self: any, player: any, namespace: string): any?
	if not isPlayer(self, player) then
		return nil
	end
	if type(namespace) ~= "string" or self._namespaces[namespace] == nil then
		return nil
	end
	local profile = self._profiles[player.UserId]
	if profile == nil then
		return nil
	end
	return freezeCopy(profile.namespaces[namespace])
end

function Service.Update(self: any, player: any, namespace: string, transform: any, options: any?): (boolean, any?)
	if not isPlayer(self, player) then
		return false, "INVALID_ARG"
	end
	if type(transform) ~= "function" then
		return false, "INVALID_ARG"
	end
	local profile = self._profiles[player.UserId]
	if profile == nil then
		return false, "NOT_LOADED"
	end
	local spec = self._namespaces[namespace]
	if spec == nil then
		return false, "UNKNOWN_NAMESPACE"
	end

	local old = profile.namespaces[namespace]
	local callOk, newValue = pcall(transform, deepCopy(old))
	if not callOk then
		return false, "INVALID_ARG"
	end
	if spec.validate ~= nil then
		local valid = spec.validate(newValue)
		if not valid then
			return false, "INVALID_ARG"
		end
	end

	profile.namespaces[namespace] = newValue

	local shouldFlush = options == nil or options.flush ~= false
	if shouldFlush then
		local saved, code = self:Save(player)
		if not saved then
			-- Sempre reverte: um retry nao pode aplicar a transform duas vezes.
			profile.namespaces[namespace] = old
			return false, code
		end
	end
	return true, deepCopy(newValue)
end

function Service.Set(self: any, player: any, namespace: string, value: any): (boolean, string?)
	local ok, code = self:Update(player, namespace, function()
		return value
	end)
	if ok then
		return true, nil
	end
	return false, code
end

function Service.Save(self: any, player: any, timeout: number?): (boolean, string?)
	if not isPlayer(self, player) then
		return false, "INVALID_ARG"
	end
	local userId = player.UserId
	if self._profiles[userId] == nil then
		return false, "NOT_LOADED"
	end
	local session = self._sessions[userId]
	local store = getProfileStore(self)
	if store == nil or session == nil then
		return false, "STORE_UNAVAILABLE"
	end
	-- Orcamento real (PR-12): o timeout agora e aplicado, nao ignorado.
	local deadline = if isFiniteNumber(timeout) and timeout >= 0
		then self._deps.Clock() + timeout
		else nil
	return self:_flush(userId, store, session, deadline)
end

-- Fila por jogador: 1 save em voo; pedidos concorrentes enfileiram (coalescem)
-- e o excedente alem de MAX_QUEUE_DEPTH retorna THROTTLED.
-- Enfileirado NAO e sucesso: retorna (false, "QUEUED"); o resultado final sai
-- pelos eventos Data.Saved/Data.SaveFailed da drenagem (PR-12).
function Service._flush(self: any, userId: number, store: any, session: any, deadline: number?): (boolean, string?)
	local saveState = self._saveState[userId]
	if saveState == nil then
		saveState = { inFlight = false, queued = 0 }
		self._saveState[userId] = saveState
	end
	if saveState.inFlight then
		if deadline ~= nil and self._deps.Clock() >= deadline then
			return false, "TIMEOUT"
		end
		if saveState.queued >= MAX_QUEUE_DEPTH then
			return false, "THROTTLED"
		end
		saveState.queued += 1
		return false, "QUEUED"
	end

	saveState.inFlight = true
	local ok, code = self:_doSave(userId, store, session, nil, deadline)
	if saveState.queued > 0 then
		saveState.queued = 0
		local ok2, code2 = self:_doSave(userId, store, session, nil, deadline)
		if ok then
			ok, code = ok2, code2
		end
	end
	if saveState.releasePending then
		saveState.releasePending = false
		saveState.finalizing = true
		ok, code = self:_finalizeRelease(userId, store, session)
		saveState.finalizing = false
	end
	saveState.inFlight = false
	return ok, code
end

-- releaseLock = true grava o estado final e remove o session lock (Release).
function Service._doSave(self: any, userId: number, store: any, session: any, releaseLock: boolean?, deadline: number?): (boolean, string?)
	-- Guarda de sessao: um save da sessao antiga nunca toca na sessao nova.
	if self._sessions[userId] ~= session then
		return false, "SESSION_REPLACED"
	end
	local profile = self._profiles[userId]
	if profile == nil then
		return false, "NOT_LOADED"
	end
	-- Snapshot no inicio: se a sessao for liberada durante o UpdateAsync, o
	-- payload continua consistente (nunca le _profiles apagado).
	local payload = serialize(self, userId)
	local wallNow = self._deps.WallClock()
	local mine = false
	local ok, result = withRetry(self, function()
		mine = false
		return store:UpdateAsync(session.key, function(old: any): any
			local lock = getLock(old)
			if lock ~= nil and lock.sessionId ~= session.sessionId then
				return nil -- outra sessao tomou a conta: nao grava
			end
			local outgoing = deepCopy(payload)
			outgoing.__meta = outgoing.__meta or {}
			outgoing.__meta.sessionLock = if releaseLock
				then nil
				else {
					sessionId = session.sessionId,
					jobId = session.jobId,
					time = wallNow,
				}
			mine = true
			return outgoing
		end)
	end, SAVE_ATTEMPTS, deadline)

	if not ok then
		if result == "TIMEOUT" then
			emit(self, "Data.SaveFailed", { userId = userId, reason = "TIMEOUT" })
			return false, "TIMEOUT"
		end
		emit(self, "Data.SaveFailed", { userId = userId, error = tostring(result) })
		return false, "SAVE_FAILED"
	end
	if not mine then
		emit(self, "Data.Conflict", { userId = userId, reason = "SESSION_REPLACED" })
		return false, "SESSION_REPLACED"
	end
	emit(self, "Data.Saved", { userId = userId })
	return true, nil
end

-- Melhor esforco: remove o lock mesmo quando o save final falhou, para nao
-- prender o jogador por 300 s em outro servidor.
function Service._releaseLock(self: any, userId: number, store: any, session: any): boolean
	local ok = withRetry(self, function()
		return store:UpdateAsync(session.key, function(old: any): any
			local lock = getLock(old)
			if lock == nil or lock.sessionId ~= session.sessionId then
				return nil -- nada a liberar (ou outra sessao ja tomou)
			end
			old.__meta.sessionLock = nil
			return old
		end)
	end)
	if not ok then
		emit(self, "Data.Conflict", { userId = userId, reason = "LOCK_RELEASE_FAILED" })
		return false
	end
	return true
end

function Service._clearPlayerState(self: any, userId: number): ()
	self._profiles[userId] = nil
	self._loaded[userId] = nil
	self._sessions[userId] = nil
	self._saveState[userId] = nil
end

function Service._finalizeRelease(self: any, userId: number, store: any, session: any): (boolean, string?)
	-- N-01: a drenagem de um Release antigo nunca toca na sessao nova de um
	-- rejoin. A identidade da sessao e o unico criterio.
	if self._sessions[userId] ~= session then
		return false, "SESSION_REPLACED"
	end
	local ok, code = self:_doSave(userId, store, session, true)
	if not ok then
		self:_releaseLock(userId, store, session)
	end
	-- Rejoin pode ter acontecido durante o save: so limpa se ainda for a mesma.
	if self._sessions[userId] == session then
		self:_clearPlayerState(userId)
		emit(self, "Data.Released", { userId = userId })
	end
	return ok, code
end

function Service.Flush(self: any, player: any, timeout: number?): (boolean, string?)
	return self:Save(player, timeout)
end

function Service.FlushAll(self: any, timeout: number?): (number, number)
	local saved, failed = 0, 0
	local store = getProfileStore(self)
	local deadline = if isFiniteNumber(timeout) and timeout >= 0
		then self._deps.Clock() + timeout
		else nil
	for userId, session in pairs(self._sessions) do
		if store == nil then
			failed += 1
		else
			local ok = self:_flush(userId, store, session, deadline)
			if ok then
				saved += 1
			else
				failed += 1
			end
		end
	end
	return saved, failed
end

-- Store global de dono unico (ex.: auditoria). O mesmo nome com outro dono
-- e INVALID_ARG: ninguem abre um segundo escritor.
function Service.OpenGlobalStore(self: any, name: string, owner: string, options: any?): any?
	if type(name) ~= "string" or name == "" or type(owner) ~= "string" or owner == "" then
		return nil
	end
	local existing = self._globalStores[name]
	if existing ~= nil then
		if existing.owner ~= owner then
			return nil
		end
		return existing.handle
	end
	local stores = self._deps.Stores
	if stores == nil or type(stores.GetStore) ~= "function" then
		return nil
	end
	local store = stores:GetStore(name)
	if store == nil then
		return nil
	end
	local retries = SAVE_ATTEMPTS
	if type(options) == "table" and isInteger(options.retries) and options.retries >= 1 then
		retries = options.retries
	end

	local handle: any = { name = name, owner = owner }
	function handle.Get(_self: any, key: string): any
		if type(key) ~= "string" then
			return nil
		end
		local got, value = withRetry(self, function()
			return store:GetAsync(key)
		end, retries)
		if not got then
			return nil
		end
		return value
	end
	function handle.Set(_self: any, key: string, value: any): boolean
		if type(key) ~= "string" then
			return false
		end
		local done = withRetry(self, function()
			store:SetAsync(key, value)
		end, retries)
		return done
	end
	function handle.Update(_self: any, key: string, transform: any): any
		if type(key) ~= "string" or type(transform) ~= "function" then
			return nil
		end
		local done, value = withRetry(self, function()
			return store:UpdateAsync(key, transform)
		end, retries)
		if not done then
			return nil
		end
		return value
	end
	function handle.Remove(_self: any, key: string): boolean
		if type(key) ~= "string" then
			return false
		end
		local done = withRetry(self, function()
			store:RemoveAsync(key)
		end, retries)
		return done
	end

	self._globalStores[name] = { owner = owner, handle = handle }
	return handle
end

function Service.GetSession(self: any, player: any): any?
	if not isPlayer(self, player) then
		return nil
	end
	local session = self._sessions[player.UserId]
	if session == nil then
		return nil
	end
	return {
		sessionId = session.sessionId,
		startedAt = session.startedAt,
		key = session.key,
	}
end

-- Save final + libera o lock. Cede thread. Se houver save em voo, marca a
-- liberacao para a drenagem concluir e retorna (true, "PENDING").
function Service.Release(self: any, player: any): (boolean, string?)
	if not isPlayer(self, player) then
		return false, "INVALID_ARG"
	end
	local userId = player.UserId
	local session = self._sessions[userId]
	if session == nil then
		self:_clearPlayerState(userId)
		return true, nil
	end
	-- Chamada de um Player antigo (rejoin): nao apaga a sessao nova.
	if session.player ~= player then
		return false, "SESSION_REPLACED"
	end
	local saveState = self._saveState[userId]
	if saveState == nil then
		saveState = { inFlight = false, queued = 0 }
		self._saveState[userId] = saveState
	end
	-- Save em voo (ou outra thread ja finalizando, ex.: PlayerRemoving e
	-- BindToClose no shutdown): a liberacao drena junto, nunca em dobro.
	if saveState.inFlight or saveState.finalizing then
		saveState.releasePending = true
		return true, "PENDING"
	end
	local store = getProfileStore(self)
	if store == nil then
		self:_clearPlayerState(userId)
		return false, "STORE_UNAVAILABLE"
	end
	saveState.finalizing = true
	local ok, code = self:_finalizeRelease(userId, store, session)
	saveState.finalizing = false
	return ok, code
end

-- Renova o lease do lock sem gravar dados. Chamar a cada LOCK_REFRESH segundos
-- enquanto a sessao estiver viva mantem o lock valido indefinidamente.
function Service.RefreshLock(self: any, player: any): boolean
	if not isPlayer(self, player) then
		return false
	end
	local userId = player.UserId
	local session = self._sessions[userId]
	if session == nil then
		return false
	end
	local store = getProfileStore(self)
	if store == nil then
		return false
	end
	local wallNow = self._deps.WallClock()
	local refreshed = false
	local ok = withRetry(self, function()
		refreshed = false
		return store:UpdateAsync(session.key, function(old: any): any
			if type(old) ~= "table" then
				return nil
			end
			if self._sessions[userId] ~= session then
				return nil
			end
			local lock = getLock(old)
			if lock ~= nil and lock.sessionId ~= session.sessionId then
				return nil
			end
			old.__meta = old.__meta or {}
			old.__meta.sessionLock = {
				sessionId = session.sessionId,
				jobId = session.jobId,
				time = wallNow,
			}
			refreshed = true
			return old
		end)
	end)
	return ok == true and refreshed
end

-- R-08: conta liberacoes pendentes (Release devolveu PENDING e a drenagem
-- ainda nao concluiu).
function Service.PendingReleases(self: any): number
	local pending = 0
	for userId in pairs(self._sessions) do
		local state = self._saveState[userId]
		if state ~= nil and (state.inFlight or state.releasePending) then
			pending += 1
		end
	end
	return pending
end

-- R-08: drena as liberacoes pendentes ate zerar ou estourar o orcamento.
-- Deve rodar no BindToClose (dentro dos 30 s do Roblox). Retorna quantas
-- continuam pendentes (0 = tudo liberado).
function Service.DrainPendingReleases(self: any, timeout: number?): number
	local deadline = if isFiniteNumber(timeout) and timeout >= 0
		then self._deps.Clock() + timeout
		else nil
	while true do
		local store = getProfileStore(self)
		local pending = 0
		for userId, session in pairs(self._sessions) do
			local state = self._saveState[userId]
			if state ~= nil and (state.inFlight or state.releasePending) then
				if not state.inFlight and store ~= nil then
					-- O save em voo terminou: a fila finaliza agora.
					self:_flush(userId, store, session)
				else
					pending += 1
				end
			end
		end
		if pending == 0 then
			return 0
		end
		if deadline ~= nil and self._deps.Clock() >= deadline then
			return pending
		end
		self._deps.Sleep(DRAIN_STEP)
	end
end

-- Libera todas as sessoes (BindToClose): save final + release por jogador.
-- R-08: PENDING NAO conta como liberado; o chamador deve aguardar com
-- DrainPendingReleases. Retorna (liberadas, falhas, pendentes).
function Service.ReleaseAll(self: any): (number, number, number)
	local targets = {}
	for _, session in pairs(self._sessions) do
		table.insert(targets, session.player)
	end
	local released, failed, pending = 0, 0, 0
	for _, player in ipairs(targets) do
		local ok, code = self:Release(player)
		if ok then
			if code == "PENDING" then
				pending += 1
			else
				released += 1
			end
		else
			failed += 1
		end
	end
	return released, failed, pending
end

return Service
