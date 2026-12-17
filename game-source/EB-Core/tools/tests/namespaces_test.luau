-- Testes dos namespaces de migracao (wallet, codes, autoEquip, prison).
-- Cobre MIG-01 (total + idempotente), MIG-03, MIG-05 e MIG-06 do plano.
local Harness = require("../../tests/harness")
local Helpers = require("./helpers")
local Namespaces = require("../namespaces")

local H = Harness.new("Namespaces")

local function migrate(name, input, collector)
	local specs = Namespaces.build(collector)
	return specs[name].migrate(input, 0)
end

local function validate(name, value)
	local specs = Namespaces.build()
	return specs[name].validate(value)
end

-- Corpus de entradas hostis: migrate nunca pode lancar e a saida sempre valida.
local function corpus()
	local cyclic = {}
	cyclic.self = cyclic
	return {
		0,
		-1,
		1.5,
		1e300,
		"x",
		"",
		"100",
		"-5",
		true,
		false,
		{},
		{ 1, 2, 3 },
		{ foo = "bar" },
		math.huge,
		-math.huge,
		0 / 0,
		{ __legacy = "x" },
		{ __legacy = { playerData = 5, codes = { A = true }, autoEquip = "x", prison = {} } },
		{ used = true },
		{ used = {} },
		{ items = "x" },
		{ items = { "A", "A", "B" } },
		{ tempo = {} },
		{ Dinheiro = "nan" },
		{ amount = 2 ^ 40 },
		cyclic,
	}
end

H:test("MIG-03 PlayerData {Dinheiro=100} -> wallet.amount = 100", function()
	local value = migrate("wallet", { Dinheiro = 100 })
	Harness.equal(value.amount, 100)
	Harness.truthy(validate("wallet", value))
end)

H:test("wallet: bundle ignora __sessionLock e aceita playerData", function()
	local value = migrate("wallet", {
		__legacy = { playerData = { Dinheiro = 55, __sessionLock = { jobId = "x", time = 1 } } },
	})
	Harness.equal(value.amount, 55)
end)

