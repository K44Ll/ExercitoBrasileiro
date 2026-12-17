-- Testes do restore: dry-run por padrao, confirmacao explicita, recusa por
-- versao, Force documentado, paginacao, extras preservados e falha no meio
-- sem corromper (re-run converge).
local Harness = require("../../tests/harness")
local Helpers = require("./helpers")
local MemoryStore = require("../memory_store")
local Backup = require("../backup")
local Restore = require("../restore")

local H = Harness.new("Restore")
local AT = 1000

local function sourceData()
	return {
		PlayerData = {
			["1001"] = { Dinheiro = 100, version = 1 },
			["1002"] = { Dinheiro = 200, version = 1 },
			["1003"] = { Dinheiro = 300, version = 1 },
		},
		CodigosUsados_v1 = { ["1001"] = { EB2026 = true } },
		AutoEquip_v2 = { ["1001"] = { "Capacete" } },
		PrisaoEB_v1 = { ["1001"] = { tempo = 60 } },
	}
end

local function makeBackup(options)
	options = options or {}
	local stores = MemoryStore.stores(options.data or sourceData())
	local document = Backup.run({
		Stores = stores,
		Now = function()
			return AT
		end,
		pageSize = options.pageSize,
	})
	assert(document ~= nil, "backup de teste falhou")
	return document, stores
end

H:test("backup -> JSON -> restore -> igualdade nas stores", function()
	local document = makeBackup()
	local decoded = Backup.fromJSON(Backup.toJSON(document))
	local target = MemoryStore.stores({})
	local result = Restore.run({
		Backup = decoded,
		Stores = target,
		Confirm = Restore.confirmationToken(decoded),
	})
	Harness.equal(result.status, "RESTORED")
	Harness.equal(result.totals.failed, 0)
	for _, name in ipairs(Backup.DEFAULT_STORES) do
		local targetStore = target:GetStore(name)
		for key, entry in pairs(document.stores[name].entries) do
			Harness.truthy(
				Helpers.deepEqual(targetStore:Raw(key), entry.value),
				name .. " divergiu apos o restore"
			)
		end
	end
end)

H:test("dry-run e o padrao: sem confirmacao nada e escrito", function()
	local document = makeBackup()
	local target = MemoryStore.stores({})
	local result = Restore.run({ Backup = document, Stores = target })
	Harness.equal(result.status, "DRY_RUN")
	Harness.truthy(result.dryRun)
	Harness.equal(result.totals.create, 6)
	Harness.contains(result.confirmation, "RESTORE ")
	for _, name in ipairs(Backup.DEFAULT_STORES) do
		local store = target:GetStore(name)
		Harness.equal(store.calls.set, 0, name .. " recebeu SetAsync")
		Harness.equal(store.calls.update, 0, name .. " recebeu UpdateAsync")
		Harness.equal(store.calls.remove, 0, name .. " recebeu RemoveAsync")
	end
end)

H:test("confirmacao errada continua dry-run", function()
	local document = makeBackup()
	local target = MemoryStore.stores({})
	local result = Restore.run({ Backup = document, Stores = target, Confirm = "RESTORE errado" })
	Harness.equal(result.status, "DRY_RUN")
	Harness.equal(target:GetStore("PlayerData").calls.update, 0)
end)

H:test("recusa quando a store esta mais nova que o backup", function()
	local document = makeBackup()
	local target = MemoryStore.stores({})
	local playerData = target:GetStore("PlayerData")
	playerData:Seed("1001", { Dinheiro = 999, version = 1 })
	playerData.ListVersionsAsync = function()
		return {
			GetCurrentPage = function()
				return { { Version = "v2", UpdatedTime = AT + 60 } }
			end,
			IsFinished = true,
		}
	end
	local result = Restore.run({
		Backup = document,
		Stores = target,
		Confirm = Restore.confirmationToken(document),
	})
	Harness.equal(result.status, "REFUSED_NEWER")
	Harness.equal(result.totals.blocked, 1)
	Harness.equal(playerData.calls.update, 0)
	Harness.equal(playerData:Raw("1001").Dinheiro, 999)
end)

H:test("sem info de versao, chave alterada bloqueia; Force restaura", function()
	local document = makeBackup()
	local target = MemoryStore.stores({
		PlayerData = { ["1001"] = { Dinheiro = 5, version = 1 } },
	})
	local token = Restore.confirmationToken(document)
	local refused = Restore.run({ Backup = document, Stores = target, Confirm = token })
	Harness.equal(refused.status, "REFUSED_NEWER")
	Harness.equal(target:GetStore("PlayerData"):Raw("1001").Dinheiro, 5)

	local forced = Restore.run({ Backup = document, Stores = target, Confirm = token, Force = true })
	Harness.equal(forced.status, "RESTORED")
	Harness.equal(target:GetStore("PlayerData"):Raw("1001").Dinheiro, 100)
end)

