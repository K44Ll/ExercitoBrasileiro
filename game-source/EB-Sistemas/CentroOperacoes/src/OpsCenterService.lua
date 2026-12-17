--!strict
--[[
	OpsCenterService - agregador do Centro de Operacoes do Exercito Brasileiro.

	Contrato: vault/14 - EB Evolution/09 - Centro de Operacoes.md

	Responsabilidade unica: montar as visoes institucionais do Centro (mapa do
	complexo, situacao das divisoes, efetivo online, treinamentos, comunicados,
	agenda, estatisticas e administracao), rotear acoes do cliente e guardar as
	colecoes operacionais (comunicados, agenda, treinamentos) no store global
	do DataService, emitindo eventos de dominio e auditoria.

	Nao faz: decidir permissao (PermissionService), validar remote (ACRemoteGuard),
	autenticar identidade (IdentityService), entregar UI (InterfaceService),
	notificar (NotificationService) nem gravar DataStore direto (DataService).

	Protocolo de servico (§5.2 dos contratos): Init(deps) -> Start() -> Stop();
	Reset() so para testes. Modulo puro: sem servicos do Roblox e sem require de
	irmaos; o Bootstrap injeta tudo (inclusive o OpsCenterSchema).

	Dependencias injetadas (todas unidirecionais):
	  schema        : OpsCenterSchema (obrigatoria)
	  permissions   : PermissionService-like { Has, GetLevel?, GetRole?, GetSnapshot?, Outranks? } (obrigatoria)
	  clock         : () -> number em segundos Unix (obrigatorio; no jogo os.time)
	  identity      : IdentityService-like { Get?, IsReady?, ForEachReady? }
	  events        : EventService-like { Emit, Define?, On? }
	  interface     : InterfaceService-like { RegisterScreen?, RegisterHud?, OnAction?, Open?, Update?, Close?, CloseAll?, SetHudState? }
	  notifications : NotificationService-like { RegisterTemplate?, Notify?, NotifyAll? }
	  audit         : AuditService-like { Record?, Query? }
	  store         : DataService OpenGlobalStore handle { Get?, Set?, Update?, Remove? }
	  data          : DataService-like { Get?, Update? } (marcas de leitura por jogador)
	  economy       : { GetSummary?: () -> { circulating?, operations24h?, ... }? }
	  sources       : { getZoneStatus?, getIncidents? } (dados vivos do complexo)
	  textFilter    : (text: string) -> (boolean, string?)  -- TextSafety/filtro da Roblox obrigatorio em producao
	  playerGuard   : (value) -> boolean (default: UserId numerico)
	  logger        : (...any) -> ()
]]

local OpsCenterService = {}

OpsCenterService.Name = "OpsCenterService"
OpsCenterService.Dependencies = {
	"IdentityService", "PermissionService", "EventService",
	"InterfaceService", "NotificationService", "AuditService", "DataService",
}
OpsCenterService.Version = "0.1.0"

local DEFAULT_RATE = table.freeze({ burst = 10, perSecond = 2 })

-- Chaves persistentes no store global (EBOpsCenter_v1).
local STORE_KEYS = table.freeze({
	announcements = "announcements",
	agenda = "agenda",
	trainings = "trainings",
})

local AGGREGATE_KEYS = table.freeze({ "announcements", "agenda", "trainings" })

-- ===== Estado do singleton (limpo por Reset) =====

OpsCenterService._deps = nil :: any
OpsCenterService._schema = nil :: any
OpsCenterService._permissions = nil :: any
OpsCenterService._identity = nil :: any
OpsCenterService._events = nil :: any
OpsCenterService._interface = nil :: any
OpsCenterService._notifications = nil :: any
OpsCenterService._audit = nil :: any
OpsCenterService._store = nil :: any
OpsCenterService._data = nil :: any
OpsCenterService._economy = nil :: any
OpsCenterService._sources = nil :: any
OpsCenterService._clock = nil :: any
OpsCenterService._playerGuard = nil :: any
OpsCenterService._collections = {} :: { [string]: { [string]: any } }
OpsCenterService._readMarks = {} :: { [number]: { [string]: boolean } }
OpsCenterService._filters = {} :: { [number]: any }
OpsCenterService._cooldowns = {} :: { [number]: { [string]: number } }
OpsCenterService._degraded = {} :: { [string]: any }
OpsCenterService._startedAt = 0
OpsCenterService._started = false
OpsCenterService._seq = 0

-- ===== Utilitarios puros =====

local function log(self: any, ...: any): ()
	local logger = self._deps and self._deps.logger
	if logger then
		logger(...)
	end
end

local function userIdOf(value: any): number?
	if value == nil then
		return nil
	end
	local ok, id = pcall(function()
		return value.UserId
	end)
	if ok and type(id) == "number" then
		return id
	end
	return nil
end

local function defaultPlayerGuard(value: any): boolean
	return userIdOf(value) ~= nil
end

local function nameOf(value: any, userId: number?): string
	local ok, name = pcall(function()
		return value.Name
	end)
	if ok and type(name) == "string" and name ~= "" then
		return name
	end
	return "ID " .. tostring(userId or "?")
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function deepFreeze(value: any): any
	if type(value) ~= "table" or table.isfrozen(value) then
		return value
	end
	for _, child in pairs(value) do
		deepFreeze(child)
	end
	return table.freeze(value)
end

local function mapValues(map: { [string]: any }): { any }
	local list: { any } = {}
	for _, value in pairs(map) do
		table.insert(list, value)
	end
	return list
end

local function countKeys(map: { [string]: any }): number
	local total = 0
	for _ in pairs(map) do
		total += 1
	end
	return total
end

local function normalizeMap(value: any): { [string]: any }
	if type(value) ~= "table" then
		return {}
	end
	local result: { [string]: any } = {}
	for key, item in pairs(value) do
		if type(key) == "string" and type(item) == "table" then
			result[key] = item
		end
	end
	return result
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and math.isfinite(value)
end

local function clampInt(value: number, minimum: number, maximum: number): number
	if value < minimum then
		return minimum
	end
	if value > maximum then
		return maximum
	end
	return math.floor(value)
end

local function lower(value: any): string
	return string.lower(tostring(value or ""))
end

local function plural(count: number, singular: string, pluralForm: string): string
	if count == 1 then
		return tostring(count) .. " " .. singular
	end
	return tostring(count) .. " " .. pluralForm
end

-- ===== Ciclo de vida =====

