--!strict
--[[
	IdentityService - retrato autoritativo de quem e o jogador na sessao.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md (§7.1).

	Responsabilidade unica: buscar identidade na API externa (com fallback
	garantido), projetar os espelhos legados (leaderstats, Team, VIP/2x/Radio,
	Dispositivo) e manter o gate de "pronto" que o LoadingUI espera.

	Nao faz: decidir permissao, persistir carteira, montar personagem, dar
	ferramentas, gerenciar HD Admin.

	Protocolo de servico (§5.2): Init(deps) -> Start() -> Stop(); Reset() so
	para testes. O modulo nao usa servicos do Roblox diretamente: a plataforma
	e injetada (Platform.lua no jogo, fake nos testes Lune).

	Dependencias injetadas (unidirecionais):
	  platform    : { isPlayer, getPlayers, onPlayerAdded, onPlayerRemoving,
	                  createLoadingMirrors, applyIdentity, applyTeam, hasTeam,
	                  setDevice, getGroupRank, sleep, spawn }
	  data        : DataService-like { Get(player, ns), Update(player, ns, fn) }
	  events      : EventService-like { Emit(name, payload) }
	  rankApi     : { GetIdentity(userId) -> (ok, data?, code?) }
	  marketplace : { GetPerks(userId) -> { vip, doubleMoney, radio } }
	  policy, clock, logger, config, types sao injetados pelo Bootstrap.

	Modulo puro: nao faz require de irmaos nem usa servicos do Roblox.
]]

local IdentityService = {}
IdentityService.__index = IdentityService

IdentityService.Name = "IdentityService"
IdentityService.Dependencies = { "DataService", "EventService" }
IdentityService.Version = "0.1.0"

local PERKS = table.freeze({ vip = true, doubleMoney = true, radio = true })

local function log(self: any, ...: any): ()
	self._deps.logger(...)
end

-- ===== Ciclo de vida =====

-- Convencao unica do EB Core: Service.new(deps) -> instancia; svc:Start()/svc:Stop().
function IdentityService.new(deps: any): any
	local self = setmetatable({
		_deps = nil,
		_config = nil,
		_policy = nil,
		_types = nil,
		_clock = nil,
		_identities = {},
		_ready = {},
		_loading = {},
		_devices = {},
		_loadingRequested = {},
		_loadingFinished = {},
		_lastError = {},
		_addedConnection = nil,
		_removingConnection = nil,
		_started = false,
	}, IdentityService)

	assert(type(deps) == "table", "IdentityService: deps obrigatorio")
	assert(type(deps.platform) == "table", "IdentityService: deps.platform obrigatorio")
	for _, method in ipairs({
		"isPlayer", "getPlayers", "onPlayerAdded", "onPlayerRemoving",
		"createLoadingMirrors", "applyIdentity", "applyTeam", "hasTeam",
		"setDevice", "getGroupRank", "sleep", "spawn",
	}) do
		assert(type(deps.platform[method]) == "function", "IdentityService: platform." .. method .. " obrigatorio")
	end
	assert(type(deps.data) == "table" and type(deps.data.Get) == "function" and type(deps.data.Update) == "function",
		"IdentityService: deps.data.Get/Update obrigatorios")
	assert(type(deps.events) == "table" and type(deps.events.Emit) == "function",
		"IdentityService: deps.events.Emit obrigatorio")
	assert(type(deps.rankApi) == "table" and type(deps.rankApi.GetIdentity) == "function",
		"IdentityService: deps.rankApi.GetIdentity obrigatorio")
	assert(type(deps.marketplace) == "table" and type(deps.marketplace.GetPerks) == "function",
		"IdentityService: deps.marketplace.GetPerks obrigatorio")
	assert(type(deps.types) == "table" and type(deps.types.ErrorCodes) == "table",
		"IdentityService: deps.types.ErrorCodes obrigatorio")
	assert(type(deps.policy) == "table", "IdentityService: deps.policy obrigatorio")
	assert(type(deps.config) == "table", "IdentityService: deps.config obrigatorio")

	self._deps = {
		platform = deps.platform,
		data = deps.data,
		events = deps.events,
		rankApi = deps.rankApi,
		marketplace = deps.marketplace,
		logger = deps.logger or print,
	}
	self._policy = deps.policy
	self._config = deps.config
	self._types = deps.types
	self._clock = deps.clock or os.clock
	return self
