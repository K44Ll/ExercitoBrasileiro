--!strict
--[[
	CeremonyService - cerimonias, formaturas e entrega de medalhas (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Responsabilidade unica: ser o dono do ato cerimonial - agendar, abrir,
	musterar, entregar condecoracoes, encerrar e arquivar - com autorizacao,
	auditoria e eventos. O dado persistido passa sempre pelo DataService:

	  - perfil  : namespace "ceremony" (historico do militar)
	  - catalogo: store global "EBCeremony_v1" (cerimonias, arquivo, meta)

	A condecoracao oficial na ficha do militar e do CareerService: ao entregar
	uma medalha o servico chama a porta
	`career:GrantDecoration(actor, target, medalId, name, citation, options)`
	e so registra localmente se ela aprovar (DUPLICATE conta como aprovado).
	Sem CareerService a entrega e registrada como nao oficial e o evento
	`Ceremony.HonorUnsynced` e emitido - a cerimonia nao quebra.

	Protocolo (mesmo do CareerService/TrainingService staging):
	Init(deps) -> Start() -> Stop(); Reset() so para testes.

	Dependencias injetadas:
	  data        : DataService-like { Get, Update, IsLoaded? } (obrigatoria)
	  permissions : PermissionService-like { Has, GetLevel }    (obrigatoria)
	  schema      : CeremonySchema-like                          (obrigatoria)
	  career      : CareerService-like { GrantDecoration }       (opcional)
	  store       : store global { Get, Update, Set? }            (opcional; ausente = memoria)
	  audit, events, clock, logger, generateId, resolvePlayer, config (opcionais)

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local CeremonyService = {}

CeremonyService.Name = "CeremonyService"
CeremonyService.Dependencies = { "DataService", "PermissionService", "EventService" }
CeremonyService.Version = "0.1.0"

CeremonyService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_FOUND = "NOT_FOUND",
	DENIED = "DENIED",
	INVALID_STATE = "INVALID_STATE",
	TOO_EARLY = "TOO_EARLY",
	TOO_FAR = "TOO_FAR",
	PAST_DATE = "PAST_DATE",
	ALREADY_ENLISTED = "ALREADY_ENLISTED",
	NOT_ENLISTED = "NOT_ENLISTED",
	HAS_HONORS = "HAS_HONORS",
	MUSTER_REQUIRED = "MUSTER_REQUIRED",
	SELF_TARGET = "SELF_TARGET",
	DUPLICATE = "DUPLICATE",
	LIMIT_REACHED = "LIMIT_REACHED",
	CAREER_REJECTED = "CAREER_REJECTED",
	NOT_READY = "NOT_READY",
	SAVE_FAILED = "SAVE_FAILED",
	NOT_LOADED = "NOT_LOADED",
})

-- Permissoes pedidas ao catalogo do Policy (Equipes 1/2). Sem a permissao na
-- Policy, Has = false (fail-closed) e a acao e negada.
CeremonyService.Permissions = table.freeze({
	Read = "ceremony.read", -- propria ficha cerimonial
	ReadOthers = "ceremony.read.others", -- ficha de terceiros
	Participate = "ceremony.participate", -- alistar-se e sair do proprio ato
	Manage = "ceremony.manage", -- agendar, abrir, alistar outros, encerrar, cancelar
	Honors = "ceremony.honors", -- entregar condecoracao
})

local MAX_TITLE = 80
local MAX_DESCRIPTION = 512
local MAX_CITATION = 256

-- ===== Estado do singleton (limpo por Reset) =====

CeremonyService._deps = nil :: any
CeremonyService._config = nil :: any
CeremonyService._started = false
CeremonyService._store = nil :: any
CeremonyService._ceremonies = {} :: any
CeremonyService._history = {} :: any
CeremonyService._memorySeq = 0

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

-- Player do Roblox e Instance; em Lune os testes usam { UserId, Name }.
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

local function defaultGenerateId(kind: string, userId: number, seq: number): string
	return string.format("%s-%d-%d", kind, userId, seq)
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

-- Store em memoria: quando o Bootstrap nao injeta `store`, o servico roda com
-- o mesmo codigo, so que sem persistencia entre sessoes.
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

function CeremonyService.Init(deps: any): ()
	assert(CeremonyService._deps == nil, "CeremonyService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "CeremonyService: deps obrigatorio")

	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"CeremonyService: deps.data.Get/Update obrigatorios")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function" and type(deps.permissions.GetLevel) == "function",
		"CeremonyService: deps.permissions.Has/GetLevel obrigatorios")

	local schema = deps.schema
	assert(type(schema) == "table", "CeremonyService: deps.schema obrigatorio")
	for _, method in ipairs({ "Normalize", "Validate", "ValidateCeremony", "ValidateHistory", "CleanText", "IsId", "IsUid", "IsEnum", "CanViewAudience" }) do
		assert(type(schema[method]) == "function", "CeremonyService: schema." .. method .. " obrigatorio")
	end
	assert(type(schema.Namespaces) == "table" and type(schema.Namespaces.Ceremony) == "string",
		"CeremonyService: schema.Namespaces.Ceremony obrigatorio")
	assert(type(schema.StoreKeys) == "table" and type(schema.StoreKeys.Ceremonies) == "string",
		"CeremonyService: schema.StoreKeys obrigatorio")
	assert(type(schema.Events) == "table" and type(schema.Events.Scheduled) == "string",
		"CeremonyService: schema.Events obrigatorio")

	if deps.career ~= nil then
		assert(type(deps.career) == "table" and type(deps.career.GrantDecoration) == "function",
			"CeremonyService: career.GrantDecoration obrigatorio quando career e injetado")
	end
	if deps.store ~= nil then
		assert(type(deps.store) == "table" and type(deps.store.Get) == "function" and type(deps.store.Update) == "function",
			"CeremonyService: deps.store.Get/Update obrigatorios")
	end
	if deps.resolvePlayer ~= nil then
		assert(type(deps.resolvePlayer) == "function", "CeremonyService: resolvePlayer deve ser funcao")
	end

	CeremonyService._deps = {
		data = deps.data,
		permissions = deps.permissions,
		schema = schema,
		career = deps.career,
		audit = deps.audit,
		events = deps.events,
		clock = deps.clock or platformClock,
		logger = deps.logger or print,
		generateId = deps.generateId or defaultGenerateId,
		resolvePlayer = deps.resolvePlayer,
	}
	CeremonyService._store = if deps.store ~= nil then deps.store else memoryStore()
	CeremonyService._ceremonies = {}
	CeremonyService._history = {}
	CeremonyService._memorySeq = 0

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

	CeremonyService._config = {
		EarlyOpenMin = if isInteger(config.EarlyOpenMin) and config.EarlyOpenMin >= 0 then config.EarlyOpenMin else 60,
		MinLeadMin = if isInteger(config.MinLeadMin) and config.MinLeadMin >= 0 then config.MinLeadMin else 15,
		MaxHorizonDays = if isInteger(config.MaxHorizonDays) and config.MaxHorizonDays >= 1 then config.MaxHorizonDays else 120,
		RequireMuster = config.RequireMuster ~= false,
		Limits = limits,
	}
