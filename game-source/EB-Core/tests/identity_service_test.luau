-- Testes de IdentityService: fallback garantido, cache, refresh, espelhos e eventos.
local Harness = require("./harness")
local IdentityModule = require("../src/IdentityService")
local IdentityService = nil
local Types = require("../src/Types")
local Policy = require("../src/Policy")
local Config = require("../src/Config")

local H = Harness.new("Identity")

local clock = { value = 0 }

-- ===== Fakes =====

local function newPlayer(userId)
	return {
		__player = true,
		UserId = userId,
		Name = "P" .. userId,
		DisplayName = "Display" .. userId,
	}
end

local function newEvents()
	local events = { emitted = {} }
	function events:Emit(name, payload)
		table.insert(self.emitted, { name = name, payload = payload })
	end
	function events:Count(name)
		local total = 0
		for _, entry in ipairs(self.emitted) do
			if entry.name == name then
				total += 1
			end
		end
		return total
	end
	function events:Last(name)
		local found = nil
		for _, entry in ipairs(self.emitted) do
			if entry.name == name then
				found = entry.payload
			end
		end
		return found
	end
	return events
end

local function newPlatform(players)
	local platform = {
		players = players,
		added = nil,
		removing = nil,
		mirrors = {},
		applied = {},
		appliedTeam = nil,
		devices = {},
		teams = {
			["[C] Civil"] = true,
			["[PR] Praças"] = true,
			["[GD] Graduados"] = true,
			["[OF] Oficiais"] = true,
			["[FE] Forças Especiais"] = true,
		},
	}
	function platform.isPlayer(player)
		return type(player) == "table" and player.__player == true
	end
	function platform.getPlayers()
		return platform.players
	end
	function platform.onPlayerAdded(callback)
		platform.added = callback
		return { Disconnect = function()
			platform.added = nil
		end }
	end
	function platform.onPlayerRemoving(callback)
		platform.removing = callback
		return { Disconnect = function()
			platform.removing = nil
		end }
	end
	function platform.createLoadingMirrors(player)
		table.insert(platform.mirrors, player.UserId)
	end
	function platform.applyIdentity(player, identity)
		platform.applied[player] = identity
	end
	function platform.applyTeam(player, teamName)
		if not platform.teams[teamName] then
			return false
		end
		platform.appliedTeam = { player = player, team = teamName }
		return true
	end
	function platform.hasTeam(teamName)
		return platform.teams[teamName] == true
	end
	function platform.setDevice(player, code)
		platform.devices[player] = code
	end
	function platform.getGroupRank(_player)
		return 0
	end
	function platform.sleep(seconds)
		clock.value += seconds
	end
	function platform.spawn(callback)
		callback()
	end
	return platform
end

local function newData()
	local data = { store = {} }
	function data:Get(player, namespace)
		local byPlayer = self.store[player]
		return byPlayer and byPlayer[namespace]
	end
	function data:Update(player, namespace, transform)
		self.store[player] = self.store[player] or {}
		local old = self.store[player][namespace]
		local new = transform(old)
		self.store[player][namespace] = new
		return true, new
	end
	return data
end

local function newRankApi()
	local api = { calls = 0, invalidations = 0, fail = false, patente = "[Sd]", division = "N/A" }
	function api:GetIdentity(_userId)
		self.calls += 1
		if self.fail then
			return false, nil, "API_TIMEOUT"
		end
		return true, {
			patente = self.patente,
			division = self.division,
			subdivision = "1",
			course = "CFO",
		}
	end
	function api:Invalidate(_userId)
		self.invalidations += 1
	end
	return api
end

local function newMarketplace()
	local marketplace = { perks = { vip = true, doubleMoney = false, radio = false } }
	function marketplace:GetPerks(_userId)
		return self.perks
	end
	return marketplace
end

local function setup(players)
	clock.value = 0
	local env = {
		platform = newPlatform(players or {}),
		data = newData(),
		events = newEvents(),
		rankApi = newRankApi(),
		marketplace = newMarketplace(),
	}
	IdentityService = IdentityModule.new({
		platform = env.platform,
		data = env.data,
		events = env.events,
		rankApi = env.rankApi,
		marketplace = env.marketplace,
		types = Types,
		policy = Policy,
		config = Config.Identity,
		clock = function()
			return clock.value
		end,
	})
	IdentityService:Start()
	return env
