-- Integracao: ACEvidence -> ACEventBus -> ACAuditLog -> ACReviewQueue -> ACMetrics.
local Harness = require("./harness")
local ACEvidence = require("../src/ACEvidence")
local ACEventBus = require("../src/ACEventBus")
local ACMetrics = require("../src/ACMetrics")
local ACAuditLog = require("../src/ACAuditLog")
local ACReviewQueue = require("../src/ACReviewQueue")

local H = Harness.new("Integr")

local NOW = 1700000000

local function build()
	local bus = ACEventBus.New()
	local metrics = ACMetrics.New()
	local eventStore = ACAuditLog.NewMemoryStore()
	local caseStore = ACReviewQueue.NewMemoryStore()
	local audit = ACAuditLog.New({
		codec = ACEvidence,
		store = eventStore,
		clock = function()
			return NOW
		end,
		hmacKey = "chave-de-integracao",
		sessionId = "srv1",
		metrics = metrics,
	})
	local queue = ACReviewQueue.New({
		store = caseStore,
		clock = function()
			return NOW
		end,
		metrics = metrics,
		bus = bus,
	})
	-- Bootstrap: evidencia valida vai para a auditoria.
	bus:SubscribeAll(function(event)
		if ACEvidence.IsValid(event) then
			audit:Record(event)
		end
	end)
	return { bus = bus, metrics = metrics, audit = audit, queue = queue, eventStore = eventStore }
end

local function evidence()
	return ACEvidence.New({
		timestamp = NOW,
		userId = 77,
		category = "Combat",
		source = "ServerScriptService.ACS_Server.Damage",
		ruleId = "COMBAT_DMG_NO_LOS",
		severity = "high",
		data = { distancia = 300, arma = "FN FAL" },
	})
end

H:test("INT-01 evidencia alimenta a auditoria", function()
	local world = build()
	Harness.truthy(world.bus:Publish(evidence()))
	Harness.equal(world.audit:GetBuffered(), 1)
	Harness.equal(world.audit:Flush(), 1)
	local part = world.eventStore:GetAsync("log/srv1/1")
	Harness.equal(#part.registros, 1)
	Harness.equal(part.registros[1].rule, "COMBAT_DMG_NO_LOS")
	Harness.equal(world.metrics:Snapshot().counters["audit.recorded"], 1)
end)

H:test("INT-02 evento invalido nao entra na auditoria", function()
	local world = build()
	Harness.truthy(world.bus:Publish({ category = "Combat" }))
	Harness.equal(world.audit:GetBuffered(), 0)
end)

H:test("INT-03 caso revisado de ponta a ponta", function()
	local world = build()
	world.bus:Publish(evidence())
	world.audit:Flush()
	local record = world.eventStore:GetAsync("log/srv1/1").registros[1]

	local caseId = world.queue:Open({
		uid = record.uid,
		nome = "jogador",
		score = 70,
		severidade = record.sev,
		regras = { record.rule },
		eventos = { record.id },
	})
	Harness.truthy(caseId ~= nil)
	world.queue:Decide(caseId, 1001, "confirmado", "ok")
	world.queue:Apply(caseId, 1001, { tipo = "kick" }, "kick-ref")

	local snapshot = world.metrics:Snapshot()
	Harness.equal(snapshot.counters["case.opened"], 1)
	Harness.equal(snapshot.counters["case.confirmado"], 1)
	Harness.equal(snapshot.counters["case.aplicado"], 1)
end)

H:test("INT-04 RTBF atravessa log e fila", function()
	local world = build()
	local event = evidence()
	world.bus:Publish(event)
	world.audit:Flush()

	local record = world.eventStore:GetAsync("log/srv1/1").registros[1]
	local caseId = world.queue:Open({
		uid = event.userId,
		nome = "jogador",
		score = 50,
		severidade = "high",
		regras = { event.ruleId },
		eventos = { record.id },
	})
	-- O registro que encaminha o caso carrega o caseId no indice do jogador.
	world.audit:Record(event, { caseId = caseId })
	world.audit:Flush()

	local summary, err = world.audit:EraseUser(event.userId, {
		caseHandler = function(id, uidHash)
			return world.queue:RedactForErasure(id, uidHash)
		end,
	})
	Harness.equal(err, nil)
	Harness.equal(summary.casos, 1)

	local caseRecord = world.queue:Get(caseId)
	Harness.equal(caseRecord.alvo.nome, "[redigido]")
	Harness.equal(caseRecord.alvo.uid, 0)
	Harness.equal(caseRecord.alvo.uidHash, world.audit:HashUid(event.userId))
	Harness.equal(world.eventStore:GetAsync("usr/77"), nil)
end)

H:test("INT-05 falha de persistencia nao interrompe o jogo", function()
	local world = build()
	local original = world.eventStore.UpdateAsync
	world.eventStore.UpdateAsync = function()
		error("DataStore fora do ar")
	end
	world.bus:Publish(evidence())
	local written, err = world.audit:Flush()
	Harness.equal(written, 0)
	Harness.contains(err, "DataStore fora do ar")
	Harness.equal(world.audit:GetBuffered(), 1)
	world.eventStore.UpdateAsync = original
	Harness.equal(world.audit:Flush(), 1)
end)

H:finish()
