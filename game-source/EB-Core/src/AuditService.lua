--!strict
-- AuditService: trilha append-only de acoes privilegiadas e de dominio.
--
-- Contrato (vault/14 - EB Evolution/01 - EB Core - Contratos.md, §7.7):
--   * E a UNICA instancia de ACAuditLog do jogo. O modulo ACAuditLog e
--     injetado no construtor e uma copia nunca e criada aqui.
--   * ACEvidence e o codec (sanitizacao, tamanho, hash) e tambem injetado.
--   * O `store` e o handle global do DataService (Get/Set/Update/Remove);
--     ele e adaptado UMA vez para a interface Store do ACAuditLog
--     (GetAsync/UpdateAsync/RemoveAsync) e o mesmo handle adaptado atende
--     Query/EraseUser - nao existe caminho paralelo lendo o DataStore bruto.
--   * Record nunca cede thread; Flush/Query/PurgeExpired/EraseUser cedem.
--
-- Modulo puro: sem servicos do Roblox; testavel em Lune.

export type AuditSpec = {
	category: "Admin" | "Economy" | "Permission" | "Data" | "Interface" | "Security",
	type: string,
	actor: { kind: "player" | "system" | "admin", uid: number? },
	target: { kind: "player" | "instance" | "none", uid: number?, ref: string? }?,
	action: string,
	outcome: "allowed" | "denied" | "success" | "failed" | "reverted",
	detail: { [string]: string | number | boolean }?,
	severity: "info" | "low" | "medium" | "high" | "critical"?,
}

export type QueryFilter = {
	category: string?,
	type: string?,
	actorUid: number?,
	targetUid: number?,
	from: number?,
	to: number?,
	requester: any?, -- Player que consulta (exigido para audit.read)
}

export type Deps = {
	auditLogModule: any, -- ACAuditLog (obrigatorio)
	codec: any, -- ACEvidence (obrigatorio)
	store: any?, -- DataService.OpenGlobalStore("EBAudit_v1", "AuditService")
	events: any?, -- EventService
	permissions: any?, -- PermissionService
	clock: (() -> number)?,
	hmacKey: string?,
	sessionId: string?,
	placeId: number?,
	retentionDays: number?,
	maxBufferRecords: number?,
	config: any?,
	metrics: any?,
	rejectWhenFull: boolean?,
	allowSystemErase: boolean?, -- token de sistema explicito para RTBF
}

local AuditService: any = {}
AuditService.__index = AuditService
AuditService.Name = "AuditService"
AuditService.Dependencies = { "EventService", "DataService", "PermissionService", "ACEvidence", "ACAuditLog" }

AuditService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	BUFFER_FULL = "BUFFER_FULL",
	DENIED = "DENIED",
	STORE_UNAVAILABLE = "STORE_UNAVAILABLE",
	TIMEOUT = "TIMEOUT",
})

-- Categoria de auditoria -> categoria aceita pelo ACEvidence.
local EVIDENCE_CATEGORY: { [string]: string } = {
	Admin = "Admin",
	Economy = "Economy",
	Permission = "Admin",
	Data = "DataStore",
	Interface = "Remote",
	Security = "World",
}

local AUDIT_CATEGORIES: { [string]: boolean } = {
	Admin = true,
	Economy = true,
	Permission = true,
	Data = true,
	Interface = true,
	Security = true,
}

local OUTCOMES: { [string]: boolean } = {
	allowed = true,
	denied = true,
	success = true,
	failed = true,
	reverted = true,
}

local SEVERITIES: { [string]: boolean } = {
	info = true,
	low = true,
	medium = true,
	high = true,
	critical = true,
}

local ACTOR_KINDS: { [string]: boolean } = { player = true, system = true, admin = true }
local TARGET_KINDS: { [string]: boolean } = { player = true, instance = true, none = true }

-- Resultado de auditoria -> acao aceita pelo ACAuditLog.
local ACTION_BY_OUTCOME: { [string]: string } = {
	allowed = "nenhuma",
	denied = "aviso",
	success = "nenhuma",
	failed = "aviso",
	reverted = "revertido",
}

local MAX_DETAIL_KEYS = 16
local MAX_DETAIL_STRING = 256
local MAX_RECORD_DATA_BYTES = 1024
local DEFAULT_QUERY_LIMIT = 50
local MAX_QUERY_LIMIT = 200

