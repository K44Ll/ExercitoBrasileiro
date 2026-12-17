-- Testes do backup: documento versionado, hash por chave, paginacao com
-- retry, falha no meio sem documento parcial e nenhuma PII no resumo.
local Harness = require("../../tests/harness")
local Helpers = require("./helpers")
local MemoryStore = require("../memory_store")
local Backup = require("../backup")

local H = Harness.new("Backup")

local function sampleData()
	return {
		PlayerData = {
			["1001"] = { Dinheiro = 1234, version = 1 },
			["1002"] = { Dinheiro = 50, version = 1 },
			["1003"] = { Dinheiro = 0, version = 1 },
			["1004"] = { Dinheiro = 7, version = 1 },
			["1005"] = { Dinheiro = 9, version = 1 },
		},
		CodigosUsados_v1 = { ["1001"] = { EB2026 = true } },
		AutoEquip_v2 = { ["1001"] = { "Capacete", "Colete" } },
		PrisaoEB_v1 = { ["1001"] = { tempo = 240 } },
	}
end

local function run(data, options)
	options = options or {}
	options.Stores = MemoryStore.stores(data or sampleData())
	options.Now = options.Now or function()
		return 1000
	end
	local document, failure = Backup.run(options)
	return document, failure, options.Stores
end

H:test("documento versionado com metadados e hashes", function()
	local document = run()
	Harness.truthy(document ~= nil)
	Harness.equal(document.format, "EB-LegacyBackup")
	Harness.equal(document.schemaVersion, Backup.SCHEMA_VERSION)
	Harness.equal(document.hashAlgorithm, "fnv1a32")
	Harness.equal(document.createdAt, 1000)
	Harness.equal(document.finishedAt, 1000)
	Harness.contains(document.id, "1000-")
	Harness.equal(document.summary.stores, 4)
	Harness.equal(document.summary.saved, 8)
	Harness.equal(document.stores.PlayerData.saved, 5)
	Harness.equal(document.stores.PlayerData.pages, 1)
	Harness.equal(#document.stores.PlayerData.hash, 8)
	Harness.equal(#document.stores.PlayerData.entries["1001"].hash, 8)
	Harness.equal(document.stores.PlayerData.entries["1001"].value.Dinheiro, 1234)
end)

H:test("hash e canonico: ordem de insercao nao muda, valor muda", function()
	local first = { a = 1, b = { 2, 3 } }
	local second = {}
	second.b = { 2, 3 }
	second.a = 1
	Harness.equal(Backup.hash(first), Backup.hash(second))
	local different = { a = 1, b = { 2, 4 } }
	Harness.truthy(Backup.hash(first) ~= Backup.hash(different))
	Harness.equal(Backup.hashText(""), Backup.hashText(""))
end)

H:test("paginacao percorre todas as paginas", function()
	local document = run(nil, { pageSize = 2 })
	Harness.equal(document.stores.PlayerData.pages, 3)
	Harness.equal(document.stores.PlayerData.keys, 5)
	Harness.equal(document.stores.PlayerData.saved, 5)
end)

H:test("retry recupera falha transitoria de leitura", function()
	local stores = MemoryStore.stores(sampleData())
	stores:GetStore("PlayerData").failNext = 1
	local waits = {}
	local document = Backup.run({
		Stores = stores,
		Now = function()
			return 1000
		end,
		Retry = {
			attempts = 3,
			Wait = function(seconds)
				table.insert(waits, seconds)
			end,
		},
	})
	Harness.truthy(document ~= nil)
	Harness.equal(document.stores.PlayerData.saved, 5)
	Harness.equal(#waits, 1)
end)

H:test("falha persistente no meio: nenhum documento parcial e nenhuma escrita", function()
	local stores = MemoryStore.stores(sampleData())
	stores:GetStore("PlayerData").failNext = 1000000
	local document, failure = Backup.run({ Stores = stores })
	Harness.equal(document, nil)
	Harness.equal(failure.code, "BACKUP_INCOMPLETE")
	Harness.equal(failure.errors[1].store, "PlayerData")
	Harness.equal(failure.errors[1].code, "READ_FAILED")
	for _, name in ipairs(Backup.DEFAULT_STORES) do
		local store = stores:GetStore(name)
		Harness.equal(store.calls.set, 0, name .. " recebeu SetAsync")
		Harness.equal(store.calls.update, 0, name .. " recebeu UpdateAsync")
		Harness.equal(store.calls.remove, 0, name .. " recebeu RemoveAsync")
	end
end)

H:test("falha na paginacao vira LIST_FAILED com contagem parcial", function()
	local stores = MemoryStore.stores(sampleData())
	stores:GetStore("PlayerData").failListAtPage = 2
	local document, failure = Backup.run({ Stores = stores, pageSize = 2 })
	Harness.equal(document, nil)
	Harness.equal(failure.errors[1].code, "LIST_FAILED")
	Harness.equal(failure.errors[1].pages, 1)
	Harness.equal(failure.errors[1].saved, 0)
end)

H:test("limite de paginas interrompe o backup", function()
	local document, failure = run(nil, { pageSize = 2, maxPages = 1 })
	Harness.equal(document, nil)
	Harness.equal(failure.errors[1].code, "LIST_LIMIT")
end)

H:test("store indisponivel derruba o backup", function()
	local document, failure = Backup.run({
		Stores = {
			GetStore = function()
				return nil
			end,
		},
	})
	Harness.equal(document, nil)
	Harness.equal(failure.errors[1].code, "UNAVAILABLE")
end)

H:test("JSON roundtrip preserva id, hashes e valores", function()
	local document = run()
	local decoded = Backup.fromJSON(Backup.toJSON(document))
	Harness.equal(decoded.id, document.id)
	Harness.equal(decoded.schemaVersion, document.schemaVersion)
	for _, name in ipairs(Backup.DEFAULT_STORES) do
		Harness.equal(decoded.stores[name].hash, document.stores[name].hash)
		Harness.truthy(Helpers.deepEqual(decoded.stores[name].entries, document.stores[name].entries))
	end
end)

H:test("resumo nunca imprime chave nem valor", function()
	local data = sampleData()
	data.PlayerData["chave-secreta-xyz"] = { segredo = "valor-secreto-xyz" }
	local document = run(data)
	local summary = Backup.summary(document)
	Harness.contains(summary, "PlayerData")
	Harness.contains(summary, "Id:")
	Harness.notContains(summary, "chave-secreta-xyz")
	Harness.notContains(summary, "valor-secreto-xyz")
	Harness.notContains(summary, "EB2026")
	Harness.notContains(summary, "Capacete")
end)

H:finish()