end

function CeremonyService.Start(): ()
	assert(CeremonyService._deps ~= nil, "CeremonyService: Start sem Init")
	assert(not CeremonyService._started, "CeremonyService: Start chamado duas vezes")
	CeremonyService._started = true
	CeremonyService:_loadFromStore()
end

function CeremonyService.Stop(): ()
	CeremonyService._started = false
end

-- Apenas testes: limpa o singleton.
function CeremonyService.Reset(): ()
	CeremonyService._deps = nil
	CeremonyService._config = nil
	CeremonyService._started = false
	CeremonyService._store = nil
	CeremonyService._ceremonies = {}
	CeremonyService._history = {}
	CeremonyService._memorySeq = 0
end

-- ===== Internos =====

function CeremonyService:_now(): number
	return self._deps.clock()
end

function CeremonyService:_log(message: string): ()
	self._deps.logger(message)
end

function CeremonyService:_emit(name: any, payload: any): ()
	local events = self._deps.events
	if events == nil or type(events.Emit) ~= "function" then
		return
	end
	pcall(function()
		events:Emit(name, payload)
	end)
end

function CeremonyService:_audit(actor: any, target: any, recordType: string, action: string, outcome: string, detail: any?): ()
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
		self:_log("[CeremonyService] auditoria falhou: " .. tostring(err))
	end
end

function CeremonyService:_deny(actor: any, target: any, permission: string, action: string, code: string?): ()
	self:_emit(self._deps.schema.Events.Denied, {
		actorUserId = if isPlayerLike(actor) then actor.UserId else nil,
		targetUserId = if isPlayerLike(target) then target.UserId else nil,
		permission = permission,
		action = action,
		code = code,
	})
	self:_audit(actor, target, "ceremony." .. action, permission, "denied", { code = code })
end

function CeremonyService:_has(actor: any, permission: string): boolean
	if not isPlayerLike(actor) then
		return false
	end
	return self._deps.permissions:Has(actor, permission) == true
end

function CeremonyService:_isStaff(actor: any): boolean
	return self:_has(actor, "admin.commands")
end

