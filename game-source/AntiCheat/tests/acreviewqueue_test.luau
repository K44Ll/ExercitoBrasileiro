-- Testes de ACReviewQueue: estados, merge, claim, CAS, duplo controle,
-- notas, fila, retencao e RTBF.
local Harness = require("./harness")
local ACEventBus = require("../src/ACEventBus")
local ACMetrics = require("../src/ACMetrics")
local ACReviewQueue = require("../src/ACReviewQueue")

local H = Harness.new("Queue")

local NOW = 1700000000
local ADMIN_A = 1001
local ADMIN_B = 2002
local ADMIN_C = 3003

local function newQueue(overrides)
	local options = {
		clock = function()
			return NOW
		end,
	}
	for key, value in overrides or {} do
		options[key] = value
	end
	return ACReviewQueue.New(options)
end

local function openCase(queue, overrides)
	local spec = {
		uid = 42,
		nome = "jogador",
		score = 60,
		severidade = "high",
		regras = { "COMBAT_DMG_NO_LOS" },
		eventos = { "ev1" },
	}
	for key, value in overrides or {} do
		spec[key] = value
	end
	return queue:Open(spec)
end

H:test("RQ-01 abre caso com estado e prioridade", function()
	local queue = newQueue()
	local caseId, err = openCase(queue)
	Harness.truthy(caseId ~= nil, "id")
	Harness.equal(err, nil)
	local record = queue:Get(caseId)
	Harness.equal(record.status, "aberto")
	Harness.equal(record.ver, 1)
	Harness.equal(record.alvo.uid, 42)
	Harness.equal(record.prioridade, 3 * 1000000 + 60 * 1000 + 1)
	Harness.equal(#queue:List("aberto"), 1)
end)

H:test("RQ-02 spec invalida e recusada", function()
	local queue = newQueue()
	Harness.equal(queue:Open(nil), nil)
	Harness.equal(queue:Open({ uid = 1.5 }), nil)
	Harness.equal(queue:Open({ uid = 1, regras = "x" }), nil)
end)

H:test("RQ-03 merge de caso duplicado na janela", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	local second = openCase(queue, { eventos = { "ev2" }, score = 80 })
	Harness.equal(second, caseId)
	local record = queue:Get(caseId)
	Harness.equal(record.resumo.nEventos, 2)
	Harness.equal(record.resumo.score, 80)
	Harness.equal(#queue:List("aberto"), 1)
end)

H:test("RQ-04 regra diferente abre outro caso e cap limita", function()
	local queue = newQueue()
	local first = openCase(queue)
	local second = openCase(queue, { regras = { "MOV_SPEED" } })
	Harness.truthy(second ~= first, "casos distintos")
	local third, err = openCase(queue, { regras = { "REMOTE_ARG" } })
	Harness.equal(third, nil)
	Harness.contains(err, "limite")
end)

H:test("RQ-05 claim exclusivo com expiracao", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:Claim(caseId, ADMIN_A))
	local ok, err = queue:Claim(caseId, ADMIN_B)
	Harness.falsy(ok)
	Harness.contains(err, "claim")
	Harness.truthy(queue:Release(caseId, ADMIN_A))
	Harness.truthy(queue:Claim(caseId, ADMIN_B))
end)

H:test("RQ-06 claim expirado pode ser retomado", function()
	local current = NOW
	local queue = newQueue({
		clock = function()
			return current
		end,
	})
	local caseId = openCase(queue)
	Harness.truthy(queue:Claim(caseId, ADMIN_A, 10))
	current = NOW + 11
	Harness.truthy(queue:Claim(caseId, ADMIN_B))
end)

H:test("RQ-07 decisao confirmado e transicao invalida", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:Decide(caseId, ADMIN_A, "confirmado", "evidencia ok"))
	local record = queue:Get(caseId)
	Harness.equal(record.status, "confirmado")
	Harness.equal(record.decisoes[1].acao, "confirmar")
	local ok = queue:Decide(caseId, ADMIN_A, "confirmado")
	Harness.falsy(ok)
	Harness.falsy(queue:Decide(caseId, ADMIN_A, "hack"))
end)

