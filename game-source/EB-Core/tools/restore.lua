-- Restauracao CONTROLADA de um backup das stores legadas (W0 / R3).
--
-- Padrao absoluto: DRY-RUN. So escreve quando o chamador passa Confirm igual ao
-- token exato do backup (Restore.confirmationToken) e DryRun ~= true.
--
-- Seguranca:
--  - Recusa o restore inteiro se alguma chave atual mudou desde o backup
--    ("store mais nova que o backup"). A deteccao usa o hash por chave do
--    backup e, quando a store expoe ListVersionsAsync, o UpdatedTime da
--    versao mais recente. Sem informacao de versao, uma chave alterada conta
--    como "mais nova" (conservador). Force = true sobrescreve - documentado.
--  - Chaves que existem na store mas nao no backup NUNCA sao apagadas; so
--    aparecem como "extra" no relatorio.
--  - Escrita guardada: UpdateAsync que so grava se o valor atual ainda for o
--    mesmo da analise (compare-and-set), evitando atropelar escrita concorrente.
--  - Sem PII no relatorio: contagens e hashes curtos de chave, nunca chave ou
--    valor de jogador.
--  - Falha no meio: para de escrever, marca PARTIAL e nao deixa valor pela
--    metade (cada chave e uma escrita atomica). Re-executar o restore e seguro
--    e converge (idempotente).
--
-- Uso em Lune (staging):
--   local doc = Backup.readFile("backup.json")
--   local result = Restore.run({ Backup = doc, Stores = stores })
--   print(Restore.toMarkdown(result))
--   -- depois de revisar o diff:
--   Restore.run({ Backup = doc, Stores = stores, Confirm = Restore.confirmationToken(doc) })
-- Uso no Roblox Studio (admin, servidores drenados):
--   Restore.runInRoblox(doc, { Confirm = Restore.confirmationToken(doc) })

local Restore = {}

Restore.CONFIRM_PREFIX = "RESTORE"

local function requireModule(relative, robloxPath)
	if script ~= nil then
		return require(robloxPath())
	end
	return require(relative)
end

local Backup = requireModule("./backup", function()
	return script.Parent.backup
end)

function Restore.confirmationToken(backup)
	local id = nil
	if type(backup) == "table" then
		id = backup.id or Backup.documentId(backup)
	end
	return ("%s %s"):format(Restore.CONFIRM_PREFIX, tostring(id))
end

local function validateBackup(backup)
	if type(backup) ~= "table" then
		return false, "backup nao e tabela"
	end
	if backup.format ~= Backup.FORMAT then
		return false, "formato desconhecido: " .. tostring(backup.format)
	end
	if type(backup.schemaVersion) ~= "number" then
		return false, "schemaVersion ausente"
	end
	if backup.schemaVersion > Backup.SCHEMA_VERSION then
		return false, ("schemaVersion %d nao suportada (max %d)"):format(backup.schemaVersion, Backup.SCHEMA_VERSION)
	end
	if type(backup.createdAt) ~= "number" then
		return false, "createdAt ausente (necessario para comparar versoes)"
	end
	if type(backup.stores) ~= "table" then
		return false, "backup sem stores"
	end
	for name, storeBackup in pairs(backup.stores) do
		if type(storeBackup) ~= "table" or type(storeBackup.entries) ~= "table" then
			return false, "store invalida no backup: " .. tostring(name)
		end
		for key, entry in pairs(storeBackup.entries) do
			if type(key) ~= "string" or type(entry) ~= "table" or type(entry.hash) ~= "string" or entry.value == nil then
				return false, "entrada invalida no backup (" .. tostring(name) .. ")"
			end
		end
	end
	return true, nil
end

-- Hash curto de chave para o relatorio (a chave em si nunca e impressa).
local function keyLabel(key)
	return "#" .. Backup.hashText(tostring(key)):sub(1, 8)
end

