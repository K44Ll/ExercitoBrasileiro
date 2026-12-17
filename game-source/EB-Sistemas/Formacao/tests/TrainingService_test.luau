-- Testes do TrainingService: catalogo, turmas, inscricao, avaliacao,
-- certificacao (porta da carreira), leitura, retencao e falhas.
local Harness = require("./harness")
local Fakes = require("./fakes")
local TrainingSchema = require("../src/TrainingSchema")
local TrainingService = require("../src/TrainingService")

local H = Harness.new("Training")

local ACTOR = Fakes.player(1, "Sofia") -- instrutora
local TARGET = Fakes.player(2, "Alvo") -- aluno
local THIRD = Fakes.player(3, "Outro") -- segundo aluno
local OUTSIDER = Fakes.player(4, "Estranho") -- sem relacao com a turma

local function courseSpec(overrides)
	local spec = {
		id = "curso.basico",
		name = "Formacao Basica",
		description = "Curso teorico de entrada.",
		level = 2,
		minScore = 6,
		passRule = "average",
		durationMin = 60,
		seats = 10,
		modules = {
			{ id = "ordem", name = "Ordem unida", weight = 1, criteria = { "formacao", "disciplina" } },
			{ id = "tiro", name = "Tiro basico", weight = 3, criteria = { "precisao" } },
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
	TrainingService.Reset()

	local clock = Fakes.clock()
	local events = Fakes.eventSink()
	local audit = Fakes.audit()
	local permissions = Fakes.permission()
	local data = Fakes.data()
	data:RegisterNamespace(TrainingSchema.Namespaces.Training, TrainingSchema.NamespaceSpec())
	for _, player in ipairs({ ACTOR, TARGET, THIRD }) do
		data:Load(player)
	end
	local store = Fakes.store()
	local career = Fakes.career()

	if options.storeSeed then
		for key, value in pairs(options.storeSeed) do
			store.rows[key] = Fakes.deepCopy(value)
		end
	end

	local idSeq = 0
	TrainingService.Init({
		data = data,
		permissions = permissions,
		schema = TrainingSchema,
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
		config = options.config,
	})
	TrainingService.Start()

	return {
		service = TrainingService,
		clock = clock,
		events = events,
		audit = audit,
		permissions = permissions,
		data = data,
		store = store,
		career = career,
	}
end

local function grantTraining(w)
	for _, permission in ipairs({
		"training.read",
		"training.enroll",
		"training.manage",
		"training.instruct",
		"training.assess",
		"training.certify",
	}) do
		w.permissions:Allow(permission)
	end
	w.permissions:SetLevel(ACTOR, 12)
	w.permissions:SetLevel(TARGET, 3)
	w.permissions:SetLevel(THIRD, 3)
end

-- Cria curso, abre turma, inscreve o TARGET e (por padrao) inicia.
local function prepareClass(w, options)
	options = options or {}
	grantTraining(w)
	local okCourse, codeCourse, course = w.service:CreateCourse(ACTOR, courseSpec(options.course))
	assert(okCourse, codeCourse)
	local okClass, codeClass, class = w.service:OpenClass(ACTOR, course.id, { location = "academia" })
	assert(okClass, codeClass)
	local okEnlist, codeEnlist = w.service:Enlist(TARGET, class.id)
	assert(okEnlist, codeEnlist)
	if options.start ~= false then
		local okStart, codeStart = w.service:StartClass(ACTOR, class.id)
		assert(okStart, codeStart)
	end
	return class
end

-- ===== Catalogo =====

H:test("criar curso registra no store, evento e auditoria", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")

	local ok, code, course = w.service:CreateCourse(ACTOR, courseSpec())
	Harness.truthy(ok, code)
	Harness.equal(code, nil)
	Harness.equal(course.id, "curso.basico")
	Harness.equal(course.version, 1)
	Harness.equal(course.createdByUid, ACTOR.UserId)
	Harness.equal(w.store.rows.courses["curso.basico"].name, "Formacao Basica")
	Harness.equal(#w.events:Of("Training.CourseCreated"), 1)
	Harness.equal(w.audit.records[1].type, "training.course.create")
	Harness.equal(w.audit.records[1].outcome, "success")
	Harness.equal(w.service:GetCourse("curso.basico").level, 2)
end)

H:test("criar curso sem permissao e negado; duplicado e rejeitado", function()
	local w = makeWorld()

	local ok, code = w.service:CreateCourse(ACTOR, courseSpec())
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.equal(#w.events:Of("Training.Denied"), 1)
	Harness.equal(w.audit.records[#w.audit.records].outcome, "denied")

	w.permissions:Allow("training.manage")
	local ok2 = w.service:CreateCourse(ACTOR, courseSpec())
	Harness.truthy(ok2)
	local ok3, code3 = w.service:CreateCourse(ACTOR, courseSpec())
	Harness.falsy(ok3)
	Harness.equal(code3, "DUPLICATE")
end)

H:test("criar curso invalido devolve INVALID_ARG", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")

	local ok, code = w.service:CreateCourse(ACTOR, courseSpec({ modules = {} }))
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
	Harness.equal(w.service:GetCourse("curso.basico"), nil)
end)

H:test("atualizar curso incrementa versao; inexistente NOT_FOUND", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	local _, _, created = w.service:CreateCourse(ACTOR, courseSpec())

	local ok, code, updated = w.service:UpdateCourse(ACTOR, created.id, { minScore = 7 })
	Harness.truthy(ok, code)
	Harness.equal(updated.version, 2)
	Harness.equal(updated.minScore, 7)
	Harness.equal(updated.name, "Formacao Basica", "campos nao mexidos sao preservados")
	Harness.equal(#w.events:Of("Training.CourseUpdated"), 1)

	local ok2, code2 = w.service:UpdateCourse(ACTOR, "curso.naoexiste", { minScore = 7 })
	Harness.falsy(ok2)
	Harness.equal(code2, "NOT_FOUND")
end)

H:test("arquivar curso bloqueia novas turmas", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 12)
	local _, _, created = w.service:CreateCourse(ACTOR, courseSpec())

	local ok = w.service:ArchiveCourse(ACTOR, created.id)
	Harness.truthy(ok)
	Harness.falsy(w.service:GetCourse(created.id).active)

	local okClass, codeClass = w.service:OpenClass(ACTOR, created.id)
	Harness.falsy(okClass)
	Harness.equal(codeClass, "COURSE_INACTIVE")
end)

-- ===== Turmas =====

H:test("abrir turma com instrutor qualificado", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 12)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec())

	local ok, code, class = w.service:OpenClass(ACTOR, course.id, { location = "patio", seats = 5 })
	Harness.truthy(ok, code)
	Harness.contains(class.id, "TR-")
	Harness.equal(class.status, "scheduled")
	Harness.equal(class.seats, 5)
	Harness.equal(class.instructorUserId, ACTOR.UserId)
	Harness.equal(#w.events:Of("Training.ClassOpened"), 1)
	Harness.equal(w.audit.records[#w.audit.records].type, "training.class.open")

	local active = w.service:GetActiveClasses()
	Harness.equal(#active, 1)
	Harness.equal(active[1].id, class.id)
end)

H:test("abrir turma sem permissao ou sem nivel", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec())

	local ok, code = w.service:OpenClass(ACTOR, course.id)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 1) -- abaixo do nivel do curso (2)
	local ok2, code2 = w.service:OpenClass(ACTOR, course.id)
	Harness.falsy(ok2)
	Harness.equal(code2, "LEVEL_REQUIRED")

	w.permissions:SetLevel(ACTOR, 2)
	local ok3 = w.service:OpenClass(ACTOR, course.id)
	Harness.truthy(ok3)
end)

H:test("allowlist de instrutores bloqueia nao listado (staff passa)", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 12)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec({ instructors = { ["99"] = true } }))

	local ok, code = w.service:OpenClass(ACTOR, course.id)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	w.permissions:Allow("admin.commands")
	local ok2 = w.service:OpenClass(ACTOR, course.id)
	Harness.truthy(ok2)
end)

H:test("opId idempotente e limite de turmas ativas", function()
	local w = makeWorld({ config = { Limits = { activeClasses = 2 } } })
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 12)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec())

	local ok1, _, first = w.service:OpenClass(ACTOR, course.id, { opId = "op-1" })
	Harness.truthy(ok1)
	local ok2, code2, second = w.service:OpenClass(ACTOR, course.id, { opId = "op-1" })
	Harness.truthy(ok2)
	Harness.equal(code2, "DUPLICATE")
	Harness.equal(second.id, first.id)

	local ok3 = w.service:OpenClass(ACTOR, course.id)
	Harness.truthy(ok3, "segunda turma ativa")
	local ok4, code4 = w.service:OpenClass(ACTOR, course.id)
	Harness.falsy(ok4)
	Harness.equal(code4, "LIMIT_REACHED")
end)

-- ===== Inscricao =====

H:test("inscrever: sucesso, duplicado e turma cheia", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:Allow("training.enroll")
	w.permissions:SetLevel(ACTOR, 12)
	w.permissions:SetLevel(TARGET, 3)
	w.permissions:SetLevel(THIRD, 3)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec({ seats = 1 }))
	local _, _, class = w.service:OpenClass(ACTOR, course.id)

	local ok, code, entry = w.service:Enlist(TARGET, class.id)
	Harness.truthy(ok, code)
	Harness.equal(entry.status, "enrolled")

	local ok2, code2 = w.service:Enlist(TARGET, class.id)
	Harness.falsy(ok2)
	Harness.equal(code2, "ALREADY_ENROLLED")

	local ok3, code3 = w.service:Enlist(THIRD, class.id)
	Harness.falsy(ok3)
	Harness.equal(code3, "CLASS_FULL")
end)

H:test("inscrever: nivel e prerequisito", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:Allow("training.enroll")
	w.permissions:SetLevel(ACTOR, 12)
	w.permissions:SetLevel(TARGET, 3)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec({
		level = 5,
		prerequisites = { "curso.anterior" },
	}))
	local _, _, class = w.service:OpenClass(ACTOR, course.id)

	local ok, code = w.service:Enlist(TARGET, class.id)
	Harness.falsy(ok)
	Harness.equal(code, "LEVEL_REQUIRED")

	w.permissions:SetLevel(TARGET, 6)
	local ok2, code2 = w.service:Enlist(TARGET, class.id)
	Harness.falsy(ok2)
	Harness.equal(code2, "PREREQUISITE")

	w.career:MarkCompleted(TARGET, "curso.anterior")
	local ok3 = w.service:Enlist(TARGET, class.id)
	Harness.truthy(ok3)
end)

