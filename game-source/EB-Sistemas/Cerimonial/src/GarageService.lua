--!strict
--[[
	GarageService - frota, armazenamento e utilizacao de viaturas (Fase 5, Equipe 5).

	Design: vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md.
	Staging: game-source/EB-Sistemas/Cerimonial (nada foi instalado no jogo).

	Responsabilidade unica: ser o dono da frota - cadastro por divisao,
	armazenamento (vaga/zona), autorizacao de uso, retirada/devolucao e
	controle de utilizacao - com auditoria e eventos. Persistencia sempre
	pelo DataService:

	  - perfil  : namespace "garage" (historico de utilizacao do militar)
	  - catalogo: store global "EBGarage_v1" (frota, utilizacoes, meta)

	Protocolo: Init(deps) -> Start() -> Stop(); Reset() so para testes.

	Dependencias injetadas:
	  data        : { Get, Update, IsLoaded? }                    (obrigatoria)
	  permissions : { Has, GetLevel }                              (obrigatoria)
	  schema      : GarageSchema-like                             (obrigatoria)
	  identity    : IdentityService-like { Get }                   (opcional; divisao)
	  store       : store global { Get, Update, Set? }             (opcional; ausente = memoria)
	  audit, events, clock, logger, generateId, resolvePlayer, config (opcionais)

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local GarageService = {}

GarageService.Name = "GarageService"
GarageService.Dependencies = { "DataService", "PermissionService", "EventService" }
GarageService.Version = "0.1.0"

GarageService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_FOUND = "NOT_FOUND",
	DENIED = "DENIED",
	DUPLICATE = "DUPLICATE",
	VEHICLE_UNAVAILABLE = "VEHICLE_UNAVAILABLE",
	VEHICLE_IN_USE = "VEHICLE_IN_USE",
	ALREADY_IN_USE = "ALREADY_IN_USE",
	LEVEL_REQUIRED = "LEVEL_REQUIRED",
	DIVISION_REQUIRED = "DIVISION_REQUIRED",
	COOLDOWN = "COOLDOWN",
	SLOT_TAKEN = "SLOT_TAKEN",
	INVALID_STATE = "INVALID_STATE",
	LIMIT_REACHED = "LIMIT_REACHED",
	SAVE_FAILED = "SAVE_FAILED",
	NOT_LOADED = "NOT_LOADED",
	UNSYNCED = "UNSYNCED",
})

GarageService.Permissions = table.freeze({
	Access = "garage.access", -- ver frota e o proprio resumo
	Drive = "garage.drive", -- retirar/devolver viatura
	Requisition = "garage.requisition", -- usar viatura de outra divisao
	Manage = "garage.manage", -- cadastrar, mover, mudar status, devolver a forca
	HistoryOthers = "garage.history.others", -- historico e uso alheio
	Admin = "garage.admin", -- override administrativo
})

-- ===== Estado do singleton (limpo por Reset) =====

GarageService._deps = nil :: any
GarageService._config = nil :: any
GarageService._started = false
GarageService._store = nil :: any
GarageService._vehicles = {} :: any
GarageService._uses = {} :: any
GarageService._lastCheckout = {} :: any
GarageService._memorySeq = 0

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

function GarageService.Init(deps: any): ()
	assert(GarageService._deps == nil, "GarageService: Init chamado duas vezes (use Reset)")
	assert(type(deps) == "table", "GarageService: deps obrigatorio")

	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"GarageService: deps.data.Get/Update obrigatorios")
	assert(type(deps.permissions) == "table" and type(deps.permissions.Has) == "function" and type(deps.permissions.GetLevel) == "function",
		"GarageService: deps.permissions.Has/GetLevel obrigatorios")

	local schema = deps.schema
	assert(type(schema) == "table", "GarageService: deps.schema obrigatorio")
	for _, method in ipairs({ "Normalize", "Validate", "ValidateVehicle", "ValidateUse", "CleanText", "IsId", "IsEnum", "IsOverdue" }) do
		assert(type(schema[method]) == "function", "GarageService: schema." .. method .. " obrigatorio")
	end
	assert(type(schema.Namespaces) == "table" and type(schema.Namespaces.Garage) == "string",
		"GarageService: schema.Namespaces.Garage obrigatorio")
	assert(type(schema.StoreKeys) == "table" and type(schema.StoreKeys.Vehicles) == "string",
		"GarageService: schema.StoreKeys obrigatorio")
	assert(type(schema.Events) == "table" and type(schema.Events.CheckedOut) == "string",
		"GarageService: schema.Events obrigatorio")

	if deps.identity ~= nil then
		assert(type(deps.identity) == "table" and type(deps.identity.Get) == "function",
			"GarageService: identity.Get obrigatorio quando identity e injetado")
	end
	if deps.store ~= nil then
		assert(type(deps.store) == "table" and type(deps.store.Get) == "function" and type(deps.store.Update) == "function",
			"GarageService: deps.store.Get/Update obrigatorios")
	end
	if deps.resolvePlayer ~= nil then
		assert(type(deps.resolvePlayer) == "function", "GarageService: resolvePlayer deve ser funcao")
	end

	GarageService._deps = {
		data = deps.data,
		permissions = deps.permissions,
		schema = schema,
		identity = deps.identity,
		audit = deps.audit,
		events = deps.events,
		clock = deps.clock or platformClock,
		logger = deps.logger or print,
		resolvePlayer = deps.resolvePlayer,
	}
	GarageService._store = if deps.store ~= nil then deps.store else memoryStore()
	GarageService._vehicles = {}
	GarageService._uses = {}
	GarageService._lastCheckout = {}
	GarageService._memorySeq = 0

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

	GarageService._config = {
		CheckoutCooldownSec = if isInteger(config.CheckoutCooldownSec) and config.CheckoutCooldownSec >= 0 then config.CheckoutCooldownSec else 30,
		OverdueAfterMin = if isInteger(config.OverdueAfterMin) and config.OverdueAfterMin >= 1 then config.OverdueAfterMin else 120,
		RequireDivision = config.RequireDivision ~= false,
		MaxActivePerPlayer = if isInteger(config.MaxActivePerPlayer) and config.MaxActivePerPlayer >= 1 then config.MaxActivePerPlayer else 1,
		Limits = limits,
	}
