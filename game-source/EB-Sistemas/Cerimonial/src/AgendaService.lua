--!strict
--[[
	AgendaService - agenda institucional (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Responsabilidade unica: ser o dono do calendario institucional e do boletim
	de comunicados - entradas (evento, treinamento, formatura, cerimonia,
	reuniao, operacao), RSVP, publicacao de comunicados e marcas de leitura -
	com autorizacao, auditoria e eventos. Persistencia sempre pelo DataService:

	  - perfil  : namespace "agenda" (marcas de leitura)
	  - catalogo: store global "EBAgenda_v1" (entradas, comunicados, meta)

	Fronteira com o Centro de Operacoes (Equipe 8): o Centro e a sala de
	situacao (mapa, efetivo, sessao de treinamento, painel); a Agenda e o
	calendario institucional. A aba Ops.Agenda deve consumir esta Agenda em
	vez de manter uma colecao propria (integracao futura, fora do staging).

	Protocolo: Init(deps) -> Start() -> Stop(); Reset() so para testes.

	Dependencias injetadas:
	  data          : { Get, Update, IsLoaded? }                  (obrigatoria)
	  permissions   : { Has, GetLevel }                            (obrigatoria)
	  schema        : AgendaSchema-like                           (obrigatoria)
	  store         : store global { Get, Update, Set? }           (opcional; ausente = memoria)
	  notifications : NotificationService-like { NotifyAll }      (opcional)
	  audit, events, clock, logger, config                         (opcionais)

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local AgendaService = {}

AgendaService.Name = "AgendaService"
AgendaService.Dependencies = { "DataService", "PermissionService", "EventService" }
AgendaService.Version = "0.1.0"

AgendaService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_FOUND = "NOT_FOUND",
	DENIED = "DENIED",
	DUPLICATE = "DUPLICATE",
	LIMIT_REACHED = "LIMIT_REACHED",
	PAST_DATE = "PAST_DATE",
	INVALID_STATE = "INVALID_STATE",
	SAVE_FAILED = "SAVE_FAILED",
	NOT_LOADED = "NOT_LOADED",
})

AgendaService.Permissions = table.freeze({
	Access = "agenda.access", -- ler o calendario e o boletim
	Manage = "agenda.manage", -- criar/editar/cancelar/fixar entradas
	Announce = "agenda.announce", -- publicar/fixar/remover comunicados
	Admin = "agenda.admin", -- override administrativo
})

-- ===== Estado do singleton (limpo por Reset) =====

AgendaService._deps = nil :: any
AgendaService._config = nil :: any
AgendaService._started = false
AgendaService._store = nil :: any
AgendaService._entries = {} :: any
AgendaService._notices = {} :: any
AgendaService._memorySeq = 0

-- ===== Helpers locais =====

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isInteger(value: any): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

local function isUid(value: any): boolean
	return isInteger(value) and value >= 0
end

local function isPlayerLike(value: any): boolean
	return type(value) == "table" and isUid(value.UserId) and type(value.Name) == "string"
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
	if type(value) ~= "table" then
		return value
	end
	local tableLib: any = table
	if type(tableLib.isfrozen) == "function" and tableLib.isfrozen(value) then
		return value
	end
	for _, child in pairs(value) do
		deepFreeze(child)
	end
	if table.freeze then
		return table.freeze(value)
	end
	return value
end

local function platformClock(): number
	local globals: any = getfenv(0)
	local osLib = globals.os
	if osLib ~= nil and type(osLib.clock) == "function" then
		return osLib.clock()
	end
	return 0
end

local function countKeys(value: any): number
	local count = 0
	if type(value) == "table" then
		for _ in pairs(value) do
			count += 1
		end
	end
	return count
end

local function memoryStore(): any
	local rows: any = {}
	local store = {}
	function store:Get(key: string): any
		return deepCopy(rows[key])
	end
	function store:Set(key: string, value: any): boolean
		rows[key] = deepCopy(value)
		return true
	end
	function store:Update(key: string, transform: (any) -> any): (boolean, any)
		local newValue = transform(deepCopy(rows[key]))
		rows[key] = deepCopy(newValue)
		return true, deepCopy(newValue)
	end
	return store
end

-- ===== Ciclo de vida =====

function AgendaService.Init(deps: any): ()
	assert(AgendaService._deps == nil, "AgendaService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "AgendaService: deps obrigatorio")

	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"AgendaService: deps.data.Get/Update obrigatorios")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function" and type(deps.permissions.GetLevel) == "function",
		"AgendaService: deps.permissions.Has/GetLevel obrigatorios")

	local schema = deps.schema
	assert(type(schema) == "table", "AgendaService: deps.schema obrigatorio")
	for _, method in ipairs({ "Normalize", "Validate", "ValidateEntry", "ValidateNotice", "CleanText", "IsId", "IsEnum", "CanViewAudience" }) do
		assert(type(schema[method]) == "function", "AgendaService: schema." .. method .. " obrigatorio")
	end
	assert(type(schema.Namespaces) == "table" and type(schema.Namespaces.Agenda) == "string",
		"AgendaService: schema.Namespaces.Agenda obrigatorio")
	assert(type(schema.StoreKeys) == "table" and type(schema.StoreKeys.Entries) == "string",
		"AgendaService: schema.StoreKeys obrigatorio")
	assert(type(schema.Events) == "table" and type(schema.Events.EntryAdded) == "string",
		"AgendaService: schema.Events obrigatorio")

	if deps.store ~= nil then
		assert(type(deps.store) == "table" and type(deps.store.Get) == "function" and type(deps.store.Update) == "function",
			"AgendaService: deps.store.Get/Update obrigatorios")
	end
	if deps.notifications ~= nil then
		assert(type(deps.notifications) == "table" and type(deps.notifications.NotifyAll) == "function",
			"AgendaService: notifications.NotifyAll obrigatorio quando notifications e injetado")
	end

	AgendaService._deps = {
		data = deps.data,
		permissions = deps.permissions,
		schema = schema,
		notifications = deps.notifications,
		audit = deps.audit,
		events = deps.events,
		clock = deps.clock or platformClock,
		logger = deps.logger or print,
	}
	AgendaService._store = if deps.store ~= nil then deps.store else memoryStore()
	AgendaService._entries = {}
	AgendaService._notices = {}
	AgendaService._memorySeq = 0

	local config = if type(deps.config) == "table" then deps.config else {}
	local limits: { [string]: number } = {}
	if type(schema.Limits) == "table" then
		for name, limit in pairs(schema.Limits) do
			if type(name) == "string" and isInteger(limit) and limit >= 1 then
				limits[name] = limit
			end
		end
	end
	if type(config.Limits) == "table" then
		for name, limit in pairs(config.Limits) do
			if type(name) == "string" and isInteger(limit) and limit >= 1 then
				limits[name] = limit
			end
		end
	end

	AgendaService._config = {
		AllowPastEntries = config.AllowPastEntries == true,
		Limits = limits,
	}
