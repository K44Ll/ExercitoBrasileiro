--!strict
--[[
	CareerService - registro, consulta e historico da carreira militar.

	Design: vault/14 - EB Evolution/08 - Carreira Militar.md.
	Staging: game-source/EB-Sistemas/Carreira (Fase 5, Equipe 5).

	Responsabilidade unica: manter a ficha de carreira do jogador (historico
	de patente, transferencias, cursos, certificados, condecoracoes,
	advertencias e atividades) com autorizacao, auditoria e eventos, usando o
	DataService como unico escritor do dado persistido.

	Nao faz: UI, cerimonia, economia, punicao real (kick/ban) e nao altera a
	patente da sessao - IdentityService/API externa continuam donos dela.

	Protocolo de servico (EB Core §5.2): Init(deps) -> Start() -> Stop();
	Reset() so para testes.

	Dependencias injetadas (unidirecionais):
	  data        : DataService-like { Get(player, ns), Update(player, ns, fn) }
	  identity    : IdentityService-like { Get(player) }
	  permissions : PermissionService-like { Has(player, perm), Outranks(a, b) }
	  schema      : CareerSchema-like { Normalize, Validate, RankIndex, ... }
	  audit       : AuditService-like { Record(spec) } (opcional/degradavel)
	  events      : EventService-like { Emit(name, payload) } (opcional)
	  archiveStore: store global do DataService (opcional, retencao)
	  clock, logger, generateId, rankOrder, config (opcionais)

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local CareerService = {}

CareerService.Name = "CareerService"
CareerService.Dependencies = { "DataService", "IdentityService", "PermissionService", "EventService" }
CareerService.Version = "0.1.0"

CareerService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_LOADED = "NOT_LOADED",
	DENIED = "DENIED",
	SELF_TARGET = "SELF_TARGET",
	OUTRANKED = "OUTRANKED",
	UNKNOWN_RANK = "UNKNOWN_RANK",
	SAME_RANK = "SAME_RANK",
	SAME_UNIT = "SAME_UNIT",
	SKIP_NOT_ALLOWED = "SKIP_NOT_ALLOWED",
	DUPLICATE = "DUPLICATE",
	NOT_FOUND = "NOT_FOUND",
	NOT_ENROLLED = "NOT_ENROLLED",
	ALREADY_ACKNOWLEDGED = "ALREADY_ACKNOWLEDGED",
	COURSE_NOT_COMPLETED = "COURSE_NOT_COMPLETED",
})

-- Permissoes pedidas ao catalogo do Policy (Equipe 1/2). O servico so usa
-- `Has`/`Outranks`; se a permissao ainda nao existir na Policy, Has = false
-- (fail-closed) e a acao e negada.
CareerService.Permissions = table.freeze({
	Read = "career.read",
	ReadOthers = "career.read.others",
	Promote = "career.promote",
	Transfer = "career.transfer",
	ManageCourses = "career.courses.manage",
	IssueCertificate = "career.certificates.issue",
	GrantDecoration = "career.decorations.grant",
	IssueWarning = "career.warnings.issue",
	LogActivity = "career.activity.log",
})

local DEFAULT_MAX_TEXT = 80
local DEFAULT_MAX_REASON = 300
local MAX_ID = 64
local MAX_DETAIL_KEYS = 8
local MAX_DETAIL_STRING = 128
local HISTORY_QUERY_LIMIT = 50
local HISTORY_QUERY_MAX = 200

-- ===== Estado do singleton (limpo por Reset) =====

CareerService._deps = nil :: any
CareerService._config = nil :: any
CareerService._started = false

-- ===== Helpers locais =====

local idCounter = 0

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
-- A checagem por UserId cobre os dois sem depender de `typeof`.
local function isPlayerLike(value: any): boolean
	return type(value) == "table" and isUid(value.UserId)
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

-- Idempotente: GetHistory ja devolve listas congeladas e GetView as reaproveita.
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

-- Nunca indexa `os` quando ele nao existe (Lune injeta relogio nos testes).
local function platformClock(): number
	local globals: any = getfenv(0)
	local osLib = globals.os
	if osLib ~= nil and type(osLib.clock) == "function" then
		return osLib.clock()
	end
	return 0
end

local function defaultGenerateId(kind: string, userId: number, seq: number): string
	idCounter += 1
	return string.format("%s-%d-%d-%d", kind, userId, seq, idCounter)
end

-- ===== Ciclo de vida =====

