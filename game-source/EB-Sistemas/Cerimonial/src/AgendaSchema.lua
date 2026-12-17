--!strict
--[[
	AgendaSchema - contrato de dados da Agenda Institucional (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Dois dados persistidos, todos escritos via DataService:

	  - namespace de perfil "agenda": marcas de leitura dos comunicados
	    (boletim) do militar;
	  - store global "EBAgenda_v1" (dono AgendaService): entradas do
	    calendario institucional, comunicados e metadados de sequencia.

	  DataService.RegisterNamespace(AgendaSchema.Namespaces.Agenda,
	      AgendaSchema.NamespaceSpec())

	Modulo puro: nenhum servico do Roblox e tocado aqui; testavel em Lune.
]]

local AgendaSchema = {}

AgendaSchema.VERSION = 1

AgendaSchema.Namespaces = table.freeze({
	Agenda = "agenda",
	Store = "EBAgenda_v1",
})

AgendaSchema.StoreKeys = table.freeze({
	Entries = "entries",
	Notices = "notices",
	Meta = "meta",
})

-- Tipos de entrada do calendario. Comunicados sao a colecao `notices`
-- (boletim com marca de leitura), nao um tipo de entrada.
AgendaSchema.Kinds = table.freeze({
	evento = true,
	treinamento = true,
	formatura = true,
	cerimonia = true,
	reuniao = true,
	operacao = true,
	outro = true,
})

AgendaSchema.Audiences = table.freeze({
	todos = true,
	tropa = true,
	oficiais = true,
	comando = true,
})

AgendaSchema.AudienceLevels = table.freeze({
	todos = 1,
	tropa = 2,
	oficiais = 9,
	comando = 16,
})

AgendaSchema.Priorities = table.freeze({
	normal = true,
	important = true,
	urgent = true,
})

AgendaSchema.EntryStatuses = table.freeze({
	scheduled = true,
	cancelled = true,
	done = true,
})

AgendaSchema.RsvpStatuses = table.freeze({
	yes = true,
	no = true,
	maybe = true,
})

AgendaSchema.RefKeys = table.freeze({
	ceremonyId = true,
	trainingClassId = true,
	noticeId = true,
})

AgendaSchema.Limits = table.freeze({
	entries = 500,
	notices = 200,
	rsvps = 200,
	reads = 200,
	refs = 4,
	duration = 1440,
})

AgendaSchema.Events = table.freeze({
	EntryAdded = "Agenda.EntryAdded",
	EntryUpdated = "Agenda.EntryUpdated",
	EntryCancelled = "Agenda.EntryCancelled",
	EntryPinned = "Agenda.EntryPinned",
	RsvpChanged = "Agenda.RsvpChanged",
	NoticePublished = "Agenda.NoticePublished",
	NoticePinned = "Agenda.NoticePinned",
	NoticeRemoved = "Agenda.NoticeRemoved",
	NoticeRead = "Agenda.NoticeRead",
	Denied = "Agenda.Denied",
	Released = "Agenda.Released",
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

function AgendaSchema.IsFinite(value: any): boolean
	return isFiniteNumber(value)
end

function AgendaSchema.IsInteger(value: any): boolean
	return isInteger(value)
end

function AgendaSchema.IsUid(value: any): boolean
	return isUid(value)
end

function AgendaSchema.IsId(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or value == "" or #value > (maxLength or 64) then
		return false
	end
	return string.match(value, "^[%w%._%-]+$") ~= nil
end

function AgendaSchema.IsEnum(enum: any, value: any): boolean
	return type(enum) == "table" and type(value) == "string" and enum[value] == true
end

-- Chave numerica de mapa (UserId serializado).
function AgendaSchema.IsUserKey(key: any): boolean
	return type(key) == "string" and string.match(key, "^%d+$") ~= nil
end

function AgendaSchema.CleanText(value: any, maxLength: number?): string?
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

function AgendaSchema.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = AgendaSchema.Copy(child)
	end
	return copy
end

function AgendaSchema.CountKeys(value: any): number
	local count = 0
	if type(value) == "table" then
		for _ in pairs(value) do
			count += 1
		end
	end
	return count
end

function AgendaSchema.CanViewAudience(audience: any, level: any): boolean
	local required = AgendaSchema.AudienceLevels[audience]
	if required == nil then
		return false
	end
	return isFiniteNumber(level) and level >= required
end

-- ===== Perfil do militar (marcas de leitura) =====

function AgendaSchema.Defaults(): any
	return {
		schemaVersion = AgendaSchema.VERSION,
		reads = {},
		counters = {
			reads = 0,
			droppedReads = 0,
		},
		migratedFrom = nil,
	}
end

function AgendaSchema.Normalize(value: any): any
	local state = AgendaSchema.Defaults()
	if type(value) ~= "table" then
		return state
	end
	state.schemaVersion = AgendaSchema.VERSION

	if type(value.reads) == "table" then
		state.reads = AgendaSchema.Copy(value.reads)
	end
	if type(value.counters) == "table" then
		for name in pairs(state.counters) do
			local count = value.counters[name]
			if isFiniteNumber(count) and count >= 0 then
				state.counters[name] = count
			end
		end
	end
	if isInteger(value.migratedFrom) then
		state.migratedFrom = value.migratedFrom
	end
	return state
end

function AgendaSchema.Validate(value: any): (boolean, string?)
	if type(value) ~= "table" then
		return false, "agenda"
	end
	if value.schemaVersion ~= AgendaSchema.VERSION then
		return false, "schemaVersion"
	end
	if type(value.reads) ~= "table" then
		return false, "reads"
	end
	for id, at in pairs(value.reads) do
		if not AgendaSchema.IsId(id, 64) or not isFiniteNumber(at) or at < 0 then
			return false, "reads"
		end
	end
	if type(value.counters) ~= "table" then
		return false, "counters"
	end
	for name, count in pairs(value.counters) do
		if type(name) ~= "string" or not isFiniteNumber(count) or count < 0 then
			return false, "counters"
		end
	end
	return true, nil
end

-- ===== Validacao do store global =====

local function validOptionalText(value: any, maxLength: number): boolean
	return value == nil or (type(value) == "string" and #value <= maxLength)
end

local function validateRefs(refs: any): boolean
	if refs == nil then
		return true
	end
	if type(refs) ~= "table" or AgendaSchema.CountKeys(refs) > AgendaSchema.Limits.refs then
		return false
	end
	for key, value in pairs(refs) do
		if not AgendaSchema.RefKeys[key] or not AgendaSchema.IsId(value, 96) then
			return false
		end
	end
	return true
end

function AgendaSchema.ValidateEntry(entry: any): (boolean, string?)
	if type(entry) ~= "table" then
		return false, "entry"
	end
	if not AgendaSchema.IsId(entry.id, 64) then
		return false, "id"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.Kinds, entry.kind) then
		return false, "kind"
	end
	if type(entry.title) ~= "string" or entry.title == "" or #entry.title > 80 then
		return false, "title"
	end
	if not validOptionalText(entry.description, 512) then
		return false, "description"
	end
	if not isFiniteNumber(entry.startsAt) or entry.startsAt < 0 then
		return false, "startsAt"
	end
	if not isInteger(entry.durationMin) or entry.durationMin < 0 or entry.durationMin > AgendaSchema.Limits.duration then
		return false, "durationMin"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.Audiences, entry.audience) then
		return false, "audience"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.Priorities, entry.priority) then
		return false, "priority"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.EntryStatuses, entry.status) then
		return false, "status"
	end
	if type(entry.pinned) ~= "boolean" then
		return false, "pinned"
	end
	if entry.zoneId ~= nil and not AgendaSchema.IsId(entry.zoneId, 32) then
		return false, "zoneId"
	end
	if not validateRefs(entry.refs) then
		return false, "refs"
	end
	if not isUid(entry.authorUserId) then
		return false, "authorUserId"
	end
	if entry.authorName ~= nil and (type(entry.authorName) ~= "string" or #entry.authorName > 80) then
		return false, "authorName"
	end
	if not isFiniteNumber(entry.createdAt) or entry.createdAt < 0 then
		return false, "createdAt"
	end
	if entry.updatedAt ~= nil and not isFiniteNumber(entry.updatedAt) then
		return false, "updatedAt"
	end
	if entry.rsvps ~= nil then
		if type(entry.rsvps) ~= "table" or AgendaSchema.CountKeys(entry.rsvps) > AgendaSchema.Limits.rsvps then
			return false, "rsvps"
		end
		for key, status in pairs(entry.rsvps) do
			if not AgendaSchema.IsUserKey(key) or not AgendaSchema.IsEnum(AgendaSchema.RsvpStatuses, status) then
				return false, "rsvps"
			end
		end
	end
	if not validOptionalText(entry.cancelReason, 200) then
		return false, "cancelReason"
	end
	if entry.opId ~= nil and not AgendaSchema.IsId(entry.opId, 64) then
		return false, "opId"
	end
	return true, nil
end

function AgendaSchema.ValidateNotice(notice: any): (boolean, string?)
	if type(notice) ~= "table" then
		return false, "notice"
	end
	if not AgendaSchema.IsId(notice.id, 64) then
		return false, "id"
	end
	if type(notice.title) ~= "string" or notice.title == "" or #notice.title > 80 then
		return false, "title"
	end
	if type(notice.body) ~= "string" or notice.body == "" or #notice.body > 512 then
		return false, "body"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.Priorities, notice.priority) then
		return false, "priority"
	end
	if not AgendaSchema.IsEnum(AgendaSchema.Audiences, notice.audience) then
		return false, "audience"
	end
	if type(notice.pinned) ~= "boolean" then
		return false, "pinned"
	end
	if notice.expiresAt ~= nil and not isFiniteNumber(notice.expiresAt) then
		return false, "expiresAt"
	end
	if not isUid(notice.authorUserId) then
		return false, "authorUserId"
	end
	if notice.authorName ~= nil and (type(notice.authorName) ~= "string" or #notice.authorName > 80) then
		return false, "authorName"
	end
	if not isFiniteNumber(notice.createdAt) or notice.createdAt < 0 then
		return false, "createdAt"
	end
	if notice.opId ~= nil and not AgendaSchema.IsId(notice.opId, 64) then
		return false, "opId"
	end
	return true, nil
end

-- ===== Migracao =====

-- v0: fixture legado cru, ex.: { lidos = { ["NO-1"] = true, ["NO-2"] = 120 } }
function AgendaSchema.Migrate(old: any, fromVersion: number): any
	if not isInteger(fromVersion) or fromVersion < 0 then
		return AgendaSchema.Defaults()
	end
	if fromVersion >= AgendaSchema.VERSION then
		return AgendaSchema.Normalize(old)
	end

	local state = AgendaSchema.Defaults()
	if fromVersion == 0 and type(old) == "table" then
		local marks = old.lidos or old.reads
		if type(marks) == "table" then
			for id, at in pairs(marks) do
				if AgendaSchema.IsId(id, 64) then
					state.reads[id] = if isFiniteNumber(at) then at else 0
					state.counters.reads += 1
				end
			end
		end
	end
	state.migratedFrom = 0
	return state
end

-- ===== Registro no DataService =====

function AgendaSchema.NamespaceSpec(): any
	return {
		version = AgendaSchema.VERSION,
		default = AgendaSchema.Defaults(),
		migrate = AgendaSchema.Migrate,
		validate = AgendaSchema.Validate,
	}
end

return AgendaSchema
