-- Testes do dry-run: bundle, DataService contra store em memoria, diff e
-- garantia de que nada e escrito no legado nem em profile_v2 real.
local Harness = require("../../tests/harness")
local Helpers = require("./helpers")
local MemoryStore = require("../memory_store")
local Namespaces = require("../namespaces")
local DryRun = require("../dryrun")

local H = Harness.new("DryRun")
local UID = 1001

local function legacyData()
	return {
		PlayerData = {
			["1001"] = { Dinheiro = 1234, version = 1, __sessionLock = { jobId = "legado", time = 1 } },
		},
		CodigosUsados_v1 = { ["1001"] = { EB2026 = true, OUTRO = true } },
		AutoEquip_v2 = { ["1001"] = { "Capacete", "Colete" } },
		PrisaoEB_v1 = { ["1001"] = { tempo = 240 } },
	}
end

local function run(data)
	local stores = MemoryStore.stores(data or legacyData())
	local profileStore = MemoryStore.new()
	local result = DryRun.run({ Stores = stores, ProfileStore = profileStore, UserId = UID })
	return result, stores, profileStore
end

H:test("MIG-04 bundle composto -> os 4 namespaces com os valores exatos", function()
	local result = run()
	Harness.equal(result.status, "SIMULATED")
	Harness.equal(result.after.wallet.amount, 1234)
	Harness.equal(Helpers.countKeys(result.after.codes.used), 2)
	Harness.equal(#result.after.autoEquip.items, 2)
	Harness.equal(result.after.prison.remaining, 240)
	for _, namespace in ipairs(Namespaces.ORDER) do
		Harness.truthy(result.diff[namespace].equal, namespace .. " divergiu")
	end
end)

H:test("nunca escreve nas stores legadas e nao persiste o perfil", function()
	local result, stores = run()
	Harness.equal(result.status, "SIMULATED")
	for _, name in ipairs({ "PlayerData", "CodigosUsados_v1", "AutoEquip_v2", "PrisaoEB_v1" }) do
		local store = stores:GetStore(name)
		Harness.equal(store.calls.set, 0, name .. " recebeu SetAsync")
		Harness.equal(store.calls.update, 0, name .. " recebeu UpdateAsync")
		Harness.equal(store.calls.remove, 0, name .. " recebeu RemoveAsync")
		Harness.truthy(store.calls.get > 0, name .. " deveria ter sido lida")
	end
end)

H:test("bundle descarta __sessionLock e nao leva o lock para os namespaces", function()
	local result = run()
	Harness.equal(result.bundle.__legacy.playerData.__sessionLock, nil)
	Harness.equal(result.profile.namespaces.playerData, nil)
	Harness.equal(result.profile.namespaces.__legacy, nil)
	Harness.equal(result.profile.namespaces.wallet.amount, 1234)
end)

H:test("normaliza com avisos: string de dinheiro, itens demais e pena enorme", function()
	local data = legacyData()
	data.PlayerData["1001"] = { Dinheiro = "500" }
	data.AutoEquip_v2["1001"] = {}
	for index = 1, 12 do
		data.AutoEquip_v2["1001"][index] = "Item" .. index
	end
	data.PrisaoEB_v1["1001"] = { tempo = 1e9 }
	local result = run(data)
	Harness.equal(result.status, "SIMULATED")
	Harness.equal(result.after.wallet.amount, 500)
	Harness.equal(#result.after.autoEquip.items, Namespaces.MAX_AUTO_EQUIP)
	Harness.equal(result.after.prison.remaining, Namespaces.MAX_PENA)
	Harness.truthy(#result.warnings + #result.normalizeWarnings + #result.migrateWarnings > 0)
end)

H:test("falha de leitura -> IMPORT_READ_FAILED e nada semeado no perfil", function()
	local stores = MemoryStore.stores(legacyData())
	stores:GetStore("PrisaoEB_v1").failNext = 10
	local profileStore = MemoryStore.new()
	local result = DryRun.run({ Stores = stores, ProfileStore = profileStore, UserId = UID })
	Harness.equal(result.status, "IMPORT_READ_FAILED")
	Harness.equal(profileStore:Raw("profile_v2/1001"), nil)
end)

H:test("PlayerData nao-tabela -> IMPORT_READ_FAILED", function()
	local data = legacyData()
	data.PlayerData["1001"] = 42
	local result = run(data)
	Harness.equal(result.status, "IMPORT_READ_FAILED")
end)

H:test("PlayerData com conflito numerica x string: numerica vence", function()
	local data = legacyData()
	data.PlayerData[UID] = { Dinheiro = 50 }
	data.PlayerData["1001"] = { Dinheiro = 70 }
	local result = run(data)
	Harness.equal(result.status, "SIMULATED")
	Harness.equal(result.after.wallet.amount, 50)
	Harness.truthy(result.sources.playerData.conflict)
end)

H:test("jogador sem nenhum dado legado: defaults, sem erro", function()
	local stores = MemoryStore.stores({})
	local result = DryRun.run({ Stores = stores, ProfileStore = MemoryStore.new(), UserId = UID })
	Harness.equal(result.status, "SIMULATED")
	Harness.equal(result.after.wallet.amount, 0)
	Harness.equal(Helpers.countKeys(result.after.codes.used), 0)
	Harness.equal(#result.after.autoEquip.items, 0)
	Harness.equal(result.after.prison.remaining, 0)
end)

H:test("duas execucoes produzem o mesmo resultado (idempotente)", function()
	local first = run()
	local second = run()
	for _, namespace in ipairs(Namespaces.ORDER) do
		Harness.truthy(
			Helpers.deepEqual(first.after[namespace], second.after[namespace]),
			namespace .. " mudou entre execucoes"
		)
	end
end)

H:test("markdown do dry-run nao expoe o valor bruto de codigos", function()
	local result = run()
	local markdown = DryRun.toMarkdown(result)
	Harness.contains(markdown, "Status: SIMULATED")
	Harness.notContains(markdown, "EB2026")
	Harness.notContains(markdown, "Capacete")
end)

H:finish()