end

function AgendaService.Start(): ()
	assert(AgendaService._deps ~= nil, "AgendaService: Start sem Init")
	assert(not AgendaService._started, "AgendaService: Start chamado duas vezes")
	AgendaService._started = true
	AgendaService:_loadFromStore()
end

function AgendaService.Stop(): ()
	AgendaService._started = false
end

-- Apenas testes: limpa o singleton.
function AgendaService.Reset(): ()
	AgendaService._deps = nil
	AgendaService._config = nil
	AgendaService._started = false
	AgendaService._store = nil
	AgendaService._entries = {}
	AgendaService._notices = {}
	AgendaService._memorySeq = 0
end

-- ===== Internos =====

function AgendaService:_now(): number
	return self._deps.clock()
end

function AgendaService:_log(message: string): ()
	self._deps.logger(message)
end

function AgendaService:_emit(name: any, payload: any): ()
	local events = self._deps.events
	if events == nil or type(events.Emit) ~= "function" then
		return
	end
	pcall(function()
		events:Emit(name, payload)
	end)
end

function AgendaService:_audit(actor: any, target: any, recordType: string, action: string, outcome: string, detail: any?): ()
	local audit = self._deps.audit
	if audit == nil or type(audit.Record) ~= "function" then
		return
	end

	local cleanDetail: any = nil
	if type(detail) == "table" then
		cleanDetail = {}
		local count = 0
		for key, value in pairs(detail) do
			local valueType = type(value)
			if count < 16 and type(key) == "string" and #key <= 64 then
				if valueType == "string" then
					cleanDetail[key] = string.sub(value, 1, 128)
					count += 1
				elseif valueType == "number" and isFiniteNumber(value) then
					cleanDetail[key] = value
					count += 1
				elseif valueType == "boolean" then
					cleanDetail[key] = value
					count += 1
				end
			end
		end
	end

	local ok, err = pcall(function()
		audit:Record({
			category = "Admin",
			type = string.sub(recordType, 1, 80),
			actor = if isPlayerLike(actor) then { kind = "player", uid = actor.UserId } else { kind = "system" },
			target = if isPlayerLike(target) then { kind = "player", uid = target.UserId } else { kind = "none" },
			action = string.sub(action, 1, 120),
			outcome = outcome,
			detail = cleanDetail,
			severity = if outcome == "denied" or outcome == "failed" then "low" else "info",
		})
	end)
	if not ok then
		self:_log("[AgendaService] auditoria falhou: " .. tostring(err))
	end
