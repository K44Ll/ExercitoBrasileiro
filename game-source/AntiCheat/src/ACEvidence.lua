--!strict
-- ACEvidence: evidencia estruturada e imutavel (fonte unica para logs e bundles).
-- Modulo puro: nao usa servicos do Roblox e pode rodar em Lune.
-- Instancias do Roblox nunca entram aqui: o chamador deve passar strings
-- (ex.: "ServerScriptService.ACS_Server"), conforme o contrato da arquitetura.

export type Evidence = {
	schemaVersion: number,
	timestamp: number,
	userId: number,
	category: string,
	source: string,
	ruleId: string,
	severity: string,
	confidence: number,
	data: { [any]: any },
	redacted: boolean,
	hash: string,
	ruleVersion: string,
}

export type EvidenceSpec = {
	timestamp: number?,
	userId: number,
	category: string,
	source: string,
	ruleId: string,
	severity: string,
	confidence: number?,
	data: { [any]: any }?,
	ruleVersion: string?,
}

export type Limits = { [string]: number }

local MAX_BYTES = 2048
local SCHEMA_VERSION = 1

local CATEGORIES: { [string]: boolean } = {
	Movement = true,
	Combat = true,
	Remote = true,
	World = true,
	Economy = true,
	DataStore = true,
	Admin = true,
	ClientAdvisory = true,
}

local SEVERITIES: { [string]: boolean } = {
	info = true,
	low = true,
	medium = true,
	high = true,
	critical = true,
}

local DEFAULT_LIMITS: Limits = {
	maxBytes = MAX_BYTES,
	maxDepth = 4,
	maxKeys = 32,
	maxArray = 32,
	maxString = 256,
	maxKeyLength = 64,
}

-- Chaves cujo VALOR e redigido. Comparacao por trecho, em minusculas.
local SENSITIVE_PARTS = {
	"secret",
	"password",
	"webhook",
	"apikey",
	"api_key",
	"authorization",
	"cookie",
	"credential",
}

