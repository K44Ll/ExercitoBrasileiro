-- Testes de PermissionService: autoridade, grants, snapshot, eventos e performance.
local Harness = require("./harness")
local PermissionModule = require("../src/PermissionService")
local PermissionService = nil
local Types = require("../src/Types")
local Policy = require("../src/Policy")

local H = Harness.new("Permission")

-- ===== Fakes =====

local function newEvents()
	local events = { emitted = {}, subscriptions = {} }

	function events:Emit(name, payload)
		table.insert(self.emitted, { name = name, payload = payload })
	end

	function events:On(name, handler)
		local entry = { name = name, handler = handler, connected = true }
		self.subscriptions[name] = self.subscriptions[name] or {}
		table.insert(self.subscriptions[name], entry)
		return {
			Disconnect = function()
				entry.connected = false
			end,
		}
	end

	function events:Fire(name, payload)
		for _, entry in ipairs(self.subscriptions[name] or {}) do
			if entry.connected then
				entry.handler(payload)
			end
		end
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

local function newIdentity()
	local identities = {}
	local service = {}
	function service:Get(player)
		return identities[player]
	end
	function service:IsReady(player)
		return identities[player] ~= nil
	end
	function service:Set(player, data)
		identities[player] = data
	end
	function service:Remove(player)
		identities[player] = nil
	end
	return service
end

local function newPlayer(userId)
	return { UserId = userId, Name = "P" .. userId }
end

local function newIdentityData(userId, patente, loadedAt)
	return {
		userId = userId,
		patente = patente,
		loadedAt = loadedAt or 1,
		groupRank = 0,
	}
end

local clock = { value = 0 }

local function newService()
	clock.value = 0
	local events = newEvents()
	local identity = newIdentity()
	PermissionService = PermissionModule.new({
		identity = identity,
		events = events,
		types = Types,
		policy = Policy,
		clock = function()
			return clock.value
		end,
	})
	return events, identity
end

local function setup()
	local events, identity = newService()
	PermissionService:Start()
	return events, identity
end

-- ===== Testes =====

H:test("PERM-01 civil nao tem admin e recebe DENIED", function()
	local _, identity = setup()
	local player = newPlayer(101)
	identity:Set(player, newIdentityData(101, "[C]"))

	Harness.falsy(PermissionService:Has(player, "admin.commands"))
	local ok, code = PermissionService:Check(player, "admin.commands")
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
end)

H:test("PERM-02 admin canonico tem admin.commands mesmo sendo civil", function()
	local _, identity = setup()
	local player = newPlayer(416122579)
	identity:Set(player, newIdentityData(416122579, "[C]"))

	Harness.truthy(PermissionService:Has(player, "admin.commands"))
	Harness.truthy(PermissionService:IsAdmin(player))
	Harness.equal(PermissionService:GetRole(player), "staff")
end)

H:test("PERM-03 permissoes por patente (segurar/prender/torres)", function()
	local _, identity = setup()
	local sargento = newPlayer(201)
	local aspirante = newPlayer(202)
	identity:Set(sargento, newIdentityData(201, "[1° Sgt]"))
	identity:Set(aspirante, newIdentityData(202, "[Asp]"))

	Harness.truthy(PermissionService:Has(sargento, "world.segurar"))
	Harness.falsy(PermissionService:Has(sargento, "world.prisonar"))

	Harness.truthy(PermissionService:Has(aspirante, "world.prisonar"))
	Harness.truthy(PermissionService:Has(aspirante, "world.torres"))
end)

H:test("PERM-04 permissao desconhecida e jogador nao carregado", function()
	local _, identity = setup()
	local player = newPlayer(301)
	identity:Set(player, newIdentityData(301, "[C]"))

	local ok, code = PermissionService:Check(player, "nao.existe")
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_PERMISSION")

	local offline = newPlayer(302)
	local ok2, code2 = PermissionService:Check(offline, "admin.commands")
	Harness.falsy(ok2)
	Harness.equal(code2, "NOT_LOADED")
	Harness.falsy(PermissionService:Has(offline, "admin.commands"))
end)

