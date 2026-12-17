-- Testes do CareerService: autorizacao, registros, retencao, leitura e falhas.
local Harness = require("./harness")
local Fakes = require("./fakes")
local CareerSchema = require("../src/CareerSchema")
local CareerService = require("../src/CareerService")

local H = Harness.new("Career")

local ACTOR = Fakes.player(1, "Sofia")
local TARGET = Fakes.player(2, "Alvo")
local THIRD = Fakes.player(3, "Outro")

local function makeWorld(options)
	options = options or {}
	CareerService.Reset()

	local clock = Fakes.clock()
	local events = Fakes.eventSink()
	local audit = Fakes.audit()
	local permissions = Fakes.permission()
	local identity = Fakes.identity({
		[ACTOR.UserId] = options.actorIdentity or { patente = "[Cap]", division = "[PE]", degraded = false },
		[TARGET.UserId] = options.targetIdentity or { patente = "[Sd]", division = "[PR]", degraded = false },
		[THIRD.UserId] = options.thirdIdentity or { patente = "[1° Ten]", division = "[OF]", degraded = false },
	})
	local data = Fakes.data()
	data:RegisterNamespace(CareerSchema.Namespaces.Career, CareerSchema.NamespaceSpec())
	data:Load(ACTOR)
	data:Load(TARGET)
	data:Load(THIRD)
	local archive = Fakes.archive()
	archive.fail = options.archiveFail == true

	local idSeq = 0
	CareerService.Init({
		data = data,
		identity = identity,
		permissions = permissions,
		audit = audit,
		events = events,
		schema = CareerSchema,
		archiveStore = if options.archiveStore == false then nil else archive,
		clock = clock.now,
		logger = function() end,
		generateId = function(kind, userId, seq)
			idSeq += 1
			return string.format("%s-%d-%d-%d", kind, userId, seq, idSeq)
		end,
		config = options.config,
	})
	CareerService.Start()

	return {
		service = CareerService,
		clock = clock,
		events = events,
		audit = audit,
		permissions = permissions,
		identity = identity,
		data = data,
		archive = archive,
	}
end

local function allowMilitary(w, permission)
	w.permissions:Allow(permission)
	w.permissions:SetLevel(ACTOR, 12)
	w.permissions:SetLevel(TARGET, 3)
	w.permissions:SetLevel(THIRD, 3)
end

