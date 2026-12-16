-- Testes de ACEvidence (cenarios EVD-xx de docs/Testes-manuais-Sonia.md).
local Harness = require("./harness")
local ACEvidence = require("../src/ACEvidence")

local H = Harness.new("ACEvi")

local BASE = {
	timestamp = 1700000000,
	userId = 1,
	category = "Combat",
	source = "ServerScriptService.ACS_Server.Damage",
	ruleId = "COMBAT_DMG_NO_LOS",
	severity = "high",
}

local function spec(overrides)
	local result = table.clone(BASE)
	for key, value in overrides or {} do
		result[key] = value
	end
	return result
end

H:test("EVD-01 evento valido minimo", function()
	local event = ACEvidence.New(spec())
	Harness.equal(event.schemaVersion, 1)
	Harness.equal(event.confidence, 1)
	Harness.truthy(type(event.data) == "table" and next(event.data) == nil, "data vazia")
	Harness.truthy(string.match(event.hash, "^%x%x%x%x%x%x%x%x$") ~= nil, "hash 8 hex")
	Harness.equal(event.ruleVersion, "v0")
	Harness.equal(event.timestamp, 1700000000)
	Harness.equal(event.userId, 1)
end)

H:test("EVD-02 campo obrigatorio userId", function()
	Harness.throws(function()
		ACEvidence.New({ category = "Combat" })
	end, "campo invalido: userId")
end)

H:test("EVD-03 categoria desconhecida", function()
	Harness.throws(function()
		ACEvidence.New(spec({ category = "Banana" }))
	end, "campo invalido: category")
end)

H:test("EVD-04 userId nao inteiro", function()
	Harness.throws(function()
		ACEvidence.New(spec({ userId = 1.5 }))
	end, "campo invalido: userId")
end)

H:test("EVD-05 confianca fora da faixa", function()
	Harness.throws(function()
		ACEvidence.New(spec({ confidence = 1.5 }))
	end, "campo invalido: confidence")
end)

H:test("EVD-06 confianca NaN", function()
	Harness.throws(function()
		ACEvidence.New(spec({ confidence = 0 / 0 }))
	end, "campo invalido: confidence")
end)

H:test("EVD-07 TryNew nao lanca", function()
	local event, err = ACEvidence.TryNew({})
	Harness.equal(event, nil)
	Harness.contains(err, "campo invalido: userId")
end)

H:test("EVD-08 hash deterministico", function()
	local first = ACEvidence.New(spec())
	local second = ACEvidence.New(spec())
	Harness.equal(first.hash, second.hash)
end)

H:test("EVD-09 ordem de chaves nao altera hash", function()
	local first = ACEvidence.New(spec({ data = { a = 1, b = 2 } }))
	local second = ACEvidence.New(spec({ data = { b = 2, a = 1 } }))
	Harness.equal(first.hash, second.hash)
end)

H:test("EVD-10 conteudo diferente muda hash", function()
	local first = ACEvidence.New(spec({ data = { a = 1 } }))
	local second = ACEvidence.New(spec({ data = { a = 2 } }))
	Harness.truthy(first.hash ~= second.hash)
end)

H:test("EVD-11 chave sensivel e redigida", function()
	local event = ACEvidence.New(spec({ data = { webhook = "https://x", ok = 1 } }))
	Harness.equal(event.data.webhook, "<redigido>")
	Harness.equal(event.data.ok, 1)
	Harness.equal(event.redacted, true)
end)

H:test("EVD-12 chave sensivel por composicao", function()
	local event = ACEvidence.New(spec({ data = { DiscordWebhookUrl = "https://x" } }))
	Harness.equal(event.data.DiscordWebhookUrl, "<redigido>")
end)

H:test("EVD-13 token exato", function()
	local event = ACEvidence.New(spec({ data = { token = "abc" } }))
	Harness.equal(event.data.token, "<redigido>")
end)