end

function IdentityService:Start(): ()
	assert(self._deps ~= nil, "IdentityService: Start sem new")
	assert(not self._started, "IdentityService: Start chamado duas vezes")
	self._started = true
	local deps = self._deps

	self._removingConnection = deps.platform.onPlayerRemoving(function(player: any)
		self:Release(player)
	end)
	self._addedConnection = deps.platform.onPlayerAdded(function(player: any)
		deps.platform.spawn(function()
			self:_load(player)
		end)
	end)
	for _, player in ipairs(deps.platform.getPlayers()) do
		deps.platform.spawn(function()
			self:_load(player)
		end)
	end
end

function IdentityService:Stop(): ()
	for _, connection in ipairs({ self._addedConnection, self._removingConnection }) do
		if connection ~= nil then
			pcall(function()
				connection:Disconnect()
			end)
		end
	end
	self._addedConnection = nil
	self._removingConnection = nil
	self._started = false
end

-- ===== Internos =====

function IdentityService:_now(): number
	return self._clock()
end

function IdentityService:_emit(name: string, payload: any): ()
	pcall(function()
		self._deps.events:Emit(name, payload)
	end)
end

function IdentityService:_readCache(player: any): any
	local ok, cached = pcall(function()
		return self._deps.data:Get(player, self._config.CacheNamespace)
	end)
	if ok and type(cached) == "table" then
		return cached
	end
	return nil
end

function IdentityService:_writeCache(player: any, identity: any): ()
	pcall(function()
		self._deps.data:Update(player, self._config.CacheNamespace, function()
			return {
				patente = identity.patente,
				division = identity.division,
				subdivision = identity.subdivision,
				course = identity.course,
				teamName = identity.teamName,
				at = identity.loadedAt,
			}
		end)
	end)
end

function IdentityService:_fallbackIdentity(player: any, code: string): any
	local config = self._config
	local cached = self:_readCache(player)
	self._lastError[player] = code
	return {
		userId = player.UserId,
		name = tostring(player.Name or ""),
		displayName = tostring(player.DisplayName or player.Name or ""),
		loadedAt = self:_now(),
		source = if cached then "cache" else "fallback",
		patente = if cached and cached.patente then cached.patente else config.DefaultPatente,
		division = if cached and cached.division then cached.division else config.DefaultDivision,
		subdivision = if cached and cached.subdivision then cached.subdivision else config.DefaultSubdivision,
		course = if cached and cached.course then cached.course else config.DefaultCourse,
		teamName = if cached and cached.teamName then cached.teamName else config.DefaultTeam,
		device = self._devices[player],
		groupRank = 0,
		perks = { vip = false, doubleMoney = false, radio = false },
		degraded = true,
	}
end