end

function AgendaService:_deny(actor: any, permission: string, action: string, code: string?): ()
	self:_emit(self._deps.schema.Events.Denied, {
		actorUserId = if isPlayerLike(actor) then actor.UserId else nil,
		permission = permission,
		action = action,
		code = code,
	})
	self:_audit(actor, nil, "agenda." .. action, permission, "denied", { code = code })
end

function AgendaService:_has(actor: any, permission: string): boolean
	if not isPlayerLike(actor) then
		return false
	end
	return self._deps.permissions:Has(actor, permission) == true
end

function AgendaService:_isStaff(actor: any): boolean
	return self:_has(actor, "admin.commands")
end

function AgendaService:_levelOf(player: any): number
	if not isPlayerLike(player) then
		return 0
	end
	local level = self._deps.permissions:GetLevel(player)
	return if isFiniteNumber(level) then level else 0
end

function AgendaService:_canView(audience: any, player: any): boolean
	return self._deps.schema.CanViewAudience(audience, self:_levelOf(player))
end

-- ===== Perfil (marcas de leitura) =====

function AgendaService:_readProfile(player: any): any?
	local ok, state = pcall(function()
		return self._deps.data:Get(player, self._deps.schema.Namespaces.Agenda)
	end)
	if not ok then
		return nil
	end
	if type(state) ~= "table" then
		if self:_isLoaded(player) then
			return self._deps.schema.Defaults()
		end
		return nil
	end
	return self._deps.schema.Normalize(state)
end

