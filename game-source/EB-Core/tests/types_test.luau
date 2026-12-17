-- Testes de Types: codigos estaveis, validadores primitivos e sanitizacao.
local Harness = require("./harness")
local Types = require("../src/Types")

local H = Harness.new("Types")

H:test("TYP-01 codigos de erro congelados", function()
	Harness.equal(Types.ErrorCodes.DENIED, "DENIED")
	Harness.throws(function()
		Types.ErrorCodes.DENIED = "OUTRO"
	end)
end)

H:test("TYP-02 isFiniteNumber rejeita NaN e infinito", function()
	Harness.truthy(Types.isFiniteNumber(0))
	Harness.truthy(Types.isFiniteNumber(-12.5))
	Harness.falsy(Types.isFiniteNumber(0 / 0), "NaN")
	Harness.falsy(Types.isFiniteNumber(math.huge), "+inf")
	Harness.falsy(Types.isFiniteNumber(-math.huge), "-inf")
	Harness.falsy(Types.isFiniteNumber("1"), "string")
end)

H:test("TYP-03 isBoundedString", function()
	Harness.truthy(Types.isBoundedString("abc", 3))
	Harness.falsy(Types.isBoundedString("abcd", 3), "longa")
	Harness.falsy(Types.isBoundedString("", 3), "vazia")
	Harness.falsy(Types.isBoundedString(nil, 3), "nil")
end)

H:test("TYP-04 isDevice so aceita M/P/C", function()
	Harness.truthy(Types.isDevice("M"))
	Harness.truthy(Types.isDevice("P"))
	Harness.truthy(Types.isDevice("C"))
	Harness.falsy(Types.isDevice("X"))
	Harness.falsy(Types.isDevice(nil))
end)

H:test("TYP-05 cleanText normaliza e rejeita", function()
	Harness.equal(Types.cleanText("  [Sd]  ", 16), "[Sd]")
	Harness.equal(Types.cleanText("a\0b", 16), "ab")
	Harness.equal(Types.cleanText("   ", 16), nil)
	Harness.equal(Types.cleanText("0123456789", 5), nil)
	Harness.equal(Types.cleanText(12, 5), nil)
end)

H:test("PR-18 isInteger aceita inteiros finitos e rejeita o resto", function()
	Harness.truthy(Types.isInteger(0))
	Harness.truthy(Types.isInteger(-7))
	Harness.truthy(Types.isInteger(42))
	Harness.falsy(Types.isInteger(1.5))
	Harness.falsy(Types.isInteger(0 / 0))
	Harness.falsy(Types.isInteger(math.huge))
	Harness.falsy(Types.isInteger("1"))
end)

H:test("PR-18 deepCopy e freezeCopy isolam o estado", function()
	local original = { wallet = { amount = 10, tags = { "a" } } }
	local copy = Types.deepCopy(original)
	copy.wallet.amount = 99
	Harness.equal(original.wallet.amount, 10, "deepCopy nao compartilha")

	local frozen = Types.freezeCopy(original)
	Harness.equal(frozen.wallet.amount, 10)
	Harness.throws(function()
		frozen.wallet.amount = 1
	end)
	Harness.equal(original.wallet.amount, 10, "original segue mutavel")
end)

H:test("PR-18 isPlayer aceita jogador e rejeita o resto sem lancar", function()
	local function mockTypeof(value)
		if type(value) == "table" and value.__mockInstance then
			return "Instance"
		end
		return typeof(value)
	end
	local player = {
		__mockInstance = true,
		UserId = 123,
		IsA = function(_self, className)
			return className == "Player"
		end,
	}
	Harness.truthy(Types.isPlayer(player, mockTypeof))
	Harness.falsy(Types.isPlayer({ UserId = 123 }, mockTypeof), "tabela comum nao e Player")
	Harness.falsy(Types.isPlayer(nil))
	Harness.falsy(Types.isPlayer("123"))
	Harness.falsy(Types.isPlayer({}))
end)

H:finish()
