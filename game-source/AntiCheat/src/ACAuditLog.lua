--!strict
-- ACAuditLog: log append-only de eventos e casos do anti-cheat.
-- Puro: sem servicos do Roblox. A persistencia vem de um adaptador injetado
-- (DataStore no jogo, tabela em memoria nos testes/Studio) e o codec e
-- compativel com ACEvidence (Sanitize/Serialize/SizeOf/Hash).
--
-- Contrato resumido:
--   Record/RecordSystem nunca cedem thread; Flush pode ceder quando ha store.
--   Toda escrita usa UpdateAsync com campo de versao; nada e SetAsync cego.

export type Store = {
	GetAsync: (self: Store, key: string) -> any,
	UpdateAsync: (self: Store, key: string, transform: (any) -> any) -> any,
	RemoveAsync: (self: Store, key: string) -> any,
}

export type Codec = {
	Sanitize: (value: any, limits: { [string]: number }?) -> (any, boolean),
	Serialize: (value: any) -> string,
	SizeOf: (value: any) -> number,
	Hash: (value: any) -> string,
	IsValid: ((value: any) -> boolean)?,
	MAX_BYTES: number?,
}

export type Options = {
	codec: Codec,
	config: any?,
	store: Store?,
	clock: (() -> number)?,
	hmacKey: string?,
	sessionId: string?,
	placeId: number?,
	retentionDays: number?,
	maxRecordBytes: number?,
	maxBufferRecords: number?,
	maxRecordsPerPart: number?,
	maxPartBytes: number?,
	maxIndexWritesPerFlush: number?,
	metrics: any?,
}

local SCHEMA_VERSION = 1

-- Campos controlados: o chamador nao escolhe texto livre no log.
local VERDICTS: { [string]: boolean } = {
	pendente = true,
	confirmado = true,
	falso_positivo = true,
	inconclusivo = true,
	revertido = true,
}

local ACTIONS: { [string]: boolean } = {
	nenhuma = true,
	aviso = true,
	restricao = true,
	kick = true,
	ban_temp = true,
	ban_perm = true,
	revertido = true,
}

local MAX_USER_REFS = 20
local MAX_USER_CASES = 20

local ACAuditLog: any = {}
ACAuditLog.__index = ACAuditLog

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[deepCopy(key)] = deepCopy(child)
	end
	return copy
end

-- Chave de DataStore: apenas alfanumerico, curta (limite de 50 caracteres).
local function cleanKeyPart(text: any): string
	local cleaned = string.gsub(tostring(text), "[^%w]", "")
	if #cleaned > 12 then
		cleaned = string.sub(cleaned, 1, 12)
	end
	if cleaned == "" then
		cleaned = "local"
	end
	return cleaned
end

local function dayKey(timestamp: number): string
	return tostring(os.date("!%Y%m%d", math.floor(timestamp)))
end

-- ─── SHA-256 / HMAC (pseudonimizacao do UID para RTBF) ───────────────────────
-- Implementacao pura com bit32 (padrao no Roblox e no Lune). Usada apenas no
-- indice por jogador e no apagamento; nao e assinatura de runtime.

local bit = bit32

local SHA256_K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function toHex(binary: string): string
	local out = {}
	for index = 1, #binary do
		out[index] = string.format("%02x", string.byte(binary, index))
	end
	return table.concat(out)
end

local function padMessage(message: string): string
	local length = #message
	local extra = (56 - (length + 1) % 64) % 64
	local bits = length * 8
	local sizeBytes = {}
	for index = 8, 1, -1 do
		sizeBytes[index] = string.char(bits % 256)
		bits = math.floor(bits / 256)
	end
	return message .. "\128" .. string.rep("\0", extra) .. table.concat(sizeBytes)
end

