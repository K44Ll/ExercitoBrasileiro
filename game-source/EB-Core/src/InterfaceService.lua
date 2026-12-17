--!strict
-- InterfaceService: autoridade do servidor sobre o que o cliente pode abrir.
--
-- Contrato (vault/14 - EB Evolution/01 - EB Core - Contratos.md, §7.5):
--   * Nao constroi GUI: so autoriza, valida e envia UICommand.
--   * A acao do cliente e uma intencao; o handler do servidor revalida
--     permissao, estado, schema e payload.
--   * Payload: primitivos; tabelas com profundidade <= 2 e <= 16 chaves.
--
-- Modulo puro: transporte, permissao e eventos sao injetados; testavel em Lune.

export type ScreenSpec = {
	id: string,
	permission: string?,
	payloadSchema: ((payload: any) -> (boolean, string?))?,
	maxPayloadBytes: number?,
	rate: { burst: number, perSecond: number }?,
	singleton: boolean?,
	closeOnDeath: boolean?,
	closeOnTeamChange: boolean?,
}

export type HudSpec = {
	id: string,
	permission: string?,
	maxPayloadBytes: number?,
	rate: { burst: number, perSecond: number }?,
}

export type ActionHandler = (player: any, payload: any) -> (boolean, string?)

export type Transport = {
	SendCommand: (player: any, command: { kind: string, screenId: string, payload: any }) -> (),
}

export type Deps = {
	permissions: any?, -- PermissionService (Has(player, permission))
	events: any?, -- EventService (Emit(name, payload))
	transport: any?, -- Transport
	playerGuard: ((player: any) -> boolean)?,
	clock: (() -> number)?,
	defaultRate: { burst: number, perSecond: number }?,
}

type Entry = {
	payload: any,
	openedAt: number,
	updatedAt: number,
}

type ScreenRecord = {
	entries: { Entry },
}

local InterfaceService: any = {}
InterfaceService.__index = InterfaceService
InterfaceService.Name = "InterfaceService"
InterfaceService.Dependencies = { "PermissionService", "EventService" }

InterfaceService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	DUPLICATE_SCREEN = "DUPLICATE_SCREEN",
	UNKNOWN_SCREEN = "UNKNOWN_SCREEN",
	DENIED = "DENIED",
	INVALID_PAYLOAD = "INVALID_PAYLOAD",
	RATE_LIMITED = "RATE_LIMITED",
	NOT_OPEN = "NOT_OPEN",
	DUPLICATE_ACTION = "DUPLICATE_ACTION",
	UNKNOWN_ACTION = "UNKNOWN_ACTION",
	UNKNOWN_HUD = "UNKNOWN_HUD",
	HANDLER_ERROR = "HANDLER_ERROR",
})

local DEFAULT_RATE = { burst = 10, perSecond = 4 }
local DEFAULT_MAX_PAYLOAD_BYTES = 1024
local MAX_STRING = 256
local MAX_KEY_LENGTH = 64
local MAX_PAYLOAD_KEYS = 16
local MAX_PAYLOAD_DEPTH = 2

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
local isFinite = Types.isFiniteNumber
-- Guarda padrao de Player (Instance). Testes podem injetar a sua.
local defaultPlayerGuard = Types.isPlayer

-- ─── Validacao de payload ───────────────────────────────────────────────────

local function validateValue(value: any, depth: number): (boolean, string?)
	local valueType = type(value)
	if valueType == "nil" or valueType == "boolean" then
		return true, nil
	elseif valueType == "number" then
		if not isFinite(value) then
			return false, "numero nao finito"
		end
		return true, nil
	elseif valueType == "string" then
		if #value > MAX_STRING then
			return false, "string longa"
		end
		return true, nil
	elseif valueType ~= "table" then
		return false, "tipo nao suportado: " .. valueType
	end
	if depth >= MAX_PAYLOAD_DEPTH then
		return false, "profundidade"
	end
	local count = 0
	for key, child in pairs(value) do
		count += 1
		if count > MAX_PAYLOAD_KEYS then
			return false, "chaves demais"
		end
		local keyType = type(key)
		if keyType ~= "string" and keyType ~= "number" then
			return false, "chave invalida"
		end
		if keyType == "string" and #key > MAX_KEY_LENGTH then
			return false, "chave longa"
		end
		local ok, reason = validateValue(child, depth + 1)
		if not ok then
			return false, reason
		end
	end
	return true, nil
