-- Testes do GarageSchema: perfil de utilizacao, frota, utilizacoes e migracao.
local Harness = require("./harness")
local GarageSchema = require("../src/GarageSchema")

local H = Harness.new("GarSchema")

local function vehicleSpec(overrides)
	local spec = {
		id = "VE-1",
		name = "Viatura PE 1",
		model = "modelo.viatura",
		division = "[PE]",
		allowedDivisions = { "[PE]", "[FE]" },
		class = "leve",
		seats = 4,
		levelMin = 3,
		status = "available",
		slot = "G-01",
		zone = "garagem",
		plate = "EB-0001",
		createdByUid = 1,
		createdAt = 1000,
		version = 1,
	}
	if overrides then
		for key, value in pairs(overrides) do
			spec[key] = value
		end
	end
	return spec
end

local function useSpec(overrides)
	local spec = {
		id = "US-1000-1",
		vehicleId = "VE-1",
		vehicleName = "Viatura PE 1",
		division = "[PE]",
		userId = 2,
		userName = "Motorista",
		startedAt = 1000,
		status = "active",
		authorizedByUid = 2,
	}
	if overrides then
		for key, value in pairs(overrides) do
			spec[key] = value
		end
	end
	return spec
end

H:test("defaults validos e versao atual", function()
	local state = GarageSchema.Defaults()
	Harness.equal(state.schemaVersion, GarageSchema.VERSION)
	Harness.equal(state.lastSeq, 0)
	local ok, why = GarageSchema.Validate(state)
	Harness.truthy(ok, why)
end)

H:test("normalize preenche, sobe lastSeq e copia em profundidade", function()
	local raw = {
		schemaVersion = 9,
		uses = {
			{ seq = 4, id = "US-1", vehicleId = "VE-1", vehicleName = "V", division = "[PE]",
				startedAt = 10, endedAt = 70, status = "returned", durationMin = 1 },
		},
		counters = { uses = 1 },
	}
	local state = GarageSchema.Normalize(raw)
	Harness.equal(state.schemaVersion, GarageSchema.VERSION)
	Harness.equal(state.lastSeq, 4)
	Harness.equal(state.counters.uses, 1)
	Harness.equal(state.counters.completed, 0, "contador ausente vira 0")
	state.uses[1].vehicleName = "Alterado"
	Harness.equal(raw.uses[1].vehicleName, "V", "copia em profundidade")
end)

