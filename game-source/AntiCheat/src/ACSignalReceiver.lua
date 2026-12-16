--!strict
--[[
	ACSignalReceiver - recebe lotes advisory do ACClientSignals (lado servidor).

	Fluxo: rate limit -> schema fechado -> tamanho -> nonce/sequencia -> MAC
	-> sanitizacao -> ACEventBus (ClientAdvisory, confianca <= 0.2) -> decisao.

	Garantias:
	  - NUNCA pune, nunca desconecta e nunca grava em DataStore;
	  - o retorno de ACDecisionEngine:Observe e ignorado (kick/ban nao mora aqui);
	  - MAC NAO e seguranca: o cliente conhece o nonce e pode forjar o proprio
	    lote. Ele so evita replay acidental e mistura de sessoes.

	API publica:
	  local receiver = ACSignalReceiver.new(options)   -- orquestrador injeta
	  receiver:start()                                  -- cria/usa o remote e liga
	  receiver:stop()
	  receiver:handle(player, payload) -> (boolean, string?)  -- testavel direto
	  receiver:issueSession(player) -> string           -- nonce da sessao
	  receiver:getCoverage(player) -> "active"|"silent"|"unknown"
	  receiver:getStats() / receiver:drainEvents()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Staging: modulos puros sao irmãos em src/; instalacao: orquestrador injeta.
local parent: any = script.Parent
local ACRateLimiter: any = require(parent.ACRateLimiter)

local SCHEMA_VERSION = 1
local SIGNALS_VERSION = "ac-signals-1"
local REMOTE_NAME = "AntiCheatReport"
local REMOTE_FOLDER = "AntiCheatRemotes"
local MAX_EVENTS = 32
local MAX_BATCH_BYTES = 8192
local MAX_DROPPED = 10000
local CLOCK_TOLERANCE = 60
local SILENCE_SECONDS = 60
local RING_LIMIT = 256

-- Enum fechado: espelho do ACClientSignals (mesma versao). Sinal fora daqui e lote rejeitado.
local SIGNALS: { [string]: boolean } = {
	["G-01"] = true, ["G-02"] = true, ["G-03"] = true, ["G-04"] = true,
	["G-05"] = true, ["G-06"] = true, ["G-07"] = true,
	["E-01"] = true, ["E-02"] = true, ["E-03"] = true, ["E-04"] = true,
	["H-01"] = true, ["H-02"] = true, ["H-03"] = true, ["H-04"] = true,
	["P-01"] = true, ["P-02"] = true, ["P-03"] = true, ["P-05"] = true,
	["M-01"] = true, ["M-02"] = true, ["M-03"] = true,
}

local DETECTORS: { [string]: boolean } = {
	Gui = true, Executor = true, Hooks = true, Properties = true, Movement = true,
}

-- Regra do ACConfig usada como prefixo; o sinal especifico vai no detalhe.
-- (O catalogo fino de regras e da Sonia; nao inventamos regra no cliente.)
local RULE_BY_SIGNAL: { [string]: string } = {
	["G-01"] = "CLIENT_GUI", ["G-02"] = "CLIENT_GUI", ["G-03"] = "CLIENT_GUI",
	["G-04"] = "CLIENT_GUI", ["G-05"] = "CLIENT_EXECUTOR", ["G-06"] = "CLIENT_GUI",
	["G-07"] = "CLIENT_EXECUTOR",
	["E-01"] = "CLIENT_EXECUTOR", ["E-02"] = "CLIENT_EXECUTOR",
	["E-03"] = "CLIENT_EXECUTOR", ["E-04"] = "CLIENT_EXECUTOR",
	["H-01"] = "CLIENT_EXECUTOR", ["H-02"] = "CLIENT_EXECUTOR",
	["H-03"] = "CLIENT_EXECUTOR", ["H-04"] = "CLIENT_EXECUTOR",
	["P-01"] = "CLIENT_SPEED", ["P-02"] = "CLIENT_SPEED", ["P-03"] = "CLIENT_EXECUTOR",
	["P-05"] = "CLIENT_GUI",
	["M-01"] = "CLIENT_SPEED", ["M-02"] = "CLIENT_SPEED", ["M-03"] = "CLIENT_SPEED",
}

-- Confianca por sinal: teto duro 0.2 (sinal de cliente nunca e prova).
local CONFIDENCE: { [string]: number } = {
	["G-01"] = 0.15, ["G-02"] = 0.10, ["G-03"] = 0.15, ["G-04"] = 0.10,
	["G-05"] = 0.20, ["G-06"] = 0.15, ["G-07"] = 0.20,
	["E-01"] = 0.05, ["E-02"] = 0.15, ["E-03"] = 0.15, ["E-04"] = 0.10,
	["H-01"] = 0.20, ["H-02"] = 0.20, ["H-03"] = 0.10, ["H-04"] = 0.10,
	["P-01"] = 0.10, ["P-02"] = 0.10, ["P-03"] = 0.10, ["P-05"] = 0.05,
	["M-01"] = 0.10, ["M-02"] = 0.10, ["M-03"] = 0.05,
}

export type Session = {
	nonce: string,
	lastSeq: number,
	issuedAt: number,
	lastSeenAt: number,
	batches: number,
}

export type Options = {
	remote: any?,
	eventBus: any?,
	evidence: any?,
	decision: any?,
	limiter: any?,
	config: any?,
	logger: ((...any) -> ())?,
	clock: (() -> number)?,
	sessionFactory: ((Player) -> string)?,
	discover: boolean?,
}

export type Receiver = {
	_remote: any,
	_bus: any,
	_evidence: any,
	_decision: any,
	_limiter: any,
	_logger: (...any) -> (),
	_clock: () -> number,
	_sessions: { [number]: Session },
	_stats: { [string]: number },
	_ring: { any },
	_connections: { any },
	_sessionFactory: ((Player) -> string)?,

	start: (self: Receiver) -> boolean,
	stop: (self: Receiver) -> (),
	issueSession: (self: Receiver, player: Player) -> string?,
	handle: (self: Receiver, player: Player, payload: any) -> (boolean, string?),
	getCoverage: (self: Receiver, player: Player) -> string,
	getSession: (self: Receiver, player: Player) -> Session?,
	getStats: (self: Receiver) -> { [string]: number },
	drainEvents: (self: Receiver) -> { any },
}

type Limits = { [string]: number }
type Budget = { nodes: number }

local Receiver = {}
Receiver.__index = Receiver

-- ── Utilidades de validacao ──────────────────────────────────

local function isInteger(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number" and math.isfinite(value) and value == math.floor(value) and value >= minimum and value <= maximum
end

local function isPlainTable(value: any): boolean
	return type(value) == "table" and getmetatable(value) == nil
end

local function countKeys(value: { [any]: any }): number
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count
end

-- Copia apenas primitivos, com tetos de profundidade/chaves/string. Rejeita
-- Instance, funcao, thread, userdata, NaN/inf, metatable e tabela mista.
local function copyBounded(value: any, depth: number, budget: Budget, limits: Limits): (any?, string?)
	if depth > (limits.maxDepth or 4) then
		return nil, "profundidade"
	end
	budget.nodes -= 1
	if budget.nodes < 0 then
		return nil, "tamanho"
	end

	local valueType = type(value)
	if valueType == "boolean" then
		return value, nil
	elseif valueType == "number" then
		if not math.isfinite(value) then
			return nil, "numero"
		end
		return value, nil
	elseif valueType == "string" then
		if utf8.len(value) == nil then
			return nil, "utf8"
		end
		if #value > (limits.maxString or 256) then
			return nil, "string"
		end
		return value, nil
	end
	if valueType ~= "table" then
		return nil, "tipo:" .. valueType
	end
	if getmetatable(value) ~= nil then
		return nil, "metatable"
	end

	local source = value :: { [any]: any }
	local keys: { any } = {}
	for key in pairs(source) do
		table.insert(keys, key)
	end
	if #keys > (limits.maxKeys or 32) then
		return nil, "chaves"
	end

	local out: { [any]: any } = {}
	local numeric = 0
	for _, key in keys do
		local keyType = type(key)
		if keyType == "number" then
			if not isInteger(key, 1, limits.maxArray or 32) then
				return nil, "indice"
			end
			numeric += 1
		elseif keyType == "string" then
			if utf8.len(key) == nil or #key > (limits.maxKeyLength or 64) then
				return nil, "chave"
			end
		else
			return nil, "tipo-chave"
		end
		local child, reason = copyBounded(source[key], depth + 1, budget, limits)
		if child == nil and reason ~= nil then
			return nil, reason
		end
		out[key] = child
	end
	if numeric > 0 and numeric ~= #keys then
		return nil, "array-misto"
	end
	return out, nil
end

-- Estimativa de bytes quando ACEvidence nao esta disponivel (conservadora).
local function estimateSize(value: any, depth: number): number
	if depth > 8 then
		return 8
	end
	local valueType = type(value)
	if valueType == "string" then
		return #value + 2
	elseif valueType == "number" then
		return 12
	elseif valueType == "boolean" then
		return 5
	elseif valueType == "table" then
		local total = 2
		for key, child in pairs(value) do
			total += estimateSize(key, depth + 1) + estimateSize(child, depth + 1) + 2
			if total > MAX_BATCH_BYTES * 2 then
				return total
			end
		end
		return total
	end
	return 8
end

local function serverTime(): number?
	local ok, value = pcall(function()
		return (game:GetService("Workspace") :: any):GetServerTimeNow()
	end)
	if ok and type(value) == "number" and math.isfinite(value) then
		return value
	end
	return nil
end

-- ── Normalizacao do evento e do lote ─────────────────────────

local EVENT_KEYS: { [string]: boolean } = { s = true, t = true, st = true, d = true, c = true }
local BATCH_KEYS: { [string]: boolean } = {
	v = true, ver = true, seq = true, nonce = true, mac = true,
	t0 = true, st0 = true, dropped = true, samples = true, events = true,
}
local EVENT_LIMITS: Limits = { maxDepth = 3, maxKeys = 16, maxArray = 16, maxString = 96, maxKeyLength = 32 }

local function normalizeEvent(raw: any): (any?, string?)
	if not isPlainTable(raw) then
		return nil, "evento"
	end
	for key in pairs(raw) do
		if not EVENT_KEYS[key] then
			return nil, "evento-chave"
		end
	end
	if type(raw.s) ~= "string" or not SIGNALS[raw.s] then
		return nil, "sinal"
	end
	if type(raw.t) ~= "number" or not math.isfinite(raw.t) or raw.t < 0 or raw.t > 1e9 then
		return nil, "t"
	end
	if type(raw.st) ~= "number" or not math.isfinite(raw.st) or raw.st < 0 or raw.st > 1e9 then
		return nil, "st"
	end
	local budget: Budget = { nodes = 128 }
	local rawDetail = if raw.d == nil then {} else raw.d
	local rawContext = if raw.c == nil then {} else raw.c
	local detail, detailReason = copyBounded(rawDetail, 0, budget, EVENT_LIMITS)
	if detail == nil then
		return nil, "d:" .. tostring(detailReason)
	end
	local context, contextReason = copyBounded(rawContext, 0, budget, EVENT_LIMITS)
	if context == nil then
		return nil, "c:" .. tostring(contextReason)
	end
	return { s = raw.s, t = raw.t, st = raw.st, d = detail, c = context }, nil
end

local function normalizeBatch(raw: any, nonce: string, evidence: any): (any?, string?)
	if not isPlainTable(raw) then
		return nil, "lote"
	end
	for key in pairs(raw) do
		if not BATCH_KEYS[key] then
			return nil, "lote-chave"
		end
	end
	if raw.v ~= SCHEMA_VERSION then
		return nil, "schema"
	end
	if raw.ver ~= SIGNALS_VERSION then
		return nil, "versao"
	end
	if not isInteger(raw.seq, 1, 1e9) then
		return nil, "seq"
	end
	if type(raw.nonce) ~= "string" or raw.nonce ~= nonce then
		return nil, "nonce"
	end
	if type(raw.mac) ~= "string" or #raw.mac > 32 then
		return nil, "mac"
	end
	if raw.mac ~= "" and string.match(raw.mac, "^[%x]+$") == nil then
		return nil, "mac"
	end
	if type(raw.t0) ~= "number" or not math.isfinite(raw.t0) or raw.t0 < 0 or raw.t0 > 1e9 then
		return nil, "t0"
	end
	if type(raw.st0) ~= "number" or not math.isfinite(raw.st0) or raw.st0 < 0 or raw.st0 > 1e9 then
		return nil, "st0"
	end
	if not isInteger(raw.dropped, 0, MAX_DROPPED) then
		return nil, "dropped"
	end

	local rawSamples = raw.samples
	if not isPlainTable(rawSamples) then
		return nil, "samples"
	end
	local sampleCount = countKeys(rawSamples)
	if sampleCount > 8 then
		return nil, "samples-cardinalidade"
	end
	local samples: { [string]: number } = {}
	for key, value in pairs(rawSamples) do
		if type(key) ~= "string" or not DETECTORS[key] then
			return nil, "samples-chave"
		end
		if not isInteger(value, 0, 1e9) then
			return nil, "samples-valor"
		end
		samples[key] = value
	end

	local rawEvents = raw.events
	if not isPlainTable(rawEvents) then
		return nil, "events"
	end
	local eventCount = 0
	for key in pairs(rawEvents) do
		if type(key) ~= "number" or key ~= math.floor(key) or key < 1 then
			return nil, "events-indice"
		end
		eventCount += 1
	end
	if eventCount > MAX_EVENTS then
		return nil, "events-demais"
	end
	if eventCount ~= #rawEvents then
		return nil, "events-buraco"
	end
	local events: { any } = {}
	for index = 1, eventCount do
		local event, reason = normalizeEvent(rawEvents[index])
		if event == nil then
			return nil, ("evento%d:%s"):format(index, tostring(reason))
		end
		events[index] = event
	end

	local normalized: any = {
		v = SCHEMA_VERSION,
		ver = SIGNALS_VERSION,
		seq = raw.seq,
		nonce = nonce,
		mac = raw.mac,
		t0 = raw.t0,
		st0 = raw.st0,
		dropped = raw.dropped,
		samples = samples,
		events = events,
	}

	local size: number
	if type(evidence) == "table" and type(evidence.SizeOf) == "function" then
		local ok, result = pcall(evidence.SizeOf, normalized)
		if not ok or type(result) ~= "number" then
			return nil, "tamanho-calculo"
		end
		size = result
	else
		size = estimateSize(normalized, 0)
	end
	if size > MAX_BATCH_BYTES then
		return nil, "tamanho"
	end

	if raw.mac ~= "" then
		if type(evidence) ~= "table" or type(evidence.Serialize) ~= "function" or type(evidence.Hash) ~= "function" then
			return nil, "mac-sem-evidencia"
		end
		local unsigned = table.clone(normalized)
		unsigned.mac = nil
		local expected = evidence.Hash(evidence.Serialize(unsigned) .. nonce)
		if expected ~= raw.mac then
			return nil, "mac"
		end
	end

	return normalized, nil
end

-- ── Evidencia e encaminhamento ──────────────────────────────

local function describeSignal(event: any): string
	return tostring(event.ruleId or event.s or "?")
end

function Receiver._toEvidence(self: Receiver, player: Player, batch: any, event: any): any
	local ruleId = RULE_BY_SIGNAL[event.s] or "CLIENT_EXECUTOR"
	local confidence = math.min(0.2, CONFIDENCE[event.s] or 0.1)
	local detail = {
		sinal = event.s,
		detalhe = event.d,
		contexto = event.c,
		lote = batch.seq,
		macVerificado = batch.mac ~= "",
	}
	local spec = {
		timestamp = os.time(),
		userId = player.UserId,
		category = "ClientAdvisory",
		source = "ACSignalReceiver",
		ruleId = ruleId,
		severity = "info",
		confidence = confidence,
		data = detail,
		ruleVersion = SIGNALS_VERSION,
	}
	if type(self._evidence) == "table" and type(self._evidence.New) == "function" then
		local ok, result = pcall(self._evidence.New, spec)
		if ok and type(result) == "table" then
			return result
		end
		self._logger("[ACSignalReceiver] ACEvidence.New falhou: " .. tostring(result))
	end
	-- Fallback minimo: o barramento exige apenas category.
	return {
		category = "ClientAdvisory",
		userId = player.UserId,
		ruleId = ruleId,
		severity = "info",
		confidence = confidence,
		source = "ACSignalReceiver",
		ruleVersion = SIGNALS_VERSION,
		data = detail,
	}
end

function Receiver._publish(self: Receiver, event: any): ()
	if type(self._bus) == "table" and type(self._bus.Publish) == "function" then
		local ok, err = pcall(function()
			self._bus:Publish(event)
		end)
		if ok then
			self._stats.publicados += 1
			return
		end
		self._logger("[ACSignalReceiver] ACEventBus falhou: " .. tostring(err))
	end
	table.insert(self._ring, event)
	if #self._ring > RING_LIMIT then
		table.remove(self._ring, 1)
	end
	self._logger("[ACSignalReceiver] " .. describeSignal(event) .. " sem barramento")
end

-- Encaminha para a decisao e IGNORA o veredito: nenhuma acao nasce aqui.
function Receiver._forward(self: Receiver, event: any): ()
	local target = self._decision
	if target == nil then
		return
	end
	local ok, err = pcall(function()
		if type(target) == "function" then
			target(event)
		elseif type(target.Observe) == "function" then
			target:Observe(event, self._clock())
		end
	end)
	if not ok then
		self._logger("[ACSignalReceiver] decisao falhou: " .. tostring(err))
	end
end

-- ── Sessoes ────────────────────────────────────────────────

-- Roblox: math.random usa inteiros de 32 bits com sinal; 0xFFFFFFFF vira -1
-- e o intervalo fica vazio. Gera 16 bits por chamada (sempre valido): 8 x 4 hex.
local function newNonce(): string
	local parts: { string } = {}
	for index = 1, 8 do
		parts[index] = string.format("%04x", math.random(0, 0xFFFF))
	end
	return table.concat(parts)
end

local function pushEvent(self: Receiver, player: Player, batch: any, event: any): ()
	local evidence = Receiver._toEvidence(self, player, batch, event)
	Receiver._publish(self, evidence)
	Receiver._forward(self, evidence)
end

-- ── Construtor ──────────────────────────────────────────────

function Receiver.new(options: Options?): Receiver
	local opts: Options = options or {}
	local self = setmetatable({}, Receiver) :: any
	self._remote = opts.remote
	self._bus = opts.eventBus
	self._evidence = opts.evidence
	self._decision = opts.decision
	self._logger = opts.logger or warn
	self._clock = opts.clock or os.clock
	self._sessionFactory = opts.sessionFactory
	self._sessions = {}
	self._stats = { aceitos = 0, rejeitados = 0, rateLimit = 0, hello = 0, publicados = 0 }
	self._ring = {}
	self._connections = {}
	self._limiter = opts.limiter or ACRateLimiter.new({
		-- Teto do servidor ~= 2x o orcamento do cliente (4 lotes/min sustentados).
		default = { burst = 6, perSecond = 0.2 },
		global = { burst = 12, perSecond = 0.5 },
		clock = self._clock,
	})
	self._limiter.setChannel("AntiCheatReport", 6, 0.2)

	if opts.discover ~= false then
		if self._bus == nil or self._evidence == nil then
			local root: Instance? = script
			while root ~= nil and root.Name ~= "AntiCheat" do
				root = root.Parent
			end
			local function find(name: string): ModuleScript?
				if not root then
					return nil
				end
				for _, descendant in ipairs(root:GetDescendants()) do
					if descendant:IsA("ModuleScript") and descendant.Name == name then
						return descendant
					end
				end
				return nil
			end
			if self._bus == nil then
				local module = find("ACEventBus")
				if module then
					local ok, result = pcall(require, module)
					self._bus = if ok then result else nil
				end
			end
			if self._evidence == nil then
				local module = find("ACEvidence")
				if module then
					local ok, result = pcall(require, module)
					self._evidence = if ok then result else nil
				end
			end
		end
	end

	return self
end

-- ── Ciclo de vida ─────────────────────────────────────────

local function ensureRemote(): RemoteEvent?
	local folder = ReplicatedStorage:FindFirstChild(REMOTE_FOLDER)
	if folder then
		local existing = folder:FindFirstChild(REMOTE_NAME)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end
	end
	local found = ReplicatedStorage:FindFirstChild(REMOTE_NAME, true)
	if found and found:IsA("RemoteEvent") then
		return found
	end
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = REMOTE_FOLDER
		folder.Parent = ReplicatedStorage
	end
	local remote = folder:FindFirstChild(REMOTE_NAME)
	if remote == nil then
		remote = Instance.new("RemoteEvent")
		remote.Name = REMOTE_NAME
		remote.Parent = folder
	end
	return if remote and remote:IsA("RemoteEvent") then remote else nil
end

function Receiver.issueSession(self: Receiver, player: Player): string?
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil
	end
	local nonce = if self._sessionFactory then self._sessionFactory(player) else newNonce()
	local session: Session = {
		nonce = nonce,
		lastSeq = 0,
		issuedAt = os.time(),
		lastSeenAt = 0,
		batches = 0,
	}
	self._sessions[player.UserId] = session
	if self._remote then
		local ok, err = pcall(function()
			self._remote:FireClient(player, {
				kind = "session",
				v = SCHEMA_VERSION,
				ver = SIGNALS_VERSION,
				nonce = nonce,
				issuedAt = session.issuedAt,
			})
		end)
		if not ok then
			self._logger("[ACSignalReceiver] FireClient falhou: " .. tostring(err))
		end
	end
	return nonce
end

function Receiver.handle(self: Receiver, player: Player, payload: any): (boolean, string?)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false, "jogador"
	end

	-- Hello: pedido de sessao (o cliente pode iniciar antes do FireClient).
	if isPlainTable(payload) and payload.hello == true then
		if payload.v ~= SCHEMA_VERSION or payload.ver ~= SIGNALS_VERSION then
			return false, "hello-versao"
		end
		local allowed = 0
		for key in pairs(payload) do
			if key ~= "v" and key ~= "ver" and key ~= "hello" then
				return false, "hello-chave"
			end
			allowed += 1
		end
		if allowed ~= 3 then
			return false, "hello-campos"
		end
		if not self._limiter.consume(player, "AntiCheatReport", 1) then
			self._stats.rateLimit += 1
			return false, "rate"
		end
		self:issueSession(player)
		self._stats.hello += 1
		return true, nil
	end

	if not self._limiter.consume(player, "AntiCheatReport", 1) then
		self._stats.rateLimit += 1
		return false, "rate"
	end

	local session = self._sessions[player.UserId]
	if session == nil then
		return false, "sem-sessao"
	end

	local batch, reason = normalizeBatch(payload, session.nonce, self._evidence)
	if batch == nil then
		self._stats.rejeitados += 1
		return false, reason
	end
	if batch.seq <= session.lastSeq then
		return false, "seq"
	end
	local now = serverTime()
	if now ~= nil and math.abs(batch.st0 - now) > CLOCK_TOLERANCE then
		return false, "relogio"
	end
	session.lastSeq = batch.seq
	session.batches += 1
	session.lastSeenAt = self._clock()

	for _, event in ipairs(batch.events) do
		pushEvent(self, player, batch, event)
	end
	self._stats.aceitos += 1
	return true, nil
end

function Receiver.start(self: Receiver): boolean
	if self._remote == nil then
		local remote = ensureRemote()
		if remote == nil then
			self._logger("[ACSignalReceiver] AntiCheatReport indisponivel")
			return false
		end
		self._remote = remote
	end
	local remote = self._remote
	local connection = remote.OnServerEvent:Connect(function(player: Player, payload: any)
		self:handle(player, payload)
	end)
	table.insert(self._connections, connection)
	table.insert(self._connections, Players.PlayerAdded:Connect(function(player: Player)
		self:issueSession(player)
	end))
	table.insert(self._connections, Players.PlayerRemoving:Connect(function(player: Player)
		self._sessions[player.UserId] = nil
		self._limiter.cleanup(player)
	end))
	for _, player in Players:GetPlayers() do
		self:issueSession(player)
	end
	return true
end

function Receiver.stop(self: Receiver): ()
	for _, connection in self._connections do
		if connection and connection.Disconnect then
			connection:Disconnect()
		end
	end
	table.clear(self._connections)
	table.clear(self._sessions)
end

function Receiver.getCoverage(self: Receiver, player: Player): string
	local session = self._sessions[player.UserId]
	if session == nil then
		return "unknown"
	end
	if session.lastSeenAt > 0 and (self._clock() - session.lastSeenAt) <= SILENCE_SECONDS then
		return "active"
	end
	return "silent"
end

function Receiver.getSession(self: Receiver, player: Player): Session?
	return self._sessions[player.UserId]
end

function Receiver.getStats(self: Receiver): { [string]: number }
	return table.clone(self._stats)
end

function Receiver.drainEvents(self: Receiver): { any }
	local events = self._ring
	self._ring = {}
	return events
end

return Receiver
