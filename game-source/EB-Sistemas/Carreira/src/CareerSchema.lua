--!strict
--[[
	CareerSchema - contrato de dados da carreira militar (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/08 - Carreira Militar.md.
	Staging: game-source/EB-Sistemas/Carreira (nada foi instalado no jogo).

	Um unico namespace de perfil ("career") com versao propria, validacao e
	migracao, mais o store global opcional de retencao ("EBCareerArchive_v1").
	O DataService continua sendo o unico escritor do dado persistido:

	  DataService.RegisterNamespace(CareerSchema.Namespaces.Career,
	      CareerSchema.NamespaceSpec())

	Nenhum servico do Roblox e tocado aqui: modulo puro, testavel em Lune.
]]

local CareerSchema = {}

-- Versao atual do payload da carreira. Toda mudanca de forma exige Migrate.
CareerSchema.VERSION = 2

CareerSchema.Namespaces = table.freeze({
	Career = "career",
	Archive = "EBCareerArchive_v1",
})

-- Escada de patente (mesma numeracao do Policy.PatenteLevels do EB Core:
-- [C] = 1 ... [Cmdt] = 20). O ladder canonico continua sendo o Policy; o
-- CareerService aceita `rankOrder` injetado e esta copia e o fallback
-- standalone (testes e execucao sem EB Core).
CareerSchema.RankOrder = table.freeze({
	"[C]",
	"[Rcr]",
	"[Sd]",
	"[Cb]",
	"[3° Sgt]",
	"[2° Sgt]",
	"[1° Sgt]",
	"[ST]",
	"[Asp]",
	"[2° Ten]",
	"[1° Ten]",
	"[Cap]",
	"[Maj]",
	"[Ten-Cel]",
	"[Cel]",
	"[Gen-Brig]",
	"[Gen-Div]",
	"[Gen-Ex]",
	"[SCmdt]",
	"[Cmdt]",
})

-- Limites por lista (retencao). O excedente vai para o archive quando
-- configurado; os contadores preservam os totais historicos.
CareerSchema.Limits = table.freeze({
	history = 150,
	transfers = 100,
	courses = 100,
	certificates = 100,
	decorations = 100,
	warnings = 50,
	activity = 300,
})

CareerSchema.Lists = table.freeze({
	"history",
	"transfers",
	"courses",
	"certificates",
	"warnings",
	"decorations",
	"activity",
})

CareerSchema.HistoryKinds = table.freeze({
	initial = true,
	promotion = true,
	demotion = true,
	correction = true,
	migration = true,
})

CareerSchema.CourseStatuses = table.freeze({
	enrolled = true,
	completed = true,
	failed = true,
	dropped = true,
})

CareerSchema.Severities = table.freeze({
	advertencia = true,
	repreensao = true,
	suspensao = true,
})

-- Catalogo de eventos de dominio (EventService.Define no boot do jogo).
CareerSchema.Events = table.freeze({
	Changed = "Career.Changed",
	Promoted = "Career.Promoted",
	Transferred = "Career.Transferred",
	CourseEnrolled = "Career.CourseEnrolled",
	CourseCompleted = "Career.CourseCompleted",
	CertificateIssued = "Career.CertificateIssued",
	DecorationGranted = "Career.DecorationGranted",
	WarningIssued = "Career.WarningIssued",
	WarningAcknowledged = "Career.WarningAcknowledged",
	ActivityLogged = "Career.ActivityLogged",
	Denied = "Career.Denied",
	Released = "Career.Released",
	ArchiveFailed = "Career.ArchiveFailed",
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

function CareerSchema.IsFinite(value: any): boolean
	return isFiniteNumber(value)
end

function CareerSchema.IsUid(value: any): boolean
	return isUid(value)
end

-- Identificadores internos: ASCII, sem espacos, tamanho limitado.
function CareerSchema.IsId(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or value == "" or #value > (maxLength or 64) then
		return false
	end
	return string.match(value, "^[%w%._%-]+$") ~= nil
end

-- Texto livre: aparado, nao vazio, truncado no limite. Devolve nil se invalido.
function CareerSchema.CleanText(value: any, maxLength: number?): string?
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

-- Copia profunda: o DataService entrega valores congelados e o CareerService
-- precisa de uma copia mutavel antes de alterar qualquer registro.
function CareerSchema.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = CareerSchema.Copy(child)
	end
	return copy
end

-- ===== Escada de patente =====

function CareerSchema.RankIndex(rank: any, order: { string }?): number?
	local list = order or CareerSchema.RankOrder
	if type(rank) ~= "string" then
		return nil
	end
	for index, name in ipairs(list) do
		if name == rank then
			return index
		end
	end
	return nil
end

-- "same" | "promotion" | "demotion" | "correction" (rank desconhecido).
function CareerSchema.ClassifyRank(fromRank: any, toRank: any, order: { string }?): string
	local fromIndex = CareerSchema.RankIndex(fromRank, order)
	local toIndex = CareerSchema.RankIndex(toRank, order)
	if fromIndex == nil or toIndex == nil then
		return "correction"
	end
	if fromIndex == toIndex then
		return "same"
	end
	if toIndex > fromIndex then
		return "promotion"
	end
	return "demotion"
end

-- ===== Payload padrao =====

function CareerSchema.Defaults(): any
	return {
		schemaVersion = CareerSchema.VERSION,
		rank = { current = nil, since = nil, changedByUid = nil },
		unit = { current = nil, since = nil, changedByUid = nil },
		counters = {
			promotions = 0,
			demotions = 0,
			transfers = 0,
			coursesCompleted = 0,
			certificates = 0,
			decorations = 0,
			warnings = 0,
			activity = 0,
			dropped = 0,
		},
		history = {},
		transfers = {},
		courses = {},
		certificates = {},
		warnings = {},
		decorations = {},
		activity = {},
		lastSeq = 0,
		migratedFrom = nil,
	}
end

-- ===== Normalizacao =====

-- Preenche campos ausentes e devolve copia profunda mutavel. Nao descarta
-- registros invalidos de proposito: corrupcao deve aparecer na validacao,
-- nunca sumir em silencio.
function CareerSchema.Normalize(value: any): any
	local state = CareerSchema.Defaults()
	if type(value) ~= "table" then
		return state
	end

	state.schemaVersion = CareerSchema.VERSION

	if type(value.rank) == "table" then
		state.rank.current = if type(value.rank.current) == "string" then value.rank.current else nil
		state.rank.since = if isFiniteNumber(value.rank.since) then value.rank.since else nil
		state.rank.changedByUid = if isUid(value.rank.changedByUid) then value.rank.changedByUid else nil
	end

	if type(value.unit) == "table" then
		state.unit.current = if type(value.unit.current) == "string" then value.unit.current else nil
		state.unit.since = if isFiniteNumber(value.unit.since) then value.unit.since else nil
		state.unit.changedByUid = if isUid(value.unit.changedByUid) then value.unit.changedByUid else nil
	end

	if type(value.counters) == "table" then
		for name in pairs(state.counters) do
			local count = value.counters[name]
			if isFiniteNumber(count) and count >= 0 then
				state.counters[name] = count
			end
		end
	end

	for _, listName in ipairs(CareerSchema.Lists) do
		if type(value[listName]) == "table" then
			state[listName] = CareerSchema.Copy(value[listName])
		end
	end

	if isInteger(value.lastSeq) and value.lastSeq >= 0 then
		state.lastSeq = value.lastSeq
	end
	if isInteger(value.migratedFrom) then
		state.migratedFrom = value.migratedFrom
	end

	-- Invariante: lastSeq >= maior seq existente.
	for _, listName in ipairs(CareerSchema.Lists) do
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
		and CareerSchema.IsId(record.id, 96)
		and isFiniteNumber(record.at) and record.at >= 0
end

local function validOptionalText(value: any, maxLength: number): boolean
	return value == nil or (type(value) == "string" and #value <= maxLength)
end

local function validOpId(record: any): boolean
	return record.opId == nil or CareerSchema.IsId(record.opId, 64)
end

local function validateHistory(record: any): boolean
	if not validBase(record) or not CareerSchema.HistoryKinds[record.kind] then
		return false
	end
	if type(record.toRank) ~= "string" or record.toRank == "" or #record.toRank > 24 then
		return false
	end
	if record.fromRank ~= nil and (type(record.fromRank) ~= "string" or #record.fromRank > 24) then
		return false
	end
	if record.actorUid ~= nil and not isUid(record.actorUid) then
		return false
	end
	return validOptionalText(record.reason, 300) and validOptionalText(record.source, 32) and validOpId(record)
end

local function validateTransfer(record: any): boolean
	if not validBase(record) then
		return false
	end
	if type(record.toUnit) ~= "string" or record.toUnit == "" or #record.toUnit > 80 then
		return false
	end
	if record.fromUnit ~= nil and (type(record.fromUnit) ~= "string" or #record.fromUnit > 80) then
		return false
	end
	if record.actorUid ~= nil and not isUid(record.actorUid) then
		return false
	end
	return validOptionalText(record.reason, 300) and validOpId(record)
end

local function validateCourse(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CareerSchema.IsId(record.courseId, 64) then
		return false
	end
	if type(record.name) ~= "string" or record.name == "" or #record.name > 80 then
		return false
	end
	if not CareerSchema.CourseStatuses[record.status] then
		return false
	end
	if record.completedAt ~= nil and not isFiniteNumber(record.completedAt) then
		return false
	end
	if record.score ~= nil and not isFiniteNumber(record.score) then
		return false
	end
	if record.actorUid ~= nil and not isUid(record.actorUid) then
		return false
	end
	if record.completedByUid ~= nil and not isUid(record.completedByUid) then
		return false
	end
	return validOptionalText(record.note, 200) and validOpId(record)
end

local function validateCertificate(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CareerSchema.IsId(record.certificateId, 64) then
		return false
	end
	if record.courseId ~= nil and not CareerSchema.IsId(record.courseId, 64) then
		return false
	end
	if record.issuedByUid ~= nil and not isUid(record.issuedByUid) then
		return false
	end
	if record.expiresAt ~= nil and not isFiniteNumber(record.expiresAt) then
		return false
	end
	return validOptionalText(record.note, 200) and validOpId(record)
end

local function validateDecoration(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CareerSchema.IsId(record.decorationId, 64) then
		return false
	end
	if type(record.name) ~= "string" or record.name == "" or #record.name > 80 then
		return false
	end
	if record.grantedByUid ~= nil and not isUid(record.grantedByUid) then
		return false
	end
	return validOptionalText(record.citation, 300) and validOpId(record)
end

local function validateWarning(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CareerSchema.Severities[record.severity] then
		return false
	end
	if type(record.reason) ~= "string" or record.reason == "" or #record.reason > 300 then
		return false
	end
	if record.actorUid ~= nil and not isUid(record.actorUid) then
		return false
	end
	if record.expiresAt ~= nil and not isFiniteNumber(record.expiresAt) then
		return false
	end
	if record.acknowledgedAt ~= nil and not isFiniteNumber(record.acknowledgedAt) then
		return false
	end
	if record.acknowledgedBy ~= nil and not isUid(record.acknowledgedBy) then
		return false
	end
	return validOpId(record)
end

local function validateActivity(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CareerSchema.IsId(record.type, 64) then
		return false
	end
	if record.actorUid ~= nil and not isUid(record.actorUid) then
		return false
	end
	if record.detail ~= nil then
		if type(record.detail) ~= "table" then
			return false
		end
		local count = 0
		for key, value in pairs(record.detail) do
			count += 1
			if count > 8 or not CareerSchema.IsId(key, 32) then
				return false
			end
			local valueType = type(value)
			if valueType == "string" then
				if #value > 128 then
					return false
				end
			elseif valueType == "number" then
				if not isFiniteNumber(value) then
					return false
				end
			elseif valueType ~= "boolean" then
				return false
			end
		end
	end
	return validOpId(record)
end

local RECORD_VALIDATORS: { [string]: (any) -> boolean } = {
	history = validateHistory,
	transfers = validateTransfer,
	courses = validateCourse,
	certificates = validateCertificate,
	decorations = validateDecoration,
	warnings = validateWarning,
	activity = validateActivity,
}

local function countKeys(value: any): number
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count
end

function CareerSchema.Validate(value: any): (boolean, string?)
	if type(value) ~= "table" then
		return false, "career"
	end
	if value.schemaVersion ~= CareerSchema.VERSION then
		return false, "schemaVersion"
	end

	local rank = value.rank
	if type(rank) ~= "table" then
		return false, "rank"
	end
	if rank.current ~= nil and (type(rank.current) ~= "string" or #rank.current > 24) then
		return false, "rank.current"
	end
	if rank.since ~= nil and not isFiniteNumber(rank.since) then
		return false, "rank.since"
	end
	if rank.changedByUid ~= nil and not isUid(rank.changedByUid) then
		return false, "rank.changedByUid"
	end

	local unit = value.unit
	if type(unit) ~= "table" then
		return false, "unit"
	end
	if unit.current ~= nil and (type(unit.current) ~= "string" or #unit.current > 80) then
		return false, "unit.current"
	end
	if unit.since ~= nil and not isFiniteNumber(unit.since) then
		return false, "unit.since"
	end
	if unit.changedByUid ~= nil and not isUid(unit.changedByUid) then
		return false, "unit.changedByUid"
	end

	if type(value.counters) ~= "table" then
		return false, "counters"
	end
	for name, count in pairs(value.counters) do
		if type(name) ~= "string" or not isFiniteNumber(count) or count < 0 then
			return false, "counters"
		end
	end

	for _, listName in ipairs(CareerSchema.Lists) do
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

-- ===== Migracao =====

-- v0: fixture legado cru (ex.: { patente = "[Sd]", divisao = "[PE]" })
-- v1: { rank = "[Sd]", promotions = { { rank, at, by } }, warnings = { { reason, at, by } } }
-- v2: payload atual (rank/unit tabelas, listas tipadas com seq/id).
function CareerSchema.Migrate(old: any, fromVersion: number): any
	if not isInteger(fromVersion) or fromVersion < 0 then
		return CareerSchema.Defaults()
	end
	if fromVersion >= CareerSchema.VERSION then
		return CareerSchema.Normalize(old)
	end

	if fromVersion == 0 then
		local state = CareerSchema.Defaults()
		if type(old) == "table" then
			local rank = old.patente or old.rank or old.Patente
			if type(rank) == "string" and rank ~= "" then
				state.rank.current = rank
				state.rank.since = 0
			end
			local unit = old.divisao or old.division or old.unit or old.Divisao
			if type(unit) == "string" and unit ~= "" and unit ~= "N/A" then
				state.unit.current = unit
				state.unit.since = 0
			end
		end
		state.migratedFrom = 0
		return state
	end

	if fromVersion == 1 then
		local state = CareerSchema.Defaults()
		if type(old) ~= "table" then
			state.migratedFrom = 1
			return state
		end
		local seq = 0
		if type(old.rank) == "string" and old.rank ~= "" then
			state.rank.current = old.rank
		end
		local promotions = if type(old.promotions) == "table" then old.promotions else {}
		for _, entry in ipairs(promotions) do
			if type(entry) == "table" and type(entry.rank) == "string" and entry.rank ~= "" then
				seq += 1
				local at = if isFiniteNumber(entry.at) then entry.at else 0
				table.insert(state.history, {
					seq = seq,
					id = "migration-" .. tostring(seq),
					at = at,
					kind = "promotion",
					toRank = entry.rank,
					actorUid = if isUid(entry.by) then entry.by else nil,
					reason = "migracao v1",
					source = "v1",
				})
				state.rank.current = entry.rank
				state.rank.since = at
			end
		end
		local warnings = if type(old.warnings) == "table" then old.warnings else {}
		for _, entry in ipairs(warnings) do
			if type(entry) == "table" then
				seq += 1
				table.insert(state.warnings, {
					seq = seq,
					id = "migration-" .. tostring(seq),
					at = if isFiniteNumber(entry.at) then entry.at else 0,
					severity = "advertencia",
					reason = CareerSchema.CleanText(entry.reason, 300) or "migrada",
					actorUid = if isUid(entry.by) then entry.by else nil,
				})
			end
		end
		state.lastSeq = seq
		state.migratedFrom = 1
		return state
	end

	return CareerSchema.Defaults()
end

-- ===== Registro no DataService =====

function CareerSchema.NamespaceSpec(): any
	return {
		version = CareerSchema.VERSION,
		default = CareerSchema.Defaults(),
		migrate = CareerSchema.Migrate,
		validate = CareerSchema.Validate,
	}
end

return CareerSchema