end

local function payloadSize(value: any): number
	local parts: { string } = {}
	local function encode(item: any): ()
		local itemType = type(item)
		if itemType == "string" then
			table.insert(parts, item)
		elseif itemType == "number" then
			table.insert(parts, tostring(item))
		elseif itemType == "boolean" then
			table.insert(parts, if item then "t" else "f")
		elseif itemType == "table" then
			local keys = {}
			for key in pairs(item) do
				table.insert(keys, key)
			end
			table.sort(keys, function(a: any, b: any): boolean
				return tostring(a) < tostring(b)
			end)
			for _, key in keys do
				table.insert(parts, tostring(key))
				encode(item[key])
			end
		end
	end
	encode(value)
	return #table.concat(parts)
end

local function validatePayload(payload: any, maxBytes: number?): (boolean, string?)
	local ok, reason = validateValue(payload, 0)
	if not ok then
		return false, reason
	end
	local limit = maxBytes or DEFAULT_MAX_PAYLOAD_BYTES
	if payloadSize(payload) > limit then
		return false, "payload grande"
	end
	return true, nil
end

-- ─── Token bucket ───────────────────────────────────────────────────────────

local function newBucket(burst: number, perSecond: number, now: number): any
	return { tokens = burst, capacity = burst, rate = perSecond, updated = now }
end

local function takeToken(bucket: any, now: number): boolean
	local elapsed = math.max(0, now - bucket.updated)
	bucket.tokens = math.min(bucket.capacity, bucket.tokens + elapsed * bucket.rate)
	bucket.updated = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

-- ─── Construtor (Init) ───────────────────────────────────────────────────────

function InterfaceService.new(deps: Deps?): any
	deps = deps or {}
	return setmetatable({
		_permissions = deps.permissions,
		_events = deps.events,
		_transport = deps.transport,
		_playerGuard = deps.playerGuard or defaultPlayerGuard,
		_clock = deps.clock or os.clock,
		_defaultRate = deps.defaultRate or DEFAULT_RATE,
		_screens = {},
		_huds = {},
		_actions = {},
		_open = {},
		_order = {},
		_buckets = {},
		_started = false,
	}, InterfaceService)
end

-- ─── Internos ───────────────────────────────────────────────────────────────

function InterfaceService._log(self: any, message: string): ()
	print("[InterfaceService] " .. message)
end

function InterfaceService._emit(self: any, name: string, payload: any): ()
	local events = self._events
	if events ~= nil and type(events.Emit) == "function" then
		events:Emit(name, payload)
	end
end

function InterfaceService._send(self: any, player: any, kind: string, screenId: string, payload: any): ()
	local transport = self._transport
	if transport == nil then
		return
	end
	local command = { kind = kind, screenId = screenId, payload = payload }
	local ok, err
	if type(transport.SendCommand) == "function" then
		ok, err = pcall(function()
			transport:SendCommand(player, command)
		end)
	elseif type(transport) == "function" then
		ok, err = pcall(transport, player, command)
	else
		ok, err = false, "transporte sem SendCommand"
	end
	if not ok then
		self:_log("falha ao enviar UICommand " .. kind .. " " .. screenId .. ": " .. tostring(err))
		self:_emit("Interface.TransportFailed", { screenId = screenId, kind = kind, reason = tostring(err) })
	end
end

function InterfaceService._hasPermission(self: any, player: any, permission: string?): boolean
	if permission == nil then
		return true
	end
	local permissions = self._permissions
	if permissions == nil then
		return false -- fail closed
	end
	local ok, allowed = pcall(function()
		return permissions:Has(player, permission)
	end)
	if not ok then
		self:_log("falha ao consultar permissao " .. permission .. ": " .. tostring(allowed))
		return false
	end
	return allowed == true
end