function OpsCenterService.Init(deps: any): ()
	assert(OpsCenterService._deps == nil, "OpsCenterService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "OpsCenterService: deps obrigatorio")
	assert(type(deps.schema) == "table" and type(deps.schema.Screens) == "table", "OpsCenterService: deps.schema obrigatorio")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function", "OpsCenterService: deps.permissions.Has obrigatorio")
	assert(type(deps.clock) == "function", "OpsCenterService: deps.clock obrigatorio")

	OpsCenterService._deps = {
		textFilter = if type(deps.textFilter) == "function" then deps.textFilter else nil,
		logger = if type(deps.logger) == "function" then deps.logger else nil,
		instanceId = if type(deps.instanceId) == "string" then deps.instanceId else nil,
	}
	OpsCenterService._schema = deps.schema
	OpsCenterService._permissions = deps.permissions
	OpsCenterService._identity = deps.identity
	OpsCenterService._events = deps.events
	OpsCenterService._interface = deps.interface
	OpsCenterService._notifications = deps.notifications
	OpsCenterService._audit = deps.audit
	OpsCenterService._store = deps.store
	OpsCenterService._data = deps.data
	OpsCenterService._economy = deps.economy
	OpsCenterService._sources = deps.sources
	OpsCenterService._clock = deps.clock
	OpsCenterService._playerGuard = deps.playerGuard or defaultPlayerGuard
	OpsCenterService._collections = { announcements = {}, agenda = {}, trainings = {} }
end

function OpsCenterService.Start(): ()
	assert(OpsCenterService._deps ~= nil, "OpsCenterService: Start sem Init")
	assert(not OpsCenterService._started, "OpsCenterService: Start chamado duas vezes")
	OpsCenterService._started = true
	OpsCenterService._startedAt = OpsCenterService._clock()

	OpsCenterService:_loadCollections()
	OpsCenterService:_defineEvents()
	OpsCenterService:_registerNotificationTemplates()
	OpsCenterService:_registerInterfaceScreens()
	OpsCenterService:_registerInterfaceActions()
	OpsCenterService:_emit(OpsCenterService._schema.Events.Started, { at = OpsCenterService._startedAt })
end

function OpsCenterService.Stop(): ()
	if not OpsCenterService._started then
		return
	end
	OpsCenterService._started = false
	OpsCenterService:_emit(OpsCenterService._schema.Events.Stopped, { at = OpsCenterService._clock() })
end

function OpsCenterService.Reset(): ()
	OpsCenterService._deps = nil
	OpsCenterService._schema = nil
	OpsCenterService._permissions = nil
	OpsCenterService._identity = nil
	OpsCenterService._events = nil
	OpsCenterService._interface = nil
	OpsCenterService._notifications = nil
	OpsCenterService._audit = nil
	OpsCenterService._store = nil
	OpsCenterService._data = nil
	OpsCenterService._economy = nil
	OpsCenterService._sources = nil
	OpsCenterService._clock = nil
	OpsCenterService._playerGuard = nil
	OpsCenterService._collections = {}
	OpsCenterService._readMarks = {}
	OpsCenterService._filters = {}
	OpsCenterService._cooldowns = {}
	OpsCenterService._degraded = {}
	OpsCenterService._startedAt = 0
	OpsCenterService._started = false
	OpsCenterService._seq = 0
end

-- ===== Infra interna =====

function OpsCenterService:_emit(name: string, payload: any): ()
	local events = self._events
	if events ~= nil and type(events.Emit) == "function" then
		pcall(events.Emit, events, name, payload)
	end
end

function OpsCenterService:_defineEvents(): ()
	local events = self._events
	if events == nil or type(events.Define) ~= "function" then
		return
	end
	for _, name in ipairs(self._schema.EventOrder) do
		pcall(events.Define, events, name, {
			description = "Evento de dominio do Centro de Operacoes",
			owner = "OpsCenterService",
		})
	end
end

function OpsCenterService:_degrade(key: string, code: string?, detail: any?): ()
	local known = self._degraded[key]
	self._degraded[key] = {
		code = code or "DEGRADED",
		at = self._clock(),
		detail = detail or (known and known.detail),
	}
	if known == nil then
		self:_emit(self._schema.Events.Degraded, { key = key, code = code or "DEGRADED" })
	end
end

function OpsCenterService:_notices(): { any }
	local notices: { any } = {}
	local texts: { [string]: string } = {
		store = "Persistencia indisponivel: alteracoes podem nao ser salvas.",
		audit = "Trilha de auditoria indisponivel nesta sessao.",
		identity = "Identidade de alguns militares indisponivel.",
		interface = "Interface do Centro indisponivel (modo somente dados).",
		notifications = "Notificacoes indisponiveis.",
	}
	local keys: { string } = {}
	for key in pairs(self._degraded) do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in ipairs(keys) do
		local entry = self._degraded[key]
		local base = string.match(key, "^([^:]+)") :: string
		table.insert(notices, {
			key = key,
			code = entry.code,
			severity = "warning",
			text = texts[base] or ("Modulo degradado: " .. key),
		})
	end
	return notices
end

function OpsCenterService:_health(): { [string]: string }
	local function status(available: boolean): string
		return if available then "ok" else "off"
	end
	return {
		identity = status(self._identity ~= nil),
		interface = status(self._interface ~= nil),
		notifications = status(self._notifications ~= nil),
		events = status(self._events ~= nil),
		audit = status(self._audit ~= nil),
		store = status(self._store ~= nil and self._degraded.store == nil),
		economy = status(self._economy ~= nil),
	}
end

function OpsCenterService:_can(player: any, permission: string?): boolean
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
	return ok and allowed == true
end

function OpsCenterService:_level(player: any): number
	local permissions = self._permissions
	if permissions == nil or type(permissions.GetLevel) ~= "function" then
		return 0
	end
	local ok, level = pcall(function()
		return permissions:GetLevel(player)
	end)
	if ok and isFiniteNumber(level) then
		return level
	end
	return 0
end

function OpsCenterService:_role(player: any): string?
	local permissions = self._permissions
	if permissions == nil or type(permissions.GetRole) ~= "function" then
		return nil
	end
	local ok, role = pcall(function()
		return permissions:GetRole(player)
	end)
	if ok and type(role) == "string" then
		return role
	end
	return nil
end

function OpsCenterService:_takeCooldown(player: any, key: string, seconds: number?): (boolean, number?)
	if seconds == nil or seconds <= 0 then
		return true, nil
	end
	local userId = userIdOf(player)
	if userId == nil then
		return false, nil
	end
	local bucket = self._cooldowns[userId]
	if bucket == nil then
		bucket = {}
		self._cooldowns[userId] = bucket
	end
	local now = self._clock()
	local last = bucket[key]
	if last ~= nil and now - last < seconds then
		return false, math.max(1, math.ceil(seconds - (now - last)))
	end
	bucket[key] = now
	return true, nil
end

function OpsCenterService:_cooldown(actionKey: string): number
	local spec = self._schema.ActionSpecs[actionKey]
	return if spec ~= nil then spec.cooldown or 0 else 0
end

function OpsCenterService:_nextId(prefix: string): string
	self._seq += 1
	local base = ("%s-%d-%d"):format(prefix, math.floor(self._clock()), self._seq)
	local salt = self._deps and self._deps.instanceId
	if type(salt) == "string" and salt ~= "" then
		return base .. "-" .. string.sub(salt, 1, 6)
	end
	return base
end

function OpsCenterService:_textAllowed(...: string): boolean
	local filter = self._deps.textFilter
	if filter == nil then
		return true
	end
	for _, text in ipairs({ ... }) do
		local ok, allowed = pcall(filter, text)
		if not ok or allowed ~= true then
			return false
		end
	end
	return true
end

function OpsCenterService:_notifyAll(spec: any): ()
	local notifications = self._notifications
	if notifications ~= nil and type(notifications.NotifyAll) == "function" then
		pcall(notifications.NotifyAll, notifications, spec)
	end
end

function OpsCenterService:_notify(player: any, spec: any): ()
	local notifications = self._notifications
	if notifications ~= nil and type(notifications.Notify) == "function" then
		pcall(notifications.Notify, notifications, player, spec)
	end
end

function OpsCenterService:_registerNotificationTemplates(): ()
	local notifications = self._notifications
	if notifications == nil or type(notifications.RegisterTemplate) ~= "function" then
		return
	end
	local templates = {
		["OpsCenter.Announcement"] = { title = "Novo comunicado", body = "{title}", severity = "info" },
		["OpsCenter.Training"] = { title = "Treinamento", body = "{course} em {location}", severity = "info" },
		["OpsCenter.Agenda"] = { title = "Agenda atualizada", body = "{title}", severity = "info" },
	}
	for key, template in pairs(templates) do
		pcall(notifications.RegisterTemplate, notifications, key, template)
	end
end

function OpsCenterService:_registerInterfaceScreens(): ()
	local interface = self._interface
	if interface == nil then
		return
	end
	if type(interface.RegisterScreen) == "function" then
		for _, screen in ipairs(self._schema.Screens) do
			local ok = pcall(interface.RegisterScreen, interface, {
				id = screen.id,
				permission = screen.permission,
				maxPayloadBytes = screen.payloadBudget,
				rate = DEFAULT_RATE,
				singleton = true,
				closeOnDeath = true,
				closeOnTeamChange = true,
			})
			if not ok then
				self:_degrade("interface:" .. screen.id, "REGISTER_FAILED")
			end
		end
	end
	if type(interface.RegisterHud) == "function" then
		pcall(interface.RegisterHud, interface, "OpsStatus", { permission = self._schema.Permissions.access })
	end
end

function OpsCenterService:_registerInterfaceActions(): ()
	local interface = self._interface
	if interface == nil or type(interface.OnAction) ~= "function" then
		return
	end
	for key, spec in pairs(self._schema.ActionSpecs) do
		local screenId, action = string.match(key, "^(.-):(.+)$")
		if screenId ~= nil and action ~= nil then
			pcall(interface.OnAction, interface, screenId, action, function(player, payload)
				return OpsCenterService:HandleAction(player, screenId, action, payload)
			end)
		end
	end
end

function OpsCenterService:_recordAudit(fields: any): string?
	local audit = self._audit
	if audit == nil or type(audit.Record) ~= "function" then
		return nil
	end
	local spec = {
		category = fields.category or "Admin",
		type = fields.type,
		actor = fields.actor,
		target = fields.target or { kind = "none" },
		action = fields.action,
		outcome = fields.outcome or "success",
		detail = fields.detail,
		severity = fields.severity,
	}
	local ok, id = pcall(audit.Record, audit, spec)
	if not ok then
		self:_degrade("audit", "RECORD_FAILED")
		return nil
	end
	return id
end

function OpsCenterService:_actor(player: any): any
	return { kind = "player", uid = userIdOf(player) }
end

-- ===== Persistencia das colecoes =====

function OpsCenterService:_loadCollections(): ()
	local store = self._store
	for _, name in ipairs(AGGREGATE_KEYS) do
		local loaded: { [string]: any } = {}
		if store ~= nil and type(store.Get) == "function" then
			local ok, raw = pcall(store.Get, store, STORE_KEYS[name])
			if ok and type(raw) == "table" then
				loaded = normalizeMap(raw)
			elseif not ok then
				self:_degrade("store", "LOAD_FAILED")
			end
		end
		self._collections[name] = self:_trimCollection(name, self:_validateCollection(name, loaded))
	end
end

-- Corta colecoes carregadas aos limites do schema (dado antigo/corrompido
-- nunca infla a memoria nem estoura o payload).
function OpsCenterService:_trimCollection(name: string, map: { [string]: any }): { [string]: any }
	local limits = self._schema.Limits
	local list = mapValues(map)
	if name == "announcements" then
		table.sort(list, function(a, b)
			return (a.createdAt or 0) > (b.createdAt or 0)
		end)
		while #list > limits.AnnouncementList do
			table.remove(list)
		end
	elseif name == "agenda" then
		table.sort(list, function(a, b)
			return (a.startsAt or 0) > (b.startsAt or 0)
		end)
		while #list > limits.AgendaList do
			table.remove(list)
		end
	elseif name == "trainings" then
		table.sort(list, function(a, b)
			return (a.startsAt or 0) > (b.startsAt or 0)
		end)
		local kept: { any } = {}
		local finished = 0
		for _, item in ipairs(list) do
			if item.status == "finished" then
				finished += 1
				if finished <= 20 then
					table.insert(kept, item)
				end
			else
				table.insert(kept, item)
			end
		end
		list = kept
	end
	local result: { [string]: any } = {}
	for _, item in ipairs(list) do
		result[item.id] = item
	end
	return result
end

function OpsCenterService:_validateCollection(name: string, raw: { [string]: any }): { [string]: any }
	local schema = self._schema
	local result: { [string]: any } = {}
	for id, item in pairs(raw) do
		local valid = type(id) == "string" and #id <= schema.Limits.IdLength and type(item) == "table"
		if valid and name == "announcements" then
			valid = type(item.title) == "string" and type(item.body) == "string"
				and schema.Priorities[item.priority] ~= nil and schema.Audiences[item.audience] ~= nil
		elseif valid and name == "agenda" then
			valid = type(item.title) == "string" and schema.AgendaKinds[item.kind] ~= nil
				and isFiniteNumber(item.startsAt) and schema.Audiences[item.audience] ~= nil
		elseif valid and name == "trainings" then
			valid = schema.GetCourse(item.course) ~= nil and schema.GetZone(item.location) ~= nil
				and schema.TrainingStatuses[item.status] ~= nil
				and type(item.instructorName) == "string"
				and isFiniteNumber(item.seats) and item.seats == math.floor(item.seats)
				and item.seats >= 1 and item.seats <= schema.Limits.TrainingSeats
				and (item.enlisted == nil or type(item.enlisted) == "table")
		end
		if valid then
			item.id = id
			result[id] = item
		else
			log(self, ("OpsCenterService: registro invalido descartado em %s: %s"):format(name, tostring(id)))
		end
	end
	return result
end

-- Aplica a mudanca em memoria e no store (Update atomico quando existe).
-- transform recebe o mapa e deve ser total e idempotente.
function OpsCenterService:_mutate(name: string, transform: (any) -> ()): (boolean, string?)
	local store = self._store
	local key = STORE_KEYS[name]
	if store == nil then
		local draft = deepCopy(self._collections[name])
		transform(draft)
		self._collections[name] = draft
		return true, nil
	end
	local ok, result = pcall(function()
		if type(store.Update) == "function" then
			return store:Update(key, function(old: any)
				local base = normalizeMap(old)
				transform(base)
				return base
			end)
		elseif type(store.Set) == "function" then
			local draft = deepCopy(self._collections[name])
			transform(draft)
			if store:Set(key, draft) then
				return draft
			end
			return nil
		end
		return nil
	end)
	if not ok or result == nil then
		self:_degrade("store", "WRITE_FAILED")
		return false, "STORE_UNAVAILABLE"
	end
	self._collections[name] = normalizeMap(result)
	return true, nil
end

function OpsCenterService:_collectionList(name: string): { any }
	return mapValues(self._collections[name] or {})
end

-- ===== Identidade e visao =====

function OpsCenterService:_identityOf(player: any): any?
	local identity = self._identity
	if identity == nil or type(identity.Get) ~= "function" then
		return nil
	end
	local ok, result = pcall(identity.Get, identity, player)
	if ok and type(result) == "table" then
		return result
	end
	return nil
end

function OpsCenterService:_viewer(player: any): { [string]: any }
	local identity = self:_identityOf(player)
	local userId = userIdOf(player)
	return {
		userId = userId,
		name = if identity and type(identity.name) == "string" then identity.name else nameOf(player, userId),
		patente = if identity and type(identity.patente) == "string" then identity.patente else "N/D",
		division = if identity and type(identity.division) == "string" then identity.division else "N/A",
		subdivision = if identity and type(identity.subdivision) == "string" then identity.subdivision else "N/D",
		teamName = if identity and type(identity.teamName) == "string" then identity.teamName else "N/D",
		device = if identity then identity.device else nil,
		level = self:_level(player),
		role = self:_role(player),
		degraded = identity ~= nil and identity.degraded == true,
	}
end

function OpsCenterService:_envelope(player: any, screenId: string, data: any, notices: { any }?, stateOverride: string?): any
	local state = stateOverride or "ready"
	if stateOverride == nil and (data == nil or (type(data) == "table" and next(data) == nil)) then
		state = "empty"
	end
	if notices ~= nil and #notices > 0 then
		state = "degraded"
	end
	return deepFreeze({
		screenId = screenId,
		state = state,
		generatedAt = self._clock(),
		schemaVersion = self._schema.Version,
		serviceVersion = OpsCenterService.Version,
		viewer = self:_viewer(player),
		notices = notices or {},
		data = data,
	})
end

-- ===== Coleta do efetivo =====

function OpsCenterService:_collectRoster(): { any }
	local rows: { any } = {}
	local identity = self._identity
	if identity == nil or type(identity.ForEachReady) ~= "function" then
		if identity == nil then
			self:_degrade("identity", "MISSING")
		end
		return rows
	end
	local guard = self._playerGuard
	local ok = pcall(identity.ForEachReady, identity, function(player: any, record: any)
		if type(record) ~= "table" or not guard(player) then
			return
		end
		local userId = userIdOf(player)
		table.insert(rows, {
			player = player,
			userId = userId,
			name = if type(record.name) == "string" then record.name else nameOf(player, userId),
			level = OpsCenterService:_level(player),
			identity = record,
		})
	end)
	if not ok then
		self:_degrade("identity", "ITERATE_FAILED")
	end
	table.sort(rows, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		end
		return lower(a.name) < lower(b.name)
	end)
	return rows
end

function OpsCenterService:_divisionSummary(rows: { any }): { any }
	local schema = self._schema
	local summary: { [string]: any } = {}
	for _, division in ipairs(schema.Divisions) do
		summary[division.code] = {
			code = division.code,
			tag = division.tag,
			name = division.name,
			online = 0,
			degraded = 0,
			buckets = { comando = 0, oficial = 0, graduado = 0, praca = 0 },
		}
	end
	for _, row in ipairs(rows) do
		local division = schema.GetDivisionFor(row.identity.division)
		local item = summary[division.code]
		item.online += 1
		local level = row.level
		local bucket = if level >= 16 then "comando" elseif level >= 9 then "oficial" elseif level >= 5 then "graduado" else "praca"
		item.buckets[bucket] += 1
		if row.identity.degraded == true then
			item.degraded += 1
		end
	end
	local list: { any } = {}
	for _, division in ipairs(schema.Divisions) do
		local item = summary[division.code]
		item.status = if item.online > 0 then "ativa" else "sem efetivo"
		table.insert(list, item)
	end
	return list
end

-- ===== Fontes vivas (mapa) =====

function OpsCenterService:_zoneStatus(zoneId: string): any?
	local sources = self._sources
	if sources ~= nil and type(sources.getZoneStatus) == "function" then
		local ok, status = pcall(sources.getZoneStatus, zoneId)
		if ok and type(status) == "table" then
			return status
		end
	end
	return nil
end

function OpsCenterService:_incidents(): { any }
	local sources = self._sources
	local result: { any } = {}
	if sources == nil or type(sources.getIncidents) ~= "function" then
		return result
	end
	local ok, incidents = pcall(sources.getIncidents)
	if not ok or type(incidents) ~= "table" then
		self:_degrade("sources", "INCIDENTS_FAILED")
		return result
	end
	for _, incident in ipairs(incidents) do
		if type(incident) == "table" and self._schema.IncidentSeverities[incident.severity] ~= nil then
			table.insert(result, incident)
		end
	end
	return result
end

function OpsCenterService:_canSeeZone(player: any, viewer: any, zone: any): boolean
	if zone.sensitivity ~= "restricted" then
		return true
	end
	if self:_can(player, self._schema.Permissions.mapRestricted) then
		return true
	end
	if type(zone.division) == "string" then
		local division = self._schema.GetDivisionFor(viewer.division)
		if division.code == zone.division then
			return true
		end
	end
	return false
end

function OpsCenterService:_zoneView(player: any, viewer: any, zone: any, statusOverride: string?, noteOverride: string?, occupantsOverride: number?): any
	local visible = self:_canSeeZone(player, viewer, zone)
	local raw = self:_zoneStatus(zone.id)
	local status = statusOverride or (raw and raw.status) or "operational"
	if self._schema.ZoneStatuses[status] == nil then
		status = "unknown"
	end
	local note = noteOverride or (raw and raw.note)
	if type(note) == "string" then
		note = self._schema.CleanText(note, self._schema.Limits.NoteLength, false)
	end
	local occupants = occupantsOverride or (raw and raw.occupants)
	if not isFiniteNumber(occupants) then
		occupants = 0
	end
	if not visible then
		status = "restricted"
		note = "Acesso restrito"
		occupants = nil
	end
	return {
		id = zone.id,
		name = zone.name,
		kind = zone.kind,
		sensitivity = zone.sensitivity,
		division = zone.division,
		map = { x = zone.map.x, y = zone.map.y },
		status = status,
		statusLabel = self._schema.ZoneStatuses[status],
		occupants = occupants,
		note = note,
		masked = not visible,
	}
end

-- ===== Construcao das telas =====

function OpsCenterService._buildOverview(self: any, player: any): any
	local now = self._clock()
	local rows = self:_collectRoster()
	local divisions = self:_divisionSummary(rows)
	local trainings = self:_collectionList("trainings")
	local activeTrainings, scheduledTrainings = 0, 0
	for _, training in ipairs(trainings) do
		if training.status == "active" then
			activeTrainings += 1
		elseif training.status == "scheduled" then
			scheduledTrainings += 1
		end
	end
	local incidents = self:_incidents()
	local openIncidents, criticalIncidents = 0, 0
	for _, incident in ipairs(incidents) do
		openIncidents += 1
		if incident.severity == "alta" or incident.severity == "critica" then
			criticalIncidents += 1
		end
	end
	local degradedIdentities = 0
	local officers = 0
	for _, row in ipairs(rows) do
		if row.identity.degraded == true then
			degradedIdentities += 1
		end
		if row.level >= 9 then
			officers += 1
		end
	end
	local unread = self:_unreadCount(player)
	local nextAgenda = self:_nextAgenda(player, now)
	local latest = self:_latestAnnouncement(player, now)
	local statusCode = "normal"
	if criticalIncidents > 0 then
		statusCode = "critico"
	elseif openIncidents > 0 or degradedIdentities > 0 then
		statusCode = "atencao"
	end
	local labels = { normal = "Normal", atencao = "Atenção", critico = "Crítico" }
	local underTraining = 0
	for _, training in ipairs(trainings) do
		if training.status == "active" then
			underTraining += 1
		end
	end
	local data = {
		status = { code = statusCode, label = labels[statusCode] },
		cards = {
			{ id = "online", label = "Efetivo online", value = #rows, hint = plural(officers, "oficial", "oficiais") },
			{ id = "trainings", label = "Treinamentos", value = activeTrainings, hint = tostring(scheduledTrainings) .. " programados" },
			{ id = "unread", label = "Comunicados", value = unread, hint = "não lidos" },
			{ id = "incidents", label = "Ocorrências", value = openIncidents, hint = tostring(criticalIncidents) .. " críticas" },
		},
		divisions = divisions,
		screens = OpsCenterService.GetScreens(self, player),
		trainings = { active = activeTrainings, scheduled = scheduledTrainings },
		incidents = { open = openIncidents, critical = criticalIncidents },
		announcements = { unread = unread, latest = latest },
		agenda = { next = nextAgenda },
		map = { zones = #self._schema.Zones, underTraining = underTraining },
	}
	return self:_envelope(player, "Ops.Overview", data, self:_notices())
end

function OpsCenterService._buildMap(self: any, player: any): any
	local viewer = self:_viewer(player)
	local incidents = self:_incidents()
	local incidentsByZone: { [string]: { any } } = {}
	for _, incident in ipairs(incidents) do
		if type(incident.zoneId) == "string" then
			local list = incidentsByZone[incident.zoneId]
			if list == nil then
				list = {}
				incidentsByZone[incident.zoneId] = list
			end
			table.insert(list, incident)
		end
	end
	local activeByZone: { [string]: any } = {}
	for _, training in ipairs(self:_collectionList("trainings")) do
		if training.status == "active" and type(training.location) == "string" then
			activeByZone[training.location] = training
		end
	end
	local zones: { any } = {}
	local counts: { [string]: number } = {
		operational = 0, training = 0, incident = 0, restricted = 0, closed = 0, unknown = 0,
	}
	for _, zone in ipairs(self._schema.Zones) do
		local training = activeByZone[zone.id]
		local zoneIncidents = incidentsByZone[zone.id]
		local statusOverride = nil
		local noteOverride = nil
		if training ~= nil then
			statusOverride = "training"
			noteOverride = "Treinamento ativo: " .. tostring(training.course)
		elseif zoneIncidents ~= nil and #zoneIncidents > 0 then
			statusOverride = "incident"
			noteOverride = "Ocorrência registrada"
		end
		local view = self:_zoneView(player, viewer, zone, statusOverride, noteOverride)
		local incidentView = nil
		if zoneIncidents ~= nil and #zoneIncidents > 0 and not view.masked then
			local highest = "baixa"
			for _, incident in ipairs(zoneIncidents) do
				local order = { baixa = 1, media = 2, alta = 3, critica = 4 }
				if (order[incident.severity] or 0) > (order[highest] or 0) then
					highest = incident.severity
				end
			end
			incidentView = {
				count = #zoneIncidents,
				severity = highest,
				summary = if view.masked then nil
					elseif self:_can(player, self._schema.Permissions.mapRestricted) then zoneIncidents[1].summary
					else nil,
			}
		end
		view.incident = incidentView
		counts[view.status] = (counts[view.status] or 0) + 1
		table.insert(zones, view)
	end
	local data = {
		grid = { columns = 4, rows = 5 },
		zones = zones,
		counts = counts,
		legend = self._schema.ZoneStatusOrder,
	}
	return self:_envelope(player, "Ops.Map", data, self:_notices())
end

function OpsCenterService._buildDivisions(self: any, player: any): any
	local viewer = self:_viewer(player)
	local rows = self:_collectRoster()
	local divisions = self:_divisionSummary(rows)
	local viewerDivision = self._schema.GetDivisionFor(viewer.division)
	for _, division in ipairs(divisions) do
		division.viewerDivision = division.code == viewerDivision.code
	end
	local withTroops = 0
	for _, division in ipairs(divisions) do
		if division.online > 0 then
			withTroops += 1
		end
	end
	local data = {
		total = #rows,
		withTroops = withTroops,
		divisions = divisions,
	}
	return self:_envelope(player, "Ops.Divisions", data, self:_notices())
end

function OpsCenterService._buildRoster(self: any, player: any): any
	local viewer = self:_viewer(player)
	local userId = viewer.userId
	local filter = self._filters[userId] or { query = "", page = 1, team = nil, division = nil, sort = "patente" }
	local rows = self:_collectRoster()
	local filtered: { any } = {}
	local query = lower(filter.query)
	for _, row in ipairs(rows) do
		local matches = true
		if query ~= "" then
			matches = string.find(lower(row.name), query, 1, true) ~= nil
				or tostring(row.userId or "") == query
		end
		if matches and filter.team ~= nil then
			matches = row.identity.teamName == filter.team
		end
		if matches and filter.division ~= nil then
			matches = self._schema.GetDivisionFor(row.identity.division).code == filter.division
		end
		if matches then
			table.insert(filtered, row)
		end
	end
	if filter.sort == "nome" then
		table.sort(filtered, function(a, b)
			return lower(a.name) < lower(b.name)
		end)
	end
	local total = #filtered
	local pageSize = self._schema.Limits.RosterPageSize
	local pages = math.max(1, math.ceil(total / pageSize))
	local page = clampInt(filter.page, 1, pages)
	local entries: { any } = {}
	local canDetail = self:_can(player, self._schema.Permissions.rosterDetail)
	local isAdmin = self:_can(player, self._schema.Permissions.admin)
	local first = (page - 1) * pageSize + 1
	for index = first, math.min(first + pageSize - 1, total) do
		local row = filtered[index]
		local identity = row.identity
		local detailMode = "hidden"
		if canDetail then
			local allowed = viewer.level >= row.level or isAdmin or row.userId == userId
			detailMode = if allowed then "full" else "masked"
		end
		table.insert(entries, {
			userId = row.userId,
			name = row.name,
			patente = identity.patente,
			level = row.level,
			divisionCode = self._schema.GetDivisionFor(identity.division).code,
			divisionTag = self._schema.GetDivisionFor(identity.division).tag,
			teamName = identity.teamName,
			degraded = identity.degraded == true,
			detail = detailMode,
			device = if detailMode == "full" then identity.device else nil,
			subdivision = if detailMode == "full" then identity.subdivision else nil,
			course = if detailMode == "full" then identity.course else nil,
		})
	end
	local data = {
		filter = filter,
		page = page,
		pageSize = pageSize,
		total = total,
		pages = pages,
		canSeeDetail = canDetail,
		entries = entries,
	}
	return self:_envelope(player, "Ops.Roster", data, self:_notices(), (if total == 0 then "empty" else nil))
end

function OpsCenterService._buildTrainings(self: any, player: any): any
	local viewer = self:_viewer(player)
	local active, scheduled, finished = {}, {}, {}
	for _, training in ipairs(self:_collectionList("trainings")) do
		local course = self._schema.GetCourse(training.course)
		local zone = self._schema.GetZone(training.location)
		local enlisted = normalizeMap(training.enlisted)
		local item = {
			id = training.id,
			course = training.course,
			courseName = if course then course.name else training.course,
			minLevel = if course then course.minLevel else 0,
			instructorUserId = training.instructorUserId,
			instructorName = training.instructorName,
			location = training.location,
			locationName = if zone then zone.name else training.location,
			seats = training.seats,
			enlisted = countKeys(enlisted),
			startsAt = training.startsAt,
			endsAt = training.endsAt,
			status = training.status,
			joined = enlisted[tostring(viewer.userId)] ~= nil,
		}
		item.canEnlist = (training.status == "active" or training.status == "scheduled")
			and not item.joined and item.enlisted < training.seats and viewer.level >= item.minLevel
		if training.status == "active" then
			table.insert(active, item)
		elseif training.status == "scheduled" then
			table.insert(scheduled, item)
		else
			table.insert(finished, item)
		end
	end
	table.sort(active, function(a, b) return a.startsAt < b.startsAt end)
	table.sort(scheduled, function(a, b) return a.startsAt < b.startsAt end)
	table.sort(finished, function(a, b) return (a.endsAt or a.startsAt) > (b.endsAt or b.startsAt) end)
	while #finished > 10 do
		table.remove(finished)
	end
	local locations: { any } = {}
	for _, zone in ipairs(self._schema.Zones) do
		table.insert(locations, { id = zone.id, name = zone.name })
	end
	local data = {
		canManage = self:_can(player, self._schema.Permissions.trainingsManage),
		active = active,
		scheduled = scheduled,
		finished = finished,
		courses = self._schema.Courses,
		locations = locations,
		counts = { active = #active, scheduled = #scheduled, maxActive = self._schema.Limits.TrainingMaxActive },
	}
	return self:_envelope(player, "Ops.Trainings", data, self:_notices(),
		(if #active + #scheduled + #finished == 0 then "empty" else nil))
end

function OpsCenterService:_announcementVisible(viewerLevel: number, announcement: any, now: number): boolean
	if type(announcement.expiresAt) == "number" and announcement.expiresAt <= now then
		return false
	end
	local audience = self._schema.Audiences[announcement.audience] or self._schema.Audiences.tropa
	return viewerLevel >= audience.minLevel
end

function OpsCenterService:_isRead(player: any, id: string): boolean
	local userId = userIdOf(player)
	local marks = userId ~= nil and self._readMarks[userId] or nil
	return marks ~= nil and marks[id] == true
end

function OpsCenterService:_visibleAnnouncements(player: any, viewerLevel: number, now: number): { any }
	local list: { any } = {}
	for _, announcement in ipairs(self:_collectionList("announcements")) do
		if self:_announcementVisible(viewerLevel, announcement, now) then
			local copy = deepCopy(announcement)
			copy.read = self:_isRead(player, announcement.id)
			table.insert(list, copy)
		end
	end
	table.sort(list, function(a, b)
		if a.pinned ~= b.pinned then
			return a.pinned == true
		end
		return (a.createdAt or 0) > (b.createdAt or 0)
	end)
	return list
end

function OpsCenterService:_unreadCount(player: any): number
	local viewerLevel = self:_level(player)
	local now = self._clock()
	local unread = 0
	for _, announcement in ipairs(self:_collectionList("announcements")) do
		if self:_announcementVisible(viewerLevel, announcement, now) and not self:_isRead(player, announcement.id) then
			unread += 1
		end
	end
	return unread
end

function OpsCenterService._buildAnnouncements(self: any, player: any): any
	local viewer = self:_viewer(player)
	local now = self._clock()
	local visible = self:_visibleAnnouncements(player, viewer.level, now)
	local items: { any } = {}
	for index, announcement in ipairs(visible) do
		if index > 20 then
			break
		end
		table.insert(items, {
			id = announcement.id,
			title = announcement.title,
			body = announcement.body,
			priority = announcement.priority,
			priorityLabel = self._schema.Priorities[announcement.priority],
			audience = announcement.audience,
			audienceLabel = (self._schema.Audiences[announcement.audience] or {}).label,
			authorName = announcement.authorName,
			createdAt = announcement.createdAt,
			pinned = announcement.pinned == true,
			read = announcement.read == true,
			expiresAt = announcement.expiresAt,
		})
	end
	local unread = self:_unreadCount(player)
	local data = {
		canPublish = self:_can(player, self._schema.Permissions.broadcast),
		unread = unread,
		total = #visible,
		truncated = #visible > #items,
		priorities = self._schema.PriorityOrder,
		audiences = self._schema.AudienceOrder,
		items = items,
	}
	return self:_envelope(player, "Ops.Announcements", data, self:_notices(), (if #items == 0 then "empty" else nil))
end

function OpsCenterService:_agendaVisible(viewerLevel: number, entry: any): boolean
	local audience = self._schema.Audiences[entry.audience] or self._schema.Audiences.tropa
	return viewerLevel >= audience.minLevel
end

function OpsCenterService._buildAgenda(self: any, player: any): any
	local viewer = self:_viewer(player)
	local now = self._clock()
	local dayStart = math.floor(now / 86400) * 86400
	local sections: { any } = {}
	local buckets: { [string]: { any } } = { hoje = {}, proximos = {}, depois = {}, anteriores = {} }
	for _, entry in ipairs(self:_collectionList("agenda")) do
		if self:_agendaVisible(viewer.level, entry) then
			local rsvps = if type(entry.rsvps) == "table" then entry.rsvps else {}
			local yes, no, maybe = 0, 0, 0
			for _, status in pairs(rsvps) do
				if status == "yes" then
					yes += 1
				elseif status == "no" then
					no += 1
				elseif status == "maybe" then
					maybe += 1
				end
			end
			local zone = self._schema.GetZone(entry.zoneId)
			local item = {
				id = entry.id,
				title = entry.title,
				description = entry.description,
				kind = entry.kind,
				kindLabel = self._schema.AgendaKinds[entry.kind],
				startsAt = entry.startsAt,
				durationMin = entry.durationMin,
				audience = entry.audience,
				audienceLabel = (self._schema.Audiences[entry.audience] or {}).label,
				zoneId = entry.zoneId,
				locationName = if zone then zone.name else nil,
				authorName = entry.authorName,
				rsvp = rsvps[tostring(viewer.userId)],
				rsvpCounts = { yes = yes, no = no, maybe = maybe },
			}
			local start = entry.startsAt
			if start >= dayStart and start < dayStart + 86400 then
				table.insert(buckets.hoje, item)
			elseif start >= dayStart + 86400 and start < dayStart + 8 * 86400 then
				table.insert(buckets.proximos, item)
			elseif start >= dayStart + 8 * 86400 then
				table.insert(buckets.depois, item)
			elseif start >= dayStart - 7 * 86400 and start < dayStart then
				table.insert(buckets.anteriores, item)
			end
		end
	end
	table.sort(buckets.hoje, function(a, b) return a.startsAt < b.startsAt end)
	table.sort(buckets.proximos, function(a, b) return a.startsAt < b.startsAt end)
	table.sort(buckets.depois, function(a, b) return a.startsAt < b.startsAt end)
	table.sort(buckets.anteriores, function(a, b) return a.startsAt > b.startsAt end)
	for _, section in ipairs({
		{ id = "hoje", label = "Hoje" },
		{ id = "proximos", label = "Próximos 7 dias" },
		{ id = "depois", label = "Depois" },
		{ id = "anteriores", label = "Últimos 7 dias" },
	}) do
		local items = buckets[section.id]
		while #items > 20 do
			table.remove(items)
		end
		table.insert(sections, { id = section.id, label = section.label, items = items })
	end
	local data = {
		canManage = self:_can(player, self._schema.Permissions.agendaManage),
		sections = sections,
		kinds = self._schema.AgendaKindOrder,
		audiences = self._schema.AudienceOrder,
		rsvpStatuses = self._schema.RsvpOrder,
	}
	local total = 0
	for _, section in ipairs(sections) do
		total += #section.items
	end
	return self:_envelope(player, "Ops.Agenda", data, self:_notices(), (if total == 0 then "empty" else nil))
end

function OpsCenterService:_nextAgenda(player: any, now: number): any?
	local viewerLevel = self:_level(player)
	local best: any? = nil
	for _, entry in ipairs(self:_collectionList("agenda")) do
		if entry.startsAt >= now and self:_agendaVisible(viewerLevel, entry) then
			if best == nil or entry.startsAt < best.startsAt then
				best = entry
			end
		end
	end
	if best == nil then
		return nil
	end
	local zone = self._schema.GetZone(best.zoneId)
	return {
		id = best.id,
		title = best.title,
		kind = best.kind,
		startsAt = best.startsAt,
		locationName = if zone then zone.name else nil,
	}
end

function OpsCenterService:_latestAnnouncement(player: any, now: number): any?
	local visible = self:_visibleAnnouncements(player, self:_level(player), now)
	local latest: any? = nil
	for _, announcement in ipairs(visible) do
		if latest == nil or (announcement.createdAt or 0) > (latest.createdAt or 0) then
			latest = announcement
		end
	end
	if latest == nil then
		return nil
	end
	return { id = latest.id, title = latest.title, priority = latest.priority, read = latest.read == true }
end

function OpsCenterService._buildStats(self: any, player: any): any
	local now = self._clock()
	local rows = self:_collectRoster()
	local byTeam: { [string]: number } = {}
	local degraded = 0
	for _, row in ipairs(rows) do
		local team = if type(row.identity.teamName) == "string" then row.identity.teamName else "Sem time"
		byTeam[team] = (byTeam[team] or 0) + 1
		if row.identity.degraded == true then
			degraded += 1
		end
	end
	local teamList: { any } = {}
	for team, count in pairs(byTeam) do
		table.insert(teamList, { team = team, count = count })
	end
	table.sort(teamList, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.team < b.team
	end)
	local trainings = self:_collectionList("trainings")
	local active, scheduled, finishedToday, seatsUsed = 0, 0, 0, 0
	local dayStart = math.floor(now / 86400) * 86400
	for _, training in ipairs(trainings) do
		seatsUsed += countKeys(normalizeMap(training.enlisted))
		if training.status == "active" then
			active += 1
		elseif training.status == "scheduled" then
			scheduled += 1
		elseif isFiniteNumber(training.endsAt) and training.endsAt >= dayStart then
			finishedToday += 1
		end
	end
	local incidents = self:_incidents()
	local bySeverity: { [string]: number } = { baixa = 0, media = 0, alta = 0, critica = 0 }
	for _, incident in ipairs(incidents) do
		bySeverity[incident.severity] = (bySeverity[incident.severity] or 0) + 1
	end
	local announcements = self:_collectionList("announcements")
	local urgent = 0
	for _, announcement in ipairs(announcements) do
		if announcement.priority == "urgent" then
			urgent += 1
		end
	end
	local agenda = self:_collectionList("agenda")
	local agendaToday, agendaNext7d = 0, 0
	for _, entry in ipairs(agenda) do
		if entry.startsAt >= dayStart and entry.startsAt < dayStart + 86400 then
			agendaToday += 1
		end
		if entry.startsAt >= now and entry.startsAt < now + 7 * 86400 then
			agendaNext7d += 1
		end
	end
	local economy = { available = false }
	if self:_can(player, self._schema.Permissions.statsFull) and self._economy ~= nil and type(self._economy.GetSummary) == "function" then
		local ok, summary = pcall(self._economy.GetSummary)
		if ok and type(summary) == "table" then
			economy = {
				available = true,
				circulating = if isFiniteNumber(summary.circulating) then summary.circulating else nil,
				operations24h = if isFiniteNumber(summary.operations24h) then summary.operations24h else nil,
			}
		end
	end
	local levels: { [string]: number } = { comando = 0, oficial = 0, graduado = 0, praca = 0, semNivel = 0 }
	for _, row in ipairs(rows) do
		local tier = self._schema.TierForLevel(row.level)
		if tier ~= nil then
			levels[tier.id] += 1
		else
			levels.semNivel += 1
		end
	end
	local data = {
		online = { total = #rows, byTeam = teamList, degraded = degraded },
		levels = levels,
		trainings = { active = active, scheduled = scheduled, finishedToday = finishedToday, seatsUsed = seatsUsed },
		announcements = { total = #announcements, urgent = urgent },
		agenda = { today = agendaToday, next7d = agendaNext7d },
		incidents = { open = #incidents, bySeverity = bySeverity },
		economy = economy,
	}
	return self:_envelope(player, "Ops.Stats", data, self:_notices())
end

function OpsCenterService._buildAdmin(self: any, player: any): any
	local viewer = self:_viewer(player)
	local snapshot = nil
	if self._permissions ~= nil and type(self._permissions.GetSnapshot) == "function" then
		local ok, result = pcall(self._permissions.GetSnapshot, self._permissions, player)
		if ok and type(result) == "table" then
			snapshot = result
		end
	end
	local permissionList: { string } = {}
	if snapshot ~= nil and type(snapshot.permissions) == "table" then
		for name, allowed in pairs(snapshot.permissions) do
			if allowed == true then
				table.insert(permissionList, name)
			end
		end
	end
	table.sort(permissionList)
	local grants: { any } = {}
	if snapshot ~= nil and type(snapshot.grants) == "table" then
		for _, grant in ipairs(snapshot.grants) do
			table.insert(grants, {
				permission = grant.permission,
				source = grant.source,
				expiresAt = grant.expiresAt,
			})
		end
	end
	local degraded: { string } = {}
	for key in pairs(self._degraded) do
		table.insert(degraded, key)
	end
	table.sort(degraded)
	local data = {
		viewer = {
			name = viewer.name,
			role = snapshot and snapshot.role or viewer.role,
			level = snapshot and snapshot.level or viewer.level,
			patente = viewer.patente,
			division = viewer.division,
			permissions = permissionList,
			grants = grants,
		},
		service = {
			version = OpsCenterService.Version,
			schemaVersion = self._schema.Version,
			startedAt = self._startedAt,
			uptime = math.max(0, self._clock() - self._startedAt),
			started = self._started,
		},
		dependencies = self:_health(),
		collections = {
			announcements = countKeys(self._collections.announcements or {}),
			agenda = countKeys(self._collections.agenda or {}),
			trainings = countKeys(self._collections.trainings or {}),
		},
		audit = {
			available = self._audit ~= nil and type(self._audit.Query) == "function",
			canQuery = self:_can(player, self._schema.Permissions.audit),
		},
		degraded = degraded,
	}
	return self:_envelope(player, "Ops.Admin", data, self:_notices())
end

-- ===== API de leitura =====

function OpsCenterService.GetScreens(self: any, player: any): { any }
	local list: { any } = {}
	local guard = self._playerGuard
	if not guard(player) then
		return list
	end
	for _, screen in ipairs(self._schema.Screens) do
		table.insert(list, {
			id = screen.id,
			title = screen.title,
			order = screen.order,
			available = self:_can(player, screen.permission),
		})
	end
	return list
end

function OpsCenterService.GetView(self: any, player: any, screenId: any): (boolean, string?, any?)
	if not self._started then
		return false, "NOT_READY"
	end
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	local screen = self._schema.GetScreen(screenId)
	if screen == nil then
		return false, "UNKNOWN_SCREEN"
	end
	if not self:_can(player, screen.permission) then
		self:_emit(self._schema.Events.ActionDenied, {
			userId = userIdOf(player),
			screenId = screenId,
			permission = screen.permission,
			reason = "view",
		})
		return false, "DENIED"
	end
	local builder = ({
		["Ops.Overview"] = self._buildOverview,
		["Ops.Map"] = self._buildMap,
		["Ops.Divisions"] = self._buildDivisions,
		["Ops.Roster"] = self._buildRoster,
		["Ops.Trainings"] = self._buildTrainings,
		["Ops.Announcements"] = self._buildAnnouncements,
		["Ops.Agenda"] = self._buildAgenda,
		["Ops.Stats"] = self._buildStats,
		["Ops.Admin"] = self._buildAdmin,
	})[screenId]
	if builder == nil then
		return false, "UNKNOWN_SCREEN"
	end
	local ok, payload = pcall(builder, self, player)
	if not ok then
		log(self, "OpsCenterService: falha ao montar " .. screenId .. ": " .. tostring(payload))
		self:_degrade("view:" .. screenId, "BUILD_FAILED")
		return false, "INTERNAL"
	end
	return true, nil, payload
end

function OpsCenterService.Open(self: any, player: any, screenId: any?): (boolean, string?, any?)
	local resolved = screenId or self._schema.ScreenIds.Overview
	local ok, code, payload = self:GetView(player, resolved)
	if not ok then
		return false, code
	end
	local interface = self._interface
	if interface ~= nil and type(interface.Open) == "function" then
		local opened, openCode = interface:Open(player, resolved, payload)
		if not opened then
			return false, openCode
		end
	end
	if interface ~= nil and type(interface.SetHudState) == "function" and resolved == self._schema.ScreenIds.Overview then
		pcall(interface.SetHudState, interface, player, "OpsStatus", { status = payload.data.status.code })
	end
	self:_emit(self._schema.Events.Opened, { userId = userIdOf(player), screenId = resolved })
	return true, nil, payload
end

function OpsCenterService.Close(self: any, player: any, screenId: any): (boolean, string?)
	if not self._playerGuard(player) or type(screenId) ~= "string" then
		return false, "INVALID_ARG"
	end
	local interface = self._interface
	if interface ~= nil and type(interface.Close) == "function" then
		interface:Close(player, screenId)
	end
	self:_emit(self._schema.Events.Closed, { userId = userIdOf(player), screenId = screenId })
	return true, nil
end

-- ===== Escrita: comunicados =====

function OpsCenterService.PublishAnnouncement(self: any, player: any, spec: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.broadcast) then
		self:_emit(self._schema.Events.ActionDenied, { userId = userIdOf(player), action = "publish", permission = self._schema.Permissions.broadcast })
		return false, "DENIED"
	end
	local ok, field, cleaned = self._schema.ValidateAnnouncement(spec)
	if not ok then
		return false, "INVALID_ARG", { field = field }
	end
	if not self:_textAllowed(cleaned.title, cleaned.body) then
		return false, "INVALID_ARG", { field = "text" }
	end
	if countKeys(self._collections.announcements) >= self._schema.Limits.AnnouncementList then
		return false, "LIMIT_REACHED"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Announcements:publish", self:_cooldown("Ops.Announcements:publish"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end	local viewer = self:_viewer(player)
	local now = self._clock()
	local record = {
		id = self:_nextId("AN"),
		title = cleaned.title,
		body = cleaned.body,
		priority = cleaned.priority,
		audience = cleaned.audience,
		pinned = cleaned.pinned,
		expiresAt = cleaned.expiresAt,
		authorUserId = viewer.userId,
		authorName = viewer.name,
		createdAt = now,
	}
	local saved, saveCode = self:_mutate("announcements", function(draft)
		draft[record.id] = record
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.announcement.published",
		actor = self:_actor(player),
		action = "publish",
		detail = { id = record.id, audience = record.audience, priority = record.priority },
	})
	self:_notifyAll({
		template = "OpsCenter.Announcement",
		severity = if record.priority == "urgent" then "warning" else "info",
		tag = "ops-announcement-" .. record.id,
		data = { title = record.title },
	})
	self:_emit(self._schema.Events.AnnouncementPublished, {
		id = record.id,
		authorUserId = record.authorUserId,
		audience = record.audience,
		priority = record.priority,
	})
	return true, nil, deepFreeze(deepCopy(record))
end

function OpsCenterService.MarkAnnouncementRead(self: any, player: any, id: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.board) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) then
		return false, "INVALID_ARG", { field = "id" }
	end
	local announcement = self._collections.announcements[id]
	if announcement == nil or not self:_announcementVisible(self:_level(player), announcement, self._clock()) then
		return false, "NOT_FOUND"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Announcements:markRead", self:_cooldown("Ops.Announcements:markRead"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local userId = userIdOf(player)
	if userId ~= nil then
		local marks = self._readMarks[userId]
		if marks == nil then
			marks = {}
			self._readMarks[userId] = marks
		end
		marks[id] = true
	end
	local data = self._data
	if data ~= nil and type(data.Update) == "function" then
		pcall(data.Update, data, player, "opsCenter", function(old: any)
			local profile = if type(old) == "table" then old else {}
			local read = if type(profile.read) == "table" then profile.read else {}
			read[id] = true
			profile.read = read
			return profile
		end)
	end
	self:_emit(self._schema.Events.AnnouncementRead, { userId = userId, id = id })
	return true, nil, { id = id, unread = self:_unreadCount(player) }
end

function OpsCenterService.PinAnnouncement(self: any, player: any, id: any, pinned: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.broadcast) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) then
		return false, "INVALID_ARG", { field = "id" }
	end
	if pinned ~= nil and type(pinned) ~= "boolean" then
		return false, "INVALID_ARG", { field = "pinned" }
	end
	if self._collections.announcements[id] == nil then
		return false, "NOT_FOUND"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Announcements:pin", self:_cooldown("Ops.Announcements:pin"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local resolved: boolean? = pinned
	local saved, saveCode = self:_mutate("announcements", function(draft)
		local item = draft[id]
		if item ~= nil then
			item.pinned = if resolved ~= nil then resolved else not item.pinned
		end
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.announcement.pinned",
		actor = self:_actor(player),
		action = "pin",
		detail = { id = id, pinned = self._collections.announcements[id].pinned == true },
	})
	return true, nil, { id = id, pinned = self._collections.announcements[id].pinned == true }
end

-- ===== Escrita: agenda =====

function OpsCenterService.AddAgendaEntry(self: any, player: any, spec: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.agendaManage) then
		self:_emit(self._schema.Events.ActionDenied, { userId = userIdOf(player), action = "addEntry", permission = self._schema.Permissions.agendaManage })
		return false, "DENIED"
	end
	local ok, field, cleaned = self._schema.ValidateAgendaEntry(spec)
	if not ok then
		return false, "INVALID_ARG", { field = field }
	end
	if cleaned.startsAt < self._clock() then
		return false, "CONFLICT", { field = "startsAt" }
	end
	if not self:_textAllowed(cleaned.title, cleaned.description) then
		return false, "INVALID_ARG", { field = "text" }
	end
	if countKeys(self._collections.agenda) >= self._schema.Limits.AgendaList then
		return false, "LIMIT_REACHED"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Agenda:addEntry", self:_cooldown("Ops.Agenda:addEntry"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local viewer = self:_viewer(player)
	local record = {
		id = self:_nextId("AG"),
		title = cleaned.title,
		description = cleaned.description,
		kind = cleaned.kind,
		startsAt = cleaned.startsAt,
		durationMin = cleaned.durationMin,
		audience = cleaned.audience,
		zoneId = cleaned.zoneId,
		authorUserId = viewer.userId,
		authorName = viewer.name,
		createdAt = self._clock(),
		rsvps = {},
	}
	local saved, saveCode = self:_mutate("agenda", function(draft)
		draft[record.id] = record
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.agenda.added",
		actor = self:_actor(player),
		action = "addEntry",
		detail = { id = record.id, kind = record.kind, audience = record.audience },
	})
	self:_notifyAll({
		template = "OpsCenter.Agenda",
		severity = "info",
		tag = "ops-agenda-" .. record.id,
		data = { title = record.title },
	})
	self:_emit(self._schema.Events.AgendaChanged, { id = record.id, action = "added", authorUserId = record.authorUserId })
	return true, nil, deepFreeze(deepCopy(record))
end

function OpsCenterService.RemoveAgendaEntry(self: any, player: any, id: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.agendaManage) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) then
		return false, "INVALID_ARG", { field = "id" }
	end
	if self._collections.agenda[id] == nil then
		return false, "NOT_FOUND"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Agenda:removeEntry", self:_cooldown("Ops.Agenda:removeEntry"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local saved, saveCode = self:_mutate("agenda", function(draft)
		draft[id] = nil
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.agenda.removed",
		actor = self:_actor(player),
		action = "removeEntry",
		detail = { id = id },
	})
	self:_emit(self._schema.Events.AgendaChanged, { id = id, action = "removed", authorUserId = userIdOf(player) })
	return true, nil, { id = id }
end

function OpsCenterService.SetRsvp(self: any, player: any, id: any, status: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.board) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) or not self._schema.ValidateRsvpStatus(status) then
		return false, "INVALID_ARG"
	end
	local entry = self._collections.agenda[id]
	if entry == nil or not self:_agendaVisible(self:_level(player), entry) then
		return false, "NOT_FOUND"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Agenda:rsvp", self:_cooldown("Ops.Agenda:rsvp"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local userId = userIdOf(player)
	local saved, saveCode = self:_mutate("agenda", function(draft)
		local item = draft[id]
		if item ~= nil then
			local rsvps = if type(item.rsvps) == "table" then item.rsvps else {}
			rsvps[tostring(userId)] = status
			item.rsvps = rsvps
		end
	end)
	if not saved then
		return false, saveCode
	end
	local rsvps = if type(self._collections.agenda[id].rsvps) == "table" then self._collections.agenda[id].rsvps else {}
	local counts = { yes = 0, no = 0, maybe = 0 }
	for _, value in pairs(rsvps) do
		if counts[value] ~= nil then
			counts[value] += 1
		end
	end
	return true, nil, { id = id, status = status, counts = counts }
end

-- ===== Escrita: treinamentos =====

function OpsCenterService.StartTraining(self: any, player: any, spec: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.trainingsManage) then
		self:_emit(self._schema.Events.ActionDenied, { userId = userIdOf(player), action = "start", permission = self._schema.Permissions.trainingsManage })
		return false, "DENIED"
	end
	local ok, field, cleaned = self._schema.ValidateTraining(spec)
	if not ok then
		return false, "INVALID_ARG", { field = field }
	end
	local course = self._schema.GetCourse(cleaned.course)
	local level = self:_level(player)
	if course ~= nil and level < course.minLevel and not self:_can(player, self._schema.Permissions.admin) then
		return false, "DENIED", { field = "course", minLevel = course.minLevel }
	end
	local active = 0
	for _, training in ipairs(self:_collectionList("trainings")) do
		if training.status == "active" then
			active += 1
		end
		if training.status ~= "finished" and training.course == cleaned.course then
			return false, "DUPLICATE", { course = cleaned.course }
		end
	end
	if active >= self._schema.Limits.TrainingMaxActive then
		return false, "LIMIT_REACHED"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Trainings:start", self:_cooldown("Ops.Trainings:start"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local viewer = self:_viewer(player)
	local now = self._clock()
	local startsAt = cleaned.startsAt or now
	local record = {
		id = self:_nextId("TR"),
		course = cleaned.course,
		location = cleaned.location,
		seats = cleaned.seats,
		instructorUserId = viewer.userId,
		instructorName = viewer.name,
		startsAt = startsAt,
		status = if startsAt > now then "scheduled" else "active",
		createdAt = now,
		enlisted = {},
	}
	local saved, saveCode = self:_mutate("trainings", function(draft)
		draft[record.id] = record
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.training.started",
		actor = self:_actor(player),
		action = "start",
		detail = { id = record.id, course = record.course, location = record.location },
	})
	local zone = self._schema.GetZone(record.location)
	self:_notifyAll({
		template = "OpsCenter.Training",
		severity = "info",
		tag = "ops-training-" .. record.id,
		data = { course = if course then course.name else record.course, location = if zone then zone.name else record.location },
	})
	self:_emit(self._schema.Events.TrainingStarted, {
		id = record.id,
		course = record.course,
		instructorUserId = record.instructorUserId,
		location = record.location,
	})
	return true, nil, deepFreeze(deepCopy(record))
end

function OpsCenterService.FinishTraining(self: any, player: any, id: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.trainingsManage) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) then
		return false, "INVALID_ARG", { field = "id" }
	end
	local training = self._collections.trainings[id]
	if training == nil then
		return false, "NOT_FOUND"
	end
	if training.status == "finished" then
		return false, "CONFLICT", { field = "status" }
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Trainings:finish", self:_cooldown("Ops.Trainings:finish"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local now = self._clock()
	local saved, saveCode = self:_mutate("trainings", function(draft)
		local item = draft[id]
		if item ~= nil then
			item.status = "finished"
			item.endsAt = now
		end
	end)
	if not saved then
		return false, saveCode
	end
	self:_recordAudit({
		category = "Admin",
		type = "ops.training.finished",
		actor = self:_actor(player),
		action = "finish",
		detail = { id = id },
	})
	self:_emit(self._schema.Events.TrainingFinished, { id = id, byUserId = userIdOf(player) })
	return true, nil, { id = id, status = "finished", endsAt = now }