function CareerService.Init(deps: any): ()
	assert(CareerService._deps == nil, "CareerService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "CareerService: deps obrigatorio")

	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"CareerService: deps.data.Get/Update obrigatorios")
	assert(type(deps.identity) == "table" and type(deps.identity.Get) == "function",
		"CareerService: deps.identity.Get obrigatorio")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function" and type(deps.permissions.Outranks) == "function",
		"CareerService: deps.permissions.Has/Outranks obrigatorios")
	assert(type(deps.schema) == "table", "CareerService: deps.schema obrigatorio")
	for _, method in ipairs({ "Normalize", "Validate", "RankIndex", "ClassifyRank", "CleanText", "IsId" }) do
		assert(type(deps.schema[method]) == "function", "CareerService: schema." .. method .. " obrigatorio")
	end
	assert(type(deps.schema.Namespaces) == "table" and type(deps.schema.Namespaces.Career) == "string",
		"CareerService: schema.Namespaces.Career obrigatorio")
	assert(type(deps.schema.Events) == "table" and type(deps.schema.Events.Changed) == "string",
		"CareerService: schema.Events.Changed obrigatorio")

	local rankOrder = deps.rankOrder
	if type(rankOrder) ~= "table" or #rankOrder == 0 then
		rankOrder = deps.schema.RankOrder
	end
	assert(type(rankOrder) == "table" and #rankOrder > 0, "CareerService: rankOrder obrigatorio")
	for index, rank in ipairs(rankOrder) do
		assert(type(rank) == "string" and rank ~= "", "CareerService: rankOrder invalido no indice " .. tostring(index))
	end

	CareerService._deps = {
		data = deps.data,
		identity = deps.identity,
		permissions = deps.permissions,
		schema = deps.schema,
		audit = deps.audit,
		events = deps.events,
		archiveStore = deps.archiveStore,
		clock = deps.clock or platformClock,
		logger = deps.logger or print,
		generateId = deps.generateId or defaultGenerateId,
	}

	local config = if type(deps.config) == "table" then deps.config else {}
	local limits: { [string]: number } = {}
	if type(deps.schema.Limits) == "table" then
		for name, limit in pairs(deps.schema.Limits) do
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

	CareerService._config = {
		MaxTextLength = if isInteger(config.MaxTextLength) and config.MaxTextLength >= 1 then config.MaxTextLength else DEFAULT_MAX_TEXT,
		MaxReasonLength = if isInteger(config.MaxReasonLength) and config.MaxReasonLength >= 1 then config.MaxReasonLength else DEFAULT_MAX_REASON,
		AllowSkipRanks = config.AllowSkipRanks ~= false,
		RequireCourseForCertificate = config.RequireCourseForCertificate ~= false,
		RankOrder = rankOrder,
		Limits = limits,
	}
end

function CareerService.Start(): ()
	assert(CareerService._deps ~= nil, "CareerService: Start sem Init")
	assert(not CareerService._started, "CareerService: Start chamado duas vezes")
	CareerService._started = true
end

function CareerService.Stop(): ()
	CareerService._started = false
end

-- Apenas testes: limpa o singleton.
function CareerService.Reset(): ()
	CareerService._deps = nil
	CareerService._config = nil
	CareerService._started = false
end

-- ===== Internos =====

function CareerService:_now(): number
	return self._deps.clock()
end

function CareerService:_log(message: string): ()
	self._deps.logger(message)
end

function CareerService:_emit(name: any, payload: any): ()
	local events = self._deps.events
	if events == nil or type(events.Emit) ~= "function" then
		return
	end
	pcall(function()
		events:Emit(name, payload)
	end)
end

function CareerService:_cleanText(value: any, maxLength: number?): string?
	return self._deps.schema.CleanText(value, maxLength or self._config.MaxTextLength)
end

function CareerService:_audit(actor: any, target: any, recordType: string, action: string, outcome: string, detail: any?): ()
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
			if count < 16 and type(key) == "string" and #key <= 64
				and (valueType == "string" or valueType == "number" or valueType == "boolean")
			then
				if valueType == "string" then
					cleanDetail[key] = string.sub(value, 1, 128)
					count += 1
				elseif valueType == "number" then
					if isFiniteNumber(value) then
						cleanDetail[key] = value
						count += 1
					end
				else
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
		self:_log("[CareerService] auditoria falhou: " .. tostring(err))
	end
end

function CareerService:_deny(actor: any, target: any, permission: string, action: string, code: string?): ()
	local events = self._deps.schema.Events
	self:_emit(events.Denied, {
		actorUserId = if isPlayerLike(actor) then actor.UserId else nil,
		targetUserId = if isPlayerLike(target) then target.UserId else nil,
		permission = permission,
		action = action,
		code = code,
	})
	self:_audit(actor, target, "career." .. action, permission, "denied", { code = code })
end

-- Autorizacao de alteracao: permissao + hierarquia.
-- Staff/dono (admin.commands) nao precisam superar o alvo; os demais sim.
function CareerService:CanModify(actor: any, target: any, permission: string): (boolean, string?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG"
	end
	if actor.UserId == target.UserId then
		return false, "SELF_TARGET"
	end
	if type(permission) ~= "string" then
		return false, "INVALID_ARG"
	end
	if not self._deps.permissions:Has(actor, permission) then
		return false, "DENIED"
	end
	if not self._deps.permissions:Has(actor, "admin.commands") then
		if not self._deps.permissions:Outranks(actor, target) then
			return false, "OUTRANKED"
		end
	end
	return true, nil
end

-- Autorizacao de leitura: ficha propria com career.read; de outro com
-- career.read.others (sem exigencia de hierarquia - RH consulta superiores).
function CareerService:CanRead(actor: any, target: any): (boolean, string?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG"
	end
	if actor.UserId == target.UserId then
		if self._deps.permissions:Has(actor, self.Permissions.Read) then
			return true, nil
		end
		return false, "DENIED"
	end
	if self._deps.permissions:Has(actor, self.Permissions.ReadOthers) then
		return true, nil
	end
	return false, "DENIED"
end

function CareerService:HasPermission(player: any, permission: string): boolean
	if not isPlayerLike(player) or type(permission) ~= "string" then
		return false
	end
	return self._deps.permissions:Has(player, permission) == true
end

-- Le uma copia normalizada e mutavel do namespace (nil se nao carregado).
function CareerService:_readState(player: any): any?
	local ok, state = pcall(function()
		return self._deps.data:Get(player, self._deps.schema.Namespaces.Career)
	end)
	if not ok or type(state) ~= "table" then
		return nil
	end
	return self._deps.schema.Normalize(state)
end

-- Semeia a ficha com a identidade da sessao no primeiro toque.
-- Nunca roda em leitura: apenas dentro de Update.
function CareerService:_seed(state: any, identity: any, now: number, ctx: any): ()
	if state.rank.current == nil and identity ~= nil and type(identity.patente) == "string" and identity.patente ~= "" then
		local record = {
			kind = "initial",
			toRank = identity.patente,
			at = now,
			reason = "seed da identidade",
			source = "identity",
		}
		self:_append(state, "history", record, ctx)
		state.rank.current = identity.patente
		state.rank.since = now
	end
	if state.unit.current == nil and identity ~= nil
		and type(identity.division) == "string" and identity.division ~= "" and identity.division ~= "N/A"
	then
		state.unit.current = identity.division
		state.unit.since = now
	end
end

-- Acrescenta um registro com seq/id unicos e aplica o limite de retencao.
function CareerService:_append(state: any, listName: string, record: any, ctx: any): any
	state.lastSeq += 1
	record.seq = state.lastSeq
	record.id = self._deps.generateId(listName, ctx.targetUid, state.lastSeq)
	table.insert(state[listName], record)

	local limit = self._config.Limits[listName]
	if limit ~= nil then
		while #state[listName] > limit do
			local dropped = table.remove(state[listName], 1)
			state.counters.dropped += 1
			table.insert(ctx.dropped, { list = listName, record = dropped })
		end
	end
	return record
end

function CareerService:_archiveDropped(userId: number, dropped: { any }): ()
	local store = self._deps.archiveStore
	if store == nil then
		return
	end
	for _, entry in ipairs(dropped) do
		local record = entry.record
		local seq = if type(record) == "table" and isInteger(record.seq) then record.seq else 0
		local key = string.format("%d/%s/%d", userId, tostring(entry.list), seq)
		local ok = pcall(function()
			if type(store.Set) == "function" then
				store:Set(key, entry)
			elseif type(store.Update) == "function" then
				store:Update(key, function()
					return entry
				end)
			end
		end)
		if not ok then
			self:_log("[CareerService] falha ao arquivar " .. key)
			self:_emit(self._deps.schema.Events.ArchiveFailed, { userId = userId, list = entry.list, seq = seq })
		end
	end
end

-- Executa um Update no namespace de carreira com seed, retencao e archive.
-- apply(state, ctx) -> (record, failureCode?, duplicateRecord?)
function CareerService:_updateCareer(target: any, apply: (any, any) -> (any, string?, any?)): (boolean, string?, any?)
	local identity = self._deps.identity:Get(target)
	local ctx = {
		at = self:_now(),
		targetUid = target.UserId,
		actorUid = nil :: number?,
		dropped = {},
	}
	local record: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._deps.data:Update(target, self._deps.schema.Namespaces.Career, function(old: any)
		local state = self._deps.schema.Normalize(old)
		self:_seed(state, identity, ctx.at, ctx)
		record, failure, duplicate = apply(state, ctx)
		return state
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if #ctx.dropped > 0 then
		self:_archiveDropped(target.UserId, ctx.dropped)
	end
	if failure ~= nil then
		return false, failure, nil
	end
	if duplicate ~= nil then
		return true, "DUPLICATE", deepCopy(duplicate)
	end
	return true, nil, deepCopy(record)
end

function CareerService:_findByOpId(state: any, opId: string): any?
	for _, listName in ipairs(self._deps.schema.Lists) do
		for _, record in ipairs(state[listName]) do
			if type(record) == "table" and record.opId == opId then
				return record
			end
		end
	end
	return nil
end

function CareerService:_sanitizeDetail(detail: any): (any, string?)
	if detail == nil then
		return nil, nil
	end
	if type(detail) ~= "table" then
		return nil, "INVALID_ARG"
	end
	local clean: { [string]: any } = {}
	local count = 0
	for key, value in pairs(detail) do
		count += 1
		if count > MAX_DETAIL_KEYS then
			return nil, "INVALID_ARG"
		end
		if type(key) ~= "string" or not self._deps.schema.IsId(key, 32) then
			return nil, "INVALID_ARG"
		end
		local valueType = type(value)
		if valueType == "string" then
			if #value > MAX_DETAIL_STRING then
				return nil, "INVALID_ARG"
			end
			clean[key] = value
		elseif valueType == "number" then
			if not isFiniteNumber(value) then
				return nil, "INVALID_ARG"
			end
			clean[key] = value
		elseif valueType == "boolean" then
			clean[key] = value
		else
			return nil, "INVALID_ARG"
		end
	end
	return clean, nil
end

-- ===== Consulta =====

function CareerService:Get(player: any): any?
	if not isPlayerLike(player) then
		return nil
	end
	local state = self:_readState(player)
	if state == nil then
		return nil
	end
	return deepFreeze(state)
end

function CareerService:GetRank(player: any): string?
	if not isPlayerLike(player) then
		return nil
	end
	local state = self:_readState(player)
	if state ~= nil and type(state.rank.current) == "string" then
		return state.rank.current
	end
	local identity = self._deps.identity:Get(player)
	if identity ~= nil and type(identity.patente) == "string" then
		return identity.patente
	end
	return nil
end

function CareerService:_summary(state: any, now: number): any
	local warningsActive = 0
	for _, warning in ipairs(state.warnings) do
		if type(warning) == "table" and (warning.expiresAt == nil or warning.expiresAt > now) then
			warningsActive += 1
		end
	end
	local certificatesActive = 0
	for _, certificate in ipairs(state.certificates) do
		if type(certificate) == "table" and (certificate.expiresAt == nil or certificate.expiresAt > now) then
			certificatesActive += 1
		end
	end
	local coursesEnrolled = 0
	for _, course in ipairs(state.courses) do
		if type(course) == "table" and course.status == "enrolled" then
			coursesEnrolled += 1
		end
	end
	return {
		rank = state.rank.current,
		since = state.rank.since,
		unit = state.unit.current,
		promotions = state.counters.promotions,
		demotions = state.counters.demotions,
		transfers = state.counters.transfers,
		coursesCompleted = state.counters.coursesCompleted,
		certificates = state.counters.certificates,
		decorations = state.counters.decorations,
		warnings = state.counters.warnings,
		warningsActive = warningsActive,
		certificatesActive = certificatesActive,
		coursesEnrolled = coursesEnrolled,
	}
end

function CareerService:GetSummary(player: any): any?
	if not isPlayerLike(player) then
		return nil
	end
	local state = self:_readState(player)
	if state == nil then
		return nil
	end
	return deepFreeze(self:_summary(state, self:_now()))
end

local CATEGORY_BY_LIST: { [string]: string } = {
	history = "rank",
	transfers = "transfer",
	courses = "course",
	certificates = "certificate",
	decorations = "decoration",
	warnings = "warning",
	activity = "activity",
}

-- Linha do tempo unificada, mais recente primeiro. Filtro:
-- { categories = { "rank", ... }?, from = number?, to = number?, limit = number? }
function CareerService:GetHistory(player: any, filter: any?): { any }?
	if not isPlayerLike(player) then
		return nil
	end
	local state = self:_readState(player)
	if state == nil then
		return nil
	end
	filter = if type(filter) == "table" then filter else {}

	local categories: any = nil
	if type(filter.categories) == "table" then
		categories = {}
		for _, category in ipairs(filter.categories) do
			if type(category) == "string" then
				categories[category] = true
			end
		end
	end
	local from = if isFiniteNumber(filter.from) then filter.from else nil
	local to = if isFiniteNumber(filter.to) then filter.to else nil
	local limit = HISTORY_QUERY_LIMIT
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, HISTORY_QUERY_MAX)
	end

	local entries: { any } = {}
	for listName, category in pairs(CATEGORY_BY_LIST) do
		if categories == nil or categories[category] == true then
			for _, record in ipairs(state[listName]) do
				if type(record) == "table" and isFiniteNumber(record.at)
					and (from == nil or record.at >= from)
					and (to == nil or record.at <= to)
				then
					local entry = deepCopy(record)
					entry.category = category
					table.insert(entries, entry)
				end
			end
		end
	end
	table.sort(entries, function(a: any, b: any): boolean
		if a.at ~= b.at then
			return a.at > b.at
		end
		return (a.seq or 0) > (b.seq or 0)
	end)
	while #entries > limit do
		table.remove(entries)
	end
	return deepFreeze(entries)
end

-- Visao de ficha para UI/servidor com divergencia identidade x carreira.
function CareerService:GetView(actor: any, target: any): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanRead(actor, target)
	if not allowed then
		local permission = if isPlayerLike(actor) and actor.UserId == target.UserId
			then self.Permissions.Read
			else self.Permissions.ReadOthers
		self:_deny(actor, target, permission, "view", code)
		return false, code, nil
	end

	local state = self:_readState(target) or self._deps.schema.Defaults()
	local identity = self._deps.identity:Get(target)
	local now = self:_now()

	local warningsActive: { any } = {}
	for _, warning in ipairs(state.warnings) do
		if type(warning) == "table" and (warning.expiresAt == nil or warning.expiresAt > now) then
			table.insert(warningsActive, deepCopy(warning))
		end
	end
	local certificatesActive: { any } = {}
	for _, certificate in ipairs(state.certificates) do
		if type(certificate) == "table" and (certificate.expiresAt == nil or certificate.expiresAt > now) then
			table.insert(certificatesActive, deepCopy(certificate))
		end
	end

	local view = {
		userId = target.UserId,
		rank = state.rank.current,
		rankSince = state.rank.since,
		unit = state.unit.current,
		summary = self:_summary(state, now),
		recent = self:GetHistory(target, { limit = 20 }) or {},
		warningsActive = warningsActive,
		certificatesActive = certificatesActive,
		identity = {
			patente = if identity ~= nil then identity.patente else nil,
			division = if identity ~= nil then identity.division else nil,
			degraded = identity ~= nil and identity.degraded == true,
		},
		divergent = {
			rank = identity ~= nil and state.rank.current ~= nil and identity.patente ~= state.rank.current,
			unit = identity ~= nil and state.unit.current ~= nil and identity.division ~= state.unit.current,
		},
	}
	return true, nil, deepFreeze(view)
end

function CareerService:GetHistoryView(actor: any, target: any, filter: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanRead(actor, target)
	if not allowed then
		local permission = if isPlayerLike(actor) and actor.UserId == target.UserId
			then self.Permissions.Read
			else self.Permissions.ReadOthers
		self:_deny(actor, target, permission, "history", code)
		return false, code, nil
	end
	return true, nil, self:GetHistory(target, filter)
end

-- ===== Comandos =====

function CareerService:RecordPromotion(actor: any, target: any, toRank: string, reason: string, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.Promote)
	if not allowed then
		self:_deny(actor, target, self.Permissions.Promote, "promotion", code)
		return false, code, nil
	end
	if type(toRank) ~= "string" or self._deps.schema.RankIndex(toRank, self._config.RankOrder) == nil then
		return false, "UNKNOWN_RANK", nil
	end
	local cleanReason = self:_cleanText(reason, self._config.MaxReasonLength)
	if cleanReason == nil then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil
	local source = if type(options.source) == "string" and #options.source <= 32 then options.source else "manual"

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		local fromRank = state.rank.current
		local kind = self._deps.schema.ClassifyRank(fromRank, toRank, self._config.RankOrder)
		if kind == "same" then
			return nil, "SAME_RANK", nil
		end
		if not self._config.AllowSkipRanks then
			local fromIndex = self._deps.schema.RankIndex(fromRank, self._config.RankOrder)
			local toIndex = self._deps.schema.RankIndex(toRank, self._config.RankOrder)
			if fromIndex ~= nil and toIndex ~= nil and math.abs(toIndex - fromIndex) > 1 then
				return nil, "SKIP_NOT_ALLOWED", nil
			end
		end
		local entry = {
			kind = kind,
			fromRank = fromRank,
			toRank = toRank,
			at = ctx.at,
			actorUid = actor.UserId,
			reason = cleanReason,
			source = source,
			opId = opId,
		}
		self:_append(state, "history", entry, ctx)
		state.rank.current = toRank
		state.rank.since = ctx.at
		state.rank.changedByUid = actor.UserId
		if kind == "promotion" then
			state.counters.promotions += 1
		elseif kind == "demotion" then
			state.counters.demotions += 1
		end
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.promotion", self.Permissions.Promote, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.Promoted, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		fromRank = record.fromRank,
		toRank = record.toRank,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "rank",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.promotion", self.Permissions.Promote, "success", {
		toRank = record.toRank,
		fromRank = record.fromRank,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:RecordTransfer(actor: any, target: any, toUnit: string, reason: string, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.Transfer)
	if not allowed then
		self:_deny(actor, target, self.Permissions.Transfer, "transfer", code)
		return false, code, nil
	end
	local cleanUnit = self:_cleanText(toUnit, self._config.MaxTextLength)
	local cleanReason = self:_cleanText(reason, self._config.MaxReasonLength)
	if cleanUnit == nil or cleanReason == nil then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		local fromUnit = state.unit.current
		if fromUnit == cleanUnit then
			return nil, "SAME_UNIT", nil
		end
		local entry = {
			fromUnit = fromUnit,
			toUnit = cleanUnit,
			at = ctx.at,
			actorUid = actor.UserId,
			reason = cleanReason,
			opId = opId,
		}
		self:_append(state, "transfers", entry, ctx)
		state.unit.current = cleanUnit
		state.unit.since = ctx.at
		state.unit.changedByUid = actor.UserId
		state.counters.transfers += 1
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.transfer", self.Permissions.Transfer, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.Transferred, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		fromUnit = record.fromUnit,
		toUnit = record.toUnit,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "transfer",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.transfer", self.Permissions.Transfer, "success", {
		toUnit = record.toUnit,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:EnrollCourse(actor: any, target: any, courseId: string, name: string, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.ManageCourses)
	if not allowed then
		self:_deny(actor, target, self.Permissions.ManageCourses, "course.enroll", code)
		return false, code, nil
	end
	if not self._deps.schema.IsId(courseId, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	local cleanName = self:_cleanText(name, self._config.MaxTextLength)
	if cleanName == nil then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		for _, course in ipairs(state.courses) do
			if type(course) == "table" and course.courseId == courseId and course.status == "enrolled" then
				return nil, "DUPLICATE", nil
			end
		end
		local entry = {
			courseId = courseId,
			name = cleanName,
			status = "enrolled",
			at = ctx.at,
			actorUid = actor.UserId,
			opId = opId,
		}
		self:_append(state, "courses", entry, ctx)
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.course.enroll", self.Permissions.ManageCourses, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return false, "DUPLICATE", nil
	end
	self:_emit(self._deps.schema.Events.CourseEnrolled, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		courseId = courseId,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "course",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.course.enroll", self.Permissions.ManageCourses, "success", {
		courseId = courseId,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:CompleteCourse(actor: any, target: any, courseId: string, result: any?, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.ManageCourses)
	if not allowed then
		self:_deny(actor, target, self.Permissions.ManageCourses, "course.complete", code)
		return false, code, nil
	end
	if not self._deps.schema.IsId(courseId, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	result = if type(result) == "table" then result else {}
	local status = result.status or "completed"
	if not self._deps.schema.CourseStatuses[status] or status == "enrolled" then
		return false, "INVALID_ARG", nil
	end
	local score = result.score
	if score ~= nil and (not isFiniteNumber(score) or score < 0 or score > 1000) then
		return false, "INVALID_ARG", nil
	end
	local note = self:_cleanText(result.note, 200)
	if result.note ~= nil and note == nil then
		return false, "INVALID_ARG", nil
	end

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		local index: number? = nil
		for cursor = #state.courses, 1, -1 do
			local course = state.courses[cursor]
			if type(course) == "table" and course.courseId == courseId and course.status == "enrolled" then
				index = cursor
				break
			end
		end
		if index == nil then
			return nil, "NOT_ENROLLED", nil
		end
		local entry = state.courses[index]
		entry.status = status
		entry.completedAt = ctx.at
		entry.completedByUid = actor.UserId
		entry.score = score
		entry.note = note
		if status == "completed" then
			state.counters.coursesCompleted += 1
		end
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.course.complete", self.Permissions.ManageCourses, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	self:_emit(self._deps.schema.Events.CourseCompleted, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		courseId = courseId,
		status = record.status,
		score = record.score,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "course",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.course.complete", self.Permissions.ManageCourses, "success", {
		courseId = courseId,
		status = record.status,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:IssueCertificate(actor: any, target: any, certificateId: string, courseId: string?, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.IssueCertificate)
	if not allowed then
		self:_deny(actor, target, self.Permissions.IssueCertificate, "certificate.issue", code)
		return false, code, nil
	end
	if not self._deps.schema.IsId(certificateId, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	if courseId ~= nil and not self._deps.schema.IsId(courseId, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local now = self:_now()
	local expiresAt = options.expiresAt
	if expiresAt ~= nil and (not isFiniteNumber(expiresAt) or expiresAt <= now) then
		return false, "INVALID_ARG", nil
	end
	local note = self:_cleanText(options.note, 200)
	if options.note ~= nil and note == nil then
		return false, "INVALID_ARG", nil
	end
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		for _, certificate in ipairs(state.certificates) do
			if type(certificate) == "table" and certificate.certificateId == certificateId
				and (certificate.expiresAt == nil or certificate.expiresAt > ctx.at)
			then
				return nil, "DUPLICATE", nil
			end
		end
		if courseId ~= nil and self._config.RequireCourseForCertificate then
			local completed = false
			for _, course in ipairs(state.courses) do
				if type(course) == "table" and course.courseId == courseId and course.status == "completed" then
					completed = true
					break
				end
			end
			if not completed then
				return nil, "COURSE_NOT_COMPLETED", nil
			end
		end
		local entry = {
			certificateId = certificateId,
			courseId = courseId,
			at = ctx.at,
			issuedByUid = actor.UserId,
			expiresAt = expiresAt,
			note = note,
			opId = opId,
		}
		self:_append(state, "certificates", entry, ctx)
		state.counters.certificates += 1
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.certificate.issue", self.Permissions.IssueCertificate, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return false, "DUPLICATE", nil
	end
	self:_emit(self._deps.schema.Events.CertificateIssued, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		certificateId = certificateId,
		courseId = courseId,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "certificate",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.certificate.issue", self.Permissions.IssueCertificate, "success", {
		certificateId = certificateId,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:GrantDecoration(actor: any, target: any, decorationId: string, name: string, citation: string, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.GrantDecoration)
	if not allowed then
		self:_deny(actor, target, self.Permissions.GrantDecoration, "decoration.grant", code)
		return false, code, nil
	end
	if not self._deps.schema.IsId(decorationId, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	local cleanName = self:_cleanText(name, self._config.MaxTextLength)
	local cleanCitation = self:_cleanText(citation, self._config.MaxReasonLength)
	if cleanName == nil or cleanCitation == nil then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		local entry = {
			decorationId = decorationId,
			name = cleanName,
			citation = cleanCitation,
			at = ctx.at,
			grantedByUid = actor.UserId,
			opId = opId,
		}
		self:_append(state, "decorations", entry, ctx)
		state.counters.decorations += 1
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.decoration.grant", self.Permissions.GrantDecoration, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.DecorationGranted, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		decorationId = decorationId,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "decoration",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.decoration.grant", self.Permissions.GrantDecoration, "success", {
		decorationId = decorationId,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:IssueWarning(actor: any, target: any, severity: string, reason: string, options: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	local allowed, code = self:CanModify(actor, target, self.Permissions.IssueWarning)
	if not allowed then
		self:_deny(actor, target, self.Permissions.IssueWarning, "warning.issue", code)
		return false, code, nil
	end
	if not self._deps.schema.Severities[severity] then
		return false, "INVALID_ARG", nil
	end
	local cleanReason = self:_cleanText(reason, self._config.MaxReasonLength)
	if cleanReason == nil then
		return false, "INVALID_ARG", nil
	end
	options = if type(options) == "table" then options else {}
	local expiresAt = options.expiresAt
	if expiresAt ~= nil and (not isFiniteNumber(expiresAt) or expiresAt <= self:_now()) then
		return false, "INVALID_ARG", nil
	end
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = actor.UserId
		if opId ~= nil then
			local existing = self:_findByOpId(state, opId)
			if existing ~= nil then
				return nil, nil, existing
			end
		end
		local entry = {
			severity = severity,
			reason = cleanReason,
			at = ctx.at,
			actorUid = actor.UserId,
			expiresAt = expiresAt,
			opId = opId,
		}
		self:_append(state, "warnings", entry, ctx)
		state.counters.warnings += 1
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.warning.issue", self.Permissions.IssueWarning, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	if updateCode == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.WarningIssued, {
		userId = target.UserId,
		actorUserId = actor.UserId,
		severity = severity,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "warning",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.warning.issue", self.Permissions.IssueWarning, "success", {
		severity = severity,
		seq = record.seq,
	})
	return true, nil, record
end

-- Auto-servico: o proprio alvo reconhece a advertencia. Sem permissao extra.
function CareerService:AcknowledgeWarning(player: any, warningId: string): (boolean, string?, any?)
	if not isPlayerLike(player) then
		return false, "INVALID_ARG", nil
	end
	if not self._deps.schema.IsId(warningId, 96) then
		return false, "INVALID_ARG", nil
	end
	local ok, updateCode, record = self:_updateCareer(player, function(state: any, ctx: any): (any, string?, any?)
		local found: any = nil
		for _, warning in ipairs(state.warnings) do
			if type(warning) == "table" and warning.id == warningId then
				found = warning
				break
			end
		end
		if found == nil then
			return nil, "NOT_FOUND", nil
		end
		if found.acknowledgedAt ~= nil then
			return nil, "ALREADY_ACKNOWLEDGED", nil
		end
		found.acknowledgedAt = ctx.at
		found.acknowledgedBy = player.UserId
		return found
	end)

	if not ok then
		return false, updateCode, nil
	end
	self:_emit(self._deps.schema.Events.WarningAcknowledged, {
		userId = player.UserId,
		warningId = warningId,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = player.UserId,
		category = "warning",
		recordId = record.id,
	})
	self:_audit(player, player, "career.warning.acknowledge", "career.warning", "success", { seq = record.seq })
	return true, nil, record
end

-- Registro de atividade. actor = nil e reservado ao servidor (sistema).
function CareerService:LogActivity(actor: any, target: any, activityType: string, detail: any?): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if not self._deps.schema.IsId(activityType, MAX_ID) then
		return false, "INVALID_ARG", nil
	end
	local cleanDetail, detailCode = self:_sanitizeDetail(detail)
	if detailCode ~= nil then
		return false, detailCode, nil
	end
	if actor ~= nil then
		if not isPlayerLike(actor) then
			return false, "INVALID_ARG", nil
		end
		local code: string? = nil
		if not self:HasPermission(actor, self.Permissions.LogActivity) then
			code = "DENIED"
		elseif actor.UserId ~= target.UserId
			and not self:HasPermission(actor, "admin.commands")
			and not self._deps.permissions:Outranks(actor, target)
		then
			code = "OUTRANKED"
		end
		if code ~= nil then
			self:_deny(actor, target, self.Permissions.LogActivity, "activity", code)
			return false, code, nil
		end
	end

	local ok, updateCode, record = self:_updateCareer(target, function(state: any, ctx: any): (any, string?, any?)
		ctx.actorUid = if actor ~= nil then actor.UserId else nil
		local entry = {
			type = activityType,
			at = ctx.at,
			actorUid = ctx.actorUid,
			detail = cleanDetail,
		}
		self:_append(state, "activity", entry, ctx)
		state.counters.activity += 1
		return entry
	end)

	if not ok then
		self:_audit(actor, target, "career.activity.log", self.Permissions.LogActivity, "failed", { code = updateCode })
		return false, updateCode, nil
	end
	self:_emit(self._deps.schema.Events.ActivityLogged, {
		userId = target.UserId,
		actorUserId = if actor ~= nil then actor.UserId else nil,
		activityType = activityType,
		seq = record.seq,
	})
	self:_emit(self._deps.schema.Events.Changed, {
		userId = target.UserId,
		category = "activity",
		recordId = record.id,
	})
	self:_audit(actor, target, "career.activity.log", self.Permissions.LogActivity, "success", {
		activityType = activityType,
		seq = record.seq,
	})
	return true, nil, record
end

function CareerService:Release(player: any): ()
	if not isPlayerLike(player) then
		return
	end
	self:_emit(self._deps.schema.Events.Released, { userId = player.UserId })
end

return CareerService