H:test("wallet: string, NaN, infinito, negativo, fracao e overflow sao normalizados com aviso", function()
	local cases = {
		{ { Dinheiro = "100" }, 100 },
		{ { Dinheiro = 0 / 0 }, 0 },
		{ { Dinheiro = math.huge }, 0 },
		{ { Dinheiro = -5 }, 0 },
		{ { Dinheiro = 10.9 }, 10 },
		{ { Dinheiro = 2 ^ 40 }, Namespaces.MAX_MONEY },
		{ { Dinheiro = "nan" }, 0 },
		{ { Dinheiro = true }, 0 },
		{ 42, 0 },
	}
	for index, case in ipairs(cases) do
		local collect, messages = Helpers.collector()
		local value = migrate("wallet", case[1], collect)
		Harness.equal(value.amount, case[2], "caso " .. index)
		Harness.truthy(#messages > 0, "caso " .. index .. " deveria avisar")
		Harness.truthy(validate("wallet", value), "caso " .. index .. " invalido")
	end
end)

H:test("wallet: idempotente no valor ja migrado", function()
	local first = migrate("wallet", { Dinheiro = 7 })
	Harness.truthy(Helpers.deepEqual(migrate("wallet", first), first))
end)

H:test("codes: dicionario cru, {used} e bundle; valores falsy descartados", function()
	local raw = migrate("codes", { A = true, B = false, C = 1 })
	Harness.truthy(raw.used.A)
	Harness.equal(raw.used.B, nil)
	Harness.truthy(raw.used.C)
	Harness.truthy(Helpers.deepEqual(migrate("codes", raw), raw), "idempotente em {used}")

	local bundled = migrate("codes", { __legacy = { codes = { X = true } } })
	Harness.truthy(bundled.used.X)
end)

H:test("codes: chave numerica vira string e codigo longo e preservado com aviso", function()
	local collect, messages = Helpers.collector()
	local longCode = string.rep("A", 80)
	local value = migrate("codes", { [5] = true, [longCode] = true }, collect)
	Harness.truthy(value.used["5"])
	Harness.truthy(value.used[longCode])
	Harness.truthy(#messages >= 2)
end)

H:test("autoEquip: filtra, deduplica e corta em 9 com aviso", function()
	local collect, messages = Helpers.collector()
	local many = {}
	for index = 1, 12 do
		many[index] = "Item" .. index
	end
	many[13] = "Item1"
	many[14] = ""
	many[15] = 42
	local value = migrate("autoEquip", many, collect)
	Harness.equal(#value.items, Namespaces.MAX_AUTO_EQUIP)
	Harness.equal(value.items[1], "Item1")
	Harness.truthy(#messages >= 2)
	Harness.truthy(validate("autoEquip", value))

	local bundled = migrate("autoEquip", { __legacy = { autoEquip = { "A", "B" } } })
	Harness.equal(#bundled.items, 2)
	Harness.truthy(Helpers.deepEqual(migrate("autoEquip", bundled), bundled), "idempotente em {items}")
end)

H:test("prison: {tempo}, {remaining}, bundle, clamp e idempotencia", function()
	Harness.equal(migrate("prison", { tempo = 240 }).remaining, 240)
	Harness.equal(migrate("prison", { tempo = -5 }).remaining, 0)
	Harness.equal(migrate("prison", { tempo = 1e9 }).remaining, Namespaces.MAX_PENA)
	Harness.equal(migrate("prison", { tempo = 10.9 }).remaining, 10)
	Harness.equal(migrate("prison", { __legacy = { prison = { tempo = 30 } } }).remaining, 30)
	local first = migrate("prison", { remaining = 30 })
	Harness.truthy(Helpers.deepEqual(migrate("prison", first), first))
end)

H:test("MIG-01 migrate e total e idempotente para o corpus hostil", function()
	for _, namespace in ipairs(Namespaces.ORDER) do
		local nilValue = migrate(namespace, nil)
		Harness.truthy(validate(namespace, nilValue), namespace .. ": nil invalido")
		Harness.truthy(Helpers.deepEqual(migrate(namespace, nilValue), nilValue), namespace .. ": nil nao idempotente")
		for index, input in ipairs(corpus()) do
			local ok, first = pcall(migrate, namespace, input)
			Harness.truthy(ok, namespace .. " caso " .. index .. " lancou")
			if ok then
				local valid, reason = validate(namespace, first)
				Harness.truthy(valid, namespace .. " caso " .. index .. " invalido: " .. tostring(reason))
				local second = migrate(namespace, first)
				Harness.truthy(
					Helpers.deepEqual(second, first),
					namespace .. " caso " .. index .. " nao idempotente"
				)
			end
		end
	end
end)

H:test("validate rejeita valores fora do contrato", function()
	Harness.falsy(validate("wallet", { amount = -1 }))
	Harness.falsy(validate("wallet", { amount = 1.5 }))
	Harness.falsy(validate("wallet", { amount = math.huge }))
	Harness.falsy(validate("wallet", { amount = 0 / 0 }))
	Harness.falsy(validate("codes", { used = { [""] = true } }))
	Harness.falsy(validate("codes", { used = { A = 1 } }))
	Harness.falsy(validate("autoEquip", { items = { "A", 2 } }))
	Harness.falsy(validate("prison", { remaining = Namespaces.MAX_PENA + 1 }))
	Harness.truthy(validate("prison", { remaining = 0 }))
end)

H:test("build devolve as 4 specs com default e versao 1", function()
	local specs = Namespaces.build()
	for _, name in ipairs(Namespaces.ORDER) do
		Harness.truthy(specs[name] ~= nil, name .. " ausente")
		Harness.equal(specs[name].version, 1)
		Harness.truthy(specs[name].default ~= nil)
		Harness.equal(type(specs[name].migrate), "function")
		Harness.equal(type(specs[name].validate), "function")
	end
end)

H:finish()