-- UpdatedTime da versao mais recente, se a store souber responder.
-- Roblox: DataStore:ListVersionsAsync(key) -> DataStoreVersionPages com
-- entries { Version, UpdatedTime } (epoch em segundos).
local function latestUpdatedTime(store, key)
	if type(store.ListVersionsAsync) ~= "function" then
		return nil
	end
	local ok, pages = pcall(store.ListVersionsAsync, store, key)
	if not ok or pages == nil then
		return nil
	end
	local pageOk, page = pcall(function()
		return pages:GetCurrentPage()
	end)
	if not pageOk then
		return nil
	end
	local latest = nil
	for _, info in ipairs(page or {}) do
		local updated = info.UpdatedTime
		if type(updated) == "number" and (latest == nil or updated > latest) then
			latest = updated
		end
	end
	return latest
end

local function newStoreReport(name)
	return {
		name = name,
		status = "OK",
		same = 0,
		create = 0,
		change = 0,
		extra = 0,
		blocked = 0,
		unknownVersion = 0,
		written = 0,
		conflicts = 0,
		failed = 0,
		state = {}, -- [chave] = { kind = "same"|"create"|"change", hash }, interno
		changedKeys = {}, -- hashes curtos, para o relatorio
		extraKeys = {},
		error = nil,
	}
end

-- Fase 1: le a store e classifica cada chave. Nao escreve nada.
local function analyzeStore(store, name, storeBackup, options)
	local report = newStoreReport(name)
	local listing = Backup.listKeys(store, { Retry = options.Retry, pageSize = options.pageSize })
	if listing == nil then
		report.status = "FAILED"
		report.error = "listagem de chaves falhou"
		return report
	end

	local entries = storeBackup.entries or {}
	local inBackup = {}
	local keys = {}
	for key in pairs(entries) do
		inBackup[key] = true
		table.insert(keys, key)
	end
	table.sort(keys)

	for _, key in ipairs(listing.keys) do
		if not inBackup[key] then
			report.extra += 1
			table.insert(report.extraKeys, keyLabel(key))
		end
	end

	for _, key in ipairs(keys) do
		local entry = entries[key]
		local ok, current = Backup.retry(function()
			return store:GetAsync(key)
		end, options.Retry)
		if not ok then
			report.status = "FAILED"
			report.error = "leitura de chave falhou"
			return report
		end

		if current == nil then
			report.create += 1
			report.state[key] = { kind = "create", hash = nil }
		else
			local currentHash = Backup.hash(current)
			if currentHash == entry.hash then
				report.same += 1
				report.state[key] = { kind = "same", hash = currentHash }
			else
				report.change += 1
				table.insert(report.changedKeys, keyLabel(key))
				local updated = latestUpdatedTime(store, key)
				local newer
				if updated == nil then
					-- Nao da para provar que a escrita e anterior ao backup.
					report.unknownVersion += 1
					newer = true
				else
					newer = updated > options.backupAt
				end
				if newer then
					report.blocked += 1
				end
				report.state[key] = { kind = "change", hash = currentHash, blocked = newer }
			end
		end
	end
	return report
end

-- Fase 2: escreve create/change com compare-and-set. Para na primeira falha.
local function writeStore(store, report, storeBackup, options)
	local entries = storeBackup.entries or {}
	local keys = {}
	for key, state in pairs(report.state) do
		if state.kind == "create" or state.kind == "change" then
			table.insert(keys, key)
		end
	end
	table.sort(keys)

	for _, key in ipairs(keys) do
		local state = report.state[key]
		local value = entries[key].value
		local ok, outcome = Backup.retry(function()
			if type(store.UpdateAsync) == "function" then
				local result = store:UpdateAsync(key, function(old)
					local oldHash = nil
					if old ~= nil then
						oldHash = Backup.hash(old)
					end
					if oldHash ~= state.hash then
						return nil -- alguem mudou desde a analise: nao grava
					end
					return Backup.deepCopy(value)
				end)
				if result == nil then
					return "conflict"
				end
				if Backup.hash(result) ~= Backup.hash(value) then
					return "conflict"
				end
				return "written"
			end
			store:SetAsync(key, Backup.deepCopy(value))
			return "written"
		end, options.Retry)

		if not ok then
			report.failed += 1
			report.error = tostring(outcome)
			return false
		end
		if outcome == "written" then
			report.written += 1
		else
			report.conflicts += 1
			report.error = "compare-and-set recusou: o valor mudou entre a analise e a escrita"
			return false
		end
	end
	return true
