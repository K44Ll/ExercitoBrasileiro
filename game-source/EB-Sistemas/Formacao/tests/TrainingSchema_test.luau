-- Testes do TrainingSchema: payload, validacao, migracao, cursos/turmas e helpers.
local Harness = require("./harness")
local TrainingSchema = require("../src/TrainingSchema")

local H = Harness.new("Schema")

local function baseCourse(overrides)
	local course = {
		id = "curso.basico",
		name = "Formacao Basica",
		description = "Curso teorico de entrada.",
		level = 2,
		minScore = 6,
		passRule = "average",
		durationMin = 60,
		seats = 10,
		prerequisites = {},
		modules = {
			{ id = "ordem", name = "Ordem unida", weight = 1, criteria = { "formacao", "disciplina" } },
			{ id = "tiro", name = "Tiro basico", weight = 3, criteria = { "precisao" } },
		},
		active = true,
		createdByUid = 1,
		createdAt = 100,
		updatedAt = 100,
		version = 1,
	}
	if overrides then
		for key, value in pairs(overrides) do
			course[key] = value
		end
	end
	return course
end

local function baseClass(overrides)
	local class = {
		id = "TR-1000-1",
		courseId = "curso.basico",
		courseName = "Formacao Basica",
		instructorUserId = 1,
		instructorName = "Sofia",
		location = "academia",
		seats = 10,
		status = "active",
		startsAt = 1000,
		enrolled = {
			["2"] = {
				userId = 2,
				name = "Alvo",
				at = 1000,
				status = "enrolled",
				assessments = {
					ordem = { score = 8, criteria = { formacao = 9 }, at = 1001, byUid = 1 },
				},
			},
		},
		createdByUid = 1,
		createdAt = 1000,
	}
	if overrides then
		for key, value in pairs(overrides) do
			class[key] = value
		end
	end
	return class
end