H:test("RQ-08 decisao com claim de outro admin e recusada", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:Claim(caseId, ADMIN_A))
	local ok, err = queue:Decide(caseId, ADMIN_B, "confirmado")
	Harness.falsy(ok)
	Harness.contains(err, "transicao")
end)

H:test("RQ-09 compare-and-set por versao", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	local version = queue:Get(caseId).ver
	Harness.truthy(queue:AddNote(caseId, ADMIN_A, "nota"))
	local ok, err = queue:Decide(caseId, ADMIN_A, "confirmado", nil, version)
	Harness.falsy(ok)
	Harness.contains(err, "versao")
end)

H:test("RQ-10 aplica ban temporario", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	local ok = queue:Apply(caseId, ADMIN_A, { tipo = "ban_temp", duracao = 3600, motivo = "teste" }, "ban-ref-1")
	Harness.truthy(ok)
	local record = queue:Get(caseId)
	Harness.equal(record.status, "aplicado")
	Harness.equal(record.acao.tipo, "ban_temp")
	Harness.equal(record.acao.ref, "ban-ref-1")
	Harness.equal(record.acao.duracao, 3600)
end)

H:test("RQ-11 duplo controle para ban permanente", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	local ok, err = queue:Apply(caseId, ADMIN_A, { tipo = "ban_perm" }, "ban-ref")
	Harness.falsy(ok)
	Harness.contains(err, "segundo aprovador")
	Harness.truthy(queue:Apply(caseId, ADMIN_B, { tipo = "ban_perm" }, "ban-ref-2"))
end)

H:test("RQ-12 duplo controle desligavel por config", function()
	local queue = newQueue({ config = { duploControlePermaban = false } })
	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	Harness.truthy(queue:Apply(caseId, ADMIN_A, { tipo = "ban_perm" }, "ban-ref"))
end)

H:test("RQ-13 acoes invalidas sao recusadas", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	Harness.falsy(queue:Apply(caseId, ADMIN_A, { tipo = "ban_temp", duracao = 1 }))
	Harness.falsy(queue:Apply(caseId, ADMIN_A, { tipo = "ban_temp", duracao = 10 ^ 9 }))
	Harness.falsy(queue:Apply(caseId, ADMIN_A, { tipo = "ban_perm", duracao = 60 }))
	Harness.falsy(queue:Apply(caseId, ADMIN_A, { tipo = "explodir" }))
end)