end

-- deps: { Backup = documento, Stores = { GetStore(name) },
--         Confirm = token?, Force = boolean?, DryRun = boolean?,
--         Retry = {...}?, pageSize?, Now = function? }
function Restore.run(deps)
	deps = deps or {}
	local now = deps.Now or os.time
	local backup = deps.Backup
	local result = {
		at = now(),
		status = "INVALID_BACKUP",
		dryRun = true,
		force = deps.Force == true,
		confirmed = false,
		stopped = false,
		stores = {},
		storeOrder = {},
		totals = {
			stores = 0,
			same = 0,
			create = 0,
			change = 0,
			extra = 0,
			blocked = 0,
			written = 0,
			conflicts = 0,
			failed = 0,
		},
		warnings = {},
	}

	local valid, reason = validateBackup(backup)
	if not valid then
		result.reason = reason
		return result
	end

	result.backupId = backup.id or Backup.documentId(backup)
	result.createdAt = backup.createdAt
	result.confirmation = Restore.confirmationToken(backup)
	result.confirmed = deps.Confirm == result.confirmation
	result.dryRun = deps.DryRun == true or not result.confirmed
	if not result.confirmed then
		table.insert(result.warnings, "sem confirmacao: nada sera escrito")
		table.insert(result.warnings, "para escrever: Confirm = " .. result.confirmation)
	end

	local names = {}
	for name in pairs(backup.stores) do
		table.insert(names, name)
	end
	table.sort(names)

	local analysisFailed = false
	for _, name in ipairs(names) do
		local storeBackup = backup.stores[name]
		local store = nil
		if deps.Stores ~= nil and type(deps.Stores.GetStore) == "function" then
			store = deps.Stores:GetStore(name)
		end

		local report
		if store == nil or type(storeBackup) ~= "table" then
			report = newStoreReport(name)
			report.status = "FAILED"
			report.error = "store indisponivel"
			analysisFailed = true
		else
			report = analyzeStore(store, name, storeBackup, {
				Retry = deps.Retry,
				pageSize = deps.pageSize,
				backupAt = backup.createdAt,
			})
			if report.status == "FAILED" then
				analysisFailed = true
			end
		end
		result.stores[name] = report
		table.insert(result.storeOrder, name)

		local totals = result.totals
		totals.stores += 1
		totals.same += report.same
		totals.create += report.create
		totals.change += report.change
		totals.extra += report.extra
		totals.blocked += report.blocked
	end

	if analysisFailed then
		result.status = "FAILED"
		return result
	end

	if result.totals.blocked > 0 and not result.force then
		result.status = "REFUSED_NEWER"
		table.insert(result.warnings, ("%d chave(s) mudaram depois do backup; revise o diff e use Force = true se for intencional"):format(result.totals.blocked))
		return result
	end

	if result.dryRun then
		result.status = "DRY_RUN"
		return result
	end

	-- Escrita: so aqui, com confirmacao explicita.
	for index, name in ipairs(names) do
		local report = result.stores[name]
		local store = deps.Stores:GetStore(name)
		local ok = writeStore(store, report, backup.stores[name], { Retry = deps.Retry })
		if not ok then
			report.status = "PARTIAL"
			result.stopped = true
			for remaining = index + 1, #names do
				result.stores[names[remaining]].status = "SKIPPED"
			end
			break
		end
	end

	local totals = result.totals
	totals.written, totals.conflicts, totals.failed = 0, 0, 0
	for _, report in pairs(result.stores) do
		totals.written += report.written
		totals.conflicts += report.conflicts
		totals.failed += report.failed
	end
	if totals.failed > 0 or totals.conflicts > 0 then
		result.status = "PARTIAL"
	else
		result.status = "RESTORED"
	end
	return result
