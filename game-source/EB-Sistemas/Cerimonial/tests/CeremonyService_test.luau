-- Testes do CeremonyService: agendamento, muster, medalhas, encerramento,
-- historico, autorizacao, idempotencia e falhas.
local Harness = require("./harness")
local Fakes = require("./fakes")
local CeremonySchema = require("../src/CeremonySchema")
local CeremonyService = require("../src/CeremonyService")

local H = Harness.new("Ceremony")

local ACTOR = Fakes.player(1, "Comando")
local TARGET = Fakes.player(2, "Alvo")
local THIRD = Fakes.player(3, "Terceiro")
local OUTSIDER = Fakes.player(4, "Estranho")

local function ceremonySpec(w, overrides)
	local spec = {
		kind = "formatura",
		title = "Formatura do Curso Basico",
		description = "Turma 2026.",
		startsAt = w.clock.now() + 3600,
		durationMin = 60,
		location = "patio",
		audience = "todos",
		graduates = {
			{ userId = TARGET.UserId, name = TARGET.Name, courseId = "curso.basico", classId = "TR-1" },
		},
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
	CeremonyService.Reset()

	local clock = Fakes.clock()
	local events = Fakes.eventSink()
	local audit = Fakes.audit()
	local permissions = Fakes.permission()
	local data = Fakes.data()
	data:RegisterNamespace(CeremonySchema.Namespaces.Ceremony, CeremonySchema.NamespaceSpec())
	for _, player in ipairs({ ACTOR, TARGET, THIRD, OUTSIDER }) do
		data:Load(player)
	end
	local store = Fakes.store()
	local career = Fakes.career()
	local resolved = options.resolved or { ACTOR, TARGET, THIRD }

	if options.storeSeed then
		for key, value in pairs(options.storeSeed) do
			store.rows[key] = Fakes.deepCopy(value)
		end
	end

	local idSeq = 0
	CeremonyService.Init({
		data = data,
		permissions = permissions,
		schema = CeremonySchema,
		career = if options.career == false then nil else career,
		store = if options.store == false then nil else store,
		audit = audit,
		events = events,
		clock = clock.now,
		logger = function() end,
		generateId = function(kind, userId, seq)
			idSeq += 1
			return string.format("%s-%d-%d-%d", kind, userId, seq, idSeq)
		end,
		resolvePlayer = Fakes.resolver(resolved),
		config = options.config,
	})
	CeremonyService.Start()

	return {
		service = CeremonyService,
		clock = clock,
		events = events,
		audit = audit,
		permissions = permissions,
		data = data,
		store = store,
		career = career,
	}
end

local function grantAll(w)
	for _, permission in ipairs({
		"ceremony.read",
		"ceremony.read.others",
		"ceremony.participate",
		"ceremony.manage",
		"ceremony.honors",
	}) do
		w.permissions:Allow(permission)
	end
	w.permissions:SetLevel(ACTOR, 12)
	w.permissions:SetLevel(TARGET, 3)
	w.permissions:SetLevel(THIRD, 3)
	w.permissions:SetLevel(OUTSIDER, 1)
end

local function scheduleAndOpen(w, overrides)
	local ok, code, ceremony = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, overrides))
	assert(ok, code)
	local okOpen, codeOpen = w.service:OpenCeremony(ACTOR, ceremony.id)
	assert(okOpen, codeOpen)
	return ceremony
end

-- ===== Agendamento =====

H:test("agendar: store, evento, auditoria e consulta", function()
	local w = makeWorld()
	grantAll(w)

	local ok, code, ceremony = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w))
	Harness.truthy(ok, code)
	Harness.equal(code, nil)
	Harness.contains(ceremony.id, "CR-")
	Harness.equal(ceremony.status, "scheduled")
	Harness.equal(ceremony.organizerUserId, ACTOR.UserId)
	Harness.equal(#ceremony.graduates, 1)
	Harness.equal(w.store.rows.ceremonies[ceremony.id].title, "Formatura do Curso Basico")
	Harness.equal(#w.events:Of("Ceremony.Scheduled"), 1)
	Harness.equal(w.audit.records[1].type, "ceremony.schedule")
	Harness.equal(w.audit.records[1].outcome, "success")
	Harness.truthy(w.service:GetCeremony(ACTOR, ceremony.id))
end)

H:test("agendar sem permissao e negado e auditado", function()
	local w = makeWorld()

	local ok, code = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w))
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.equal(#w.events:Of("Ceremony.Denied"), 1)
	Harness.equal(w.audit.records[#w.audit.records].outcome, "denied")
end)

H:test("agendar: data passada, horizonte e argumento invalido", function()
	local w = makeWorld()
	grantAll(w)

	local okPast, codePast = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { startsAt = w.clock.now() }))
	Harness.falsy(okPast)
	Harness.equal(codePast, "PAST_DATE")

	local okFar, codeFar = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { startsAt = w.clock.now() + 400 * 86400 }))
	Harness.falsy(okFar)
	Harness.equal(codeFar, "TOO_FAR")

	local okKind, codeKind = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { kind = "festa" }))
	Harness.falsy(okKind)
	Harness.equal(codeKind, "INVALID_ARG")

	local okNoTitle = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { title = "   " }))
	Harness.falsy(okNoTitle)
