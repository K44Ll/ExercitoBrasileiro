--!strict
--[[
	TrainingService - sistema de formacao teorica e pratica (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/12 - Sistema de Formacao.md.
	Staging: game-source/EB-Sistemas/Formacao (nada foi instalado no jogo).

	Responsabilidade unica: ser o dono do catalogo de cursos e das turmas de
	formacao (abertura, inscricao, avaliacao por modulo, resultado e emissao de
	certificado), com autorizacao, auditoria e eventos. O dado persistido passa
	sempre pelo DataService:

	  - perfil  : namespace "training" (historico de resultados do aluno)
	  - catalogo: store global "EBTraining_v1" (cursos, turmas, meta)

	Ao certificar, a ficha oficial e do CareerService: o servico chama a porta
	`career:Certify(actor, target, spec)` e so grava o certificado local se ela
	aprovar. O servico nunca escreve no namespace "career".

	Protocolo (mesmo do CareerService staging): Init(deps) -> Start() -> Stop();
	Reset() so para testes.

	Dependencias injetadas:
	  data        : DataService-like { Get(player, ns), Update(player, ns, fn) }  (obrigatoria)
	  permissions : PermissionService-like { Has(player, perm), GetLevel(player) } (obrigatoria)
	  schema      : TrainingSchema-like (obrigatoria)
	  career      : CareerService-like { Certify(actor, target, spec), HasCompletedCourse?(player, courseId) } (opcional)
	  store       : store global do DataService { Get(key), Update(key, fn), Set? } (opcional; ausente = memoria)
	  audit, events, clock, logger, generateId, resolvePlayer, config (opcionais)

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local TrainingService = {}

TrainingService.Name = "TrainingService"
TrainingService.Dependencies = { "DataService", "PermissionService", "EventService" }
TrainingService.Version = "0.1.0"

TrainingService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_LOADED = "NOT_LOADED",
	DENIED = "DENIED",
	SELF_TARGET = "SELF_TARGET",
	UNKNOWN_COURSE = "UNKNOWN_COURSE",
	COURSE_INACTIVE = "COURSE_INACTIVE",
	LEVEL_REQUIRED = "LEVEL_REQUIRED",
	PREREQUISITE = "PREREQUISITE",
	CLASS_FULL = "CLASS_FULL",
	CLASS_CLOSED = "CLASS_CLOSED",
	CLASS_NOT_ACTIVE = "CLASS_NOT_ACTIVE",
	ALREADY_ENROLLED = "ALREADY_ENROLLED",
	NOT_ENROLLED = "NOT_ENROLLED",
	INSTRUCTOR_TARGET = "INSTRUCTOR_TARGET",
	UNKNOWN_MODULE = "UNKNOWN_MODULE",
	INCOMPLETE_ASSESSMENT = "INCOMPLETE_ASSESSMENT",
	ALREADY_FINALIZED = "ALREADY_FINALIZED",
	NOT_APPROVED = "NOT_APPROVED",
	PENDING_FINALIZATION = "PENDING_FINALIZATION",
	DUPLICATE = "DUPLICATE",
	LIMIT_REACHED = "LIMIT_REACHED",
	NOT_FOUND = "NOT_FOUND",
	NOT_READY = "NOT_READY",
	CAREER_REJECTED = "CAREER_REJECTED",
	SAVE_FAILED = "SAVE_FAILED",
	THROTTLED = "THROTTLED",
})

-- Permissoes pedidas ao catalogo do Policy (Equipe 1/2). Sem a permissao na
-- Policy, Has = false (fail-closed) e a acao e negada.
TrainingService.Permissions = table.freeze({
	Read = "training.read", -- propria ficha / turmas
	ReadOthers = "training.read.others", -- ficha e lista nominal de terceiros
	Enroll = "training.enroll", -- inscrever-se em turma
	Manage = "training.manage", -- criar/editar/arquivar curso
	Instruct = "training.instruct", -- abrir/encerrar turma, inscrever outros
	Assess = "training.assess", -- avaliar modulo e finalizar aluno
	Certify = "training.certify", -- emitir certificado (via CareerService)
	Admin = "training.admin", -- override administrativo
})

local MAX_ID = 64
local MAX_TEXT = 80
local MAX_DESCRIPTION = 512
local MAX_NOTE = 200
local MAX_REASON = 200
local HISTORY_LIMIT = 50
local HISTORY_MAX = 200
local MAX_CRITERIA = 6
local DEFAULT_PAGE = 12

-- ===== Estado do singleton (limpo por Reset) =====

TrainingService._deps = nil :: any
TrainingService._config = nil :: any
TrainingService._started = false
TrainingService._store = nil :: any
TrainingService._courses = {} :: any
TrainingService._classes = {} :: any
TrainingService._memorySeq = 0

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

-- Store em memoria: quando o Bootstrap nao injeta `store`, o servico roda com
-- o mesmo codigo, so que sem persistencia entre sessoes.
local function memoryStore(): any
	local rows: any = {}
	local store = {}
	function store:Get(key: string): any
		local value = rows[key]
		return deepCopy(value)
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

function TrainingService.Init(deps: any): ()
	assert(TrainingService._deps == nil, "TrainingService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "TrainingService: deps obrigatorio")

	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"TrainingService: deps.data.Get/Update obrigatorios")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function" and type(deps.permissions.GetLevel) == "function",
		"TrainingService: deps.permissions.Has/GetLevel obrigatorios")

	local schema = deps.schema
	assert(type(schema) == "table", "TrainingService: deps.schema obrigatorio")
	for _, method in ipairs({ "Normalize", "Validate", "ValidateCourse", "ValidateClass", "CleanText", "IsId", "IsUid", "IsScore", "Round1", "WeightedScore", "IsApproved" }) do
		assert(type(schema[method]) == "function", "TrainingService: schema." .. method .. " obrigatorio")
	end
	assert(type(schema.Namespaces) == "table" and type(schema.Namespaces.Training) == "string", "TrainingService: schema.Namespaces.Training obrigatorio")
	assert(type(schema.StoreKeys) == "table" and type(schema.StoreKeys.Courses) == "string", "TrainingService: schema.StoreKeys obrigatorio")
	assert(type(schema.Events) == "table" and type(schema.Events.ClassOpened) == "string", "TrainingService: schema.Events obrigatorio")

	if deps.career ~= nil then
		assert(type(deps.career) == "table" and type(deps.career.Certify) == "function",
			"TrainingService: career.Certify obrigatorio quando career e injetado")
	end
	if deps.store ~= nil then
		assert(type(deps.store) == "table" and type(deps.store.Get) == "function" and type(deps.store.Update) == "function",
			"TrainingService: deps.store.Get/Update obrigatorios")
	end
	if deps.resolvePlayer ~= nil then
		assert(type(deps.resolvePlayer) == "function", "TrainingService: resolvePlayer deve ser funcao")
	end

	TrainingService._deps = {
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
	TrainingService._store = if deps.store ~= nil then deps.store else memoryStore()
	TrainingService._courses = {}
	TrainingService._classes = {}
	TrainingService._memorySeq = 0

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

	TrainingService._config = {
		MaxTextLength = if isInteger(config.MaxTextLength) and config.MaxTextLength >= 1 then config.MaxTextLength else MAX_TEXT,
		MaxNoteLength = if isInteger(config.MaxNoteLength) and config.MaxNoteLength >= 1 then config.MaxNoteLength else MAX_NOTE,
		MinStudentsToStart = if isInteger(config.MinStudentsToStart) and config.MinStudentsToStart >= 1 then config.MinStudentsToStart else 1,
		AllowLateEnlist = config.AllowLateEnlist ~= false,
		AllowReassess = config.AllowReassess ~= false,
		RequireInstructorLevel = config.RequireInstructorLevel ~= false,
		Limits = limits,
	}
end

function TrainingService.Start(): ()
	assert(TrainingService._deps ~= nil, "TrainingService: Start sem Init")
	assert(not TrainingService._started, "TrainingService: Start chamado duas vezes")
	TrainingService._started = true
	TrainingService:_loadFromStore()
end

function TrainingService.Stop(): ()
	TrainingService._started = false
end

-- Apenas testes: limpa o singleton.
function TrainingService.Reset(): ()
	TrainingService._deps = nil
	TrainingService._config = nil
	TrainingService._started = false
	TrainingService._store = nil
	TrainingService._courses = {}
	TrainingService._classes = {}
	TrainingService._memorySeq = 0
end

-- ===== Internos =====

function TrainingService:_now(): number
	return self._deps.clock()
end

function TrainingService:_log(message: string): ()
	self._deps.logger(message)
end

function TrainingService:_emit(name: any, payload: any): ()
	local events = self._deps.events
	if events == nil or type(events.Emit) ~= "function" then
		return
	end
	pcall(function()
		events:Emit(name, payload)
	end)
end

function TrainingService:_cleanText(value: any, maxLength: number?): string?
	return self._deps.schema.CleanText(value, maxLength or self._config.MaxTextLength)
end

function TrainingService:_audit(actor: any, target: any, recordType: string, action: string, outcome: string, detail: any?): ()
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
		self:_log("[TrainingService] auditoria falhou: " .. tostring(err))
	end
end

function TrainingService:_deny(actor: any, target: any, permission: string, action: string, code: string?): ()
	self:_emit(self._deps.schema.Events.Denied, {
		actorUserId = if isPlayerLike(actor) then actor.UserId else nil,
		targetUserId = if isPlayerLike(target) then target.UserId else nil,
		permission = permission,
		action = action,
		code = code,
	})
	self:_audit(actor, target, "training." .. action, permission, "denied", { code = code })
end

function TrainingService:_has(actor: any, permission: string): boolean
	if not isPlayerLike(actor) then
		return false
	end
	return self._deps.permissions:Has(actor, permission) == true
end

function TrainingService:_levelOf(player: any): number
	if not isPlayerLike(player) then
		return 0
	end
	local level = self._deps.permissions:GetLevel(player)
	return if isFiniteNumber(level) then level else 0
end

function TrainingService:_findModule(course: any, moduleId: any): any?
	if type(course) ~= "table" or type(course.modules) ~= "table" or not self._deps.schema.IsId(moduleId, 32) then
		return nil
	end
	for _, module in ipairs(course.modules) do
		if type(module) == "table" and module.id == moduleId then
			return module
		end
	end
	return nil
end

-- Instrutor da turma (ou staff com admin.commands).
function TrainingService:_canInstructClass(actor: any, class: any): boolean
	if not isPlayerLike(actor) or type(class) ~= "table" then
		return false
	end
	if not self:_has(actor, self.Permissions.Instruct) then
		return false
	end
	if class.instructorUserId == actor.UserId then
		return true
	end
	return self:_has(actor, "admin.commands")
end

-- Conclusao de curso na fonte oficial (carreira); fallback no certificado local.
function TrainingService:_hasCompletedCourse(player: any, courseId: string): boolean
	local career = self._deps.career
	if career ~= nil then
		if type(career.HasCompletedCourse) == "function" then
			local ok, value = pcall(career.HasCompletedCourse, career, player, courseId)
			if ok then
				return value == true
			end
		elseif type(career.Get) == "function" then
			local ok, state = pcall(career.Get, career, player)
			if ok and type(state) == "table" and type(state.courses) == "table" then
				for _, course in ipairs(state.courses) do
					if type(course) == "table" and course.courseId == courseId and course.status == "completed" then
						return true
					end
				end
				return false
			end
		end
	end
	local record = self:_readRecord(player)
	if record == nil then
		return false
	end
	local now = self:_now()
	for _, certificate in ipairs(record.certificates) do
		if type(certificate) == "table" and certificate.courseId == courseId
			and (certificate.expiresAt == nil or certificate.expiresAt > now)
		then
			return true
		end
	end
	return false
end

-- Le uma copia normalizada e mutavel do namespace do aluno (nil se nao carregado).
function TrainingService:_readRecord(player: any): any?
	local ok, state = pcall(function()
		return self._deps.data:Get(player, self._deps.schema.Namespaces.Training)
	end)
	if not ok or type(state) ~= "table" then
		return nil
	end
	return self._deps.schema.Normalize(state)
end

-- Executa um Update no namespace do aluno.
-- apply(state) -> (record, failureCode?, duplicateRecord?)
function TrainingService:_updateRecord(target: any, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
	local record: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._deps.data:Update(target, self._deps.schema.Namespaces.Training, function(old: any)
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

-- Acrescenta um registro na ficha do aluno com seq/id unicos e retencao.
function TrainingService:_appendRecord(state: any, listName: string, userId: number, entry: any): any
	state.lastSeq += 1
	entry.seq = state.lastSeq
	entry.id = self._deps.generateId(listName, userId, state.lastSeq)
	table.insert(state[listName], entry)

	local limit = self._config.Limits[listName]
	if limit ~= nil then
		while #state[listName] > limit do
			table.remove(state[listName], 1)
			state.counters.droppedRecords += 1
		end
	end
	return entry
end

-- Resultado de uma turma na ficha do aluno. Idempotente por classId: repetir
-- (retry apos falha parcial) devolve a entrada original sem duplicar.
function TrainingService:_recordClassOutcome(target: any, classId: string, status: string, fields: any): (boolean, string?, any?)
	return self:_updateRecord(target, function(state: any): (any, string?, any?)
		for _, entry in ipairs(state.enrollments) do
			if type(entry) == "table" and entry.classId == classId then
				return nil, nil, entry
			end
		end
		local entry = {
			classId = classId,
			courseId = fields.courseId,
			courseName = fields.courseName,
			status = status,
			at = fields.at,
			completedAt = fields.completedAt,
			finalScore = fields.finalScore,
			opId = fields.opId,
		}
		self:_appendRecord(state, "enrollments", target.UserId, entry)
		if status == "approved" then
			state.counters.approved += 1
		elseif status == "failed" then
			state.counters.failed += 1
		else
			state.counters.dropped += 1
		end
		return entry
	end)
end

-- ===== Store global (catalogo/turmas) =====

function TrainingService:_readStoreMap(key: string): any
	local ok, value = pcall(self._store.Get, self._store, key)
	if ok and type(value) == "table" then
		return deepCopy(value)
	end
	return {}
end

-- Executa um Update num mapa do store e so atualiza o cache se persistiu.
function TrainingService:_mutate(key: string, cacheName: string, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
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

function TrainingService:_nextSeq(): number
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

function TrainingService:_loadFromStore(): ()
	local courses = self:_readStoreMap(self._deps.schema.StoreKeys.Courses)
	self._courses = {}
	for id, course in pairs(courses) do
		local valid = self._deps.schema.ValidateCourse(course)
		if valid and course.id == id then
			self._courses[id] = deepCopy(course)
		else
			self:_log("[TrainingService] curso invalido descartado na carga: " .. tostring(id))
		end
	end

	local classes = self:_readStoreMap(self._deps.schema.StoreKeys.Classes)
	self._classes = {}
	for id, class in pairs(classes) do
		local valid = self._deps.schema.ValidateClass(class)
		if valid and class.id == id then
			self._classes[id] = deepCopy(class)
		else
			self:_log("[TrainingService] turma invalida descartada na carga: " .. tostring(id))
		end
	end
end

function TrainingService:_countMap(map: any): number
	local count = 0
	for _ in pairs(map) do
		count += 1
	end
	return count
end

function TrainingService:_countActiveClasses(): number
	local count = 0
	for _, class in pairs(self._classes) do
		if type(class) == "table" and (class.status == "scheduled" or class.status == "active") then
			count += 1
		end
	end
	return count
end

function TrainingService:_findClassByOpId(opId: string): any?
	for _, class in pairs(self._classes) do
		if type(class) == "table" and class.opId == opId then
			return class
		end
	end
	return nil
end

-- ===== Consulta do catalogo =====

function TrainingService:GetCourse(courseId: any): any?
	if type(courseId) ~= "string" then
		return nil
	end
	local course = self._courses[courseId]
	if course == nil then
		return nil
	end
	return deepFreeze(deepCopy(course))
end

-- Catalogo de cursos (resumo institucional, nao e dado sensivel).
-- filter = { includeInactive = boolean?, level = number? }
function TrainingService:GetCourses(filter: any?): { any }
	filter = if type(filter) == "table" then filter else {}
	local list: { any } = {}
	for _, course in pairs(self._courses) do
		local visible = course.active == true or filter.includeInactive == true
		local levelOk = if isInteger(filter.level) then course.level == filter.level else true
		if visible and levelOk then
			table.insert(list, deepCopy(course))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		local la = if isFiniteNumber(a.level) then a.level else 0
		local lb = if isFiniteNumber(b.level) then b.level else 0
		if la ~= lb then
			return la < lb
		end
		return tostring(a.name) < tostring(b.name)
	end)
	return deepFreeze(list)
end

function TrainingService:GetClass(classId: any): any?
	if type(classId) ~= "string" then
		return nil
	end
	local class = self._classes[classId]
	if class == nil then
		return nil
	end
	return deepFreeze(deepCopy(class))
end

-- Resumo operacional de turmas (sem notas nem detalhe nominal): publico.
-- filter = { courseId?, instructorUserId?, status?, limit? }
function TrainingService:GetActiveClasses(filter: any?): { any }
	filter = if type(filter) == "table" then filter else {}
	local limit = DEFAULT_PAGE
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 50)
	end
	local list: { any } = {}
	for _, class in pairs(self._classes) do
		local include = class.status == "scheduled" or class.status == "active"
		if type(filter.status) == "string" then
			include = class.status == filter.status
		end
		if include and filter.courseId ~= nil and class.courseId ~= filter.courseId then
			include = false
		end
		if include and filter.instructorUserId ~= nil and class.instructorUserId ~= filter.instructorUserId then
			include = false
		end
		if include then
			local enrolledCount = 0
			for _, entry in pairs(class.enrolled) do
				if type(entry) == "table" and entry.status == "enrolled" then
					enrolledCount += 1
				end
			end
			table.insert(list, {
				id = class.id,
				courseId = class.courseId,
				courseName = class.courseName,
				instructorUserId = class.instructorUserId,
				instructorName = class.instructorName,
				location = class.location,
				status = class.status,
				startsAt = class.startsAt,
				endsAt = class.endsAt,
				seats = class.seats,
				enrolled = enrolledCount,
				opsTrainingId = class.opsTrainingId,
			})
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		local sa = if isFiniteNumber(a.startsAt) then a.startsAt else 0
		local sb = if isFiniteNumber(b.startsAt) then b.startsAt else 0
		if sa ~= sb then
			return sa < sb
		end
		return tostring(a.id) < tostring(b.id)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

-- ===== Consulta do aluno =====

function TrainingService:GetRecord(player: any): any?
	if not isPlayerLike(player) then
		return nil
	end
	local record = self:_readRecord(player)
	if record == nil then
		return nil
	end
	return deepFreeze(record)
end

function TrainingService:GetSummary(player: any): any?
	if not isPlayerLike(player) then
		return nil
	end
	local record = self:_readRecord(player)
	if record == nil then
		return nil
	end
	local now = self:_now()
	local activeCertificates = 0
	for _, certificate in ipairs(record.certificates) do
		if type(certificate) == "table" and (certificate.expiresAt == nil or certificate.expiresAt > now) then
			activeCertificates += 1
		end
	end
	return deepFreeze({
		approved = record.counters.approved,
		failed = record.counters.failed,
		dropped = record.counters.dropped,
		certificates = record.counters.certificates,
		activeCertificates = activeCertificates,
	})
end

-- Linha do tempo unificada (mais recente primeiro).
-- filter = { categories = { "enrollment" | "certificate" }?, from?, to?, limit? }
function TrainingService:GetHistory(player: any, filter: any?): { any }?
	if not isPlayerLike(player) then
		return nil
	end
	local record = self:_readRecord(player)
	if record == nil then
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
	local limit = HISTORY_LIMIT
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, HISTORY_MAX)
	end

	local entries: { any } = {}
	local sources: { any } = {
		{ list = record.enrollments, category = "enrollment" },
		{ list = record.certificates, category = "certificate" },
	}
	for _, source in ipairs(sources) do
		if categories == nil or categories[source.category] == true then
			for _, item in ipairs(source.list) do
				if type(item) == "table" and isFiniteNumber(item.at)
					and (from == nil or item.at >= from)
					and (to == nil or item.at <= to)
				then
					local entry = deepCopy(item)
					entry.category = source.category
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

-- Visao da ficha de formacao para UI/servidor.
function TrainingService:GetView(actor: any, target: any): (boolean, string?, any?)
	if not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local permission = if actor.UserId == target.UserId then self.Permissions.Read else self.Permissions.ReadOthers
	if not self:_has(actor, permission) then
		self:_deny(actor, target, permission, "view", "DENIED")
		return false, "DENIED", nil
	end

	local record = self:_readRecord(target) or self._deps.schema.Defaults()
	local now = self:_now()

	local activeCertificates: { any } = {}
	for _, certificate in ipairs(record.certificates) do
		if type(certificate) == "table" and (certificate.expiresAt == nil or certificate.expiresAt > now) then
			table.insert(activeCertificates, deepCopy(certificate))
		end
	end

	-- Turmas vivas do alvo (o registro operacional fica no store).
	local currentClasses: { any } = {}
	for _, class in pairs(self._classes) do
		local entry = if type(class) == "table" then class.enrolled[tostring(target.UserId)] else nil
		if type(entry) == "table" and (class.status == "scheduled" or class.status == "active") then
			table.insert(currentClasses, {
				classId = class.id,
				courseId = class.courseId,
				courseName = class.courseName,
				status = class.status,
				instructorName = class.instructorName,
				enrolledStatus = entry.status,
			})
		end
	end

	local view = {
		userId = target.UserId,
		summary = {
			approved = record.counters.approved,
			failed = record.counters.failed,
			dropped = record.counters.dropped,
			certificates = record.counters.certificates,
			activeCertificates = #activeCertificates,
		},
		recent = self:GetHistory(target, { limit = 20 }) or {},
		activeCertificates = activeCertificates,
		currentClasses = currentClasses,
	}
	return true, nil, deepFreeze(view)
end

-- Lista nominal de uma turma. Detalhe (notas/modulos) so para instrutor,
-- staff ou training.read.others; aluno ve a si mesmo e os demais mascarados.
function TrainingService:GetClassView(actor: any, classId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if type(classId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	local class = self._classes[classId]
	if class == nil then
		return false, "NOT_FOUND", nil
	end

	local full = self:_canInstructClass(actor, class) or self:_has(actor, "admin.commands")
	local enrolledSelf = class.enrolled[tostring(actor.UserId)] ~= nil
	if not full and not enrolledSelf then
		if self:_has(actor, self.Permissions.ReadOthers) then
			full = true
		else
			self:_deny(actor, nil, self.Permissions.ReadOthers, "class.view", "DENIED")
			return false, "DENIED", nil
		end
	end

	local keys: { string } = {}
	for key in pairs(class.enrolled) do
		table.insert(keys, key)
	end
	table.sort(keys, function(a: string, b: string): boolean
		return (tonumber(a) or 0) < (tonumber(b) or 0)
	end)

	local students: { any } = {}
	for _, key in ipairs(keys) do
		local entry = class.enrolled[key]
		local own = entry.userId == actor.UserId
		local visible = full or own
		local row: any = {
			userId = entry.userId,
			name = entry.name,
			status = entry.status,
			masked = not visible,
		}
		if visible then
			row.finalScore = entry.finalScore
			row.result = entry.result
			row.finalizedAt = entry.finalizedAt
			row.certificateId = entry.certificateId
			row.assessments = deepCopy(entry.assessments)
		end
		table.insert(students, row)
	end

	local view = {
		id = class.id,
		courseId = class.courseId,
		courseName = class.courseName,
		instructorUserId = class.instructorUserId,
		instructorName = class.instructorName,
		location = class.location,
		status = class.status,
		startsAt = class.startsAt,
		endsAt = class.endsAt,
		seats = class.seats,
		opsTrainingId = class.opsTrainingId,
		canAssess = self:_has(actor, self.Permissions.Assess) and self:_canInstructClass(actor, class),
		canCertify = self:_has(actor, self.Permissions.Certify) and self:_canInstructClass(actor, class),
		students = students,
	}
	return true, nil, deepFreeze(view)
end

-- ===== Catalogo: escrita =====

function TrainingService:_buildCourse(actor: any, spec: any, base: any?): any?
	if type(spec) ~= "table" then
		return nil
	end
	local now = self:_now()

	local modules: { any } = {}
	if type(spec.modules) == "table" then
		for _, module in ipairs(spec.modules) do
			if type(module) ~= "table" then
				return nil
			end
			local criteria: { string } = {}
			if type(module.criteria) == "table" then
				for _, criterion in ipairs(module.criteria) do
					table.insert(criteria, criterion)
				end
			end
			table.insert(modules, {
				id = module.id,
				name = self:_cleanText(module.name, 60),
				weight = module.weight,
				criteria = criteria,
			})
		end
	elseif base ~= nil then
		modules = deepCopy(base.modules)
	end

	local prerequisites: { string } = {}
	if type(spec.prerequisites) == "table" then
		for _, prerequisite in ipairs(spec.prerequisites) do
			table.insert(prerequisites, prerequisite)
		end
	elseif base ~= nil then
		prerequisites = deepCopy(base.prerequisites)
	end

	local instructors: any = nil
	local instructorsSource = if spec.instructors ~= nil then spec.instructors elseif base ~= nil then base.instructors else nil
	if type(instructorsSource) == "table" then
		instructors = {}
		for key, value in pairs(instructorsSource) do
			if value == true then
				instructors[tostring(key)] = true
			end
		end
	end

	local previous: any = if base ~= nil then base else {}
	local rawName = if spec.name ~= nil then spec.name else previous.name
	local rawDescription = if spec.description ~= nil then spec.description else previous.description

	local course = {
		id = if base ~= nil then base.id else spec.id,
		name = self:_cleanText(rawName, 80),
		description = self:_cleanText(rawDescription, MAX_DESCRIPTION),
		level = if spec.level ~= nil then spec.level else (if base ~= nil then base.level else 2),
		minScore = if spec.minScore ~= nil then spec.minScore else (if base ~= nil then base.minScore else 6),
		passRule = if spec.passRule ~= nil then spec.passRule else (if base ~= nil then base.passRule else "average"),
		durationMin = if spec.durationMin ~= nil then spec.durationMin else (if base ~= nil then base.durationMin else 60),
		seats = if spec.seats ~= nil then spec.seats else (if base ~= nil then base.seats else 30),
		prerequisites = prerequisites,
		modules = modules,
		instructors = instructors,
		active = if spec.active ~= nil then spec.active == true else (if base ~= nil then base.active else true),
		createdByUid = if base ~= nil then base.createdByUid else actor.UserId,
		createdAt = if base ~= nil then base.createdAt else now,
		updatedAt = now,
		version = if base ~= nil and isInteger(base.version) then base.version + 1 else 1,
	}
	if not self._deps.schema.ValidateCourse(course) then
		return nil
	end
	return course
end

function TrainingService:CreateCourse(actor: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) then
		self:_deny(actor, nil, self.Permissions.Manage, "course.create", "DENIED")
		return false, "DENIED", nil
	end
	local course = self:_buildCourse(actor, spec, nil)
	if course == nil then
		return false, "INVALID_ARG", nil
	end

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Courses, "_courses", function(courses: any)
		if courses[course.id] ~= nil then
			return nil, "DUPLICATE"
		end
		if self:_countMap(courses) >= self._config.Limits.courses then
			return nil, "LIMIT_REACHED"
		end
		courses[course.id] = course
		return course
	end)
	if not ok then
		self:_audit(actor, nil, "training.course.create", self.Permissions.Manage, "failed", { code = code })
		return false, code, nil
	end
	if code == "DUPLICATE" then
		return false, "DUPLICATE", record
	end

	self:_emit(self._deps.schema.Events.CourseCreated, { courseId = course.id, actorUserId = actor.UserId })
	self:_audit(actor, nil, "training.course.create", self.Permissions.Manage, "success", { courseId = course.id })
	return true, nil, record
end

function TrainingService:UpdateCourse(actor: any, courseId: any, patch: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) then
		self:_deny(actor, nil, self.Permissions.Manage, "course.update", "DENIED")
		return false, "DENIED", nil
	end
	if type(courseId) ~= "string" or type(patch) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	local current = self._courses[courseId]
	if current == nil then
		return false, "NOT_FOUND", nil
	end
	local merged = self:_buildCourse(actor, patch, current)
	if merged == nil then
		return false, "INVALID_ARG", nil
	end

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Courses, "_courses", function(courses: any)
		if courses[courseId] == nil then
			return nil, "NOT_FOUND"
		end
		courses[courseId] = merged
		return merged
	end)
	if not ok then
		self:_audit(actor, nil, "training.course.update", self.Permissions.Manage, "failed", { code = code })
		return false, code, nil
	end
	self:_emit(self._deps.schema.Events.CourseUpdated, { courseId = courseId, actorUserId = actor.UserId, version = merged.version })
	self:_audit(actor, nil, "training.course.update", self.Permissions.Manage, "success", { courseId = courseId })
	return true, nil, record
end

function TrainingService:ArchiveCourse(actor: any, courseId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) then
		self:_deny(actor, nil, self.Permissions.Manage, "course.archive", "DENIED")
		return false, "DENIED", nil
	end
	if type(courseId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	local current = self._courses[courseId]
	if current == nil then
		return false, "NOT_FOUND", nil
	end

	local archived = deepCopy(current)
	archived.active = false
	archived.updatedAt = self:_now()
	archived.version = (if isInteger(current.version) then current.version else 1) + 1

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Courses, "_courses", function(courses: any)
		if courses[courseId] == nil then
			return nil, "NOT_FOUND"
		end
		courses[courseId] = archived
		return archived
	end)
	if not ok then
		self:_audit(actor, nil, "training.course.archive", self.Permissions.Manage, "failed", { code = code })
		return false, code, nil
	end
	if code == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.CourseArchived, { courseId = courseId, actorUserId = actor.UserId })
	self:_audit(actor, nil, "training.course.archive", self.Permissions.Manage, "success", { courseId = courseId })
	return true, nil, record
