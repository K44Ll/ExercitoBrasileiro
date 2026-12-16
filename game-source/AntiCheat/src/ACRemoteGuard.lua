--!strict
--[[
	ACRemoteGuard - portão de entrada dos remotes (L1 do anti-cheat).

	Função: ser o único dono de OnServerEvent/OnServerInvoke dos remotes
	registrados, aplicando schema por argumento, rate limit e contexto antes
	do handler. Em modo sombra (enforce = false) só registra evidência e
	deixa a chamada original passar.

	API pública:
	  local guard = ACRemoteGuard.new(options)
	  local reg   = guard:register("acs.damage", schema)
	  local safe  = reg:wrap(handler)      -- ou guard:wrap("acs.damage", handler)
	  reg:attach()                        -- ou guard:attachAll() / guard:start()
	  guard:setEnforce("acs.damage", true)
	  guard:drainEvents()                 -- eventos locais (debug/teste)

	Ordem de load (staging):
	  1. ACValidate
	  2. ACRateLimiter
	  3. ACEventBus (opcional; o guard descobre no new(), então o bus precisa
	     existir na árvore antes do bootstrap do guard, não antes do require)
	  4. ACRemoteGuard
	  ACEvidence é opcional: o guard só usa ACEvidence.Sanitize no detalhe
	  da evidência e nunca persiste nada.
	  Sem bus/evidência, cai num emissor local (ring buffer + logger).

	Contrato do sink (ACEventBus/ACEvidence):
	  função (event) -> () OU tabela com método de publicação.
	  Métodos capitalizados são chamados com `:` (ex.: bus:Publish(event),
	  convenção do ACEventBus); minúsculos com `.` (ex.: sink.publish(event)).
	Evento no formato SecurityEvent da Arquitetura do Anti-Cheat
	(level N1, trust 0.5, redacted = true, source "ACRemoteGuard").
]]

local Players = game:GetService("Players")

-- require por caminho de staging (irmãos em src/). `any` evita depender do
-- tipo exato da hierarquia enquanto os módulos não estão no DataModel.
local parent: any = script.Parent
local ACRateLimiter = require(parent.ACRateLimiter) :: any

local RING_LIMIT = 256
local EMIT_WINDOW = 5 -- dedup por (jogador, remote, motivo)
local BUDGET_WINDOW = 60 -- orçamento de eventos por jogador
local BUDGET_MAX = 20
local PING_SPEED = 35 -- studs/s de referência para tolerância de distância

type Validator = (value: unknown, ctx: { player: Player?, depth: number? }?) -> (boolean, any)
type Packed = { n: number, [number]: any }
type Handler = (Player, ...any) -> any
type Rate = { burst: number, perSecond: number }

type Limiter = {
	consume: (Player, string, number?) -> (boolean, number),
	setChannel: (string, number, number) -> (),
	cleanup: (Player) -> (),
	reset: () -> (),
	snapshot: () -> { [string]: number },
}

export type Schema = {
	remote: Instance?,
	kind: "Event" | "Function"?,
	maxArgs: number?,
	args: { Validator }?,
	rate: Rate?,
	context: ((Player, Packed) -> (boolean, string?))?,
	enforce: boolean?,
	ruleId: string?,
	category: string?,
}

export type Options = {
	enforce: boolean?,
	configVersion: string?,
	sessionId: string?,
	eventBus: any?,
	evidence: any?,
	limiter: Limiter?,
	discover: boolean?,
	logger: ((...any) -> ())?,
	defaultRate: Rate?,
	globalRate: Rate?,
}

type Spec = {
	name: string,
	remote: Instance?,
	kind: "Event" | "Function",
	maxArgs: number,
	args: { Validator },
	rate: Rate,
	context: ((Player, Packed) -> (boolean, string?))?,
	enforce: boolean,
	ruleId: string,
	category: string,
	handler: Handler?,
	attached: boolean?,
}

type SecurityEvent = {
	id: string,
	timestamp: number,
	sessionId: string,
	userId: number,
	category: string,
	ruleId: string,
	level: string,
	trust: number,
	summary: string,
	evidence: { [string]: string | number | boolean },
	redacted: boolean,
	source: string,
	configVersion: string,
}

type EmitState = { windowStart: number, suppressed: number }
type Budget = { windowStart: number, count: number }

