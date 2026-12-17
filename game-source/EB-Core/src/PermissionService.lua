--!strict
--[[
	PermissionService - autoridade unica de "pode ou nao pode" do EB Core.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md (§7.2).

	Responsabilidade unica: resolver papel/permissao a partir da identidade
	(IdentityService), da Policy server-only e de grants temporarios, expondo
	um snapshot read-only ao cliente.

	Nao faz: validar argumentos de remote (ACRemoteGuard), julgar seguranca
	(AntiCheat), gerenciar HD Admin, dar itens.

	Protocolo de servico (§5.2): Init(deps) -> Start() -> Stop(); Reset() so
	para testes. Init e Start usam ponto (sem self); a API publica usa dois-pontos.

	Dependencias injetadas (unidirecionais):
	  identity : IdentityService-like { Get(player), IsReady(player) }
	  events   : EventService-like   { Emit(name, payload), On(name, handler)? }
	  types    : Types-like          { ErrorCodes }
	  policy   : Policy-like         (src/Policy.lua no jogo)
	  clock    : () -> number (default os.clock)
	  logger   : (...any) -> () (default print)

	Modulo puro: nao faz require de irmaos. O Bootstrap injeta tudo.
]]

local PermissionService = {}
PermissionService.__index = PermissionService

PermissionService.Name = "PermissionService"
PermissionService.Dependencies = { "IdentityService", "EventService" }
PermissionService.Version = "0.1.0"

local MAX_GRANT_SECONDS = 7 * 24 * 60 * 60
local MAX_SOURCE_LENGTH = 64
local MAX_PERMISSION_LENGTH = 64

type Grant = {
	permission: string,
	source: string,
	expiresAt: number?,
	actor: number?,
}

type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	_owner: any,
	_player: any,
}

local Connection = {}
Connection.__index = Connection

function Connection:Disconnect(): ()
	if not self.Connected then
		return
	end
	self.Connected = false
	local owner = self._owner
	local list = owner._listeners[self._player]
	if not list then
		return
	end
	local index = table.find(list, self)
	if index then
		table.remove(list, index)
	end
end

local function log(self: any, ...: any): ()
	self._deps.logger(...)
end

-- ===== Ciclo de vida =====

