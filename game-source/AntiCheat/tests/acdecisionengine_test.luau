-- Testes de ACDecisionEngine (cenarios DEC-xx de docs/Testes-manuais-Sonia.md).
local Harness = require("./harness")
local ACConfig = require("../src/ACConfig")
local ACDecisionEngine = require("../src/ACDecisionEngine")

local H = Harness.new("ACDec")

local function newEngine(clock)
	return ACDecisionEngine.New(ACConfig, clock)
end

H:test("DEC-01 estado inicial", function()
	local decision = newEngine():Decide(1, 0)
	Harness.equal(decision.score, 0)
	Harness.equal(decision.tier, 0)
	Harness.equal(decision.referral, nil)
	Harness.equal(#decision.contributions, 0)
end)

H:test("DEC-02 um evento de combate", function()
	local decision = newEngine():Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	Harness.truthy(decision.score >= 28 and decision.score <= 32, "score ~30, recebido " .. decision.score)
	Harness.equal(decision.tier, 1)
end)

H:test("DEC-03 repeticao no combo", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local decision = engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 1)
	Harness.truthy(decision.score >= 50 and decision.score <= 56, "score 50..56, recebido " .. decision.score)
	Harness.equal(decision.contributions[1].hits, 2)
	Harness.truthy(decision.contributions[1].score > 2 * 35, "combo elevou o acumulado")
end)

H:test("DEC-04 decaimento", function()
	local engine = newEngine()
	local fresh = engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local later = engine:Decide(1, 60)
	Harness.near(later.score, fresh.score / 2, 2)
end)

H:test("DEC-05 decaimento longo", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	Harness.equal(engine:Decide(1, 600).score, 0)
end)

H:test("DEC-06 saturacao", function()
	local ids = {}
	for ruleId in ACConfig.rules do
		table.insert(ids, ruleId)
	end
	table.sort(ids)
	local engine = newEngine()
	local decision
	for index = 1, 10 do
		decision = engine:Observe({ userId = 1, ruleId = ids[index] }, index - 1)
	end
	Harness.truthy(decision.score >= 90 and decision.score <= 100, "score 90..100, recebido " .. decision.score)
end)

H:test("DEC-07 combo entre regras", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	engine:Observe({ userId = 1, ruleId = "COMBAT_MODTABLE_OVER" }, 1)
	local decision = engine:Observe({ userId = 1, ruleId = "WORLD_DOOR_NOT_OWNED" }, 2)
	Harness.equal(decision.comboMultiplier, 1.2)
	Harness.truthy(decision.score > 0)
end)

H:test("DEC-08 regra desconhecida e ignorada", function()
	local engine = newEngine()
	local decision = engine:Observe({ userId = 1, ruleId = "NAO_EXISTE" }, 0)
	Harness.equal(decision.score, 0)
	Harness.equal(engine:StateCount(), 0)
end)

H:test("DEC-09 evento invalido e ignorado", function()
	local engine = newEngine()
	local decision = engine:Observe({ userId = "x", ruleId = 1 }, 0)
	Harness.equal(decision.score, 0)
end)

H:test("DEC-10 confianca escala peso", function()
	local engine = newEngine()
	local full = engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local half = engine:Observe({ userId = 2, ruleId = "COMBAT_DMG_NO_LOS", confidence = 0.5 }, 0)
	Harness.near(half.score, full.score / 2, 1)
end)

H:test("DEC-11 confianca e clampada", function()
	local engine = newEngine()
	local clamped = engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS", confidence = 5 }, 0)
	local normal = engine:Observe({ userId = 2, ruleId = "COMBAT_DMG_NO_LOS", confidence = 1 }, 0)
	Harness.equal(clamped.score, normal.score)
end)

