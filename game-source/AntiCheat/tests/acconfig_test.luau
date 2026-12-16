-- Testes de ACConfig (cenarios CFG-xx de docs/Testes-manuais-Sonia.md).
local Harness = require("./harness")
local ACConfig = require("../src/ACConfig")

local H = Harness.new("ACConfig")

H:test("CFG-01 config padrao e valida", function()
	local ok, errors = ACConfig.Validate()
	Harness.truthy(ok, "Validate")
	Harness.equal(#errors, 0, "lista de erros")
end)

H:test("CFG-02 modo sombra por padrao", function()
	Harness.equal(ACConfig.enforce, false, "enforce")
end)

H:test("CFG-03 regra conhecida", function()
	local rule = ACConfig.GetRule("COMBAT_DMG_NO_LOS")
	Harness.truthy(rule, "regra existe")
	Harness.equal(rule.category, "Combat", "categoria")
	Harness.truthy(rule.weight > 0, "peso")
	Harness.equal(rule.advisory, false, "advisory")
end)

H:test("CFG-04 regra desconhecida", function()
	Harness.equal(ACConfig.GetRule("NAO_EXISTE"), nil)
end)

H:test("CFG-05 regra advisory", function()
	Harness.equal(ACConfig.GetRule("CLIENT_EXECUTOR").advisory, true)
end)

H:test("CFG-06 override nao muta a base", function()
	local derived = ACConfig.WithOverrides({ enforce = true, scoring = { saturation = 50 } })
	Harness.equal(derived.enforce, true, "derivada enforce")
	Harness.equal(derived.scoring.saturation, 50, "derivada saturation")
	Harness.equal(ACConfig.enforce, false, "base enforce")
	Harness.equal(ACConfig.scoring.saturation, 100, "base saturation")
end)

H:test("CFG-07 override profundo preserva irmaos", function()
	local derived = ACConfig.WithOverrides({ scoring = { saturation = 50 } })
	Harness.equal(derived.scoring.decayHalfLifeSeconds, ACConfig.scoring.decayHalfLifeSeconds)
	Harness.equal(derived.scoring.saturation, 50)
end)

H:test("CFG-08 config invalida e detectada", function()
	local ok, errors = ACConfig.WithOverrides({ tiers = {} }):Validate()
	Harness.falsy(ok, "Validate")
	local joined = table.concat(errors, "|")
	Harness.contains(joined, "tiers", "erros")
end)

H:test("CFG-09 config e congelada", function()
	Harness.throws(function()
		ACConfig.scoring.saturation = 1
	end)
end)

H:test("CFG-10 limite de evidencia 2 KB", function()
	Harness.equal(ACConfig.evidence.maxBytes, 2048)
end)

H:test("CFG-11 retencao definida", function()
	Harness.equal(ACConfig.retention.evidenceDays, 30)
end)

H:test("CFG-12 tier base comeca em zero", function()
	Harness.equal(ACConfig.tiers[1].min, 0)
end)

H:test("extra: GetRule como metodo consulta a derivada", function()
	local derived = ACConfig.WithOverrides({ rules = { SO_TESTE = { category = "Remote", level = "N1", weight = 1, maxScore = 10, advisory = false, description = "teste" } } })
	Harness.truthy(derived:GetRule("SO_TESTE"), "regra na derivada")
end)

H:finish()