-- Convencao unica do EB Core: Service.new(deps) -> instancia; svc:Start()/svc:Stop().
function PermissionService.new(deps: any): any
	local self = setmetatable({
		_deps = nil,
		_types = nil,
		_policy = nil,
		_clock = nil,
		_permissions = {},
		_grants = {},
		_grantVersion = {},
		_snapshots = {},
		_listeners = {},
		_known = {},
		_subscriptions = {},
		_roleDefinitions = {},
		_roleCache = {},
		_version = 0,
		_started = false,
	}, PermissionService)

	assert(type(deps) == "table", "PermissionService: deps obrigatorio")
	assert(type(deps.identity) == "table", "PermissionService: deps.identity obrigatorio")
	assert(type(deps.identity.Get) == "function", "PermissionService: deps.identity.Get obrigatorio")
	assert(type(deps.identity.IsReady) == "function", "PermissionService: deps.identity.IsReady obrigatorio")
	assert(type(deps.events) == "table", "PermissionService: deps.events obrigatorio")
	assert(type(deps.events.Emit) == "function", "PermissionService: deps.events.Emit obrigatorio")
	assert(type(deps.types) == "table" and type(deps.types.ErrorCodes) == "table", "PermissionService: deps.types.ErrorCodes obrigatorio")
	assert(type(deps.policy) == "table", "PermissionService: deps.policy obrigatorio")
	assert(type(deps.policy.Permissions) == "table", "PermissionService: policy.Permissions obrigatorio")
	assert(type(deps.policy.Roles) == "table", "PermissionService: policy.Roles obrigatorio")
	assert(type(deps.policy.LevelPermissions) == "table", "PermissionService: policy.LevelPermissions obrigatorio")
	assert(type(deps.policy.BasePermissions) == "table", "PermissionService: policy.BasePermissions obrigatorio")

	local policy = deps.policy

	self._deps = {
		identity = deps.identity,
		events = deps.events,
		logger = deps.logger or print,
	}
	self._types = deps.types
	self._policy = policy
	self._clock = deps.clock or os.clock

	-- Catalogo: toda permissao citada pela Policy precisa existir.
	for name, _description in pairs(policy.Permissions) do
		assert(type(name) == "string" and #name > 0 and #name <= MAX_PERMISSION_LENGTH, "PermissionService: permissao invalida")
		self._permissions[name] = _description
	end
	local function requirePermission(name: any, context: string): ()
		assert(type(name) == "string" and self._permissions[name] ~= nil,
			("PermissionService: %s referencia permissao desconhecida %q"):format(context, tostring(name)))
	end
	for role, spec in pairs(policy.Roles) do
		for _, permission in ipairs(spec.permissions or {}) do
			requirePermission(permission, "papel " .. role)
		end
		for _, parent in ipairs(spec.inherits or {}) do
			assert(policy.Roles[parent] ~= nil, "PermissionService: papel herda papel inexistente: " .. tostring(parent))
		end
	end
	for threshold, list in pairs(policy.LevelPermissions) do
		assert(type(threshold) == "number", "PermissionService: limiar de nivel invalido")
		for _, permission in ipairs(list) do
			requirePermission(permission, "nivel " .. tostring(threshold))
		end
	end
	for _, permission in ipairs(policy.BasePermissions) do
		requirePermission(permission, "BasePermissions")
	end
	return self
end

function PermissionService:Start(): ()
	assert(self._deps ~= nil, "PermissionService: Start sem new")
	assert(not self._started, "PermissionService: Start chamado duas vezes")
	self._started = true

	-- Observa mudancas de identidade para invalidar o snapshot e avisar consumidores.
	local events = self._deps.events
	if type(events.On) == "function" then
		for _, eventName in ipairs({ "Identity.Ready", "Identity.TeamChanged", "Identity.Released" }) do
			local connection = events:On(eventName, function(payload: any)
				self:_onIdentityEvent(eventName, payload)
			end)
			if connection then
				table.insert(self._subscriptions, connection)
			end
		end
	end
end

function PermissionService:Stop(): ()
	for _, connection in ipairs(self._subscriptions) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self._subscriptions)
	self._started = false
end

-- ===== Definicao em boot (PR-13) =====

-- Registra uma permissao nova no catalogo. So antes do Start.
function PermissionService:DefinePermission(name: string, description: string?): (boolean, string?)
	if self._started then
		return false, self._types.ErrorCodes.ALREADY_STARTED
	end
	if not self._types.isBoundedString(name, MAX_PERMISSION_LENGTH) then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if self._permissions[name] ~= nil then
		return false, self._types.ErrorCodes.DUPLICATE
	end
	if description ~= nil and type(description) ~= "string" then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	self._permissions[name] = description or ""
	return true, nil
end

-- Define/sobrescreve o conjunto de permissoes de um papel nomeado.
-- Papeis definidos aqui tem precedencia sobre a Policy na montagem do snapshot.
function PermissionService:DefineRole(name: string, spec: any): (boolean, string?)
	if self._started then
		return false, self._types.ErrorCodes.ALREADY_STARTED
	end
	if not self._types.isBoundedString(name, MAX_PERMISSION_LENGTH) or type(spec) ~= "table" then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if self._roleDefinitions[name] ~= nil then
		return false, self._types.ErrorCodes.DUPLICATE
	end
	local permissions = spec.permissions or {}
	local inherits = spec.inherits or {}
	if type(permissions) ~= "table" or type(inherits) ~= "table" then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	for _, permission in ipairs(permissions) do
		if type(permission) ~= "string" or self._permissions[permission] == nil then
			return false, self._types.ErrorCodes.UNKNOWN_PERMISSION
		end
	end
	for _, parent in ipairs(inherits) do
		if type(parent) ~= "string" or (self._roleDefinitions[parent] == nil and self._policy.Roles[parent] == nil) then
			return false, self._types.ErrorCodes.INVALID_ARG
		end
	end
	self._roleDefinitions[name] = {
		inherits = table.clone(inherits),
		permissions = table.clone(permissions),
	}
	self._roleCache = {}
	return true, nil
