-- Testes do LegacyReader: leitura somente-leitura das 4 stores legadas,
-- conflito numerica x string no PlayerData e recusa de bundle sem as leituras.
local Harness = require("../../tests/harness")
local Helpers = require("./helpers")
local MemoryStore = require("../memory_store")
local LegacyReader = require("../legacy_reader")

local H = Harness.new("Legacy")
local UID = 123

local function read(stores)
	return LegacyReader.readForUser({ Stores = stores, UserId = UID, Now = function()
		return 1000
	end })
end

local function fullData()
	return {
		PlayerData = {
			["123"] = { Dinheiro = 50, version = 1, __sessionLock = { jobId = "legado", time = 1 }, extra = "nao copiar" },
		},
		CodigosUsados_v1 = { ["123"] = { CODIGO = true } },
		AutoEquip_v2 = { ["123"] = { "Capacete", "Colete" } },
		PrisaoEB_v1 = { ["123"] = { tempo = 60 } },
	}
end

H:test("le as 4 fontes e marca ausencia como sucesso", function()
	local stores = MemoryStore.stores(fullData())
	local result = read(stores)
	Harness.truthy(result.ok)
	Harness.equal(result.at, 1000)
	Harness.equal(result.sources.playerData.status, "ok")
	Harness.equal(result.sources.codes.status, "ok")
	Harness.equal(result.sources.autoEquip.status, "ok")
	Harness.equal(result.sources.prison.status, "ok")

	local empty = read(MemoryStore.stores({}))
	Harness.truthy(empty.ok, "chave ausente nao e falha")
	Harness.equal(empty.sources.playerData.status, "absent")
	Harness.equal(empty.sources.codes.status, "absent")
end)

H:test("falha de leitura de qualquer fonte derruba o import", function()
	local stores = MemoryStore.stores(fullData())
	stores:GetStore("CodigosUsados_v1").failNext = 10
	local result = read(stores)
	Harness.falsy(result.ok)
	Harness.equal(result.sources.codes.status, "failed")
	Harness.equal(result.sources.playerData.status, "ok", "as outras fontes continuam no relatorio")
	local bundle, code = LegacyReader.buildBundle(result)
	Harness.equal(bundle, nil)
	Harness.equal(code, "IMPORT_READ_FAILED")
end)

H:test("store indisponivel nao lanca", function()
	local stores = {
		GetStore = function()
			return nil
		end,
	}
	local result = read(stores)
	Harness.falsy(result.ok)
	Harness.equal(result.sources.playerData.status, "unavailable")
	Harness.equal(result.sources.prison.status, "unavailable")
end)

H:test("PlayerData: chave numerica e string divergentes -> numerica autoritativa + aviso", function()
	local stores = MemoryStore.stores(fullData())
	local playerData = stores:GetStore("PlayerData")
	playerData:Seed(UID, { Dinheiro = 10 })
	playerData:Seed(tostring(UID), { Dinheiro = 20 })
	local result = read(stores)
	Harness.equal(result.sources.playerData.value.Dinheiro, 10)
	Harness.equal(result.sources.playerData.form, "number")
	Harness.truthy(result.sources.playerData.conflict)
	Harness.truthy(#result.warnings >= 1)
end)

H:test("PlayerData: chave numerica e string iguais -> sem conflito", function()
	local stores = MemoryStore.stores(fullData())
	local playerData = stores:GetStore("PlayerData")
	playerData:Seed(UID, { Dinheiro = 10 })
	playerData:Seed(tostring(UID), { Dinheiro = 10 })
	local result = read(stores)
	Harness.falsy(result.sources.playerData.conflict)
	Harness.equal(result.sources.playerData.value.Dinheiro, 10)
end)

H:test("PlayerData: motor recusa chave numerica -> usa string sem falhar", function()
	local stores = MemoryStore.stores(fullData())
	local playerData = Helpers.stringOnlyStore({ ["123"] = { Dinheiro = 33 } })
	stores.GetStore = function(_self, name)
		if name == "PlayerData" then
			return playerData
		end
		return MemoryStore.new({})
	end
	local result = read(stores)
	Harness.truthy(result.ok)
	Harness.equal(result.sources.playerData.value.Dinheiro, 33)
	Harness.falsy(result.sources.playerData.numericReadSupported)
end)

H:test("buildBundle: whitelist de PlayerData, sem __sessionLock, so fontes presentes", function()
	local result = read(MemoryStore.stores(fullData()))
	local bundle = LegacyReader.buildBundle(result, { Now = 2000 })
	Harness.truthy(bundle ~= nil)
	Harness.equal(bundle.__legacy.source, "migration-v1")
	Harness.equal(bundle.__legacy.at, 2000)
	Harness.equal(bundle.__legacy.playerData.Dinheiro, 50)
	Harness.equal(bundle.__legacy.playerData.version, 1)
	Harness.equal(bundle.__legacy.playerData.extra, nil, "campo fora da whitelist nao entra")
	Harness.equal(bundle.__legacy.playerData.__sessionLock, nil, "lock legado nunca entra")
	Harness.truthy(bundle.__legacy.codes ~= nil)

	local partial = read(MemoryStore.stores({ PlayerData = fullData().PlayerData }))
	local partialBundle = LegacyReader.buildBundle(partial)
	Harness.truthy(partialBundle ~= nil)
	Harness.equal(partialBundle.__legacy.codes, nil)
	Harness.equal(partialBundle.__legacy.autoEquip, nil)
end)

H:test("buildBundle recusa PlayerData nao-tabela", function()
	local data = fullData()
	data.PlayerData["123"] = 42
	local result = read(MemoryStore.stores(data))
	Harness.equal(result.sources.playerData.status, "ok")
	local bundle, code = LegacyReader.buildBundle(result)
	Harness.equal(bundle, nil)
	Harness.equal(code, "IMPORT_READ_FAILED")
end)

H:finish()