function CeremonyService:_levelOf(player: any): number
	if not isPlayerLike(player) then
		return 0
	end
	local level = self._deps.permissions:GetLevel(player)
	return if isFiniteNumber(level) then level else 0
end

function CeremonyService:_resolve(userId: any): any?
	local resolver = self._deps.resolvePlayer
	if resolver == nil or not isUid(userId) then
		return nil
	end
	local ok, player = pcall(resolver, userId)
	if ok and isPlayerLike(player) then
		return player
	end
	return nil
end

function CeremonyService:_canSee(ceremony: any, player: any): boolean
	if type(ceremony) ~= "table" then
		return false
	end
	local schema = self._deps.schema
	return schema.CanViewAudience(ceremony.audience, self:_levelOf(player))
end

-- ===== Store global =====

function CeremonyService:_readStoreMap(key: string): any
	local ok, value = pcall(self._store.Get, self._store, key)
	if ok and type(value) == "table" then
		return deepCopy(value)
	end
	return {}
end

-- Executa um Update num mapa do store e so atualiza o cache se persistiu.
function CeremonyService:_mutate(key: string, cacheName: string, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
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

function CeremonyService:_nextSeq(): number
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
	-- Store indisponivel: id ainda unico no processo via relogio + contador.
	self._memorySeq += 1
	return math.floor(self:_now()) * 1000 + self._memorySeq
end

function CeremonyService:_newId(prefix: string): string
	return string.format("%s-%d-%d", prefix, math.floor(self:_now()), self:_nextSeq())
end

local function trimHistoryMap(map: any, limit: number): ()
	local count = countKeys(map)
	if count <= limit then
		return
	end
	local keys: { any } = {}
	for id, record in pairs(map) do
		table.insert(keys, { id = id, at = if type(record) == "table" and isFiniteNumber(record.at) then record.at else 0 })
	end
	table.sort(keys, function(a: any, b: any): boolean
		return a.at < b.at
	end)
	for index = 1, count - limit do
		map[keys[index].id] = nil
	end
end

function CeremonyService:_loadFromStore(): ()
	local ceremonies = self:_readStoreMap(self._deps.schema.StoreKeys.Ceremonies)
	self._ceremonies = {}
	for id, ceremony in pairs(ceremonies) do
		local valid = self._deps.schema.ValidateCeremony(ceremony)
		if valid and ceremony.id == id then
			self._ceremonies[id] = deepCopy(ceremony)
		else
			self:_log("[CeremonyService] cerimonia invalida descartada na carga: " .. tostring(id))
		end
	end

	local history = self:_readStoreMap(self._deps.schema.StoreKeys.History)
	self._history = {}
	for id, record in pairs(history) do
		local valid = self._deps.schema.ValidateHistory(record)
		if valid and record.id == id then
			self._history[id] = deepCopy(record)
		else
			self:_log("[CeremonyService] registro historico invalido descartado na carga: " .. tostring(id))
		end
	end
end

-- ===== Perfil do militar =====

function CeremonyService:_readProfile(player: any): any?
	local ok, state = pcall(function()
		return self._deps.data:Get(player, self._deps.schema.Namespaces.Ceremony)
	end)
	if not ok then
		return nil
	end
	if type(state) ~= "table" then
		-- Perfil carregado sem dado ainda: defaults. Nao carregado: nil.
		local data = self._deps.data
		if type(data.IsLoaded) == "function" then
			local okLoaded, loaded = pcall(data.IsLoaded, data, player)
			if okLoaded and loaded == true then
				return self._deps.schema.Defaults()
			end
			return nil
		end
		return self._deps.schema.Defaults()
	end
	return self._deps.schema.Normalize(state)
end

-- apply(state) -> (record, failureCode?, duplicateRecord?)
function CeremonyService:_updateProfile(target: any, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
	local record: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._deps.data:Update(target, self._deps.schema.Namespaces.Ceremony, function(old: any)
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

function CeremonyService:_appendHonor(target: any, honor: any): (boolean, string?, any?)
	return self:_updateProfile(target, function(state: any): (any, string?, any?)
		for _, entry in ipairs(state.honors) do
			if type(entry) == "table" and entry.id == honor.id then
				return nil, nil, entry
			end
		end
		state.lastSeq += 1
		local entry = deepCopy(honor)
		entry.seq = state.lastSeq
		table.insert(state.honors, entry)
		state.counters.honors += 1
		local limit = self._config.Limits.honors
		if limit ~= nil then
			while #state.honors > limit do
				table.remove(state.honors, 1)
				state.counters.droppedRecords += 1
			end
		end
		return entry
	end)
end

function CeremonyService:_appendParticipation(target: any, ceremony: any, role: string): boolean
	local ok = self:_updateProfile(target, function(state: any): (any, string?, any?)
		for _, entry in ipairs(state.participations) do
			if type(entry) == "table" and entry.ceremonyId == ceremony.id then
				return nil, nil, entry
			end
		end
		state.lastSeq += 1
		local entry = {
			seq = state.lastSeq,
			id = self._deps.generateId("participation", target.UserId, state.lastSeq),
			ceremonyId = ceremony.id,
			kind = ceremony.kind,
			role = role,
			at = self:_now(),
		}
		table.insert(state.participations, entry)
		state.counters.ceremonies += 1
		local limit = self._config.Limits.participations
		if limit ~= nil then
			while #state.participations > limit do
				table.remove(state.participations, 1)
				state.counters.droppedRecords += 1
			end
		end
		return entry
	end)
	return ok
end

-- ===== Agendamento =====

local function normalizeGraduates(schema: any, raw: any): (boolean, any)
	if raw == nil then
		return true, {}
	end
	if type(raw) ~= "table" or countKeys(raw) ~= #raw then
		return false, nil
	end
	if #raw > schema.Limits.graduates then
		return false, nil
	end
	local graduates: { any } = {}
	local seen: { [number]: boolean } = {}
	for _, entry in ipairs(raw) do
		if type(entry) ~= "table" or not schema.IsUid(entry.userId) or seen[entry.userId] then
			return false, nil
		end
		local name = schema.CleanText(entry.name, 80)
		if name == nil then
			return false, nil
		end
		if entry.courseId ~= nil and not schema.IsId(entry.courseId, 64) then
			return false, nil
		end
		if entry.classId ~= nil and not schema.IsId(entry.classId, 96) then
			return false, nil
		end
		seen[entry.userId] = true
		table.insert(graduates, {
			userId = entry.userId,
			name = name,
			courseId = entry.courseId,
			classId = entry.classId,
		})
	end
	return true, graduates
end

function CeremonyService:ScheduleCeremony(actor: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "schedule", "DENIED")
		return false, "DENIED", nil
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG", nil
	end

	local schema = self._deps.schema
	local now = self:_now()

	if not schema.IsEnum(schema.Kinds, spec.kind) then
		return false, "INVALID_ARG", nil
	end
	local title = schema.CleanText(spec.title, MAX_TITLE)
	if title == nil then
		return false, "INVALID_ARG", nil
	end
	local description: string? = nil
	if spec.description ~= nil then
		description = schema.CleanText(spec.description, MAX_DESCRIPTION)
		if description == nil then
			return false, "INVALID_ARG", nil
		end
	end
	if not isFiniteNumber(spec.startsAt) or spec.startsAt < 0 then
		return false, "INVALID_ARG", nil
	end
	if spec.startsAt < now + self._config.MinLeadMin * 60 then
		return false, "PAST_DATE", { minLeadMin = self._config.MinLeadMin }
	end
	if spec.startsAt > now + self._config.MaxHorizonDays * 86400 then
		return false, "TOO_FAR", { maxHorizonDays = self._config.MaxHorizonDays }
	end
	local durationMin = if isInteger(spec.durationMin) then spec.durationMin else 60
	if durationMin < 15 or durationMin > 480 then
		return false, "INVALID_ARG", nil
	end
	local location = schema.CleanText(spec.location, 32)
	if location == nil then
		return false, "INVALID_ARG", nil
	end
	local audience = spec.audience or "todos"
	if not schema.IsEnum(schema.Audiences, audience) then
		return false, "INVALID_ARG", nil
	end
	if spec.opId ~= nil and not schema.IsId(spec.opId, 64) then
		return false, "INVALID_ARG", nil
	end
	local okGraduates, graduates = normalizeGraduates(schema, spec.graduates)
	if not okGraduates then
		return false, "INVALID_ARG", nil
	end

	local ceremony = {
		id = self:_newId("CR"),
		kind = spec.kind,
		title = title,
		description = description,
		startsAt = spec.startsAt,
		durationMin = durationMin,
		location = location,
		audience = audience,
		status = "scheduled",
		organizerUserId = actor.UserId,
		organizerName = actor.Name,
		graduates = graduates,
		participants = {},
		honors = {},
		createdAt = now,
		opId = spec.opId,
	}

	local failure: string? = nil
	local duplicate: any = nil
	local limit = self._config.Limits.scheduled
	local ok, code = self:_mutate(schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		if ceremony.opId ~= nil then
			for _, existing in pairs(map) do
				if type(existing) == "table" and existing.opId == ceremony.opId then
					duplicate = existing
					return map
				end
			end
		end
		local active = 0
		for _, existing in pairs(map) do
			if type(existing) == "table" and (existing.status == "scheduled" or existing.status == "open") then
				active += 1
			end
		end
		if limit ~= nil and active >= limit then
			failure = "LIMIT_REACHED"
			return map
		end
		map[ceremony.id] = ceremony
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepCopy(duplicate)
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(schema.Events.Scheduled, {
		id = ceremony.id,
		kind = ceremony.kind,
		audience = ceremony.audience,
		startsAt = ceremony.startsAt,
		organizerUserId = actor.UserId,
	})
	self:_audit(actor, nil, "ceremony.schedule", "schedule", "success", { id = ceremony.id, kind = ceremony.kind })
	return true, nil, deepFreeze(deepCopy(ceremony))
end

function CeremonyService:OpenCeremony(actor: any, ceremonyId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if type(ceremonyId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "open", "DENIED")
		return false, "DENIED", nil
	end

	local failure: string? = nil
	local updated: any = nil
	local now = self:_now()
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local ceremony = map[ceremonyId]
		if type(ceremony) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if ceremony.status ~= "scheduled" then
			failure = "INVALID_STATE"
			return map
		end
		if now < ceremony.startsAt - self._config.EarlyOpenMin * 60 then
			failure = "TOO_EARLY"
			return map
		end
		ceremony.status = "open"
		ceremony.openedAt = now
		updated = ceremony
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(self._deps.schema.Events.Opened, { id = ceremonyId, byUserId = actor.UserId })
	self:_audit(actor, nil, "ceremony.open", "open", "success", { id = ceremonyId })
	return true, nil, deepFreeze(deepCopy(updated))
end

-- ===== Muster =====

function CeremonyService:EnlistParticipant(actor: any, ceremonyId: any, target: any?, role: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if type(ceremonyId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	local subject = if target ~= nil then target else actor
	if not isPlayerLike(subject) then
		return false, "INVALID_ARG", nil
	end
	local own = subject.UserId == actor.UserId
	local permission = if own then self.Permissions.Participate else self.Permissions.Manage
	if not self:_has(actor, permission) and not (own and self:_isStaff(actor)) then
		self:_deny(actor, subject, permission, "enlist", "DENIED")
		return false, "DENIED", nil
	end

	local ceremony = self._ceremonies[ceremonyId]
	if ceremony == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canSee(ceremony, subject) then
		self:_deny(actor, subject, permission, "enlist", "DENIED")
		return false, "DENIED", nil
	end

	local roleValue = role or "militar"
	if not self._deps.schema.IsEnum(self._deps.schema.ParticipantRoles, roleValue) then
		return false, "INVALID_ARG", nil
	end

	local failure: string? = nil
	local entry: any = nil
	local now = self:_now()
	local limit = self._config.Limits.participants
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local current = map[ceremonyId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "open" then
			failure = "INVALID_STATE"
			return map
		end
		local key = tostring(subject.UserId)
		if current.participants[key] ~= nil then
			failure = "ALREADY_ENLISTED"
			return map
		end
		if limit ~= nil and countKeys(current.participants) >= limit then
			failure = "LIMIT_REACHED"
			return map
		end
		entry = { userId = subject.UserId, name = subject.Name, at = now, role = roleValue }
		current.participants[key] = entry
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(self._deps.schema.Events.Enlisted, {
		id = ceremonyId,
		userId = subject.UserId,
		byUserId = actor.UserId,
		role = roleValue,
	})
	self:_audit(actor, subject, "ceremony.enlist", "enlist", "success", { id = ceremonyId })
	return true, nil, deepFreeze(deepCopy(entry))
end

function CeremonyService:LeaveCeremony(actor: any, ceremonyId: any, target: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(ceremonyId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	local subject = if target ~= nil then target else actor
	if not isPlayerLike(subject) then
		return false, "INVALID_ARG", nil
	end
	local own = subject.UserId == actor.UserId
	local permission = if own then self.Permissions.Participate else self.Permissions.Manage
	if not self:_has(actor, permission) then
		self:_deny(actor, subject, permission, "leave", "DENIED")
		return false, "DENIED", nil
	end

	local failure: string? = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local current = map[ceremonyId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "open" and current.status ~= "scheduled" then
			failure = "INVALID_STATE"
			return map
		end
		local key = tostring(subject.UserId)
		if current.participants[key] == nil then
			failure = "NOT_ENLISTED"
			return map
		end
		for _, honor in ipairs(current.honors) do
			if type(honor) == "table" and honor.userId == subject.UserId then
				failure = "HAS_HONORS"
				return map
			end
		end
		current.participants[key] = nil
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(self._deps.schema.Events.Left, { id = ceremonyId, userId = subject.UserId, byUserId = actor.UserId })
	self:_audit(actor, subject, "ceremony.leave", "leave", "success", { id = ceremonyId })
	return true, nil, nil
end

-- ===== Entrega de condecoracao =====

function CeremonyService:DeliverHonor(actor: any, ceremonyId: any, target: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if type(ceremonyId) ~= "string" or type(spec) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	if actor.UserId == target.UserId then
		return false, "SELF_TARGET", nil
	end
	if not self:_has(actor, self.Permissions.Honors) and not self:_isStaff(actor) then
		self:_deny(actor, target, self.Permissions.Honors, "honor", "DENIED")
		return false, "DENIED", nil
	end

	local schema = self._deps.schema
	local ceremony = self._ceremonies[ceremonyId]
	if ceremony == nil then
		return false, "NOT_FOUND", nil
	end
	if ceremony.status ~= "open" then
		return false, "INVALID_STATE", nil
	end
	if self._config.RequireMuster and ceremony.participants[tostring(target.UserId)] == nil then
		return false, "MUSTER_REQUIRED", nil
	end

	local medalId = spec.medalId
	if not schema.IsId(medalId, 64) then
		return false, "INVALID_ARG", nil
	end
	local medalName = schema.CleanText(spec.medalName, 80)
	if medalName == nil then
		return false, "INVALID_ARG", nil
	end
	local citation = schema.CleanText(spec.citation, MAX_CITATION)
	if citation == nil then
		return false, "INVALID_ARG", nil
	end
	if spec.opId ~= nil and not schema.IsId(spec.opId, 64) then
		return false, "INVALID_ARG", nil
	end

	for _, honor in ipairs(ceremony.honors) do
		if type(honor) == "table" and honor.userId == target.UserId and honor.medalId == medalId then
			return true, "DUPLICATE", deepCopy(honor)
		end
	end

	local honorId = string.format("HON-%s-%d-%s", ceremonyId, target.UserId, tostring(medalId))
	if #honorId > 128 then
		return false, "INVALID_ARG", { reason = "honor-id" }
	end

	local honor = {
		id = honorId,
		userId = target.UserId,
		name = target.Name,
		ceremonyId = ceremonyId,
		medalId = medalId,
		medalName = medalName,
		citation = citation,
		at = self:_now(),
		byUid = actor.UserId,
		official = self._deps.career ~= nil,
	}

	-- 1) Porta da carreira (ficha oficial). DUPLICATE = ja registrado antes.
	if self._deps.career ~= nil then
		local okCall, granted, grantCode, grantValue = pcall(function()
			return self._deps.career:GrantDecoration(actor, target, medalId, medalName, citation, {
				opId = spec.opId or honorId,
			})
		end)
		if not okCall then
			self:_audit(actor, target, "ceremony.honor", "honor", "failed", { code = "CAREER_ERROR" })
			return false, "CAREER_REJECTED", { code = "CAREER_ERROR" }
		end
		if not granted and grantCode ~= "DUPLICATE" then
			self:_emit(schema.Events.CareerRejected, {
				id = ceremonyId,
				userId = target.UserId,
				medalId = medalId,
				code = grantCode,
			})
			self:_audit(actor, target, "ceremony.honor", "honor", "failed", { code = tostring(grantCode) })
			return false, "CAREER_REJECTED", { code = tostring(grantCode) }
		end
		if granted and type(grantValue) == "table" and grantValue.decorationId ~= nil then
			honor.careerRecordId = tostring(grantValue.decorationId)
		end
	end

	-- 2) Historico do militar (idempotente pelo honorId).
	local okProfile, profileCode, profileRecord = self:_appendHonor(target, honor)
	if not okProfile then
		self:_audit(actor, target, "ceremony.honor", "honor", "failed", { code = tostring(profileCode) })
		return false, tostring(profileCode), nil
	end
	if profileCode == "DUPLICATE" and type(profileRecord) == "table" then
		honor = profileRecord
	end

	-- 3) Registro do ato na cerimonia.
	local failure: string? = nil
	local duplicate: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local current = map[ceremonyId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		for _, entry in ipairs(current.honors) do
			if type(entry) == "table" and entry.id == honor.id then
				duplicate = entry
				return map
			end
		end
		table.insert(current.honors, deepCopy(honor))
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

	self:_emit(schema.Events.HonorDelivered, {
		id = ceremonyId,
		userId = target.UserId,
		medalId = medalId,
		official = honor.official,
		byUserId = actor.UserId,
	})
	if not honor.official then
		self:_emit(schema.Events.HonorUnsynced, {
			id = ceremonyId,
			userId = target.UserId,
			medalId = medalId,
		})
	end
	self:_audit(actor, target, "ceremony.honor", "honor", "success", {
		id = ceremonyId,
		medalId = medalId,
		official = honor.official,
	})
	return true, nil, deepFreeze(deepCopy(honor))
end

-- ===== Encerramento =====

function CeremonyService:_archive(ceremony: any, status: string, reason: any?): (boolean, string?, any?)
	local now = self:_now()
	local history = {
		id = string.format("HS-%s", ceremony.id),
		ceremonyId = ceremony.id,
		kind = ceremony.kind,
		title = ceremony.title,
		audience = ceremony.audience,
		status = status,
		startsAt = ceremony.startsAt,
		at = now,
		participants = countKeys(ceremony.participants),
		honors = #ceremony.honors,
		graduates = #ceremony.graduates,
		organizerUserId = ceremony.organizerUserId,
		cancelReason = reason,
	}

	local failure: string? = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.History, "_history", function(map: any): any
		if map[history.id] ~= nil then
			return map
		end
		map[history.id] = history
		trimHistoryMap(map, self._config.Limits.history or 500)
		return map
	end)
	if not ok then
		return false, "SAVE_FAILED", nil
	end
	return true, nil, history
end

function CeremonyService:FinishCeremony(actor: any, ceremonyId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(ceremonyId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "finish", "DENIED")
		return false, "DENIED", nil
	end
	local ceremony = self._ceremonies[ceremonyId]
	if ceremony == nil then
		return false, "NOT_FOUND", nil
	end
	if ceremony.status ~= "open" then
		return false, "INVALID_STATE", nil
	end

	local okArchive, archiveCode, history = self:_archive(ceremony, "finished")
	if not okArchive then
		return false, archiveCode, nil
	end

	local now = self:_now()
	local failure: string? = nil
	local finished: any = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local current = map[ceremonyId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "open" then
			failure = "INVALID_STATE"
			return map
		end
		current.status = "finished"
		current.finishedAt = now
		finished = current
		return map
	end)
	if not ok then
		return false, "SAVE_FAILED", nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	-- Participacoes no historico de cada militar (degradavel: falha nao desfaz o ato).
	local failed = 0
	for _, participant in pairs(finished.participants) do
		if type(participant) == "table" then
			local target = self:_resolve(participant.userId)
			if target == nil then
				failed += 1
				self:_emit(self._deps.schema.Events.ParticipationFailed, {
					id = ceremonyId,
					userId = participant.userId,
					code = "OFFLINE",
				})
			elseif not self:_appendParticipation(target, finished, participant.role) then
				failed += 1
				self:_emit(self._deps.schema.Events.ParticipationFailed, {
					id = ceremonyId,
					userId = participant.userId,
					code = "SAVE_FAILED",
				})
			end
		end
	end

	self:_emit(self._deps.schema.Events.Finished, {
		id = ceremonyId,
		byUserId = actor.UserId,
		participants = countKeys(finished.participants),
		honors = #finished.honors,
	})
	self:_audit(actor, nil, "ceremony.finish", "finish", "success", {
		id = ceremonyId,
		participants = countKeys(finished.participants),
		honors = #finished.honors,
		failed = failed,
	})
	return true, nil, deepFreeze(deepCopy({ ceremony = finished, history = history, participationFailures = failed }))
end

function CeremonyService:CancelCeremony(actor: any, ceremonyId: any, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(ceremonyId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "cancel", "DENIED")
		return false, "DENIED", nil
	end
	local ceremony = self._ceremonies[ceremonyId]
	if ceremony == nil then
		return false, "NOT_FOUND", nil
	end
	if ceremony.status ~= "scheduled" and ceremony.status ~= "open" then
		return false, "INVALID_STATE", nil
	end

	local cleanReason: string? = nil
	if reason ~= nil then
		cleanReason = self._deps.schema.CleanText(reason, 200)
		if cleanReason == nil then
			return false, "INVALID_ARG", nil
		end
	end

	local okArchive, archiveCode, history = self:_archive(ceremony, "cancelled", cleanReason)
	if not okArchive then
		return false, archiveCode, nil
	end

	local now = self:_now()
	local failure: string? = nil
	local cancelled: any = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Ceremonies, "_ceremonies", function(map: any): any
		local current = map[ceremonyId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "scheduled" and current.status ~= "open" then
			failure = "INVALID_STATE"
			return map
		end
		current.status = "cancelled"
		current.cancelledAt = now
		current.cancelReason = cleanReason
		cancelled = current
		return map
	end)
	if not ok then
		return false, "SAVE_FAILED", nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(self._deps.schema.Events.Cancelled, { id = ceremonyId, byUserId = actor.UserId, reason = cleanReason })
	self:_audit(actor, nil, "ceremony.cancel", "cancel", "success", { id = ceremonyId })
	return true, nil, deepFreeze(deepCopy({ ceremony = cancelled, history = history }))
end

-- ===== Consulta =====

function CeremonyService:GetCeremony(player: any, ceremonyId: any): any?
	if not isPlayerLike(player) or type(ceremonyId) ~= "string" then
		return nil
	end
	local ceremony = self._ceremonies[ceremonyId]
	if ceremony == nil or not self:_canSee(ceremony, player) then
		return nil
	end
	return deepFreeze(deepCopy(ceremony))
end

-- filter = { kind?, audience?, status?, limit? }
function CeremonyService:GetUpcoming(player: any, filter: any?): { any }
	if not isPlayerLike(player) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 20
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end

	local list: { any } = {}
	for _, ceremony in pairs(self._ceremonies) do
		local include = ceremony.status == "scheduled" or ceremony.status == "open"
		if type(filter.status) == "string" then
			include = ceremony.status == filter.status
		end
		if include and filter.kind ~= nil and ceremony.kind ~= filter.kind then
			include = false
		end
		if include and filter.audience ~= nil and ceremony.audience ~= filter.audience then
			include = false
		end
		if include and self:_canSee(ceremony, player) then
			table.insert(list, deepCopy(ceremony))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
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

-- filter = { kind?, status?, from?, to?, limit? }
function CeremonyService:GetHistory(player: any, filter: any?): { any }
	if not isPlayerLike(player) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 20
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end
	local list: { any } = {}
	for _, record in pairs(self._history) do
		local include = true
		if filter.kind ~= nil and record.kind ~= filter.kind then
			include = false
		end
		if include and filter.status ~= nil and record.status ~= filter.status then
			include = false
		end
		if include and isFiniteNumber(filter.from) and record.at < filter.from then
			include = false
		end
		if include and isFiniteNumber(filter.to) and record.at > filter.to then
			include = false
		end
		if include and self._deps.schema.CanViewAudience(record.audience, self:_levelOf(player)) then
			table.insert(list, deepCopy(record))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.at ~= b.at then
			return a.at > b.at
		end
		return tostring(a.id) < tostring(b.id)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

-- filter = { medalId?, ceremonyId?, from?, to?, officialOnly?, limit? }
function CeremonyService:GetHonors(player: any, filter: any?): { any }?
	if not isPlayerLike(player) then
		return nil
	end
	local state = self:_readProfile(player)
	if state == nil then
		return nil
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 50
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end
	local list: { any } = {}
	for _, honor in ipairs(state.honors) do
		local include = true
		if filter.medalId ~= nil and honor.medalId ~= filter.medalId then
			include = false
		end
		if include and filter.ceremonyId ~= nil and honor.ceremonyId ~= filter.ceremonyId then
			include = false
		end
		if include and isFiniteNumber(filter.from) and honor.at < filter.from then
			include = false
		end
		if include and isFiniteNumber(filter.to) and honor.at > filter.to then
			include = false
		end
		if include and filter.officialOnly == true and honor.official ~= true then
			include = false
		end
		if include then
			table.insert(list, deepCopy(honor))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.at ~= b.at then
			return a.at > b.at
		end
		return (a.seq or 0) > (b.seq or 0)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

function CeremonyService:GetView(actor: any, target: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local permission = if actor.UserId == target.UserId then self.Permissions.Read else self.Permissions.ReadOthers
	if not self:_has(actor, permission) and not self:_isStaff(actor) then
		self:_deny(actor, target, permission, "view", "DENIED")
		return false, "DENIED", nil
	end
	local state = self:_readProfile(target) or self._deps.schema.Defaults()
	local recentHonors: { any } = {}
	for index = #state.honors, 1, -1 do
		table.insert(recentHonors, deepCopy(state.honors[index]))
		if #recentHonors >= 20 then
			break
		end
	end
	local recentParticipations: { any } = {}
	for index = #state.participations, 1, -1 do
		table.insert(recentParticipations, deepCopy(state.participations[index]))
		if #recentParticipations >= 20 then
			break
		end
	end
	return true, nil, deepFreeze({
		userId = target.UserId,
		name = target.Name,
		summary = {
			honors = state.counters.honors,
			ceremonies = state.counters.ceremonies,
			official = (function()
				local count = 0
				for _, honor in ipairs(state.honors) do
					if honor.official == true then
						count += 1
					end
				end
				return count
			end)(),
		},
		honors = recentHonors,
		participations = recentParticipations,
	})
end

function CeremonyService:Release(player: any): ()
	if not isPlayerLike(player) then
		return
	end
	self:_emit(self._deps.schema.Events.Released, { userId = player.UserId })
end

return CeremonyService