end

-- ===== Internos =====

function PermissionService:_now(): number
	return self._clock()
end

function PermissionService:_emit(name: string, payload: any): ()
	-- Payload nunca contem instancia de Player nem segredo.
	pcall(function()
		self._deps.events:Emit(name, payload)
	end)
end

function PermissionService:_userId(player: any): number?
	local userId = if type(player) == "table" then player.UserId else nil
	if type(userId) ~= "number" then
		return nil
	end
	return userId
end

function PermissionService:_activeGrants(player: any): { Grant }
	local list = self._grants[player]
	if not list then
		return {}
	end
	local now = self:_now()
	for index = #list, 1, -1 do
		local grant = list[index]
		if grant.expiresAt ~= nil and grant.expiresAt <= now then
			table.remove(list, index)
		end
	end
	return list
end

function PermissionService:_resolveRole(identity: any, level: number, grants: { Grant }): string
	local policy = self._policy
	if identity ~= nil then
		if policy.IsOwner(identity.userId) then
			return "owner"
		end
		if policy.IsStaff(identity.userId) then
			return "staff"
		end
		local groupRole = policy.GetGroupRole(identity.groupRank)
		if groupRole then
			return groupRole
		end
		if policy.IsReviewer(identity.userId) then
			return "reviewer"
		end
	end
	for _, grant in ipairs(grants) do
		if grant.source == "Reviewer" then
			return "reviewer"
		end
	end
	return policy.ResolveRankRole(level)
end

-- Resolve permissoes do papel: definicoes dinamicas (DefineRole) tem
-- precedencia sobre a Policy; heranca e resolvida com guarda de ciclo.
function PermissionService:_rolePermissions(role: string): { string }
	if self._roleDefinitions[role] == nil then
		return self._policy.GetRolePermissions(role)
	end
	local cached = self._roleCache[role]
	if cached ~= nil then
		return cached
	end
	local result: { string } = {}
	local visiting: { [string]: boolean } = {}
	local function collect(name: string): ()
		local spec = self._roleDefinitions[name]
		if spec == nil then
			for _, permission in ipairs(self._policy.GetRolePermissions(name)) do
				table.insert(result, permission)
			end
			return
		end
		if visiting[name] then
			return
		end
		visiting[name] = true
		for _, parent in ipairs(spec.inherits) do
			collect(parent)
		end
		for _, permission in ipairs(spec.permissions) do
			table.insert(result, permission)
		end
		visiting[name] = nil
	end
	collect(role)
	self._roleCache[role] = result
	return result
end

function PermissionService:_buildSnapshot(player: any, identity: any, grantVersion: number): any
	local policy = self._policy
	local level = if identity ~= nil then policy.GetPatenteLevel(identity.patente) else 0
	local active = self:_activeGrants(player)
	local role = self:_resolveRole(identity, level, active)

	local permissions: { [string]: boolean } = {}
	local function add(list: { string }): ()
		for _, name in ipairs(list) do
			permissions[name] = true
		end
	end
	add(policy.BasePermissions)
	add(policy.GetLevelPermissions(level))
	if identity ~= nil and type(policy.GetDivisionPermissions) == "function" then
		add(policy.GetDivisionPermissions(identity.division))
	end
	add(self:_rolePermissions(role))
	for _, grant in ipairs(active) do
		permissions[grant.permission] = true
	end

	local grantsView: { any } = {}
	for index, grant in ipairs(active) do
		grantsView[index] = table.freeze({
			permission = grant.permission,
			source = grant.source,
			expiresAt = grant.expiresAt,
		})
	end

	return table.freeze({
		version = self._version,
		role = role,
		level = level,
		permissions = table.freeze(permissions),
		grants = table.freeze(grantsView),
	})
