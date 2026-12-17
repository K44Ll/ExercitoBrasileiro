-- Testes do GarageService: frota, armazenamento, retirada/devolucao,
-- divisao, cooldown, devolucao a forca, historico e falhas.
local Harness = require("./harness")
local Fakes = require("./fakes")
local GarageSchema = require("../src/GarageSchema")
local GarageService = require("../src/GarageService")

local H = Harness.new("Garage")

local ACTOR = Fakes.player(1, "ChefeGaragem")
local DRIVER = Fakes.player(2, "Motorista")
local THIRD = Fakes.player(3, "OutroMotorista")
local OUTSIDER = Fakes.player(4, "ForaDivisao")
local LOW = Fakes.player(5, "Recruta")

local function vehicleSpec(overrides)
	local spec = {
		id = "VE-1",
		name = "Viatura PE 1",
		division = "[PE]",
		class = "leve",
		seats = 4,
		levelMin = 3,
		slot = "G-01",
		zone = "garagem",
		plate = "EB-0001",
	}
	if overrides then
		for key, value in pairs(overrides) do
			spec[key] = value
		end
	end
	return spec
end

local function makeWorld(options)
	options = options or {}
	GarageService.Reset()

	local clock = Fakes.clock()
	local events = Fakes.eventSink()
	local audit = Fakes.audit()
	local permissions = Fakes.permission()
	local identity = Fakes.identity()
	local data = Fakes.data()
	data:RegisterNamespace(GarageSchema.Namespaces.Garage, GarageSchema.NamespaceSpec())
	for _, player in ipairs({ ACTOR, DRIVER, THIRD, OUTSIDER, LOW }) do
		data:Load(player)
	end
	identity:Set(ACTOR, { division = "[PE]" })
	identity:Set(DRIVER, { division = "[PE]" })
	identity:Set(THIRD, { division = "[PE]" })
	identity:Set(OUTSIDER, { division = "[FE]" })
	identity:Set(LOW, { division = "[PE]" })

	local store = Fakes.store()
	if options.storeSeed then
		for key, value in pairs(options.storeSeed) do
			store.rows[key] = Fakes.deepCopy(value)
		end
	end

	local idSeq = 0
	GarageService.Init({
		data = data,
		permissions = permissions,
		schema = GarageSchema,
		identity = identity,
		store = if options.store == false then nil else store,
		audit = audit,
		events = events,
		clock = clock.now,
		logger = function() end,
		resolvePlayer = Fakes.resolver(options.resolved or { ACTOR, DRIVER, THIRD, OUTSIDER, LOW }),
		config = options.config,
	})
	GarageService.Start()

	return {
		service = GarageService,
		clock = clock,
		events = events,
		audit = audit,
		permissions = permissions,
		identity = identity,
		data = data,
		store = store,
	}
end

local function grantAll(w)
	for _, permission in ipairs({
		"garage.access",
		"garage.drive",
		"garage.requisition",
		"garage.manage",
		"garage.history.others",
	}) do
		w.permissions:Allow(permission)
	end
	w.permissions:SetLevel(ACTOR, 16)
	w.permissions:SetLevel(DRIVER, 5)
	w.permissions:SetLevel(THIRD, 5)
	w.permissions:SetLevel(OUTSIDER, 5)
	w.permissions:SetLevel(LOW, 1)
end

-- ===== Frota =====

H:test("cadastrar viatura: store, evento, auditoria e consulta", function()
	local w = makeWorld()
	grantAll(w)

	local ok, code, vehicle = w.service:RegisterVehicle(ACTOR, vehicleSpec())
	Harness.truthy(ok, code)
	Harness.equal(vehicle.id, "VE-1")
	Harness.equal(vehicle.status, "available")
	Harness.equal(vehicle.version, 1)
	Harness.equal(w.store.rows.vehicles["VE-1"].name, "Viatura PE 1")
	Harness.equal(#w.events:Of("Garage.VehicleRegistered"), 1)
	Harness.equal(w.audit.records[1].type, "garage.vehicle.register")

	local view = w.service:GetVehicle(ACTOR, "VE-1")
	Harness.truthy(view)
	Harness.equal(view.available, true)
	Harness.falsy(view.inUse)
end)

H:test("cadastrar viatura: sem permissao, duplicada, vaga ocupada e limite", function()
	local w = makeWorld({ config = { Limits = { vehicles = 1 } } })

	local okDenied, codeDenied = w.service:RegisterVehicle(ACTOR, vehicleSpec())
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")

	grantAll(w)
	Harness.truthy(w.service:RegisterVehicle(ACTOR, vehicleSpec()))
	local okDup, codeDup = w.service:RegisterVehicle(ACTOR, vehicleSpec())
	Harness.falsy(okDup)
	Harness.equal(codeDup, "DUPLICATE")

	local okSlot, codeSlot = w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-2" }))
	Harness.falsy(okSlot)
	Harness.equal(codeSlot, "SLOT_TAKEN")

	local okLimit, codeLimit = w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-3", slot = "G-03" }))
	Harness.falsy(okLimit)
	Harness.equal(codeLimit, "LIMIT_REACHED")

	local okInvalid = w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-4", slot = "G-04", seats = 0 }))
	Harness.falsy(okInvalid)
end)

H:test("atualizar viatura: versao sobe e campos nao mexidos sao preservados", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())

	local ok, code, updated = w.service:UpdateVehicle(ACTOR, "VE-1", { name = "Viatura PE Renomeada", levelMin = 5 })
	Harness.truthy(ok, code)
	Harness.equal(updated.name, "Viatura PE Renomeada")
	Harness.equal(updated.levelMin, 5)
	Harness.equal(updated.version, 2)
	Harness.equal(updated.seats, 4)

	local okMissing, codeMissing = w.service:UpdateVehicle(ACTOR, "VE-9", { name = "X" })
	Harness.falsy(okMissing)
	Harness.equal(codeMissing, "NOT_FOUND")

	local okInvalid, codeInvalid = w.service:UpdateVehicle(ACTOR, "VE-1", { seats = 99 })
	Harness.falsy(okInvalid)
	Harness.equal(codeInvalid, "INVALID_ARG")
end)

