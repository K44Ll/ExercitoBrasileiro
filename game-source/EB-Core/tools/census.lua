-- Censo das stores legadas (fase W0) - SOMENTE LEITURA.
--
-- Percorre as chaves com ListKeysAsync e produz um relatorio AGREGADO:
-- contagem por store, chaves na forma numerica de UserId (so digitos) x outras,
-- anomalias de formato e falhas de paginacao. Nunca imprime chave de jogador,
-- nome de jogador nem valor: o relatorio so tem contagens e mensagens do motor.
--
-- Uso no Roblox Studio (leitura real, ver docs/Migracao-W0-W1.md):
--   Census.runInRoblox()   -> relatorio (tabela)
--   print(Census.toMarkdown(report))
--
-- Uso em Lune (ensaio offline com um store em memoria):
--   lune run tools/cli.lua census --fixture tools/tests/fixtures/census_sample.json

local Census = {}

Census.DEFAULT_STORES = { "PlayerData", "CodigosUsados_v1", "AutoEquip_v2", "PrisaoEB_v1" }
Census.MAX_KEYS_DEFAULT = 200000
Census.MAX_PAGES_DEFAULT = 500
Census.LONG_KEY = 50

-- Keys de DataStore sao sempre strings. A "chave numerica" historica do
-- PlayerData chega aqui como string de digitos; e essa a distincao que importa.
function Census.classifyKey(key)
	if type(key) ~= "string" then
		return "invalid"
	end
	if key == "" then
		return "empty"
	end
	if string.match(key, "^%d+$") ~= nil then
		return "numeric"
	end
	return "other"
end

local function lengthBucket(length)
	if length <= 10 then
		return "1-10"
	end
	if length <= 19 then
		return "11-19"
	end
	if length <= 36 then
		return "20-36"
	end
	return "37+"
end

local function emptyStats(name, status, err)
	return {
		name = name,
		status = status,
		keys = 0,
		pages = 0,
		numeric = 0,
		other = 0,
		empty = 0,
		long = 0,
		leadingZero = 0,
		precisionRisk = 0,
		duplicates = 0,
		invalidEntries = 0,
		buckets = {},
		error = err,
		truncated = false,
	}
end