H:test("inscrever outro exige instrutor; instrutor nao e aluno da propria turma", function()
	local w = makeWorld()
	grantTraining(w)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec())
	local _, _, class = w.service:OpenClass(ACTOR, course.id)

	w.permissions:Revoke("training.instruct")
	local ok, code = w.service:Enlist(ACTOR, class.id, TARGET)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	w.permissions:Allow("training.instruct")
	local ok2 = w.service:Enlist(ACTOR, class.id, TARGET)
	Harness.truthy(ok2)

	local ok3, code3 = w.service:Enlist(ACTOR, class.id)
	Harness.falsy(ok3)
	Harness.equal(code3, "INSTRUCTOR_TARGET")
end)

H:test("desistencia grava turma e ficha; finalizado nao desiste", function()
	local w = makeWorld()
	local class = prepareClass(w)

	local ok = w.service:DropEnrollment(TARGET, class.id, nil, "Desistiu")
	Harness.truthy(ok)
	local record = w.service:GetRecord(TARGET)
	Harness.equal(record.enrollments[1].status, "dropped")
	Harness.equal(record.counters.dropped, 1)
	Harness.equal(w.service:GetClass(class.id).enrolled[tostring(TARGET.UserId)].status, "dropped")

	local okAgain = w.service:DropEnrollment(TARGET, class.id)
	Harness.truthy(okAgain, "retry idempotente")

	local okAssess, codeAssess = w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 8 })
	Harness.falsy(okAssess)
	Harness.equal(codeAssess, "ALREADY_FINALIZED")
