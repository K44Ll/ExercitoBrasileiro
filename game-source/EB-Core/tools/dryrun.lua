-- Dry-run da migracao (fase W1) - NENHUMA ESCRITA.
--
-- Para um jogador amostrado:
--   1. le as 4 stores legadas (somente GetAsync, via LegacyReader);
--   2. monta o bundle composto ({ __legacy = {...} }) so com leituras OK;
--   3. semeia um DataStore EM MEMORIA com o bundle em profile_v2/{uid};
--   4. roda o DataService real (LoadProfile + migrate dos 4 namespaces);
--   5. compara o legado normalizado com o resultado do DataService e imprime.
--
-- O store de destino e sempre em memoria: profile_v2 real nunca e tocado. As
-- stores legadas so recebem GetAsync - nunca SetAsync/UpdateAsync/RemoveAsync.
--
-- Roblox Studio (W1 sombra, leitura real):
--   DryRun.runForUser(userId)
-- Lune (ensaio com fixture):
--   lune run tools/cli.lua dryrun --fixture tools/tests/fixtures/dryrun_sample.json --user 1001

local function requireModule(relative, robloxPath)
	if script ~= nil then
		return require(robloxPath())
	end
	return require(relative)
end

local DataService = requireModule("../src/DataService", function()
	return script.Parent.Parent.src.DataService
end)
local Namespaces = requireModule("./namespaces", function()
	return script.Parent.namespaces
end)
local LegacyReader = requireModule("./legacy_reader", function()
	return script.Parent.legacy_reader
end)
local MemoryStore = requireModule("./memory_store", function()
	return script.Parent.memory_store
end)

local DryRun = {}