end

function GarageService.Start(): ()
	assert(GarageService._deps ~= nil, "GarageService: Start sem Init")
	assert(not GarageService._started, "GarageService: Start chamado duas vezes")
	GarageService._started = true
	GarageService:_loadFromStore()
end

function GarageService.Stop(): ()
	GarageService._started = false
end

-- Apenas testes: limpa o singleton.
function GarageService.Reset(): ()
	GarageService._deps = nil
	GarageService._config = nil
	GarageService._started = false
	GarageService._store = nil
	GarageService._vehicles = {}
	GarageService._uses = {}
	GarageService._lastCheckout = {}
	GarageService._memorySeq = 0
end

-- ===== Internos =====

function GarageService:_now(): number
	return self._deps.clock()
end

function GarageService:_log(message: string): ()
	self._deps.logger(message)
end

function GarageService:_emit(name: any, payload: any): ()
	local events = self._deps.events
	if events == nil or type(events.Emit) ~= "function" then
		return
	end
	pcall(function()
		events:Emit(name, payload)
	end)
end

function GarageService:_audit(actor: any, target: any, recordType: string, action: string, outcome: string, detail: any?): ()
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
		self:_log("[GarageService] auditoria falhou: " .. tostring(err))
	end
end

function GarageService:_deny(actor: any, target: any, permission: string, action: string, code: string?): ()
	self:_emit(self._deps.schema.Events.Denied, {
		actorUserId = if isPlayerLike(actor) then actor.UserId else nil,
		targetUserId = if isPlayerLike(target) then target.UserId else nil,
		permission = permission,
		action = action,
		code = code,
	})
	self:_audit(actor, target, "garage." .. action, permission, "denied", { code = code })
end

function GarageService:_has(actor: any, permission: string): boolean
	if not isPlayerLike(actor) then
		return false
	end
	return self._deps.permissions:Has(actor, permission) == true
end

function GarageService:_isStaff(actor: any): boolean
	return self:_has(actor, "admin.commands")
end

function GarageService:_levelOf(player: any): number
	if not isPlayerLike(player) then
		return 0
	end
	local level = self._deps.permissions:GetLevel(player)
	return if isFiniteNumber(level) then level else 0
end

function GarageService:_divisionOf(player: any): string?
	local identity = self._deps.identity
	if identity == nil or not isPlayerLike(player) then
		return nil
	end
	local ok, portrait = pcall(identity.Get, identity, player)
	if ok and type(portrait) == "table" and type(portrait.division) == "string" then
		return portrait.division
	end
	return nil
end

function GarageService:_resolve(userId: any): any?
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

function GarageService:_isLoaded(player: any): boolean
	local data = self._deps.data
	if type(data.IsLoaded) ~= "function" then
		return true
	end
	local ok, loaded = pcall(data.IsLoaded, data, player)
	return ok and loaded == true
end

function GarageService:_activeUseForVehicle(vehicleId: any): any?
	for _, use in pairs(self._uses) do
		if type(use) == "table" and use.vehicleId == vehicleId and use.status == "active" then
			return use
		end
	end
	return nil
end

function GarageService:_activeUseForPlayer(userId: any): any?
	for _, use in pairs(self._uses) do
		if type(use) == "table" and use.userId == userId and use.status == "active" then
			return use
		end
	end
	return nil
end

function GarageService:_activeCountForPlayer(userId: any): number
	local count = 0
	for _, use in pairs(self._uses) do
		if type(use) == "table" and use.userId == userId and use.status == "active" then
			count += 1
		end
	end
	return count
end

-- A divisao dona da viatura (ou a lista de divisoes autorizadas) libera o uso.
function GarageService:_canOperateVehicle(actor: any, vehicle: any): boolean
	if self:_has(actor, self.Permissions.Admin) or self:_has(actor, self.Permissions.Requisition) then
		return true
	end
	if not self._config.RequireDivision then
		return true
	end
	local division = self:_divisionOf(actor)
	if division == nil then
		return false
	end
	local allowed = vehicle.allowedDivisions
	if type(allowed) ~= "table" or #allowed == 0 then
		if vehicle.division == "N/A" or vehicle.division == "" then
			return true
		end
		return division == vehicle.division
	end
	for _, candidate in ipairs(allowed) do
		if candidate == division then
			return true
		end
	end
	return false