H:test("normalize de lixo devolve defaults", function()
	local state = GarageSchema.Normalize(42)
	Harness.equal(state.schemaVersion, GarageSchema.VERSION)
	Harness.equal(#state.uses, 0)
end)

H:test("validate rejeita versao, registro invalido e lista com buraco", function()
	local bad = GarageSchema.Defaults()
	bad.schemaVersion = 0
	Harness.falsy(GarageSchema.Validate(bad))

	local invalidUse = GarageSchema.Defaults()
	invalidUse.uses = {
		{ seq = 1, id = "US-1", vehicleId = "VE-1", vehicleName = "V", division = "[PE]",
			startedAt = 10, endedAt = 5, status = "returned" },
	}
	Harness.falsy(GarageSchema.Validate(invalidUse), "fim antes do inicio")

	local hole = GarageSchema.Defaults()
	hole.uses = { [2] = { seq = 2, id = "US-2", vehicleId = "VE-1", vehicleName = "V", division = "[PE]",
		startedAt = 10, endedAt = 20, status = "returned" } }
	Harness.falsy(GarageSchema.Validate(hole), "array com buraco")
end)

H:test("migracao v0 importa usos legados", function()
	local state = GarageSchema.Migrate({
		usos = {
			{ viatura = "VE-1", nome = "Viatura 1", inicio = 100, fim = 160, divisao = "[PE]" },
			{ viatura = "VE-2", nome = "Viatura 2", inicio = 200, status = "abandoned" },
			{ viatura = "com espaco", nome = "Invalida" },
		},
	}, 0)
	Harness.equal(state.migratedFrom, 0)
	Harness.equal(#state.uses, 2, "id invalido descartado")
	Harness.equal(state.uses[1].durationMin, 1)
	Harness.equal(state.uses[2].status, "abandoned")
	Harness.equal(state.counters.uses, 2)
	Harness.equal(state.counters.abandoned, 1)
	Harness.equal(state.counters.completed, 1)
	Harness.truthy(GarageSchema.Validate(state))
end)

H:test("migrate de versao futura apenas normaliza", function()
	local state = GarageSchema.Migrate({ schemaVersion = 7, counters = { uses = 2 } }, 7)
	Harness.equal(state.schemaVersion, GarageSchema.VERSION)
	Harness.equal(state.counters.uses, 2)
	Harness.equal(state.migratedFrom, nil)
end)

H:test("helpers: texto, id, uid, enum e atraso", function()
	Harness.equal(GarageSchema.CleanText("  x  ", 5), "x")
	Harness.equal(GarageSchema.CleanText("   ", 5), nil)
	Harness.truthy(GarageSchema.IsId("G-01"))
	Harness.falsy(GarageSchema.IsId("G 01"))
	Harness.truthy(GarageSchema.IsUid(3))
	Harness.falsy(GarageSchema.IsUid(-3))
	Harness.truthy(GarageSchema.IsEnum(GarageSchema.Classes, "blindado"))
	Harness.falsy(GarageSchema.IsEnum(GarageSchema.Classes, "espacial"))
	Harness.truthy(GarageSchema.IsOverdue({ status = "active", startedAt = 0 }, 121 * 60, 120))
	Harness.falsy(GarageSchema.IsOverdue({ status = "active", startedAt = 0 }, 100 * 60, 120))
	Harness.falsy(GarageSchema.IsOverdue({ status = "returned", startedAt = 0 }, 1000 * 60, 120))
end)

H:test("ValidateVehicle aceita viatura completa", function()
	local ok, why = GarageSchema.ValidateVehicle(vehicleSpec())
	Harness.truthy(ok, why)
end)

H:test("ValidateVehicle rejeita classe, assentos, slot e divisoes repetidas", function()
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ class = "espacial" })))
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ seats = 0 })))
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ seats = 31 })))
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ slot = "G 01" })))
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ allowedDivisions = { "[PE]", "[PE]" } })))
	Harness.falsy(GarageSchema.ValidateVehicle(vehicleSpec({ levelMin = 0 })))
end)

H:test("ValidateUse: ativa sem fim, final com fim e kilometragem", function()
	local okActive, whyActive = GarageSchema.ValidateUse(useSpec())
	Harness.truthy(okActive, whyActive)

	local okFinal, whyFinal = GarageSchema.ValidateUse(useSpec({ status = "returned", endsAt = 1100 }))
	Harness.truthy(okFinal, whyFinal)

	Harness.falsy(GarageSchema.ValidateUse(useSpec({ endsAt = 1100 })), "ativa com endsAt")
	Harness.falsy(GarageSchema.ValidateUse(useSpec({ status = "returned" })), "final sem endsAt")
	Harness.falsy(GarageSchema.ValidateUse(useSpec({ status = "returned", endsAt = 900 })), "fim antes do inicio")
	Harness.falsy(GarageSchema.ValidateUse(useSpec({ status = "returned", endsAt = 1100, mileageStart = 100, mileageEnd = 50 })))
	Harness.falsy(GarageSchema.ValidateUse(useSpec({ status = "inventado" })))
end)

H:test("NamespaceSpec e catalogos expostos", function()
	local spec = GarageSchema.NamespaceSpec()
	Harness.equal(spec.version, GarageSchema.VERSION)
	Harness.truthy(type(spec.migrate) == "function")
	Harness.truthy(type(spec.validate) == "function")
	Harness.equal(GarageSchema.Namespaces.Garage, "garage")
	Harness.equal(GarageSchema.Namespaces.Store, "EBGarage_v1")
	Harness.equal(GarageSchema.Events.CheckedOut, "Garage.CheckedOut")
	Harness.truthy(GarageSchema.Limits.vehicles > 0)
end)

H:finish()