end

-- ===== Turmas =====

function TrainingService:OpenClass(actor: any, courseId: any, spec: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Instruct) then
		self:_deny(actor, nil, self.Permissions.Instruct, "class.open", "DENIED")
		return false, "DENIED", nil
	end
	if type(courseId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	local course = self._courses[courseId]
	if course == nil then
		return false, "UNKNOWN_COURSE", nil
	end
	if course.active ~= true then
		return false, "COURSE_INACTIVE", nil
	end

	local isStaff = self:_has(actor, "admin.commands")
	if not isStaff then
		if self._config.RequireInstructorLevel and self:_levelOf(actor) < course.level then
			self:_deny(actor, nil, self.Permissions.Instruct, "class.open", "LEVEL_REQUIRED")
			return false, "LEVEL_REQUIRED", nil
		end
		if type(course.instructors) == "table" and next(course.instructors) ~= nil
			and course.instructors[tostring(actor.UserId)] ~= true
		then
			self:_deny(actor, nil, self.Permissions.Instruct, "class.open", "DENIED")
			return false, "DENIED", nil
		end
	end

	spec = if type(spec) == "table" then spec else {}
	local location = self:_cleanText(spec.location or "academia", 64)
	if location == nil then
		return false, "INVALID_ARG", nil
	end
	local now = self:_now()
	local startsAt = if isFiniteNumber(spec.startsAt) then spec.startsAt else now
	if startsAt < now - 60 then
		return false, "INVALID_ARG", nil
	end
	local seats = if isInteger(spec.seats) then spec.seats else course.seats
	if seats < 1 or seats > course.seats then
		return false, "INVALID_ARG", nil
	end
	local opsTrainingId = if self._deps.schema.IsId(spec.opsTrainingId, 96) then spec.opsTrainingId else nil
	local opId = if self._deps.schema.IsId(spec.opId, MAX_ID) then spec.opId else nil

	local seq = self:_nextSeq()
	local classId = string.format("TR-%d-%d", math.floor(now), seq)
	local class = {
		id = classId,
		courseId = course.id,
		courseName = course.name,
		instructorUserId = actor.UserId,
		instructorName = actor.Name,
		location = location,
		seats = seats,
		status = "scheduled",
		startsAt = startsAt,
		endsAt = nil,
		enrolled = {},
		createdByUid = actor.UserId,
		createdAt = now,
		opsTrainingId = opsTrainingId,
		opId = opId,
	}

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		if opId ~= nil then
			for _, existing in pairs(classes) do
				if type(existing) == "table" and existing.opId == opId then
					return nil, nil, existing
				end
			end
		end
		if self:_countMap(classes) >= self._config.Limits.classes then
			return nil, "LIMIT_REACHED"
		end
		local active = 0
		for _, existing in pairs(classes) do
			if type(existing) == "table" and (existing.status == "scheduled" or existing.status == "active") then
				active += 1
			end
		end
		if active >= self._config.Limits.activeClasses then
			return nil, "LIMIT_REACHED"
		end
		classes[classId] = class
		return class
	end)

	if not ok then
		self:_audit(actor, nil, "training.class.open", self.Permissions.Instruct, "failed", { code = code })
		return false, code, nil
	end
	if code == "DUPLICATE" then
		return true, "DUPLICATE", record
	end
	self:_emit(self._deps.schema.Events.ClassOpened, {
		classId = classId,
		courseId = course.id,
		instructorUserId = actor.UserId,
		location = location,
		opsTrainingId = opsTrainingId,
	})
	self:_audit(actor, nil, "training.class.open", self.Permissions.Instruct, "success", { classId = classId, courseId = course.id })
	return true, nil, record