end

-- ===== Perfil do militar =====

function GarageService:_readProfile(player: any): any?
	local ok, state = pcall(function()
		return self._deps.data:Get(player, self._deps.schema.Namespaces.Garage)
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

function GarageService:_updateProfile(target: any, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
	local record: any = nil
	local failure: string? = nil
	local duplicate: any = nil

	local ok, code = self._deps.data:Update(target, self._deps.schema.Namespaces.Garage, function(old: any)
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

-- Acrescenta o desfecho de uma utilizacao na ficha do militar (idempotente
-- pelo id da utilizacao: o retry devolve a entrada original).
function GarageService:_appendProfileUse(target: any, use: any): (boolean, string?, any?)
	return self:_updateProfile(target, function(state: any): (any, string?, any?)
		for _, entry in ipairs(state.uses) do
			if type(entry) == "table" and entry.id == use.id then
				return nil, nil, entry
			end
		end
		state.lastSeq += 1
		local durationMin = nil
		if isFiniteNumber(use.endsAt) and isFiniteNumber(use.startedAt) then
			durationMin = math.max(0, math.floor((use.endsAt - use.startedAt) / 60))
		end
		local entry = {
			seq = state.lastSeq,
			id = use.id,
			vehicleId = use.vehicleId,
			vehicleName = use.vehicleName,
			division = use.division,
			startedAt = use.startedAt,
			endedAt = use.endsAt,
			status = use.status,
			durationMin = durationMin,
			opId = use.opId,
		}
		table.insert(state.uses, entry)
		state.counters.uses += 1
		if use.status == "abandoned" then
			state.counters.abandoned += 1
		else
			state.counters.completed += 1
		end
		local limit = self._config.Limits.uses
		if limit ~= nil then
			while #state.uses > limit do
				table.remove(state.uses, 1)
				state.counters.droppedRecords += 1
			end
		end
		return entry
	end)
end

-- ===== Store global =====

function GarageService:_readStoreMap(key: string): any
	local ok, value = pcall(self._store.Get, self._store, key)
	if ok and type(value) == "table" then
		return deepCopy(value)
	end
	return {}
end

function GarageService:_mutate(key: string, cacheName: string, apply: (any) -> (any, string?, any?)): (boolean, string?, any?)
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

function GarageService:_nextSeq(): number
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

function GarageService:_newId(prefix: string): string
	return string.format("%s-%d-%d", prefix, math.floor(self:_now()), self:_nextSeq())
end

local function trimUsesMap(map: any, limit: number): ()
	local count = countKeys(map)
	if count <= limit then
		return
	end
	local removable: { any } = {}
	for id, use in pairs(map) do
		if type(use) == "table" and use.status ~= "active" then
			table.insert(removable, { id = id, at = if isFiniteNumber(use.startedAt) then use.startedAt else 0 })
		end
	end
	table.sort(removable, function(a: any, b: any): boolean
		return a.at < b.at
	end)
	local excess = count - limit
	for index = 1, math.min(excess, #removable) do
		map[removable[index].id] = nil
	end
end

local function slotTaken(map: any, slot: string, ignoreId: any?): boolean
	for id, vehicle in pairs(map) do
		if id ~= ignoreId and type(vehicle) == "table" and vehicle.status ~= "retired" and vehicle.slot == slot then
			return true
		end
	end
	return false
end

function GarageService:_loadFromStore(): ()
	local vehicles = self:_readStoreMap(self._deps.schema.StoreKeys.Vehicles)
	self._vehicles = {}
	for id, vehicle in pairs(vehicles) do
		local valid = self._deps.schema.ValidateVehicle(vehicle)
		if valid and vehicle.id == id then
			self._vehicles[id] = deepCopy(vehicle)
		else
			self:_log("[GarageService] viatura invalida descartada na carga: " .. tostring(id))
		end
	end

	local uses = self:_readStoreMap(self._deps.schema.StoreKeys.Uses)
	self._uses = {}
	for id, use in pairs(uses) do
		local valid = self._deps.schema.ValidateUse(use)
		if valid and use.id == id then
			self._uses[id] = deepCopy(use)
		else
			self:_log("[GarageService] utilizacao invalida descartada na carga: " .. tostring(id))
		end
	end
end

-- ===== Frota =====

local function normalizeDivisions(schema: any, raw: any): (boolean, any)
	if raw == nil then
		return true, nil
	end
	if type(raw) ~= "table" or #raw > schema.Limits.allowedDivisions then
		return false, nil
	end
	local list: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, division in ipairs(raw) do
		local clean = schema.CleanText(division, 32)
		if clean == nil or seen[clean] then
			return false, nil
		end
		seen[clean] = true
		table.insert(list, clean)
	end
	return true, list
end

function GarageService:RegisterVehicle(actor: any, spec: any): (boolean, string?, any?)
	if not isPlayerLike(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "register", "DENIED")
		return false, "DENIED", nil
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG", nil
	end

	local schema = self._deps.schema
	local id = if spec.id ~= nil then spec.id else self:_newId("VE")
	if not schema.IsId(id, 64) then
		return false, "INVALID_ARG", nil
	end
	local name = schema.CleanText(spec.name, 80)
	if name == nil then
		return false, "INVALID_ARG", nil
	end
	local slot = schema.CleanText(spec.slot, 16)
	if slot == nil then
		return false, "INVALID_ARG", nil
	end
	local zone = schema.CleanText(spec.zone, 32) or "garagem"
	local division = schema.CleanText(spec.division, 32) or "N/A"
	local okDivisions, allowedDivisions = normalizeDivisions(schema, spec.allowedDivisions)
	if not okDivisions then
		return false, "INVALID_ARG", nil
	end

	local vehicle = {
		id = id,
		name = name,
		model = spec.model,
		division = division,
		allowedDivisions = allowedDivisions,
		class = spec.class or "leve",
		seats = spec.seats or 4,
		levelMin = spec.levelMin or 1,
		status = "available",
		slot = slot,
		zone = zone,
		plate = if spec.plate ~= nil then schema.CleanText(spec.plate, 16) else nil,
		createdByUid = actor.UserId,
		createdAt = self:_now(),
		version = 1,
	}
	local valid, why = schema.ValidateVehicle(vehicle)
	if not valid then
		return false, "INVALID_ARG", { field = why }
	end

	local failure: string? = nil
	local ok, code = self:_mutate(schema.StoreKeys.Vehicles, "_vehicles", function(map: any): any
		if map[id] ~= nil then
			failure = "DUPLICATE"
			return map
		end
		if slotTaken(map, slot, id) then
			failure = "SLOT_TAKEN"
			return map
		end
		local limit = self._config.Limits.vehicles
		local count = 0
		for _, existing in pairs(map) do
			if type(existing) == "table" and existing.status ~= "retired" then
				count += 1
			end
		end
		if limit ~= nil and count >= limit then
			failure = "LIMIT_REACHED"
			return map
		end
		map[id] = vehicle
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(schema.Events.VehicleRegistered, {
		vehicleId = id,
		division = division,
		class = vehicle.class,
		byUserId = actor.UserId,
	})
	self:_audit(actor, nil, "garage.vehicle.register", "register", "success", { vehicleId = id, division = division })
	return true, nil, deepFreeze(deepCopy(vehicle))
end

function GarageService:UpdateVehicle(actor: any, vehicleId: any, patch: any): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(vehicleId) ~= "string" or type(patch) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "update", "DENIED")
		return false, "DENIED", nil
	end
	if self:_activeUseForVehicle(vehicleId) ~= nil then
		return false, "VEHICLE_IN_USE", nil
	end

	local schema = self._deps.schema
	local failure: string? = nil
	local updated: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Vehicles, "_vehicles", function(map: any): any
		local vehicle = map[vehicleId]
		if type(vehicle) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		local candidate = deepCopy(vehicle)
		if patch.name ~= nil then
			local value = schema.CleanText(patch.name, 80)
			if value == nil then
				failure = "INVALID_ARG"
				return map
			end
			candidate.name = value
		end
		if patch.division ~= nil then
			local value = schema.CleanText(patch.division, 32)
			if value == nil then
				failure = "INVALID_ARG"
				return map
			end
			candidate.division = value
		end
		if patch.allowedDivisions ~= nil then
			local okDivisions, value = normalizeDivisions(schema, patch.allowedDivisions)
			if not okDivisions then
				failure = "INVALID_ARG"
				return map
			end
			candidate.allowedDivisions = value
		end
		for _, field in ipairs({ "class", "seats", "levelMin", "zone" }) do
			if patch[field] ~= nil then
				candidate[field] = patch[field]
			end
		end
		if patch.model ~= nil then
			candidate.model = patch.model
		end
		if patch.plate ~= nil then
			candidate.plate = schema.CleanText(patch.plate, 16)
		end
		candidate.version = (if isInteger(vehicle.version) then vehicle.version else 1) + 1
		candidate.updatedAt = self:_now()
		local valid = schema.ValidateVehicle(candidate)
		if not valid then
			failure = "INVALID_ARG"
			return map
		end
		map[vehicleId] = candidate
		updated = candidate
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(schema.Events.VehicleUpdated, { vehicleId = vehicleId, byUserId = actor.UserId })
	self:_audit(actor, nil, "garage.vehicle.update", "update", "success", { vehicleId = vehicleId })
	return true, nil, deepFreeze(deepCopy(updated))
end

function GarageService:SetVehicleStatus(actor: any, vehicleId: any, status: any, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(vehicleId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "status", "DENIED")
		return false, "DENIED", nil
	end
	local schema = self._deps.schema
	if not schema.IsEnum(schema.VehicleStatuses, status) then
		return false, "INVALID_ARG", nil
	end
	local cleanReason: string? = nil
	if reason ~= nil then
		cleanReason = schema.CleanText(reason, 200)
		if cleanReason == nil then
			return false, "INVALID_ARG", nil
		end
	end
	if status ~= "available" and self:_activeUseForVehicle(vehicleId) ~= nil then
		return false, "VEHICLE_IN_USE", nil
	end

	local failure: string? = nil
	local updated: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Vehicles, "_vehicles", function(map: any): any
		local vehicle = map[vehicleId]
		if type(vehicle) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		vehicle.status = status
		vehicle.updatedAt = self:_now()
		vehicle.version = (if isInteger(vehicle.version) then vehicle.version else 1) + 1
		updated = vehicle
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(schema.Events.VehicleStatusChanged, {
		vehicleId = vehicleId,
		status = status,
		byUserId = actor.UserId,
		reason = cleanReason,
	})
	self:_audit(actor, nil, "garage.vehicle.status", "status", "success", { vehicleId = vehicleId, status = status })
	return true, nil, deepFreeze(deepCopy(updated))
end

function GarageService:MoveVehicle(actor: any, vehicleId: any, slot: any, zone: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(vehicleId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "move", "DENIED")
		return false, "DENIED", nil
	end
	local schema = self._deps.schema
	local cleanSlot = schema.CleanText(slot, 16)
	if cleanSlot == nil or not schema.IsId(cleanSlot, 16) then
		return false, "INVALID_ARG", nil
	end
	local cleanZone: string? = nil
	if zone ~= nil then
		cleanZone = schema.CleanText(zone, 32)
		if cleanZone == nil then
			return false, "INVALID_ARG", nil
		end
	end
	if self:_activeUseForVehicle(vehicleId) ~= nil then
		return false, "VEHICLE_IN_USE", nil
	end

	local failure: string? = nil
	local updated: any = nil
	local ok, code = self:_mutate(schema.StoreKeys.Vehicles, "_vehicles", function(map: any): any
		local vehicle = map[vehicleId]
		if type(vehicle) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if slotTaken(map, cleanSlot, vehicleId) then
			failure = "SLOT_TAKEN"
			return map
		end
		vehicle.slot = cleanSlot
		if cleanZone ~= nil then
			vehicle.zone = cleanZone
		end
		vehicle.updatedAt = self:_now()
		updated = vehicle
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end
	self:_emit(schema.Events.VehicleStored, {
		vehicleId = vehicleId,
		slot = cleanSlot,
		zone = updated.zone,
		byUserId = actor.UserId,
	})
	self:_audit(actor, nil, "garage.vehicle.move", "move", "success", { vehicleId = vehicleId, slot = cleanSlot })
	return true, nil, deepFreeze(deepCopy(updated))
end

-- ===== Utilizacao =====

function GarageService:CheckOut(player: any, vehicleId: any, spec: any?): (boolean, string?, any?)
	if not isPlayerLike(player) or type(vehicleId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(player, self.Permissions.Drive) then
		self:_deny(player, nil, self.Permissions.Drive, "checkout", "DENIED")
		return false, "DENIED", nil
	end
	if not self:_isLoaded(player) then
		return false, "NOT_LOADED", nil
	end
	spec = if type(spec) == "table" then spec else {}
	if spec.opId ~= nil and not self._deps.schema.IsId(spec.opId, 64) then
		return false, "INVALID_ARG", nil
	end
	local note: string? = nil
	if spec.note ~= nil then
		note = self._deps.schema.CleanText(spec.note, 200)
		if note == nil then
			return false, "INVALID_ARG", nil
		end
	end

	-- Retry idempotente: a mesma opId devolve a utilizacao original.
	if spec.opId ~= nil then
		for _, existing in pairs(self._uses) do
			if type(existing) == "table" and existing.opId == spec.opId then
				return true, "DUPLICATE", deepFreeze(deepCopy(existing))
			end
		end
	end

	local vehicle = self._vehicles[vehicleId]
	if vehicle == nil then
		return false, "NOT_FOUND", nil
	end
	if vehicle.status ~= "available" then
		return false, "VEHICLE_UNAVAILABLE", { status = vehicle.status }
	end
	if self:_activeUseForVehicle(vehicleId) ~= nil then
		return false, "VEHICLE_IN_USE", nil
	end
	if self:_activeCountForPlayer(player.UserId) >= self._config.MaxActivePerPlayer then
		return false, "ALREADY_IN_USE", nil
	end
	if self:_levelOf(player) < vehicle.levelMin then
		return false, "LEVEL_REQUIRED", { level = vehicle.levelMin }
	end
	if not self:_canOperateVehicle(player, vehicle) then
		self:_deny(player, nil, self.Permissions.Requisition, "checkout", "DIVISION_REQUIRED")
		return false, "DIVISION_REQUIRED", { division = vehicle.division }
	end

	local now = self:_now()
	local last = self._lastCheckout[player.UserId]
	if isFiniteNumber(last) and now - last < self._config.CheckoutCooldownSec then
		return false, "COOLDOWN", { retryIn = math.ceil(self._config.CheckoutCooldownSec - (now - last)) }
	end

	local use = {
		id = self:_newId("US"),
		vehicleId = vehicleId,
		vehicleName = vehicle.name,
		division = vehicle.division,
		userId = player.UserId,
		userName = player.Name,
		startedAt = now,
		status = "active",
		authorizedByUid = player.UserId,
		note = note,
		opId = spec.opId,
	}

	local failure: string? = nil
	local duplicate: any = nil
	local activeLimit = self._config.Limits.activeUses
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Uses, "_uses", function(map: any): any
		if use.opId ~= nil then
			for _, existing in pairs(map) do
				if type(existing) == "table" and existing.opId == use.opId then
					duplicate = existing
					return map
				end
			end
		end
		local activeCount = 0
		for _, existing in pairs(map) do
			if type(existing) == "table" and existing.status == "active" then
				if existing.vehicleId == vehicleId then
					failure = "VEHICLE_IN_USE"
					return map
				end
				if existing.userId == player.UserId then
					failure = "ALREADY_IN_USE"
					return map
				end
				activeCount += 1
			end
		end
		if activeLimit ~= nil and activeCount >= activeLimit then
			failure = "LIMIT_REACHED"
			return map
		end
		map[use.id] = use
		trimUsesMap(map, self._config.Limits.usesStore or 500)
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

	self._lastCheckout[player.UserId] = now
	self:_emit(self._deps.schema.Events.CheckedOut, {
		useId = use.id,
		vehicleId = vehicleId,
		userId = player.UserId,
		division = vehicle.division,
	})
	self:_audit(player, nil, "garage.use.checkout", "checkout", "success", { useId = use.id, vehicleId = vehicleId })
	return true, nil, deepFreeze(deepCopy(use))
end

function GarageService:CheckIn(player: any, useId: any?, note: any?): (boolean, string?, any?)
	if not isPlayerLike(player) then
		return false, "INVALID_ARG", nil
	end

	local use: any = nil
	if useId ~= nil then
		if type(useId) ~= "string" then
			return false, "INVALID_ARG", nil
		end
		use = self._uses[useId]
	else
		use = self:_activeUseForPlayer(player.UserId)
	end
	if type(use) ~= "table" then
		return false, "NOT_FOUND", nil
	end
	if use.status ~= "active" then
		return false, "INVALID_STATE", nil
	end

	local own = use.userId == player.UserId
	if not own and not self:_has(player, self.Permissions.Manage) and not self:_isStaff(player) then
		self:_deny(player, nil, self.Permissions.Manage, "checkin", "DENIED")
		return false, "DENIED", nil
	end
	if own and not self:_has(player, self.Permissions.Drive) then
		self:_deny(player, nil, self.Permissions.Drive, "checkin", "DENIED")
		return false, "DENIED", nil
	end

	local cleanNote: string? = nil
	if note ~= nil then
		cleanNote = self._deps.schema.CleanText(note, 200)
		if cleanNote == nil then
			return false, "INVALID_ARG", nil
		end
	end

	local now = self:_now()
	local finalUse = deepCopy(use)
	finalUse.status = "returned"
	finalUse.endsAt = now
	finalUse.returnedByUid = player.UserId
	finalUse.note = cleanNote or finalUse.note

	local target = if own then player else self:_resolve(use.userId)
	local unsynced = false
	if target ~= nil then
		local okProfile, profileCode = self:_appendProfileUse(target, finalUse)
		if not okProfile then
			self:_audit(player, target, "garage.use.checkin", "checkin", "failed", { code = tostring(profileCode) })
			return false, tostring(profileCode), nil
		end
	else
		unsynced = true
		finalUse.unsynced = true
	end

	local failure: string? = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Uses, "_uses", function(map: any): any
		local current = map[use.id]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "active" then
			failure = "INVALID_STATE"
			return map
		end
		map[use.id] = finalUse
		return map
	end)

	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(self._deps.schema.Events.Returned, {
		useId = finalUse.id,
		vehicleId = finalUse.vehicleId,
		userId = finalUse.userId,
		byUserId = player.UserId,
		durationMin = math.max(0, math.floor((now - finalUse.startedAt) / 60)),
	})
	if unsynced then
		self:_emit(self._deps.schema.Events.RecordUnsynced, { useId = finalUse.id, userId = finalUse.userId })
	end
	self:_audit(player, nil, "garage.use.checkin", "checkin", "success", { useId = finalUse.id, unsynced = unsynced })
	if unsynced then
		return true, "UNSYNCED", deepFreeze(deepCopy(finalUse))
	end
	return true, nil, deepFreeze(deepCopy(finalUse))
end

function GarageService:ForceReturn(actor: any, useId: any, reason: any?): (boolean, string?, any?)
	if not isPlayerLike(actor) or type(useId) ~= "string" then
		return false, "INVALID_ARG", nil
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		self:_deny(actor, nil, self.Permissions.Manage, "force-return", "DENIED")
		return false, "DENIED", nil
	end
	local use = self._uses[useId]
	if type(use) ~= "table" then
		return false, "NOT_FOUND", nil
	end
	if use.status ~= "active" then
		return false, "INVALID_STATE", nil
	end
	local cleanReason: string? = nil
	if reason ~= nil then
		cleanReason = self._deps.schema.CleanText(reason, 200)
		if cleanReason == nil then
			return false, "INVALID_ARG", nil
		end
	end

	local now = self:_now()
	local finalUse = deepCopy(use)
	finalUse.status = "force-returned"
	finalUse.endsAt = now
	finalUse.returnedByUid = actor.UserId
	finalUse.reason = cleanReason

	local target = self:_resolve(use.userId)
	local unsynced = true
	if target ~= nil then
		local okProfile = self:_appendProfileUse(target, finalUse)
		unsynced = not okProfile
	end
	if unsynced then
		finalUse.unsynced = true
	end

	local failure: string? = nil
	local ok, code = self:_mutate(self._deps.schema.StoreKeys.Uses, "_uses", function(map: any): any
		local current = map[useId]
		if type(current) ~= "table" then
			failure = "NOT_FOUND"
			return map
		end
		if current.status ~= "active" then
			failure = "INVALID_STATE"
			return map
		end
		map[useId] = finalUse
		return map
	end)
	if not ok then
		return false, tostring(code), nil
	end
	if failure ~= nil then
		return false, failure, nil
	end

	self:_emit(self._deps.schema.Events.ForceReturned, {
		useId = useId,
		vehicleId = finalUse.vehicleId,
		userId = finalUse.userId,
		byUserId = actor.UserId,
	})
	if unsynced then
		self:_emit(self._deps.schema.Events.RecordUnsynced, { useId = useId, userId = finalUse.userId })
	end
	self:_audit(actor, nil, "garage.use.force", "force-return", "success", { useId = useId, unsynced = unsynced })
	return true, if unsynced then "UNSYNCED" else nil, deepFreeze(deepCopy(finalUse))
end

-- Reconcilia utilizacoes finalizadas sem ficha (ex.: devolucao a forca de um
-- jogador offline): chamado quando o militar entra de novo.
function GarageService:SyncProfile(player: any): (boolean, string?, number?)
	if not isPlayerLike(player) then
		return false, "INVALID_ARG", 0
	end
	if not self:_isLoaded(player) then
		return false, "NOT_LOADED", 0
	end

	local pending: { string } = {}
	for id, use in pairs(self._uses) do
		if type(use) == "table" and use.userId == player.UserId and use.status ~= "active" and use.unsynced == true then
			table.insert(pending, id)
		end
	end
	table.sort(pending)

	local synced = 0
	for _, id in ipairs(pending) do
		local use = self._uses[id]
		local okProfile = self:_appendProfileUse(player, use)
		if okProfile then
			self:_mutate(self._deps.schema.StoreKeys.Uses, "_uses", function(map: any): any
				local current = map[id]
				if type(current) == "table" then
					current.unsynced = nil
				end
				return map
			end)
			synced += 1
			self:_emit(self._deps.schema.Events.RecordSynced, { useId = id, userId = player.UserId })
		end
	end
	self:_audit(player, nil, "garage.use.sync", "sync", if synced > 0 then "success" else "failed", { synced = synced })
	return true, nil, synced
end

-- ===== Consulta =====

function GarageService:_vehicleView(actor: any, vehicle: any): any
	local view = deepCopy(vehicle)
	local active = self:_activeUseForVehicle(vehicle.id)
	view.inUse = active ~= nil
	view.available = vehicle.status == "available" and active == nil
	if active ~= nil then
		view.inUseSince = active.startedAt
		view.overdue = self._deps.schema.IsOverdue(active, self:_now(), self._config.OverdueAfterMin)
		if isPlayerLike(actor) and (actor.UserId == active.userId or self:_has(actor, self.Permissions.HistoryOthers) or self:_has(actor, self.Permissions.Manage)) then
			view.inUseBy = { userId = active.userId, name = active.userName }
		else
			view.inUseBy = { masked = true }
		end
	end
	return view
end

function GarageService:GetVehicle(actor: any, vehicleId: any): any?
	if not isPlayerLike(actor) or type(vehicleId) ~= "string" then
		return nil
	end
	if not self:_has(actor, self.Permissions.Access) then
		return nil
	end
	local vehicle = self._vehicles[vehicleId]
	if vehicle == nil then
		return nil
	end
	return deepFreeze(self:_vehicleView(actor, vehicle))
end

-- filter = { division?, class?, status?, zone?, availableOnly?, limit? }
function GarageService:GetVehicles(actor: any, filter: any?): { any }
	if not isPlayerLike(actor) or not self:_has(actor, self.Permissions.Access) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 50
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end
	local list: { any } = {}
	for _, vehicle in pairs(self._vehicles) do
		local include = true
		if filter.division ~= nil and vehicle.division ~= filter.division then
			include = false
		end
		if include and filter.class ~= nil and vehicle.class ~= filter.class then
			include = false
		end
		if include and filter.status ~= nil and vehicle.status ~= filter.status then
			include = false
		end
		if include and filter.zone ~= nil and vehicle.zone ~= filter.zone then
			include = false
		end
		if include and filter.availableOnly == true then
			include = vehicle.status == "available" and self:_activeUseForVehicle(vehicle.id) == nil
		end
		if include then
			table.insert(list, self:_vehicleView(actor, vehicle))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.slot ~= b.slot then
			return tostring(a.slot) < tostring(b.slot)
		end
		return tostring(a.name) < tostring(b.name)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

function GarageService:GetActiveUse(player: any): any?
	if not isPlayerLike(player) then
		return nil
	end
	if not self:_has(player, self.Permissions.Drive) and not self:_has(player, self.Permissions.Access) then
		return nil
	end
	local use = self:_activeUseForPlayer(player.UserId)
	if use == nil then
		return nil
	end
	local view = deepCopy(use)
	view.overdue = self._deps.schema.IsOverdue(use, self:_now(), self._config.OverdueAfterMin)
	return deepFreeze(view)
end

-- Fila de utilizacoes ativas (gestao). Exige manage ou history.others.
-- filter = { division?, vehicleId?, userId?, limit? }
function GarageService:GetActiveUses(actor: any, filter: any?): { any }
	if not isPlayerLike(actor) then
		return {}
	end
	if not self:_has(actor, self.Permissions.Manage) and not self:_has(actor, self.Permissions.HistoryOthers) and not self:_isStaff(actor) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 50
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end
	local list: { any } = {}
	for _, use in pairs(self._uses) do
		if use.status == "active" then
			local include = true
			if filter.division ~= nil and use.division ~= filter.division then
				include = false
			end
			if include and filter.vehicleId ~= nil and use.vehicleId ~= filter.vehicleId then
				include = false
			end
			if include and filter.userId ~= nil and use.userId ~= filter.userId then
				include = false
			end
			if include then
				local view = deepCopy(use)
				view.overdue = self._deps.schema.IsOverdue(use, self:_now(), self._config.OverdueAfterMin)
				table.insert(list, view)
			end
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return a.startedAt < b.startedAt
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

function GarageService:GetUse(actor: any, useId: any): any?
	if not isPlayerLike(actor) or type(useId) ~= "string" then
		return nil
	end
	local use = self._uses[useId]
	if use == nil then
		return nil
	end
	local own = use.userId == actor.UserId
	if not own and not self:_has(actor, self.Permissions.HistoryOthers) and not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		return nil
	end
	local view = deepCopy(use)
	view.overdue = self._deps.schema.IsOverdue(use, self:_now(), self._config.OverdueAfterMin)
	return deepFreeze(view)
end

-- filter = { vehicleId?, status?, from?, to?, limit? }
function GarageService:GetMyHistory(player: any, filter: any?): { any }?
	if not isPlayerLike(player) or not self:_has(player, self.Permissions.Access) then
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
	for _, entry in ipairs(state.uses) do
		local include = true
		if filter.vehicleId ~= nil and entry.vehicleId ~= filter.vehicleId then
			include = false
		end
		if include and filter.status ~= nil and entry.status ~= filter.status then
			include = false
		end
		if include and isFiniteNumber(filter.from) and entry.startedAt < filter.from then
			include = false
		end
		if include and isFiniteNumber(filter.to) and entry.startedAt > filter.to then
			include = false
		end
		if include then
			table.insert(list, deepCopy(entry))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		return a.startedAt > b.startedAt
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

-- filter = { vehicleId?, userId?, division?, status?, from?, to?, limit? }
function GarageService:GetUseHistory(actor: any, filter: any?): { any }
	if not isPlayerLike(actor) then
		return {}
	end
	if not self:_has(actor, self.Permissions.HistoryOthers) and not self:_has(actor, self.Permissions.Manage) and not self:_isStaff(actor) then
		return {}
	end
	filter = if type(filter) == "table" then filter else {}
	local limit = 50
	if isInteger(filter.limit) and filter.limit > 0 then
		limit = math.min(filter.limit, 100)
	end
	local list: { any } = {}
	for _, use in pairs(self._uses) do
		local include = true
		if filter.vehicleId ~= nil and use.vehicleId ~= filter.vehicleId then
			include = false
		end
		if include and filter.userId ~= nil and use.userId ~= filter.userId then
			include = false
		end
		if include and filter.division ~= nil and use.division ~= filter.division then
			include = false
		end
		if include and filter.status ~= nil and use.status ~= filter.status then
			include = false
		end
		if include and isFiniteNumber(filter.from) and use.startedAt < filter.from then
			include = false
		end
		if include and isFiniteNumber(filter.to) and use.startedAt > filter.to then
			include = false
		end
		if include then
			table.insert(list, deepCopy(use))
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.startedAt ~= b.startedAt then
			return a.startedAt > b.startedAt
		end
		return tostring(a.id) > tostring(b.id)
	end)
	while #list > limit do
		table.remove(list)
	end
	return deepFreeze(list)
end

function GarageService:GetSummary(player: any): any?
	if not isPlayerLike(player) or not self:_has(player, self.Permissions.Access) then
		return nil
	end
	local state = self:_readProfile(player)
	if state == nil then
		return nil
	end
	local active = self:_activeUseForPlayer(player.UserId)
	local lastStarted = nil
	if #state.uses > 0 then
		lastStarted = state.uses[#state.uses].startedAt
	end
	return deepFreeze({
		userId = player.UserId,
		activeUse = if active ~= nil then { id = active.id, vehicleId = active.vehicleId, startedAt = active.startedAt } else nil,
		uses = state.counters.uses,
		completed = state.counters.completed,
		abandoned = state.counters.abandoned,
		lastUseAt = lastStarted,
	})
end

function GarageService:Release(player: any): ()
	if not isPlayerLike(player) then
		return
	end
	self._lastCheckout[player.UserId] = nil
	self:_emit(self._deps.schema.Events.Released, { userId = player.UserId })
end

return GarageService