type ContextModule = {
	alive: (Player) -> (boolean, string?),
	near: (Player, Instance | Vector3, number) -> (boolean, string?),
	hasTool: (Player, string) -> (boolean, string?),
	patente: (Player) -> string?,
	teamName: (Player) -> string?,
	teamIn: (Player, { [string]: boolean }) -> (boolean, string?),
	attribute: (Player, string) -> any,
}

export type Registration = {
	name: string,
	wrap: (handler: Handler) -> Handler,
	attach: () -> RBXScriptConnection?,
	setEnforce: (enabled: boolean) -> (),
}

export type Guard = {
	_specs: { [string]: Spec },
	_limiter: Limiter,
	_emitters: { (any) -> () },
	_ring: { any },
	_emitState: { [string]: EmitState },
	_budget: { [string]: Budget },
	_connections: { RBXScriptConnection },
	_playerRemoving: RBXScriptConnection?,
	_enabled: boolean,
	_defaultEnforce: boolean,
	_configVersion: string,
	_sessionId: string,
	_seq: number,
	_logger: (...any) -> (),
	_evidence: any,

	register: (self: Guard, remoteName: string, schema: Schema) -> Registration,
	wrap: (self: Guard, remoteName: string, handler: Handler) -> Handler,
	attach: (self: Guard, remoteName: string) -> RBXScriptConnection?,
	attachAll: (self: Guard) -> (),
	start: (self: Guard) -> (),
	stop: (self: Guard) -> (),
	setEnforce: (self: Guard, remoteName: string, enabled: boolean) -> (),
	setEnabled: (self: Guard, enabled: boolean) -> (),
	drainEvents: (self: Guard) -> { any },
	Context: ContextModule,
}

local Guard = {}
(Guard :: any).__index = Guard

-- ── Utilidades ───────────────────────────────────────────────

local function truncate(value: string, limit: number): string
	if #value <= limit then
		return value
	end
	return string.sub(value, 1, limit) .. "..."
end

-- Resumo seguro de um argumento para evidência: nunca serializa o valor bruto.
local function describe(value: any): string
	local kind = typeof(value)
	if value == nil then
		return "nil"
	end
	if kind == "boolean" then
		return tostring(value)
	end
	if kind == "number" then
		if not math.isfinite(value) then
			return "number:nao-finito"
		end
		return "number:" .. tostring(value)
	end
	if kind == "string" then
		return "string#" .. #value .. ":" .. truncate(value, 40)
	end
	if kind == "Vector3" then
		if math.isfinite(value.X) and math.isfinite(value.Y) and math.isfinite(value.Z) then
			return ("Vector3(%.1f,%.1f,%.1f)"):format(value.X, value.Y, value.Z)
		end
		return "Vector3:nao-finito"
	end
	if kind == "CFrame" then
		local position = value.Position
		if math.isfinite(position.X) and math.isfinite(position.Y) and math.isfinite(position.Z) then
			return ("CFrame(%.1f,%.1f,%.1f)"):format(position.X, position.Y, position.Z)
		end
		return "CFrame:nao-finito"
	end
	if kind == "Instance" then
		return value.ClassName .. ":" .. truncate(value:GetFullName(), 80)
	end
	if kind == "table" then
		local count = 0
		for _ in next, value do
			count += 1
			if count >= 8 then
				break
			end
		end
		return "table#~" .. count
	end
	return kind
end

local function validateRate(rate: Rate, label: string)
	assert(
		type(rate) == "table"
			and type(rate.burst) == "number"
			and math.isfinite(rate.burst)
			and rate.burst > 0
			and type(rate.perSecond) == "number"
			and math.isfinite(rate.perSecond)
			and rate.perSecond > 0,
		"ACRemoteGuard: rate invalido em " .. label
	)
end

-- ── Descoberta opcional de sinks (ACEventBus / ACEvidenceStore) ──

local function findAnticheatRoot(): Instance?
	local node: Instance? = script
	while node ~= nil do
		if node.Name == "AntiCheat" then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function findModule(root: Instance?, name: string): ModuleScript?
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

local function tryRequire(module: ModuleScript?): any
	if not module then
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok then
		warn("[ACRemoteGuard] falha ao carregar " .. module:GetFullName() .. ": " .. tostring(result))
		return nil
	end
	return result
end

