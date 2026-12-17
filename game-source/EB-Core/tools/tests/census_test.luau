-- Testes do censo: agregacao, paginacao, falhas parciais, limites e redacao.
local serde = require("@lune/serde")
local Harness = require("../../tests/harness")
local MemoryStore = require("../memory_store")
local Census = require("../census")

local H = Harness.new("Census")

local function sampleStores()
	return MemoryStore.stores({
		PlayerData = {
			["123"] = true,
			["456"] = true,
			[("9"):rep(60)] = true,
			["SECRET_CODE_X"] = true,
			[""] = true,
		},
		CodigosUsados_v1 = { ["1"] = true },
		AutoEquip_v2 = {},
		PrisaoEB_v1 = { ["1"] = true },
	})
end

H:test("conta por store e classifica chaves (digitos x outras x vazias)", function()
	local report = Census.run({ Stores = sampleStores(), Now = function()
		return 1000
	end })
	Harness.equal(#report.stores, 4)
	local playerData = report.stores[1]
	Harness.equal(playerData.name, "PlayerData")
	Harness.equal(playerData.keys, 5)
	Harness.equal(playerData.numeric, 3)
	Harness.equal(playerData.other, 1)
	Harness.equal(playerData.empty, 1)
	Harness.equal(playerData.long, 1)
	Harness.equal(playerData.precisionRisk, 1)
	Harness.equal(report.totals.keys, 7)
end)

H:test("paginacao percorre todas as paginas", function()
	local report = Census.run({ Stores = sampleStores(), pageSize = 2 })
	local playerData = report.stores[1]
	Harness.equal(playerData.keys, 5)
	Harness.equal(playerData.pages, 3)
	Harness.equal(playerData.status, "OK")
end)

H:test("falha no meio da paginacao vira PARTIAL com contagem parcial", function()
	local stores = sampleStores()
	stores:GetStore("PlayerData").failListAtPage = 2
	local report = Census.run({ Stores = stores, pageSize = 2 })
	local playerData = report.stores[1]
	Harness.equal(playerData.status, "PARTIAL")
	Harness.equal(playerData.keys, 2)
	Harness.truthy(playerData.error ~= nil)
	Harness.equal(report.totals.partial, 1)
end)

H:test("limite de chaves interrompe com TRUNCATED", function()
	local report = Census.run({ Stores = sampleStores(), maxKeys = 2 })
	local playerData = report.stores[1]
	Harness.equal(playerData.status, "TRUNCATED")
	Harness.equal(playerData.keys, 2)
	Harness.truthy(playerData.truncated)
end)

H:test("store indisponivel e store sem ListKeysAsync", function()
	local stores = {
		GetStore = function(_self, name)
			if name == "PlayerData" then
				return {}
			end
			return nil
		end,
	}
	local report = Census.run({ Stores = stores, stores = { "PlayerData", "CodigosUsados_v1" } })
	Harness.equal(report.stores[1].status, "FAILED")
	Harness.equal(report.stores[2].status, "UNAVAILABLE")
end)

H:test("duplicadas na paginacao sao contadas", function()
	local duplicateStore = {
		ListKeysAsync = function()
			return {
				GetCurrentPage = function()
					return { { Key = "A" }, { Key = "A" } }
				end,
				IsFinished = true,
			}
		end,
	}
	local report = Census.run({
		Stores = {
			GetStore = function()
				return duplicateStore
			end,
		},
		stores = { "PlayerData" },
	})
	Harness.equal(report.stores[1].keys, 2)
	Harness.equal(report.stores[1].duplicates, 1)
end)

H:test("relatorio nunca imprime chave ou valor de jogador", function()
	local stores = MemoryStore.stores({
		PlayerData = { ["9988776655"] = { Dinheiro = 777777 }, ["SECRET_CODE_X"] = true },
	})
	local report = Census.run({ Stores = stores })
	local markdown = Census.toMarkdown(report)
	local json = Census.toJSON(report)
	Harness.notContains(markdown, "9988776655")
	Harness.notContains(markdown, "SECRET_CODE_X")
	Harness.notContains(markdown, "777777")
	Harness.notContains(json, "9988776655")
	Harness.notContains(json, "SECRET_CODE_X")
end)

H:test("JSON e valido e reflete o relatorio", function()
	local report = Census.run({ Stores = sampleStores() })
	local decoded = serde.decode("json", Census.toJSON(report))
	Harness.equal(decoded.readOnly, true)
	Harness.equal(#decoded.stores, 4)
	Harness.equal(decoded.totals.keys, report.totals.keys)
	Harness.equal(decoded.stores[1].name, "PlayerData")
end)

H:test("vazio: store sem chaves", function()
	local report = Census.run({ Stores = MemoryStore.stores({}), stores = { "PlayerData" } })
	Harness.equal(report.stores[1].keys, 0)
	Harness.equal(report.stores[1].pages, 1)
	Harness.equal(report.stores[1].status, "OK")
end)

H:finish()