end

function TrainingService:StartClass(actor: any, classId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, nil, self.Permissions.Instruct, "class.start", "DENIED")
		return false, "DENIED", nil
	end
	if class.status ~= "scheduled" then
		return false, "CLASS_CLOSED", nil
	end
	local students = 0
	for _, entry in pairs(class.enrolled) do
		if type(entry) == "table" and entry.status == "enrolled" then
			students += 1
		end
	end
	if students < self._config.MinStudentsToStart then
		return false, "INVALID_ARG", nil
	end

	local now = self:_now()
	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		if current.status ~= "scheduled" then
			return nil, "CLASS_CLOSED"
		end
		current.status = "active"
		current.startsAt = now
		return current
	end)
	if not ok then
		self:_audit(actor, nil, "training.class.start", self.Permissions.Instruct, "failed", { code = code })
		return false, code, nil
	end
	self:_emit(self._deps.schema.Events.ClassStarted, { classId = classId, courseId = class.courseId, instructorUserId = class.instructorUserId })
	self:_audit(actor, nil, "training.class.start", self.Permissions.Instruct, "success", { classId = classId })
	return true, nil, record
end

-- Encerra a turma. Alunos pendentes: instrutor recebe PENDING_FINALIZATION;
-- staff pode encerrar e os pendentes viram `dropped` (ficha so se online).
function TrainingService:FinishClass(actor: any, classId: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, nil, self.Permissions.Instruct, "class.finish", "DENIED")
		return false, "DENIED", nil
	end
	if class.status == "finished" then
		return true, "DUPLICATE", deepFreeze(deepCopy(class))
	end
	if class.status ~= "active" then
		return false, "CLASS_CLOSED", nil
	end

	local pending: { any } = {}
	for _, entry in pairs(class.enrolled) do
		if type(entry) == "table" and entry.status == "enrolled" then
			table.insert(pending, entry)
		end
	end
	if #pending > 0 and not self:_has(actor, "admin.commands") then
		return false, "PENDING_FINALIZATION", nil
	end

	local now = self:_now()
	local unsynced: { any } = {}

	-- Pendentes forcados: grava a ficha ANTES de fechar a turma (idempotente).
	-- Se o fechamento falhar, o retry reencontra os mesmos pendentes e nao duplica.
	for _, entry in ipairs(pending) do
		local player = if type(self._deps.resolvePlayer) == "function" then self._deps.resolvePlayer(entry.userId) else nil
		if isPlayerLike(player) then
			local okRecord = self:_recordClassOutcome(player, classId, "dropped", {
				courseId = class.courseId,
				courseName = class.courseName,
				at = now,
				completedAt = now,
			})
			if not okRecord then
				return false, "SAVE_FAILED", nil
			end
		else
			table.insert(unsynced, entry)
		end
	end

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		if current.status == "finished" then
			return nil, nil, current
		end
		if current.status ~= "active" then
			return nil, "CLASS_CLOSED"
		end
		for _, entry in pairs(current.enrolled) do
			if type(entry) == "table" and entry.status == "enrolled" then
				entry.status = "dropped"
				entry.droppedAt = now
				entry.droppedByUid = actor.UserId
				entry.dropReason = "turma encerrada sem avaliacao"
			end
		end
		current.status = "finished"
		current.finishedAt = now
		current.endsAt = now
		return current
	end)
	if not ok then
		self:_audit(actor, nil, "training.class.finish", self.Permissions.Instruct, "failed", { code = code })
		return false, code, nil
	end
	if code == "DUPLICATE" then
		return true, "DUPLICATE", record
	end

	-- Pendentes offline: nao ha Player para gravar a ficha; fica o sinal para reconciliacao.
	for _, entry in ipairs(unsynced) do
		self:_emit(self._deps.schema.Events.RecordUnsynced, { userId = entry.userId, classId = classId, status = "dropped" })
	end

	self:_emit(self._deps.schema.Events.ClassFinished, { classId = classId, courseId = class.courseId, instructorUserId = class.instructorUserId })
	self:_audit(actor, nil, "training.class.finish", self.Permissions.Instruct, "success", { classId = classId })
	return true, nil, record