end

function PermissionService:_earliestExpiry(player: any): number?
	local list = self._grants[player]
	if not list then
		return nil
	end
	local earliest: number? = nil
	for _, grant in ipairs(list) do
		if grant.expiresAt ~= nil and (earliest == nil or grant.expiresAt < earliest) then
			earliest = grant.expiresAt
		end
	end
	return earliest
end

function PermissionService:_invalidate(player: any): ()
	self._snapshots[player] = nil
end

function PermissionService:_publishChange(player: any): ()
	local snapshot = self:GetSnapshot(player)
	local list = self._listeners[player]
	if list then
		for _, connection in ipairs(table.clone(list)) do
			if connection.Connected then
				local handler = (connection :: any)._handler
				local ok, err = pcall(handler, snapshot)
				if not ok then
					log(self, "[PermissionService] listener falhou: " .. tostring(err))
				end
			end
		end
	end
	self:_emit("Permission.Changed", {
		userId = self:_userId(player),
		role = snapshot.role,
		version = snapshot.version,
	})
end

function PermissionService:_onIdentityEvent(eventName: string, payload: any): ()
	-- Reconcilia por UserId: o payload nunca carrega a instancia do Player.
	local userId = if type(payload) == "table" then payload.userId else nil
	if type(userId) ~= "number" then
		return
	end
	for player, knownUserId in pairs(self._known) do
		if knownUserId == userId then
			self:_invalidate(player)
			self:_publishChange(player)
			return
		end
	end
end

-- ===== API publica =====

function PermissionService:Has(player: any, permission: string): boolean
	if type(permission) ~= "string" then
		return false
	end
	local snapshot = self:GetSnapshot(player)
	return snapshot.permissions[permission] == true
end

function PermissionService:Check(player: any, permission: string): (boolean, string?, any?)
	if type(permission) ~= "string" or #permission == 0 or #permission > MAX_PERMISSION_LENGTH then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if not self._deps.identity:IsReady(player) then
		return false, self._types.ErrorCodes.NOT_LOADED
	end
	if self._permissions[permission] == nil then
		return false, self._types.ErrorCodes.UNKNOWN_PERMISSION, { permission = permission }
	end
	local snapshot = self:GetSnapshot(player)
	if snapshot.permissions[permission] == true then
		return true, nil
	end
	return false, self._types.ErrorCodes.DENIED, { permission = permission, role = snapshot.role }
end

function PermissionService:Require(player: any, permission: string): boolean
	local ok, code, detail = self:Check(player, permission)
	if ok then
		return true
	end
	self:_emit("Permission.Denied", {
		userId = self:_userId(player),
		permission = permission,
		code = code,
		role = if type(detail) == "table" then detail.role else nil,
		at = self:_now(),
	})
	return false
end

function PermissionService:GetSnapshot(player: any): any
	local identity = self._deps.identity:Get(player)
	local stamp: number? = if identity ~= nil then identity.loadedAt else nil
	local grantVersion = self._grantVersion[player] or 0
	local cached = self._snapshots[player]
	if cached ~= nil
		and cached.stamp == stamp
		and cached.grantVersion == grantVersion
		and (cached.expiresAt == nil or cached.expiresAt > self:_now())
	then
		return cached.snapshot
	end
	local snapshot = self:_buildSnapshot(player, identity, grantVersion)
	self._snapshots[player] = {
		snapshot = snapshot,
		stamp = stamp,
		grantVersion = grantVersion,
		expiresAt = self:_earliestExpiry(player),
	}
	local userId = self:_userId(player)
	if userId ~= nil then
		self._known[player] = userId
	end
	return snapshot
end