H:test("DEC-12 advisory sozinho nao encaminha", function() 
	local engine = newEngine()
	local ids = { "CLIENT_EXECUTOR", "CLIENT_GUI", "CLIENT_SPEED" }
	local decision
	for index = 1, 10 do
		decision = engine:Observe({ userId = 1, ruleId = ids[(index - 1) % 3 + 1] }, index - 1)
	end
	Harness.truthy(decision.tier >= 2, "tier >= 2, recebido " .. decision.tier)
	Harness.equal(decision.advisoryOnly, true)
	Harness.equal(decision.referral, nil)
end)

H:test("DEC-03b advisory + invariantes", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "CLIENT_EXECUTOR" }, 0)
	engine:Observe({ userId = 1, ruleId = "COMBAT_MODTABLE_OVER" }, 0)
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local decision = engine:Observe({ userId = 1, ruleId = "WORLD_DOOR_NOT_OWNED" }, 0)
	Harness.equal(decision.advisoryOnly, false)
	Harness.equal(decision.referral, "AdminReview")
end)

H:test("DEC-13 reset", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	engine:Reset(1)
	Harness.equal(engine:Decide(1, 0).score, 0)
end)

H:test("DEC-14 isolamento por jogador", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	Harness.equal(engine:Decide(2, 0).score, 0)
end)

H:test("DEC-15 Decide nao muta", function()
	local engine = newEngine()
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local first = engine:Decide(1, 30)
	local second = engine:Decide(1, 30)
	Harness.equal(first.score, second.score)
	Harness.near(first.score, 30 * 0.5 ^ 0.5, 1)
end)

H:test("DEC-16 config sem secoes", function()
	Harness.throws(function()
		ACDecisionEngine.New({})
	end, "config invalida: rules")
end)

H:test("DEC-17 tiers fora de ordem", function()
	local config = ACConfig.WithOverrides({
		tiers = {
			{ min = 80, name = "A", verdict = "alto", referral = "AdminReview" },
			{ min = 0, name = "B", verdict = "baixo", referral = nil },
			{ min = 40, name = "C", verdict = "medio", referral = "ACReviewQueue" },
		},
	})
	local engine = ACDecisionEngine.New(config)
	engine:Observe({ userId = 1, ruleId = "COMBAT_MODTABLE_OVER" }, 0)
	engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)
	local decision = engine:Observe({ userId = 1, ruleId = "WORLD_DOOR_NOT_OWNED" }, 0)
	Harness.truthy(decision.score >= 40 and decision.score < 80, "score na faixa 40..79, recebido " .. decision.score)
	Harness.equal(decision.tier, 1)
	Harness.equal(decision.tierName, "C")
end)

H:test("DEC-18 teto por regra", function()
	local engine = newEngine()
	local decision
	for _ = 1, 100 do
		decision = engine:Observe({ userId = 1, ruleId = "COMBAT_MODTABLE_OVER" }, 0)
	end
	Harness.truthy(decision.contributions[1].score <= 100, "contribuicao <= 100")
	Harness.truthy(decision.score <= 100, "score <= 100")
end)

H:test("DEC-19 sem punicao", function()
	local decision = newEngine():Observe({ userId = 1, ruleId = "ECON_DEV_CODE" }, 0)
	Harness.equal(decision.action, nil)
	Harness.equal(decision.kick, nil)
	Harness.equal(decision.ban, nil)
	Harness.truthy(decision.tierName ~= nil)
	Harness.truthy(decision.verdict ~= nil)
end)

H:test("DEC-20 relogio injetado", function()
	local clockValue = 42
	local engine = ACDecisionEngine.New(ACConfig, function()
		return clockValue
	end)
	local fresh = engine:Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" })
	Harness.equal(fresh.score, 30)
	-- Se Observe tivesse usado 0, Decide(42) mostraria ~19 (decaimento de 42 s).
	local at42 = engine:Decide(1, 42)
	Harness.near(at42.score, 30, 1)
	clockValue = 102
	local at102 = engine:Decide(1)
	Harness.near(at102.score, 15, 2)
end)

H:finish()
