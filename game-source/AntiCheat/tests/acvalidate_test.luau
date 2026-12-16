-- Testes de ACValidate (roteiro de docs/Testes-manuais.md, secao 1.2).
-- Cobre apenas validadores de tipos puros; os que dependem de Vector3, CFrame,
-- Color3, Instance, Player, Humanoid ou Tool exigem runtime Roblox e ficam
-- documentados como pendentes no relatorio.
local Harness = require("./harness")
local Sandbox = require("./sandbox")

local V = Sandbox.load("src/ACValidate.lua", {
	-- ACValidate só usa Players para reconhecer Player de verdade; os casos
	-- testados aqui são de tipos puros e não tocam nesse caminho.
	game = {
		GetService = function(_self, name)
			if name == "Players" then
				return { GetPlayers = function()
					return {}
				end }
			end
			return {}
		end,
	},
})
local H = Harness.new("ACVal")

local function expect(name, validator, value, expectedOk, expectedResult)
	local ok, result = validator(value)
	Harness.equal(ok, expectedOk, name .. " (ok)")
	if expectedResult ~= nil then
		Harness.equal(result, expectedResult, name .. " (resultado)")
	end
	return result
end

H:test("VAL-01 number valido", function()
	expect("number 5", V.number(0, 10), 5, true, 5)
end)

H:test("VAL-02 number NaN", function()
	expect("NaN", V.number(0, 10), 0 / 0, false, "number nao finito")
end)

H:test("VAL-03 number +inf", function()
	expect("+inf", V.number(0, 10), math.huge, false, "number nao finito")
end)

H:test("VAL-04 number -inf", function()
	expect("-inf", V.number(0, 10), -math.huge, false, "number nao finito")
end)

H:test("VAL-05 number string", function()
	expect("string", V.number(0, 10), "5", false, "esperado number")
end)

H:test("VAL-06 number fora da faixa", function()
	expect("fora", V.number(0, 10), 11, false, "fora da faixa 0..10")
end)

H:test("VAL-07 integer fracionario", function()
	expect("5.5", V.integer(0, 10), 5.5, false, "esperado inteiro")
end)

H:test("VAL-08 string valida", function()
	expect("abc", V.string(5), "abc", true, "abc")
end)

H:test("VAL-09 string longa", function()
	expect("abcdef", V.string(5), "abcdef", false, "string maior que 5 bytes")
end)

H:test("VAL-10 string utf8 invalido", function()
	expect("0xC3", V.string(5), string.char(0xC3), false, "utf8 invalido")
end)

H:test("VAL-11 string padrao", function()
	expect("12a", V.string(5, "^%d+$"), "12a", false, "padrao invalido")
end)

H:test("VAL-12 boolean valido", function()
	expect("true", V.boolean(), true, true, true)
end)

H:test("VAL-13 boolean numero", function()
	expect("1", V.boolean(), 1, false, "esperado boolean")
end)

H:test("VAL-14 enum valido", function()
	expect("A", V.enumOf({ A = true }), "A", true, "A")
end)

H:test("VAL-15 enum invalido", function()
	expect("B", V.enumOf({ A = true }), "B", false, "valor fora do enum")
end)

H:test("VAL-16 optional nil", function()
	local ok, result = V.optional(V.number(0, 1))(nil)
	Harness.equal(ok, true)
	Harness.equal(result, nil)
end)

H:test("VAL-17 none com valor", function()
	expect("1", V.none(), 1, false, "esperado nenhum argumento")
end)

H:test("VAL-18 boundedTable gigante", function()
	local big = {}
	for index = 1, 100000 do
		big[index] = index
	end
	expect("100k", V.boundedTable(4, 2), big, false, "chaves demais")
end)

H:test("VAL-19 boundedTable profunda", function()
	expect("4 niveis", V.boundedTable(8, 2), { a = { b = { c = { d = 1 } } } }, false, "profundidade maxima")
end)

H:test("VAL-20 boundedTable com metatable", function()
	expect("metatable", V.boundedTable(8, 2), setmetatable({}, {}), false, "table com metatable")
end)

H:test("VAL-21 tableOf valido", function()
	local ok, result = V.tableOf({ x = V.number(0, 1) }, 4)({ x = 0.5 })
	Harness.equal(ok, true)
	Harness.equal(result.x, 0.5)
end)

H:test("VAL-22 tableOf chave extra", function()
	expect("y extra", V.tableOf({ x = V.number(0, 1) }, 4), { x = 0.5, y = 1 }, false, "chave nao permitida: y")
end)

H:finish()