end

function OpsCenterService.EnlistTraining(self: any, player: any, id: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.trainings) then
		return false, "DENIED"
	end
	if not self._schema.ValidateId(id) then
		return false, "INVALID_ARG", { field = "id" }
	end
	local training = self._collections.trainings[id]
	if training == nil or training.status == "finished" then
		return false, "NOT_FOUND"
	end
	local course = self._schema.GetCourse(training.course)
	if course ~= nil and self:_level(player) < course.minLevel then
		return false, "DENIED", { field = "course", minLevel = course.minLevel }
	end
	local userId = userIdOf(player)
	if userId == nil then
		return false, "INVALID_ARG"
	end
	local enlisted = normalizeMap(training.enlisted)
	if enlisted[tostring(userId)] ~= nil then
		return false, "DUPLICATE"
	end
	local seats = if isFiniteNumber(training.seats) then training.seats else 0
	if countKeys(enlisted) >= seats then
		return false, "LIMIT_REACHED", { field = "seats" }
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Trainings:enlist", self:_cooldown("Ops.Trainings:enlist"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local name = self:_viewer(player).name
	local now = self._clock()
	local saved, saveCode = self:_mutate("trainings", function(draft)
		local item = draft[id]
		if item ~= nil then
			local list = normalizeMap(item.enlisted)
			list[tostring(userId)] = { userId = userId, name = name, at = now }
			item.enlisted = list
		end
	end)
	if not saved then
		return false, saveCode
	end
	self:_emit(self._schema.Events.TrainingEnlisted, { id = id, userId = userId })
	return true, nil, { id = id, enlisted = countKeys(normalizeMap(self._collections.trainings[id].enlisted)) }
