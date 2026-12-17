-- Leitura SOMENTE-LEITURA das 4 stores legadas por jogador (W0/W1).
--
-- Fontes (plano de migracao §2):
--   PlayerData      -> wallet     (chave numerica E string; numerica autoritativa)
--   CodigosUsados_v1-> codes
--   AutoEquip_v2    -> autoEquip
--   PrisaoEB_v1     -> prison
--
-- Nao imprime nada e nao escreve nada: devolve uma estrutura com o resultado
-- de cada fonte para o dry-run decidir. Ausencia de chave (GetAsync -> nil) e
-- sucesso com valor ausente; erro de leitura e falha e bloqueia o import.
--
-- Modulo puro: depende apenas de um objeto Stores { GetStore(name) }.

local LegacyReader = {}

LegacyReader.STORE_NAMES = {
	playerData = "PlayerData",
	codes = "CodigosUsados_v1",
	autoEquip = "AutoEquip_v2",
	prison = "PrisaoEB_v1",
}

LegacyReader.ORDER = { "playerData", "codes", "autoEquip", "prison" }

-- Campos de PlayerData copiados para o bundle. Whitelist: nada de PII ou de
-- estado de sessao (__sessionLock nunca entra).
LegacyReader.PLAYER_DATA_FIELDS = { "Dinheiro", "amount", "version" }

local function readKey(store, key)
	local ok, value = pcall(function()
		return store:GetAsync(key)
	end)
	if not ok then
		return { ok = false, status = "failed", error = tostring(value) }
	end
	if value == nil then
		return { ok = true, status = "absent" }
	end
	return { ok = true, status = "ok", value = value }
end

local function sameValue(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		if not sameValue(value, b[key]) then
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

LegacyReader.sameValue = sameValue

-- PlayerData e o unico store com dupla forma de chave. A leitura numerica pode
-- simplesmente nao ser suportada pelo motor (nao e falha do import); se as duas
-- formas devolverem valores diferentes, a numerica vence (e a que a Economia usa).
local function readPlayerData(store, userId, warnings)
	local stringRead = readKey(store, tostring(userId))
	local numericRead = readKey(store, userId)
	if not stringRead.ok and not numericRead.ok then
		return {
			ok = false,
			status = "failed",
			error = stringRead.error or numericRead.error,
			numericReadSupported = false,
		}
	end

	local stringValue = nil
	if stringRead.ok then
		stringValue = stringRead.value
	end
	local numericValue = nil
	if numericRead.ok then
		numericValue = numericRead.value
	end

	local source = {
		ok = true,
		status = "absent",
		value = nil,
		form = nil,
		conflict = false,
		numericReadSupported = numericRead.ok,
	}
	if numericValue ~= nil and stringValue ~= nil and not sameValue(numericValue, stringValue) then
		source.conflict = true
		source.value = numericValue
		source.form = "number"
		table.insert(warnings, "PlayerData: chave numerica e string divergem; a numerica e autoritativa e a string foi ignorada")
	elseif numericValue ~= nil then
		source.value = numericValue
		source.form = "number"
	elseif stringValue ~= nil then
		source.value = stringValue
		source.form = "string"
	end
	if source.value ~= nil then
		source.status = "ok"
	end
	return source
end

-- deps: { Stores = { GetStore(name) }, UserId = number, Now = function? }
-- Retorna:
-- {
--   ok = boolean, userId, at,
--   sources = { playerData = {...}, codes = {...}, autoEquip = {...}, prison = {...} },
--   warnings = { string },
-- }
function LegacyReader.readForUser(deps)
	deps = deps or {}
	local userId = deps.UserId
	local stores = deps.Stores
	local now = deps.Now or os.time
	local result = {
		ok = true,
		userId = userId,
		at = now(),
		sources = {},
		warnings = {},
	}

	local function getStore(name)
		if stores == nil or type(stores.GetStore) ~= "function" then
			return nil
		end
		return stores:GetStore(name)
	end

	local playerStore = getStore(LegacyReader.STORE_NAMES.playerData)
	if playerStore == nil then
		result.sources.playerData = { ok = false, status = "unavailable", numericReadSupported = false }
		result.ok = false
	else
		result.sources.playerData = readPlayerData(playerStore, userId, result.warnings)
		if not result.sources.playerData.ok then
			result.ok = false
		end
	end

	for _, name in ipairs({ "codes", "autoEquip", "prison" }) do
		local store = getStore(LegacyReader.STORE_NAMES[name])
		if store == nil then
			result.sources[name] = { ok = false, status = "unavailable" }
			result.ok = false
		else
			local read = readKey(store, tostring(userId))
			result.sources[name] = read
			if not read.ok then
				result.ok = false
			end
		end
	end

	return result
end

-- Monta o bundle composto ({ __legacy = {...} }) SOMENTE se todas as leituras
-- tiveram sucesso. Retorna (bundle, nil) ou (nil, codigo, detalhe).
function LegacyReader.buildBundle(read, options)
	options = options or {}
	if read == nil or read.ok ~= true then
		return nil, "IMPORT_READ_FAILED", {
			reason = "uma ou mais fontes legadas falharam",
			sources = if read ~= nil then read.sources else nil,
			warnings = if read ~= nil then read.warnings else nil,
		}
	end

	local playerDataRead = read.sources.playerData
	local playerData = nil
	if playerDataRead ~= nil and playerDataRead.value ~= nil then
		if type(playerDataRead.value) ~= "table" then
			return nil, "IMPORT_READ_FAILED", {
				reason = "PlayerData nao e tabela (" .. type(playerDataRead.value) .. ")",
				sources = read.sources,
				warnings = read.warnings,
			}
		end
		playerData = {}
		for _, field in ipairs(LegacyReader.PLAYER_DATA_FIELDS) do
			if playerDataRead.value[field] ~= nil then
				playerData[field] = playerDataRead.value[field]
			end
		end
	end

	local function valueOf(name)
		local source = read.sources[name]
		if source ~= nil and source.ok and source.status == "ok" then
			return source.value
		end
		return nil
	end

	return {
		__legacy = {
			source = "migration-v1",
			at = options.Now or read.at,
			playerData = playerData,
			codes = valueOf("codes"),
			autoEquip = valueOf("autoEquip"),
			prison = valueOf("prison"),
		},
	}, nil, nil
end

return LegacyReader
