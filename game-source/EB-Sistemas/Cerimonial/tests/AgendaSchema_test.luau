-- Testes do AgendaSchema: marcas de leitura, entradas, comunicados e migracao.
local Harness = require("./harness")
local AgendaSchema = require("../src/AgendaSchema")

local H = Harness.new("AgSchema")

local function entrySpec(overrides)
	local spec = {
		id = "AG-1000-1",
		kind = "evento",
		title = "Formatura Geral",
		description = "No patio, farda de gala.",
		startsAt = 5000,
		durationMin = 60,
		audience = "tropa",
		priority = "important",
		status = "scheduled",
		pinned = false,
		zoneId = "patio",
		refs = { ceremonyId = "CR-1000-1" },
		authorUserId = 1,
		authorName = "Comando",
		createdAt = 1000,
		rsvps = { ["2"] = "yes", ["3"] = "maybe" },
	}
	if overrides then
		for key, value in pairs(overrides) do
			spec[key] = value
		end
	end
	return spec
end

local function noticeSpec(overrides)
	local spec = {
		id = "NO-1000-1",
		title = "Ordem do dia",
		body = "Apresentar no patio as 18h.",
		priority = "urgent",
		audience = "todos",
		pinned = true,
		expiresAt = 9000,
		authorUserId = 1,
		authorName = "Comando",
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
	local state = AgendaSchema.Defaults()
	Harness.equal(state.schemaVersion, AgendaSchema.VERSION)
	Harness.equal(next(state.reads), nil)
	local ok, why = AgendaSchema.Validate(state)
	Harness.truthy(ok, why)
end)

H:test("normalize preenche contadores e copia em profundidade", function()
	local raw = {
		schemaVersion = 4,
		reads = { ["NO-1"] = 120 },
		counters = { reads = 1 },
	}
	local state = AgendaSchema.Normalize(raw)
	Harness.equal(state.schemaVersion, AgendaSchema.VERSION)
	Harness.equal(state.reads["NO-1"], 120)
	Harness.equal(state.counters.reads, 1)
	Harness.equal(state.counters.droppedReads, 0)
	state.reads["NO-1"] = 999
	Harness.equal(raw.reads["NO-1"], 120, "copia em profundidade")
end)

H:test("normalize de lixo devolve defaults", function()
	local state = AgendaSchema.Normalize("nada")
	Harness.equal(state.schemaVersion, AgendaSchema.VERSION)
	Harness.equal(next(state.reads), nil)
end)

H:test("validate rejeita versao, leitura invalida e contador negativo", function()
	local bad = AgendaSchema.Defaults()
	bad.schemaVersion = 0
	Harness.falsy(AgendaSchema.Validate(bad))

	local badRead = AgendaSchema.Defaults()
	badRead.reads = { ["com espaco"] = 1 }
	Harness.falsy(AgendaSchema.Validate(badRead))

	local badCount = AgendaSchema.Defaults()
	badCount.counters.reads = -1
	Harness.falsy(AgendaSchema.Validate(badCount))
end)

H:test("migracao v0 importa marcas de leitura", function()
	local state = AgendaSchema.Migrate({
		lidos = { ["NO-1"] = true, ["NO-2"] = 150, ["com espaco"] = true },
	}, 0)
	Harness.equal(state.migratedFrom, 0)
	Harness.equal(state.reads["NO-1"], 0, "booleano vira epoch 0")
	Harness.equal(state.reads["NO-2"], 150)
	Harness.equal(state.reads["com espaco"], nil)
	Harness.equal(state.counters.reads, 2)
	Harness.truthy(AgendaSchema.Validate(state))
end)

H:test("migrate de versao futura apenas normaliza", function()
	local state = AgendaSchema.Migrate({ schemaVersion = 6, reads = { ["NO-1"] = 5 } }, 6)
	Harness.equal(state.schemaVersion, AgendaSchema.VERSION)
	Harness.equal(state.reads["NO-1"], 5)
	Harness.equal(state.migratedFrom, nil)
end)

H:test("helpers: texto, id, enum, chave de usuario e audiencia", function()
	Harness.equal(AgendaSchema.CleanText("  ola  ", 10), "ola")
	Harness.equal(AgendaSchema.CleanText("   ", 10), nil)
	Harness.truthy(AgendaSchema.IsId("AG-1000-1"))
	Harness.falsy(AgendaSchema.IsId("AG 1"))
	Harness.truthy(AgendaSchema.IsEnum(AgendaSchema.Kinds, "treinamento"))
	Harness.falsy(AgendaSchema.IsEnum(AgendaSchema.Kinds, "comunicado"))
	Harness.truthy(AgendaSchema.IsUserKey("123"))
	Harness.falsy(AgendaSchema.IsUserKey("abc"))
	Harness.truthy(AgendaSchema.CanViewAudience("comando", 16))
	Harness.falsy(AgendaSchema.CanViewAudience("comando", 15))
end)

H:test("ValidateEntry aceita entrada completa", function()
	local ok, why = AgendaSchema.ValidateEntry(entrySpec())
	Harness.truthy(ok, why)
end)

H:test("ValidateEntry rejeita tipo, duracao, refs e rsvp invalidos", function()
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ kind = "festa" })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ durationMin = -1 })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ durationMin = 1441 })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ refs = { inventado = "x" } })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ rsvps = { ["2"] = "talvez" } })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ rsvps = { abc = "yes" } })))
	Harness.falsy(AgendaSchema.ValidateEntry(entrySpec({ pinned = "sim" })))
end)

H:test("ValidateNotice aceita comunicado completo", function()
	local ok, why = AgendaSchema.ValidateNotice(noticeSpec())
	Harness.truthy(ok, why)
end)

H:test("ValidateNotice rejeita corpo vazio, prioridade e expiracao invalida", function()
	Harness.falsy(AgendaSchema.ValidateNotice(noticeSpec({ body = "" })))
	Harness.falsy(AgendaSchema.ValidateNotice(noticeSpec({ priority = "urgente" })))
	Harness.falsy(AgendaSchema.ValidateNotice(noticeSpec({ expiresAt = "amanha" })))
	Harness.falsy(AgendaSchema.ValidateNotice(noticeSpec({ audience = "clero" })))
end)

H:test("NamespaceSpec e catalogos expostos", function()
	local spec = AgendaSchema.NamespaceSpec()
	Harness.equal(spec.version, AgendaSchema.VERSION)
	Harness.truthy(type(spec.migrate) == "function")
	Harness.truthy(type(spec.validate) == "function")
	Harness.equal(AgendaSchema.Namespaces.Agenda, "agenda")
	Harness.equal(AgendaSchema.Namespaces.Store, "EBAgenda_v1")
	Harness.equal(AgendaSchema.Events.NoticePublished, "Agenda.NoticePublished")
	Harness.truthy(AgendaSchema.Limits.entries > 0)
end)

H:finish()
