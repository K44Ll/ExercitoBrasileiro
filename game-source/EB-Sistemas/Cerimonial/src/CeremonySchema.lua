--!strict
--[[
	CeremonySchema - contrato de dados de Cerimonias e Formaturas (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Dois dados persistidos, todos escritos via DataService:

	  - namespace de perfil "ceremony": historico do militar (condecoracoes
	    recebidas e participacoes em cerimonias);
	  - store global "EBCeremony_v1" (dono CeremonyService): cerimonias,
	    arquivo historico e metadados de sequencia.

	  DataService.RegisterNamespace(CeremonySchema.Namespaces.Ceremony,
	      CeremonySchema.NamespaceSpec())

	Modulo puro: nenhum servico do Roblox e tocado aqui; testavel em Lune.
]]

local CeremonySchema = {}

-- Versao do payload do jogador. Toda mudanca de forma exige Migrate.
CeremonySchema.VERSION = 1

CeremonySchema.Namespaces = table.freeze({
	Ceremony = "ceremony",
	Store = "EBCeremony_v1",
})

CeremonySchema.StoreKeys = table.freeze({
	Ceremonies = "ceremonies",
	History = "history",
	Meta = "meta",
})

CeremonySchema.Lists = table.freeze({ "honors", "participations" })

-- Tipos de cerimonia. "formatura" e "entrega-medalha" sao os fluxos previstos
-- no design; os demais sao atos institucionais do mesmo registro.
CeremonySchema.Kinds = table.freeze({
	formatura = true,
	cerimonia = true,
	["entrega-medalha"] = true,
	posse = true,
	outro = true,
})

CeremonySchema.Statuses = table.freeze({
	scheduled = true,
	open = true,
	finished = true,
	cancelled = true,
})

-- Status que valem no arquivo historico.
CeremonySchema.HistoryStatuses = table.freeze({
	finished = true,
	cancelled = true,
})

CeremonySchema.Audiences = table.freeze({
	todos = true,
	tropa = true,
	oficiais = true,
	comando = true,
})

-- Nivel minimo do Policy para enxergar/participar de uma cerimonia.
CeremonySchema.AudienceLevels = table.freeze({
	todos = 1,
	tropa = 2,
	oficiais = 9,
	comando = 16,
})

CeremonySchema.ParticipantRoles = table.freeze({
	militar = true,
	formando = true,
	condecorado = true,
})

-- Limites: perfil do militar e colecoes do store.
CeremonySchema.Limits = table.freeze({
	honors = 100,
	participations = 100,
	ceremonies = 200,
	scheduled = 50,
	participants = 120,
	honorsPerCeremony = 60,
	graduates = 200,
	history = 500,
})

-- Catalogo de eventos de dominio (EventService.Define no boot).
CeremonySchema.Events = table.freeze({
	Scheduled = "Ceremony.Scheduled",
	Opened = "Ceremony.Opened",
	Enlisted = "Ceremony.Enlisted",
	Left = "Ceremony.Left",
	HonorDelivered = "Ceremony.HonorDelivered",
	HonorUnsynced = "Ceremony.HonorUnsynced",
	CareerRejected = "Ceremony.CareerRejected",
	Finished = "Ceremony.Finished",
	Cancelled = "Ceremony.Cancelled",
	ParticipationFailed = "Ceremony.ParticipationFailed",
	Denied = "Ceremony.Denied",
	Released = "Ceremony.Released",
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

function CeremonySchema.IsFinite(value: any): boolean
	return isFiniteNumber(value)
end

function CeremonySchema.IsInteger(value: any): boolean
	return isInteger(value)
end

function CeremonySchema.IsUid(value: any): boolean
	return isUid(value)
end

-- Identificadores internos: ASCII, sem espacos, tamanho limitado.
function CeremonySchema.IsId(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or value == "" or #value > (maxLength or 64) then
		return false
	end
	return string.match(value, "^[%w%._%-]+$") ~= nil
end

function CeremonySchema.IsEnum(enum: any, value: any): boolean
	return type(enum) == "table" and type(value) == "string" and enum[value] == true
end

-- Texto livre: aparado, nao vazio, truncado no limite. Devolve nil se invalido.
function CeremonySchema.CleanText(value: any, maxLength: number?): string?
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

-- Copia profunda: o DataService entrega valores congelados.
function CeremonySchema.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = CeremonySchema.Copy(child)
	end
	return copy
end

function CeremonySchema.CountKeys(value: any): number
	local count = 0
	if type(value) == "table" then
		for _ in pairs(value) do
			count += 1
		end
	end
	return count
end

-- Chave de mapa por UserId: string numerica que casa com o userId do valor.
function CeremonySchema.IsUserKey(key: any, userId: any): boolean
	return type(key) == "string"
		and string.match(key, "^%d+$") ~= nil
		and isUid(userId)
		and tostring(userId) == key
end

function CeremonySchema.CanViewAudience(audience: any, level: any): boolean
	local required = CeremonySchema.AudienceLevels[audience]
	if required == nil then
		return false
	end
	return isFiniteNumber(level) and level >= required
end

-- ===== Payload do militar =====

function CeremonySchema.Defaults(): any
	return {
		schemaVersion = CeremonySchema.VERSION,
		honors = {},
		participations = {},
		counters = {
			honors = 0,
			ceremonies = 0,
			droppedRecords = 0,
		},
		lastSeq = 0,
		migratedFrom = nil,
	}
end

-- Preenche campos ausentes e devolve copia profunda mutavel. Nao descarta
-- registros invalidos de proposito: corrupcao aparece na validacao.
function CeremonySchema.Normalize(value: any): any
	local state = CeremonySchema.Defaults()
	if type(value) ~= "table" then
		return state
	end

	state.schemaVersion = CeremonySchema.VERSION

	if type(value.counters) == "table" then
		for name in pairs(state.counters) do
			local count = value.counters[name]
			if isFiniteNumber(count) and count >= 0 then
				state.counters[name] = count
			end
		end
	end

	for _, listName in ipairs(CeremonySchema.Lists) do
		if type(value[listName]) == "table" then
			state[listName] = CeremonySchema.Copy(value[listName])
		end
	end

	if isInteger(value.lastSeq) and value.lastSeq >= 0 then
		state.lastSeq = value.lastSeq
	end
	if isInteger(value.migratedFrom) then
		state.migratedFrom = value.migratedFrom
	end

	-- Invariante: lastSeq >= maior seq existente.
	for _, listName in ipairs(CeremonySchema.Lists) do
		for _, record in ipairs(state[listName]) do
			if type(record) == "table" and isInteger(record.seq) and record.seq > state.lastSeq then
				state.lastSeq = record.seq
			end
		end
	end

	return state
end

-- ===== Validacao do perfil =====

local function validBase(record: any): boolean
	return type(record) == "table"
		and isInteger(record.seq) and record.seq > 0
		and CeremonySchema.IsId(record.id, 128)
		and isFiniteNumber(record.at) and record.at >= 0
end

local function validOptionalText(value: any, maxLength: number): boolean
	return value == nil or (type(value) == "string" and #value <= maxLength)
end

local function validOptionalUid(value: any): boolean
	return value == nil or isUid(value)
end

local function validateHonor(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CeremonySchema.IsId(record.ceremonyId, 96) then
		return false
	end
	if not CeremonySchema.IsId(record.medalId, 64) then
		return false
	end
	if type(record.name) ~= "string" or record.name == "" or #record.name > 80 then
		return false
	end
	if not validOptionalText(record.citation, 256) then
		return false
	end
	if not isUid(record.byUid) then
		return false
	end
	if type(record.official) ~= "boolean" then
		return false
	end
	return record.careerRecordId == nil or CeremonySchema.IsId(record.careerRecordId, 128)
end

local function validateParticipation(record: any): boolean
	if not validBase(record) then
		return false
	end
	if not CeremonySchema.IsId(record.ceremonyId, 96) then
		return false
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Kinds, record.kind) then
		return false
	end
	if not CeremonySchema.IsEnum(CeremonySchema.ParticipantRoles, record.role) then
		return false
	end
	return true
end

local RECORD_VALIDATORS: { [string]: (any) -> boolean } = {
	honors = validateHonor,
	participations = validateParticipation,
}

function CeremonySchema.Validate(value: any): (boolean, string?)
	if type(value) ~= "table" then
		return false, "ceremony"
	end
	if value.schemaVersion ~= CeremonySchema.VERSION then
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
	for _, listName in ipairs(CeremonySchema.Lists) do
		local list = value[listName]
		if type(list) ~= "table" then
			return false, listName
		end
		if CeremonySchema.CountKeys(list) ~= #list then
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

-- ===== Validacao do store global =====

local function validateParticipant(key: any, entry: any): boolean
	if type(entry) ~= "table" then
		return false
	end
	if not CeremonySchema.IsUserKey(key, entry.userId) then
		return false
	end
	if type(entry.name) ~= "string" or entry.name == "" or #entry.name > 80 then
		return false
	end
	if not isFiniteNumber(entry.at) or entry.at < 0 then
		return false
	end
	return CeremonySchema.IsEnum(CeremonySchema.ParticipantRoles, entry.role)
end

local function validateGraduate(entry: any): boolean
	if type(entry) ~= "table" then
		return false
	end
	if not isUid(entry.userId) then
		return false
	end
	if type(entry.name) ~= "string" or entry.name == "" or #entry.name > 80 then
		return false
	end
	if entry.courseId ~= nil and not CeremonySchema.IsId(entry.courseId, 64) then
		return false
	end
	return entry.classId == nil or CeremonySchema.IsId(entry.classId, 96)
end

local function validateCeremonyHonor(entry: any): boolean
	if type(entry) ~= "table" then
		return false
	end
	if not CeremonySchema.IsId(entry.id, 128) then
		return false
	end
	if not isUid(entry.userId) then
		return false
	end
	if type(entry.name) ~= "string" or entry.name == "" or #entry.name > 80 then
		return false
	end
	if not CeremonySchema.IsId(entry.medalId, 64) then
		return false
	end
	if type(entry.medalName) ~= "string" or entry.medalName == "" or #entry.medalName > 80 then
		return false
	end
	if not validOptionalText(entry.citation, 256) then
		return false
	end
	if not isFiniteNumber(entry.at) or entry.at < 0 then
		return false
	end
	if not isUid(entry.byUid) then
		return false
	end
	if type(entry.official) ~= "boolean" then
		return false
	end
	return entry.careerRecordId == nil or CeremonySchema.IsId(entry.careerRecordId, 128)
end

function CeremonySchema.ValidateCeremony(ceremony: any): (boolean, string?)
	if type(ceremony) ~= "table" then
		return false, "ceremony"
	end
	if not CeremonySchema.IsId(ceremony.id, 96) then
		return false, "id"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Kinds, ceremony.kind) then
		return false, "kind"
	end
	if type(ceremony.title) ~= "string" or ceremony.title == "" or #ceremony.title > 80 then
		return false, "title"
	end
	if not validOptionalText(ceremony.description, 512) then
		return false, "description"
	end
	if not isFiniteNumber(ceremony.startsAt) or ceremony.startsAt < 0 then
		return false, "startsAt"
	end
	if not isInteger(ceremony.durationMin) or ceremony.durationMin < 15 or ceremony.durationMin > 480 then
		return false, "durationMin"
	end
	if type(ceremony.location) ~= "string" or ceremony.location == "" or #ceremony.location > 32 then
		return false, "location"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Audiences, ceremony.audience) then
		return false, "audience"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Statuses, ceremony.status) then
		return false, "status"
	end
	if not isUid(ceremony.organizerUserId) then
		return false, "organizerUserId"
	end
	if ceremony.organizerName ~= nil and (type(ceremony.organizerName) ~= "string" or #ceremony.organizerName > 80) then
		return false, "organizerName"
	end
	if not isFiniteNumber(ceremony.createdAt) or ceremony.createdAt < 0 then
		return false, "createdAt"
	end
	if ceremony.openedAt ~= nil and not isFiniteNumber(ceremony.openedAt) then
		return false, "openedAt"
	end
	if ceremony.finishedAt ~= nil and not isFiniteNumber(ceremony.finishedAt) then
		return false, "finishedAt"
	end
	if ceremony.cancelledAt ~= nil and not isFiniteNumber(ceremony.cancelledAt) then
		return false, "cancelledAt"
	end
	if not validOptionalText(ceremony.cancelReason, 200) then
		return false, "cancelReason"
	end
	if ceremony.opId ~= nil and not CeremonySchema.IsId(ceremony.opId, 64) then
		return false, "opId"
	end

	if type(ceremony.graduates) ~= "table" or CeremonySchema.CountKeys(ceremony.graduates) ~= #ceremony.graduates then
		return false, "graduates"
	end
	if #ceremony.graduates > CeremonySchema.Limits.graduates then
		return false, "graduates"
	end
	local seenGraduates: { [number]: boolean } = {}
	for _, graduate in ipairs(ceremony.graduates) do
		if not validateGraduate(graduate) or seenGraduates[graduate.userId] then
			return false, "graduates"
		end
		seenGraduates[graduate.userId] = true
	end

	if type(ceremony.participants) ~= "table" then
		return false, "participants"
	end
	if CeremonySchema.CountKeys(ceremony.participants) > CeremonySchema.Limits.participants then
		return false, "participants"
	end
	for key, entry in pairs(ceremony.participants) do
		if not validateParticipant(key, entry) then
			return false, "participants"
		end
	end

	if type(ceremony.honors) ~= "table" or CeremonySchema.CountKeys(ceremony.honors) ~= #ceremony.honors then
		return false, "honors"
	end
	if #ceremony.honors > CeremonySchema.Limits.honorsPerCeremony then
		return false, "honors"
	end
	local seenHonors: { [string]: boolean } = {}
	for _, honor in ipairs(ceremony.honors) do
		if not validateCeremonyHonor(honor) then
			return false, "honors"
		end
		local key = tostring(honor.userId) .. "/" .. tostring(honor.medalId)
		if seenHonors[key] then
			return false, "honors"
		end
		seenHonors[key] = true
	end

	return true, nil
end

function CeremonySchema.ValidateHistory(record: any): (boolean, string?)
	if type(record) ~= "table" then
		return false, "history"
	end
	if not CeremonySchema.IsId(record.id, 128) then
		return false, "id"
	end
	if not CeremonySchema.IsId(record.ceremonyId, 96) then
		return false, "ceremonyId"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Kinds, record.kind) then
		return false, "kind"
	end
	if type(record.title) ~= "string" or record.title == "" or #record.title > 80 then
		return false, "title"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.Audiences, record.audience) then
		return false, "audience"
	end
	if not CeremonySchema.IsEnum(CeremonySchema.HistoryStatuses, record.status) then
		return false, "status"
	end
	if not isFiniteNumber(record.startsAt) or record.startsAt < 0 then
		return false, "startsAt"
	end
	if not isFiniteNumber(record.at) or record.at < 0 then
		return false, "at"
	end
	for _, field in ipairs({ "participants", "honors", "graduates" }) do
		if not isInteger(record[field]) or record[field] < 0 then
			return false, field
		end
	end
	if not isUid(record.organizerUserId) then
		return false, "organizerUserId"
	end
	if not validOptionalText(record.cancelReason, 200) then
		return false, "cancelReason"
	end
	return true, nil
end

-- ===== Migracao =====

-- v0: fixture legado cru, ex.:
--   { medalhas = { { nome = "Medalha da Forca", at = 100 } },
--     cerimonias = { { nome = "Formatura 2025", at = 90 } } }
-- v1: payload atual (honors/participations tipados com seq/id).
function CeremonySchema.Migrate(old: any, fromVersion: number): any
	if not isInteger(fromVersion) or fromVersion < 0 then
		return CeremonySchema.Defaults()
	end
	if fromVersion >= CeremonySchema.VERSION then
		return CeremonySchema.Normalize(old)
	end

	local state = CeremonySchema.Defaults()
	if fromVersion == 0 and type(old) == "table" then
		local honors = old.medalhas or old.honors or old.condecoracoes
		if type(honors) == "table" then
			for _, entry in ipairs(honors) do
				if type(entry) == "table" then
					local name = CeremonySchema.CleanText(entry.nome or entry.name, 80) or "Medalha"
					local medalId = entry.medalha or entry.medalId
					if not CeremonySchema.IsId(medalId, 64) then
						medalId = "legacy.medal"
					end
					state.lastSeq += 1
					table.insert(state.honors, {
						seq = state.lastSeq,
						id = "migration-honor-" .. tostring(state.lastSeq),
						ceremonyId = "legacy",
						medalId = medalId,
						name = name,
						citation = CeremonySchema.CleanText(entry.citacao or entry.citation, 256),
						at = if isFiniteNumber(entry.at) then entry.at else 0,
						byUid = if isUid(entry.byUid) then entry.byUid else 0,
						official = entry.oficial == true,
					})
					state.counters.honors += 1
				end
			end
		end
		local participations = old.cerimonias or old.participations
		if type(participations) == "table" then
			for _, entry in ipairs(participations) do
				if type(entry) == "table" then
					local kind = entry.tipo or entry.kind
					if not CeremonySchema.IsEnum(CeremonySchema.Kinds, kind) then
						kind = "outro"
					end
					state.lastSeq += 1
					table.insert(state.participations, {
						seq = state.lastSeq,
						id = "migration-part-" .. tostring(state.lastSeq),
						ceremonyId = if CeremonySchema.IsId(entry.cerimoniaId or entry.ceremonyId, 96)
							then (entry.cerimoniaId or entry.ceremonyId)
							else "legacy",
						kind = kind,
						role = if CeremonySchema.IsEnum(CeremonySchema.ParticipantRoles, entry.role) then entry.role else "militar",
						at = if isFiniteNumber(entry.at) then entry.at else 0,
					})
					state.counters.ceremonies += 1
				end
			end
		end
	end
	state.migratedFrom = 0
	return state
end

-- ===== Registro no DataService =====

function CeremonySchema.NamespaceSpec(): any
	return {
		version = CeremonySchema.VERSION,
		default = CeremonySchema.Defaults(),
		migrate = CeremonySchema.Migrate,
		validate = CeremonySchema.Validate,
	}
end

return CeremonySchema