local function sha256Binary(message: string): string
	local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
	local padded = padMessage(message)
	for offset = 1, #padded, 64 do
		local w = {}
		for index = 0, 15 do
			local base = offset + index * 4
			w[index] = string.byte(padded, base) * 0x1000000
				+ string.byte(padded, base + 1) * 0x10000
				+ string.byte(padded, base + 2) * 0x100
				+ string.byte(padded, base + 3)
		end
		for index = 16, 63 do
			local x, y = w[index - 15], w[index - 2]
			local s0 = bit.bxor(bit.rrotate(x, 7), bit.rrotate(x, 18), bit.rshift(x, 3))
			local s1 = bit.bxor(bit.rrotate(y, 17), bit.rrotate(y, 19), bit.rshift(y, 10))
			w[index] = (w[index - 16] + s0 + w[index - 7] + s1) % 4294967296
		end
		local a, b, c, d, e, f, g, hh = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
		for index = 0, 63 do
			local s1 = bit.bxor(bit.rrotate(e, 6), bit.rrotate(e, 11), bit.rrotate(e, 25))
			local ch = bit.bxor(bit.band(e, f), bit.band(bit.bnot(e), g))
			local temp1 = (hh + s1 + ch + SHA256_K[index + 1] + w[index]) % 4294967296
			local s0 = bit.bxor(bit.rrotate(a, 2), bit.rrotate(a, 13), bit.rrotate(a, 22))
			local maj = bit.bxor(bit.band(a, b), bit.band(a, c), bit.band(b, c))
			local temp2 = (s0 + maj) % 4294967296
			hh = g
			g = f
			f = e
			e = (d + temp1) % 4294967296
			d = c
			c = b
			b = a
			a = (temp1 + temp2) % 4294967296
		end
		h[1] = (h[1] + a) % 4294967296
		h[2] = (h[2] + b) % 4294967296
		h[3] = (h[3] + c) % 4294967296
		h[4] = (h[4] + d) % 4294967296
		h[5] = (h[5] + e) % 4294967296
		h[6] = (h[6] + f) % 4294967296
		h[7] = (h[7] + g) % 4294967296
		h[8] = (h[8] + hh) % 4294967296
	end
	local out = {}
	for index = 1, 8 do
		local value = h[index]
		local bytes = {}
		for position = 4, 1, -1 do
			bytes[position] = string.char(value % 256)
			value = math.floor(value / 256)
		end
		out[index] = table.concat(bytes)
	end
	return table.concat(out)
end