end

-- ===== Acoes do cliente =====

function OpsCenterService.SetRosterFilter(self: any, player: any, spec: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.roster) then
		return false, "DENIED"
	end
	local ok, field, cleaned = self._schema.ValidateRosterFilter(spec, self._schema.Limits)
	if not ok then
		return false, "INVALID_ARG", { field = field }
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Roster:setFilter", self:_cooldown("Ops.Roster:setFilter"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local userId = userIdOf(player)
	if userId ~= nil then
		self._filters[userId] = cleaned
	end
	return true, nil, cleaned
end

function OpsCenterService.SelectZone(self: any, player: any, zoneId: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.map) then
		return false, "DENIED"
	end
	local zone = self._schema.GetZone(zoneId)
	if zone == nil then
		return false, "NOT_FOUND"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Map:selectZone", self:_cooldown("Ops.Map:selectZone"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local viewer = self:_viewer(player)
	local view = self:_zoneView(player, viewer, zone)
	return true, nil, view
end

function OpsCenterService.QueryAudit(self: any, player: any, filter: any, limit: any?): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.audit) then
		self:_emit(self._schema.Events.ActionDenied, { userId = userIdOf(player), action = "queryAudit", permission = self._schema.Permissions.audit })
		return false, "DENIED"
	end
	local audit = self._audit
	if audit == nil or type(audit.Query) ~= "function" then
		return false, "NOT_READY"
	end
	local ok, field, cleaned = self._schema.ValidateAuditQuery(filter, limit)
	if not ok then
		return false, "INVALID_ARG", { field = field }
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Admin:queryAudit", self:_cooldown("Ops.Admin:queryAudit"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	local queried, ok, result = pcall(audit.Query, audit, cleaned.filter, cleaned.limit)
	if not queried or ok ~= true then
		return false, "STORE_UNAVAILABLE"
	end
	local entries = if type(result) == "table" then result else {}
	return true, nil, {
		filter = cleaned.filter,
		limit = cleaned.limit,
		entries = deepFreeze(deepCopy(entries)),
	}
