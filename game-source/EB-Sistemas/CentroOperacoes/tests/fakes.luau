-- Fakes de teste do Centro de Operacoes (Lune): jogador, PermissionService,
-- IdentityService, EventService, InterfaceService, NotificationService,
-- AuditService, store global do DataService e fontes vivas.
local Fakes = {}

-- ===== Jogador =====

function Fakes.player(userId, name)
	return { __player = true, UserId = userId, Name = name or ("Militar" .. tostring(userId)) }
end

function Fakes.playerGuard(value)
	return type(value) == "table" and value.__player == true
end

-- ===== Identidade =====

function Fakes.identityRecord(fields)
	fields = fields or {}
	return {
		userId = fields.userId or 1,
		name = fields.name or "Militar",
		displayName = fields.displayName or fields.name or "Militar",
		loadedAt = 0,
		source = "cache",
		patente = fields.patente or "[Sd]",
		division = fields.division or "N/A",
		subdivision = fields.subdivision or "1ª",
		course = fields.course or "N/D",
		teamName = fields.teamName or "[PR] Praças",
		device = fields.device or "M",
		groupRank = fields.groupRank or 0,
		perks = { vip = false, doubleMoney = false, radio = false },
		degraded = fields.degraded == true,
	}
end

function Fakes.identity(entries, options)
	options = options or {}
	local byPlayer = {}
	for _, entry in ipairs(entries or {}) do
		byPlayer[entry.player] = entry.identity
	end
	local api = {}
	function api:Get(player)
		return byPlayer[player]
	end
	function api:IsReady(player)
		return byPlayer[player] ~= nil
	end
	function api:ForEachReady(callback)
		if options.failIterate then
			error("identity iterate failed")
		end
		for _, entry in ipairs(entries or {}) do
			callback(entry.player, entry.identity)
		end
	end
	return api
end

-- ===== PermissionService =====

function Fakes.permissions(options)
	options = options or {}
	local granted = options.granted or {}
	local levels = options.levels or {}
	local roles = options.roles or {}
	local snapshots = options.snapshots or {}
	local api = { checks = 0 }
	function api:Has(_player, permission)
		api.checks += 1
		if permission == nil then
			return true
		end
		local set = granted[_player.UserId]
		return set ~= nil and set[permission] == true
	end
	function api:GetLevel(player)
		return levels[player.UserId] or 0
	end
	function api:GetRole(player)
		return roles[player.UserId]
	end
	function api:GetSnapshot(player)
		return snapshots[player.UserId] or {
			version = 1,
			role = roles[player.UserId],
			level = levels[player.UserId] or 0,
			permissions = granted[player.UserId] or {},
			grants = {},
		}
	end
	return api
end

-- ===== EventService =====

function Fakes.events()
	local api = { emitted = {}, defined = {} }
	function api:Emit(name, payload)
		table.insert(api.emitted, { name = name, payload = payload })
	end
	function api:Define(name, spec)
		api.defined[name] = spec
	end
	function api:Find(name)
		for _, item in ipairs(api.emitted) do
			if item.name == name then
				return item
			end
		end
		return nil
	end
	return api
end

-- ===== InterfaceService =====

function Fakes.interface()
	local api = { screens = {}, actions = {}, commands = {}, huds = {}, hudStates = {} }
	function api:RegisterScreen(spec)
		api.screens[spec.id] = spec
		return true
	end
	function api:RegisterHud(id, spec)
		api.huds[id] = spec or true
		return true
	end
	function api:OnAction(screenId, action, handler)
		api.actions[screenId .. ":" .. action] = handler
		return true
	end
	function api:Open(player, screenId, payload)
		table.insert(api.commands, { kind = "open", player = player, screenId = screenId, payload = payload })
		return true, nil
	end
	function api:Update(player, screenId, patch)
		table.insert(api.commands, { kind = "update", player = player, screenId = screenId, payload = patch })
		return true, nil
	end
	function api:Close(player, screenId)
		table.insert(api.commands, { kind = "close", player = player, screenId = screenId })
		return true
	end
	function api:CloseAll(player)
		table.insert(api.commands, { kind = "closeAll", player = player })
	end
	function api:SetHudState(_player, hudId, state)
		api.hudStates[hudId] = state
		return true, nil
	end
	return api
end

-- ===== NotificationService =====

function Fakes.notifications()
	local api = { templates = {}, sent = {}, all = {} }
	function api:RegisterTemplate(key, template)
		api.templates[key] = template
	end
	function api:Notify(player, spec)
		table.insert(api.sent, { player = player, spec = spec })
		return true
	end
	function api:NotifyAll(spec)
		table.insert(api.all, spec)
		return 1
	end
	return api
end

-- ===== AuditService =====

function Fakes.audit(options)
	options = options or {}
	local api = { records = {}, queries = {} }
	function api:Record(spec)
		if options.failRecord then
			return nil
		end
		table.insert(api.records, spec)
		return "AUD-" .. tostring(#api.records)
	end
	function api:Query(filter, limit)
		table.insert(api.queries, { filter = filter, limit = limit })
		if options.failQuery then
			return false, "STORE_UNAVAILABLE"
		end
		return true, options.entries or {}
	end
	return api
end

-- ===== Store global do DataService (OpenGlobalStore) =====

function Fakes.store(options)
	options = options or {}
	local api = { values = {}, writes = 0 }
	for key, value in pairs(options.initial or {}) do
		api.values[key] = value
	end
	function api:Get(key)
		return api.values[key]
	end
	function api:Set(key, value)
		if options.failWrites then
			return false
		end
		api.writes += 1
		api.values[key] = value
		return true
	end
	function api:Update(key, transform)
		if options.failWrites then
			return nil
		end
		api.writes += 1
		local updated = transform(api.values[key])
		api.values[key] = updated
		return updated
	end
	function api:Remove(key)
		api.values[key] = nil
		return true
	end
	return api
end

-- ===== DataService de perfil (marcas de leitura) =====

function Fakes.data(options)
	options = options or {}
	local api = { values = {}, updates = 0 }
	function api:Get(player, namespace)
		local profile = api.values[player.UserId]
		return profile and profile[namespace]
	end
	function api:Update(player, namespace, transform)
		if options.failWrites then
			error("data update failed")
		end
		api.updates += 1
		local profile = api.values[player.UserId] or {}
		api.values[player.UserId] = profile
		profile[namespace] = transform(profile[namespace])
		return true
	end
	return api
end

-- ===== Fontes vivas do complexo =====

function Fakes.sources(options)
	options = options or {}
	local api = {}
	if options.zoneStatus then
		function api.getZoneStatus(zoneId)
			return options.zoneStatus[zoneId]
		end
	end
	if options.incidents then
		function api.getIncidents()
			if options.failIncidents then
				error("incidents failed")
			end
			return options.incidents
		end
	end
	return api
end

-- ===== Relogio controlado =====

function Fakes.clock(start)
	local state = { now = start or 1000 }
	local function clock()
		return state.now
	end
	local function advance(seconds)
		state.now += seconds
	end
	local function set(seconds)
		state.now = seconds
	end
	return clock, advance, set
end

return Fakes