end

function TrainingService:CancelClass(actor: any, classId: any, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, nil, self.Permissions.Instruct, "class.cancel", "DENIED")
		return false, "DENIED", nil
	end
	if class.status ~= "scheduled" and class.status ~= "active" then
		return false, "CLASS_CLOSED", nil
	end
	local cleanReason = self:_cleanText(reason, MAX_REASON)
	local now = self:_now()

	local ok, code, record = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		if current.status ~= "scheduled" and current.status ~= "active" then
			return nil, "CLASS_CLOSED"
		end
		for _, entry in pairs(current.enrolled) do
			if type(entry) == "table" and entry.status == "enrolled" then
				entry.status = "dropped"
				entry.droppedAt = now
				entry.droppedByUid = actor.UserId
				entry.dropReason = cleanReason or "turma cancelada"
			end
		end
		current.status = "cancelled"
		current.cancelledAt = now
		current.cancelReason = cleanReason
		return current
	end)
	if not ok then
		self:_audit(actor, nil, "training.class.cancel", self.Permissions.Instruct, "failed", { code = code })
		return false, code, nil
	end
	self:_emit(self._deps.schema.Events.ClassCancelled, { classId = classId, courseId = class.courseId, actorUserId = actor.UserId })
	self:_audit(actor, nil, "training.class.cancel", self.Permissions.Instruct, "success", { classId = classId })
	return true, nil, record