H:test("PERM-05 Require emite negacao sem instancia de Player", function()
	local events, identity = setup()
	local player = newPlayer(401)
	identity:Set(player, newIdentityData(401, "[C]"))

	Harness.falsy(PermissionService:Require(player, "admin.commands"))
	local payload = events:Last("Permission.Denied")
	Harness.truthy(payload, "evento emitido")
	Harness.equal(payload.userId, 401)
	Harness.equal(payload.permission, "admin.commands")
	Harness.equal(payload.player, nil)
end)

H:test("PERM-06 grant, revoke e expiracao", function()
	local _, identity = setup()
	local player = newPlayer(501)
	identity:Set(player, newIdentityData(501, "[C]"))

	Harness.falsy(PermissionService:Has(player, "admin.commands"))
	local ok = PermissionService:Grant(player, "admin.commands", nil, "Teste")
	Harness.truthy(ok)
	Harness.truthy(PermissionService:Has(player, "admin.commands"))

	local revoked = PermissionService:Revoke(player, "admin.commands", "Teste")
	Harness.truthy(revoked)
	Harness.falsy(PermissionService:Has(player, "admin.commands"))

	PermissionService:Grant(player, "admin.commands", 1, "Teste")
	Harness.truthy(PermissionService:Has(player, "admin.commands"))
	clock.value = 2
	Harness.falsy(PermissionService:Has(player, "admin.commands"), "expirado")
end)

H:test("PERM-07 grant exige ator autorizado", function()
	local _, identity = setup()
	local admin = newPlayer(416122579)
	local civil = newPlayer(601)
	identity:Set(admin, newIdentityData(416122579, "[C]"))
	identity:Set(civil, newIdentityData(601, "[C]"))

	local ok, code = PermissionService:Grant(civil, "admin.commands", nil, "Teste", civil)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	local ok2 = PermissionService:Grant(civil, "admin.commands", nil, "Teste", admin)
	Harness.truthy(ok2)
end)

H:test("PERM-08 Outranks respeita a hierarquia", function()
	local _, identity = setup()
	local cmdt = newPlayer(701)
	local soldado = newPlayer(702)
	local cabo = newPlayer(703)
	local igual = newPlayer(704)
	identity:Set(cmdt, newIdentityData(701, "[Cmdt]"))
	identity:Set(soldado, newIdentityData(702, "[Sd]"))
	identity:Set(cabo, newIdentityData(703, "[Cb]"))
	identity:Set(igual, newIdentityData(704, "[Sd]"))

	Harness.truthy(PermissionService:Outranks(cmdt, soldado))
	Harness.falsy(PermissionService:Outranks(soldado, cabo))
	Harness.falsy(PermissionService:Outranks(soldado, igual), "mesmo nivel")
	Harness.falsy(PermissionService:Outranks(soldado, soldado), "mesmo jogador")
end)

H:test("PERM-09 snapshot e imutavel e nao vaza a Policy", function()
	local _, identity = setup()
	local player = newPlayer(801)
	identity:Set(player, newIdentityData(801, "[Asp]"))

	local snapshot = PermissionService:GetSnapshot(player)
	Harness.equal(snapshot.role, "oficial")
	Harness.equal(snapshot.level, 9)
	Harness.equal(snapshot.Roles, nil)
	Harness.equal(snapshot.AdminUserIds, nil)
	Harness.throws(function()
		snapshot.permissions.admin = true
	end)
end)

H:test("PERM-10 OnChanged dispara e Disconnect para", function()
	local _, identity = setup()
	local player = newPlayer(901)
	identity:Set(player, newIdentityData(901, "[C]"))

	local calls = 0
	local connection = PermissionService:OnChanged(player, function()
		calls += 1
	end)
	PermissionService:Grant(player, "admin.commands", nil, "Teste")
	Harness.equal(calls, 1)
	connection:Disconnect()
	PermissionService:Revoke(player, "admin.commands", "Teste")
	Harness.equal(calls, 1)
end)

H:test("PERM-11 evento de identidade invalida snapshot e emite Changed", function()
	local events, identity = setup()
	local player = newPlayer(1001)
	local data = newIdentityData(1001, "[C]")
	identity:Set(player, data)
	Harness.falsy(PermissionService:Has(player, "world.prisonar"))

	-- muda a patente SEM mudar loadedAt: so o evento pode invalidar
	data.patente = "[Asp]"
	local before = events:Count("Permission.Changed")
	events:Fire("Identity.TeamChanged", { userId = 1001 })

	Harness.truthy(PermissionService:Has(player, "world.prisonar"))
	Harness.truthy(events:Count("Permission.Changed") > before)
end)