end

function OpsCenterService.Refresh(self: any, player: any): (boolean, string?, any?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if not self:_can(player, self._schema.Permissions.admin) then
		return false, "DENIED"
	end
	local ready, retryIn = self:_takeCooldown(player, "Ops.Admin:refresh", self:_cooldown("Ops.Admin:refresh"))
	if not ready then
		return false, "COOLDOWN", { retryIn = retryIn }
	end
	return true, nil, { refreshedAt = self._clock() }
end

function OpsCenterService.HandleAction(self: any, player: any, screenId: any, action: any, payload: any): (boolean, string?, any?)
	if not self._started then
		return false, "NOT_READY"
	end
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	local spec = self._schema.GetActionSpec(screenId, action)
	if spec == nil then
		return false, "UNKNOWN_ACTION"
	end
	if not self:_can(player, spec.permission) then
		self:_emit(self._schema.Events.ActionDenied, {
			userId = userIdOf(player),
			screenId = screenId,
			action = action,
			permission = spec.permission,
		})
		return false, "DENIED"
	end
	local args = if type(payload) == "table" then payload else {}
	if screenId == self._schema.ScreenIds.Announcements then
		if action == "markRead" then
			return self:MarkAnnouncementRead(player, args.id)
		elseif action == "publish" then
			return self:PublishAnnouncement(player, args)
		elseif action == "pin" then
			return self:PinAnnouncement(player, args.id, args.pinned)
		end
	elseif screenId == self._schema.ScreenIds.Agenda then
		if action == "addEntry" then
			return self:AddAgendaEntry(player, args)
		elseif action == "removeEntry" then
			return self:RemoveAgendaEntry(player, args.id)
		elseif action == "rsvp" then
			return self:SetRsvp(player, args.id, args.status)
		end
	elseif screenId == self._schema.ScreenIds.Trainings then
		if action == "start" then
			return self:StartTraining(player, args)
		elseif action == "finish" then
			return self:FinishTraining(player, args.id)
		elseif action == "enlist" then
			return self:EnlistTraining(player, args.id)
		end
	elseif screenId == self._schema.ScreenIds.Roster then
		if action == "setFilter" then
			return self:SetRosterFilter(player, args)
		end
	elseif screenId == self._schema.ScreenIds.Map then
		if action == "selectZone" then
			return self:SelectZone(player, args.zoneId)
		end
	elseif screenId == self._schema.ScreenIds.Admin then
		if action == "queryAudit" then
			return self:QueryAudit(player, args.filter, args.limit)
		elseif action == "refresh" then
			return self:Refresh(player)
		end
	end
	return false, "UNKNOWN_ACTION"
end

function OpsCenterService.Release(self: any, player: any): ()
	local userId = userIdOf(player)
	if userId ~= nil then
		self._filters[userId] = nil
		self._cooldowns[userId] = nil
	end
	local interface = self._interface
	if interface ~= nil and type(interface.CloseAll) == "function" then
		pcall(interface.CloseAll, interface, player)
	end
end

return OpsCenterService
