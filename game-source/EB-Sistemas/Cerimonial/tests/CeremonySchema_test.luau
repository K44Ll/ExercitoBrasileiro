-- Testes do CeremonySchema: payload do militar, validacao e migracao.
local Harness = require("./harness")
local CeremonySchema = require("../src/CeremonySchema")

local H = Harness.new("CerSchema")

local function ceremonySpec(overrides)
	local spec = {
		id = "CR-1000-1",
		kind = "formatura",
		title = "Formatura do Curso Basico",
		description = "Turma 2026.",
		startsAt = 5000,
		durationMin = 60,
		location = "patio",
		audience = "tropa",
		status = "scheduled",
		organizerUserId = 1,
		organizerName = "Comando",
		graduates = {
			{ userId = 2, name = "Alvo", courseId = "curso.basico", classId = "TR-1" },
		},
		participants = {
			["2"] = { userId = 2, name = "Alvo", at = 1000, role = "formando" },
		},
		honors = {},
		createdAt = 1000,
	}
	if overrides then
		for key, value in pairs(overrides) do
			spec[key] = value
		end
	end
	return spec
end

H:test("defaults validos e versao atual", function()
	local state = CeremonySchema.Defaults()
	Harness.equal(state.schemaVersion, CeremonySchema.VERSION)
	Harness.equal(state.lastSeq, 0)
	local ok, why = CeremonySchema.Validate(state)
	Harness.truthy(ok, why)
end)

H:test("normalize preenche campos, sobe lastSeq e copia em profundidade", function()
	local raw = {
		schemaVersion = 99,
		honors = {
			{ seq = 7, id = "HON-1", ceremonyId = "CR-1", medalId = "medal.1", name = "Medalha",
				at = 10, byUid = 1, official = true },
		},
		counters = { honors = 1 },
	}
	local state = CeremonySchema.Normalize(raw)
	Harness.equal(state.schemaVersion, CeremonySchema.VERSION)
	Harness.equal(state.lastSeq, 7, "lastSeq sobe para o maior seq")
	Harness.equal(state.counters.honors, 1)
	Harness.equal(state.counters.ceremonies, 0, "contadores ausentes viram 0")
	state.honors[1].name = "Alterado"
	Harness.equal(raw.honors[1].name, "Medalha", "copia em profundidade")
end)