-- Types compartilhado (PR-18). No Roblox: script.Parent.Types; no Lune: caminho
-- relativo, mantendo o modulo puro e testavel sem sandbox.
local function loadTypes(): any
	local current: any = script
	if current ~= nil then
		return require(current.Parent.Types)
	end
	return (require :: any)("./Types")
end

local Types = loadTypes()
local isFinite = Types.isFiniteNumber

local function isUid(value: any): boolean
	return Types.isInteger(value) and value >= 0
end

local function cleanSegment(value: any, maxLength: number): string
	local text = string.gsub(tostring(value), "[^%w%._%-]", "_")
	if #text > maxLength then
		text = string.sub(text, 1, maxLength)
	end
	return text
end

-- Adapta o handle global do DataService (Get/Set/Update/Remove) para a
-- interface Store do ACAuditLog (GetAsync/UpdateAsync/RemoveAsync).
-- Handles que ja sao Store (testes com memory store) passam direto.
local function adaptStore(handle: any): any?
	if handle == nil then
		return nil
	end
	if type(handle.GetAsync) == "function" and type(handle.UpdateAsync) == "function" then
		return handle
	end
	if type(handle.Get) == "function" and type(handle.Update) == "function" then
		return {
			GetAsync = function(_self: any, key: string): any
				return handle:Get(key)
			end,
			UpdateAsync = function(_self: any, key: string, transform: any): any
				return handle:Update(key, transform)
			end,
			RemoveAsync = function(_self: any, key: string): any
				if type(handle.Remove) == "function" then
					return handle:Remove(key)
				end
				return nil
			end,
		}
	end
	return nil
end

-- ─── Validacao do AuditSpec ─────────────────────────────────────────────────