function IdentityService:_fetch(player: any): any
	local deps = self._deps
	local config = self._config
	local userId = player.UserId
	assert(type(userId) == "number", "IdentityService: player sem UserId")

	local apiOk, apiData, apiCode = deps.rankApi:GetIdentity(userId)
	local patente: string? = nil
	local division: string? = nil
	local subdivision: string? = nil
	local course: string? = nil
	local source = "api"
	local degraded = false

	if apiOk and type(apiData) == "table" then
		patente = self._types.cleanText(apiData.patente, config.MaxTextLength)
	end

	if patente == nil then
		degraded = true
		source = "fallback"
		self._lastError[player] = apiCode or self._types.ErrorCodes.API_INVALID
		local cached = self:_readCache(player)
		if cached ~= nil then
			source = "cache"
			patente = self._types.cleanText(cached.patente, config.MaxTextLength)
			division = self._types.cleanText(cached.division, config.MaxTextLength)
			subdivision = self._types.cleanText(cached.subdivision, config.MaxTextLength)
			course = self._types.cleanText(cached.course, config.MaxTextLength)
		end
	else
		self._lastError[player] = nil
		if type(apiData) == "table" then
			division = self._types.cleanText(apiData.division, config.MaxTextLength)
			subdivision = self._types.cleanText(apiData.subdivision, config.MaxTextLength)
			course = self._types.cleanText(apiData.course, config.MaxTextLength)
		end
	end

	patente = patente or config.DefaultPatente
	division = division or config.DefaultDivision
	subdivision = subdivision or config.DefaultSubdivision
	course = course or config.DefaultCourse

	local teamName = self._policy.GetTeamFor(patente, division) or config.DefaultTeam

	local perks = { vip = false, doubleMoney = false, radio = false }
	local okPerks, resultPerks = pcall(function()
		return deps.marketplace:GetPerks(userId)
	end)
	if okPerks and type(resultPerks) == "table" then
		for perk in pairs(perks) do
			perks[perk] = resultPerks[perk] == true
		end
	end

	local groupRank = 0
	local okRank, rank = pcall(function()
		return deps.platform.getGroupRank(player)
	end)
	if okRank and self._types.isFiniteNumber(rank) then
		groupRank = math.max(0, math.floor(rank))
	end

	local identity = {
		userId = userId,
		name = tostring(player.Name or ""),
		displayName = tostring(player.DisplayName or player.Name or ""),
		loadedAt = self:_now(),
		source = source,
		patente = patente,
		division = division,
		subdivision = subdivision,
		course = course,
		teamName = teamName,
		device = self._devices[player],
		groupRank = groupRank,
		perks = perks,
		degraded = degraded,
	}

	if source == "api" then
		self:_writeCache(player, identity)
	end
	return identity
end

function IdentityService:_tryEmitLoadingFinished(player: any): ()
	if not self._loadingRequested[player] or self._loadingFinished[player] then
		return
	end
	local identity = self._identities[player]
	if identity == nil then
		return
	end
	self._loadingFinished[player] = true
	self:_emit("Player.LoadingFinished", { userId = identity.userId })
end

function IdentityService:_load(player: any, force: boolean?): any
	if not self._deps.platform.isPlayer(player) then
		return nil
	end
	local existing = self._identities[player]
	if existing ~= nil and not force then
		return existing
	end
	if self._loading[player] then
		return self:Await(player)
	end

	-- R-06: Refresh explicito nao pode ser servido pelo cache curto do RankApi.
	if force and type(self._deps.rankApi.Invalidate) == "function" then
		self._deps.rankApi:Invalidate(player.UserId)
	end

	self._loading[player] = true
	if existing == nil then
		pcall(function()
			self._deps.platform.createLoadingMirrors(player)
		end)
	end

	local ok, identity = pcall(function()
		return self:_fetch(player)
	end)
	if not ok or identity == nil then
		log(self, "[IdentityService] falha inesperada ao carregar identidade: " .. tostring(identity))
		identity = self:_fallbackIdentity(player, self._types.ErrorCodes.API_INVALID)
	end

	self._loading[player] = nil

	-- Refresh que falha nao rebaixa uma identidade valida: mantem a anterior.
	if force and existing ~= nil and identity.degraded then
		return existing
	end

	self._identities[player] = identity
	self._ready[player] = true

	local applied, applyError = pcall(function()
		self._deps.platform.applyIdentity(player, identity)
	end)
	if not applied then
		log(self, "[IdentityService] applyIdentity falhou: " .. tostring(applyError))
	end

	self:_emit("Identity.Loaded", {
		userId = identity.userId,
		patente = identity.patente,
		teamName = identity.teamName,
		source = identity.source,
		degraded = identity.degraded,
	})
	if identity.degraded then
		self:_emit("Identity.LoadFailed", {
			userId = identity.userId,
			code = self._lastError[player] or self._types.ErrorCodes.API_INVALID,
		})
	end
	self:_emit("Identity.Ready", { userId = identity.userId })
	self:_tryEmitLoadingFinished(player)
	return identity
end

-- ===== API publica =====

-- Espera a identidade ficar pronta, respeitando timeout (relogio injetado).
function IdentityService:Await(player: any, timeout: number?): any
	if self._ready[player] then
		return self._identities[player]
	end
	local limit = timeout or self._config.AwaitTimeout
	if not self._types.isFiniteNumber(limit) or limit < 0 then
		return nil
	end
	local deadline = self:_now() + limit
	while not self._ready[player] do
		if self:_now() >= deadline then
			return nil
		end
		self._deps.platform.sleep(self._config.AwaitPollInterval)
	end
	return self._identities[player]