-- Percorre uma store com limites duros (maxKeys/maxPages) para nunca rodar sem
-- fim. Retorna estatisticas parciais com status OK|PARTIAL|FAILED|TRUNCATED.
function Census.censusStore(store, options)
	options = options or {}
	local stats = emptyStats(options.name or "?", "OK", nil)

	local ok, pages = pcall(function()
		return store:ListKeysAsync(nil, options.pageSize)
	end)
	if not ok then
		stats.status = "FAILED"
		stats.error = tostring(pages)
		return stats
	end

	local maxKeys = options.maxKeys or Census.MAX_KEYS_DEFAULT
	local maxPages = options.maxPages or Census.MAX_PAGES_DEFAULT
	local seen = {}

	while true do
		local pageOk, page = pcall(function()
			return pages:GetCurrentPage()
		end)
		if not pageOk then
			stats.status = "PARTIAL"
			stats.error = tostring(page)
			break
		end
		stats.pages += 1

		for _, entry in ipairs(page or {}) do
			local key = entry
			if type(entry) == "table" then
				key = entry.Key
			end
			if type(key) == "string" then
				stats.keys += 1
				if seen[key] then
					stats.duplicates += 1
				end
				seen[key] = true

				local kind = Census.classifyKey(key)
				if kind == "numeric" then
					stats.numeric += 1
					if #key > 1 and string.sub(key, 1, 1) == "0" then
						stats.leadingZero += 1
					elseif tostring(tonumber(key)) ~= key then
						stats.precisionRisk += 1
					end
				elseif kind == "empty" then
					stats.empty += 1
				else
					stats.other += 1
				end
				if #key > Census.LONG_KEY then
					stats.long += 1
				end
				local bucket = lengthBucket(#key)
				stats.buckets[bucket] = (stats.buckets[bucket] or 0) + 1
			else
				stats.invalidEntries += 1
			end

			if stats.keys >= maxKeys then
				stats.truncated = true
				break
			end
		end

		if stats.truncated or stats.pages >= maxPages then
			stats.truncated = true
			stats.status = "TRUNCATED"
			break
		end

		local finished = pages.IsFinished
		if type(finished) == "function" then
			finished = pages:IsFinished()
		end
		if finished == true then
			break
		end

		local advanceOk, advanceErr = pcall(function()
			return pages:AdvanceToNextPageAsync()
		end)
		if not advanceOk then
			stats.status = "PARTIAL"
			stats.error = tostring(advanceErr)
			break
		end
	end

	return stats
end

-- deps: { Stores = { GetStore(name) }, stores = { nomes }?, pageSize?, maxKeys?, maxPages?, Now? }
function Census.run(deps)
	deps = deps or {}
	local storeNames = deps.stores or Census.DEFAULT_STORES
	local report = {
		at = (deps.Now or os.time)(),
		readOnly = true,
		stores = {},
		totals = {
			keys = 0,
			numeric = 0,
			other = 0,
			empty = 0,
			long = 0,
			leadingZero = 0,
			precisionRisk = 0,
			duplicates = 0,
			invalidEntries = 0,
			ok = 0,
			partial = 0,
			failed = 0,
			truncated = 0,
			unavailable = 0,
		},
	}

	for _, name in ipairs(storeNames) do
		local store = nil
		if deps.Stores ~= nil and type(deps.Stores.GetStore) == "function" then
			store = deps.Stores:GetStore(name)
		end
		local stats
		if store == nil then
			stats = emptyStats(name, "UNAVAILABLE", "store indisponivel")
		else
			stats = Census.censusStore(store, {
				name = name,
				pageSize = deps.pageSize,
				maxKeys = deps.maxKeys,
				maxPages = deps.maxPages,
			})
		end
		table.insert(report.stores, stats)

		local totals = report.totals
		totals.keys += stats.keys
		totals.numeric += stats.numeric
		totals.other += stats.other
		totals.empty += stats.empty
		totals.long += stats.long
		totals.leadingZero += stats.leadingZero
		totals.precisionRisk += stats.precisionRisk
		totals.duplicates += stats.duplicates
		totals.invalidEntries += stats.invalidEntries
		if stats.status == "OK" then
			totals.ok += 1
		elseif stats.status == "PARTIAL" then
			totals.partial += 1
		elseif stats.status == "FAILED" then
			totals.failed += 1
		elseif stats.status == "TRUNCATED" then
			totals.truncated += 1
		elseif stats.status == "UNAVAILABLE" then
			totals.unavailable += 1
		end
	end

	return report
end

-- Entrada Roblox: le as stores reais do universo atual. NAO escreve.
function Census.runInRoblox(options)
	if game == nil then
		error("Census.runInRoblox so roda no Roblox Studio/servidor", 2)
	end
	options = options or {}
	local DataStoreService = game:GetService("DataStoreService")
	local Stores = {
		GetStore = function(_self, name)
			return DataStoreService:GetDataStore(name)
		end,
	}
	return Census.run({
		Stores = Stores,
		stores = options.stores,
		pageSize = options.pageSize,
		maxKeys = options.maxKeys,
		maxPages = options.maxPages,
	})
end

function Census.toMarkdown(report)
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end
	add("# Censo das stores legadas (W0)")
	add("")
	add("- Executado em: " .. os.date("%Y-%m-%d %H:%M:%S", report.at))
	add("- Modo: SOMENTE LEITURA (ListKeysAsync). Nenhum valor de jogador foi lido.")
	add("- Chaves de DataStore sao strings; 'so digitos' e a forma numerica de UserId.")
	add(("- Total de chaves vistas: %d"):format(report.totals.keys))
	add("")
	add("| Store | Chaves | Paginas | So digitos | Outras | Vazias | Longas | Zero a esquerda | Risco de precisao | Duplicadas | Status |")
	add("|---|---|---|---|---|---|---|---|---|---|---|")
	for _, stats in ipairs(report.stores) do
		add(("| %s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %s |"):format(
			stats.name,
			stats.keys,
			stats.pages,
			stats.numeric,
			stats.other,
			stats.empty,
			stats.long,
			stats.leadingZero,
			stats.precisionRisk,
			stats.duplicates,
			stats.status
		))
	end
	add("")
	add("Distribuicao por tamanho de chave (todas as stores):")
	add("")
	add("| Faixa | Chaves |")
	add("|---|---|")
	local merged = {}
	for _, stats in ipairs(report.stores) do
		for bucket, count in pairs(stats.buckets) do
			merged[bucket] = (merged[bucket] or 0) + count
		end
	end
	for _, bucket in ipairs({ "1-10", "11-19", "20-36", "37+" }) do
		add(("| %s | %d |"):format(bucket, merged[bucket] or 0))
	end
	add("")
	local errors = {}
	for _, stats in ipairs(report.stores) do
		if stats.error ~= nil then
			table.insert(errors, ("- %s (%s): %s"):format(stats.name, stats.status, tostring(stats.error)))
		end
	end
	if #errors > 0 then
		add("Erros de leitura:")
		add("")
		for _, line in ipairs(errors) do
			add(line)
		end
		add("")
	end
	add("Status: OK = todas as paginas lidas; PARTIAL = falha no meio; FAILED = nao abriu; TRUNCATED = limite atingido; UNAVAILABLE = store inacessivel.")
	add("")
	add("Anomalias a investigar: chaves 'outras' (prefixos/negativas), zero a esquerda, risco de precisao (> 2^53) e duplicadas.")
	return table.concat(lines, "\n")
end

local function jsonString(value)
	local text = tostring(value)
	text = text:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
	return '"' .. text .. '"'
end

function Census.toJSON(report)
	local parts = {}
	table.insert(parts, "{\"at\":" .. tostring(math.floor(report.at)) .. ",\"readOnly\":true")
	local totals = report.totals
	local totalParts = {}
	for _, field in ipairs({ "keys", "numeric", "other", "empty", "long", "leadingZero", "precisionRisk", "duplicates", "invalidEntries", "ok", "partial", "failed", "truncated", "unavailable" }) do
		table.insert(totalParts, jsonString(field) .. ":" .. tostring(totals[field]))
	end
	table.insert(parts, ",\"totals\":{" .. table.concat(totalParts, ",") .. "}")
	table.insert(parts, ",\"stores\":[")
	for index, stats in ipairs(report.stores) do
		if index > 1 then
			table.insert(parts, ",")
		end
		local fields = {}
		for _, field in ipairs({ "name", "status" }) do
			table.insert(fields, jsonString(field) .. ":" .. jsonString(stats[field]))
		end
		for _, field in ipairs({ "keys", "pages", "numeric", "other", "empty", "long", "leadingZero", "precisionRisk", "duplicates", "invalidEntries" }) do
			table.insert(fields, jsonString(field) .. ":" .. tostring(stats[field]))
		end
		table.insert(fields, "\"truncated\":" .. tostring(stats.truncated == true))
		if stats.error ~= nil then
			table.insert(fields, "\"error\":" .. jsonString(stats.error))
		end
		local bucketParts = {}
		for _, bucket in ipairs({ "1-10", "11-19", "20-36", "37+" }) do
			table.insert(bucketParts, jsonString(bucket) .. ":" .. tostring(stats.buckets[bucket] or 0))
		end
		table.insert(fields, "\"buckets\":{" .. table.concat(bucketParts, ",") .. "}")
		table.insert(parts, "{" .. table.concat(fields, ",") .. "}")
	end
	table.insert(parts, "]}")
	return table.concat(parts)
end

return Census