end

-- ===== Testes =====

H:test("ID-01 API fora do ar: fallback Civil, degradado e Ready", function()
	local env = setup()
	local player = newPlayer(1)
	env.rankApi.fail = true

	env.platform.added(player)

	local identity = IdentityService:Get(player)
	Harness.truthy(identity, "identidade criada")
	Harness.equal(identity.source, "fallback")
	Harness.equal(identity.patente, "[C]")
	Harness.equal(identity.teamName, "[C] Civil")
	Harness.truthy(identity.degraded)
	Harness.truthy(IdentityService:IsReady(player))
	Harness.equal(env.events:Count("Identity.Ready"), 1)
	Harness.equal(env.events:Count("Identity.LoadFailed"), 1)
	Harness.equal(env.events:Last("Identity.LoadFailed").code, "API_TIMEOUT")
end)

H:test("ID-02 sucesso projeta espelhos e grava cache", function()
	local env = setup()
	local player = newPlayer(2)

	env.platform.added(player)

	local identity = IdentityService:Get(player)
	Harness.equal(identity.source, "api")
	Harness.equal(identity.patente, "[Sd]")
	Harness.equal(identity.teamName, "[PR] Praças")
	Harness.falsy(identity.degraded)
	Harness.truthy(env.platform.applied[player], "applyIdentity chamado")
	Harness.equal(env.events:Count("Identity.Loaded"), 1)
	Harness.equal(env.events:Count("Identity.LoadFailed"), 0)
	Harness.truthy(env.data:Get(player, "identity"), "cache escrito")
end)

H:test("ID-03 falha da API usa cache da sessao anterior", function()
	local env = setup()
	local player = newPlayer(3)
	env.data.store[player] = {
		identity = {
			patente = "[Cap]",
			division = "[FE]",
			subdivision = "2",
			course = "X",
			teamName = "[FE] Forças Especiais",
			at = 1,
		},
	}
	env.rankApi.fail = true

	env.platform.added(player)

	local identity = IdentityService:Get(player)
	Harness.equal(identity.source, "cache")
	Harness.equal(identity.patente, "[Cap]")
	Harness.equal(identity.teamName, "[FE] Forças Especiais")
	Harness.truthy(identity.degraded)
end)

