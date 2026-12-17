--!strict
--[[
	GarageSchema - contrato de dados da Garagem (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Dois dados persistidos, todos escritos via DataService:

	  - namespace de perfil "garage": historico de utilizacao do militar;
	  - store global "EBGarage_v1" (dono GarageService): frota, utilizacoes
	    (ativas e recentes) e metadados de sequencia.

	  DataService.RegisterNamespace(GarageSchema.Namespaces.Garage,
	      GarageSchema.NamespaceSpec())

	Modulo puro: nenhum servico do Roblox e tocado aqui; testavel em Lune.
]]

local GarageSchema = {}

GarageSchema.VERSION = 1

GarageSchema.Namespaces = table.freeze({
	Garage = "garage",
	Store = "EBGarage_v1",
})

GarageSchema.StoreKeys = table.freeze({
	Vehicles = "vehicles",
	Uses = "uses",
	Meta = "meta",
})

GarageSchema.Lists = table.freeze({ "uses" })

GarageSchema.Classes = table.freeze({
	leve = true,
	blindado = true,
	aerea = true,
	aquatica = true,
	logistica = true,
})

GarageSchema.VehicleStatuses = table.freeze({
	available = true,
	maintenance = true,
	reserved = true,
	retired = true,
})

GarageSchema.UseStatuses = table.freeze({
	active = true,
	returned = true,
	["force-returned"] = true,
	abandoned = true,
})

-- Status que a ficha do militar guarda: so o desfecho da utilizacao.
GarageSchema.ProfileUseStatuses = table.freeze({
	returned = true,
	["force-returned"] = true,
	abandoned = true,
})

GarageSchema.Limits = table.freeze({
	uses = 100,
	vehicles = 100,
	usesStore = 500,
	activeUses = 50,
	allowedDivisions = 8,
	seats = 30,
})

GarageSchema.Events = table.freeze({
	VehicleRegistered = "Garage.VehicleRegistered",
	VehicleUpdated = "Garage.VehicleUpdated",
	VehicleStatusChanged = "Garage.VehicleStatusChanged",
	VehicleStored = "Garage.VehicleStored",
	CheckedOut = "Garage.CheckedOut",
	Returned = "Garage.Returned",
	ForceReturned = "Garage.ForceReturned",
	RecordUnsynced = "Garage.RecordUnsynced",
	RecordSynced = "Garage.RecordSynced",
	Denied = "Garage.Denied",
	Released = "Garage.Released",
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

function GarageSchema.IsFinite(value: any): boolean
	return isFiniteNumber(value)
end

function GarageSchema.IsInteger(value: any): boolean
	return isInteger(value)
end

function GarageSchema.IsUid(value: any): boolean
	return isUid(value)
end

function GarageSchema.IsId(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or value == "" or #value > (maxLength or 64) then
		return false
	end
	return string.match(value, "^[%w%._%-]+$") ~= nil
end

function GarageSchema.IsEnum(enum: any, value: any): boolean
	return type(enum) == "table" and type(value) == "string" and enum[value] == true
end

function GarageSchema.CleanText(value: any, maxLength: number?): string?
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

function GarageSchema.Copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = GarageSchema.Copy(child)
	end
	return copy
end

function GarageSchema.CountKeys(value: any): number
	local count = 0
	if type(value) == "table" then
		for _ in pairs(value) do
			count += 1
		end
	end
	return count
end

-- Utilizacao ativa ha mais de `overdueAfterMin` minutos.
function GarageSchema.IsOverdue(use: any, now: any, overdueAfterMin: any): boolean
	if type(use) ~= "table" or use.status ~= "active" then
		return false
	end
	if not isFiniteNumber(now) or not isFiniteNumber(use.startedAt) then
		return false
	end
	local minutes = if isFiniteNumber(overdueAfterMin) then overdueAfterMin else 120
	return now - use.startedAt > minutes * 60
end

-- ===== Perfil do militar =====

function GarageSchema.Defaults(): any
	return {
		schemaVersion = GarageSchema.VERSION,
		uses = {},
		counters = {
			uses = 0,
			completed = 0,
			abandoned = 0,
			droppedRecords = 0,
		},
		lastSeq = 0,
		migratedFrom = nil,
	}
end

function GarageSchema.Normalize(value: any): any
	local state = GarageSchema.Defaults()
	if type(value) ~= "table" then
		return state
	end

	state.schemaVersion = GarageSchema.VERSION

	if type(value.counters) == "table" then
		for name in pairs(state.counters) do
			local count = value.counters[name]
			if isFiniteNumber(count) and count >= 0 then
				state.counters[name] = count
			end
		end
	end

	for _, listName in ipairs(GarageSchema.Lists) do
		if type(value[listName]) == "table" then
			state[listName] = GarageSchema.Copy(value[listName])
		end
	end

	if isInteger(value.lastSeq) and value.lastSeq >= 0 then
		state.lastSeq = value.lastSeq
	end
	if isInteger(value.migratedFrom) then
		state.migratedFrom = value.migratedFrom
	end

	for _, listName in ipairs(GarageSchema.Lists) do
		for _, record in ipairs(state[listName]) do
			if type(record) == "table" and isInteger(record.seq) and record.seq > state.lastSeq then
				state.lastSeq = record.seq
			end
		end
	end

	return state
end

-- ===== Validacao do perfil =====

local function validOptionalText(value: any, maxLength: number): boolean
	return value == nil or (type(value) == "string" and #value <= maxLength)
end

local function validOptionalFinite(value: any): boolean
	return value == nil or (isFiniteNumber(value) and value >= 0)
end

local function validateProfileUse(record: any): boolean
	if type(record) ~= "table" then
		return false
	end
	if not isInteger(record.seq) or record.seq <= 0 then
		return false
	end
	if not GarageSchema.IsId(record.id, 96) then
		return false
	end
	if not GarageSchema.IsId(record.vehicleId, 64) then
		return false
	end
	if type(record.vehicleName) ~= "string" or record.vehicleName == "" or #record.vehicleName > 80 then
		return false
	end
	if type(record.division) ~= "string" or record.division == "" or #record.division > 32 then
		return false
	end
	if not isFiniteNumber(record.startedAt) or record.startedAt < 0 then
		return false
	end
	if not validOptionalFinite(record.endedAt) then
		return false
	end
	if not GarageSchema.IsEnum(GarageSchema.ProfileUseStatuses, record.status) then
		return false
	end
	if record.endedAt ~= nil and record.endedAt < record.startedAt then
		return false
	end
	if record.durationMin ~= nil and (not isInteger(record.durationMin) or record.durationMin < 0) then
		return false
	end
	if record.opId ~= nil and not GarageSchema.IsId(record.opId, 64) then
		return false
	end
	return true
end

local PROFILE_VALIDATORS: { [string]: (any) -> boolean } = {
	uses = validateProfileUse,
}

function GarageSchema.Validate(value: any): (boolean, string?)
	if type(value) ~= "table" then
		return false, "garage"
	end
	if value.schemaVersion ~= GarageSchema.VERSION then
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
	for _, listName in ipairs(GarageSchema.Lists) do
		local list = value[listName]
		if type(list) ~= "table" then
			return false, listName
		end
		if GarageSchema.CountKeys(list) ~= #list then
			return false, listName
		end
		local validator = PROFILE_VALIDATORS[listName]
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

function GarageSchema.ValidateVehicle(vehicle: any): (boolean, string?)
	if type(vehicle) ~= "table" then
		return false, "vehicle"
	end
	if not GarageSchema.IsId(vehicle.id, 64) then
		return false, "id"
	end
	if type(vehicle.name) ~= "string" or vehicle.name == "" or #vehicle.name > 80 then
		return false, "name"
	end
	if vehicle.model ~= nil and not GarageSchema.IsId(vehicle.model, 64) then
		return false, "model"
	end
	if type(vehicle.division) ~= "string" or vehicle.division == "" or #vehicle.division > 32 then
		return false, "division"
	end
	if vehicle.allowedDivisions ~= nil then
		if type(vehicle.allowedDivisions) ~= "table" or #vehicle.allowedDivisions > GarageSchema.Limits.allowedDivisions then
			return false, "allowedDivisions"
		end
		local seen: { [string]: boolean } = {}
		for _, division in ipairs(vehicle.allowedDivisions) do
			if type(division) ~= "string" or division == "" or #division > 32 or seen[division] then
				return false, "allowedDivisions"
			end
			seen[division] = true
		end
	end
	if not GarageSchema.IsEnum(GarageSchema.Classes, vehicle.class) then
		return false, "class"
	end
	if not isInteger(vehicle.seats) or vehicle.seats < 1 or vehicle.seats > GarageSchema.Limits.seats then
		return false, "seats"
	end
	if not isInteger(vehicle.levelMin) or vehicle.levelMin < 1 or vehicle.levelMin > 20 then
		return false, "levelMin"
	end
	if not GarageSchema.IsEnum(GarageSchema.VehicleStatuses, vehicle.status) then
		return false, "status"
	end
	if not GarageSchema.IsId(vehicle.slot, 16) then
		return false, "slot"
	end
	if not GarageSchema.IsId(vehicle.zone, 32) then
		return false, "zone"
	end
	if vehicle.plate ~= nil and (type(vehicle.plate) ~= "string" or #vehicle.plate > 16) then
		return false, "plate"
	end
	if not isUid(vehicle.createdByUid) then
		return false, "createdByUid"
	end
	if not isFiniteNumber(vehicle.createdAt) or vehicle.createdAt < 0 then
		return false, "createdAt"
	end
	if not validOptionalFinite(vehicle.updatedAt) then
		return false, "updatedAt"
	end
	if vehicle.version ~= nil and (not isInteger(vehicle.version) or vehicle.version < 1) then
		return false, "version"
	end
	return true, nil
end

function GarageSchema.ValidateUse(use: any): (boolean, string?)
	if type(use) ~= "table" then
		return false, "use"
	end
	if not GarageSchema.IsId(use.id, 96) then
		return false, "id"
	end
	if not GarageSchema.IsId(use.vehicleId, 64) then
		return false, "vehicleId"
	end
	if type(use.vehicleName) ~= "string" or use.vehicleName == "" or #use.vehicleName > 80 then
		return false, "vehicleName"
	end
	if type(use.division) ~= "string" or use.division == "" or #use.division > 32 then
		return false, "division"
	end
	if not isUid(use.userId) then
		return false, "userId"
	end
	if type(use.userName) ~= "string" or use.userName == "" or #use.userName > 80 then
		return false, "userName"
	end
	if not isFiniteNumber(use.startedAt) or use.startedAt < 0 then
		return false, "startedAt"
	end
	if not validOptionalFinite(use.endsAt) then
		return false, "endsAt"
	end
	if not GarageSchema.IsEnum(GarageSchema.UseStatuses, use.status) then
		return false, "status"
	end
	if use.status == "active" then
		if use.endsAt ~= nil then
			return false, "endsAt"
		end
	elseif use.endsAt == nil then
		return false, "endsAt"
	end
	if use.endsAt ~= nil and use.endsAt < use.startedAt then
		return false, "endsAt"
	end
	if not validOptionalFinite(use.mileageStart) or not validOptionalFinite(use.mileageEnd) then
		return false, "mileage"
	end
	if use.mileageStart ~= nil and use.mileageEnd ~= nil and use.mileageEnd < use.mileageStart then
		return false, "mileage"
	end
	if use.authorizedByUid ~= nil and not isUid(use.authorizedByUid) then
		return false, "authorizedByUid"
	end
	if use.returnedByUid ~= nil and not isUid(use.returnedByUid) then
		return false, "returnedByUid"
	end
	if not validOptionalText(use.reason, 200) or not validOptionalText(use.note, 200) then
		return false, "reason"
	end
	if use.opId ~= nil and not GarageSchema.IsId(use.opId, 64) then
		return false, "opId"
	end
	if use.unsynced ~= nil and type(use.unsynced) ~= "boolean" then
		return false, "unsynced"
	end
	return true, nil
end

-- ===== Migracao =====

-- v0: fixture legado cru, ex.:
--   { usos = { { viatura = "VE-1", nome = "Viatura 1", inicio = 100, fim = 200 } } }
-- v1: payload atual (uses tipados com seq/id).
function GarageSchema.Migrate(old: any, fromVersion: number): any
	if not isInteger(fromVersion) or fromVersion < 0 then
		return GarageSchema.Defaults()
	end
	if fromVersion >= GarageSchema.VERSION then
		return GarageSchema.Normalize(old)
	end

	local state = GarageSchema.Defaults()
	if fromVersion == 0 and type(old) == "table" then
		local uses = old.usos or old.uses
		if type(uses) == "table" then
			for _, entry in ipairs(uses) do
				if type(entry) == "table" then
					local vehicleId = entry.viatura or entry.vehicleId
					if GarageSchema.IsId(vehicleId, 64) then
						state.lastSeq += 1
						local startedAt = if isFiniteNumber(entry.inicio) then entry.inicio else 0
						local endedAt = if isFiniteNumber(entry.fim) then entry.fim else nil
						local status = if GarageSchema.IsEnum(GarageSchema.ProfileUseStatuses, entry.status)
							then entry.status
							else "returned"
						table.insert(state.uses, {
							seq = state.lastSeq,
							id = "migration-use-" .. tostring(state.lastSeq),
							vehicleId = vehicleId,
							vehicleName = GarageSchema.CleanText(entry.nome or entry.name, 80) or vehicleId,
							division = GarageSchema.CleanText(entry.divisao or entry.division, 32) or "N/A",
							startedAt = startedAt,
							endedAt = endedAt,
							status = status,
							durationMin = if endedAt ~= nil then math.max(0, math.floor((endedAt - startedAt) / 60)) else nil,
						})
						state.counters.uses += 1
						if status == "abandoned" then
							state.counters.abandoned += 1
						else
							state.counters.completed += 1
						end
					end
				end
			end
		end
	end
	state.migratedFrom = 0
	return state
end

-- ===== Registro no DataService =====

function GarageSchema.NamespaceSpec(): any
	return {
		version = GarageSchema.VERSION,
		default = GarageSchema.Defaults(),
		migrate = GarageSchema.Migrate,
		validate = GarageSchema.Validate,
	}
end

return GarageSchema