end

-- ===== Inscricao =====

function TrainingService:Enlist(actor: any, classId: any, target: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local student = target or actor
	if not isPlayerLike(student) then
		return false, "INVALID_ARG", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end

	if student.UserId ~= actor.UserId then
		if not self:_canInstructClass(actor, class) then
			self:_deny(actor, student, self.Permissions.Instruct, "class.enlist", "DENIED")
			return false, "DENIED", nil
		end
	else
		if not self:_has(actor, self.Permissions.Enroll) then
			self:_deny(actor, student, self.Permissions.Enroll, "class.enlist", "DENIED")
			return false, "DENIED", nil
		end
	end

	if class.instructorUserId == student.UserId then
		return false, "INSTRUCTOR_TARGET", nil
	end
	local open = class.status == "scheduled" or (class.status == "active" and self._config.AllowLateEnlist)
	if not open then
		return false, "CLASS_CLOSED", nil
	end
	local course = self._courses[class.courseId]
	if course == nil then
		return false, "UNKNOWN_COURSE", nil
	end
	if course.active ~= true then
		return false, "COURSE_INACTIVE", nil
	end
	if self:_levelOf(student) < course.level then
		return false, "LEVEL_REQUIRED", nil
	end
	for _, prerequisite in ipairs(course.prerequisites) do
		if not self:_hasCompletedCourse(student, prerequisite) then
			return false, "PREREQUISITE", nil
		end
	end

	local now = self:_now()
	local entry: any = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		local key = tostring(student.UserId)
		if current.enrolled[key] ~= nil then
			return nil, "ALREADY_ENROLLED"
		end
		local occupied = 0
		for _, roster in pairs(current.enrolled) do
			if type(roster) == "table" and roster.status ~= "dropped" then
				occupied += 1
			end
		end
		if occupied >= current.seats then
			return nil, "CLASS_FULL"
		end
		entry = {
			userId = student.UserId,
			name = student.Name,
			at = now,
			status = "enrolled",
			assessments = {},
		}
		current.enrolled[key] = entry
		return entry
	end)
	if not ok then
		self:_audit(actor, student, "training.class.enlist", if student.UserId ~= actor.UserId then self.Permissions.Instruct else self.Permissions.Enroll, "failed", { code = code })
		return false, code, nil
	end

	self:_emit(self._deps.schema.Events.ClassEnlisted, {
		classId = classId,
		courseId = class.courseId,
		userId = student.UserId,
		byUserId = actor.UserId,
	})
	if student.UserId ~= actor.UserId then
		self:_audit(actor, student, "training.class.enlist", self.Permissions.Instruct, "success", { classId = classId })
	end
	return true, nil, deepFreeze(deepCopy(entry))
