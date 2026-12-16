-- Fumaca de integracao: ACEvidence -> ACEventBus -> ACDecisionEngine.
local Harness = require("./harness")
local ACConfig = require("../src/ACConfig")
local ACEvidence = require("../src/ACEvidence")
local ACEventBus = require("../src/ACEventBus")
local ACDecisionEngine = require("../src/ACDecisionEngine")

local H = Harness.new("Integr")

local function evidence(ruleId, category)
	return ACEvidence.New({
		timestamp = 1700000000,
		userId = 7,
		category = category or "Combat",
		source = "ServerScriptService.ACS_Server.Damage",
		ruleId = ruleId,
		severity = "high",
		data = { distancia = 300 },
	})
end

local function wired()
	local bus = ACEventBus.New()
	local engine = ACDecisionEngine.New(ACConfig)
	bus:SubscribeAll(function(event)
		engine:Observe(event, 0)
	end)
	return bus, engine
end

H:test("INT-01 evidencia -> bus -> decisao", function()
	local bus, engine = wired()
	Harness.truthy(bus:Publish(evidence("COMBAT_DMG_NO_LOS")))
	Harness.truthy(engine:Decide(7, 0).score > 0)
end)

H:test("INT-02 advisory nao encaminha", function()
	local bus, engine = wired()
	bus:Publish(evidence("CLIENT_EXECUTOR", "ClientAdvisory"))
	local decision = engine:Decide(7, 0)
	Harness.equal(decision.advisoryOnly, true)
	Harness.equal(decision.referral, nil)
end)

H:test("INT-03 evento malformado no bus", function()
	local bus, engine = wired()
	Harness.falsy(bus:Publish({}))
	Harness.equal(engine:Decide(7, 0).score, 0)
end)

H:test("INT-04 bundle de campos", function()
	Harness.truthy(ACEvidence.IsValid(evidence("COMBAT_DMG_NO_LOS")))
end)

H:finish()
