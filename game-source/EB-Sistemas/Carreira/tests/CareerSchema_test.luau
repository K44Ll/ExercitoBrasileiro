-- Testes do CareerSchema: defaults, normalize, validate, migracoes e escada.
local Harness = require("./harness")
local CareerSchema = require("../src/CareerSchema")

local H = Harness.new("Schema")

H:test("defaults validos e versao atual", function()
	local value = CareerSchema.Defaults()
	Harness.equal(value.schemaVersion, CareerSchema.VERSION)
	Harness.equal(CareerSchema.VERSION, 2)
	Harness.truthy(CareerSchema.Validate(value))
	Harness.equal(#value.history, 0)
	Harness.equal(value.lastSeq, 0)
end)

H:test("normalize preenche campos, sobe lastSeq e copia em profundidade", function()
	local source = {
		rank = { current = "[Sd]" },
		history = {
			{ seq = 3, id = "history-3", at = 10, kind = "promotion", toRank = "[Cb]" },
		},
		counters = { promotions = 1 },
	}
	local state = CareerSchema.Normalize(source)
	Harness.equal(state.schemaVersion, 2)
	Harness.equal(state.rank.current, "[Sd]")
	Harness.equal(state.lastSeq, 3, "lastSeq sobe para o maior seq")
	Harness.equal(state.counters.promotions, 1)
	Harness.equal(state.counters.warnings, 0, "contador ausente volta ao default")

	state.history[1].toRank = "[Cap]"
	Harness.equal(source.history[1].toRank, "[Cb]", "normalize nao compartilha tabelas")
	Harness.equal(state.rank, state.rank, "referencia estavel")
	Harness.falsy(state == source, "objeto novo")
end)

H:test("normalize de lixo devolve defaults", function()
	local state = CareerSchema.Normalize("nada")
	Harness.truthy(CareerSchema.Validate(state))
end)

H:test("validate rejeita versao, registro invalido e lista com buraco", function()
	local good = CareerSchema.Defaults()
	Harness.truthy(CareerSchema.Validate(good))

	local wrongVersion = CareerSchema.Defaults()
	wrongVersion.schemaVersion = 99
	local ok, why = CareerSchema.Validate(wrongVersion)
	Harness.falsy(ok)
	Harness.equal(why, "schemaVersion")

	local badRecord = CareerSchema.Defaults()
	badRecord.history[1] = { seq = 1, id = "history-1", at = 0, kind = "inventado", toRank = "[Sd]" }
	local ok2, why2 = CareerSchema.Validate(badRecord)
	Harness.falsy(ok2)
	Harness.equal(why2, "history[1]")

	local hole = CareerSchema.Defaults()
	hole.activity[1] = { seq = 2, id = "activity-2", at = 0, type = "servico" }
	hole.activity[3] = { seq = 3, id = "activity-3", at = 0, type = "servico" }
	Harness.falsy(CareerSchema.Validate(hole), "lista com buraco e rejeitada")
end)

H:test("migracao v0 importa fixture legado de patente/divisao", function()
	local state = CareerSchema.Migrate({ patente = "[Sd]", divisao = "[PE]" }, 0)
	Harness.equal(state.rank.current, "[Sd]")
	Harness.equal(state.unit.current, "[PE]")
	Harness.equal(state.migratedFrom, 0)
	Harness.truthy(CareerSchema.Validate(state))
end)

H:test("migracao v0 sem dados nao inventa patente", function()
	local state = CareerSchema.Migrate(nil, 0)
	Harness.equal(state.rank.current, nil)
	Harness.truthy(CareerSchema.Validate(state))
end)

H:test("migracao v1 -> v2 preserva promocoes e advertencias", function()
	local old = {
		rank = "[Cb]",
		promotions = {
			{ rank = "[Sd]", at = 100, by = 42 },
			{ rank = "[Cb]", at = 200 },
		},
		warnings = {
			{ reason = "Atraso", at = 150, by = 7 },
		},
	}
	local state = CareerSchema.Migrate(old, 1)
	Harness.equal(state.rank.current, "[Cb]")
	Harness.equal(state.rank.since, 200)
	Harness.equal(#state.history, 2)
	Harness.equal(state.history[1].toRank, "[Sd]")
	Harness.equal(state.history[1].actorUid, 42)
	Harness.equal(state.history[2].kind, "promotion")
	Harness.equal(#state.warnings, 1)
	Harness.equal(state.warnings[1].severity, "advertencia")
	Harness.equal(state.warnings[1].reason, "Atraso")
	Harness.equal(state.lastSeq, 3)
	Harness.equal(state.migratedFrom, 1)
	Harness.truthy(CareerSchema.Validate(state))
end)

H:test("migrate de versao futura apenas normaliza", function()
	local future = CareerSchema.Defaults()
	future.rank.current = "[Cap]"
	local state = CareerSchema.Migrate(future, 2)
	Harness.equal(state.rank.current, "[Cap]")
end)

H:test("escada de patente: indice e classificacao", function()
	Harness.equal(CareerSchema.RankIndex("[C]"), 1)
	Harness.equal(CareerSchema.RankIndex("[Cmdt]"), 20)
	Harness.equal(CareerSchema.RankIndex("[Sd]"), 3)
	Harness.equal(CareerSchema.RankIndex("General"), nil)
	Harness.equal(CareerSchema.RankIndex(nil), nil)

	Harness.equal(CareerSchema.ClassifyRank("[Sd]", "[Cb]"), "promotion")
	Harness.equal(CareerSchema.ClassifyRank("[Cap]", "[Sd]"), "demotion")
	Harness.equal(CareerSchema.ClassifyRank("[Sd]", "[Sd]"), "same")
	Harness.equal(CareerSchema.ClassifyRank("Xd", "[Sd]"), "correction")
	Harness.equal(CareerSchema.ClassifyRank("[Sd]", "Xd"), "correction")

	local custom = { "A", "B", "C" }
	Harness.equal(CareerSchema.RankIndex("B", custom), 2)
	Harness.equal(CareerSchema.ClassifyRank("A", "C", custom), "promotion")
end)

H:test("namespace spec expoe version/default/migrate/validate", function()
	local spec = CareerSchema.NamespaceSpec()
	Harness.equal(spec.version, CareerSchema.VERSION)
	Harness.equal(type(spec.migrate), "function")
	Harness.equal(type(spec.validate), "function")
	Harness.truthy(spec.validate(spec.default))
	Harness.equal(CareerSchema.Namespaces.Career, "career")
	Harness.equal(CareerSchema.Namespaces.Archive, "EBCareerArchive_v1")
end)

H:test("helpers: texto, id e copia", function()
	Harness.equal(CareerSchema.CleanText("  ola  "), "ola")
	Harness.equal(CareerSchema.CleanText("   "), nil)
	Harness.equal(CareerSchema.CleanText(nil), nil)
	Harness.equal(CareerSchema.CleanText("abcdef", 3), "abc")
	Harness.truthy(CareerSchema.IsId("curso.tiro-01"))
	Harness.falsy(CareerSchema.IsId("com espaco"))
	Harness.falsy(CareerSchema.IsId(""))
	Harness.falsy(CareerSchema.IsId(123))
	local original = { nested = { value = 1 } }
	local copy = CareerSchema.Copy(original)
	copy.nested.value = 2
	Harness.equal(original.nested.value, 1)
end)

H:finish()