end

function TrainingService:DropEnrollment(actor: any, classId: any, target: any?, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	local student = target or actor
	if not isPlayerLike(student) then
		return false, "INVALID_ARG", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end

	if student.UserId ~= actor.UserId then
		if not self:_canInstructClass(actor, class) then
			self:_deny(actor, student, self.Permissions.Instruct, "class.drop", "DENIED")
			return false, "DENIED", nil
		end
	elseif not self:_has(actor, self.Permissions.Enroll) then
		self:_deny(actor, student, self.Permissions.Enroll, "class.drop", "DENIED")
		return false, "DENIED", nil
	end

	if class.status ~= "scheduled" and class.status ~= "active" then
		return false, "CLASS_CLOSED", nil
	end
	local cleanReason = self:_cleanText(reason, MAX_REASON)
	local now = self:_now()

	local okClass, codeClass = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		local roster = current.enrolled[tostring(student.UserId)]
		if roster == nil then
			return nil, "NOT_ENROLLED"
		end
		if roster.status == "dropped" then
			return nil, nil, roster
		end
		if roster.finalizedAt ~= nil then
			return nil, "ALREADY_FINALIZED"
		end
		roster.status = "dropped"
		roster.droppedAt = now
		roster.droppedByUid = actor.UserId
		roster.dropReason = cleanReason
		return roster
	end)
	if not okClass and codeClass ~= "DUPLICATE" then
		return false, codeClass, nil
	end

	-- Historico do aluno (idempotente por classId); se a turma ja estava dropada, ainda grava.
	local okRecord, codeRecord = self:_recordClassOutcome(student, classId, "dropped", {
		courseId = class.courseId,
		courseName = class.courseName,
		at = now,
		completedAt = now,
	})
	if not okRecord and codeRecord ~= "DUPLICATE" then
		return false, codeRecord, nil
	end
	if okClass then
		self:_emit(self._deps.schema.Events.ClassDropped, { classId = classId, courseId = class.courseId, userId = student.UserId, byUserId = actor.UserId })
		self:_audit(actor, student, "training.class.drop", self.Permissions.Enroll, "success", { classId = classId })
	end
	return true, nil, nil
