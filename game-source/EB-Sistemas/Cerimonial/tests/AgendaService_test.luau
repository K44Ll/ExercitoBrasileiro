-- Testes do AgendaService: calendario, RSVP, boletim, leitura, audiencia,
-- resumo, idempotencia e falhas.
local Harness = require("./harness")
local Fakes = require("./fakes")
local AgendaSchema = require("../src/AgendaSchema")
local AgendaService = require("../src/AgendaService")

local H = Harness.new("Agenda")

local ACTOR = Fakes.player(1, "Comando")
local OFFICER = Fakes.player(2, "Oficial")
local SOLDIER = Fakes.player(3, "Soldado")
local CIVIL = Fakes.player(4, "Civil")

local function entrySpec(w, overrides)
	local spec = {
		kind = "evento",
		title = "Formatura Geral",
		description = "No patio.",
		startsAt = w.clock.now() + 3600,
		durationMin = 60,
		audience = "tropa",
		priority = "important",
		zoneId = "patio",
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
		title = "Ordem do dia",
		body = "Apresentar no patio as 18h.",
		priority = "urgent",
		audience = "todos",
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
	AgendaService.Reset()

	local clock = Fakes.clock()
	local events = Fakes.eventSink()
	local audit = Fakes.audit()
	local permissions = Fakes.permission()
	local notifications = Fakes.notifications()
	local data = Fakes.data()
	data:RegisterNamespace(AgendaSchema.Namespaces.Agenda, AgendaSchema.NamespaceSpec())
	for _, player in ipairs({ ACTOR, OFFICER, SOLDIER, CIVIL }) do
		data:Load(player)
	end
	local store = Fakes.store()
	if options.storeSeed then
		for key, value in pairs(options.storeSeed) do
			store.rows[key] = Fakes.deepCopy(value)
		end
	end

	AgendaService.Init({
		data = data,
		permissions = permissions,
		schema = AgendaSchema,
		store = if options.store == false then nil else store,
		notifications = if options.notifications == false then nil else notifications,
		audit = audit,
		events = events,
		clock = clock.now,
		logger = function() end,
		config = options.config,
	})
	AgendaService.Start()

	return {
		service = AgendaService,
		clock = clock,
		events = events,
		audit = audit,
		permissions = permissions,
		notifications = notifications,
		data = data,
		store = store,
	}
end

local function grantAll(w)
	w.permissions:Allow("agenda.access")
	w.permissions:Allow("agenda.manage")
	w.permissions:Allow("agenda.announce")
	w.permissions:SetLevel(ACTOR, 16)
	w.permissions:SetLevel(OFFICER, 9)
	w.permissions:SetLevel(SOLDIER, 2)
	w.permissions:SetLevel(CIVIL, 1)
end

-- ===== Calendario =====

H:test("adicionar entrada: store, evento, auditoria e consulta", function()
	local w = makeWorld()
	grantAll(w)

	local ok, code, entry = w.service:AddEntry(ACTOR, entrySpec(w))
	Harness.truthy(ok, code)
	Harness.contains(entry.id, "AG-")
	Harness.equal(entry.status, "scheduled")
	Harness.equal(entry.authorUserId, ACTOR.UserId)
	Harness.equal(w.store.rows.entries[entry.id].title, "Formatura Geral")
	Harness.equal(#w.events:Of("Agenda.EntryAdded"), 1)
	Harness.equal(w.audit.records[1].type, "agenda.entry.add")
	Harness.truthy(w.service:GetEntry(SOLDIER, entry.id))
	Harness.equal(w.service:GetEntry(CIVIL, entry.id), nil, "audiencia tropa esconde do civil")
end)

H:test("adicionar entrada: sem permissao, passada, invalida, opId e limite", function()
	local w = makeWorld({ config = { Limits = { entries = 1 } } })

	local okDenied, codeDenied = w.service:AddEntry(ACTOR, entrySpec(w))
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")

	grantAll(w)
	local okPast, codePast = w.service:AddEntry(ACTOR, entrySpec(w, { startsAt = w.clock.now() - 1 }))
	Harness.falsy(okPast)
	Harness.equal(codePast, "PAST_DATE")

	local okKind = w.service:AddEntry(ACTOR, entrySpec(w, { kind = "festa" }))
	Harness.falsy(okKind)

	local okNoTitle = w.service:AddEntry(ACTOR, entrySpec(w, { title = "   " }))
	Harness.falsy(okNoTitle)

	local ok1, _, first = w.service:AddEntry(ACTOR, entrySpec(w, { opId = "op-1" }))
	Harness.truthy(ok1)
	local ok2, code2, second = w.service:AddEntry(ACTOR, entrySpec(w, { opId = "op-1" }))
	Harness.truthy(ok2)
	Harness.equal(code2, "DUPLICATE")
	Harness.equal(second.id, first.id)

	local okLimit, codeLimit = w.service:AddEntry(ACTOR, entrySpec(w))
	Harness.falsy(okLimit)
	Harness.equal(codeLimit, "LIMIT_REACHED")
end)

H:test("atualizar entrada preserva campos e rejeita cancelada", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, entry = w.service:AddEntry(ACTOR, entrySpec(w))

	local ok, code, updated = w.service:UpdateEntry(ACTOR, entry.id, { title = "Formatura Alterada", durationMin = 30 })
	Harness.truthy(ok, code)
	Harness.equal(updated.title, "Formatura Alterada")
	Harness.equal(updated.durationMin, 30)
	Harness.equal(updated.audience, "tropa", "campo nao mexido e preservado")
	Harness.truthy(updated.updatedAt)

	local okBad, codeBad = w.service:UpdateEntry(ACTOR, entry.id, { durationMin = 9999 })
	Harness.falsy(okBad)
	Harness.equal(codeBad, "INVALID_ARG")

	w.service:CancelEntry(ACTOR, entry.id)
	local okCancelled, codeCancelled = w.service:UpdateEntry(ACTOR, entry.id, { title = "X" })
	Harness.falsy(okCancelled)
	Harness.equal(codeCancelled, "INVALID_STATE")
end)

H:test("cancelar e fixar entrada", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, entry = w.service:AddEntry(ACTOR, entrySpec(w))

	local okPin, _, pinned = w.service:PinEntry(ACTOR, entry.id)
	Harness.truthy(okPin)
	Harness.equal(pinned.pinned, true)
	local okUnpin = w.service:PinEntry(ACTOR, entry.id)
	Harness.truthy(okUnpin)
	Harness.equal(w.service:GetEntry(ACTOR, entry.id).pinned, false)

	local ok, _, cancelled = w.service:CancelEntry(ACTOR, entry.id, "Chuva")
	Harness.truthy(ok)
	Harness.equal(cancelled.status, "cancelled")
	Harness.equal(cancelled.cancelReason, "Chuva")
	local okAgain, codeAgain = w.service:CancelEntry(ACTOR, entry.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "INVALID_STATE")
end)

H:test("RSVP: contagem, troca, audiencia e entrada encerrada", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, entry = w.service:AddEntry(ACTOR, entrySpec(w, { audience = "tropa" }))

	local ok, code, result = w.service:SetRsvp(SOLDIER, entry.id, "yes")
	Harness.truthy(ok, code)
	Harness.equal(result.counts.yes, 1)
	local okChange, _, changed = w.service:SetRsvp(SOLDIER, entry.id, "maybe")
	Harness.truthy(okChange)
	Harness.equal(changed.counts.yes, 0)
	Harness.equal(changed.counts.maybe, 1)
	Harness.equal(w.service:GetEntry(SOLDIER, entry.id).rsvp, "maybe")

	local okCivil, codeCivil = w.service:SetRsvp(CIVIL, entry.id, "yes")
	Harness.falsy(okCivil)
	Harness.equal(codeCivil, "NOT_FOUND", "sem audiencia nao vaza existencia")

	local okBad = w.service:SetRsvp(SOLDIER, entry.id, "talvez")
	Harness.falsy(okBad)

	w.clock.advance(7200)
	local okLate, codeLate = w.service:SetRsvp(SOLDIER, entry.id, "no")
	Harness.falsy(okLate)
	Harness.equal(codeLate, "INVALID_STATE")
end)

-- ===== Boletim =====

H:test("publicar comunicado: store, evento, auditoria e notificacao", function()
	local w = makeWorld()
	grantAll(w)

	local ok, code, notice = w.service:PublishNotice(ACTOR, noticeSpec())
	Harness.truthy(ok, code)
	Harness.contains(notice.id, "NO-")
	Harness.equal(w.store.rows.notices[notice.id].title, "Ordem do dia")
	Harness.equal(#w.events:Of("Agenda.NoticePublished"), 1)
	Harness.equal(w.audit.records[1].type, "agenda.notice.publish")
	Harness.equal(#w.notifications.sent, 1)
	Harness.equal(w.notifications.sent[1].tag, "agenda-" .. notice.id)
	Harness.equal(w.notifications.sent[1].severity, "warning")
end)

H:test("publicar comunicado: sem permissao, duplicado e limite", function()
	local w = makeWorld({ config = { Limits = { notices = 1 } } })

	local okDenied, codeDenied = w.service:PublishNotice(ACTOR, noticeSpec())
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")

	grantAll(w)
	local ok1, _, first = w.service:PublishNotice(ACTOR, noticeSpec({ opId = "op-n" }))
	Harness.truthy(ok1)
	local ok2, code2, second = w.service:PublishNotice(ACTOR, noticeSpec({ opId = "op-n" }))
	Harness.truthy(ok2)
	Harness.equal(code2, "DUPLICATE")
	Harness.equal(second.id, first.id)

	local okLimit, codeLimit = w.service:PublishNotice(ACTOR, noticeSpec())
	Harness.falsy(okLimit)
	Harness.equal(codeLimit, "LIMIT_REACHED")

	local okPast = w.service:PublishNotice(ACTOR, noticeSpec({ expiresAt = w.clock.now() - 1 }))
	Harness.falsy(okPast)
end)

H:test("fixar e remover comunicado", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, notice = w.service:PublishNotice(ACTOR, noticeSpec())

	local okPin, _, pinned = w.service:PinNotice(ACTOR, notice.id)
	Harness.truthy(okPin)
	Harness.equal(pinned.pinned, true)
	Harness.truthy(w.service:PinNotice(ACTOR, notice.id))
	Harness.equal(w.service:GetNotice(ACTOR, notice.id).pinned, false)

	local ok, code = w.service:RemoveNotice(ACTOR, notice.id)
	Harness.truthy(ok, code)
	Harness.equal(w.service:GetNotice(ACTOR, notice.id), nil)
	local okAgain, codeAgain = w.service:RemoveNotice(ACTOR, notice.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "NOT_FOUND")
end)

H:test("marcar como lido: unread, idempotencia e audiencia", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, notice = w.service:PublishNotice(ACTOR, noticeSpec({ audience = "oficiais" }))

	local okCivil, codeCivil = w.service:MarkNoticeRead(CIVIL, notice.id)
	Harness.falsy(okCivil)
	Harness.equal(codeCivil, "NOT_FOUND")

	Harness.equal(w.service:GetNotices(OFFICER).unread, 1)
	local ok, code, result = w.service:MarkNoticeRead(OFFICER, notice.id)
	Harness.truthy(ok, code)
	Harness.equal(result.already, false)
	Harness.equal(w.service:GetNotices(OFFICER).unread, 0)
	Harness.equal(w.service:GetNotice(OFFICER, notice.id).read, true)

	local okAgain, _, again = w.service:MarkNoticeRead(OFFICER, notice.id)
	Harness.truthy(okAgain)
	Harness.equal(again.already, true)
	Harness.equal(w.service:GetNotices(OFFICER).unread, 0)
	Harness.equal(w.service:GetNotices(ACTOR).unread, 1, "leitura e por militar")
end)

-- ===== Consulta =====

H:test("calendario: janela, audiencia, tipo e canceladas", function()
	local w = makeWorld()
	grantAll(w)
	local now = w.clock.now()
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Tropa", audience = "tropa" }))
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Comando", audience = "comando" }))
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Treino", kind = "treinamento" }))
	local _, _, cancelled = w.service:AddEntry(ACTOR, entrySpec(w, { title = "Cancelada" }))
	w.service:CancelEntry(ACTOR, cancelled.id)
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Longe", startsAt = now + 40 * 86400 }))

	Harness.equal(#w.service:GetCalendar(SOLDIER), 2, "soldado nao ve comando nem a cancelada")
	Harness.equal(#w.service:GetCalendar(ACTOR), 3)
	Harness.equal(#w.service:GetCalendar(ACTOR, { kind = "treinamento" }), 1)
	Harness.equal(#w.service:GetCalendar(ACTOR, { includeCancelled = true }), 4)
	Harness.equal(#w.service:GetCalendar(ACTOR, { from = now, to = now + 60 * 86400 }), 4, "janela explicita inclui a distante, sem a cancelada")
	Harness.equal(#w.service:GetCalendar(CIVIL), 0, "civil (nivel 1) nao ve audiencia tropa (nivel 2)")
end)

H:test("audiencia: civil so ve 'todos'", function()
	local w = makeWorld()
	grantAll(w)
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Geral", audience = "todos" }))
	w.service:AddEntry(ACTOR, entrySpec(w, { title = "Tropa", audience = "tropa" }))
	Harness.equal(#w.service:GetCalendar(CIVIL), 1)
	Harness.equal(#w.service:GetCalendar(SOLDIER), 2)
end)

H:test("boletim: fixados primeiro, expirados somem e envelope", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, old = w.service:PublishNotice(ACTOR, noticeSpec({ title = "Antigo", expiresAt = w.clock.now() + 10 }))
	local _, _, normal = w.service:PublishNotice(ACTOR, noticeSpec({ title = "Normal" }))
	local _, _, pinned = w.service:PublishNotice(ACTOR, noticeSpec({ title = "Fixado" }))
	w.service:PinNotice(ACTOR, pinned.id)

	local page = w.service:GetNotices(SOLDIER)
	Harness.equal(page.total, 3)
	Harness.equal(page.unread, 3)
	Harness.equal(page.items[1].id, pinned.id, "fixado primeiro")
	Harness.equal(page.truncated, false)

	local small = w.service:GetNotices(SOLDIER, { limit = 1 })
	Harness.equal(#small.items, 1)
	Harness.equal(small.truncated, true)

	w.clock.advance(11)
	local after = w.service:GetNotices(SOLDIER)
	Harness.equal(after.total, 2, "expirado some")
	Harness.equal(w.service:GetNotice(SOLDIER, old.id), nil)
	Harness.equal(#w.service:GetNotices(SOLDIER, { includeExpired = true }).items, 3)
	Harness.truthy(normal.id)
end)

H:test("resumo institucional", function()
	local w = makeWorld()
	grantAll(w)
	w.service:AddEntry(ACTOR, entrySpec(w, { startsAt = 5000 }))
	w.service:AddEntry(ACTOR, entrySpec(w, { startsAt = 5000 + 6 * 86400 }))
	w.service:PublishNotice(ACTOR, noticeSpec())

	local summary = w.service:GetSummary(SOLDIER)
	Harness.equal(summary.today, 1)
	Harness.equal(summary.next7d, 2)
	Harness.equal(summary.unreadNotices, 1)
	Harness.equal(summary.nextEntry.startsAt, 5000)
end)

H:test("payload congelado", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, entry = w.service:AddEntry(ACTOR, entrySpec(w))
	local view = w.service:GetEntry(ACTOR, entry.id)
	local okWrite = pcall(function()
		view.title = "Alterado"
	end)
	Harness.falsy(okWrite)
end)

H:test("carga do store descarta registros invalidos", function()
	local w = makeWorld({
		storeSeed = {
			entries = { ["AG-ruim"] = { id = "AG-ruim", kind = "festa" } },
			notices = { ["NO-ruim"] = { id = "NO-ruim", body = "" } },
		},
	})
	Harness.equal(w.service:GetEntry(ACTOR, "AG-ruim"), nil)
	Harness.equal(w.service:GetNotice(ACTOR, "NO-ruim"), nil)
end)

H:test("Release emite evento e aceita entrada invalida", function()
	local w = makeWorld()
	w.service:Release(SOLDIER)
	Harness.equal(#w.events:Of("Agenda.Released"), 1)
	w.service:Release("nada")
	Harness.equal(#w.events:Of("Agenda.Released"), 1)
end)

H:finish()