function InterfaceService._takeRate(self: any, player: any, key: string, rate: any, now: number, bucketKey: string?): boolean
	local resolved = rate or self._defaultRate
	local playerBuckets = self._buckets[player]
	if playerBuckets == nil then
		playerBuckets = {}
		self._buckets[player] = playerBuckets
	end
	local resolvedKey = bucketKey or key
	local bucket = playerBuckets[resolvedKey]
	if bucket == nil then
		bucket = newBucket(resolved.burst, resolved.perSecond, now)
		playerBuckets[resolvedKey] = bucket
	end
	return takeToken(bucket, now)
end

function InterfaceService._userId(player: any): number?
	local uid = player.UserId
	if isFinite(uid) then
		return math.floor(uid)
	end
	return nil
end

function InterfaceService._closeByPolicy(self: any, player: any, field: string, default: boolean): number
	local order = self._order[player]
	if order == nil then
		return 0
	end
	local closed = 0
	for _, screenId in table.clone(order) do
		local screen = self._screens[screenId]
		local policy = default
		if screen ~= nil and screen[field] ~= nil then
			policy = screen[field] == true
		end
		if policy and self:Close(player, screenId) then
			closed += 1
		end
	end
	return closed
end

-- ─── API publica ────────────────────────────────────────────────────────────

function InterfaceService.RegisterScreen(self: any, spec: ScreenSpec): (boolean, string?)
	if type(spec) ~= "table" or type(spec.id) ~= "string" or spec.id == "" or #spec.id > 64 then
		return false, "INVALID_ARG"
	end
	if self._screens[spec.id] ~= nil then
		return false, "DUPLICATE_SCREEN"
	end
	if spec.payloadSchema ~= nil and type(spec.payloadSchema) ~= "function" then
		return false, "INVALID_ARG"
	end
	if spec.maxPayloadBytes ~= nil and (not isFinite(spec.maxPayloadBytes) or spec.maxPayloadBytes <= 0) then
		return false, "INVALID_ARG"
	end
	if spec.rate ~= nil then
		if
			type(spec.rate) ~= "table"
			or not isFinite(spec.rate.burst)
			or spec.rate.burst <= 0
			or not isFinite(spec.rate.perSecond)
			or spec.rate.perSecond <= 0
		then
			return false, "INVALID_ARG"
		end
	end
	for _, field in { "singleton", "closeOnDeath", "closeOnTeamChange" } do
		if spec[field] ~= nil and type(spec[field]) ~= "boolean" then
			return false, "INVALID_ARG"
		end
	end
	if spec.permission ~= nil and (type(spec.permission) ~= "string" or spec.permission == "") then
		return false, "INVALID_ARG"
	end
	self._screens[spec.id] = spec
	return true, nil
end

-- Catalogo de HUDs autorizados (necessario para SetHudState).
function InterfaceService.RegisterHud(self: any, hudId: string, spec: HudSpec?): (boolean, string?)
	if type(hudId) ~= "string" or hudId == "" or #hudId > 64 then
		return false, "INVALID_ARG"
	end
	if self._huds[hudId] ~= nil then
		return false, "DUPLICATE_SCREEN"
	end
	local resolved = spec or {}
	if type(resolved) ~= "table" then
		return false, "INVALID_ARG"
	end
	if resolved.permission ~= nil and type(resolved.permission) ~= "string" then
		return false, "INVALID_ARG"
	end
	if resolved.maxPayloadBytes ~= nil and (not isFinite(resolved.maxPayloadBytes) or resolved.maxPayloadBytes <= 0) then
		return false, "INVALID_ARG"
	end
	if resolved.rate ~= nil then
		if
			type(resolved.rate) ~= "table"
			or not isFinite(resolved.rate.burst)
			or resolved.rate.burst <= 0
			or not isFinite(resolved.rate.perSecond)
			or resolved.rate.perSecond <= 0
		then
			return false, "INVALID_ARG"
		end
	end
	self._huds[hudId] = {
		id = hudId,
		permission = resolved.permission,
		maxPayloadBytes = resolved.maxPayloadBytes,
		rate = resolved.rate,
	}
	return true, nil
end