end

-- ===== Avaliacao =====

function TrainingService:Assess(actor: any, classId: any, target: any, moduleId: any, spec: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Assess) then
		self:_deny(actor, target, self.Permissions.Assess, "assess", "DENIED")
		return false, "DENIED", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, target, self.Permissions.Instruct, "assess", "DENIED")
		return false, "DENIED", nil
	end
	if actor.UserId == target.UserId then
		return false, "SELF_TARGET", nil
	end
	if class.status ~= "active" then
		return false, "CLASS_NOT_ACTIVE", nil
	end
	local course = self._courses[class.courseId]
	if course == nil then
		return false, "UNKNOWN_COURSE", nil
	end
	local module = self:_findModule(course, moduleId)
	if module == nil then
		return false, "UNKNOWN_MODULE", nil
	end

	spec = if type(spec) == "table" then spec else {}
	if not self._deps.schema.IsScore(spec.score) then
		return false, "INVALID_ARG", nil
	end
	local criteria: any = nil
	if spec.criteria ~= nil then
		if type(spec.criteria) ~= "table" then
			return false, "INVALID_ARG", nil
		end
		criteria = {}
		for name, value in pairs(spec.criteria) do
			local known = false
			for _, criterion in ipairs(module.criteria) do
				if criterion == name then
					known = true
					break
				end
			end
			if not known or not self._deps.schema.IsScore(value) then
				return false, "INVALID_ARG", nil
			end
			criteria[name] = value
		end
	end
	local note = self:_cleanText(spec.note, MAX_NOTE)
	if spec.note ~= nil and note == nil then
		return false, "INVALID_ARG", nil
	end

	local now = self:_now()
	local assessment: any = nil
	local corrected = false
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		local roster = current.enrolled[tostring(target.UserId)]
		if roster == nil then
			return nil, "NOT_ENROLLED"
		end
		if roster.status ~= "enrolled" then
			return nil, "ALREADY_FINALIZED"
		end
		if roster.assessments[moduleId] ~= nil then
			if not self._config.AllowReassess then
				return nil, "DUPLICATE"
			end
			corrected = true
		end
		assessment = {
			score = self._deps.schema.Round1(spec.score),
			criteria = criteria,
			note = note,
			at = now,
			byUid = actor.UserId,
		}
		roster.assessments[moduleId] = assessment
		return assessment
	end)
	if not ok then
		self:_audit(actor, target, "training.assess", self.Permissions.Assess, "failed", { code = code })
		return false, code, nil
	end

	self:_emit(self._deps.schema.Events.Assessed, {
		userId = target.UserId,
		classId = classId,
		courseId = class.courseId,
		moduleId = moduleId,
		score = assessment.score,
		corrected = corrected,
		byUserId = actor.UserId,
	})
	self:_audit(actor, target, if corrected then "training.assess.corrected" else "training.assess", self.Permissions.Assess, "success", {
		classId = classId,
		moduleId = moduleId,
		score = assessment.score,
	})
	return true, nil, deepFreeze(deepCopy(assessment))
end