H:test("status e armazenamento: muda status, move vaga e bloqueia em uso", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-2", slot = "G-02" }))

	local ok, _, maintenance = w.service:SetVehicleStatus(ACTOR, "VE-1", "maintenance", "Revisao")
	Harness.truthy(ok)
	Harness.equal(maintenance.status, "maintenance")
	Harness.equal(#w.events:Of("Garage.VehicleStatusChanged"), 1)

	local okMove, _, moved = w.service:MoveVehicle(ACTOR, "VE-1", "G-05", "galpao")
	Harness.truthy(okMove)
	Harness.equal(moved.slot, "G-05")
	Harness.equal(moved.zone, "galpao")
	Harness.equal(#w.events:Of("Garage.VehicleStored"), 1)

	local okTaken, codeTaken = w.service:MoveVehicle(ACTOR, "VE-1", "G-02")
	Harness.falsy(okTaken)
	Harness.equal(codeTaken, "SLOT_TAKEN")

	w.service:SetVehicleStatus(ACTOR, "VE-1", "available")
	w.service:CheckOut(DRIVER, "VE-1")
	local okBusy, codeBusy = w.service:SetVehicleStatus(ACTOR, "VE-1", "maintenance")
	Harness.falsy(okBusy)
	Harness.equal(codeBusy, "VEHICLE_IN_USE")
	local okMoveBusy, codeMoveBusy = w.service:MoveVehicle(ACTOR, "VE-1", "G-06")
	Harness.falsy(okMoveBusy)
	Harness.equal(codeMoveBusy, "VEHICLE_IN_USE")
	local okUpdateBusy, codeUpdateBusy = w.service:UpdateVehicle(ACTOR, "VE-1", { name = "X" })
	Harness.falsy(okUpdateBusy)
	Harness.equal(codeUpdateBusy, "VEHICLE_IN_USE")
end)

-- ===== Retirada =====

H:test("retirar: sucesso, evento, auditoria e visao da viatura", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())

	local ok, code, use = w.service:CheckOut(DRIVER, "VE-1", { note = "Patrulha" })
	Harness.truthy(ok, code)
	Harness.equal(use.status, "active")
	Harness.equal(use.userId, DRIVER.UserId)
	Harness.equal(use.vehicleName, "Viatura PE 1")
	Harness.equal(#w.events:Of("Garage.CheckedOut"), 1)
	Harness.equal(w.audit.records[#w.audit.records].type, "garage.use.checkout")

	local own = w.service:GetActiveUse(DRIVER)
	Harness.truthy(own)
	Harness.falsy(own.overdue)
	local view = w.service:GetVehicle(DRIVER, "VE-1")
	Harness.equal(view.inUse, true)
	Harness.equal(view.available, false)
	Harness.equal(view.inUseBy.userId, DRIVER.UserId)
end)

H:test("retirar: permissao, nivel, divisao e requisicao", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())

	local okLevel, codeLevel = w.service:CheckOut(LOW, "VE-1")
	Harness.falsy(okLevel)
	Harness.equal(codeLevel, "LEVEL_REQUIRED")

	w.permissions:Revoke("garage.requisition")
	local okDivision, codeDivision = w.service:CheckOut(OUTSIDER, "VE-1")
	Harness.falsy(okDivision)
	Harness.equal(codeDivision, "DIVISION_REQUIRED")

	w.permissions:Allow("garage.requisition")
	local okReq, codeReq = w.service:CheckOut(OUTSIDER, "VE-1")
	Harness.truthy(okReq, codeReq)

	w.permissions:Revoke("garage.drive")
	local okDenied, codeDenied = w.service:CheckOut(THIRD, "VE-1")
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")
end)

H:test("retirar: viatura indisponivel, em uso, jogador em uso e cooldown", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-2", slot = "G-02" }))

	w.service:SetVehicleStatus(ACTOR, "VE-1", "maintenance")
	local okUnavailable, codeUnavailable = w.service:CheckOut(DRIVER, "VE-1")
	Harness.falsy(okUnavailable)
	Harness.equal(codeUnavailable, "VEHICLE_UNAVAILABLE")
	w.service:SetVehicleStatus(ACTOR, "VE-1", "available")

	Harness.truthy(w.service:CheckOut(DRIVER, "VE-1"))
	local okVehicle, codeVehicle = w.service:CheckOut(THIRD, "VE-1")
	Harness.falsy(okVehicle)
	Harness.equal(codeVehicle, "VEHICLE_IN_USE")
	local okPlayer, codePlayer = w.service:CheckOut(DRIVER, "VE-2")
	Harness.falsy(okPlayer)
	Harness.equal(codePlayer, "ALREADY_IN_USE")

	w.service:CheckIn(DRIVER)
	local okCooldown, codeCooldown, detail = w.service:CheckOut(DRIVER, "VE-2")
	Harness.falsy(okCooldown)
	Harness.equal(codeCooldown, "COOLDOWN")
	Harness.equal(detail.retryIn, 30)

	w.clock.advance(31)
	Harness.truthy(w.service:CheckOut(DRIVER, "VE-2"))
end)

H:test("retirar: opId idempotente devolve a utilizacao original", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())

	local ok, _, first = w.service:CheckOut(DRIVER, "VE-1", { opId = "op-1" })
	Harness.truthy(ok)
	local okAgain, codeAgain, second = w.service:CheckOut(DRIVER, "VE-1", { opId = "op-1" })
	Harness.truthy(okAgain)
	Harness.equal(codeAgain, "DUPLICATE")
	Harness.equal(second.id, first.id)
end)

-- ===== Devolucao =====

H:test("devolver: perfil, store final e retry sem duplicar", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local _, _, use = w.service:CheckOut(DRIVER, "VE-1")
	w.clock.advance(90)

	local ok, code, final = w.service:CheckIn(DRIVER, nil, "Sem novidades")
	Harness.truthy(ok, code)
	Harness.equal(final.status, "returned")
	Harness.equal(final.returnedByUid, DRIVER.UserId)
	Harness.equal(final.note, "Sem novidades")
	Harness.equal(#w.events:Of("Garage.Returned"), 1)
	Harness.equal(w.service:GetVehicle(DRIVER, "VE-1").available, true)

	local history = w.service:GetMyHistory(DRIVER)
	Harness.equal(#history, 1)
	Harness.equal(history[1].durationMin, 1)
	Harness.equal(w.service:GetSummary(DRIVER).completed, 1)

	local okAgain, codeAgain = w.service:CheckIn(DRIVER, use.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "INVALID_STATE")
end)

H:test("devolver: falha do store nao duplica a ficha no retry", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	w.service:CheckOut(DRIVER, "VE-1")

	w.store:FailNext("uses", 1)
	local ok, code = w.service:CheckIn(DRIVER)
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(#w.service:GetMyHistory(DRIVER), 1, "ficha gravada antes do store")

	local okRetry = w.service:CheckIn(DRIVER)
	Harness.truthy(okRetry)
	Harness.equal(#w.service:GetMyHistory(DRIVER), 1, "retry nao duplica")
	Harness.equal(w.service:GetSummary(DRIVER).completed, 1, "contador nao dobra")
end)

H:test("devolver: outro jogador exige gestao", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local _, _, use = w.service:CheckOut(DRIVER, "VE-1")

	w.permissions:Revoke("garage.manage")
	local okDenied, codeDenied = w.service:CheckIn(THIRD, use.id)
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")

	w.permissions:Allow("garage.manage")
	local ok = w.service:CheckIn(ACTOR, use.id)
	Harness.truthy(ok)
end)

-- ===== Devolucao a forca =====

H:test("devolver a forca: alvo online grava ficha", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local _, _, use = w.service:CheckOut(DRIVER, "VE-1")

	local ok, code, final = w.service:ForceReturn(ACTOR, use.id, "Abandonou a viatura")
	Harness.truthy(ok, code)
	Harness.equal(final.status, "force-returned")
	Harness.equal(final.reason, "Abandonou a viatura")
	Harness.equal(#w.events:Of("Garage.ForceReturned"), 1)
	Harness.equal(#w.service:GetMyHistory(DRIVER), 1)
end)

H:test("devolver a forca: alvo offline fica UNSYNCED e sincroniza depois", function()
	local w = makeWorld({ resolved = { ACTOR } })
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local _, _, use = w.service:CheckOut(DRIVER, "VE-1")

	local ok, code = w.service:ForceReturn(ACTOR, use.id)
	Harness.truthy(ok)
	Harness.equal(code, "UNSYNCED")
	Harness.equal(#w.events:Of("Garage.RecordUnsynced"), 1)
	Harness.equal(#w.service:GetMyHistory(DRIVER), 0)

	local okSync, _, synced = w.service:SyncProfile(DRIVER)
	Harness.truthy(okSync)
	Harness.equal(synced, 1)
	Harness.equal(#w.service:GetMyHistory(DRIVER), 1)

	local okAgain, _, syncedAgain = w.service:SyncProfile(DRIVER)
	Harness.truthy(okAgain)
	Harness.equal(syncedAgain, 0, "nada pendente")
end)

H:test("devolver a forca: sem permissao e estado invalido", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local _, _, use = w.service:CheckOut(DRIVER, "VE-1")
	w.service:CheckIn(DRIVER)

	local okState, codeState = w.service:ForceReturn(ACTOR, use.id)
	Harness.falsy(okState)
	Harness.equal(codeState, "INVALID_STATE")

	w.permissions:Revoke("garage.manage")
	local okDenied, codeDenied = w.service:ForceReturn(THIRD, use.id)
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")
end)

-- ===== Consulta =====

H:test("consulta: mascara de uso, historico e gestao", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	w.service:CheckOut(DRIVER, "VE-1")

	w.permissions:Revoke("garage.history.others")
	w.permissions:Revoke("garage.manage")
	local masked = w.service:GetVehicle(OUTSIDER, "VE-1")
	Harness.equal(masked.inUseBy.masked, true)
	Harness.equal(masked.inUseBy.name, nil)
	Harness.equal(#w.service:GetActiveUses(OUTSIDER), 0, "sem manage/history nao ve a fila")

	w.permissions:Allow("garage.history.others")
	w.permissions:Allow("garage.manage")
	local full = w.service:GetVehicle(ACTOR, "VE-1")
	Harness.equal(full.inUseBy.name, DRIVER.Name)
	Harness.equal(#w.service:GetActiveUses(ACTOR), 1)

	w.service:CheckIn(DRIVER)
	Harness.equal(#w.service:GetUseHistory(ACTOR), 1)
	Harness.equal(#w.service:GetMyHistory(DRIVER), 1)
	local useId = w.service:GetUseHistory(ACTOR)[1].id
	Harness.truthy(w.service:GetUse(ACTOR, useId))

	w.permissions:Revoke("garage.history.others")
	w.permissions:Revoke("garage.manage")
	Harness.equal(#w.service:GetUseHistory(OUTSIDER), 0)
	Harness.equal(w.service:GetUse(OUTSIDER, useId), nil, "uso alheio escondido")
end)

H:test("consulta: filtros de frota e viatura inexistente", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	w.service:RegisterVehicle(ACTOR, vehicleSpec({ id = "VE-2", slot = "G-02", division = "[FE]", class = "blindado" }))

	Harness.equal(#w.service:GetVehicles(ACTOR), 2)
	Harness.equal(#w.service:GetVehicles(ACTOR, { division = "[PE]" }), 1)
	Harness.equal(#w.service:GetVehicles(ACTOR, { class = "blindado" }), 1)
	Harness.equal(#w.service:GetVehicles(ACTOR, { availableOnly = true }), 2)
	Harness.equal(w.service:GetVehicle(ACTOR, "VE-9"), nil)
end)

H:test("payload congelado", function()
	local w = makeWorld()
	grantAll(w)
	w.service:RegisterVehicle(ACTOR, vehicleSpec())
	local vehicle = w.service:GetVehicle(ACTOR, "VE-1")
	local okWrite = pcall(function()
		vehicle.name = "Alterado"
	end)
	Harness.falsy(okWrite)
end)

H:test("carga do store descarta registros invalidos", function()
	local w = makeWorld({
		storeSeed = {
			vehicles = { ["VE-ruim"] = { id = "VE-ruim", name = "Sem o resto" } },
			uses = { ["US-ruim"] = { id = "US-ruim", status = "inventado" } },
		},
	})
	Harness.equal(w.service:GetVehicle(ACTOR, "VE-ruim"), nil)
	Harness.equal(#w.service:GetUseHistory(ACTOR), 0)
end)

H:test("Release limpa cooldown e emite evento", function()
	local w = makeWorld()
	w.service:Release(DRIVER)
	Harness.equal(#w.events:Of("Garage.Released"), 1)
	w.service:Release("nada")
	Harness.equal(#w.events:Of("Garage.Released"), 1)
end)

H:finish()