local function discoverSinks(): { eventBus: any, evidence: any }
	local root = findAnticheatRoot()
	local function find(name: string): ModuleScript?
		-- caminho de staging: irmão em src/; instalação: descendente de AntiCheat
		return findModule(script.Parent, name) or findModule(root, name)
	end
	return {
		eventBus = tryRequire(find("ACEventBus")),
		evidence = tryRequire(find("ACEvidence") or find("ACEvidenceStore")),
	}
end

-- Aceita função ou tabela com método de publicação conhecido.
-- Capitalizado = método com self (bus:Publish); minúsculo = função solta.
local function toEmitter(sink: any): ((any) -> ())?
	if sink == nil then
		return nil
	end
	if type(sink) == "function" then
		return sink
	end
	if type(sink) == "table" then
		if type(sink.Publish) == "function" then
			return function(event)
				sink:Publish(event)
			end
		end
		if type(sink.publish) == "function" then
			return function(event)
				sink.publish(event)
			end
		end
		if type(sink.Emit) == "function" then
			return function(event)
				sink:Emit(event)
			end
		end
		if type(sink.emit) == "function" then
			return function(event)
				sink.emit(event)
			end
		end
		if type(sink.Record) == "function" then
			return function(event)
				sink:Record(event)
			end
		end
		if type(sink.record) == "function" then
			return function(event)
				sink.record(event)
			end
		end
		if type(sink.Push) == "function" then
			return function(event)
				sink:Push(event)
			end
		end
		if type(sink.push) == "function" then
			return function(event)
				sink.push(event)
			end
		end
	end
	return nil
end

local function addEmitter(self: Guard, sink: any)
	local emitter = toEmitter(sink)
	if emitter then
		table.insert(self._emitters, emitter)
	end
end

-- ── Contexto reutilizável ────────────────────────────────────

local Context = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root :: BasePart
	end
	return nil
end

function Context.alive(player: Player): (boolean, string?)
	local character = player.Character
	if not character then
		return false, "dead"
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "dead"
	end
	return true, nil
end

-- ping em segundos; pcall porque a disponibilidade varia entre cliente/servidor
local function pingSeconds(player: Player): number
	local ok, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	if not ok or type(ping) ~= "number" or not math.isfinite(ping) or ping < 0 then
		return 0
	end
	return math.min(ping, 1)
end

-- Distância com tolerância de latência: ping (ida e volta) * velocidade * 2.
function Context.near(player: Player, target: Instance | Vector3, maxStuds: number): (boolean, string?)
	assert(type(maxStuds) == "number" and math.isfinite(maxStuds) and maxStuds >= 0, "Context.near: limite invalido")
	local root = rootOf(player)
	if not root then
		return false, "no-root"
	end

	local position: Vector3
	if typeof(target) == "Vector3" then
		position = target :: Vector3
	elseif typeof(target) == "Instance" then
		local instance = target :: Instance
		if instance:IsA("BasePart") then
			position = (instance :: BasePart).Position
		elseif instance:IsA("Model") then
			position = (instance :: Model):GetPivot().Position
		elseif instance:IsA("Player") then
			local targetRoot = rootOf(instance :: Player)
			if not targetRoot then
				return false, "target-no-root"
			end
			position = targetRoot.Position
		else
			return false, "target-invalido"
		end
	else
		return false, "target-invalido"
	end

	if not (math.isfinite(position.X) and math.isfinite(position.Y) and math.isfinite(position.Z)) then
		return false, "target-nao-finito"
	end

	local tolerance = pingSeconds(player) * PING_SPEED * 2
	if (root.Position - position).Magnitude > maxStuds + tolerance then
		return false, "distance"
	end
	return true, nil
end

function Context.hasTool(player: Player, toolName: string): (boolean, string?)
	local character = player.Character
	if character and character:FindFirstChild(toolName) then
		return true, nil
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack and backpack:FindFirstChild(toolName) then
		return true, nil
	end
	return false, "no-tool"
end

function Context.patente(player: Player): string?
	local leaderstats = player:FindFirstChild("leaderstats")
	local patente = leaderstats and leaderstats:FindFirstChild("Patente")
	if patente and patente:IsA("StringValue") then
		return (patente :: StringValue).Value
	end
	return nil
end

function Context.teamName(player: Player): string?
	local team = player.Team
	return if team then team.Name else nil
end