local function validateSpec(spec: any): (boolean, string?)
	if type(spec) ~= "table" then
		return false, "spec"
	end
	if type(spec.category) ~= "string" or not AUDIT_CATEGORIES[spec.category] then
		return false, "category"
	end
	if type(spec.type) ~= "string" or spec.type == "" or #spec.type > 80 then
		return false, "type"
	end
	if type(spec.action) ~= "string" or spec.action == "" or #spec.action > 120 then
		return false, "action"
	end
	if type(spec.outcome) ~= "string" or not OUTCOMES[spec.outcome] then
		return false, "outcome"
	end
	local actor = spec.actor
	if type(actor) ~= "table" or not ACTOR_KINDS[actor.kind] then
		return false, "actor"
	end
	if actor.uid ~= nil and not isUid(actor.uid) then
		return false, "actor.uid"
	end
	local target = spec.target
	if target ~= nil then
		if type(target) ~= "table" or not TARGET_KINDS[target.kind] then
			return false, "target"
		end
		if target.uid ~= nil and not isUid(target.uid) then
			return false, "target.uid"
		end
		if target.ref ~= nil and (type(target.ref) ~= "string" or #target.ref > 120) then
			return false, "target.ref"
		end
	end
	if spec.detail ~= nil then
		if type(spec.detail) ~= "table" then
			return false, "detail"
		end
		local count = 0
		for key, value in pairs(spec.detail) do
			count += 1
			if count > MAX_DETAIL_KEYS then
				return false, "detail"
			end
			if type(key) ~= "string" or #key > 64 then
				return false, "detail.key"
			end
			local valueType = type(value)
			if valueType ~= "string" and valueType ~= "number" and valueType ~= "boolean" then
				return false, "detail.value"
			end
			if valueType == "string" and #value > MAX_DETAIL_STRING then
				return false, "detail.value"
			end
			if valueType == "number" and not isFinite(value) then
				return false, "detail.value"
			end
		end
	end
	if spec.severity ~= nil and not SEVERITIES[spec.severity] then
		return false, "severity"
	end
	return true, nil
end

-- ─── Construtor (Init) ───────────────────────────────────────────────────────

function AuditService.new(deps: Deps): any
	deps = deps or {}
	local logModule = deps.auditLogModule
	if type(logModule) ~= "table" or type(logModule.New) ~= "function" then
		error("[AuditService] auditLogModule obrigatorio (ACAuditLog)", 2)
	end
	local codec = deps.codec
	if type(codec) ~= "table" or type(codec.Sanitize) ~= "function" or type(codec.Serialize) ~= "function" then
		error("[AuditService] codec obrigatorio (ACEvidence)", 2)
	end
	local store = adaptStore(deps.store)
	if deps.store ~= nil and store == nil then
		error("[AuditService] store incompativel: esperado Get/Set/Update/Remove (DataService.OpenGlobalStore) ou GetAsync/UpdateAsync", 2)
	end
	local clock = deps.clock or os.time
	-- O engine revalida cada evidencia (Serialize + Hash) antes de gravar, mas a
	-- evidencia e construida e validada AQUI (codec.New). A revalidacao e
	-- redundante e domina o custo do Record, entao o engine recebe o codec sem
	-- IsValid; Sanitize/Serialize/SizeOf/Hash continuam os mesmos.
	local engineCodec = {
		Sanitize = codec.Sanitize,
		Serialize = codec.Serialize,
		SizeOf = codec.SizeOf,
		Hash = codec.Hash,
		MAX_BYTES = codec.MAX_BYTES,
	}
	local logOptions = {
		codec = engineCodec,
		config = deps.config,
		store = store,
		clock = clock,
		hmacKey = deps.hmacKey,
		sessionId = deps.sessionId,
		placeId = deps.placeId,
		retentionDays = deps.retentionDays,
		maxBufferRecords = deps.maxBufferRecords,
		metrics = deps.metrics,
	}
	return setmetatable({
		_log = logModule.New(logOptions),
		_logModule = logModule,
		_logOptions = logOptions,
		_codec = codec,
		_store = store,
		_events = deps.events,
		_permissions = deps.permissions,
		_clock = clock,
		_maxBufferRecords = deps.maxBufferRecords or 80,
		_rejectWhenFull = deps.rejectWhenFull == true,
		_allowSystemErase = deps.allowSystemErase == true,
		_started = false,
		_counters = { recorded = 0, rejected = 0, flushed = 0, flushFailed = 0, queries = 0, purged = 0, erased = 0 },
	}, AuditService)
end

-- ─── Internos ───────────────────────────────────────────────────────────────

function AuditService._log(self: any, message: string): ()
	print("[AuditService] " .. message)
end

function AuditService._emit(self: any, name: string, payload: any): ()
	local events = self._events
	if events ~= nil and type(events.Emit) == "function" then
		events:Emit(name, payload)
	end
end

-- Falha tipada: conta, avisa por evento e devolve nil (convencao do contrato).
function AuditService._reject(self: any, category: string?, recordType: string?, reason: string): nil
	self._counters.rejected += 1
	self:_emit("Audit.Rejected", { category = category, type = recordType, reason = reason })
	return nil
end

function AuditService._actor(self: any, actor: any): any
	if actor == nil then
		return { kind = "system" }
	end
	if type(actor) == "table" then
		if isUid(actor.UserId) then
			return { kind = "player", uid = math.floor(actor.UserId) }
		end
		if ACTOR_KINDS[actor.kind] then
			return { kind = actor.kind, uid = actor.uid }
		end
	end
	if actor == "system" or actor == "admin" then
		return { kind = actor }
	end
	return { kind = "system" }
end

function AuditService._target(self: any, target: any): any
	if target == nil then
		return { kind = "none" }
	end
	if type(target) == "table" then
		if isUid(target.UserId) then
			return { kind = "player", uid = math.floor(target.UserId) }
		end
		if TARGET_KINDS[target.kind] then
			return target
		end
	end
	if type(target) == "string" then
		return { kind = "instance", ref = string.sub(target, 1, 120) }
	end
	return { kind = "none" }
end

function AuditService._can(self: any, player: any, permission: string): boolean
	if player == nil then
		return false
	end
	local permissions = self._permissions
	if permissions == nil then
		return false
	end
	local ok, allowed = pcall(function()
		return permissions:Has(player, permission)
	end)
	if not ok then
		self:_log("falha ao consultar permissao " .. permission .. ": " .. tostring(allowed))
		return false
	end
	return allowed == true
end

-- Monta a evidencia aceita pelo codec e entrega ao ACAuditLog.
-- Retorna o id ou nil (falha tambem emitida em Audit.Rejected).
function AuditService.Record(self: any, spec: AuditSpec): string?
	local valid = validateSpec(spec)
	if not valid then
		local category = if type(spec) == "table" and type(spec.category) == "string" then spec.category else nil
		local recordType = if type(spec) == "table" and type(spec.type) == "string" then spec.type else nil
		return self:_reject(category, recordType, "INVALID_ARG")
	end
	if self._rejectWhenFull and self._log:GetBuffered() >= self._maxBufferRecords then
		return self:_reject(spec.category, spec.type, "BUFFER_FULL")
	end

	local target = spec.target or { kind = "none" }
	local actorUid = if spec.actor.uid ~= nil then math.floor(spec.actor.uid) else 0
	local targetUid = if target.uid ~= nil then math.floor(target.uid) else nil
	local uid = if actorUid > 0 then actorUid elseif targetUid ~= nil then targetUid else 0

	local data: any = {
		type = spec.type,
		action = spec.action,
		outcome = spec.outcome,
		target = { kind = target.kind, uid = targetUid, ref = target.ref },
		detail = spec.detail or {},
	}
	if type(self._codec.New) ~= "function" then
		-- Codec sem construtor: sanitiza aqui antes de hashear.
		data = self._codec.Sanitize(data, { maxBytes = MAX_RECORD_DATA_BYTES, maxString = 128, maxKeys = 16, maxDepth = 3 })
	end

	local severity = spec.severity or "info"
	local timestamp = self._clock()
	local evidence: any
	if type(self._codec.New) == "function" then
		local ok, created = pcall(self._codec.New, {
			timestamp = timestamp,
			userId = uid,
			category = EVIDENCE_CATEGORY[spec.category],
			source = "EBCore.AuditService",
			ruleId = spec.type,
			severity = severity,
			confidence = 1,
			data = data,
			ruleVersion = "v1",
		}, { maxBytes = 1536, maxString = 128, maxKeys = 16, maxDepth = 3 })
		if not ok then
			return self:_reject(spec.category, spec.type, "INVALID_ARG")
		end
		evidence = created
	else
		evidence = {
			schemaVersion = 1,
			timestamp = timestamp,
			userId = uid,
			category = EVIDENCE_CATEGORY[spec.category],
			source = "EBCore.AuditService",
			ruleId = spec.type,
			severity = severity,
			confidence = 1,
			data = data,
			redacted = false,
			hash = "",
			ruleVersion = "v1",
		}
		evidence.hash = self._codec.Hash(evidence)
	end

	local extra = {
		action = ACTION_BY_OUTCOME[spec.outcome],
		admin = if spec.actor.kind == "player" and actorUid > 0 then actorUid else nil,
		meta = {
			tipo = spec.type,
			resultado = spec.outcome,
			categoria = spec.category,
			alvo = targetUid,
			ref = if target.ref ~= nil then string.sub(target.ref, 1, 64) else nil,
		},
	}
	local id = self._log:Record(evidence, extra)
	if id == nil then
		return self:_reject(spec.category, spec.type, "INVALID_ARG")
	end
	self._counters.recorded += 1
	self:_emit("Audit.Recorded", { id = id, category = spec.category, type = spec.type })
	return id
end

-- ─── Atalhos de dominio ─────────────────────────────────────────────────────

function AuditService.RecordAdmin(self: any, actor: any, command: string, target: any, outcome: string, detail: any?): string?
	if type(command) ~= "string" or command == "" or not OUTCOMES[outcome] then
		return self:_reject("Admin", "admin.command", "INVALID_ARG")
	end
	return self:Record({
		category = "Admin",
		type = "admin.command",
		actor = self:_actor(actor),
		target = self:_target(target),
		action = string.sub(command, 1, 120),
		outcome = outcome,
		detail = detail,
		severity = if outcome == "denied" or outcome == "failed" then "low" else "medium",
	})
end

function AuditService.RecordEconomy(self: any, actor: any, op: string, amount: number, source: string, receipt: any?): string?
	if type(op) ~= "string" or op == "" or not isFinite(amount) or type(source) ~= "string" then
		return self:_reject("Economy", "economy.op", "INVALID_ARG")
	end
	local detail: any = { amount = amount, source = string.sub(source, 1, 40) }
	if type(receipt) == "table" then
		detail.opId = if type(receipt.opId) == "string" then string.sub(receipt.opId, 1, 64) else nil
		detail.balanceAfter = receipt.balanceAfter
	else
		detail.opId = nil
	end
	return self:Record({
		category = "Economy",
		type = "economy." .. cleanSegment(op, 40),
		actor = self:_actor(actor),
		target = { kind = "none" },
		action = string.sub(source, 1, 120),
		outcome = if receipt ~= nil then "success" else "failed",
		detail = detail,
		severity = if receipt ~= nil then "info" else "low",
	})
end

function AuditService.RecordPermission(self: any, actor: any, target: any, permission: string, action: string): string?
	if type(permission) ~= "string" or permission == "" or type(action) ~= "string" or action == "" then
		return self:_reject("Permission", "permission.action", "INVALID_ARG")
	end
	local denied = action == "denied" or action == "rejected"
	return self:Record({
		category = "Permission",
		type = "permission." .. cleanSegment(action, 40),
		actor = self:_actor(actor),
		target = self:_target(target),
		action = string.sub(permission, 1, 120),
		outcome = if denied then "denied" else "success",
		detail = { permission = string.sub(permission, 1, 64) },
		severity = if denied then "low" else "medium",
	})
end

function AuditService.RecordData(self: any, player: any, op: string, outcome: string, detail: any?): string?
	if type(op) ~= "string" or op == "" or not OUTCOMES[outcome] then
		return self:_reject("Data", "data.op", "INVALID_ARG")
	end
	return self:Record({
		category = "Data",
		type = "data." .. cleanSegment(op, 40),
		actor = { kind = "system" },
		target = self:_target(player),
		action = string.sub(op, 1, 120),
		outcome = outcome,
		detail = detail,
		severity = if outcome == "failed" then "medium" else "info",
	})
end

-- ─── Consulta ───────────────────────────────────────────────────────────────

local function matches(record: any, filter: any): boolean
	if type(record) ~= "table" then
		return false
	end
	local meta = record.meta
	if filter.category ~= nil then
		if type(meta) ~= "table" or meta.categoria ~= filter.category then
			return false
		end
	end
	if filter.type ~= nil and record.rule ~= filter.type then
		return false
	end
	if filter.actorUid ~= nil and record.uid ~= filter.actorUid then
		return false
	end
	if filter.targetUid ~= nil then
		if type(meta) ~= "table" or meta.alvo ~= filter.targetUid then
			return false
		end
	end
	local timestamp = if isFinite(record.ts) then record.ts else 0
	if filter.from ~= nil and timestamp < filter.from then
		return false
	end
	if filter.to ~= nil and timestamp > filter.to then
		return false
	end
	return true
end

function AuditService._scan(self: any, filter: any, maxResults: number): ({ any }, number, boolean)
	local store = self._store
	local records: { any } = {}
	local scanned = 0
	local full = false
	local function push(record: any): ()
		scanned += 1
		if matches(record, filter) then
			table.insert(records, record)
			if #records >= maxResults then
				full = true
			end
		end
	end

	local dias = store:GetAsync("meta/dias")
	if dias ~= nil and (type(dias) ~= "table" or type(dias.dias) ~= "table") then
		return records, scanned, true -- estrutura lida corrompida: falha, nao ausencia
	end
	local days = if type(dias) == "table" and type(dias.dias) == "table" then dias.dias else {}
	for index = #days, 1, -1 do
		if full then
			break
		end
		local day = days[index]
		local dayEntry = store:GetAsync("dia/" .. tostring(day))
		if dayEntry == nil then
			return records, scanned, true
		end
		if type(dayEntry) ~= "table" or type(dayEntry.jobs) ~= "table" then
			return records, scanned, true
		end
		local jobs = dayEntry.jobs
		for _, job in jobs do
			if full then
				break
			end
			local session = store:GetAsync("ses/" .. tostring(job))
			if session == nil then
				return records, scanned, true
			end
			local lastPart = if type(session) == "table" and isFinite(session.ultimaParte) then math.floor(session.ultimaParte) else 1
			for part = lastPart, 1, -1 do
				if full then
					break
				end
				local partData = store:GetAsync("log/" .. tostring(job) .. "/" .. tostring(part))
				if partData == nil then
					return records, scanned, true
				end
				local registros = if type(partData) == "table" and type(partData.registros) == "table" then partData.registros else {}
				for recordIndex = #registros, 1, -1 do
					push(registros[recordIndex])
					if full then
						break
					end
				end
			end
		end
	end
	return records, scanned, false
end

function AuditService.Query(self: any, filter: QueryFilter?, limit: number?): (boolean, any)
	filter = filter or {}
	local requester = filter.requester
	if not self:_can(requester, "audit.read") then
		self:Record({
			category = "Permission",
			type = "audit.query.denied",
			actor = self:_actor(requester),
			target = { kind = "none" },
			action = "audit.read",
			outcome = "denied",
			severity = "low",
		})
		return false, "DENIED"
	end
	if self._store == nil then
		return false, "STORE_UNAVAILABLE"
	end
	if
		(filter.category ~= nil and not AUDIT_CATEGORIES[filter.category])
		or (filter.type ~= nil and type(filter.type) ~= "string")
		or (filter.actorUid ~= nil and not isUid(filter.actorUid))
		or (filter.targetUid ~= nil and not isUid(filter.targetUid))
		or (filter.from ~= nil and not isFinite(filter.from))
		or (filter.to ~= nil and not isFinite(filter.to))
	then
		return false, "INVALID_ARG"
	end

	local maxResults = DEFAULT_QUERY_LIMIT
	if isFinite(limit) and limit > 0 then
		maxResults = math.min(MAX_QUERY_LIMIT, math.floor(limit))
	end
	local records, scanned, scanFailed = self:_scan(filter, maxResults)
	if scanFailed then
		-- Handle do DataService devolve nil em falha de leitura; estrutura
		-- parcialmente ilegivel nao pode virar "lista vazia com sucesso" (N-06).
		return false, "STORE_UNAVAILABLE"
	end
	self._counters.queries += 1
	self:Record({
		category = "Admin",
		type = "audit.query",
		actor = self:_actor(requester),
		target = { kind = "none" },
		action = "audit.read",
		outcome = "allowed",
		detail = { results = #records, scanned = scanned },
		severity = "info",
	})
	return true, records
end

-- ─── Persistencia e privacidade ─────────────────────────────────────────────

function AuditService.Flush(self: any, timeout: number?): (number, string?)
	local started = self._clock()
	local written, err = self._log:Flush()
	self._counters.flushed += written
	if err ~= nil then
		self._counters.flushFailed += 1
		self:_emit("Audit.FlushFailed", { reason = "STORE", detail = tostring(err) })
		return written, err
	end
	if timeout ~= nil then
		local elapsed = self._clock() - started
		if elapsed > timeout then
			self:_emit("Audit.FlushFailed", { reason = "TIMEOUT", elapsed = elapsed })
			return written, "TIMEOUT"
		end
	end
	return written, nil
end

function AuditService.PurgeExpired(self: any, now: number?): number
	local removed = self._log:PurgeExpired(now)
	self._counters.purged += removed
	return removed
end

-- PR-06: sem ator nao apaga. Ator de sistema so com token explicito
-- (Deps.allowSystemErase) ou permissao `data.erase` do ator.
function AuditService.EraseUser(self: any, userId: number, actor: any?): (boolean, string?)
	if not isUid(userId) then
		return false, "INVALID_ARG"
	end
	local authorized = false
	if actor == nil then
		authorized = false
	elseif actor == "system" or (type(actor) == "table" and actor.kind == "system") then
		authorized = self._allowSystemErase == true
	else
		authorized = self:_can(actor, "data.erase")
	end
	if not authorized then
		self:Record({
			category = "Permission",
			type = "privacy.erase.denied",
			actor = self:_actor(actor),
			target = { kind = "player", uid = math.floor(userId) },
			action = "data.erase",
			outcome = "denied",
			severity = "medium",
		})
		return false, "DENIED"
	end
	if self._store == nil then
		return false, "STORE_UNAVAILABLE"
	end
	local summary, err = self._log:EraseUser(userId, {})
	if summary == nil then
		return false, "STORE_UNAVAILABLE"
	end
	self._counters.erased += 1
	self:Record({
		category = "Data",
		type = "privacy.erase",
		actor = self:_actor(actor),
		target = { kind = "player", uid = math.floor(userId) },
		action = "data.erase",
		outcome = "success",
		detail = { eventos = summary.eventos, casos = summary.casos },
		severity = "medium",
	})
	return true, nil
end

-- ─── Diagnostico ────────────────────────────────────────────────────────────

function AuditService.Stats(self: any): any
	local stats = self._log:Stats()
	local merged = table.clone(self._counters)
	for key, value in stats do
		merged[key] = value
	end
	return merged
end

function AuditService.PeekBuffer(self: any): { any }
	return self._log:PeekBuffer()
end

-- ─── Ciclo de vida ──────────────────────────────────────────────────────────

function AuditService.Start(self: any): ()
	self._started = true
end

function AuditService.Stop(self: any): ()
	if not self._started then
		return
	end
	self._started = false
	self:Flush()
end

-- Apenas para testes: recria a instancia unica do ACAuditLog.
function AuditService.Reset(self: any): ()
	self._log = self._logModule.New(self._logOptions)
	self._started = false
	self._counters = { recorded = 0, rejected = 0, flushed = 0, flushFailed = 0, queries = 0, purged = 0, erased = 0 }
end

return AuditService