local function deepEqual(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

DryRun.deepEqual = deepEqual

local function countKeys(source)
	local count = 0
	if type(source) == "table" then
		for _ in pairs(source) do
			count += 1
		end
	end
	return count
end

-- Resumo seguro por namespace: valores de jogo, nunca strings brutas de
-- codigos ou nomes de itens.
function DryRun.summarize(namespace, value)
	if type(value) ~= "table" then
		return "-"
	end
	if namespace == "wallet" then
		return "amount=" .. tostring(value.amount)
	elseif namespace == "codes" then
		return countKeys(value.used) .. " codigo(s)"
	elseif namespace == "autoEquip" then
		return tostring(#(value.items or {})) .. " item(ns)"
	elseif namespace == "prison" then
		return "remaining=" .. tostring(value.remaining)
	end
	return "-"
end

local function markdownSourceRow(name, storeName, source)
	local status = "?"
	local form = "-"
	local note = ""
	if source ~= nil then
		status = source.status or "?"
		if source.form ~= nil then
			form = source.form
		end
		if name == "playerData" then
			if source.numericReadSupported == true then
				note = "chave numerica aceita pelo motor"
			else
				note = "chave numerica recusada (usa string)"
			end
			if source.conflict then
				note = note .. "; CONFLITO numerica x string (numerica venceu)"
			end
		end
		if source.error ~= nil then
			note = note .. " erro: " .. tostring(source.error)
		end
	end
	return ("| %s | %s | %s | %s | %s |"):format(name, storeName, status, form, note)
end

-- deps:
--   Stores     = { GetStore(name) }  (obrigatorio)
--   UserId     = number              (obrigatorio)
--   Now        = function?           (default os.time)
--   ProfileStore = store em memoria? (default MemoryStore.new())
--   Events     = EventService fake?  (opcional, so para testes)
function DryRun.run(deps)
	deps = deps or {}
	local now = deps.Now or os.time
	local userId = deps.UserId
	local read = LegacyReader.readForUser({ Stores = deps.Stores, UserId = userId, Now = now })

	local result = {
		userId = userId,
		at = now(),
		status = "IMPORT_READ_FAILED",
		sources = read.sources,
		warnings = read.warnings,
		normalizeWarnings = {},
		migrateWarnings = {},
		profileKey = ("profile_v2/%d"):format(userId),
	}
	local bundle, reason, detail = LegacyReader.buildBundle(read, { Now = result.at })
	if bundle == nil then
		result.reason = reason
		result.detail = detail
		return result
	end
	result.bundle = bundle

	-- O que o legado "quer dizer" ao passar pelo mesmo migrate, fonte a fonte.
	local normalizeSpecs = Namespaces.build(function(namespace, message)
		table.insert(result.normalizeWarnings, namespace .. ": " .. message)
	end)
	result.normalized = {
		wallet = normalizeSpecs.wallet.migrate(read.sources.playerData.value, 0),
		codes = normalizeSpecs.codes.migrate(read.sources.codes.value, 0),
		autoEquip = normalizeSpecs.autoEquip.migrate(read.sources.autoEquip.value, 0),
		prison = normalizeSpecs.prison.migrate(read.sources.prison.value, 0),
	}

	-- Destino SEMPRE em memoria. Ninguem escreve em profile_v2 real.
	local profileStore = deps.ProfileStore or MemoryStore.new()
	profileStore:Seed(result.profileKey, bundle)

	local service = DataService.new({
		Events = deps.Events,
		Stores = {
			GetStore = function(_self, _name)
				return profileStore
			end,
		},
		IsPlayer = function(value)
			return type(value) == "table" and type(value.UserId) == "number"
		end,
		GenerateId = function()
			return "dryrun"
		end,
	})
	local migrateSpecs = Namespaces.build(function(namespace, message)
		table.insert(result.migrateWarnings, namespace .. ": " .. message)
	end)
	for name, spec in pairs(migrateSpecs) do
		service:RegisterNamespace(name, spec)
	end
	local started, startCode = service:Start()
	if not started then
		result.status = "MIGRATE_FAILED"
		result.reason = startCode
		return result
	end

	local player = deps.Player or { UserId = userId }
	local ok, code = service:LoadProfile(player)
	result.load = { ok = ok, code = code }
	if not ok then
		result.status = "MIGRATE_FAILED"
		result.reason = code
		return result
	end

	result.status = "SIMULATED"
	result.after = {}
	result.diff = {}
	for _, namespace in ipairs(Namespaces.ORDER) do
		local after = service:Get(player, namespace)
		result.after[namespace] = after
		result.diff[namespace] = {
			equal = deepEqual(result.normalized[namespace], after),
			before = result.normalized[namespace],
			after = after,
		}
	end
	-- Apenas o store em memoria: usado pelo relatorio e pelos testes.
	result.profile = profileStore:Raw(result.profileKey)
	return result
end

-- Entrada Roblox: le as stores legadas reais do universo atual (somente
-- leitura) e simula a migracao contra um store em memoria. Nao escreve nada.
function DryRun.runForUser(userId, options)
	if game == nil then
		error("DryRun.runForUser so roda no Roblox Studio/servidor", 2)
	end
	options = options or {}
	local DataStoreService = game:GetService("DataStoreService")
	local Stores = {
		GetStore = function(_self, name)
			return DataStoreService:GetDataStore(name)
		end,
	}
	return DryRun.run({
		Stores = Stores,
		UserId = userId,
		ProfileStore = MemoryStore.new(),
		Events = options.Events,
	})
end

function DryRun.toMarkdown(result)
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end
	add("# Dry-run de migracao (W1) - nenhuma escrita")
	add("")
	add("- UserId: " .. tostring(result.userId))
	add("- Executado em: " .. os.date("%Y-%m-%d %H:%M:%S", result.at))
	add("- Status: " .. tostring(result.status))
	if result.reason ~= nil then
		add("- Motivo: " .. tostring(result.reason))
	end
	add("- Perfil de destino: " .. tostring(result.profileKey) .. " em store EM MEMORIA (nao persistido)")
	add("")
	add("## Fontes legadas (somente leitura)")
	add("")
	add("| Fonte | Store | Status | Forma | Observacao |")
	add("|---|---|---|---|---|")
	for _, name in ipairs(LegacyReader.ORDER) do
		add(markdownSourceRow(name, LegacyReader.STORE_NAMES[name], result.sources[name]))
	end
	add("")
	if result.bundle ~= nil then
		add("## Bundle de staging (em memoria)")
		add("")
		local present = {}
		for _, name in ipairs({ "playerData", "codes", "autoEquip", "prison" }) do
			if result.bundle.__legacy[name] ~= nil then
				table.insert(present, name)
			end
		end
		add("- Fontes presentes: " .. (#present > 0 and table.concat(present, ", ") or "nenhuma"))
		if result.sources.playerData ~= nil and type(result.sources.playerData.value) == "table" and result.sources.playerData.value.__sessionLock ~= nil then
			add("- `__sessionLock` legado: descartado do bundle")
		end
		add("")
	end
	if result.diff ~= nil then
		add("## Diff (legado normalizado x DataService)")
		add("")
		add("| Namespace | Legado normalizado | DataService | Divergencia |")
		add("|---|---|---|---|")
		for _, namespace in ipairs(Namespaces.ORDER) do
			local row = result.diff[namespace]
			add(("| %s | %s | %s | %s |"):format(
				namespace,
				DryRun.summarize(namespace, row.before),
				DryRun.summarize(namespace, row.after),
				if row.equal then "nao" else "SIM"
			))
		end
		add("")
	end
	local warnings = {}
	local seenWarnings = {}
	local function addWarning(message)
		if not seenWarnings[message] then
			seenWarnings[message] = true
			table.insert(warnings, message)
		end
	end
	for _, message in ipairs(result.warnings or {}) do
		addWarning(message)
	end
	for _, message in ipairs(result.normalizeWarnings or {}) do
		addWarning(message)
	end
	for _, message in ipairs(result.migrateWarnings or {}) do
		addWarning(message)
	end
	if #warnings > 0 then
		add("## Avisos")
		add("")
		for _, message in ipairs(warnings) do
			add("- " .. message)
		end
		add("")
	end
	add("Nada foi gravado: legado somente leitura e destino em memoria.")
	return table.concat(lines, "\n")
end

return DryRun