function PermissionService:GetLevel(player: any): number
	local identity = self._deps.identity:Get(player)
	if identity == nil then
		return 0
	end
	return self._policy.GetPatenteLevel(identity.patente)
end

function PermissionService:Outranks(actor: any, target: any): boolean
	if actor == nil or target == nil or actor == target then
		return false
	end
	local actorLevel = self:GetLevel(actor)
	local targetLevel = self:GetLevel(target)
	if actorLevel <= 0 or targetLevel <= 0 then
		return false
	end
	return actorLevel > targetLevel
end

function PermissionService:GetRole(player: any): string?
	return self:GetSnapshot(player).role
end

function PermissionService:IsAdmin(player: any): boolean
	return self:Has(player, "admin.commands")
end

function PermissionService:IsReviewer(player: any): boolean
	return self:Has(player, "audit.decide")
end

function PermissionService:Grant(player: any, permission: string, duration: number?, source: string?, actor: any?): (boolean, string?)
	if player == nil then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if type(permission) ~= "string" or self._permissions[permission] == nil then
		return false, self._types.ErrorCodes.UNKNOWN_PERMISSION
	end
	if duration ~= nil then
		if not self._types.isFiniteNumber(duration) or duration <= 0 or duration > MAX_GRANT_SECONDS then
			return false, self._types.ErrorCodes.INVALID_ARG
		end
	end
	local grantSource = source or "Manual"
	if not self._types.isBoundedString(grantSource, MAX_SOURCE_LENGTH) then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if actor ~= nil and not self:Has(actor, "admin.commands") then
		return false, self._types.ErrorCodes.DENIED
	end

	local list = self._grants[player]
	if not list then
		list = {}
		self._grants[player] = list
	end
	local expiresAt = if duration ~= nil then self:_now() + duration else nil
	table.insert(list, {
		permission = permission,
		source = grantSource,
		expiresAt = expiresAt,
		actor = if actor ~= nil then self:_userId(actor) else nil,
	})

	self:_emit("Permission.Granted", {
		userId = self:_userId(player),
		permission = permission,
		source = grantSource,
		expiresAt = expiresAt,
	})
	self:_bump(player)
	return true
end

function PermissionService:Revoke(player: any, permission: string, source: string?, actor: any?): (boolean, string?)
	if player == nil then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if type(permission) ~= "string" or self._permissions[permission] == nil then
		return false, self._types.ErrorCodes.UNKNOWN_PERMISSION
	end
	if actor ~= nil and not self:Has(actor, "admin.commands") then
		return false, self._types.ErrorCodes.DENIED
	end
	local list = self._grants[player]
	if not list then
		return false, self._types.ErrorCodes.GRANT_FAILED
	end
	local removed = 0
	for index = #list, 1, -1 do
		if list[index].permission == permission then
			table.remove(list, index)
			removed += 1
		end
	end
	if removed == 0 then
		return false, self._types.ErrorCodes.GRANT_FAILED
	end
	self:_emit("Permission.Revoked", {
		userId = self:_userId(player),
		permission = permission,
		source = source,
	})
	self:_bump(player)
	return true
end

function PermissionService:_bump(player: any): ()
	self._grantVersion[player] = (self._grantVersion[player] or 0) + 1
	self._version += 1
	self:_publishChange(player)
end

function PermissionService:OnChanged(player: any, handler: (any) -> ()): any
	if type(handler) ~= "function" then
		return nil
	end
	local list = self._listeners[player]
	if not list then
		list = {}
		self._listeners[player] = list
	end
	local connection = setmetatable({
		Connected = true,
		_owner = self,
		_player = player,
		_handler = handler,
	}, Connection)
	table.insert(list, connection)
	return connection
end

function PermissionService:Release(player: any): ()
	self._grants[player] = nil
	self._grantVersion[player] = nil
	self._snapshots[player] = nil
	self._listeners[player] = nil
	self._known[player] = nil
end

return PermissionService
