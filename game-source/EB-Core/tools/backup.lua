-- Backup das stores legadas (fase W0) - snapshot versionado, NUNCA imprime PII.
--
-- Le cada store com ListKeysAsync (paginado, com retry) + GetAsync por chave e
-- devolve um documento JSON-serializavel:
--
--   {
--     format = "EB-LegacyBackup",
--     schemaVersion = 1,
--     hashAlgorithm = "fnv1a32",
--     id = "<createdAt>-<digest>",
--     createdAt = <epoch>, finishedAt = <epoch>,
--     summary = { stores, keys, saved, absent },
--     stores = {
--       PlayerData = {
--         name, pages, keys, saved, absent, duplicates, hash,
--         entries = { [chave] = { hash, value } },
--       },
--       ...
--     },
--   }
--
-- Regras:
--  - ALL-OR-NOTHING: se qualquer leitura falhar depois dos retries, o backup
--    inteiro falha (nil, erro). Nunca existe documento parcial.
--  - SOMENTE LEITURA: nunca chama SetAsync/UpdateAsync/RemoveAsync.
--  - Nada de PII na saida humana: Backup.summary() so mostra contagens, hashes
--    e metadados. Chaves e valores existem apenas DENTRO do documento (o
--    arquivo de backup, que precisa ser guardado com acesso restrito).
--  - Hash por chave: FNV-1a 32 bits sobre uma serializacao canonica do valor.
--    Serve para detectar corrupcao e para o restore saber se o store mudou
--    desde o backup; NAO e hash criptografico.
--
-- Uso em Lune (staging):
--   local Backup = require("./backup")
--   local doc, err = Backup.run({ Stores = stores, Now = os.time })
--   Backup.writeFile("backup.json", doc)
-- Uso no Roblox Studio (W0, leitura real):
--   local doc = Backup.runInRoblox({ pageSize = 100 })
--   print(Backup.summary(doc))

local Backup = {}

Backup.FORMAT = "EB-LegacyBackup"
Backup.SCHEMA_VERSION = 1
Backup.HASH_ALGORITHM = "fnv1a32"
Backup.DEFAULT_STORES = { "PlayerData", "CodigosUsados_v1", "AutoEquip_v2", "PrisaoEB_v1" }
Backup.MAX_PAGES_DEFAULT = 500
Backup.RETRY_ATTEMPTS_DEFAULT = 3
Backup.RETRY_DELAY_DEFAULT = 1

-- Hash -----------------------------------------------------------------------

local MOD32 = 4294967296

-- xor de 32 bits sem depender de bit32 (portavel entre Roblox e Lune)
local function xor32(a, b)
	local result = 0
	local bit = 1
	while a > 0 or b > 0 do
		local aBit = a % 2
		local bBit = b % 2
		if aBit ~= bBit then
			result += bit
		end
		a = (a - aBit) / 2
		b = (b - bBit) / 2
		bit *= 2
	end
	return result
end

-- multiplicacao 32 bits sem estourar a precisao de double (Luau nao tem inteiro)
local function mul32(a, b)
	local low = a % 65536
	local high = (a - low) / 65536
	local highPart = (high * b) % 65536
	return (highPart * 65536 + low * b) % MOD32
end

local function hex32(value)
	return ("%04x%04x"):format(math.floor(value / 65536) % 65536, value % 65536)
end

function Backup.hashText(text)
	local hash = 2166136261
	for index = 1, #text do
		hash = xor32(hash, string.byte(text, index))
		hash = mul32(hash, 16777619)
	end
	return hex32(hash)
end

-- Serializacao canonica: ordem de chaves deterministica, ciclos tratados.
-- Usada so para hashing; nunca e impressa.
local function canonical(value, seen)
	local kind = type(value)
	if kind == "table" then
		if seen[value] then
			return "[cycle]"
		end
		seen[value] = true
		local keys = {}
		for key in pairs(value) do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta ~= tb then
				return ta < tb
			end
			return tostring(a) < tostring(b)
		end)
		local parts = {}
		for _, key in ipairs(keys) do
			local keyText
			if type(key) == "string" or type(key) == "number" or type(key) == "boolean" then
				keyText = canonical(key, seen)
			else
				keyText = "[" .. type(key) .. "]"
			end
			table.insert(parts, keyText .. "=" .. canonical(value[key], seen))
		end
		seen[value] = nil
		return "{" .. table.concat(parts, ",") .. "}"
	elseif kind == "string" then
		return string.format("%q", value)
	elseif kind == "number" then
		if value ~= value then
			return "nan"
		end
		if value == math.huge then
			return "inf"
		end
		if value == -math.huge then
			return "-inf"
		end
		return ("%.17g"):format(value)
	elseif kind == "nil" then
		return "nil"
	end
	return tostring(value)
end

function Backup.canonical(value)
	return canonical(value, {})
end

function Backup.hash(value)
	return Backup.hashText(canonical(value, {}))
end

function Backup.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = Backup.deepCopy(child)
	end
	return copy
end

-- Retry ----------------------------------------------------------------------