function AgendaService:_updateProfile(target: any, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
	local record: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._deps.data:Update(target, self._deps.schema.Namespaces.Agenda, function(old: any)
		local state = self._deps.schema.Normalize(old)
		record, failure, duplicate = apply(state)
		return state
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepCopy(duplicate)
	end
	return true, nil, deepCopy(record)
end

function AgendaService:_isLoaded(player: any): boolean
	local data = self._deps.data
	if type(data.IsLoaded) ~= "function" then
		return true
	end
	local ok, loaded = pcall(data.IsLoaded, data, player)
	return ok and loaded == true
end

-- ===== Store global =====

function AgendaService:_readStoreMap(key: string): any
	local ok, value = pcall(self._store.Get, self._store, key)
	if ok and type(value) == "table" then
		return deepCopy(value)
	end
	return {}
end

function AgendaService:_mutate(key: string, cacheName: string, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
	local outcome: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._store:Update(key, function(old: any)
		local map = if type(old) == "table" then deepCopy(old) else {}
		outcome, failure, duplicate = apply(map)
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	self[cacheName] = self:_readStoreMap(key)
	if failure ~= nil then
		return false, failure, nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepCopy(duplicate)
	end
	return true, nil, deepCopy(outcome)
end

function AgendaService:_nextSeq(): number
	local seq: number? = nil
	local ok = self._store:Update(self._deps.schema.StoreKeys.Meta, function(old: any)
		local meta = if type(old) == "table" then deepCopy(old) else { seq = 0 }
		meta.seq = if isInteger(meta.seq) and meta.seq >= 0 then meta.seq + 1 else 1
		seq = meta.seq
		return meta
	end)
	if ok and seq ~= nil then
		return seq
	end
	self._memorySeq += 1
	return math.floor(self:_now()) * 1000 + self._memorySeq
end

function AgendaService:_newId(prefix: string): string
	return string.format("%s-%d-%d", prefix, math.floor(self:_now()), self:_nextSeq())
end

function AgendaService:_loadFromStore(): ()
	local entries = self:_readStoreMap(self._deps.schema.StoreKeys.Entries)
	self._entries = {}
	for id, entry in pairs(entries) do
		local valid = self._deps.schema.ValidateEntry(entry)
		if valid and entry.id == id then
			self._entries[id] = deepCopy(entry)
		else
			self:_log("[AgendaService] entrada invalida descartada na carga: " .. tostring(id))
		end
	end

	local notices = self:_readStoreMap(self._deps.schema.StoreKeys.Notices)
	self._notices = {}
	for id, notice in pairs(notices) do
		local valid = self._deps.schema.ValidateNotice(notice)
		if valid and notice.id == id then
			self._notices[id] = deepCopy(notice)
		else
			self:_log("[AgendaService] comunicado invalido descartado na carga: " .. tostring(id))
		end
	end
end

local function normalizeRefs(schema: any, raw: any): (boolean, any)
	if raw == nil then
		return true, nil
	end
	if type(raw) ~= "table" or countKeys(raw) > schema.Limits.refs then
		return false, nil
	end
	local refs: any = {}
	for key, value in pairs(raw) do
		if not schema.RefKeys[key] or not schema.IsId(value, 96) then
			return false, nil
		end
		refs[key] = value
	end
	return true, refs
end

-- ===== Calendario =====

function AgendaService:AddEntry(actor: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Manage, "entry.add", "DENIED")
		return false, "DENIED", nil
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG", nil
	end

	local schema = self._deps.schema
	local now = self:_now()
	local kind = spec.kind or "evento"
	if not schema.IsEnum(schema.Kinds, kind) then
		return false, "INVALID_ARG", nil
	end
	local title = schema.CleanText(spec.title, 80)
	if title == nil then
		return false, "INVALID_ARG", nil
	end
	local description: string? = nil
	if spec.description ~= nil then
		description = schema.CleanText(spec.description, 512)
		if description == nil then
			return false, "INVALID_ARG", nil
		end
	end
	if not isFiniteNumber(spec.startsAt) or spec.startsAt < 0 then
		return false, "INVALID_ARG", nil
	end
	if spec.startsAt < now and not self._config.AllowPastEntries then
		return false, "PAST_DATE", nil
	end
	local durationMin = if isInteger(spec.durationMin) then spec.durationMin else 60
	if durationMin < 0 or durationMin > schema.Limits.duration then
		return false, "INVALID_ARG", nil
	end
	local audience = spec.audience or "todos"
	if not schema.IsEnum(schema.Audiences, audience) then
		return false, "INVALID_ARG", nil
	end
	local priority = spec.priority or "normal"
	if not schema.IsEnum(schema.Priorities, priority) then
		return false, "INVALID_ARG", nil
	end
	local zoneId: string? = nil
	if spec.zoneId ~= nil then
		zoneId = schema.CleanText(spec.zoneId, 32)
		if zoneId == nil or not schema.IsId(zoneId, 32) then
			return false, "INVALID_ARG", nil
		end
	end
	local okRefs, refs = normalizeRefs(schema, spec.refs)
	if not okRefs then
		return false, "INVALID_ARG", nil
	end
	if spec.opId ~= nil and not schema.IsId(spec.opId, 64) then
		return false, "INVALID_ARG", nil
	end

	local entry = {
		id = self:_newId("AG"),
		kind = kind,
		title = title,
		description = description,
		startsAt = spec.startsAt,
		durationMin = durationMin,
		audience = audience,
		priority = priority,
		status = "scheduled",
		pinned = false,
		zoneId = zoneId,
		refs = refs,
		authorUserId = actor.UserId,
		authorName = actor.Name,
		createdAt = now,
		rsvps = {},
		opId = spec.opId,
	}

	local failure: string? = nil
	local duplicate: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Entries, "_entries", function(map: any): any
		if entry.opId ~= nil then
			for _, existing in pairs(map) do
				if type(existing) == "table" and existing.opId == entry.opId then
					duplicate = existing
					return map
				end
			end
		end
		local limit = self._config.Limits.entries
		if limit ~= nil and countKeys(map) >= limit then
			failure = "LIMIT_REACHED"
			return map
		end
		map[entry.id] = entry
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepFreeze(deepCopy(duplicate))
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(schema.Events.EntryAdded, {
		id = entry.id,
		kind = entry.kind,
		audience = entry.audience,
		startsAt = entry.startsAt,
		authorUserId = actor.UserId,
	})
	self:_audit(actor, nil, "agenda.entry.add", "entry.add", "success", { id = entry.id, kind = entry.kind })
	return true, nil, deepFreeze(deepCopy(entry))
end

function AgendaService:UpdateEntry(actor: any, entryId: any, patch: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(entryId) ~= "string" or type(patch) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Manage, "entry.update", "DENIED")
		return false, "DENIED", nil
	end

	local schema = self._deps.schema
	local failure: string? = nil
	local updated: any = nil
	local ok = self:_mutate(schema.StoreKeys.Entries, "_entries", function(map: any): any
		local entry = map[entryId]
		if type(entry) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if entry.status == "cancelled" then
			failure = "INVALID_STATE"
			return map
		end
		local candidate = deepCopy(entry)
		if patch.title ~= nil then
			local value = schema.CleanText(patch.title, 80)
			if value == nil then
				failure = "INVALID_ARG"
				return map
			end
			candidate.title = value
		end
		if patch.description ~= nil then
			candidate.description = schema.CleanText(patch.description, 512)
		end
		if patch.startsAt ~= nil then
			if not isFiniteNumber(patch.startsAt) or patch.startsAt < 0 then
				failure = "INVALID_ARG"
				return map
			end
			candidate.startsAt = patch.startsAt
		end
		if patch.durationMin ~= nil then
			candidate.durationMin = patch.durationMin
		end
		if patch.audience ~= nil then
			candidate.audience = patch.audience
		end
		if patch.priority ~= nil then
			candidate.priority = patch.priority
		end
		if patch.zoneId ~= nil then
			candidate.zoneId = patch.zoneId
		end
		if patch.refs ~= nil then
			local okRefs, refs = normalizeRefs(schema, patch.refs)
			if not okRefs then
				failure = "INVALID_ARG"
				return map
			end
			candidate.refs = refs
		end
		candidate.updatedAt = self:_now()
		local valid = schema.ValidateEntry(candidate)
		if not valid then
			failure = "INVALID_ARG"
			return map
		end
		map[entryId] = candidate
		updated = candidate
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(schema.Events.EntryUpdated, { id = entryId, byUserId = actor.UserId })
	self:_audit(actor, nil, "agenda.entry.update", "entry.update", "success", { id = entryId })
	return true, nil, deepFreeze(deepCopy(updated))
end

function AgendaService:CancelEntry(actor: any, entryId: any, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(entryId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Manage, "entry.cancel", "DENIED")
		return false, "DENIED", nil
	end
	local cleanReason: string? = nil
	if reason ~= nil then
		cleanReason = self._deps.schema.CleanText(reason, 200)
		if cleanReason == nil then
			return false, "INVALID_ARG", nil
		end
	end

	local failure: string? = nil
	local cancelled: any = nil
	local ok = self:_mutate(self._deps.schema.StoreKeys.Entries, "_entries", function(map: any): any
		local entry = map[entryId]
		if type(entry) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if entry.status == "cancelled" then
			failure = "INVALID_STATE"
			return map
		end
		entry.status = "cancelled"
		entry.cancelReason = cleanReason
		entry.updatedAt = self:_now()
		cancelled = entry
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(self._deps.schema.Events.EntryCancelled, { id = entryId, byUserId = actor.UserId, reason = cleanReason })
	self:_audit(actor, nil, "agenda.entry.cancel", "entry.cancel", "success", { id = entryId })
	return true, nil, deepFreeze(deepCopy(cancelled))
end

function AgendaService:PinEntry(actor: any, entryId: any, pinned: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(entryId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Manage, "entry.pin", "DENIED")
		return false, "DENIED", nil
	end
	local failure: string? = nil
	local result: any = nil
	local ok = self:_mutate(self._deps.schema.StoreKeys.Entries, "_entries", function(map: any): any
		local entry = map[entryId]
		if type(entry) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		entry.pinned = if type(pinned) == "boolean" then pinned else not entry.pinned
		entry.updatedAt = self:_now()
		result = entry
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(self._deps.schema.Events.EntryPinned, { id = entryId, pinned = result.pinned, byUserId = actor.UserId })
	self:_audit(actor, nil, "agenda.entry.pin", "entry.pin", "success", { id = entryId, pinned = result.pinned })
	return true, nil, deepFreeze(deepCopy(result))
end

function AgendaService:SetRsvp(player: any, entryId: any, status: any): (boolean, string?, any?)
	if not isPlayerLike(player) or type(entryId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(player, self.Permissions.Access) then
		self:_deny(player, self.Permissions.Access, "rsvp", "DENIED")
		return false, "DENIED", nil
	end
	if not self._deps.schema.IsEnum(self._deps.schema.RsvpStatuses, status) then
		return false, "INVALID_ARG", nil
	end
	local entry = self._entries[entryId]
	if entry == nil or not self:_canView(entry.audience, player) then
		return false, "NOT_FOUND", nil
	end

	local failure: string? = nil
	local counts: any = nil
	local key = tostring(player.UserId)
	local now = self:_now()
	local ok = self:_mutate(self._deps.schema.StoreKeys.Entries, "_entries", function(map: any): any
		local current = map[entryId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "scheduled" then
			failure = "INVALID_STATE"
			return map
		end
		if now >= current.startsAt + current.durationMin * 60 then
			failure = "INVALID_STATE"
			return map
		end
		if current.rsvps[key] == nil and countKeys(current.rsvps) >= self._config.Limits.rsvps then
			failure = "LIMIT_REACHED"
			return map
		end
		current.rsvps[key] = status
		local summary = { yes = 0, no = 0, maybe = 0 }
		for _, value in pairs(current.rsvps) do
			if summary[value] ~= nil then
				summary[value] += 1
			end
		end
		counts = summary
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(self._deps.schema.Events.RsvpChanged, { id = entryId, userId = player.UserId, status = status })
	return true, nil, deepFreeze({ id = entryId, userId = player.UserId, status = status, counts = counts })
end

-- ===== Boletim de comunicados =====

function AgendaService:PublishNotice(actor: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Announce) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Announce, "notice.publish", "DENIED")
		return false, "DENIED", nil
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	local schema = self._deps.schema
	local now = self:_now()
	local title = schema.CleanText(spec.title, 80)
	if title == nil then
		return false, "INVALID_ARG", nil
	end
	local body = schema.CleanText(spec.body, 512)
	if body == nil then
		return false, "INVALID_ARG", nil
	end
	local priority = spec.priority or "normal"
	if not schema.IsEnum(schema.Priorities, priority) then
		return false, "INVALID_ARG", nil
	end
	local audience = spec.audience or "todos"
	if not schema.IsEnum(schema.Audiences, audience) then
		return false, "INVALID_ARG", nil
	end
	if spec.expiresAt ~= nil then
		if not isFiniteNumber(spec.expiresAt) or spec.expiresAt <= now then
			return false, "INVALID_ARG", nil
		end
	end
	if spec.opId ~= nil and not schema.IsId(spec.opId, 64) then
		return false, "INVALID_ARG", nil
	end

	local notice = {
		id = self:_newId("NO"),
		title = title,
		body = body,
		priority = priority,
		audience = audience,
		pinned = false,
		expiresAt = spec.expiresAt,
		authorUserId = actor.UserId,
		authorName = actor.Name,
		createdAt = now,
		opId = spec.opId,
	}

	local failure: string? = nil
	local duplicate: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Notices, "_notices", function(map: any): any
		if notice.opId ~= nil then
			for _, existing in pairs(map) do
				if type(existing) == "table" and existing.opId == notice.opId then
					duplicate = existing
					return map
				end
			end
		end
		local limit = self._config.Limits.notices
		if limit ~= nil and countKeys(map) >= limit then
			failure = "LIMIT_REACHED"
			return map
		end
		map[notice.id] = notice
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepFreeze(deepCopy(duplicate))
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(schema.Events.NoticePublished, {
		id = notice.id,
		priority = notice.priority,
		audience = notice.audience,
		authorUserId = actor.UserId,
	})
	self:_audit(actor, nil, "agenda.notice.publish", "notice.publish", "success", { id = notice.id, audience = notice.audience })

	-- Notificacao e degradavel: o boletim e a fonte; o toast e cortesia.
	local notifications = self._deps.notifications
	if notifications ~= nil then
		pcall(function()
			notifications:NotifyAll({
				title = notice.title,
				body = notice.body,
				severity = if notice.priority == "urgent" then "warning" elseif notice.priority == "important" then "info" else "info",
				channel = "both",
				tag = "agenda-" .. notice.id,
				data = { noticeId = notice.id },
			})
		end)
	end

	return true, nil, deepFreeze(deepCopy(notice))
end

function AgendaService:PinNotice(actor: any, noticeId: any, pinned: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(noticeId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Announce) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Announce, "notice.pin", "DENIED")
		return false, "DENIED", nil
	end
	local failure: string? = nil
	local result: any = nil
	local ok = self:_mutate(self._deps.schema.StoreKeys.Notices, "_notices", function(map: any): any
		local notice = map[noticeId]
		if type(notice) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		notice.pinned = if type(pinned) == "boolean" then pinned else not notice.pinned
		result = notice
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(self._deps.schema.Events.NoticePinned, { id = noticeId, pinned = result.pinned, byUserId = actor.UserId })
	self:_audit(actor, nil, "agenda.notice.pin", "notice.pin", "success", { id = noticeId, pinned = result.pinned })
	return true, nil, deepFreeze(deepCopy(result))
end

function AgendaService:RemoveNotice(actor: any, noticeId: any): (boolean, string?)
	if not isPlayerLike(actor) or type(noticeId) ~= "string" then
		return false, "INVALID_ARG"
	end
	if not self:_has(actor, self.Permissions.Announce) and not self:_isStaff(actor) then
		self:_deny(actor, self.Permissions.Announce, "notice.remove", "DENIED")
		return false, "DENIED"
	end
	local failure: string? = nil
	local ok = self:_mutate(self._deps.schema.StoreKeys.Notices, "_notices", function(map: any): any
		if map[noticeId] == nil then
			failure = "NOT_FOUND"
			return map
		end
		map[noticeId] = nil
		return map
	end)
	if not ok then
		return false, tostring(code)
	end
	if failure ~= nil then
		return false, failure
	end
	self:_emit(self._deps.schema.Events.NoticeRemoved, { id = noticeId, byUserId = actor.UserId })
	self:_audit(actor, nil, "agenda.notice.remove", "notice.remove", "success", { id = noticeId })
	return true, nil
end

function AgendaService:MarkNoticeRead(player: any, noticeId: any): (boolean, string?, any?)
	if not isPlayerLike(player) or type(noticeId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(player, self.Permissions.Access) then
		self:_deny(player, self.Permissions.Access, "notice.read", "DENIED")
		return false, "DENIED", nil
	end
	local notice = self._notices[noticeId]
	if notice == nil or not self:_canView(notice.audience, player) or self:_isExpired(notice) then
		return false, "NOT_FOUND", nil
	end

	local now = self:_now()
	local limit = self._config.Limits.reads
	local ok, code, record = self:_updateProfile(player, function(state: any): (any, string?, any?)
		if state.reads[noticeId] ~= nil then
			return nil, nil, { id = noticeId, already = true }
		end
		state.reads[noticeId] = now
		state.counters.reads += 1
		if limit ~= nil and countKeys(state.reads) > limit then
			local oldest: { any } = {}
			for id, at in pairs(state.reads) do
				table.insert(oldest, { id = id, at = at })
			end
			table.sort(oldest, function(a: any, b: any): boolean
				return a.at < b.at
			end)
			local excess = countKeys(state.reads) - limit
			for index = 1, excess do
				state.reads[oldest[index].id] = nil
				state.counters.droppedReads += 1
			end
		end
		return { id = noticeId, already = false }
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if not record.already then
		self:_emit(self._deps.schema.Events.NoticeRead, { id = noticeId, userId = player.UserId })
	end
	return true, nil, deepFreeze(deepCopy(record))
end

-- ===== Consulta =====

function AgendaService:_isExpired(notice: any): boolean
	return type(notice) == "table" and isFiniteNumber(notice.expiresAt) and notice.expiresAt <= self:_now()
end

function AgendaService:_entryView(player: any, entry: any): any
	local view = deepCopy(entry)
	local counts = { yes = 0, no = 0, maybe = 0 }
	if type(entry.rsvps) == "table" then
		for _, status in pairs(entry.rsvps) do
			if counts[status] ~= nil then
				counts[status] += 1
			end
		end
	end
	view.rsvpCounts = counts
	view.rsvp = if type(entry.rsvps) == "table" then entry.rsvps[tostring(player.UserId)] else nil
	view.ended = self:_now() > entry.startsAt + entry.durationMin * 60
	return view
end

function AgendaService:_noticeView(notice: any, reads: any): any
	local view = deepCopy(notice)
	view.read = type(reads) == "table" and reads[notice.id] ~= nil
	view.expired = self:_isExpired(notice)
	return view
end

-- filter = { from?, to?, kind?, includeCancelled?, limit? }
-- Janela padrao: agora - 7 dias .. agora + 30 dias.
function AgendaService:GetCalendar(player: any, filter: any?): { any }
	if not isPlayerLike(player) or not self:_has(player, self.Permissions.Access) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local now = self:_now()
	local from = if isFiniteNumber(filter.from) then filter.from else now - 7 * 86400
	local to = if isFiniteNumber(filter.to) then filter.to else now + 30 * 86400
	local limit = 100
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 200)
	end

	local list: { any } = {}
	for _, entry in pairs(self._entries) do
		local include = entry.startsAt >= from and entry.startsAt <= to
		if include and entry.status == "cancelled" and filter.includeCancelled ~= true then
			include = false
		end
		if include and filter.kind ~= nil and entry.kind ~= filter.kind then
			include = false
		end
		if include and self:_canView(entry.audience, player) then
			table.insert(list, self:_entryView(player, entry))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.pinned ~= b.pinned then
			return a.pinned == true
		end
		if a.startsAt ~= b.startsAt then
			return a.startsAt < b.startsAt
		end
		return tostring(a.id) < tostring(b.id)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

function AgendaService:GetEntry(player: any, entryId: any): any?
	if not isPlayerLike(player) or type(entryId) ~= "string" then
		return nil
	end
	if not self:_has(player, self.Permissions.Access) then
		return nil
	end
	local entry = self._entries[entryId]
	if entry == nil or not self:_canView(entry.audience, player) then
		return nil
	end
	return deepFreeze(self:_entryView(player, entry))
end

-- filter = { includeExpired?, includeAll?, limit? }
-- Devolve { items, unread, total, truncated } congelado.
function AgendaService:GetNotices(player: any, filter: any?): any
	if not isPlayerLike(player) or not self:_has(player, self.Permissions.Access) then
		return deepFreeze({ items = {}, unread = 0, total = 0, truncated = false })
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 20
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 50)
	end
	local profile = self:_readProfile(player)
	local reads = if profile ~= nil then profile.reads else {}

	local visible: { any } = {}
	local unread = 0
	for _, notice in pairs(self._notices) do
		local expired = self:_isExpired(notice)
		local include = self:_canView(notice.audience, player)
		if include and expired and filter.includeExpired ~= true then
			include = false
		end
		if include then
			if reads[notice.id] == nil then
				unread += 1
			end
			table.insert(visible, notice)
		end
	end
	table.sort(visible, function(a: any, b: any): boolean
		if a.pinned ~= b.pinned then
			return a.pinned == true
		end
		return a.createdAt > b.createdAt
	end)
	local total = #visible
	local items: { any } = {}
	for index = 1, math.min(limit, total) do
		table.insert(items, self:_noticeView(visible[index], reads))
	end
	return deepFreeze({
		items = items,
		unread = unread,
		total = total,
		truncated = total > limit,
	})
end

function AgendaService:GetNotice(player: any, noticeId: any): any?
	if not isPlayerLike(player) or type(noticeId) ~= "string" then
		return nil
	end
	if not self:_has(player, self.Permissions.Access) then
		return nil
	end
	local notice = self._notices[noticeId]
	if notice == nil or not self:_canView(notice.audience, player) or self:_isExpired(notice) then
		return nil
	end
	local profile = self:_readProfile(player)
	return deepFreeze(self:_noticeView(notice, if profile ~= nil then profile.reads else {}))
end

function AgendaService:GetSummary(player: any): any?
	if not isPlayerLike(player) or not self:_has(player, self.Permissions.Access) then
		return nil
	end
	local now = self:_now()
	local dayStart = math.floor(now / 86400) * 86400
	local today, next7d, nextEntry = 0, 0, nil
	for _, entry in pairs(self._entries) do
		if entry.status ~= "cancelled" and self:_canView(entry.audience, player) then
			if entry.startsAt >= dayStart and entry.startsAt < dayStart + 86400 then
				today += 1
			end
			if entry.startsAt >= now and entry.startsAt < now + 7 * 86400 then
				next7d += 1
			end
			if entry.startsAt >= now and (nextEntry == nil or entry.startsAt < nextEntry.startsAt) then
				nextEntry = { id = entry.id, title = entry.title, kind = entry.kind, startsAt = entry.startsAt, zoneId = entry.zoneId }
			end
		end
	end
	local notices = self:GetNotices(player, { limit = 1 })
	return deepFreeze({
		userId = player.UserId,
		today = today,
		next7d = next7d,
		unreadNotices = notices.unread,
		totalNotices = notices.total,
		nextEntry = nextEntry,
	})
end

function AgendaService:Release(player: any): ()
	if not isPlayerLike(player) then
		return
	end
	self:_emit(self._deps.schema.Events.Released, { userId = player.UserId })
end

return AgendaService
