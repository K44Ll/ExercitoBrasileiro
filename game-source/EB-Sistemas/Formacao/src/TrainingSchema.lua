--!strict
--[[
	TrainingSchema - contrato de dados do Sistema de Formacao (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/12 - Sistema de Formacao.md.
	Staging: game-source/EB-Sistemas/Formacao (nada foi instalado no jogo).

	Dois dados persistidos, todos escritos via DataService:

	  - namespace de perfil "training": historico de resultados e certificados
	    do aluno (o certificado oficial continua na ficha do CareerService);
	  - store global "EBTraining_v1" (dono TrainingService): catalogo de cursos,
	    turmas e metadados de sequencia.

	  DataService.RegisterNamespace(TrainingSchema.Namespaces.Training,
	      TrainingSchema.NamespaceSpec())

	Modulo puro: nenhum servico do Roblox e tocado aqui; testavel em Lune.
]]

local TrainingSchema = {}

-- Versao do payload do aluno. Toda mudanca de forma exige Migrate.
TrainingSchema.VERSION = 1

TrainingSchema.Namespaces = table.freeze({
	Training = "training",
	Store = "EBTraining_v1",
})

TrainingSchema.StoreKeys = table.freeze({
	Courses = "courses",
	Classes = "classes",
	Meta = "meta",
})

TrainingSchema.Lists = table.freeze({ "enrollments", "certificates" })

-- Limites: perfil do aluno, catalogos do store e forma de curso/turma.
TrainingSchema.Limits = table.freeze({
	enrollments = 100,
	certificates = 60,
	courses = 80,
	classes = 200,
	activeClasses = 12,
	modules = 12,
	prerequisites = 8,
	criteria = 6,
	seats = 60,
	instructors = 50,
})

-- Escala de notas 0..10 com uma casa decimal.
TrainingSchema.Score = table.freeze({ Min = 0, Max = 10 })

TrainingSchema.PassRules = table.freeze({
	average = true, -- media ponderada >= minScore
	all_modules = true, -- todo modulo >= minScore
})

TrainingSchema.ClassStatuses = table.freeze({
	scheduled = true,
	active = true,
	finished = true,
	cancelled = true,
})

-- Status do aluno dentro da turma (store global).
TrainingSchema.RosterStatuses = table.freeze({
	enrolled = true,
	approved = true,
	failed = true,
	dropped = true,
})

-- Status gravados na ficha do aluno: so resultados finais (a turma viva
-- fica no store, que e o registro operacional).
TrainingSchema.RecordStatuses = table.freeze({
	approved = true,
	failed = true,
	dropped = true,
})

-- Catalogo de eventos de dominio (EventService.Define no boot).
TrainingSchema.Events = table.freeze({
	CourseCreated = "Training.CourseCreated",
	CourseUpdated = "Training.CourseUpdated",
	CourseArchived = "Training.CourseArchived",
	ClassOpened = "Training.ClassOpened",
	ClassStarted = "Training.ClassStarted",
	ClassEnlisted = "Training.ClassEnlisted",
	ClassDropped = "Training.ClassDropped",
	ClassFinished = "Training.ClassFinished",
	ClassCancelled = "Training.ClassCancelled",
	Assessed = "Training.Assessed",
	Approved = "Training.Approved",
	Failed = "Training.Failed",
	Certified = "Training.Certified",
	CertifyFailed = "Training.CertifyFailed",
	RecordUnsynced = "Training.RecordUnsynced",
	Denied = "Training.Denied",
	Released = "Training.Released",
})

-- ===== Helpers puros =====

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isInteger(value: any): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

local function isUid(value: any): boolean
	return isInteger(value) and value >= 0
end

function TrainingSchema.IsFinite(value: any): boolean
	return isFiniteNumber(value)
end

function TrainingSchema.IsInteger(value: any): boolean
	return isInteger(value)
end

function TrainingSchema.IsUid(value: any): boolean
	return isUid(value)
end

-- Identificadores internos: ASCII, sem espacos, tamanho limitado.
function TrainingSchema.IsId(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or value == "" or #value > (maxLength or 64) then
		return false
	end
	return string.match(value, "^[%w%._%-]+$") ~= nil
end

-- Nota valida: numero finito na escala 0..10.
function TrainingSchema.IsScore(value: any): boolean
	return isFiniteNumber(value) and value >= TrainingSchema.Score.Min and value <= TrainingSchema.Score.Max
end

function TrainingSchema.Round1(value: number): number
	return math.floor(value * 10 + 0.5) / 10
end

-- Texto livre: aparado, nao vazio, truncado no limite. Devolve nil se invalido.
function TrainingSchema.CleanText(value: any, maxLength: number?): string?
	if type(value) ~= "string" then
		return nil
	end
	local text = string.gsub(value, "^%s+", "")
	text = string.gsub(text, "%s+$", "")
	if text == "" then
		return nil
	end
	local limit = maxLength or 200
	if #text > limit then
		text = string.sub(text, 1, limit)
	end
	return text
end

-- Copia profunda: o DataService entrega valores congelados e o servico
-- precisa de uma copia mutavel antes de alterar qualquer registro.
function TrainingSchema.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = TrainingSchema.Copy(child)
	end
	return copy
end

-- Media ponderada dos modulos. Devolve nil se algum modulo estiver sem nota.
-- `scores` = { [moduleId] = nota }.
function TrainingSchema.WeightedScore(modules: { any }, scores: { [string]: number }): number?
	local total = 0
	local weightSum = 0
	for _, module in ipairs(modules) do
		local score = scores[module.id]
		if not isFiniteNumber(score) then
			return nil
		end
		local weight = if isFiniteNumber(module.weight) and module.weight > 0 then module.weight else 1
		total += score * weight
		weightSum += weight
	end
	if weightSum == 0 then
		return nil
	end
	return TrainingSchema.Round1(total / weightSum)
end

-- Regra de aprovacao: media >= minimo e, em "all_modules", todo modulo >= minimo.
function TrainingSchema.IsApproved(course: any, modules: { any }, scores: { [string]: number }, finalScore: number): boolean
	if finalScore < course.minScore then
		return false
	end
	if course.passRule == "all_modules" then
		for _, module in ipairs(modules) do
			local score = scores[module.id]
			if not isFiniteNumber(score) or score < course.minScore then
				return false
			end
		end
	end
	return true
end

-- ===== Payload do aluno =====

function TrainingSchema.Defaults(): any
	return {
		schemaVersion = TrainingSchema.VERSION,
		enrollments = {},
		certificates = {},
		counters = {
			approved = 0,
			failed = 0,
			dropped = 0,
			certificates = 0,
			droppedRecords = 0,
		},
		lastSeq = 0,
		migratedFrom = nil,
	}
end

-- Preenche campos ausentes e devolve copia profunda mutavel. Nao descarta
-- registros invalidos de proposito: corrupcao aparece na validacao.
function TrainingSchema.Normalize(value: any): any
	local state = TrainingSchema.Defaults()
	if type(value) ~= "table" then
		return state
	end

	state.schemaVersion = TrainingSchema.VERSION

	if type(value.counters) == "table" then
		for name in pairs(state.counters) do
			local count = value.counters[name]
			if isFiniteNumber(count) and count >= 0 then
				state.counters[name] = count
			end
		end
	end

	for _, listName in ipairs(TrainingSchema.Lists) do
		if type(value[listName]) == "table" then
			state[listName] = TrainingSchema.Copy(value[listName])
		end
	end

	if isInteger(value.lastSeq) and value.lastSeq >= 0 then
		state.lastSeq = value.lastSeq
	end
	if isInteger(value.migratedFrom) then
		state.migratedFrom = value.migratedFrom
	end

	-- Invariante: lastSeq >= maior seq existente.
	for _, listName in ipairs(TrainingSchema.Lists) do
		for _, record in ipairs(state[listName]) do
			if type(record) == "table" and isInteger(record.seq) and record.seq > state.lastSeq then
				state.lastSeq = record.seq
			end
		end
	end

	return state
end

-- ===== Validacao =====

local function validBase(record: any): boolean
	return type(record) == "table"
		and isInteger(record.seq) and record.seq > 0
		and TrainingSchema.IsId(record.id, 96)
		and isFiniteNumber(record.at) and record.at >= 0
end

local function validOptionalText(value: any, maxLength: number): boolean
	return value == nil or (type(value) == "string" and #value <= maxLength)
end

local function validOptionalFinite(value: any): boolean
	return value == nil or (isFiniteNumber(value) and value >= 0)
end

local function validOptionalUid(value: any): boolean
	return value == nil or isUid(value)
end

local function validateEnrollment(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not TrainingSchema.IsId(record.classId, 96) then
		return false
	end
	if not TrainingSchema.IsId(record.courseId, 64) then
		return false
	end
	if type(record.courseName) ~= "string" or record.courseName == "" or #record.courseName > 80 then
		return false
	end
	if not TrainingSchema.RecordStatuses[record.status] then
		return false
	end
	if record.completedAt ~= nil and not isFiniteNumber(record.completedAt) then
		return false
	end
	if record.finalScore ~= nil and not TrainingSchema.IsScore(record.finalScore) then
		return false
	end
	if record.certificateId ~= nil and not TrainingSchema.IsId(record.certificateId, 64) then
		return false
	end
	if record.opId ~= nil and not TrainingSchema.IsId(record.opId, 64) then
		return false
	end
	return true
end

local function validateCertificate(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not TrainingSchema.IsId(record.certificateId, 64) then
		return false
	end
	if not TrainingSchema.IsId(record.courseId, 64) then
		return false
	end
	if record.classId ~= nil and not TrainingSchema.IsId(record.classId, 96) then
		return false
	end
	if record.expiresAt ~= nil and not isFiniteNumber(record.expiresAt) then
		return false
	end
	return validOptionalUid(record.byUid)
end

local RECORD_VALIDATORS: { [string]: (any) -> boolean } = {
	enrollments = validateEnrollment,
	certificates = validateCertificate,
}

local function countKeys(value: any): number
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count
end

function TrainingSchema.Validate(value: any): (boolean, string?)
	if type(value) ~= "table" then
		return false, "training"
	end
	if value.schemaVersion ~= TrainingSchema.VERSION then
		return false, "schemaVersion"
	end
	if type(value.counters) ~= "table" then
		return false, "counters"
	end
	for name, count in pairs(value.counters) do
		if type(name) ~= "string" or not isFiniteNumber(count) or count < 0 then
			return false, "counters"
		end
	end
	for _, listName in ipairs(TrainingSchema.Lists) do
		local list = value[listName]
		if type(list) ~= "table" then
			return false, listName
		end
		if countKeys(list) ~= #list then
			return false, listName
		end
		local validator = RECORD_VALIDATORS[listName]
		for index = 1, #list do
			if not validator(list[index]) then
				return false, listName .. "[" .. tostring(index) .. "]"
			end
		end
	end
	if not isInteger(value.lastSeq) or value.lastSeq < 0 then
		return false, "lastSeq"
	end
	return true, nil
end

-- ===== Validacao do catalogo (store global) =====

function TrainingSchema.ValidateCourse(course: any): (boolean, string?)
	if type(course) ~= "table" then
		return false, "course"
	end
	if not TrainingSchema.IsId(course.id, 64) then
		return false, "id"
	end
	if type(course.name) ~= "string" or course.name == "" or #course.name > 80 then
		return false, "name"
	end
	if not validOptionalText(course.description, 512) then
		return false, "description"
	end
	if not isInteger(course.level) or course.level < 1 or course.level > 20 then
		return false, "level"
	end
	if not TrainingSchema.IsScore(course.minScore) then
		return false, "minScore"
	end
	if not TrainingSchema.PassRules[course.passRule] then
		return false, "passRule"
	end
	if not isInteger(course.durationMin) or course.durationMin < 15 or course.durationMin > 480 then
		return false, "durationMin"
	end
	if not isInteger(course.seats) or course.seats < 1 or course.seats > TrainingSchema.Limits.seats then
		return false, "seats"
	end

	if type(course.prerequisites) ~= "table" or countKeys(course.prerequisites) ~= #course.prerequisites then
		return false, "prerequisites"
	end
	if #course.prerequisites > TrainingSchema.Limits.prerequisites then
		return false, "prerequisites"
	end
	local seenPrerequisites: { [string]: boolean } = {}
	for _, prerequisite in ipairs(course.prerequisites) do
		if not TrainingSchema.IsId(prerequisite, 64) or seenPrerequisites[prerequisite] then
			return false, "prerequisites"
		end
		seenPrerequisites[prerequisite] = true
	end

	if type(course.modules) ~= "table" or #course.modules < 1 or #course.modules > TrainingSchema.Limits.modules then
		return false, "modules"
	end
	if countKeys(course.modules) ~= #course.modules then
		return false, "modules"
	end
	local seenModules: { [string]: boolean } = {}
	for index, module in ipairs(course.modules) do
		if type(module) ~= "table" then
			return false, "modules[" .. tostring(index) .. "]"
		end
		if not TrainingSchema.IsId(module.id, 32) or seenModules[module.id] then
			return false, "modules[" .. tostring(index) .. "].id"
		end
		seenModules[module.id] = true
		if type(module.name) ~= "string" or module.name == "" or #module.name > 60 then
			return false, "modules[" .. tostring(index) .. "].name"
		end
		if not isFiniteNumber(module.weight) or module.weight <= 0 or module.weight > 10 then
			return false, "modules[" .. tostring(index) .. "].weight"
		end
		if type(module.criteria) ~= "table" or countKeys(module.criteria) ~= #module.criteria then
			return false, "modules[" .. tostring(index) .. "].criteria"
		end
		if #module.criteria > TrainingSchema.Limits.criteria then
			return false, "modules[" .. tostring(index) .. "].criteria"
		end
		local seenCriteria: { [string]: boolean } = {}
		for _, criterion in ipairs(module.criteria) do
			if not TrainingSchema.IsId(criterion, 32) or seenCriteria[criterion] then
				return false, "modules[" .. tostring(index) .. "].criteria"
			end
			seenCriteria[criterion] = true
		end
	end

	if course.instructors ~= nil then
		if type(course.instructors) ~= "table" then
			return false, "instructors"
		end
		local count = 0
		for key, value in pairs(course.instructors) do
			count += 1
			if type(key) ~= "string" or string.match(key, "^%d+$") == nil or value ~= true then
				return false, "instructors"
			end
		end
		if count > TrainingSchema.Limits.instructors then
			return false, "instructors"
		end
	end

	if type(course.active) ~= "boolean" then
		return false, "active"
	end
	if not validOptionalUid(course.createdByUid) or not validOptionalFinite(course.createdAt) or not validOptionalFinite(course.updatedAt) then
		return false, "metadata"
	end
	if course.version ~= nil and (not isInteger(course.version) or course.version < 1) then
		return false, "version"
	end
	return true, nil
end

local function validateAssessment(assessment: any): boolean
	if type(assessment) ~= "table" then
		return false
	end
	if not TrainingSchema.IsScore(assessment.score) then
		return false
	end
	if assessment.criteria ~= nil then
		if type(assessment.criteria) ~= "table" then
			return false
		end
		local count = 0
		for key, value in pairs(assessment.criteria) do
			count += 1
			if count > TrainingSchema.Limits.criteria then
				return false
			end
			if not TrainingSchema.IsId(key, 32) or not TrainingSchema.IsScore(value) then
				return false
			end
		end
	end
	if not validOptionalText(assessment.note, 200) then
		return false
	end
	if not isFiniteNumber(assessment.at) or assessment.at < 0 then
		return false
	end
	return isUid(assessment.byUid)
end

local function validateRosterEntry(key: any, entry: any): boolean
	if type(key) ~= "string" or string.match(key, "^%d+$") == nil then
		return false
	end
	if type(entry) ~= "table" then
		return false
	end
	if not isUid(entry.userId) or tostring(entry.userId) ~= key then
		return false
	end
	if type(entry.name) ~= "string" or entry.name == "" or #entry.name > 80 then
		return false
	end
	if not isFiniteNumber(entry.at) or entry.at < 0 then
		return false
	end
	if not TrainingSchema.RosterStatuses[entry.status] then
		return false
	end
	if type(entry.assessments) ~= "table" then
		return false
	end
	for moduleId, assessment in pairs(entry.assessments) do
		if not TrainingSchema.IsId(moduleId, 32) or not validateAssessment(assessment) then
			return false
		end
	end
	if entry.finalScore ~= nil and not TrainingSchema.IsScore(entry.finalScore) then
		return false
	end
	if entry.result ~= nil and not TrainingSchema.RecordStatuses[entry.result] then
		return false
	end
	if entry.result ~= nil and (entry.finalScore == nil or entry.finalizedAt == nil) then
		return false
	end
	if not validOptionalFinite(entry.finalizedAt) or not validOptionalFinite(entry.certifiedAt) or not validOptionalFinite(entry.droppedAt) then
		return false
	end
	if not validOptionalUid(entry.finalizedByUid) or not validOptionalUid(entry.droppedByUid) then
		return false
	end
	if not validOptionalText(entry.dropReason, 200) then
		return false
	end
	return entry.certificateId == nil or TrainingSchema.IsId(entry.certificateId, 64)
end

function TrainingSchema.ValidateClass(class: any): (boolean, string?)
	if type(class) ~= "table" then
		return false, "class"
	end
	if not TrainingSchema.IsId(class.id, 96) then
		return false, "id"
	end
	if not TrainingSchema.IsId(class.courseId, 64) then
		return false, "courseId"
	end
	if type(class.courseName) ~= "string" or class.courseName == "" or #class.courseName > 80 then
		return false, "courseName"
	end
	if not isUid(class.instructorUserId) then
		return false, "instructorUserId"
	end
	if not validOptionalText(class.instructorName, 80) then
		return false, "instructorName"
	end
	if type(class.location) ~= "string" or class.location == "" or #class.location > 64 then
		return false, "location"
	end
	if not isInteger(class.seats) or class.seats < 1 or class.seats > TrainingSchema.Limits.seats then
		return false, "seats"
	end
	if not TrainingSchema.ClassStatuses[class.status] then
		return false, "status"
	end
	if not isFiniteNumber(class.startsAt) or class.startsAt < 0 then
		return false, "startsAt"
	end
	if not validOptionalFinite(class.endsAt) or not validOptionalFinite(class.finishedAt) or not validOptionalFinite(class.cancelledAt) then
		return false, "timestamps"
	end
	if not validOptionalText(class.cancelReason, 200) then
		return false, "cancelReason"
	end
	if class.opsTrainingId ~= nil and not TrainingSchema.IsId(class.opsTrainingId, 96) then
		return false, "opsTrainingId"
	end
	if type(class.enrolled) ~= "table" then
		return false, "enrolled"
	end
	for key, entry in pairs(class.enrolled) do
		if not validateRosterEntry(key, entry) then
			return false, "enrolled"
		end
	end
	if not isUid(class.createdByUid) or not isFiniteNumber(class.createdAt) then
		return false, "metadata"
	end
	if class.opId ~= nil and not TrainingSchema.IsId(class.opId, 64) then
		return false, "opId"
	end
	return true, nil
end

-- ===== Migracao =====

-- v0: fixture legado cru, ex.: { cursos = { { curso = "curso.tiro", nome = "Tiro", nota = 8.5, aprovado = true, at = 100 } } }
-- v1: payload atual (enrollments/certificates tipados com seq/id).
function TrainingSchema.Migrate(old: any, fromVersion: number): any
	if not isInteger(fromVersion) or fromVersion < 0 then
		return TrainingSchema.Defaults()
	end
	if fromVersion >= TrainingSchema.VERSION then
		return TrainingSchema.Normalize(old)
	end

	local state = TrainingSchema.Defaults()
	if fromVersion == 0 and type(old) == "table" then
		local courses = old.cursos or old.courses or old.formacoes
		if type(courses) == "table" then
			local seq = 0
			for _, entry in ipairs(courses) do
				if type(entry) == "table" then
					local courseId = entry.curso or entry.courseId
					if type(courseId) == "string" and TrainingSchema.IsId(courseId, 64) then
						seq += 1
						local approved = entry.aprovado == true or entry.status == "approved"
						local at = if isFiniteNumber(entry.at) then entry.at else 0
						table.insert(state.enrollments, {
							seq = seq,
							id = "migration-" .. tostring(seq),
							classId = "legacy-" .. tostring(seq),
							courseId = courseId,
							courseName = TrainingSchema.CleanText(entry.nome or entry.name, 80) or courseId,
							status = if approved then "approved" else "failed",
							at = at,
							completedAt = at,
							finalScore = if TrainingSchema.IsScore(entry.nota) then TrainingSchema.Round1(entry.nota) else nil,
						})
						if approved then
							state.counters.approved += 1
						else
							state.counters.failed += 1
						end
					end
				end
			end
			state.lastSeq = seq
		end
	end
	state.migratedFrom = 0
	return state
end

-- ===== Registro no DataService =====

function TrainingSchema.NamespaceSpec(): any
	return {
		version = TrainingSchema.VERSION,
		default = TrainingSchema.Defaults(),
		migrate = TrainingSchema.Migrate,
		validate = TrainingSchema.Validate,
	}
end

return TrainingSchema