local function noWait(_seconds) end

-- Executa fn com retry. Retorna (true, resultado, tentativas) ou
-- (false, ultimoErro, tentativas).
function Backup.retry(fn, options)
	options = options or {}
	local attempts = options.attempts or Backup.RETRY_ATTEMPTS_DEFAULT
	if attempts < 1 then
		attempts = 1
	end
	local wait = options.Wait or noWait
	local delay = options.delay or Backup.RETRY_DELAY_DEFAULT
	local lastError
	for attempt = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result, attempt
		end
		lastError = result
		if attempt < attempts then
			pcall(wait, delay * attempt)
		end
	end
	return false, lastError, attempts
end

-- Listagem -------------------------------------------------------------------

-- Percorre ListKeysAsync inteiro com retry em cada pagina.
-- Retorna (listing, nil) com { keys, pages, duplicates, invalid } ou
-- (nil, erro) com { code = "LIST_FAILED"|"LIST_LIMIT", pages, partialKeys }.
function Backup.listKeys(store, options)
	options = options or {}
	local retryOptions = options.Retry
	local maxPages = options.maxPages or Backup.MAX_PAGES_DEFAULT

	local ok, pages = Backup.retry(function()
		return store:ListKeysAsync(nil, options.pageSize)
	end, retryOptions)
	if not ok then
		return nil, { code = "LIST_FAILED", error = tostring(pages), pages = 0, partialKeys = 0 }
	end

	local keys = {}
	local seen = {}
	local duplicates = 0
	local invalid = 0
	local pageCount = 0

	while true do
		local pageOk, page = pcall(function()
			return pages:GetCurrentPage()
		end)
		if not pageOk then
			return nil, { code = "LIST_FAILED", error = tostring(page), pages = pageCount, partialKeys = #keys }
		end
		pageCount += 1

		for _, entry in ipairs(page or {}) do
			local key = entry
			if type(entry) == "table" then
				key = entry.Key
			end
			if type(key) == "string" then
				if seen[key] then
					duplicates += 1
				else
					seen[key] = true
					table.insert(keys, key)
				end
			else
				invalid += 1
			end
		end

		local finished = pages.IsFinished
		if type(finished) == "function" then
			finished = pages:IsFinished()
		end
		if finished == true then
			break
		end
		if pageCount >= maxPages then
			return nil, { code = "LIST_LIMIT", pages = pageCount, partialKeys = #keys }
		end

		local advanceOk, advanceErr = Backup.retry(function()
			return pages:AdvanceToNextPageAsync()
		end, retryOptions)
		if not advanceOk then
			return nil, { code = "LIST_FAILED", error = tostring(advanceErr), pages = pageCount, partialKeys = #keys }
		end
	end

	return { keys = keys, pages = pageCount, duplicates = duplicates, invalid = invalid }, nil
end

-- Snapshot de uma store ------------------------------------------------------

function Backup.backupStore(store, name, options)
	options = options or {}
	local listing, listError = Backup.listKeys(store, options)
	if listing == nil then
		return nil, {
			store = name,
			code = listError.code,
			error = listError.error,
			pages = listError.pages,
			saved = 0,
		}
	end

	local entries = {}
	local absent = 0
	local saved = 0
	for _, key in ipairs(listing.keys) do
		local ok, value = Backup.retry(function()
			return store:GetAsync(key)
		end, options.Retry)
		if not ok then
			return nil, {
				store = name,
				code = "READ_FAILED",
				error = tostring(value),
				pages = listing.pages,
				saved = saved,
			}
		end
		if value == nil then
			-- chave listada mas removida durante a leitura: nao entra no snapshot
			absent += 1
		else
			entries[key] = { hash = Backup.hash(value), value = value }
			saved += 1
		end
	end

	local parts = {}
	for key, entry in pairs(entries) do
		table.insert(parts, #key .. ":" .. key .. ":" .. entry.hash)
	end
	table.sort(parts)

	return {
		name = name,
		pages = listing.pages,
		keys = #listing.keys,
		saved = saved,
		absent = absent,
		duplicates = listing.duplicates,
		invalid = listing.invalid,
		hash = Backup.hashText(table.concat(parts, "\n")),
		entries = entries,
	}, nil
end

-- Documento -----------------------------------------------------------------

function Backup.documentId(document)
	local parts = {}
	for name, store in pairs(document.stores or {}) do
		table.insert(parts, tostring(name) .. ":" .. tostring(store.hash))
	end
	table.sort(parts)
	return ("%d-%s"):format(document.createdAt or 0, Backup.hashText(table.concat(parts, "|")))
end

-- deps: { Stores = { GetStore(name) }, stores = {nomes}?, pageSize?, maxPages?,
--         Retry = { attempts, Wait, delay }?, Now = function? }
-- Retorna (documento, nil) ou (nil, erro) - nunca um documento parcial.
function Backup.run(deps)
	deps = deps or {}
	local now = deps.Now or os.time
	local document = {
		format = Backup.FORMAT,
		schemaVersion = Backup.SCHEMA_VERSION,
		hashAlgorithm = Backup.HASH_ALGORITHM,
		createdAt = now(),
		stores = {},
	}
	local totals = { stores = 0, keys = 0, saved = 0, absent = 0 }
	local errors = {}

	for _, name in ipairs(deps.stores or Backup.DEFAULT_STORES) do
		local store = nil
		if deps.Stores ~= nil and type(deps.Stores.GetStore) == "function" then
			store = deps.Stores:GetStore(name)
		end
		if store == nil then
			table.insert(errors, { store = name, code = "UNAVAILABLE" })
		else
			local storeDoc, storeError = Backup.backupStore(store, name, {
				pageSize = deps.pageSize,
				maxPages = deps.maxPages,
				Retry = deps.Retry,
			})
			if storeDoc == nil then
				table.insert(errors, storeError)
			else
				document.stores[name] = storeDoc
				totals.stores += 1
				totals.keys += storeDoc.keys
				totals.saved += storeDoc.saved
				totals.absent += storeDoc.absent
			end
		end
	end

	document.finishedAt = now()
	document.summary = totals
	if #errors > 0 then
		return nil, { code = "BACKUP_INCOMPLETE", errors = errors }
	end
	document.id = Backup.documentId(document)
	return document, nil
end

-- JSON -----------------------------------------------------------------------

-- Codec opcional: serde no Lune; no Roblox, passe options.encode/decode
-- (ex.: HttpService:JSONEncode/JSONDecode).
local serde = nil
do
	local ok, module = pcall(require, "@lune/serde")
	if ok then
		serde = module
	end
end

function Backup.toJSON(document, options)
	options = options or {}
	if options.encode then
		return options.encode(document)
	end
	if serde ~= nil then
		return serde.encode("json", document)
	end
	error("JSON indisponivel: rode no Lune ou passe options.encode", 2)
end

function Backup.fromJSON(text, options)
	options = options or {}
	if options.decode then
		return options.decode(text)
	end
	if serde ~= nil then
		return serde.decode("json", text)
	end
	error("JSON indisponivel: rode no Lune ou passe options.decode", 2)
end

local fs = nil
do
	local ok, module = pcall(require, "@lune/fs")
	if ok then
		fs = module
	end
end

function Backup.writeFile(path, document, options)
	if fs == nil then
		error("Backup.writeFile so roda no Lune (sem @lune/fs)", 2)
	end
	fs.writeFile(path, Backup.toJSON(document, options))
	return path
end

function Backup.readFile(path, options)
	if fs == nil then
		error("Backup.readFile so roda no Lune (sem @lune/fs)", 2)
	end
	return Backup.fromJSON(fs.readFile(path), options)
end

-- Relatorio seguro -----------------------------------------------------------

function Backup.summary(document)
	if type(document) ~= "table" then
		return "backup invalido"
	end
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end
	add("# Backup das stores legadas")
	add("")
	add("- Id: " .. tostring(document.id))
	add(("- Criado em: %s (%d)"):format(
		os.date("%Y-%m-%d %H:%M:%S", document.createdAt or 0),
		document.createdAt or 0
	))
	add(("- Schema: %s v%s"):format(tostring(document.format), tostring(document.schemaVersion)))
	add("- Hash por chave/store: " .. tostring(document.hashAlgorithm))
	local summary = document.summary or {}
	add(("- Stores: %d | chaves listadas: %d | valores salvos: %d | ausentes: %d"):format(
		summary.stores or 0,
		summary.keys or 0,
		summary.saved or 0,
		summary.absent or 0
	))
	add("- Privacidade: este resumo nao contem chaves nem valores de jogador.")
	add("")
	add("| Store | Paginas | Chaves | Salvas | Ausentes | Hash |")
	add("|---|---|---|---|---|---|")
	local names = {}
	for name in pairs(document.stores or {}) do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in ipairs(names) do
		local store = document.stores[name]
		add(("| %s | %d | %d | %d | %d | %s |"):format(
			name,
			store.pages or 0,
			store.keys or 0,
			store.saved or 0,
			store.absent or 0,
			tostring(store.hash)
		))
	end
	add("")
	add("O arquivo de backup contem dados de jogador: guarde com acesso restrito e nunca o anexe a relatorios.")
	return table.concat(lines, "\n")
end

-- Entrada Roblox -------------------------------------------------------------

-- Le as stores legadas reais do universo atual. NAO escreve.
function Backup.runInRoblox(options)
	if game == nil then
		error("Backup.runInRoblox so roda no Roblox Studio/servidor", 2)
	end
	options = options or {}
	local DataStoreService = game:GetService("DataStoreService")
	local retry = options.Retry
	if retry == nil then
		retry = {
			Wait = function(seconds)
				task.wait(seconds)
			end,
		}
	end
	return Backup.run({
		Stores = {
			GetStore = function(_self, name)
				return DataStoreService:GetDataStore(name)
			end,
		},
		stores = options.stores,
		pageSize = options.pageSize,
		maxPages = options.maxPages,
		Retry = retry,
	})
end

return Backup