local ACEvidence: any = {
	MAX_BYTES = MAX_BYTES,
	SCHEMA_VERSION = SCHEMA_VERSION,
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function deepFreeze(value: any): any
	if type(value) ~= "table" then
		return value
	end
	for _, child in pairs(value) do
		deepFreeze(child)
	end
	return table.freeze(value)
end

-- Comparacao deterministica de chaves (numero antes de string).
local function keyLess(a: any, b: any): boolean
	local typeA, typeB = type(a), type(b)
	if typeA == "number" and typeB == "number" then
		return a < b
	end
	if typeA == "number" then
		return true
	end
	if typeB == "number" then
		return false
	end
	return tostring(a) < tostring(b)
end

-- Array = chaves 1..n consecutivas (tabela vazia conta como mapa).
local function isArrayTable(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	local max = 0
	for key in pairs(value) do
		if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
			return false
		end
		count += 1
		if key > max then
			max = key
		end
	end
	return count > 0 and count == max
end

local function scrubString(value: string): string
	local cleaned = string.gsub(value, "[%z\1-\31\127]", "?")
	if utf8.len(cleaned) == nil then
		return "<utf8-invalido>"
	end
	return cleaned
end

local function isSensitiveKey(key: any): boolean
	if type(key) ~= "string" then
		return false
	end
	local lower = string.lower(key)
	if lower == "token" or lower == "session" then
		return true
	end
	for _, part in SENSITIVE_PARTS do
		if string.find(lower, part, 1, true) then
			return true
		end
	end
	return false
end

local function resolveLimits(overrides: Limits?): Limits
	local limits: Limits = table.clone(DEFAULT_LIMITS)
	if overrides then
		for key, value in pairs(overrides) do
			if type(value) == "number" and value > 0 then
				limits[key] = value
			end
		end
	end
	-- Teto duro: nenhum chamador aumenta o limite de 2 KB nem a profundidade.
	limits.maxBytes = math.min(MAX_BYTES, limits.maxBytes)
	limits.maxDepth = math.min(32, limits.maxDepth)
	return limits
end

local function sanitizeKey(key: any, limits: Limits): any
	if type(key) == "number" then
		if not isFinite(key) then
			return "<numero-invalido>"
		end
		return key
	end
	if type(key) == "string" then
		local text = scrubString(key)
		if #text > limits.maxKeyLength then
			text = string.sub(text, 1, limits.maxKeyLength)
		end
		if text == "" then
			text = "?"
		end
		return text
	end
	return "<" .. type(key) .. ">"
end

local function sanitizeValue(value: any, depth: number, limits: Limits, stats: { redacted: boolean }): any
	local valueType = type(value)
	if valueType == "nil" then
		return nil
	elseif valueType == "boolean" then
		return value
	elseif valueType == "number" then
		if not isFinite(value) then
			return "<numero-invalido>"
		end
		return value
	elseif valueType == "string" then
		local text = scrubString(value)
		if #text > limits.maxString then
			text = string.sub(text, 1, limits.maxString) .. "..."
		end
		return text
	elseif valueType == "table" then
		if depth >= limits.maxDepth then
			return "<profundidade>"
		end
		local keys = {}
		for key in pairs(value) do
			table.insert(keys, key)
		end
		table.sort(keys, keyLess)
		local limit = if isArrayTable(value) then limits.maxArray else limits.maxKeys
		local out = {}
		local seen = 0
		for _, key in keys do
			seen += 1
			if seen > limit then
				out["<truncado>"] = true
				break
			end
			local safeKey = sanitizeKey(key, limits)
			if out[safeKey] ~= nil then
				safeKey = tostring(safeKey) .. "#" .. tostring(seen)
			end
			if isSensitiveKey(key) then
				out[safeKey] = "<redigido>"
				stats.redacted = true
			else
				local safeValue = sanitizeValue(value[key], depth + 1, limits, stats)
				if safeValue ~= nil then
					out[safeKey] = safeValue
				end
			end
		end
		return out
	end
	return "<" .. valueType .. ">"
end

-- Serializacao canonica: chaves ordenadas, arrays preservados.
local function encode(value: any, depth: number, seen: { [any]: boolean }): string
	local valueType = type(value)
	if valueType == "nil" then
		return "nil"
	elseif valueType == "boolean" then
		return if value then "true" else "false"
	elseif valueType == "number" then
		if not isFinite(value) then
			return "<numero-invalido>"
		end
		return tostring(value)
	elseif valueType == "string" then
		return string.format("%q", value)
	elseif valueType == "table" then
		if seen[value] or depth > 32 then
			return "<ciclo>"
		end
		seen[value] = true
		local parts = {}
		if isArrayTable(value) then
			for index = 1, #value do
				parts[index] = encode(value[index], depth + 1, seen)
			end
			seen[value] = nil
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local keys = {}
		for key in pairs(value) do
			table.insert(keys, key)
		end
		table.sort(keys, keyLess)
		for _, key in keys do
			table.insert(parts, tostring(key) .. "=" .. encode(value[key], depth + 1, seen))
		end
		seen[value] = nil
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "<" .. valueType .. ">"
end

ACEvidence.CATEGORIES = deepFreeze(CATEGORIES)
ACEvidence.SEVERITIES = deepFreeze(SEVERITIES)
ACEvidence.DEFAULT_LIMITS = deepFreeze(DEFAULT_LIMITS)

-- Serializa qualquer valor de forma deterministica (usado por tamanho e hash).
function ACEvidence.Serialize(value: any): string
	return encode(value, 0, {})
end

function ACEvidence.SizeOf(value: any): number
	return #ACEvidence.Serialize(value)
end

-- Impressao de integridade (DJB2 32 bits). NAO e hash criptografico.
function ACEvidence.Hash(value: any): string
	local text = ACEvidence.Serialize(value)
	local hash = 5381
	for index = 1, #text do
		hash = (hash * 33 + string.byte(text, index)) % 4294967296
	end
	return string.format("%08x", hash)
end

-- Sanitiza e garante o limite de bytes. Retorna (dados, redigido).
function ACEvidence.Sanitize(value: any, limits: Limits?): (any, boolean)
	local resolved = resolveLimits(limits)
	local stats = { redacted = false }
	local sanitized = sanitizeValue(value, 0, resolved, stats)
	local encoded = ACEvidence.Serialize(sanitized)
	local originalSize = #encoded
	local guard = 0
	-- Reduz os limites pela metade ate caber (deterministico).
	while #encoded > resolved.maxBytes and guard < 8 do
		guard += 1
		resolved.maxString = math.max(8, math.floor(resolved.maxString / 2))
		resolved.maxKeys = math.max(4, math.floor(resolved.maxKeys / 2))
		resolved.maxArray = math.max(4, math.floor(resolved.maxArray / 2))
		stats.redacted = false
		sanitized = sanitizeValue(value, 0, resolved, stats)
		encoded = ACEvidence.Serialize(sanitized)
	end
	if #encoded > resolved.maxBytes then
		sanitized = { ["<truncado>"] = true, bytesOriginais = originalSize }
		stats.redacted = true
	end
	return sanitized, stats.redacted
end

local function hashPayload(event: Evidence): string
	return ACEvidence.Hash({
		schemaVersion = event.schemaVersion,
		timestamp = event.timestamp,
		userId = event.userId,
		category = event.category,
		source = event.source,
		ruleId = event.ruleId,
		severity = event.severity,
		confidence = event.confidence,
		data = event.data,
		ruleVersion = event.ruleVersion,
	})
end

local function fail(field: string): never
	error("[ACEvidence] campo invalido: " .. field, 3)
end

-- Cria a evidencia imutavel. Lanca erro de programador em campo invalido.
function ACEvidence.New(spec: EvidenceSpec, limits: Limits?): Evidence
	if type(spec) ~= "table" then
		fail("spec")
	end
	if not isFinite(spec.userId) or spec.userId < 0 or spec.userId ~= math.floor(spec.userId) then
		fail("userId")
	end
	if type(spec.category) ~= "string" or not CATEGORIES[spec.category] then
		fail("category")
	end
	if type(spec.source) ~= "string" or spec.source == "" or #spec.source > 120 then
		fail("source")
	end
	if type(spec.ruleId) ~= "string" or spec.ruleId == "" or #spec.ruleId > 80 then
		fail("ruleId")
	end
	if type(spec.severity) ~= "string" or not SEVERITIES[spec.severity] then
		fail("severity")
	end

	local timestamp = spec.timestamp or os.time()
	if not isFinite(timestamp) or timestamp <= 0 then
		fail("timestamp")
	end

	local confidence = spec.confidence or 1
	if not isFinite(confidence) or confidence < 0 or confidence > 1 then
		fail("confidence")
	end

	if spec.data ~= nil and type(spec.data) ~= "table" then
		fail("data")
	end

	local ruleVersion = spec.ruleVersion or "v0"
	if type(ruleVersion) ~= "string" or ruleVersion == "" or #ruleVersion > 40 then
		fail("ruleVersion")
	end

	local data, redacted = ACEvidence.Sanitize(spec.data or {}, limits)

	local event: Evidence = {
		schemaVersion = SCHEMA_VERSION,
		timestamp = timestamp,
		userId = spec.userId,
		category = spec.category,
		source = spec.source,
		ruleId = spec.ruleId,
		severity = spec.severity,
		confidence = confidence,
		data = data,
		redacted = redacted,
		hash = "",
		ruleVersion = ruleVersion,
	}
	event.hash = hashPayload(event)
	return deepFreeze(event) :: Evidence
end

-- Variante sem excecao: (evidencia, nil) ou (nil, mensagem).
function ACEvidence.TryNew(spec: EvidenceSpec, limits: Limits?): (Evidence?, string?)
	local ok, result = pcall(ACEvidence.New, spec, limits)
	if ok then
		return result :: Evidence, nil
	end
	return nil, tostring(result)
end

-- Verifica schema, tamanho e integridade do hash (sem lancar erro).
function ACEvidence.IsValid(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local ok = pcall(function()
		assert(value.schemaVersion == SCHEMA_VERSION)
		assert(isFinite(value.timestamp) and value.timestamp > 0)
		assert(isFinite(value.userId) and value.userId >= 0 and value.userId == math.floor(value.userId))
		assert(type(value.category) == "string" and CATEGORIES[value.category])
		assert(type(value.source) == "string" and value.source ~= "" and #value.source <= 120)
		assert(type(value.ruleId) == "string" and value.ruleId ~= "" and #value.ruleId <= 80)
		assert(type(value.severity) == "string" and SEVERITIES[value.severity])
		assert(isFinite(value.confidence) and value.confidence >= 0 and value.confidence <= 1)
		assert(type(value.data) == "table")
		assert(ACEvidence.SizeOf(value.data) <= MAX_BYTES)
		assert(type(value.ruleVersion) == "string" and value.ruleVersion ~= "")
		assert(type(value.hash) == "string")
		assert(value.hash == hashPayload(value))
	end)
	return ok
end

return ACEvidence