end)

-- ===== Avaliacao =====

H:test("iniciar turma: ativa, minimo de alunos e autorizacao", function()
	local w = makeWorld()
	grantTraining(w)
	local _, _, course = w.service:CreateCourse(ACTOR, courseSpec())
	local _, _, class = w.service:OpenClass(ACTOR, course.id)

	local okEmpty, codeEmpty = w.service:StartClass(ACTOR, class.id)
	Harness.falsy(okEmpty)
	Harness.equal(codeEmpty, "INVALID_ARG", "sem aluno nao inicia")

	w.service:Enlist(TARGET, class.id)
	local okOther, codeOther = w.service:StartClass(THIRD, class.id)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "DENIED")

	local ok = w.service:StartClass(ACTOR, class.id)
	Harness.truthy(ok)
	Harness.equal(w.service:GetClass(class.id).status, "active")

	local okAgain, codeAgain = w.service:StartClass(ACTOR, class.id)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "CLASS_CLOSED")
end)

H:test("avaliar: instrutor grava, eventos e validacoes", function()
	local w = makeWorld()
	local class = prepareClass(w)

	local ok, code, assessment = w.service:Assess(ACTOR, class.id, TARGET, "ordem", {
		score = 8.5,
		criteria = { formacao = 9 },
		note = "Bom desempenho",
	})
	Harness.truthy(ok, code)
	Harness.equal(assessment.score, 8.5)
	Harness.equal(assessment.criteria.formacao, 9)
	Harness.equal(assessment.byUid, ACTOR.UserId)
	Harness.equal(#w.events:Of("Training.Assessed"), 1)

	local okSelf, codeSelf = w.service:Assess(ACTOR, class.id, ACTOR, "ordem", { score = 8 })
	Harness.falsy(okSelf)
	Harness.equal(codeSelf, "SELF_TARGET")

	local okBad, codeBad = w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 11 })
	Harness.falsy(okBad)
	Harness.equal(codeBad, "INVALID_ARG")

	local okModule, codeModule = w.service:Assess(ACTOR, class.id, TARGET, "inventado", { score = 8 })
	Harness.falsy(okModule)
	Harness.equal(codeModule, "UNKNOWN_MODULE")

	local okCriteria = w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 8, criteria = { inventado = 1 } })
	Harness.falsy(okCriteria)

	local okStudent, codeStudent = w.service:Assess(TARGET, class.id, THIRD, "ordem", { score = 8 })
	Harness.falsy(okStudent)
	Harness.equal(codeStudent, "DENIED")