function Context.teamIn(player: Player, allowed: { [string]: boolean }): (boolean, string?)
	local name = Context.teamName(player) or ""
	if not allowed[name] then
		return false, "team"
	end
	return true, nil
end

function Context.attribute(player: Player, name: string): any
	return player:GetAttribute(name)
end

-- ── Triagem e evidência ─────────────────────────────────────

local EVIDENCE_LIMITS = {
	maxBytes = 1024,
	maxDepth = 2,
	maxKeys = 16,
	maxArray = 8,
	maxString = 120,
	maxKeyLength = 32,
}

-- Se o ACEvidence estiver disponível, sanitiza o detalhe com ele
-- (defesa em profundidade; o guard já trunca tudo).
local function sanitizeEvidence(evidenceModule: any, detail: { [string]: any }): any
	if type(evidenceModule) == "table" and type(evidenceModule.Sanitize) == "function" then
		local ok, result = pcall(evidenceModule.Sanitize, detail, EVIDENCE_LIMITS)
		if ok and type(result) == "table" then
			return result
		end
	end
	return detail
end

local function screen(self: Guard, spec: Spec, player: Player, raw: Packed): (boolean, Packed?, string?)
	-- O primeiro parâmetro é sempre o Player real, preenchido pela engine.
	if typeof(player) ~= "Instance" or not (player :: Instance):IsA("Player") then
		return false, nil, "not-player"
	end
	local p = player :: Player

	if raw.n > spec.maxArgs then
		return false, nil, "arity"
	end

	local allowed, retryAfter = self._limiter.consume(p, spec.name, 1)
	if not allowed then
		return false, nil, ("rate:%.2f"):format(retryAfter)
	end

	local clean: Packed = { n = 0 }
	local ctx = { player = p }
	for index, validator in ipairs(spec.args) do
		-- validador com erro conta como rejeição (fail-closed)
		local okCall, passed, result = pcall(validator, raw[index], ctx)
		if not okCall or not passed then
			return false, nil, ("arg%d:%s"):format(index, if okCall then tostring(result) else "validator-error")
		end
		clean[index] = result
	end
	clean.n = #spec.args

	local contextCheck = spec.context
	if contextCheck then
		local okCall, passed, reason = pcall(contextCheck, p, clean)
		if not okCall or not passed then
			return false, nil, if okCall then (reason or "context") else "context-error"
		end
	end

	return true, clean, nil
end

local function shouldEmit(self: Guard, player: Player, key: string): boolean
	local now = os.clock()
	local state = self._emitState[key]
	if state == nil then
		self._emitState[key] = { windowStart = now, suppressed = 0 }
	elseif now - state.windowStart < EMIT_WINDOW then
		state.suppressed += 1
		return false
	else
		state.windowStart = now
		state.suppressed = 0
	end

	local budgetKey = tostring(player.UserId)
	local budget = self._budget[budgetKey]
	if budget == nil or now - budget.windowStart >= BUDGET_WINDOW then
		budget = { windowStart = now, count = 0 }
		self._budget[budgetKey] = budget
	end
	local active = budget :: Budget
	if active.count >= BUDGET_MAX then
		return false
	end
	active.count += 1
	return true
end

local function record(self: Guard, spec: Spec, player: Player, reason: string, raw: Packed)
	local p = player :: Player
	local key = ("%d:%s:%s"):format(p.UserId, spec.name, reason)
	if not shouldEmit(self, p, key) then
		return
	end

	self._seq += 1
	local detail: { [string]: any } = {
		remote = spec.name,
		reason = truncate(reason, 80),
		argc = raw.n,
		enforced = spec.enforce,
	}
	for index = 1, math.min(raw.n, 4) do
		detail["arg" .. index] = truncate(describe(raw[index]), 90)
	end
	local evidence = sanitizeEvidence(self._evidence, detail) :: { [string]: string | number | boolean }

	local event: SecurityEvent = {
		id = ("%d-%d-%d"):format(p.UserId, os.time(), self._seq),
		timestamp = os.time(),
		sessionId = self._sessionId,
		userId = p.UserId,
		category = spec.category,
		ruleId = spec.ruleId,
		level = "N1",
		trust = 0.5,
		summary = ("remote %s rejeitado: %s"):format(spec.name, truncate(reason, 60)),
		evidence = evidence,
		redacted = true,
		source = "ACRemoteGuard",
		configVersion = self._configVersion,
	}

	table.insert(self._ring, event)
	if #self._ring > RING_LIMIT then
		table.remove(self._ring, 1)
	end

	for _, emitter in self._emitters do
		local ok, err = pcall(emitter, event)
		if not ok then
			self._logger("[ACRemoteGuard] sink falhou: " .. tostring(err))
		end
	end