H:test("defaults validos e versao atual", function()
	local value = TrainingSchema.Defaults()
	Harness.equal(value.schemaVersion, TrainingSchema.VERSION)
	Harness.equal(TrainingSchema.VERSION, 1)
	Harness.truthy(TrainingSchema.Validate(value))
	Harness.equal(#value.enrollments, 0)
	Harness.equal(#value.certificates, 0)
	Harness.equal(value.lastSeq, 0)
	Harness.equal(value.counters.approved, 0)
end)

H:test("normalize preenche campos, sobe lastSeq e copia em profundidade", function()
	local source = {
		enrollments = {
			{ seq = 3, id = "enrollment-3", classId = "TR-1", courseId = "curso.basico", courseName = "Basica", status = "approved", at = 10 },
		},
		counters = { approved = 1 },
	}
	local state = TrainingSchema.Normalize(source)
	Harness.equal(state.schemaVersion, 1)
	Harness.equal(state.lastSeq, 3, "lastSeq sobe para o maior seq")
	Harness.equal(state.counters.approved, 1)
	Harness.equal(state.counters.certificates, 0, "contador ausente volta ao default")

	state.enrollments[1].courseName = "Alterado"
	Harness.equal(source.enrollments[1].courseName, "Basica", "normalize nao compartilha tabelas")
	Harness.falsy(state == source, "objeto novo")
end)

H:test("normalize de lixo devolve defaults", function()
	local state = TrainingSchema.Normalize("nada")
	Harness.truthy(TrainingSchema.Validate(state))
end)

H:test("validate rejeita versao, registro invalido e lista com buraco", function()
	local good = TrainingSchema.Defaults()
	Harness.truthy(TrainingSchema.Validate(good))

	local wrongVersion = TrainingSchema.Defaults()
	wrongVersion.schemaVersion = 99
	local ok, why = TrainingSchema.Validate(wrongVersion)
	Harness.falsy(ok)
	Harness.equal(why, "schemaVersion")

	local badRecord = TrainingSchema.Defaults()
	badRecord.enrollments[1] = { seq = 1, id = "e-1", at = 0, classId = "TR-1", courseId = "curso.basico", courseName = "Basica", status = "inventado" }
	local ok2, why2 = TrainingSchema.Validate(badRecord)
	Harness.falsy(ok2)
	Harness.equal(why2, "enrollments[1]")

	local hole = TrainingSchema.Defaults()
	hole.certificates[1] = { seq = 2, id = "c-2", at = 0, certificateId = "CERT-1", courseId = "curso.basico" }
	hole.certificates[3] = { seq = 3, id = "c-3", at = 0, certificateId = "CERT-2", courseId = "curso.basico" }
	Harness.falsy(TrainingSchema.Validate(hole), "lista com buraco e rejeitada")
end)

H:test("migracao v0 importa cursos legados", function()
	local state = TrainingSchema.Migrate({
		cursos = {
			{ curso = "curso.tiro", nome = "Tiro", nota = 8.5, aprovado = true, at = 100 },
			{ curso = "curso.ordem", nome = "Ordem", nota = 4, aprovado = false, at = 200 },
			{ curso = "com espaco", nome = "Ignorado" },
		},
	}, 0)
	Harness.equal(#state.enrollments, 2, "curso com id invalido e ignorado")
	Harness.equal(state.enrollments[1].status, "approved")
	Harness.equal(state.enrollments[1].finalScore, 8.5)
	Harness.equal(state.enrollments[2].status, "failed")
	Harness.equal(state.counters.approved, 1)
	Harness.equal(state.counters.failed, 1)
	Harness.equal(state.lastSeq, 2)
	Harness.equal(state.migratedFrom, 0)
	Harness.truthy(TrainingSchema.Validate(state))
end)

H:test("migrate de versao futura apenas normaliza", function()
	local future = TrainingSchema.Defaults()
	future.counters.approved = 7
	local state = TrainingSchema.Migrate(future, 1)
	Harness.equal(state.counters.approved, 7)
end)

H:test("helpers: texto, id, uid e nota", function()
	Harness.equal(TrainingSchema.CleanText("  ola  "), "ola")
	Harness.equal(TrainingSchema.CleanText("   "), nil)
	Harness.equal(TrainingSchema.CleanText(nil), nil)
	Harness.equal(TrainingSchema.CleanText("abcdef", 3), "abc")
	Harness.truthy(TrainingSchema.IsId("curso.basico-01"))
	Harness.falsy(TrainingSchema.IsId("com espaco"))
	Harness.falsy(TrainingSchema.IsId(""))
	Harness.falsy(TrainingSchema.IsId(123))
	Harness.truthy(TrainingSchema.IsUid(0))
	Harness.falsy(TrainingSchema.IsUid(-1))
	Harness.falsy(TrainingSchema.IsUid(1.5))
	Harness.truthy(TrainingSchema.IsScore(0))
	Harness.truthy(TrainingSchema.IsScore(10))
	Harness.falsy(TrainingSchema.IsScore(10.1))
	Harness.falsy(TrainingSchema.IsScore(-1))
	Harness.falsy(TrainingSchema.IsScore("8"))
	Harness.equal(TrainingSchema.Round1(7.44), 7.4)
	Harness.equal(TrainingSchema.Round1(7.45), 7.5)
end)

H:test("media ponderada e regra de aprovacao", function()
	local modules = {
		{ id = "a", weight = 1 },
		{ id = "b", weight = 3 },
	}
	Harness.equal(TrainingSchema.WeightedScore(modules, { a = 6, b = 8 }), 7.5)
	Harness.equal(TrainingSchema.WeightedScore(modules, { a = 6 }), nil, "modulo sem nota")
	Harness.equal(TrainingSchema.WeightedScore(modules, {}), nil)

	local course = { minScore = 6, passRule = "average" }
	Harness.truthy(TrainingSchema.IsApproved(course, modules, { a = 6, b = 8 }, 7.5))
	Harness.falsy(TrainingSchema.IsApproved(course, modules, { a = 4, b = 6.6 }, 5.95))

	local strict = { minScore = 6, passRule = "all_modules" }
	Harness.falsy(TrainingSchema.IsApproved(strict, modules, { a = 8, b = 5 }, 5.75))
	Harness.truthy(TrainingSchema.IsApproved(strict, modules, { a = 6, b = 8 }, 7.5))
end)

H:test("ValidateCourse aceita curso completo", function()
	local ok, why = TrainingSchema.ValidateCourse(baseCourse())
	Harness.truthy(ok, why)
end)

H:test("ValidateCourse rejeita modulos duplicados, sem modulos e nota fora da faixa", function()
	local ok = TrainingSchema.ValidateCourse(baseCourse({ modules = {} }))
	Harness.falsy(ok, "sem modulos")

	local duplicated = baseCourse({
		modules = {
			{ id = "ordem", name = "A", weight = 1, criteria = {} },
			{ id = "ordem", name = "B", weight = 1, criteria = {} },
		},
	})
	Harness.falsy(TrainingSchema.ValidateCourse(duplicated), "modulo duplicado")

	Harness.falsy(TrainingSchema.ValidateCourse(baseCourse({ minScore = 11 })), "nota minima fora de 0..10")
	Harness.falsy(TrainingSchema.ValidateCourse(baseCourse({ level = 0 })), "nivel invalido")
	Harness.falsy(TrainingSchema.ValidateCourse(baseCourse({ passRule = "inventada" })))
	Harness.falsy(TrainingSchema.ValidateCourse(baseCourse({ prerequisites = { "a", "a" } })), "prerequisito duplicado")
	Harness.falsy(TrainingSchema.ValidateCourse("nada"))
end)

H:test("ValidateClass aceita turma valida e rejeita status/avaliacao invalidos", function()
	local ok, why = TrainingSchema.ValidateClass(baseClass())
	Harness.truthy(ok, why)

	Harness.falsy(TrainingSchema.ValidateClass(baseClass({ status = "aberta" })))

	local badAssessment = baseClass()
	badAssessment.enrolled["2"].assessments.ordem.score = 11
	Harness.falsy(TrainingSchema.ValidateClass(badAssessment), "nota da avaliacao fora da faixa")

	local badKey = baseClass()
	badKey.enrolled = { ["2"] = { userId = 99, name = "X", at = 1, status = "enrolled", assessments = {} } }
	Harness.falsy(TrainingSchema.ValidateClass(badKey), "chave do mapa nao bate com userId")

	local badResult = baseClass()
	badResult.enrolled["2"].status = "approved"
	badResult.enrolled["2"].result = "approved"
	Harness.falsy(TrainingSchema.ValidateClass(badResult), "resultado sem nota/finalizacao")
end)

H:test("NamespaceSpec e catalogos expostos", function()
	local spec = TrainingSchema.NamespaceSpec()
	Harness.equal(spec.version, TrainingSchema.VERSION)
	Harness.equal(type(spec.migrate), "function")
	Harness.equal(type(spec.validate), "function")
	Harness.truthy(spec.validate(spec.default))
	Harness.equal(TrainingSchema.Namespaces.Training, "training")
	Harness.equal(TrainingSchema.Namespaces.Store, "EBTraining_v1")
	Harness.equal(TrainingSchema.Events.Certified, "Training.Certified")
	Harness.truthy(TrainingSchema.PassRules.average)
	Harness.truthy(TrainingSchema.RosterStatuses.enrolled)
	Harness.falsy(TrainingSchema.RecordStatuses.enrolled, "a ficha do aluno so guarda resultado final")
end)

H:finish()