end)

H:test("avaliar: correcao antes de finalizar e bloqueio depois", function()
	local w = makeWorld()
	local class = prepareClass(w)

	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	local ok = w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 8 })
	Harness.truthy(ok)
	Harness.equal(w.events:Last("Training.Assessed").corrected, true)
	Harness.equal(w.service:GetClass(class.id).enrolled[tostring(TARGET.UserId)].assessments.ordem.score, 8)

	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	w.service:Finalize(ACTOR, class.id, TARGET)

	local okAgain, codeAgain = w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 9 })
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "ALREADY_FINALIZED")
end)

H:test("finalizar: incompleto, aprovado com media ponderada e ficha", function()
	local w = makeWorld()
	local class = prepareClass(w)

	local okPending, codePending = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.falsy(okPending)
	Harness.equal(codePending, "INCOMPLETE_ASSESSMENT")

	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	local ok, code, finalized = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.truthy(ok, code)
	Harness.equal(finalized.finalScore, 7.5, "(6*1 + 8*3) / 4")
	Harness.equal(finalized.result, "approved")
	Harness.equal(#w.events:Of("Training.Approved"), 1)

	local record = w.service:GetRecord(TARGET)
	Harness.equal(record.enrollments[1].status, "approved")
	Harness.equal(record.enrollments[1].finalScore, 7.5)
	Harness.equal(record.counters.approved, 1)

	local okAgain, codeAgain = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.falsy(okAgain)
	Harness.equal(codeAgain, "ALREADY_FINALIZED")
end)

H:test("finalizar: reprovado e registrado como failed", function()
	local w = makeWorld()
	local class = prepareClass(w)

	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 4 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 5 })
	local ok, _, finalized = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.truthy(ok)
	Harness.equal(finalized.finalScore, 4.8)
	Harness.equal(finalized.result, "failed")
	Harness.equal(#w.events:Of("Training.Failed"), 1)
	Harness.equal(w.service:GetRecord(TARGET).counters.failed, 1)
end)