function InterfaceService.Open(self: any, player: any, screenId: string, payload: any?): (boolean, string?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if type(screenId) ~= "string" or screenId == "" then
		return false, "INVALID_ARG"
	end
	local screen = self._screens[screenId]
	if screen == nil then
		return false, "UNKNOWN_SCREEN"
	end
	if not self:_hasPermission(player, screen.permission) then
		self:_emit("Interface.Denied", { screenId = screenId, userId = self:_userId(player) })
		return false, "DENIED"
	end
	local ok = validatePayload(payload, screen.maxPayloadBytes)
	if not ok then
		return false, "INVALID_PAYLOAD"
	end
	if type(screen.payloadSchema) == "function" then
		local schemaOk, schemaReason = screen.payloadSchema(payload)
		if not schemaOk then
			self:_emit("Interface.InvalidPayload", { screenId = screenId, reason = schemaReason })
			return false, "INVALID_PAYLOAD"
		end
	end
	local now = self._clock()
	if not self:_takeRate(player, screenId, screen.rate, now) then
		return false, "RATE_LIMITED"
	end

	local openScreens = self._open[player]
	if openScreens == nil then
		openScreens = {}
		self._open[player] = openScreens
		self._order[player] = {}
	end
	local record: ScreenRecord = openScreens[screenId]
	if record ~= nil and #record.entries > 0 and screen.singleton ~= false then
		local entry = record.entries[#record.entries]
		entry.payload = payload
		entry.updatedAt = now
		self:_send(player, "update", screenId, payload)
		return true, nil
	end
	if record == nil then
		record = { entries = {} }
		openScreens[screenId] = record
		table.insert(self._order[player], screenId)
	end
	table.insert(record.entries, { payload = payload, openedAt = now, updatedAt = now })
	self:_send(player, "open", screenId, payload)
	self:_emit("Interface.Opened", { screenId = screenId, userId = self:_userId(player) })
	return true, nil
end

function InterfaceService.Update(self: any, player: any, screenId: string, patch: any): (boolean, string?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	local openScreens = self._open[player]
	local record = openScreens and openScreens[screenId]
	if record == nil or #record.entries == 0 then
		return false, "NOT_OPEN"
	end
	local entry = record.entries[#record.entries]
	local screen = self._screens[screenId]
	local merged = patch
	if type(patch) == "table" and type(entry.payload) == "table" then
		merged = table.clone(entry.payload)
		for key, value in patch do
			merged[key] = value
		end
	end
	local ok = validatePayload(merged, screen and screen.maxPayloadBytes)
	if not ok then
		return false, "INVALID_PAYLOAD"
	end
	if screen and type(screen.payloadSchema) == "function" then
		local schemaOk = screen.payloadSchema(merged)
		if not schemaOk then
			return false, "INVALID_PAYLOAD"
		end
	end
	entry.payload = merged
	entry.updatedAt = self._clock()
	self:_send(player, "update", screenId, merged)
	return true, nil
end

function InterfaceService.Close(self: any, player: any, screenId: string): boolean
	local openScreens = self._open[player]
	local record = openScreens and openScreens[screenId]
	if record == nil or #record.entries == 0 then
		return false
	end
	local count = #record.entries
	openScreens[screenId] = nil
	local order = self._order[player]
	local index = order and table.find(order, screenId)
	if index then
		table.remove(order, index)
	end
	-- Uma instancia aberta = um close; telas nao-singleton empilhadas fecham todas.
	for _ = 1, count do
		self:_send(player, "close", screenId, nil)
	end
	self:_emit("Interface.Closed", { screenId = screenId, userId = self:_userId(player) })
	return true
end

function InterfaceService.CloseAll(self: any, player: any): ()
	local order = self._order[player]
	if order == nil then
		return
	end
	for _, screenId in table.clone(order) do
		self:Close(player, screenId)
	end
end

function InterfaceService.IsOpen(self: any, player: any, screenId: string): boolean
	local openScreens = self._open[player]
	local record = openScreens and openScreens[screenId]
	return record ~= nil and #record.entries > 0
end

function InterfaceService.GetOpen(self: any, player: any): { string }
	local order = self._order[player]
	return if order then table.clone(order) else {}
end

-- Fechamento por politicas do ScreenSpec (chamados pelo bootstrap/lifecycle).
function InterfaceService.HandleDeath(self: any, player: any): number
	return self:_closeByPolicy(player, "closeOnDeath", true)
end

function InterfaceService.HandleTeamChange(self: any, player: any): number
	return self:_closeByPolicy(player, "closeOnTeamChange", false)
end

function InterfaceService.OnAction(self: any, screenId: string, action: string, handler: ActionHandler): (boolean, string?)
	if type(screenId) ~= "string" or type(action) ~= "string" or type(handler) ~= "function" then
		return false, "INVALID_ARG"
	end
	local byAction = self._actions[screenId]
	if byAction == nil then
		byAction = {}
		self._actions[screenId] = byAction
	end
	if byAction[action] ~= nil then
		return false, "DUPLICATE_ACTION"
	end
	byAction[action] = handler
	return true, nil
end

-- Entrada do UIAction (cliente -> servidor), ja validada pelo ACRemoteGuard.
function InterfaceService.DispatchAction(self: any, player: any, screenId: string, action: string, payload: any?): (boolean, string?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if type(screenId) ~= "string" or type(action) ~= "string" then
		return false, "INVALID_ARG"
	end
	local screen = self._screens[screenId]
	if screen == nil then
		return false, "UNKNOWN_SCREEN"
	end
	if not self:_hasPermission(player, screen.permission) then
		self:_emit("Interface.ActionDenied", { screenId = screenId, action = action, userId = self:_userId(player) })
		return false, "DENIED"
	end
	local openScreens = self._open[player]
	local record = openScreens and openScreens[screenId]
	if record == nil or #record.entries == 0 then
		return false, "NOT_OPEN"
	end
	local byAction = self._actions[screenId]
	local handler = byAction and byAction[action]
	if handler == nil then
		return false, "UNKNOWN_ACTION"
	end
	local ok = validatePayload(payload, screen.maxPayloadBytes)
	if not ok then
		return false, "INVALID_PAYLOAD"
	end
	if type(screen.payloadSchema) == "function" then
		local schemaOk, schemaReason = screen.payloadSchema(payload)
		if not schemaOk then
			self:_emit("Interface.InvalidPayload", { screenId = screenId, action = action, reason = schemaReason })
			return false, "INVALID_PAYLOAD"
		end
	end
	if not self:_takeRate(player, screenId, screen.rate, self._clock(), "action:" .. screenId) then
		return false, "RATE_LIMITED"
	end
	local callOk, result, code = pcall(handler, player, payload)
	if not callOk then
		self:_log("handler " .. screenId .. "." .. action .. " falhou: " .. tostring(result))
		self:_emit("Interface.ActionFailed", { screenId = screenId, action = action, reason = tostring(result) })
		return false, "HANDLER_ERROR"
	end
	if result == true then
		return true, nil
	end
	return false, if type(code) == "string" then code else "DENIED"
end

function InterfaceService.SetHudState(self: any, player: any, hudId: string, state: any): (boolean, string?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	local hud = self._huds[hudId]
	if hud == nil then
		return false, "UNKNOWN_HUD"
	end
	if not self:_hasPermission(player, hud.permission) then
		return false, "DENIED"
	end
	local ok = validatePayload(state, hud.maxPayloadBytes)
	if not ok then
		return false, "INVALID_PAYLOAD"
	end
	if not self:_takeRate(player, hudId, hud.rate, self._clock(), "hud:" .. hudId) then
		return false, "RATE_LIMITED"
	end
	self:_send(player, "hud", hudId, state)
	return true, nil
end

function InterfaceService.Release(self: any, player: any): ()
	self._open[player] = nil
	self._order[player] = nil
	self._buckets[player] = nil
end

-- ─── Ciclo de vida ──────────────────────────────────────────────────────────

function InterfaceService.Start(self: any): ()
	self._started = true
end

function InterfaceService.Stop(self: any): ()
	self._started = false
end

-- Apenas para testes.
function InterfaceService.Reset(self: any): ()
	self._screens = {}
	self._huds = {}
	self._actions = {}
	self._open = {}
	self._order = {}
	self._buckets = {}
	self._started = false
end

return InterfaceService