end

-- ── Construtor ──────────────────────────────────────────────

function Guard.new(options: Options?): Guard
	local opts: Options = options or {}
	local self = setmetatable({}, Guard) :: any
	self._specs = {}
	self._limiter = opts.limiter or ACRateLimiter.new({
		default = opts.defaultRate or { burst = 20, perSecond = 10 },
		global = opts.globalRate or { burst = 60, perSecond = 30 },
	})
	self._emitters = {}
	self._ring = {}
	self._emitState = {}
	self._budget = {}
	self._connections = {}
	self._playerRemoving = nil
	self._enabled = true
	self._defaultEnforce = opts.enforce == true
	self._configVersion = opts.configVersion or "ac-1"
	self._sessionId = opts.sessionId or "staging"
	self._seq = 0
	self._logger = opts.logger or warn

	local eventBus = opts.eventBus
	local evidence = opts.evidence
	if opts.discover ~= false then
		local discovered = discoverSinks()
		eventBus = eventBus or discovered.eventBus
		evidence = evidence or discovered.evidence
	end
	self._evidence = evidence
	addEmitter(self, eventBus)
	addEmitter(self, evidence)
	if #self._emitters == 0 then
		-- Fallback de staging: ring buffer + log, sem serviço externo.
		table.insert(self._emitters, function(event)
			self._logger("[ACRemoteGuard] " .. event.ruleId .. " " .. event.summary)
		end)
	end

	return self :: Guard
end

-- ── Registro ────────────────────────────────────────────────