end)

H:test("agendar: opId idempotente e limite de ativos", function()
	local w = makeWorld({ config = { Limits = { scheduled = 1 } } })
	grantAll(w)

	local ok1, _, first = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { opId = "op-1" }))
	Harness.truthy(ok1)
	local ok2, code2, second = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { opId = "op-1" }))
	Harness.truthy(ok2)
	Harness.equal(code2, "DUPLICATE")
	Harness.equal(second.id, first.id)

	local ok3, code3 = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w))
	Harness.falsy(ok3)
	Harness.equal(code3, "LIMIT_REACHED")
end)

-- ===== Abertura =====

H:test("abrir: cedo demais, estado invalido e sucesso", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, ceremony = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { startsAt = w.clock.now() + 3 * 3600 }))

	local okEarly, codeEarly = w.service:OpenCeremony(ACTOR, ceremony.id)
	Harness.falsy(okEarly)
	Harness.equal(codeEarly, "TOO_EARLY")

	w.clock.advance(2 * 3600)
	local ok, code, opened = w.service:OpenCeremony(ACTOR, ceremony.id)
	Harness.truthy(ok, code)
	Harness.equal(opened.status, "open")
	Harness.truthy(opened.openedAt)
	Harness.equal(#w.events:Of("Ceremony.Opened"), 1)

	local okAgain, codeAgain = w.service:OpenCeremony(ACTOR, ceremony.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "INVALID_STATE")

	local okMissing, codeMissing = w.service:OpenCeremony(ACTOR, "CR-nao-existe")
	Harness.falsy(okMissing)
	Harness.equal(codeMissing, "NOT_FOUND")
end)

-- ===== Muster =====

H:test("alistar: proprio, duplicado e limite", function()
	local w = makeWorld({ config = { Limits = { participants = 1 } } })
	grantAll(w)
	local ceremony = scheduleAndOpen(w)

	local ok, code, entry = w.service:EnlistParticipant(TARGET, ceremony.id)
	Harness.truthy(ok, code)
	Harness.equal(entry.userId, TARGET.UserId)
	Harness.equal(entry.role, "militar")
	Harness.equal(#w.events:Of("Ceremony.Enlisted"), 1)

	local okAgain, codeAgain = w.service:EnlistParticipant(TARGET, ceremony.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "ALREADY_ENLISTED")

	local okLimit, codeLimit = w.service:EnlistParticipant(THIRD, ceremony.id)
	Harness.falsy(okLimit)
	Harness.equal(codeLimit, "LIMIT_REACHED")

	local okRole = w.service:EnlistParticipant(ACTOR, ceremony.id, nil, "inventado")
	Harness.falsy(okRole)
end)

H:test("alistar outro exige permissao; audiencia bloqueia o participante", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w, { audience = "comando" })

	local okAud, codeAud = w.service:EnlistParticipant(TARGET, ceremony.id)
	Harness.falsy(okAud)
	Harness.equal(codeAud, "DENIED", "nivel 3 nao entra em cerimonia de comando")

	w.permissions:SetLevel(TARGET, 16)
	w.permissions:Revoke("ceremony.manage")
	local okOther, codeOther = w.service:EnlistParticipant(THIRD, ceremony.id, TARGET)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "DENIED", "terceiro exige manage")

	w.permissions:Allow("ceremony.manage")
	local ok, code = w.service:EnlistParticipant(THIRD, ceremony.id, TARGET)
	Harness.truthy(ok, code)
end)

H:test("sair da cerimonia: proprio, com honra e sem inscricao", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)

	local okNone, codeNone = w.service:LeaveCeremony(TARGET, ceremony.id)
	Harness.falsy(okNone)
	Harness.equal(codeNone, "NOT_ENLISTED")

	w.service:EnlistParticipant(TARGET, ceremony.id)
	local ok, code = w.service:LeaveCeremony(TARGET, ceremony.id)
	Harness.truthy(ok, code)
	Harness.equal(#w.events:Of("Ceremony.Left"), 1)

	w.service:EnlistParticipant(TARGET, ceremony.id)
	w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, { medalId = "medal.1", medalName = "Medalha 1", citation = "Bravura" })
	local okHonor, codeHonor = w.service:LeaveCeremony(TARGET, ceremony.id)
	Harness.falsy(okHonor)
	Harness.equal(codeHonor, "HAS_HONORS")