H:test("normalize de lixo devolve defaults", function()
	local state = CeremonySchema.Normalize("nada")
	Harness.equal(state.schemaVersion, CeremonySchema.VERSION)
	Harness.equal(#state.honors, 0)
end)

H:test("validate rejeita versao errada, registro invalido e lista com buraco", function()
	local bad = CeremonySchema.Defaults()
	bad.schemaVersion = 0
	Harness.falsy(CeremonySchema.Validate(bad))
	Harness.equal(select(2, CeremonySchema.Validate(bad)), "schemaVersion")

	local badHonor = CeremonySchema.Defaults()
	badHonor.honors = { { seq = 1, id = "HON-1", ceremonyId = "CR-1", medalId = "m", name = "M",
		at = 1, byUid = 1, official = "sim" } }
	Harness.falsy(CeremonySchema.Validate(badHonor), "official nao booleano")

	local hole = CeremonySchema.Defaults()
	hole.participations = { [2] = { seq = 2, id = "P-2", ceremonyId = "CR-1", kind = "formatura", role = "militar", at = 1 } }
	Harness.falsy(CeremonySchema.Validate(hole), "array com buraco")
end)

H:test("migracao v0 importa medalhas e cerimonias legadas", function()
	local state = CeremonySchema.Migrate({
		medalhas = {
			{ nome = "Medalha da Forca", at = 100, oficial = true },
			{ nome = "Medalha de Servico", at = 200 },
		},
		cerimonias = {
			{ nome = "Formatura 2025", tipo = "formatura", at = 90 },
			{ nome = "Posse", tipo = "inventado", at = 80 },
		},
	}, 0)
	Harness.equal(state.migratedFrom, 0)
	Harness.equal(#state.honors, 2)
	Harness.equal(state.honors[1].official, true)
	Harness.equal(state.honors[2].official, false)
	Harness.equal(state.honors[1].ceremonyId, "legacy")
	Harness.equal(#state.participations, 2)
	Harness.equal(state.participations[2].kind, "outro", "tipo desconhecido vira outro")
	Harness.equal(state.counters.honors, 2)
	Harness.equal(state.counters.ceremonies, 2)
	Harness.truthy(CeremonySchema.Validate(state))
end)

H:test("migrate de versao futura apenas normaliza", function()
	local state = CeremonySchema.Migrate({ schemaVersion = 5, counters = { honors = 3 } }, 5)
	Harness.equal(state.schemaVersion, CeremonySchema.VERSION)
	Harness.equal(state.counters.honors, 3)
	Harness.equal(state.migratedFrom, nil)
end)

H:test("helpers: texto, id, uid, enum e audiencia", function()
	Harness.equal(CeremonySchema.CleanText("  ola  ", 10), "ola")
	Harness.equal(CeremonySchema.CleanText("   ", 10), nil)
	Harness.equal(CeremonySchema.CleanText("abcdef", 3), "abc")
	Harness.truthy(CeremonySchema.IsId("curso.basico-1"))
	Harness.falsy(CeremonySchema.IsId("com espaco"))
	Harness.truthy(CeremonySchema.IsUid(0))
	Harness.falsy(CeremonySchema.IsUid(-1))
	Harness.truthy(CeremonySchema.IsEnum(CeremonySchema.Kinds, "formatura"))
	Harness.falsy(CeremonySchema.IsEnum(CeremonySchema.Kinds, "festa"))
	Harness.truthy(CeremonySchema.CanViewAudience("oficiais", 9))
	Harness.falsy(CeremonySchema.CanViewAudience("oficiais", 8))
	Harness.truthy(CeremonySchema.CanViewAudience("todos", 1))
end)

H:test("ValidateCeremony aceita cerimonia completa", function()
	local ok, why = CeremonySchema.ValidateCeremony(ceremonySpec())
	Harness.truthy(ok, why)
end)

H:test("ValidateCeremony rejeita tipo, audiencia e duplicatas", function()
	Harness.falsy(CeremonySchema.ValidateCeremony(ceremonySpec({ kind = "festa" })))
	Harness.falsy(CeremonySchema.ValidateCeremony(ceremonySpec({ audience = "clero" })))
	Harness.falsy(CeremonySchema.ValidateCeremony(ceremonySpec({ durationMin = 5 })))
	Harness.falsy(CeremonySchema.ValidateCeremony(ceremonySpec({
		participants = {
			["2"] = { userId = 3, name = "Errado", at = 1, role = "militar" },
		},
	})), "chave nao casa com userId")
	Harness.falsy(CeremonySchema.ValidateCeremony(ceremonySpec({
		honors = {
			{ id = "HON-1", userId = 2, name = "A", medalId = "m", medalName = "M", at = 1, byUid = 1, official = true },
			{ id = "HON-2", userId = 2, name = "A", medalId = "m", medalName = "M", at = 2, byUid = 1, official = true },
		},
	})), "mesma medalha para o mesmo militar")
end)

H:test("ValidateHistory aceita registro valido e rejeita audiencia/status", function()
	local record = {
		id = "HS-CR-1000-1", ceremonyId = "CR-1000-1", kind = "formatura",
		title = "Formatura", audience = "tropa", status = "finished",
		startsAt = 5000, at = 6000, participants = 2, honors = 1, graduates = 1,
		organizerUserId = 1,
	}
	local ok, why = CeremonySchema.ValidateHistory(record)
	Harness.truthy(ok, why)
	record.audience = "clero"
	Harness.falsy(CeremonySchema.ValidateHistory(record))
	record.audience = "tropa"
	record.status = "open"
	Harness.falsy(CeremonySchema.ValidateHistory(record))
end)

H:test("NamespaceSpec e catalogos expostos", function()
	local spec = CeremonySchema.NamespaceSpec()
	Harness.equal(spec.version, CeremonySchema.VERSION)
	Harness.truthy(type(spec.migrate) == "function")
	Harness.truthy(type(spec.validate) == "function")
	Harness.equal(CeremonySchema.Namespaces.Ceremony, "ceremony")
	Harness.equal(CeremonySchema.Namespaces.Store, "EBCeremony_v1")
	Harness.equal(CeremonySchema.Events.Scheduled, "Ceremony.Scheduled")
	Harness.truthy(CeremonySchema.Limits.participants > 0)
end)

H:finish()