end

function IdentityService:Get(player: any): any
	return self._identities[player]
end

function IdentityService:IsReady(player: any): boolean
	return self._ready[player] == true
end

-- Refaz a consulta externa. Retorna sucesso apenas se a API respondeu.
function IdentityService:Refresh(player: any, reason: string?): (boolean, string?)
	if not self._deps.platform.isPlayer(player) then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if self._identities[player] == nil then
		return false, self._types.ErrorCodes.NOT_LOADED
	end
	local identity = self:_load(player, true)
	if identity ~= nil and self._lastError[player] == nil then
		return true
	end
	local reasonText = reason or "manual"
	log(self, "[IdentityService] refresh degradado (" .. reasonText .. "): " .. tostring(self._lastError[player]))
	return false, self._lastError[player] or self._types.ErrorCodes.API_INVALID
end

function IdentityService:SetDevice(player: any, code: string): (boolean, string?)
	if not self._deps.platform.isPlayer(player) then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	if not self._types.isDevice(code) then
		return false, self._types.ErrorCodes.INVALID_DEVICE
	end
	self._devices[player] = code
	local identity = self._identities[player]
	if identity ~= nil then
		identity.device = code
		pcall(function()
			self._deps.platform.setDevice(player, code)
		end)
		self:_emit("Identity.DeviceChanged", { userId = identity.userId, device = code })
	end
	-- Se a identidade ainda nao carregou, o valor fica pendente e e aplicado no load.
	return true
end

function IdentityService:SetTeam(player: any, teamName: string, actor: any?): (boolean, string?)
	if not self._deps.platform.isPlayer(player) then
		return false, self._types.ErrorCodes.INVALID_ARG
	end
	local identity = self._identities[player]
	if identity == nil then
		return false, self._types.ErrorCodes.NOT_LOADED
	end
	if type(teamName) ~= "string" or not self._deps.platform.hasTeam(teamName) then
		return false, self._types.ErrorCodes.UNKNOWN_TEAM
	end
	local previous = identity.teamName
	if previous == teamName then
		return true
	end
	local ok = self._deps.platform.applyTeam(player, teamName)
	if not ok then
		return false, self._types.ErrorCodes.UNKNOWN_TEAM
	end
	identity.teamName = teamName
	self:_emit("Identity.TeamChanged", {
		userId = identity.userId,
		from = previous,
		to = teamName,
		actorUserId = if actor ~= nil then actor.UserId else nil,
	})
	return true
end

function IdentityService:GetPerk(player: any, perk: string): boolean
	if not PERKS[perk] then
		return false
	end
	local identity = self._identities[player]
	if identity == nil then
		return false
	end
	return identity.perks[perk] == true
end

-- Idempotente: o cliente pode disparar LoadingFinished varias vezes.
function IdentityService:MarkLoadingFinished(player: any): ()
	if not self._deps.platform.isPlayer(player) then
		return
	end
	self._loadingRequested[player] = true
	self:_tryEmitLoadingFinished(player)
end

function IdentityService:ForEachReady(callback: (any, any) -> ()): ()
	if type(callback) ~= "function" then
		return
	end
	local entries = {}
	for player, identity in pairs(self._identities) do
		if self._ready[player] then
			table.insert(entries, { player = player, identity = identity })
		end
	end
	table.sort(entries, function(a, b)
		return a.identity.userId < b.identity.userId
	end)
	for _, entry in ipairs(entries) do
		local ok, err = pcall(callback, entry.player, entry.identity)
		if not ok then
			log(self, "[IdentityService] callback falhou: " .. tostring(err))
		end
	end
end

function IdentityService:Release(player: any): ()
	local identity = self._identities[player]
	self._identities[player] = nil
	self._ready[player] = nil
	self._loading[player] = nil
	self._devices[player] = nil
	self._loadingRequested[player] = nil
	self._loadingFinished[player] = nil
	self._lastError[player] = nil
	if identity ~= nil then
		self:_emit("Identity.Released", { userId = identity.userId })
	end
end

return IdentityService