H:test("EVD-14 NaN em dado", function()
	local event = ACEvidence.New(spec({ data = { n = 0 / 0 } }))
	Harness.equal(event.data.n, "<numero-invalido>")
end)

H:test("EVD-15 infinito em dado", function()
	local event = ACEvidence.New(spec({ data = { n = math.huge } }))
	Harness.equal(event.data.n, "<numero-invalido>")
end)

H:test("EVD-16 funcao em dado", function()
	local event = ACEvidence.New(spec({ data = { f = print } }))
	Harness.equal(event.data.f, "<function>")
end)

H:test("EVD-17 limite de profundidade", function()
	local nested = {}
	local cursor = nested
	for _ = 1, 10 do
		cursor.child = {}
		cursor = cursor.child
	end
	local event = ACEvidence.New(spec({ data = { root = nested } }))
	Harness.truthy(Harness.findString(event.data, "<profundidade>"), "marcador de profundidade")
end)

H:test("EVD-18 limite de chaves", function()
	local big = {}
	for index = 1, 100 do
		big["k" .. index] = index
	end
	local event = ACEvidence.New(spec({ data = big }))
	Harness.truthy(Harness.countKeys(event.data) <= 33, "32 chaves + marcador")
	Harness.truthy(ACEvidence.SizeOf(event.data) <= 2048, "tamanho")
end)

H:test("EVD-19 limite de string", function()
	local event = ACEvidence.New(spec({ data = { s = string.rep("A", 10000) } }))
	Harness.truthy(#event.data.s <= 259, "tamanho da string")
	Harness.equal(string.sub(event.data.s, -3), "...")
end)

H:test("EVD-20 limite total de 2 KB", function()
	local big = {}
	for index = 1, 100 do
		big["k" .. index] = string.rep("B", 500)
	end
	local event = ACEvidence.New(spec({ data = big }))
	Harness.truthy(ACEvidence.SizeOf(event.data) <= 2048, "dados <= 2048")
	Harness.truthy(ACEvidence.IsValid(event), "evento continua valido")
end)

H:test("EVD-21 tabela vazia", function()
	Harness.equal(ACEvidence.Serialize({}), "{}")
	Harness.equal(ACEvidence.SizeOf({}), 2)
end)

H:test("EVD-22 array preservado", function()
	Harness.equal(ACEvidence.Serialize({ "a", "b" }), '["a","b"]')
end)

H:test("EVD-23 UTF-8 invalido", function()
	local event = ACEvidence.New(spec({ data = { s = string.char(255) } }))
	Harness.equal(event.data.s, "<utf8-invalido>")
end)

H:test("EVD-24 caractere de controle removido", function()
	local event = ACEvidence.New(spec({ data = { s = "a\0b" } }))
	Harness.equal(event.data.s, "a?b")
end)

H:test("EVD-25 IsValid em lixo", function()
	Harness.falsy(ACEvidence.IsValid(nil))
	Harness.falsy(ACEvidence.IsValid(42))
	Harness.falsy(ACEvidence.IsValid({}))
end)

H:test("EVD-26 IsValid detecta adulteracao", function()
	local valid = ACEvidence.New(spec())
	local clone = table.clone(valid)
	clone.ruleId = "OUTRA"
	Harness.falsy(ACEvidence.IsValid(clone))
end)

H:test("EVD-27 evento e imutavel", function()
	local event = ACEvidence.New(spec())
	Harness.throws(function()
		event.ruleId = "x"
	end)
end)

H:test("EVD-28 data tambem e congelada", function()
	local event = ACEvidence.New(spec({ data = { a = 1 } }))
	Harness.throws(function()
		event.data.a = 2
	end)
end)

H:test("EVD-29 chave numerica vira array", function()
	Harness.equal(ACEvidence.Serialize({ [1] = "x" }), '["x"]')
end)

H:test("EVD-30 independente do Roblox", function()
	Harness.truthy(os.time ~= nil, "os.time disponivel")
	Harness.truthy(utf8.len("ok") == 2, "utf8 disponivel")
end)

H:finish()