H:test("finalizar: falha do store e retry sem duplicar a ficha", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })

	w.store:FailNext("classes", 1)
	local ok, code = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(#w.service:GetRecord(TARGET).enrollments, 1, "ficha gravada antes da turma")

	local ok2 = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.truthy(ok2)
	local record = w.service:GetRecord(TARGET)
	Harness.equal(#record.enrollments, 1, "retry nao duplica")
	Harness.equal(record.counters.approved, 1, "contador nao dobra")
end)

H:test("finalizar: perfil nao carregado devolve NOT_LOADED", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })

	w.data:Unload(TARGET)
	local ok, code = w.service:Finalize(ACTOR, class.id, TARGET)
	Harness.falsy(ok)
	Harness.equal(code, "NOT_LOADED")
	Harness.equal(w.service:GetClass(class.id).enrolled[tostring(TARGET.UserId)].status, "enrolled")
end)

-- ===== Certificacao =====

H:test("certificar: aprovado, porta da carreira, certificado local e na turma", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	w.service:Finalize(ACTOR, class.id, TARGET)

	local ok, code, certificate = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.truthy(ok, code)
	Harness.equal(certificate.courseId, "curso.basico")
	Harness.equal(certificate.classId, class.id)
	Harness.equal(#w.career.calls, 1)
	Harness.equal(w.career.calls[1].spec.certificateId, certificate.certificateId)
	Harness.equal(w.career.calls[1].spec.courseId, "curso.basico")
	Harness.equal(w.career.calls[1].spec.score, 7.5)
	Harness.equal(w.service:GetRecord(TARGET).certificates[1].certificateId, certificate.certificateId)
	Harness.truthy(w.service:GetClass(class.id).enrolled[tostring(TARGET.UserId)].certifiedAt)
	Harness.equal(#w.events:Of("Training.Certified"), 1)

	local okAgain, codeAgain = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.truthy(okAgain)
	Harness.equal(codeAgain, "DUPLICATE")
	Harness.equal(#w.career.calls, 1, "nao chama a carreira de novo")
end)

H:test("certificar: exige aprovacao e porta da carreira", function()
	local w = makeWorld({ career = false })
	local class = prepareClass(w)

	local okPending, codePending = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.falsy(okPending)
	Harness.equal(codePending, "NOT_APPROVED")

	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	w.service:Finalize(ACTOR, class.id, TARGET)
	local okNoPort, codeNoPort = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.falsy(okNoPort)
	Harness.equal(codeNoPort, "NOT_READY", "sem CareerService nao certifica")
end)

H:test("certificar: rejeicao da carreira nao grava certificado e permite retry", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	w.service:Finalize(ACTOR, class.id, TARGET)

	w.career.failNext = 1
	w.career.failCode = "COURSE_NOT_COMPLETED"
	local ok, code, detail = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.falsy(ok)
	Harness.equal(code, "CAREER_REJECTED")
	Harness.equal(detail.code, "COURSE_NOT_COMPLETED")
	Harness.equal(#w.service:GetRecord(TARGET).certificates, 0)
	Harness.equal(w.service:GetClass(class.id).enrolled[tostring(TARGET.UserId)].certificateId, nil)
	Harness.equal(#w.events:Of("Training.CertifyFailed"), 1)

	local okRetry = w.service:Certify(ACTOR, class.id, TARGET)
	Harness.truthy(okRetry, "retry depois da falha")
	Harness.equal(#w.service:GetRecord(TARGET).certificates, 1)
end)

H:test("certificar com validade em dias", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Assess(ACTOR, class.id, TARGET, "ordem", { score = 6 })
	w.service:Assess(ACTOR, class.id, TARGET, "tiro", { score = 8 })
	w.service:Finalize(ACTOR, class.id, TARGET)

	local now = w.clock.now()
	local ok, _, certificate = w.service:Certify(ACTOR, class.id, TARGET, { validityDays = 30 })
	Harness.truthy(ok)
	Harness.equal(certificate.expiresAt, now + 30 * 86400)
	Harness.equal(w.career.calls[1].spec.expiresAt, now + 30 * 86400)
end)

-- ===== Leitura =====

H:test("GetView: propria ficha, terceiro negado e permitido", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.permissions:Allow("training.read")

	local ok, code, view = w.service:GetView(TARGET, TARGET)
	Harness.truthy(ok, code)
	Harness.equal(view.userId, TARGET.UserId)
	Harness.equal(#view.currentClasses, 1)
	Harness.equal(view.currentClasses[1].classId, class.id)

	local okOther, codeOther = w.service:GetView(TARGET, ACTOR)
	Harness.falsy(okOther)
	Harness.equal(codeOther, "DENIED")
	Harness.equal(w.audit.records[#w.audit.records].outcome, "denied")

	w.permissions:Allow("training.read.others")
	local okOther2 = w.service:GetView(TARGET, ACTOR)
	Harness.truthy(okOther2)
end)

H:test("GetClassView: instrutor completo, aluno mascarado e sem relacao negado", function()
	local w = makeWorld()
	local class = prepareClass(w)
	w.service:Enlist(THIRD, class.id)

	local ok, code, full = w.service:GetClassView(ACTOR, class.id)
	Harness.truthy(ok, code)
	Harness.equal(#full.students, 2)
	Harness.falsy(full.students[1].masked)
	Harness.truthy(full.canAssess)

	local okSelf, _, own = w.service:GetClassView(TARGET, class.id)
	Harness.truthy(okSelf)
	for _, student in ipairs(own.students) do
		if student.userId == TARGET.UserId then
			Harness.falsy(student.masked)
		else
			Harness.truthy(student.masked, "colega mascarado")
			Harness.equal(student.assessments, nil)
		end
	end

	local okOutsider, codeOutsider = w.service:GetClassView(OUTSIDER, class.id)
	Harness.falsy(okOutsider)
	Harness.equal(codeOutsider, "DENIED")
end)

H:test("GetCourses e GetActiveClasses: filtros e payload congelado", function()
	local w = makeWorld()
	w.permissions:Allow("training.manage")
	w.permissions:Allow("training.instruct")
	w.permissions:SetLevel(ACTOR, 12)
	w.service:CreateCourse(ACTOR, courseSpec())
	w.service:CreateCourse(ACTOR, courseSpec({ id = "curso.avancado", name = "Avancado", level = 5 }))

	local all = w.service:GetCourses()
	Harness.equal(#all, 2)
	Harness.equal(all[1].level, 2, "ordenado por nivel")
	local advanced = w.service:GetCourses({ level = 5 })
	Harness.equal(#advanced, 1)

	local okWrite = pcall(function()
		all[1].name = "Alterado"
	end)
	Harness.falsy(okWrite, "payload congelado")

	w.service:ArchiveCourse(ACTOR, "curso.avancado")
	Harness.equal(#w.service:GetCourses(), 1, "arquivado some do catalogo padrao")
	Harness.equal(#w.service:GetCourses({ includeInactive = true }), 2)

	local _, _, class = w.service:OpenClass(ACTOR, "curso.basico")
	local active = w.service:GetActiveClasses()
	Harness.equal(#active, 1)
	Harness.equal(active[1].id, class.id)
	Harness.equal(active[1].enrolled, 0)
end)

H:test("Release emite evento e aceita entrada invalida", function()
	local w = makeWorld()
	w.service:Release(TARGET)
	Harness.equal(#w.events:Of("Training.Released"), 1)
	w.service:Release("nada")
	Harness.equal(#w.events:Of("Training.Released"), 1)
end)

H:test("carga do store descarta registros invalidos", function()
	local w = makeWorld({
		storeSeed = {
			courses = {
				["curso.ruim"] = { id = "curso.ruim", name = "Sem o resto" },
			},
			classes = {
				["TR-ruim"] = { id = "TR-ruim", status = "inventado" },
			},
		},
	})
	Harness.equal(w.service:GetCourse("curso.ruim"), nil)
	Harness.equal(w.service:GetClass("TR-ruim"), nil)
	Harness.equal(#w.service:GetCourses({ includeInactive = true }), 0)
end)

H:finish()