function Guard.register(self: Guard, remoteName: string, schema: Schema): Registration
	assert(type(remoteName) == "string" and #remoteName > 0 and #remoteName <= 120, "ACRemoteGuard: nome de remote invalido")
	assert(self._specs[remoteName] == nil, "ACRemoteGuard: remote ja registrado: " .. remoteName)
	assert(type(schema) == "table", "ACRemoteGuard: schema invalido")

	local args = schema.args or {}
	local argCount = 0
	for _ in next, args do
		argCount += 1
	end
	assert(argCount == #args, "ACRemoteGuard: args com buraco; use V.optional")
	for index, validator in ipairs(args) do
		assert(type(validator) == "function", ("ACRemoteGuard: arg %d sem validador"):format(index))
	end

	local kind: "Event" | "Function" = schema.kind or "Event"
	local explicitKind = schema.kind
	local remote = schema.remote
	if remote ~= nil then
		assert(
			typeof(remote) == "Instance" and ((remote :: Instance):IsA("RemoteEvent") or (remote :: Instance):IsA("RemoteFunction")),
			"ACRemoteGuard: remote deve ser RemoteEvent ou RemoteFunction"
		)
		local instance = remote :: Instance
		if instance:IsA("RemoteEvent") then
			assert(explicitKind ~= "Function", "ACRemoteGuard: kind Function com RemoteEvent")
			kind = "Event"
		else
			assert(explicitKind ~= "Event", "ACRemoteGuard: kind Event com RemoteFunction")
			kind = "Function"
		end
	end

	local rate: Rate = schema.rate or { burst = 10, perSecond = 5 }
	validateRate(rate, "rate")
	self._limiter.setChannel(remoteName, rate.burst, rate.perSecond)

	local maxArgs = schema.maxArgs or #args
	assert(maxArgs >= #args, "ACRemoteGuard: maxArgs menor que o numero de validadores")

	local enforce = self._defaultEnforce
	if schema.enforce ~= nil then
		enforce = schema.enforce
	end

	local spec: Spec = {
		name = remoteName,
		remote = remote,
		kind = kind,
		maxArgs = maxArgs,
		args = args,
		rate = rate,
		context = schema.context,
		enforce = enforce,
		ruleId = schema.ruleId or ("REMOTE_" .. string.upper((string.gsub(remoteName, "[^%w]", "_")))),
		category = schema.category or "Remote",
		handler = nil,
		attached = false,
	}
	self._specs[remoteName] = spec

	return {
		name = remoteName,
		wrap = function(handler: Handler): Handler
			return Guard.wrap(self, remoteName, handler)
		end,
		attach = function(): RBXScriptConnection?
			return Guard.attach(self, remoteName)
		end,
		setEnforce = function(enabled: boolean)
			Guard.setEnforce(self, remoteName, enabled)
		end,
	}
end

-- ── Wrapper ────────────────────────────────────────────────

function Guard.wrap(self: Guard, remoteName: string, handler: Handler): Handler
	local found = self._specs[remoteName]
	assert(found ~= nil, "ACRemoteGuard: remote nao registrado: " .. remoteName)
	assert(type(handler) == "function", "ACRemoteGuard: handler invalido")
	local spec = found :: Spec
	spec.handler = handler

	return function(player: Player, ...: any): any
		if not self._enabled then
			return handler(player, ...)
		end

		local raw: Packed = table.pack(...) :: Packed
		local allowed, clean, reason = screen(self, spec, player, raw)
		if not allowed then
			record(self, spec, player, reason or "invalid", raw)
			if spec.enforce then
				return nil
			end
			-- modo sombra: preserva o fluxo legítimo com os argumentos originais
			return handler(player, table.unpack(raw, 1, raw.n))
		end

		local sanitized = clean :: Packed
		return handler(player, table.unpack(sanitized, 1, sanitized.n))
	end
end

-- ── Conexão ────────────────────────────────────────────────

local function connectEvent(remote: RemoteEvent, safe: Handler): RBXScriptConnection
	return remote.OnServerEvent:Connect(function(player: Player, ...: any)
		safe(player, ...)
	end)
end

function Guard.attach(self: Guard, remoteName: string): RBXScriptConnection?
	local found = self._specs[remoteName]
	assert(found ~= nil, "ACRemoteGuard: remote nao registrado: " .. remoteName)
	local spec = found :: Spec
	assert(spec.remote ~= nil, "ACRemoteGuard: remote sem instância: " .. remoteName)
	assert(spec.handler ~= nil, "ACRemoteGuard: remote sem handler: " .. remoteName)
	assert(not spec.attached, "ACRemoteGuard: remote ja conectado: " .. remoteName)
	spec.attached = true

	local safe = Guard.wrap(self, remoteName, spec.handler :: Handler)
	local remote = spec.remote :: Instance
	if spec.kind == "Event" then
		local connection = connectEvent(remote :: RemoteEvent, safe)
		table.insert(self._connections, connection)
		return connection
	end
	(remote :: RemoteFunction).OnServerInvoke = safe
	return nil
end

function Guard.attachAll(self: Guard)
	for _, spec in self._specs do
		if spec.remote ~= nil and spec.handler ~= nil and not spec.attached then
			Guard.attach(self, spec.name)
		end
	end
end

-- ── Ciclo de vida ─────────────────────────────────────────

function Guard.start(self: Guard)
	if self._playerRemoving == nil then
		self._playerRemoving = Players.PlayerRemoving:Connect(function(player: Player)
			self._limiter.cleanup(player)
			self._budget[tostring(player.UserId)] = nil
			local prefix = tostring(player.UserId) .. ":"
			for key in self._emitState do
				if string.sub(key, 1, #prefix) == prefix then
					self._emitState[key] = nil
				end
			end
		end)
	end
	Guard.attachAll(self)
end

-- Desconecta os RemoteEvents. RemoteFunctions permanecem atribuídas, mas o
-- pass-through de setEnabled(false) mantém o jogo funcionando.
function Guard.stop(self: Guard)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	local playerRemoving = self._playerRemoving
	if playerRemoving then
		playerRemoving:Disconnect()
		self._playerRemoving = nil
	end
	for _, spec in self._specs do
		spec.attached = false -- permite novo start() depois
	end
end

function Guard.setEnforce(self: Guard, remoteName: string, enabled: boolean)
	local found = self._specs[remoteName]
	assert(found ~= nil, "ACRemoteGuard: remote nao registrado: " .. remoteName)
	local spec = found :: Spec
	spec.enforce = enabled
end

-- Kill switch: desligado, o wrapper chama o handler original sem validar.
function Guard.setEnabled(self: Guard, enabled: boolean)
	self._enabled = enabled
end

function Guard.drainEvents(self: Guard): { any }
	local events = self._ring
	self._ring = {}
	return events
end

Guard.Context = Context

return Guard