H:test("promocao registra seed, historico, contador e eventos", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")

	local ok, code, record = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Merito")
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(record.kind, "promotion")
	Harness.equal(record.fromRank, "[Sd]")
	Harness.equal(record.toRank, "[Cb]")

	local state = w.service:Get(TARGET)
	Harness.equal(state.rank.current, "[Cb]")
	Harness.equal(state.rank.changedByUid, ACTOR.UserId)
	Harness.equal(state.counters.promotions, 1)
	Harness.equal(#state.history, 2, "seed inicial + promocao")
	Harness.equal(state.history[1].kind, "initial")
	Harness.equal(state.history[2].kind, "promotion")

	Harness.equal(#w.events:Of("Career.Promoted"), 1)
	Harness.equal(#w.events:Of("Career.Changed"), 1)
	Harness.equal(w.audit.records[1].type, "career.promotion")
	Harness.equal(w.audit.records[1].outcome, "success")
end)

H:test("auto-promocao e negada mesmo com permissao", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")

	local ok, code = w.service:RecordPromotion(ACTOR, ACTOR, "[Maj]", "Eu mesmo")
	Harness.falsy(ok)
	Harness.equal(code, "SELF_TARGET")
end)

H:test("sem permissao: DENIED, evento e auditoria", function()
	local w = makeWorld()

	local ok, code = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Sem permissao")
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.equal(#w.events:Of("Career.Denied"), 1)
	local last = w.audit.records[#w.audit.records]
	Harness.equal(last.outcome, "denied")
	Harness.equal(last.type, "career.promotion")
end)

H:test("hierarquia: sem admin.commands precisa superar o alvo", function()
	local w = makeWorld()
	w.permissions:Allow("career.promote")
	w.permissions:SetLevel(ACTOR, 3)
	w.permissions:SetLevel(TARGET, 12)

	local ok, code = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Acima de mim")
	Harness.falsy(ok)
	Harness.equal(code, "OUTRANKED")

	w.permissions:Allow("admin.commands")
	local ok2, code2 = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Staff")
	Harness.truthy(ok2, code2)
end)

H:test("patente invalida e mesma patente sao rejeitadas", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")

	local ok, code = w.service:RecordPromotion(ACTOR, TARGET, "General", "Inventada")
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_RANK")

	local ok2, code2 = w.service:RecordPromotion(ACTOR, TARGET, "[Sd]", "Igual")
	Harness.falsy(ok2)
	Harness.equal(code2, "SAME_RANK")
	Harness.equal(#w.events:Of("Career.Promoted"), 0)
end)

H:test("rebaixamento conta em demotions", function()
	local w = makeWorld({ targetIdentity = { patente = "[Cap]", division = "[OF]" } })
	allowMilitary(w, "career.promote")
	w.permissions:SetLevel(ACTOR, 16)

	local ok, _, record = w.service:RecordPromotion(ACTOR, TARGET, "[Sd]", "Punicao")
	Harness.truthy(ok)
	Harness.equal(record.kind, "demotion")
	local state = w.service:Get(TARGET)
	Harness.equal(state.counters.demotions, 1)
	Harness.equal(state.counters.promotions, 0)
end)

H:test("opId e idempotente: nao dobra o registro", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")

	local ok1, _, first = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Primeira", { opId = "op-1" })
	Harness.truthy(ok1)
	local ok2, code2, second = w.service:RecordPromotion(ACTOR, TARGET, "[3° Sgt]", "Repetida", { opId = "op-1" })
	Harness.truthy(ok2)
	Harness.equal(code2, "DUPLICATE")
	Harness.equal(second.id, first.id)
	Harness.equal(w.service:Get(TARGET).rank.current, "[Cb]")
	Harness.equal(w.service:Get(TARGET).counters.promotions, 1)
end)

H:test("falha de persistencia retorna SAVE_FAILED sem emitir sucesso", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")
	w.data.failNextSet = 1

	local ok, code = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Vai falhar")
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(#w.events:Of("Career.Promoted"), 0)
	Harness.equal(w.service:Get(TARGET), nil, "perfil nao carregado; nada persistido")
end)

H:test("perfil nao carregado retorna NOT_LOADED", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")
	local stranger = Fakes.player(99)
	w.identity:Set(stranger, { patente = "[Sd]" })
	w.permissions:SetLevel(stranger, 1)

	local ok, code = w.service:RecordPromotion(ACTOR, stranger, "[Cb]", "Sem perfil")
	Harness.falsy(ok)
	Harness.equal(code, "NOT_LOADED")
end)

H:test("transferencia atualiza unidade e historico", function()
	local w = makeWorld()
	allowMilitary(w, "career.transfer")

	local ok, _, record = w.service:RecordTransfer(ACTOR, TARGET, "[PE]", "Necessidade do servico")
	Harness.truthy(ok)
	Harness.equal(record.fromUnit, "[PR]")
	Harness.equal(record.toUnit, "[PE]")
	local state = w.service:Get(TARGET)
	Harness.equal(state.unit.current, "[PE]")
	Harness.equal(state.counters.transfers, 1)

	local ok2, code2 = w.service:RecordTransfer(ACTOR, TARGET, "[PE]", "De novo")
	Harness.falsy(ok2)
	Harness.equal(code2, "SAME_UNIT")
end)

H:test("curso: inscricao, duplicada, conclusao e nao inscrito", function()
	local w = makeWorld()
	allowMilitary(w, "career.courses.manage")

	local ok, _, enrolled = w.service:EnrollCourse(ACTOR, TARGET, "curso.tiro", "Tiro Basico")
	Harness.truthy(ok)
	Harness.equal(enrolled.status, "enrolled")

	local okDup, codeDup = w.service:EnrollCourse(ACTOR, TARGET, "curso.tiro", "Tiro Basico")
	Harness.falsy(okDup)
	Harness.equal(codeDup, "DUPLICATE")

	local okDone, _, completed = w.service:CompleteCourse(ACTOR, TARGET, "curso.tiro", { score = 95, note = "Aprovado" })
	Harness.truthy(okDone)
	Harness.equal(completed.status, "completed")
	Harness.equal(completed.score, 95)
	Harness.equal(w.service:Get(TARGET).counters.coursesCompleted, 1)

	local okAgain, codeAgain = w.service:CompleteCourse(ACTOR, TARGET, "curso.tiro")
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "NOT_ENROLLED")

	local okStatus = w.service:EnrollCourse(ACTOR, TARGET, "curso.ordem", "Ordem")
	Harness.truthy(okStatus)
	local okFail, _, failed = w.service:CompleteCourse(ACTOR, TARGET, "curso.ordem", { status = "failed" })
	Harness.truthy(okFail)
	Harness.equal(failed.status, "failed")
	Harness.equal(w.service:Get(TARGET).counters.coursesCompleted, 1, "reprovado nao conta como concluido")
end)

H:test("certificado exige curso concluido e nao duplica ativo", function()
	local w = makeWorld()
	allowMilitary(w, "career.courses.manage")
	allowMilitary(w, "career.certificates.issue")

	local okNoCourse, codeNoCourse = w.service:IssueCertificate(ACTOR, TARGET, "cert.tiro", "curso.tiro")
	Harness.falsy(okNoCourse)
	Harness.equal(codeNoCourse, "COURSE_NOT_COMPLETED")

	w.service:EnrollCourse(ACTOR, TARGET, "curso.tiro", "Tiro")
	w.service:CompleteCourse(ACTOR, TARGET, "curso.tiro", { score = 90 })

	local ok, _, record = w.service:IssueCertificate(ACTOR, TARGET, "cert.tiro", "curso.tiro", { expiresAt = w.clock.now() + 3600 })
	Harness.truthy(ok)
	Harness.equal(record.certificateId, "cert.tiro")

	local okDup, codeDup = w.service:IssueCertificate(ACTOR, TARGET, "cert.tiro", "curso.tiro")
	Harness.falsy(okDup)
	Harness.equal(codeDup, "DUPLICATE")

	local okStandalone = w.service:IssueCertificate(ACTOR, TARGET, "cert.honra")
	Harness.truthy(okStandalone, "certificado avulso sem curso e permitido")

	-- Expirado permite reemitir o mesmo id.
	w.clock.advance(4000)
	local okAgain = w.service:IssueCertificate(ACTOR, TARGET, "cert.tiro")
	Harness.truthy(okAgain)
end)

H:test("condecoracao pode se repetir como atos distintos", function()
	local w = makeWorld()
	allowMilitary(w, "career.decorations.grant")

	local ok1, _, first = w.service:GrantDecoration(ACTOR, TARGET, "medalha.merito", "Medalha de Merito", "Servico exemplar")
	Harness.truthy(ok1)
	local ok2, _, second = w.service:GrantDecoration(ACTOR, TARGET, "medalha.merito", "Medalha de Merito", "Segundo ato")
	Harness.truthy(ok2)
	Harness.falsy(first.id == second.id)
	Harness.equal(#w.service:Get(TARGET).decorations, 2)
	Harness.equal(w.service:Get(TARGET).counters.decorations, 2)
end)

H:test("advertencia emitida e reconhecida pelo proprio alvo", function()
	local w = makeWorld()
	allowMilitary(w, "career.warnings.issue")

	local ok, _, warning = w.service:IssueWarning(ACTOR, TARGET, "repreensao", "Falta de uniforme")
	Harness.truthy(ok)
	Harness.equal(warning.severity, "repreensao")

	local okAck, _, acked = w.service:AcknowledgeWarning(TARGET, warning.id)
	Harness.truthy(okAck)
	Harness.truthy(acked.acknowledgedAt)
	Harness.equal(acked.acknowledgedBy, TARGET.UserId)

	local okAgain, codeAgain = w.service:AcknowledgeWarning(TARGET, warning.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "ALREADY_ACKNOWLEDGED")

	local okOther, codeOther = w.service:AcknowledgeWarning(THIRD, warning.id)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "NOT_FOUND", "ficha de outro jogador nao tem essa advertencia")
end)

H:test("atividade: sistema sem ator e detalhe sanitizado", function()
	local w = makeWorld()

	local ok, _, record = w.service:LogActivity(nil, TARGET, "servico.guarda", { posto = "portao", minutos = 30, armado = true })
	Harness.truthy(ok)
	Harness.equal(record.actorUid, nil)
	Harness.equal(record.detail.posto, "portao")

	local okBad, codeBad = w.service:LogActivity(nil, TARGET, "servico.guarda", { aninhado = { 1 } })
	Harness.falsy(okBad)
	Harness.equal(codeBad, "INVALID_ARG")

	local okBig, codeBig = w.service:LogActivity(nil, TARGET, "servico.guarda", { chave_muito_longa_para_o_limite_de_id = 1 })
	Harness.falsy(okBig)
	Harness.equal(codeBig, "INVALID_ARG")
end)

H:test("atividade com ator exige permissao e hierarquia", function()
	local w = makeWorld()

	local ok, code = w.service:LogActivity(ACTOR, TARGET, "treinamento", nil)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	w.permissions:Allow("career.activity.log")
	w.permissions:SetLevel(ACTOR, 2)
	w.permissions:SetLevel(TARGET, 12)
	local ok2, code2 = w.service:LogActivity(ACTOR, TARGET, "treinamento", nil)
	Harness.falsy(ok2)
	Harness.equal(code2, "OUTRANKED")

	w.permissions:Allow("admin.commands")
	local ok3 = w.service:LogActivity(ACTOR, TARGET, "treinamento", nil)
	Harness.truthy(ok3)
end)

H:test("leitura: propria ficha, outra ficha e negacao auditada", function()
	local w = makeWorld()
	w.permissions:Allow("career.read")

	local ok, code, view = w.service:GetView(TARGET, TARGET)
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(view.userId, TARGET.UserId)

	local okOther, codeOther = w.service:GetView(TARGET, ACTOR)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "DENIED")
	Harness.equal(w.audit.records[#w.audit.records].outcome, "denied")

	w.permissions:Allow("career.read.others")
	local okOther2 = w.service:GetView(TARGET, ACTOR)
	Harness.truthy(okOther2)
end)

H:test("GetView sinaliza divergencia entre identidade e carreira", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")
	w.permissions:Allow("career.read")

	w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Merito")
	w.identity:Set(TARGET, { patente = "[Sd]", division = "[PR]", degraded = false })

	local ok, _, view = w.service:GetView(TARGET, TARGET)
	Harness.truthy(ok)
	Harness.equal(view.rank, "[Cb]")
	Harness.equal(view.identity.patente, "[Sd]")
	Harness.truthy(view.divergent.rank)
	Harness.falsy(view.divergent.unit)
end)

H:test("GetHistory filtra por categoria, janela e limite", function()
	local w = makeWorld()
	allowMilitary(w, "career.promote")
	allowMilitary(w, "career.transfer")

	w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Primeira")
	w.clock.advance(10)
	w.service:RecordTransfer(ACTOR, TARGET, "[PE]", "Transferido")
	w.clock.advance(10)
	w.service:RecordPromotion(ACTOR, TARGET, "[3° Sgt]", "Segunda")

	local all = w.service:GetHistory(TARGET)
	Harness.truthy(#all >= 4, "seed + 3 registros")
	Harness.truthy(all[1].at >= all[#all].at, "mais recente primeiro")

	local ranks = w.service:GetHistory(TARGET, { categories = { "rank" } })
	for _, entry in ipairs(ranks) do
		Harness.equal(entry.category, "rank")
	end

	local limited = w.service:GetHistory(TARGET, { limit = 2 })
	Harness.equal(#limited, 2)

	local transfers = w.service:GetHistory(TARGET, { categories = { "transfer" } })
	Harness.equal(#transfers, 1)
	Harness.equal(transfers[1].toUnit, "[PE]")

	local window = w.service:GetHistory(TARGET, { from = all[#all].at, to = all[#all].at })
	Harness.truthy(#window >= 1)
end)

H:test("limite de retencao arquiva excedente e conta descartes", function()
	local w = makeWorld({ config = { Limits = { history = 3 } } })
	allowMilitary(w, "career.promote")

	for _, rank in ipairs({ "[Cb]", "[3° Sgt]", "[2° Sgt]", "[1° Sgt]", "[ST]" }) do
		local ok = w.service:RecordPromotion(ACTOR, TARGET, rank, "Lote")
		Harness.truthy(ok)
	end

	local state = w.service:Get(TARGET)
	Harness.equal(#state.history, 3, "limite respeitado")
	Harness.equal(state.counters.dropped, 3, "seed + 5 registros - 3 retidos")
	Harness.equal(w.archive:Count(), 3, "excedente foi para o archive")
	Harness.equal(state.counters.promotions, 5, "contador preserva o total")
end)

H:test("falha do archive emite ArchiveFailed sem quebrar o registro", function()
	local w = makeWorld({ config = { Limits = { history = 2 } }, archiveFail = true })
	allowMilitary(w, "career.promote")

	local ok = w.service:RecordPromotion(ACTOR, TARGET, "[Cb]", "Um")
	Harness.truthy(ok)
	local ok2 = w.service:RecordPromotion(ACTOR, TARGET, "[3° Sgt]", "Dois")
	Harness.truthy(ok2, "carreira continua funcionando sem archive")
	Harness.truthy(#w.events:Of("Career.ArchiveFailed") >= 1)
end)

H:test("Release emite evento e aceita lixo sem erro", function()
	local w = makeWorld()
	w.service:Release(TARGET)
	Harness.equal(#w.events:Of("Career.Released"), 1)
	w.service:Release("nada")
	Harness.equal(#w.events:Of("Career.Released"), 1)
end)

H:finish()