H:test("RQ-14 reversao registra data e estado", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	queue:Apply(caseId, ADMIN_A, { tipo = "kick" }, "kick-ref")
	Harness.truthy(queue:Revert(caseId, ADMIN_B, "erro de analise"))
	local record = queue:Get(caseId)
	Harness.equal(record.status, "revertido")
	Harness.truthy(record.acao.revertida ~= nil)
	Harness.equal(record.decisoes[#record.decisoes].acao, "reverter")
end)

H:test("RQ-15 nota e sanitizada e limitada", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:AddNote(caseId, ADMIN_A, string.rep("a", 600)))
	local record = queue:Get(caseId)
	local note = record.decisoes[#record.decisoes].nota
	Harness.truthy(#note <= 503, "tamanho da nota")
	Harness.truthy(queue:AddNote(caseId, ADMIN_A, "texto\0com controle"))
	record = queue:Get(caseId)
	Harness.falsy(string.find(record.decisoes[#record.decisoes].nota, "\0", 1, true), "sem controle")
	local ok = queue:AddNote(caseId, ADMIN_A, nil)
	Harness.falsy(ok)
end)

H:test("RQ-16 lista ordenada por prioridade", function()
	local queue = newQueue()
	openCase(queue, { uid = 1, severidade = "low", score = 10, regras = { "REMOTE_ARG" } })
	openCase(queue, { uid = 2, severidade = "critical", score = 90, regras = { "ECON_GRANT_NO_SOURCE" } })
	openCase(queue, { uid = 3, severidade = "medium", score = 50, regras = { "MOV_SPEED" } })
	local list = queue:List("aberto")
	Harness.equal(list[1].alvo.uid, 2)
	Harness.equal(list[2].alvo.uid, 3)
	Harness.equal(list[3].alvo.uid, 1)
	Harness.equal(#queue:List("aberto", 1), 1)
end)

H:test("RQ-17 arquivamento e expurgo por retencao", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:Archive(caseId, "teste"))
	Harness.equal(queue:Get(caseId).status, "arquivado")
	local removed = queue:PurgeClosed(NOW + 200 * 86400)
	Harness.equal(removed, 1)
	Harness.equal(queue:Get(caseId), nil)
end)

H:test("RQ-18 caso aberto antigo e arquivado", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	queue:PurgeClosed(NOW + 31 * 86400)
	Harness.equal(queue:Get(caseId).status, "arquivado")
end)

H:test("RQ-19 merge explicito", function()
	local queue = newQueue()
	local first = openCase(queue)
	local second = openCase(queue, { regras = { "MOV_SPEED" }, uid = 43 })
	Harness.truthy(queue:Merge(second, first, ADMIN_A))
	local record = queue:Get(second)
	Harness.equal(record.status, "merged")
	Harness.equal(record.mergeInto, first)
end)

H:test("RQ-20 RTBF redige o caso", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.truthy(queue:RedactForErasure(caseId, "hash-do-uid"))
	local record = queue:Get(caseId)
	Harness.equal(record.alvo.uid, 0)
	Harness.equal(record.alvo.nome, "[redigido]")
	Harness.equal(record.alvo.uidHash, "hash-do-uid")
	Harness.equal(#record.eventos, 0)
	Harness.equal(record.status, "aberto")
end)

H:test("RQ-21 metricas e barramento injetados", function()
	local metrics = ACMetrics.New()
	local bus = ACEventBus.New()
	local published = {}
	bus:Subscribe("Case", function(event)
		table.insert(published, event.type)
	end)
	local queue = newQueue({ metrics = metrics, bus = bus })

	local caseId = openCase(queue)
	queue:Decide(caseId, ADMIN_A, "confirmado")
	queue:Apply(caseId, ADMIN_A, { tipo = "kick" }, "ref")

	local snapshot = metrics:Snapshot()
	Harness.equal(snapshot.counters["case.opened"], 1)
	Harness.equal(snapshot.counters["case.confirmado"], 1)
	Harness.equal(snapshot.counters["case.aplicado"], 1)
	Harness.equal(published[1], "opened")
	Harness.equal(published[2], "decision")
	Harness.equal(published[3], "applied")
end)

H:test("RQ-22 taxa de falso positivo pelo uso real", function()
	local metrics = ACMetrics.New()
	local queue = newQueue({ metrics = metrics })
	local first = openCase(queue, { uid = 1 })
	queue:Decide(first, ADMIN_A, "confirmado")
	local second = openCase(queue, { uid = 2 })
	queue:Decide(second, ADMIN_A, "falso_positivo")
	Harness.near(metrics:FalsePositiveRate(), 0.5, 1e-9)
end)

H:test("RQ-23 id de caso invalido nunca acessa a store", function()
	local queue = newQueue()
	Harness.equal(queue:Get("../../etc"), nil)
	Harness.falsy(queue:Claim("x", ADMIN_A))
	Harness.falsy(queue:Decide("x", ADMIN_A, "confirmado"))
end)

H:test("RQ-24 admin invalido e recusado", function()
	local queue = newQueue()
	local caseId = openCase(queue)
	Harness.falsy(queue:Claim(caseId, 1.5))
	Harness.falsy(queue:Decide(caseId, -1, "confirmado"))
end)

H:finish()