H:test("versao anterior ao backup permite restaurar sem force", function()
	local document = makeBackup()
	local target = MemoryStore.stores({
		PlayerData = { ["1001"] = { Dinheiro = 5, version = 1 } },
	})
	local playerData = target:GetStore("PlayerData")
	playerData.ListVersionsAsync = function()
		return {
			GetCurrentPage = function()
				return { { UpdatedTime = AT - 10 } }
			end,
			IsFinished = true,
		}
	end
	local result = Restore.run({
		Backup = document,
		Stores = target,
		Confirm = Restore.confirmationToken(document),
	})
	Harness.equal(result.status, "RESTORED")
	Harness.equal(playerData:Raw("1001").Dinheiro, 100)
end)

H:test("restore pagina a listagem e preserva chaves extras", function()
	local document = makeBackup({ pageSize = 2 })
	local seeded = {}
	for index = 1, 5 do
		seeded[("200%d"):format(index)] = { Dinheiro = index, version = 1 }
	end
	local target = MemoryStore.stores({ PlayerData = seeded })
	local playerData = target:GetStore("PlayerData")
	local pagesSeen = 0
	local originalList = playerData.ListKeysAsync
	playerData.ListKeysAsync = function(self, prefix, pageSize)
		local pages = originalList(self, prefix, pageSize)
		local getCurrent = pages.GetCurrentPage
		pages.GetCurrentPage = function(...)
			pagesSeen += 1
			return getCurrent(...)
		end
		return pages
	end
	local result = Restore.run({
		Backup = document,
		Stores = target,
		Confirm = Restore.confirmationToken(document),
		pageSize = 2,
	})
	Harness.equal(result.status, "RESTORED")
	Harness.equal(pagesSeen, 3) -- 5 chaves existentes / 2 por pagina
	Harness.equal(result.totals.extra, 5)
	Harness.equal(playerData:Raw("2001").Dinheiro, 1) -- extra nunca e apagada
	Harness.equal(playerData:Raw("1001").Dinheiro, 100)
end)

H:test("falha no meio da escrita: PARTIAL, sem valor pela metade e re-run converge", function()
	local document = makeBackup()
	local target = MemoryStore.stores({})
	local playerData = target:GetStore("PlayerData")
	local writes = 0
	playerData.onUpdate = function()
		writes += 1
		if writes == 2 then
			playerData.failNext = 3 -- derruba as 3 tentativas da 2a escrita
		end
	end
	local token = Restore.confirmationToken(document)
	local result = Restore.run({
		Backup = document,
		Stores = target,
		Confirm = token,
		Retry = { attempts = 3 },
	})
	Harness.equal(result.status, "PARTIAL")
	Harness.truthy(result.stopped)
	Harness.equal(result.totals.failed, 1)
	Harness.equal(playerData:Raw("1001").Dinheiro, 100) -- 1a escrita aplicada
	Harness.equal(playerData:Raw("1002"), nil) -- 2a nao ficou pela metade

	playerData.onUpdate = nil
	local again = Restore.run({ Backup = document, Stores = target, Confirm = token })
	Harness.equal(again.status, "RESTORED")
	Harness.equal(playerData:Raw("1002").Dinheiro, 200)
	Harness.equal(playerData:Raw("1003").Dinheiro, 300)
	Harness.equal(target:GetStore("PrisaoEB_v1"):Raw("1001").tempo, 60)
end)

H:test("relatorio nao imprime chaves nem valores", function()
	local data = {
		PlayerData = { ["CHAVE-SUPER-SECRETA"] = { Dinheiro = 424242, version = 1 } },
		CodigosUsados_v1 = { ["CHAVE-SUPER-SECRETA"] = { ["CODIGO-SECRETO-XYZ"] = true } },
		AutoEquip_v2 = { ["CHAVE-SUPER-SECRETA"] = { "ITEM-SECRETO-XYZ" } },
		PrisaoEB_v1 = {},
	}
	local document = makeBackup({ data = data })
	local markdown = Restore.toMarkdown(Restore.run({
		Backup = document,
		Stores = MemoryStore.stores({}),
	}))
	Harness.notContains(markdown, "CHAVE-SUPER-SECRETA")
	Harness.notContains(markdown, "CODIGO-SECRETO-XYZ")
	Harness.notContains(markdown, "ITEM-SECRETO-XYZ")
	Harness.notContains(markdown, "424242")
end)

H:test("backup invalido ou schema futuro e recusado", function()
	local invalid = Restore.run({ Backup = { hello = true } })
	Harness.equal(invalid.status, "INVALID_BACKUP")
	local future = Restore.run({
		Backup = { format = Backup.FORMAT, schemaVersion = 99, createdAt = 1, stores = {} },
	})
	Harness.equal(future.status, "INVALID_BACKUP")
	Harness.contains(future.reason, "schemaVersion")
end)

H:finish()