function TrainingService:Finalize(actor: any, classId: any, target: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Assess) then
		self:_deny(actor, target, self.Permissions.Assess, "finalize", "DENIED")
		return false, "DENIED", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, target, self.Permissions.Instruct, "finalize", "DENIED")
		return false, "DENIED", nil
	end
	if actor.UserId == target.UserId then
		return false, "SELF_TARGET", nil
	end
	if class.status ~= "active" then
		return false, "CLASS_NOT_ACTIVE", nil
	end
	local course = self._courses[class.courseId]
	if course == nil then
		return false, "UNKNOWN_COURSE", nil
	end
	local roster = class.enrolled[tostring(target.UserId)]
	if roster == nil then
		return false, "NOT_ENROLLED", nil
	end
	if roster.status ~= "enrolled" then
		return false, "ALREADY_FINALIZED", nil
	end

	local scores: { [string]: number } = {}
	for _, module in ipairs(course.modules) do
		local assessment = roster.assessments[module.id]
		if type(assessment) ~= "table" or not self._deps.schema.IsScore(assessment.score) then
			return false, "INCOMPLETE_ASSESSMENT", nil
		end
		scores[module.id] = assessment.score
	end
	local finalScore = self._deps.schema.WeightedScore(course.modules, scores)
	if finalScore == nil then
		return false, "INCOMPLETE_ASSESSMENT", nil
	end
	local approved = self._deps.schema.IsApproved(course, course.modules, scores, finalScore)
	local result = if approved then "approved" else "failed"
	local now = self:_now()

	-- 1) ficha do aluno primeiro (idempotente por classId): um retry apos
	-- falha da turma nao duplica o resultado.
	local okRecord, codeRecord = self:_recordClassOutcome(target, classId, result, {
		courseId = course.id,
		courseName = course.name,
		at = now,
		completedAt = now,
		finalScore = finalScore,
	})
	if not okRecord and codeRecord ~= "DUPLICATE" then
		self:_audit(actor, target, "training.finalize", self.Permissions.Assess, "failed", { code = codeRecord })
		return false, codeRecord, nil
	end

	-- 2) turma.
	local finalized: any = nil
	local okClass, codeClass = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		local currentRoster = current.enrolled[tostring(target.UserId)]
		if currentRoster == nil then
			return nil, "NOT_ENROLLED"
		end
		if currentRoster.finalizedAt ~= nil then
			finalized = currentRoster
			return nil, nil, currentRoster
		end
		if currentRoster.status ~= "enrolled" then
			return nil, "ALREADY_FINALIZED"
		end
		currentRoster.status = result
		currentRoster.finalScore = finalScore
		currentRoster.result = result
		currentRoster.finalizedAt = now
		currentRoster.finalizedByUid = actor.UserId
		finalized = currentRoster
		return currentRoster
	end)

	if not okClass then
		if codeRecord == "DUPLICATE" and codeClass == "ALREADY_FINALIZED" then
			return true, "DUPLICATE", deepFreeze(deepCopy(finalized or roster))
		end
		self:_audit(actor, target, "training.finalize", self.Permissions.Assess, "failed", { code = codeClass })
		return false, codeClass, nil
	end
	if codeClass == "DUPLICATE" then
		return true, "DUPLICATE", deepFreeze(deepCopy(finalized))
	end

	local eventName = if approved then self._deps.schema.Events.Approved else self._deps.schema.Events.Failed
	self:_emit(eventName, {
		userId = target.UserId,
		classId = classId,
		courseId = course.id,
		finalScore = finalScore,
		byUserId = actor.UserId,
	})
	self:_audit(actor, target, "training.finalize", self.Permissions.Assess, "success", {
		classId = classId,
		score = finalScore,
		result = result,
	})
	return true, nil, deepFreeze(deepCopy(finalized))
end

-- ===== Certificacao (integra com CareerService) =====

function TrainingService:Certify(actor: any, classId: any, target: any, options: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or not isPlayerLike(target) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Certify) then
		self:_deny(actor, target, self.Permissions.Certify, "certify", "DENIED")
		return false, "DENIED", nil
	end
	local class = if type(classId) == "string" then self._classes[classId] else nil
	if class == nil then
		return false, "NOT_FOUND", nil
	end
	if not self:_canInstructClass(actor, class) then
		self:_deny(actor, target, self.Permissions.Instruct, "certify", "DENIED")
		return false, "DENIED", nil
	end
	if class.status == "cancelled" then
		return false, "CLASS_CLOSED", nil
	end
	local roster = class.enrolled[tostring(target.UserId)]
	if roster == nil then
		return false, "NOT_ENROLLED", nil
	end
	if roster.status ~= "approved" then
		return false, "NOT_APPROVED", nil
	end
	if roster.certifiedAt ~= nil then
		return true, "DUPLICATE", deepFreeze(deepCopy(roster))
	end

	local career = self._deps.career
	if career == nil or type(career.Certify) ~= "function" then
		return false, "NOT_READY", nil
	end

	options = if type(options) == "table" then options else {}
	local now = self:_now()
	local expiresAt: number? = nil
	if isFiniteNumber(options.expiresAt) then
		if options.expiresAt <= now then
			return false, "INVALID_ARG", nil
		end
		expiresAt = options.expiresAt
	elseif isFiniteNumber(options.validityDays) and options.validityDays > 0 then
		expiresAt = now + math.floor(options.validityDays * 86400)
	end
	local note = self:_cleanText(options.note, MAX_NOTE)
	if options.note ~= nil and note == nil then
		return false, "INVALID_ARG", nil
	end
	local opId = if self._deps.schema.IsId(options.opId, MAX_ID) then options.opId else nil

	-- Deterministico: o retry usa o mesmo id (a carreira trata como DUPLICATE).
	local certificateId = string.format("CERT-%s-%d", classId, target.UserId)

	-- Porta da carreira: ficha oficial do certificado.
	local okCareer, codeCareer = career:Certify(actor, target, {
		certificateId = certificateId,
		courseId = class.courseId,
		courseName = class.courseName,
		classId = classId,
		score = roster.finalScore,
		expiresAt = expiresAt,
		note = note,
		opId = opId,
	})
	if not okCareer and codeCareer ~= "DUPLICATE" then
		self:_emit(self._deps.schema.Events.CertifyFailed, {
			userId = target.UserId,
			classId = classId,
			courseId = class.courseId,
			code = codeCareer,
		})
		self:_audit(actor, target, "training.certify", self.Permissions.Certify, "failed", { code = tostring(codeCareer) })
		return false, "CAREER_REJECTED", { code = codeCareer }
	end

	-- Copia local (a oficial e a da carreira) e marca na turma.
	local okRecord, codeRecord = self:_updateRecord(target, function(state: any): (any, string?, any?)
		for _, certificate in ipairs(state.certificates) do
			if type(certificate) == "table" and certificate.certificateId == certificateId then
				return nil, nil, certificate
			end
		end
		local entry = {
			certificateId = certificateId,
			courseId = class.courseId,
			classId = classId,
			at = now,
			expiresAt = expiresAt,
			byUid = actor.UserId,
		}
		self:_appendRecord(state, "certificates", target.UserId, entry)
		state.counters.certificates += 1
		return entry
	end)
	if not okRecord and codeRecord ~= "DUPLICATE" then
		return false, codeRecord, nil
	end

	local okClass, codeClass = self:_mutate(self._deps.schema.StoreKeys.Classes, "_classes", function(classes: any)
		local current = classes[classId]
		if current == nil then
			return nil, "NOT_FOUND"
		end
		local currentRoster = current.enrolled[tostring(target.UserId)]
		if currentRoster == nil then
			return nil, "NOT_ENROLLED"
		end
		if currentRoster.certifiedAt ~= nil then
			return nil, nil, currentRoster
		end
		currentRoster.certifiedAt = now
		currentRoster.certificateId = certificateId
		return currentRoster
	end)
	if not okClass and codeClass ~= "DUPLICATE" then
		return false, codeClass, nil
	end

	self:_emit(self._deps.schema.Events.Certified, {
		userId = target.UserId,
		classId = classId,
		courseId = class.courseId,
		certificateId = certificateId,
		expiresAt = expiresAt,
		byUserId = actor.UserId,
	})
	self:_audit(actor, target, "training.certify", self.Permissions.Certify, "success", {
		classId = classId,
		certificateId = certificateId,
	})
	return true, nil, deepFreeze({
		certificateId = certificateId,
		courseId = class.courseId,
		classId = classId,
		at = now,
		expiresAt = expiresAt,
	})
end

function TrainingService:Release(player: any): ()
	if not isPlayerLike(player) then
		return
	end
	self:_emit(self._deps.schema.Events.Released, { userId = player.UserId })
end

return TrainingService