end)

-- ===== Medalhas =====

H:test("entregar medalha: carreira, perfil, cerimonia e idempotencia", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id, nil, "formando")

	local ok, code, honor = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.forca",
		medalName = "Medalha da Forca",
		citation = "Por bravura em exercicio.",
	})
	Harness.truthy(ok, code)
	Harness.equal(honor.official, true)
	Harness.equal(#w.career.calls, 1)
	Harness.equal(w.career.calls[1].decorationId, "medal.forca")
	Harness.equal(w.career.calls[1].target, TARGET.UserId)

	local profile = w.service:GetHonors(TARGET)
	Harness.equal(#profile, 1)
	Harness.equal(profile[1].medalId, "medal.forca")
	Harness.equal(profile[1].official, true)
	Harness.equal(#w.service:GetCeremony(ACTOR, ceremony.id).honors, 1)
	Harness.equal(#w.events:Of("Ceremony.HonorDelivered"), 1)

	local okAgain, codeAgain, same = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.forca", medalName = "Medalha da Forca", citation = "Retry",
	})
	Harness.truthy(okAgain)
	Harness.equal(codeAgain, "DUPLICATE")
	Harness.equal(same.id, honor.id)
	Harness.equal(#w.career.calls, 1, "nao chama a carreira de novo")
end)

H:test("entregar medalha: self, sem muster e sem CareerService", function()
	local w = makeWorld({ career = false })
	grantAll(w)
	local ceremony = scheduleAndOpen(w)

	local okSelf, codeSelf = w.service:DeliverHonor(ACTOR, ceremony.id, ACTOR, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.falsy(okSelf)
	Harness.equal(codeSelf, "SELF_TARGET")

	local okMuster, codeMuster = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.falsy(okMuster)
	Harness.equal(codeMuster, "MUSTER_REQUIRED")

	w.service:EnlistParticipant(TARGET, ceremony.id)
	local ok, code, honor = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.truthy(ok, code)
	Harness.equal(honor.official, false, "sem carreira fica nao oficial")
	Harness.equal(#w.events:Of("Ceremony.HonorUnsynced"), 1)
end)

H:test("entregar medalha: rejeicao da carreira nao grava nada", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)
	w.career.failNext = 1
	w.career.failCode = "DENIED"

	local ok, code, detail = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.falsy(ok)
	Harness.equal(code, "CAREER_REJECTED")
	Harness.equal(detail.code, "DENIED")
	Harness.equal(#w.service:GetHonors(TARGET), 0)
	Harness.equal(#w.service:GetCeremony(ACTOR, ceremony.id).honors, 0)
	Harness.equal(#w.events:Of("Ceremony.CareerRejected"), 1)
end)

H:test("entregar medalha: retry depois de falha do perfil converge", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)

	w.data.failNextSet = 1
	local ok, code = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")

	local okRetry, codeRetry = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.truthy(okRetry, codeRetry)
	Harness.equal(#w.service:GetHonors(TARGET), 1, "retry nao duplica o perfil")
	Harness.equal(#w.service:GetCeremony(ACTOR, ceremony.id).honors, 1, "retry grava a cerimonia")
end)

H:test("entregar medalha: DUPLICATE da carreira conta como sucesso", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)
	w.career.duplicateNext = 1

	local ok, code, honor = w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, {
		medalId = "medal.1", medalName = "M", citation = "C",
	})
	Harness.truthy(ok, code)
	Harness.equal(honor.official, true)
end)

-- ===== Encerramento =====

H:test("encerrar: historico, participacoes e estado", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)
	w.service:EnlistParticipant(THIRD, ceremony.id)

	local ok, code, result = w.service:FinishCeremony(ACTOR, ceremony.id)
	Harness.truthy(ok, code)
	Harness.equal(result.participationFailures, 0)
	Harness.equal(w.service:GetCeremony(ACTOR, ceremony.id).status, "finished")
	Harness.truthy(w.store.rows.history["HS-" .. ceremony.id])
	Harness.equal(w.store.rows.history["HS-" .. ceremony.id].participants, 2)
	local okView, _, view = w.service:GetView(TARGET, TARGET)
	Harness.truthy(okView)
	Harness.equal(view.participations[1].ceremonyId, ceremony.id)
	Harness.equal(#w.events:Of("Ceremony.Finished"), 1)

	local okAgain, codeAgain = w.service:FinishCeremony(ACTOR, ceremony.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "INVALID_STATE")
end)

H:test("encerrar: participante offline gera ParticipationFailed", function()
	local w = makeWorld({ resolved = { ACTOR } })
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)

	local ok, _, result = w.service:FinishCeremony(ACTOR, ceremony.id)
	Harness.truthy(ok)
	Harness.equal(result.participationFailures, 1)
	Harness.equal(w.events:Last("Ceremony.ParticipationFailed").code, "OFFLINE")
end)

H:test("cancelar: historico cancelled e sem participacao", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, ceremony = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w))

	local ok, code = w.service:CancelCeremony(ACTOR, ceremony.id, "Chuva forte")
	Harness.truthy(ok, code)
	local cancelled = w.service:GetCeremony(ACTOR, ceremony.id)
	Harness.equal(cancelled.status, "cancelled")
	Harness.equal(cancelled.cancelReason, "Chuva forte")
	Harness.equal(w.store.rows.history["HS-" .. ceremony.id].status, "cancelled")
	Harness.equal(w.store.rows.history["HS-" .. ceremony.id].cancelReason, "Chuva forte")

	local okAgain, codeAgain = w.service:CancelCeremony(ACTOR, ceremony.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "INVALID_STATE")
end)

-- ===== Consulta =====

H:test("consultas: upcoming, history por audiencia e honors", function()
	local w = makeWorld()
	grantAll(w)
	local _, _, pub = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { title = "Publica", audience = "tropa" }))
	local _, _, restricted = w.service:ScheduleCeremony(ACTOR, ceremonySpec(w, { title = "Comando", audience = "comando" }))

	Harness.equal(#w.service:GetUpcoming(TARGET), 1, "soldado so ve a publica")
	w.permissions:SetLevel(ACTOR, 16)
	Harness.equal(#w.service:GetUpcoming(ACTOR), 2, "comando ve as duas")
	Harness.equal(w.service:GetUpcoming(TARGET)[1].id, pub.id)
	Harness.equal(w.service:GetCeremony(TARGET, restricted.id), nil, "nao vaza existencia")

	w.service:OpenCeremony(ACTOR, pub.id)
	w.service:EnlistParticipant(TARGET, pub.id)
	w.service:DeliverHonor(ACTOR, pub.id, TARGET, { medalId = "medal.1", medalName = "M", citation = "C" })
	w.service:FinishCeremony(ACTOR, pub.id)

	Harness.equal(#w.service:GetHistory(TARGET), 1)
	Harness.equal(#w.service:GetHistory(OUTSIDER), 0, "civil nao ve historico de tropa")
	w.permissions:SetLevel(OUTSIDER, 16)
	Harness.equal(#w.service:GetHistory(OUTSIDER), 1, "comando ve tropa")
	Harness.equal(#w.service:GetHonors(TARGET), 1)
end)

H:test("GetView: propria ficha, terceiro negado e permitido", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	w.service:EnlistParticipant(TARGET, ceremony.id)
	w.service:DeliverHonor(ACTOR, ceremony.id, TARGET, { medalId = "medal.1", medalName = "M", citation = "C" })

	w.permissions:Revoke("ceremony.read")
	local okDenied, codeDenied = w.service:GetView(TARGET, TARGET)
	Harness.falsy(okDenied)
	Harness.equal(codeDenied, "DENIED")

	w.permissions:Allow("ceremony.read")
	local ok, _, view = w.service:GetView(TARGET, TARGET)
	Harness.truthy(ok)
	Harness.equal(view.userId, TARGET.UserId)
	Harness.equal(view.summary.honors, 1)
	Harness.equal(#view.honors, 1)
	Harness.equal(#view.participations, 0, "participacao so no encerramento")

	w.permissions:Revoke("ceremony.read.others")
	local okOther, codeOther = w.service:GetView(TARGET, ACTOR)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "DENIED")
	w.permissions:Allow("ceremony.read.others")
	Harness.truthy(w.service:GetView(TARGET, ACTOR))
end)

H:test("payload congelado", function()
	local w = makeWorld()
	grantAll(w)
	local ceremony = scheduleAndOpen(w)
	local view = w.service:GetCeremony(ACTOR, ceremony.id)
	local okWrite = pcall(function()
		view.title = "Alterado"
	end)
	Harness.falsy(okWrite)
end)

H:test("carga do store descarta registros invalidos", function()
	local w = makeWorld({
		storeSeed = {
			ceremonies = {
				["CR-ruim"] = { id = "CR-ruim", kind = "festa" },
			},
			history = {
				["HS-ruim"] = { id = "HS-ruim", status = "open" },
			},
		},
	})
	Harness.equal(w.service:GetCeremony(ACTOR, "CR-ruim"), nil)
	Harness.equal(#w.service:GetHistory(ACTOR, { limit = 100 }), 0)
end)

H:test("Release emite evento e aceita entrada invalida", function()
	local w = makeWorld()
	w.service:Release(TARGET)
	Harness.equal(#w.events:Of("Ceremony.Released"), 1)
	w.service:Release("nada")
	Harness.equal(#w.events:Of("Ceremony.Released"), 1)
end)

H:finish()