end

-- Entrada Roblox: restauracao de admin a partir de um documento ja carregado
-- (JSON lido com HttpService:JSONDecode). Nao ha leitura de arquivo no Roblox.
function Restore.runInRoblox(backup, options)
	if game == nil then
		error("Restore.runInRoblox so roda no Roblox Studio/servidor", 2)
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
	return Restore.run({
		Backup = backup,
		Stores = {
			GetStore = function(_self, name)
				return DataStoreService:GetDataStore(name)
			end,
		},
		Confirm = options.Confirm,
		Force = options.Force,
		DryRun = options.DryRun,
		Retry = retry,
		pageSize = options.pageSize,
	})
end

-- Relatorio seguro (sem chave/valor de jogador) ------------------------------

function Restore.toMarkdown(result)
	local lines = {}
	local function add(text)
		table.insert(lines, text)
	end
	add("# Restauracao de backup legado")
	add("")
	add("- Backup: " .. tostring(result.backupId))
	add(("- Criado em: %s"):format(
		result.createdAt and os.date("%Y-%m-%d %H:%M:%S", result.createdAt) or "-"
	))
	add("- Status: " .. tostring(result.status))
	local mode
	if result.dryRun then
		mode = "DRY-RUN (nenhuma escrita)"
	elseif result.status == "REFUSED_NEWER" then
		mode = "RECUSADO (store mais nova que o backup)"
	else
		mode = "RESTAURACAO"
	end
	add("- Modo: " .. mode)
	add("- Force: " .. (result.force and "sim" or "nao"))
	add("- Confirmacao exigida: " .. tostring(result.confirmation))
	if result.reason ~= nil then
		add("- Motivo: " .. tostring(result.reason))
	end
	if result.stopped then
		add("- ATENCAO: a escrita parou no meio; re-executar o restore e seguro (idempotente).")
	end
	add("")
	add("| Store | Mesmo | Criar | Alterar | Extra | Bloqueado | Escritas | Conflitos | Falhas | Status |")
	add("|---|---|---|---|---|---|---|---|---|---|")
	for _, name in ipairs(result.storeOrder or {}) do
		local report = result.stores[name]
		add(("| %s | %d | %d | %d | %d | %d | %d | %d | %d | %s |"):format(
			name,
			report.same,
			report.create,
			report.change,
			report.extra,
			report.blocked,
			report.written,
			report.conflicts,
			report.failed,
			report.status
		))
	end
	local totals = result.totals or {}
	add(("| **Total** | %d | %d | %d | %d | %d | %d | %d | %d | |"):format(
		totals.same or 0,
		totals.create or 0,
		totals.change or 0,
		totals.extra or 0,
		totals.blocked or 0,
		totals.written or 0,
		totals.conflicts or 0,
		totals.failed or 0
	))
	add("")
	add("Legenda: Mesmo = hash igual ao backup; Criar = ausente agora; Alterar = existe com outro valor;")
	add("Extra = existe agora e nao no backup (NUNCA e apagado); Bloqueado = alterada depois do backup.")
	add("Status: OK = analisada; PARTIAL = a escrita parou nela; SKIPPED = nao alcancada apos a parada.")
	add("- Chaves de jogador nao sao impressas; apenas hashes curtos quando necessario.")
	local warnings = result.warnings or {}
	if #warnings > 0 then
		add("")
		add("## Avisos")
		add("")
		for _, warning in ipairs(warnings) do
			add("- " .. warning)
		end
	end
	return table.concat(lines, "\n")
end

return Restore