H:test("PERM-12 performance de Has com cache", function()
	local _, identity = setup()
	local player = newPlayer(1101)
	identity:Set(player, newIdentityData(1101, "[Cap]"))
	PermissionService:Has(player, "admin.commands") -- aquece o snapshot

	local start = os.clock()
	for _ = 1, 100000 do
		PermissionService:Has(player, "admin.commands")
	end
	local elapsed = (os.clock() - start) * 1000
	print(("      Has x100000: %.2f ms"):format(elapsed))
	Harness.truthy(elapsed < 500, "meta de contrato < 50 ms; limite do teste 500 ms")
end)

H:test("PERM-13 new valida dependencias", function()
	Harness.throws(function()
		PermissionModule.new({})
	end, "deps.identity")
end)

H:test("PERM-14 sobreposicao de divisao respeita a hierarquia", function()
	local _, identity = setup()

	local civil = newPlayer(1202)
	identity:Set(civil, newIdentityData(1202, "[C]"))
	Harness.falsy(PermissionService:Has(civil, "ops.access"), "civil nao acessa o Centro")

	local cie = newPlayer(1201)
	local cieData = newIdentityData(1201, "[Sd]") -- nivel 3
	cieData.division = "[CIE]"
	identity:Set(cie, cieData)
	Harness.truthy(PermissionService:Has(cie, "ops.map.restricted"), "CIE ve zona restrita")
	Harness.falsy(PermissionService:Has(cie, "ops.stats"), "CIE soldado sem estatisticas")
	Harness.falsy(PermissionService:Has(cie, "ops.admin"), "CIE soldado sem admin")

	local pe = newPlayer(1203)
	local peData = newIdentityData(1203, "[1° Sgt]") -- nivel 7
	peData.division = "[PE]"
	identity:Set(pe, peData)
	Harness.truthy(PermissionService:Has(pe, "ops.roster.detail"), "PE ve detalhe do efetivo")
	Harness.falsy(PermissionService:Has(pe, "ops.map.restricted"), "PE nao herda CIE")
end)

H:test("PERM-15 DefinePermission/DefineRole em boot", function()
	local _, identity = newService()

	local ok = PermissionService:DefinePermission("custom.tool", "Ferramenta customizada")
	Harness.truthy(ok)
	local duplicate, duplicateCode = PermissionService:DefinePermission("custom.tool")
	Harness.falsy(duplicate)
	Harness.equal(duplicateCode, "DUPLICATE")

	local roleOk = PermissionService:DefineRole("civil", { permissions = { "custom.tool" } })
	Harness.truthy(roleOk)

	PermissionService:Start()
	local player = newPlayer(1301)
	identity:Set(player, newIdentityData(1301, "[C]"))
	Harness.truthy(PermissionService:Has(player, "custom.tool"))
end)

H:test("PERM-16 DefineRole valida permissao e heranca", function()
	newService()

	local ok, code = PermissionService:DefineRole("custom.role", { permissions = { "nao.existe" } })
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_PERMISSION")

	local ok2, code2 = PermissionService:DefineRole("custom.role", { inherits = { "nao.existe" } })
	Harness.falsy(ok2)
	Harness.equal(code2, "INVALID_ARG")

	Harness.truthy(PermissionService:DefinePermission("custom.base"))
	Harness.truthy(PermissionService:DefineRole("custom.base.role", { permissions = { "custom.base" } }))
	Harness.truthy(PermissionService:DefineRole("custom.child", { inherits = { "custom.base.role" } }))
end)

H:test("PERM-17 Define* depois do Start e recusado", function()
	setup()

	local ok, code = PermissionService:DefinePermission("late.permission")
	Harness.falsy(ok)
	Harness.equal(code, "ALREADY_STARTED")

	local ok2, code2 = PermissionService:DefineRole("late.role", {})
	Harness.falsy(ok2)
	Harness.equal(code2, "ALREADY_STARTED")
end)

H:finish()