local function hmacSha256Hex(key: string, message: string): string
	if #key > 64 then
		key = sha256Binary(key)
	end
	key = key .. string.rep("\0", 64 - #key)
	local inner, outer = {}, {}
	for index = 1, 64 do
		local byte = string.byte(key, index)
		inner[index] = string.char(bit.bxor(byte, 0x36))
		outer[index] = string.char(bit.bxor(byte, 0x5c))
	end
	local digest = sha256Binary(table.concat(inner) .. message)
	return toHex(sha256Binary(table.concat(outer) .. digest))
end

ACAuditLog.Sha256 = function(message: string): string
	return toHex(sha256Binary(message))
end
ACAuditLog.Hmac = hmacSha256Hex

-- ─── Construtor ──────────────────────────────────────────────────────────────

function ACAuditLog.New(options: any): any
	options = options or {}
	if type(options.codec) ~= "table" then
		error("[ACAuditLog] codec obrigatorio (ACEvidence)", 2)
	end
	local codec = options.codec
	for _, name in { "Sanitize", "Serialize", "SizeOf", "Hash" } do
		if type(codec[name]) ~= "function" then
			error("[ACAuditLog] codec invalido: falta " .. name, 2)
		end
	end

	local config = options.config
	local self = setmetatable({
		_codec = codec,
		_config = config,
		_store = options.store or nil,
		_clock = options.clock or os.time,
		_hmacKey = options.hmacKey,
		_session = cleanKeyPart(options.sessionId or "local"),
		_place = options.placeId or 0,
		_seq = 0,
		_part = 1,
		_buffer = {},
		_dayIndexed = nil,
		_registrados = 0,
		_gravados = 0,
		_descartados = 0,
		_falhas = 0,
		_indexIgnorados = 0,
		_metrics = options.metrics,
	}, ACAuditLog)

	local function positive(value: any, fallback: number): number
		if isFinite(value) and value > 0 then
			return math.floor(value)
		end
		return fallback
	end

	local evidenceLimits = config and config.evidence
	local defaultsBytes = (evidenceLimits and evidenceLimits.maxBytes) or 2048
	self._maxRecordBytes = math.min(2048, positive(options.maxRecordBytes, defaultsBytes))
	self._maxBufferRecords = positive(options.maxBufferRecords, 80)
	self._maxRecordsPerPart = positive(options.maxRecordsPerPart, 100)
	self._maxPartBytes = positive(options.maxPartBytes, 200 * 1024)
	self._maxIndexWritesPerFlush = positive(options.maxIndexWritesPerFlush, 10)
	self._retentionDays = positive(options.retentionDays, (config and config.retention and config.retention.auditDays) or 30)

	-- Invariantes de lote: um lote cabe sempre em uma parte.
	self._maxBufferRecords = math.min(self._maxBufferRecords, self._maxRecordsPerPart)
	self._maxBufferRecords = math.max(1, math.min(self._maxBufferRecords, math.floor(self._maxPartBytes / math.max(1, self._maxRecordBytes))))

	return self
end

-- ─── Metricas (injetadas; ausentes nos testes unitarios) ─────────────────────

function ACAuditLog._increment(self: any, name: string, amount: number?): ()
	local metrics = self._metrics
	if metrics and type(metrics.Increment) == "function" then
		metrics:Increment(name, amount)
	end
end

function ACAuditLog._gauge(self: any, name: string, value: number): ()
	local metrics = self._metrics
	if metrics and type(metrics.Gauge) == "function" then
		metrics:Gauge(name, value)
	end
end

-- ─── Montagem e sanitizacao do registro ──────────────────────────────────────

local function makeId(timestamp: number, seq: number, hash: any): string
	return string.format("%d-%06d-%s", math.floor(timestamp), seq, string.sub(tostring(hash or "0"), 1, 8))
end

function ACAuditLog._applyExtra(self: any, record: any, extra: any): ()
	if type(extra) ~= "table" then
		return
	end
	if type(extra.verdict) == "string" and VERDICTS[extra.verdict] then
		record.verdict = extra.verdict
	end
	if type(extra.action) == "string" and ACTIONS[extra.action] then
		record.action = extra.action
	end
	if type(extra.caseId) == "string" and #extra.caseId <= 20 and string.match(extra.caseId, "^C%w+$") then
		record.caseId = extra.caseId
	end
	if isFinite(extra.admin) and extra.admin >= 0 and extra.admin == math.floor(extra.admin) then
		record.admin = extra.admin
	end
	if extra.meta ~= nil then
		record.meta = self._codec.Sanitize(extra.meta, { maxBytes = 256, maxString = 64, maxKeys = 8, maxDepth = 2 })
	end
end

-- Garante o teto de bytes do registro inteiro: reduz `data` e, se preciso,
-- descarta campos opcionais. O registro bruto nunca e maior que 2 KB.
function ACAuditLog._fit(self: any, record: any): any
	local codec = self._codec
	local maxBytes = self._maxRecordBytes
	if codec.SizeOf(record) <= maxBytes then
		return record
	end
	local original = codec.SizeOf(record)
	if type(record.data) ~= "table" then
		record.data = {}
	end
	local limit = math.max(64, math.floor(maxBytes / 2))
	for _ = 1, 5 do
		record.data = codec.Sanitize(record.data, {
			maxBytes = limit,
			maxString = math.min(128, limit),
			maxKeys = 16,
			maxArray = 16,
			maxDepth = 3,
		})
		record.meta = record.meta or {}
		record.meta.truncated = true
		if codec.SizeOf(record) <= maxBytes then
			return record
		end
		limit = math.floor(limit / 2)
	end
	record.data = { ["<truncado>"] = true, bytesOriginais = original }
	for _, field in { "meta", "admin", "verdict", "action", "caseId" } do
		record[field] = nil
		if codec.SizeOf(record) <= maxBytes then
			return record
		end
	end
	record.src = string.sub(tostring(record.src), 1, 40)
	return record
end

function ACAuditLog._push(self: any, record: any): string
	table.insert(self._buffer, record)
	while #self._buffer > self._maxBufferRecords do
		table.remove(self._buffer, 1)
		self._descartados += 1
		self:_increment("audit.dropped")
	end
	self._registrados += 1
	self:_increment("audit.recorded")
	self:_gauge("audit.buffer", #self._buffer)
	return record.id
end

-- Registra uma ACEvidence valida. Retorna o id do registro ou nil.
function ACAuditLog.Record(self: any, evidence: any, extra: any?): string?
	if type(evidence) ~= "table" then
		return nil
	end
	local codec = self._codec
	if type(codec.IsValid) == "function" then
		if not codec.IsValid(evidence) then
			return nil
		end
	elseif type(evidence.userId) ~= "number" or type(evidence.category) ~= "string" or type(evidence.data) ~= "table" then
		return nil
	end

	local now = self._clock()
	self._seq += 1
	local record: any = {
		v = SCHEMA_VERSION,
		ts = evidence.timestamp or now,
		seq = self._seq,
		uid = evidence.userId or 0,
		cat = evidence.category,
		rule = evidence.ruleId,
		sev = evidence.severity,
		src = evidence.source,
		hash = evidence.hash,
		data = evidence.data,
	}
	self:_applyExtra(record, extra)
	record.id = makeId(record.ts, record.seq, record.hash)
	record = self:_fit(record)
	return self:_push(record)
end

-- Registro sintetico do proprio sistema (persistencia, privacidade, saude).
function ACAuditLog.RecordSystem(self: any, eventType: string, data: any?, extra: any?): string?
	if type(eventType) ~= "string" or eventType == "" or #eventType > 60 then
		return nil
	end
	local codec = self._codec
	local now = self._clock()
	self._seq += 1
	local safeData = codec.Sanitize(data or {}, { maxBytes = 512, maxString = 128, maxKeys = 16, maxDepth = 3 })
	local record: any = {
		v = SCHEMA_VERSION,
		ts = now,
		seq = self._seq,
		uid = 0,
		cat = "System",
		rule = eventType,
		sev = "info",
		src = "ACAuditLog",
		hash = codec.Hash(safeData),
		data = safeData,
	}
	self:_applyExtra(record, extra)
	record.id = makeId(record.ts, record.seq, record.hash)
	record = self:_fit(record)
	return self:_push(record)
end

-- ─── Persistencia ───────────────────────────────────────────────────────────

function ACAuditLog._restore(self: any, batch: { any }): ()
	for index = #batch, 1, -1 do
		table.insert(self._buffer, 1, batch[index])
	end
	while #self._buffer > self._maxBufferRecords do
		table.remove(self._buffer, 1)
		self._descartados += 1
	end
end

function ACAuditLog._writeSessionMeta(self: any, now: number): ()
	self._store:UpdateAsync("ses/" .. self._session, function(old: any): any
		old = old or { v = 0, iniciado = now }
		old.v += 1
		old.ultimaParte = self._part
		old.atualizado = now
		old.place = self._place
		return old
	end)
end

function ACAuditLog._writeDayIndex(self: any, now: number): ()
	local day = dayKey(now)
	if self._dayIndexed == day then
		return
	end
	self._store:UpdateAsync("dia/" .. day, function(old: any): any
		old = old or { v = 0, jobs = {} }
		if not table.find(old.jobs, self._session) then
			table.insert(old.jobs, self._session)
		end
		old.v += 1
		return old
	end)
	self._store:UpdateAsync("meta/dias", function(old: any): any
		old = old or { v = 0, dias = {} }
		if not table.find(old.dias, day) then
			table.insert(old.dias, day)
			table.sort(old.dias)
			while #old.dias > 200 do
				table.remove(old.dias, 1)
			end
			old.v += 1
		end
		return old
	end)
	self._dayIndexed = day
end

-- Indice por jogador: base do RTBF. Uma escrita por UID por lote (capado).
function ACAuditLog._indexBatch(self: any, batch: { any }, now: number): ()
	local byUser: { [number]: { any } } = {}
	for _, record in batch do
		if type(record.uid) == "number" and record.uid > 0 then
			byUser[record.uid] = byUser[record.uid] or {}
			table.insert(byUser[record.uid], record)
		end
	end

	local function weight(list: { any }): number
		local total = 0
		for _, record in list do
			if record.caseId then
				total += 10
			end
			if record.sev == "critical" then
				total += 5
			elseif record.sev == "high" then
				total += 3
			end
		end
		return total
	end

	local uids = {}
	for uid in byUser do
		table.insert(uids, uid)
	end
	table.sort(uids, function(a, b)
		return weight(byUser[a]) > weight(byUser[b])
	end)

	local writes = 0
	for _, uid in uids do
		if writes >= self._maxIndexWritesPerFlush then
			self._indexIgnorados += #uids - writes
			self:_increment("audit.index_skipped", #uids - writes)
			break
		end
		writes += 1
		local ok = pcall(function()
			self._store:UpdateAsync("usr/" .. tostring(uid), function(old: any): any
				old = old or { v = 0, uidHash = self:HashUid(uid), refs = {}, casos = {} }
				old.v += 1
				old.primeiro = old.primeiro or now
				old.ultimo = now
				for _, record in byUser[uid] do
					table.insert(old.refs, { job = self._session, parte = self._part, id = record.id, ts = record.ts })
					if record.caseId and not table.find(old.casos, record.caseId) then
						table.insert(old.casos, record.caseId)
					end
				end
				while #old.refs > MAX_USER_REFS do
					table.remove(old.refs, 1)
				end
				while #old.casos > MAX_USER_CASES do
					table.remove(old.casos, 1)
				end
				return old
			end)
		end)
		if not ok then
			self._falhas += 1
		end
	end
end

-- Grava o buffer. Retorna (quantidade, erro?). Pode ceder thread com store real.
function ACAuditLog.Flush(self: any): (number, string?)
	if #self._buffer == 0 then
		return 0, nil
	end
	local batch = self._buffer
	self._buffer = {}
	local now = self._clock()

	-- Modo memoria (Studio/testes sem DataStore): guarda as partes na sessao.
	if self._store == nil then
		self._memoryParts = self._memoryParts or {}
		local key = self._session .. "/" .. tostring(self._part)
		local part = self._memoryParts[key]
		if part ~= nil and #part.registros + #batch > self._maxRecordsPerPart then
			self._part += 1
			key = self._session .. "/" .. tostring(self._part)
			part = nil
		end
		if part == nil then
			part = { v = 1, parte = self._part, versao = 0, registros = {}, bytes = 0, criado = now }
		end
		for _, record in batch do
			table.insert(part.registros, record)
			part.bytes += self._codec.SizeOf(record)
		end
		part.versao += 1
		part.atualizado = now
		self._memoryParts[key] = part
		self._gravados += #batch
		self:_increment("audit.flushed", #batch)
		return #batch, nil
	end

	local ok, err = pcall(function()
		local function transform(old: any): any
			old = old or { v = 1, parte = self._part, versao = 0, registros = {}, bytes = 0, criado = now }
			if #old.registros + #batch > self._maxRecordsPerPart then
				return nil -- parte cheia: quem chama avanca
			end
			for _, record in batch do
				table.insert(old.registros, record)
				old.bytes += self._codec.SizeOf(record)
			end
			if old.bytes > self._maxPartBytes then
				return nil
			end
			old.versao += 1
			old.atualizado = now
			return old
		end

		local key = "log/" .. self._session .. "/" .. tostring(self._part)
		local written = self._store:UpdateAsync(key, transform)
		if written == nil then
			self._part += 1
			key = "log/" .. self._session .. "/" .. tostring(self._part)
			written = self._store:UpdateAsync(key, transform)
		end
		if written == nil then
			error("parte cheia; lote nao gravado", 0)
		end
	end)

	if not ok then
		self:_restore(batch)
		self._falhas += 1
		self:_increment("audit.flush_failed")
		return 0, tostring(err)
	end

	self._gravados += #batch
	self:_increment("audit.flushed", #batch)
	-- Metadados e indices sao best-effort: falha nao desfaz o lote gravado.
	pcall(function()
		self:_writeSessionMeta(now)
	end)
	pcall(function()
		self:_writeDayIndex(now)
	end)
	pcall(function()
		self:_indexBatch(batch, now)
	end)
	return #batch, nil
end

-- Leitura de uma parte gravada (revisao/admin).
function ACAuditLog.ReadPart(self: any, session: string, part: number): any
	if self._store == nil then
		return self._memoryParts and self._memoryParts[cleanKeyPart(session) .. "/" .. tostring(part)] or nil
	end
	return self._store:GetAsync("log/" .. cleanKeyPart(session) .. "/" .. tostring(part))
end

function ACAuditLog.ListUser(self: any, userId: number): any
	if self._store == nil or not isFinite(userId) then
		return nil
	end
	return self._store:GetAsync("usr/" .. tostring(math.floor(userId)))
end

function ACAuditLog.HashUid(self: any, userId: number): string?
	if type(self._hmacKey) ~= "string" or self._hmacKey == "" then
		return nil
	end
	return hmacSha256Hex(self._hmacKey, tostring(userId))
end

-- RTBF: redige registros indexados, apaga o indice e delega os casos.
-- `options.caseHandler(caseId, uidHash)` e chamado para cada caso referenciado.
function ACAuditLog.EraseUser(self: any, userId: number, options: any?): (any, string?)
	if not isFinite(userId) or userId < 0 or userId ~= math.floor(userId) then
		return nil, "userId invalido"
	end
	local uidHash = self:HashUid(userId)
	if uidHash == nil then
		return nil, "hmacKey ausente"
	end
	if self._store == nil then
		return { eventos = 0, casos = 0 }, nil
	end

	local summary = { eventos = 0, casos = 0 }
	local index = self._store:GetAsync("usr/" .. tostring(userId))
	if type(index) == "table" then
		for _, ref in index.refs or {} do
			if type(ref) == "table" and ref.job and ref.parte and ref.id then
				pcall(function()
					self._store:UpdateAsync("log/" .. ref.job .. "/" .. tostring(ref.parte), function(old: any): any
						if type(old) ~= "table" or type(old.registros) ~= "table" then
							return nil
						end
						local changed = false
						for index, record in ipairs(old.registros) do
							if record.id == ref.id then
								old.registros[index] = {
									v = SCHEMA_VERSION,
									id = record.id,
									ts = record.ts,
									seq = record.seq,
									uid = 0,
									uidHash = uidHash,
									cat = record.cat,
									rule = record.rule,
									sev = record.sev,
									src = "<redigido>",
									hash = record.hash,
									data = { ["<redigido>"] = true },
									redigido = true,
								}
								changed = true
								summary.eventos += 1
							end
						end
						if not changed then
							return nil
						end
						old.versao += 1
						return old
					end)
				end)
			end
		end
		for _, caseId in index.casos or {} do
			if type(options) == "table" and type(options.caseHandler) == "function" then
				local ok = options.caseHandler(caseId, uidHash)
				if ok then
					summary.casos += 1
				end
			end
		end
		self._store:RemoveAsync("usr/" .. tostring(userId))
	end

	self:RecordSystem("PRIVACY_ERASED", { eventos = summary.eventos, casos = summary.casos, uidHash = uidHash })
	self:_increment("audit.erase")
	return summary, nil
end

-- Expurgo por retencao: remove dias antigos e suas partes. Retorna quantas partes sairam.
function ACAuditLog.PurgeExpired(self: any, now: number?): number
	if self._store == nil then
		return 0
	end
	now = now or self._clock()
	local cutoffKey = dayKey(now - self._retentionDays * 86400)
	local dias = self._store:GetAsync("meta/dias")
	if type(dias) ~= "table" or type(dias.dias) ~= "table" then
		return 0
	end

	local removed = 0
	local kept = {}
	for _, day in dias.dias do
		if type(day) == "string" and day < cutoffKey then
			local entry = self._store:GetAsync("dia/" .. day)
			for _, job in (type(entry) == "table" and entry.jobs) or {} do
				local session = self._store:GetAsync("ses/" .. job)
				local lastPart = (type(session) == "table" and session.ultimaParte) or 1
				for part = 1, lastPart do
					if self._store:RemoveAsync("log/" .. job .. "/" .. tostring(part)) ~= nil then
						removed += 1
					end
				end
				self._store:RemoveAsync("ses/" .. job)
			end
			self._store:RemoveAsync("dia/" .. day)
		else
			table.insert(kept, day)
		end
	end

	self._store:UpdateAsync("meta/dias", function(old: any): any
		old = old or { v = 0, dias = {} }
		old.dias = kept
		old.v += 1
		return old
	end)
	if removed > 0 then
		self:RecordSystem("PRIVACY_PURGE", { partes = removed, dias = #dias.dias - #kept })
	end
	return removed
end

function ACAuditLog.Stats(self: any): any
	return {
		registrados = self._registrados,
		gravados = self._gravados,
		descartados = self._descartados,
		falhas = self._falhas,
		indicesIgnorados = self._indexIgnorados,
		buffer = #self._buffer,
		parte = self._part,
		sessao = self._session,
	}
end

function ACAuditLog.GetBuffered(self: any): number
	return #self._buffer
end

-- Copia dos registros ainda no buffer (debug/testes; nao expoe estado interno).
function ACAuditLog.PeekBuffer(self: any): { any }
	local copy = {}
	for index, record in self._buffer do
		copy[index] = deepCopy(record)
	end
	return copy
end

-- Adaptador em memoria com a mesma semantica de um DataStore (copia profunda).
function ACAuditLog.NewMemoryStore(): any
	local data = {}
	local store = {}
	function store:GetAsync(key: string): any
		return deepCopy(data[key])
	end
	function store:UpdateAsync(key: string, transform: any): any
		local old = deepCopy(data[key])
		local new = transform(old)
		if new == nil then
			return nil
		end
		data[key] = deepCopy(new)
		return deepCopy(new)
	end
	function store:RemoveAsync(key: string): any
		local old = data[key]
		data[key] = nil
		return deepCopy(old)
	end
	function store:Keys(): { string }
		local keys = {}
		for key in data do
			table.insert(keys, key)
		end
		table.sort(keys)
		return keys
	end
	return store
end

return ACAuditLog