H:test("ID-04 carga unica por sessao", function()
	local env = setup()
	local player = newPlayer(4)

	env.platform.added(player)
	env.platform.added(player)

	Harness.equal(env.rankApi.calls, 1)
	Harness.equal(#env.platform.mirrors, 1)
end)

H:test("ID-05 refresh atualiza; falha nao rebaixa identidade valida", function()
	local env = setup()
	local player = newPlayer(5)
	env.platform.added(player)
	Harness.equal(env.rankApi.calls, 1)

	Harness.truthy(IdentityService:Refresh(player, "teste"))
	Harness.equal(env.rankApi.calls, 2)

	env.rankApi.fail = true
	local ok, code = IdentityService:Refresh(player, "teste")
	Harness.falsy(ok)
	Harness.equal(code, "API_TIMEOUT")
	Harness.equal(IdentityService:Get(player).patente, "[Sd]")
	Harness.falsy(IdentityService:Get(player).degraded)
end)

H:test("ID-06 SetDevice valido, invalido e pendente", function()
	local env = setup()
	local player = newPlayer(6)
	env.platform.added(player)

	Harness.truthy(IdentityService:SetDevice(player, "M"))
	Harness.equal(env.platform.devices[player], "M")
	Harness.equal(IdentityService:Get(player).device, "M")
	Harness.equal(env.events:Count("Identity.DeviceChanged"), 1)

	local ok, code = IdentityService:SetDevice(player, "X")
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_DEVICE")

	-- pendente: antes do load, aplica quando carregar
	local pending = newPlayer(66)
	Harness.truthy(IdentityService:SetDevice(pending, "P"))
	Harness.equal(env.events:Count("Identity.DeviceChanged"), 1)
	env.platform.added(pending)
	Harness.equal(IdentityService:Get(pending).device, "P")
end)

H:test("ID-07 SetTeam valida time e notifica", function()
	local env = setup()
	local player = newPlayer(7)
	env.platform.added(player)
	local actor = newPlayer(999)

	Harness.truthy(IdentityService:SetTeam(player, "[OF] Oficiais", actor))
	Harness.equal(env.platform.appliedTeam.team, "[OF] Oficiais")
	Harness.equal(IdentityService:Get(player).teamName, "[OF] Oficiais")
	local payload = env.events:Last("Identity.TeamChanged")
	Harness.equal(payload.from, "[PR] Praças")
	Harness.equal(payload.to, "[OF] Oficiais")
	Harness.equal(payload.actorUserId, 999)

	local ok, code = IdentityService:SetTeam(player, "[NaoExiste]")
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_TEAM")

	local stranger = newPlayer(77)
	local ok2, code2 = IdentityService:SetTeam(stranger, "[OF] Oficiais")
	Harness.falsy(ok2)
	Harness.equal(code2, "NOT_LOADED")
end)

H:test("ID-08 MarkLoadingFinished e idempotente e espera o load", function()
	local env = setup()
	local player = newPlayer(8)

	IdentityService:MarkLoadingFinished(player) -- ainda sem identidade
	Harness.equal(env.events:Count("Player.LoadingFinished"), 0)

	env.platform.added(player)
	Harness.equal(env.events:Count("Player.LoadingFinished"), 1)

	IdentityService:MarkLoadingFinished(player)
	Harness.equal(env.events:Count("Player.LoadingFinished"), 1)
end)

H:test("ID-09 Await retorna pronto ou nil apos timeout", function()
	local env = setup()
	local player = newPlayer(9)
	env.platform.added(player)
	Harness.truthy(IdentityService:Await(player, 1))

	local ghost = newPlayer(99)
	local result = IdentityService:Await(ghost, 1)
	Harness.equal(result, nil)
	Harness.truthy(clock.value >= 1, "relogio avancou no sleep fake")
end)

H:test("ID-10 ForEachReady em ordem deterministica", function()
	setup({ newPlayer(30), newPlayer(10), newPlayer(20) })
	local seen = {}
	IdentityService:ForEachReady(function(player)
		table.insert(seen, player.UserId)
	end)
	Harness.equal(table.concat(seen, ","), "10,20,30")
end)

H:test("ID-11 Release limpa estado e emite evento", function()
	local env = setup()
	local player = newPlayer(11)
	env.platform.added(player)

	IdentityService:Release(player)

	Harness.equal(IdentityService:Get(player), nil)
	Harness.falsy(IdentityService:IsReady(player))
	Harness.equal(env.events:Count("Identity.Released"), 1)
end)

H:test("ID-12 patente invalida da API cai para fallback", function()
	local env = setup()
	local player = newPlayer(12)
	env.rankApi.patente = ""

	env.platform.added(player)

	local identity = IdentityService:Get(player)
	Harness.equal(identity.source, "fallback")
	Harness.equal(identity.patente, "[C]")
	Harness.truthy(identity.degraded)
end)

H:test("ID-13 new valida dependencias", function()
	Harness.throws(function()
		IdentityModule.new({})
	end, "deps.platform")
end)

H:test("R-06 Refresh invalida o cache do RankApi antes de consultar", function()
	local env = setup()
	local player = newPlayer(14)
	env.platform.added(player)
	Harness.equal(env.rankApi.invalidations, 0, "carga inicial usa o cache")

	Harness.truthy(IdentityService:Refresh(player, "teste"))
	Harness.equal(env.rankApi.invalidations, 1, "Refresh forca consulta fresca")
	Harness.equal(env.rankApi.calls, 2)

	-- falha no Refresh tambem invalida (na proxima tentativa nao ha cache velho)
	env.rankApi.fail = true
	IdentityService:Refresh(player, "teste")
	Harness.equal(env.rankApi.invalidations, 2)
end)

H:finish()
