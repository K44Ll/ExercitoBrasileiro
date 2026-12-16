--!strict
-- ACReviewQueue: fila de casos do anti-cheat com maquina de estados.
-- Puro: sem servicos do Roblox; a persistencia vem de um adaptador injetado.
-- Toda mutacao passa por UpdateAsync com compare-and-set pelo campo `ver`.
--
-- Estados: aberto -> confirmado | falso_positivo
--          confirmado -> aplicado -> revertido
--          aberto/confirmado -> arquivado; aberto -> merged
--
-- A execucao de punicoes (BanAsync) NAO mora aqui: o executor do bootstrap
-- valida com CanApply, executa e so entao chama Apply com a referencia.

export type Store = {
	GetAsync: (self: Store, key: string) -> any,
	UpdateAsync: (self: Store, key: string, transform: (any) -> any) -> any,
	RemoveAsync: (self: Store, key: string) -> any,
}

export type Options = {
	store: Store?,
	clock: (() -> number)?,
	bus: any?,
	metrics: any?,
	config: { [string]: any }?,
}

local SCHEMA_VERSION = 1

local STATES: { [string]: { [string]: boolean } } = {
	aberto = { confirmado = true, falso_positivo = true, arquivado = true, merged = true },
	confirmado = { aplicado = true, falso_positivo = true, arquivado = true },
	aplicado = { revertido = true },
	falso_positivo = {},
	revertido = {},
	arquivado = {},
	merged = {},
}

local ACTIONS: { [string]: boolean } = {
	nenhuma = true,
	aviso = true,
	restricao = true,
	kick = true,
	ban_temp = true,
	ban_perm = true,
}

local SEVERITY_RANK: { [string]: number } = {
	info = 0,
	low = 1,
	medium = 2,
	high = 3,
	critical = 4,
}

local DEFAULT_CONFIG = {
	mergeWindowSeconds = 600,
	maxOpenPerPlayer = 2,
	claimTtlSeconds = 300,
	retentionDays = 180,
	archiveDays = 30,
	duploControlePermaban = true,
	maxNoteLength = 500,
	maxDecisions = 200,
	maxIndexSize = 500,
	banMinSeconds = 60,
	banMaxSeconds = 31536000,
}

local ACReviewQueue: any = {}
ACReviewQueue.__index = ACReviewQueue

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isId(value: any): boolean
	return type(value) == "string" and #value <= 20 and string.match(value, "^C%w+$") ~= nil
end

local function isAdminId(value: any): boolean
	return isFinite(value) and value >= 0 and value == math.floor(value)
end

-- Texto livre de admin: sem controles, UTF-8 valido e truncado em seguranca.
local function sanitizeText(text: any, maxLength: number): string?
	if text == nil then
		return nil
	end
	if type(text) ~= "string" then
		return nil
	end
	local cleaned = string.gsub(text, "[%z\1-\31\127]", " ")
	if utf8.len(cleaned) == nil then
		return nil
	end
	if #cleaned > maxLength then
		local cut = maxLength
		while cut > 0 and utf8.len(string.sub(cleaned, 1, cut)) == nil do
			cut -= 1
		end
		cleaned = string.sub(cleaned, 1, cut) .. "..."
	end
	return cleaned
end

local function computePriority(severity: any, score: any, eventCount: any): number
	local rank = SEVERITY_RANK[severity] or 1
	local safeScore = if isFinite(score) then math.clamp(math.floor(score), 0, 100) else 0
	local safeCount = if isFinite(eventCount) then math.min(math.floor(eventCount), 999) else 0
	return rank * 1000000 + safeScore * 1000 + safeCount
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

-- ─── Construtor ──────────────────────────────────────────────────────────────

function ACReviewQueue.New(options: any): any
	options = options or {}
	local config = table.clone(DEFAULT_CONFIG)
	for key, value in options.config or {} do
		if DEFAULT_CONFIG[key] ~= nil then
			config[key] = value
		end
	end
	return setmetatable({
		_store = options.store or ACReviewQueue.NewMemoryStore(),
		_clock = options.clock or os.time,
		_bus = options.bus,
		_metrics = options.metrics,
		_config = config,
	}, ACReviewQueue)
end

-- Adaptador minimo em memoria (testes/Studio); o bootstrap injeta o DataStore.
function ACReviewQueue.NewMemoryStore(): any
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

-- ─── Metricas e barramento (opcionais, injetados) ───────────────────────────

function ACReviewQueue._metric(self: any, name: string, amount: number?): ()
	local metrics = self._metrics
	if metrics and type(metrics.Increment) == "function" then
		metrics:Increment(name, amount)
	end
end

function ACReviewQueue._gauge(self: any, name: string, value: number): ()
	local metrics = self._metrics
	if metrics and type(metrics.Gauge) == "function" then
		metrics:Gauge(name, value)
	end
end

function ACReviewQueue._observe(self: any, name: string, value: number): ()
	local metrics = self._metrics
	if metrics and type(metrics.Observe) == "function" then
		metrics:Observe(name, value)
	end
end

function ACReviewQueue._publish(self: any, eventType: string, caseId: string, status: string): ()
	local bus = self._bus
	if bus and type(bus.Publish) == "function" then
		bus:Publish({ category = "Case", type = eventType, caseId = caseId, status = status })
	end
end

-- ─── Leitura/escrita com CAS ─────────────────────────────────────────────────

function ACReviewQueue.Get(self: any, caseId: string): any
	if not isId(caseId) then
		return nil
	end
	return self._store:GetAsync("case/" .. caseId)
end

-- Aplica uma transformacao com CAS: transform recebe o registro atual e
-- devolve o novo (ou nil para abortar). `ver` sempre incrementa.
function ACReviewQueue._update(self: any, caseId: string, transform: any, expectedVersion: number?): any
	local now = self._clock()
	local result = self._store:UpdateAsync("case/" .. caseId, function(old: any): any
		if old ~= nil and type(old) ~= "table" then
			return nil
		end
		if expectedVersion ~= nil then
			if old == nil or old.ver ~= expectedVersion then
				return nil
			end
		end
		local new = transform(old)
		if new == nil then
			return nil
		end
		new.ver = (if old then old.ver or 0 else 0) + 1
		new.atualizado = now
		return new
	end)
	return result
end

function ACReviewQueue._indexAdd(self: any, status: string, caseId: string): ()
	self._store:UpdateAsync("idx/" .. status, function(old: any): any
		old = old or { v = 0, ids = {} }
		if table.find(old.ids, caseId) then
			return old
		end
		table.insert(old.ids, caseId)
		while #old.ids > self._config.maxIndexSize do
			table.remove(old.ids, 1)
		end
		old.v += 1
		return old
	end)
end

function ACReviewQueue._indexRemove(self: any, status: string, caseId: string): ()
	self._store:UpdateAsync("idx/" .. status, function(old: any): any
		old = old or { v = 0, ids = {} }
		local index = table.find(old.ids, caseId)
		if index then
			table.remove(old.ids, index)
			old.v += 1
		end
		return old
	end)
end

function ACReviewQueue._userAdd(self: any, userId: number, caseId: string): ()
	self._store:UpdateAsync("u/" .. tostring(userId), function(old: any): any
		old = old or { v = 0, ids = {} }
		if not table.find(old.ids, caseId) then
			table.insert(old.ids, caseId)
			while #old.ids > 20 do
				table.remove(old.ids, 1)
			end
		end
		old.v += 1
		return old
	end)
end

function ACReviewQueue._userCases(self: any, userId: number): { any }
	local index = self._store:GetAsync("u/" .. tostring(userId))
	local cases = {}
	for _, caseId in (type(index) == "table" and index.ids) or {} do
		local record = self:Get(caseId)
		if record then
			table.insert(cases, record)
		end
	end
	return cases
end

-- ─── Abertura e merge ───────────────────────────────────────────────────────

function ACReviewQueue.Open(self: any, spec: any): (string?, string?)
	if type(spec) ~= "table" then
		return nil, "spec invalida"
	end
	if not isFinite(spec.uid) or spec.uid < 0 or spec.uid ~= math.floor(spec.uid) then
		return nil, "uid invalido"
	end
	if spec.regras ~= nil and type(spec.regras) ~= "table" then
		return nil, "regras invalidas"
	end

	local now = self._clock()
	local regras: { string } = {}
	for _, rule in spec.regras or {} do
		if type(rule) == "string" and #rule <= 80 then
			table.insert(regras, rule)
		end
	end
	local eventos: { string } = {}
	for _, id in spec.eventos or {} do
		if type(id) == "string" and #id <= 40 then
			table.insert(eventos, id)
		end
	end

	-- Merge: mesmo jogador, caso aberto, regra em comum e dentro da janela.
	for _, existing in self:_userCases(spec.uid) do
		if existing.status == "aberto" and (now - existing.criado) <= self._config.mergeWindowSeconds then
			local overlap = false
			for _, rule in regras do
				if table.find(existing.regras, rule) then
					overlap = true
					break
				end
			end
			if overlap or #regras == 0 or #existing.regras == 0 then
				local merged = self:_update(existing.id, function(old: any): any
					if not old or old.status ~= "aberto" then
						return nil
					end
					for _, id in eventos do
						table.insert(old.eventos, id)
					end
					old.resumo.nEventos = #old.eventos
					old.resumo.score = math.max(old.resumo.score or 0, if isFinite(spec.score) then spec.score else 0)
					old.prioridade = computePriority(spec.severidade or old.severidade, old.resumo.score, old.resumo.nEventos)
					return old
				end)
				if merged then
					self:_metric("case.merged")
					self:_publish("merged", existing.id, "aberto")
					return existing.id, nil
				end
			end
		end
	end

	local openCount = 0
	for _, existing in self:_userCases(spec.uid) do
		if existing.status == "aberto" or existing.status == "confirmado" then
			openCount += 1
		end
	end
	if openCount >= self._config.maxOpenPerPlayer then
		return nil, "limite de casos abertos por jogador"
	end

	local sequence = self._store:UpdateAsync("meta/caseSeq", function(old: any): any
		old = old or { v = 0 }
		old.v += 1
		return old
	end)
	if type(sequence) ~= "table" then
		return nil, "fila de sequencia indisponivel"
	end
	local caseId = string.format("C%s%04d", tostring(os.date("!%Y%m%d", now)), sequence.v)

	local record = {
		v = SCHEMA_VERSION,
		id = caseId,
		status = "aberto",
		ver = 0,
		criado = now,
		atualizado = now,
		alvo = { uid = spec.uid, nome = sanitizeText(spec.nome, 20) or "?" },
		severidade = if type(spec.severidade) == "string" then spec.severidade else "medium",
		prioridade = computePriority(spec.severidade, spec.score, #eventos),
		regras = regras,
		eventos = eventos,
		resumo = {
			score = if isFinite(spec.score) then spec.score else 0,
			nEventos = #eventos,
			janela = if isFinite(spec.janela) then spec.janela else 0,
		},
		decisoes = {},
		acao = nil,
		claim = nil,
		mergeInto = nil,
	}

	local created = self:_update(caseId, function(old: any): any
		if old ~= nil then
			return nil
		end
		return record
	end)
	if not created then
		return nil, "colisao de id"
	end

	self:_indexAdd("aberto", caseId)
	self:_userAdd(spec.uid, caseId)
	self:_metric("case.opened")
	self:_gauge("case.fila", #(self:List("aberto", self._config.maxIndexSize)))
	self:_publish("opened", caseId, "aberto")
	return caseId, nil
end

-- ─── Claim (lock com expiracao) ─────────────────────────────────────────────

function ACReviewQueue.Claim(self: any, caseId: string, adminId: number, ttl: number?): (boolean, string?)
	if not isAdminId(adminId) then
		return false, "admin invalido"
	end
	local now = self._clock()
	local ttlSeconds = if isFinite(ttl) and ttl > 0 then ttl else self._config.claimTtlSeconds
	local result = self:_update(caseId, function(old: any): any
		if not old or (old.status ~= "aberto" and old.status ~= "confirmado") then
			return nil
		end
		local claim = old.claim
		if claim and claim.expira > now and claim.admin ~= adminId then
			return nil
		end
		old.claim = { admin = adminId, expira = now + ttlSeconds }
		return old
	end)
	if not result then
		return false, "caso indisponivel ou com claim de outro admin"
	end
	return true, nil
end

function ACReviewQueue.Release(self: any, caseId: string, adminId: number): boolean
	local result = self:_update(caseId, function(old: any): any
		if not old or not old.claim or old.claim.admin ~= adminId then
			return nil
		end
		old.claim = nil
		return old
	end)
	return result ~= nil
end

-- ─── Decisao ────────────────────────────────────────────────────────────────

function ACReviewQueue.Decide(self: any, caseId: string, adminId: number, verdict: string, note: any?, expectedVersion: number?): (boolean, string?)
	if not isAdminId(adminId) then
		return false, "admin invalido"
	end
	if verdict ~= "confirmado" and verdict ~= "falso_positivo" then
		return false, "veredito invalido"
	end
	local now = self._clock()
	local previous: string? = nil
	local result = self:_update(caseId, function(old: any): any
		if not old then
			return nil
		end
		if old.claim and old.claim.expira > now and old.claim.admin ~= adminId then
			return nil
		end
		if not STATES[old.status] or not STATES[old.status][verdict] then
			return nil
		end
		previous = old.status
		old.status = verdict
		old.claim = nil
		table.insert(old.decisoes, {
			admin = adminId,
			acao = if verdict == "confirmado" then "confirmar" else "falso_positivo",
			nota = sanitizeText(note, self._config.maxNoteLength),
			ts = now,
		})
		while #old.decisoes > self._config.maxDecisions do
			table.remove(old.decisoes, 1)
		end
		return old
	end, expectedVersion)
	if not result then
		return false, "transicao recusada (estado, versao ou claim)"
	end
	if previous then
		self:_indexRemove(previous, caseId)
	end
	self:_indexAdd(verdict, caseId)
	self:_metric("case." .. verdict)
	self:_observe("case.decision_seconds", math.max(0, now - (result.criado or now)))
	self:_gauge("case.fila", #(self:List("aberto", self._config.maxIndexSize)))
	self:_publish("decision", caseId, verdict)
	return true, nil
end

-- ─── Aplicacao de acao ─────────────────────────────────────────────────────

-- Validacao sem mutacao; o executor chama antes de BanAsync/Kick.
function ACReviewQueue.CanApply(self: any, caseId: string, adminId: number, action: any): (boolean, string?)
	if not isAdminId(adminId) then
		return false, "admin invalido"
	end
	local record = self:Get(caseId)
	if not record then
		return false, "caso inexistente"
	end
	if record.status ~= "confirmado" then
		return false, "caso nao esta confirmado"
	end
	local now = self._clock()
	if record.claim and record.claim.expira > now and record.claim.admin ~= adminId then
		return false, "claim de outro admin"
	end
	if type(action) ~= "table" or not ACTIONS[action.tipo] then
		return false, "acao invalida"
	end
	if action.tipo == "ban_temp" then
		if not isFinite(action.duracao) or action.duracao < self._config.banMinSeconds or action.duracao > self._config.banMaxSeconds then
			return false, "duracao de ban invalida"
		end
	elseif action.tipo == "ban_perm" then
		if action.duracao ~= nil then
			return false, "ban permanente nao tem duracao"
		end
		if self._config.duploControlePermaban then
			local otherApprover = false
			for _, decision in record.decisoes do
				if decision.acao == "confirmar" and decision.admin ~= adminId then
					otherApprover = true
					break
				end
			end
			if not otherApprover then
				return false, "ban permanente exige segundo aprovador"
			end
		end
	end
	return true, nil
end

function ACReviewQueue.Apply(self: any, caseId: string, adminId: number, action: any, reference: string?, expectedVersion: number?): (boolean, string?)
	local allowed, reason = self:CanApply(caseId, adminId, action)
	if not allowed then
		return false, reason
	end
	local ref = sanitizeText(reference, 80)
	local now = self._clock()
	local result = self:_update(caseId, function(old: any): any
		if not old or old.status ~= "confirmado" then
			return nil
		end
		old.status = "aplicado"
		old.claim = nil
		old.acao = {
			tipo = action.tipo,
			duracao = action.duracao,
			ref = ref,
			aplicada = now,
			revertida = nil,
		}
		table.insert(old.decisoes, {
			admin = adminId,
			acao = "aplicar:" .. action.tipo,
			nota = sanitizeText(action.motivo, self._config.maxNoteLength),
			ts = now,
		})
		return old
	end, expectedVersion)
	if not result then
		return false, "transicao recusada (estado, versao ou claim)"
	end
	self:_indexRemove("confirmado", caseId)
	self:_indexAdd("aplicado", caseId)
	self:_metric("case.aplicado")
	self:_publish("applied", caseId, "aplicado")
	return true, nil
end

function ACReviewQueue.Revert(self: any, caseId: string, adminId: number, note: any?, expectedVersion: number?): (boolean, string?)
	if not isAdminId(adminId) then
		return false, "admin invalido"
	end
	local now = self._clock()
	local result = self:_update(caseId, function(old: any): any
		if not old or old.status ~= "aplicado" then
			return nil
		end
		old.status = "revertido"
		if old.acao then
			old.acao.revertida = now
		end
		table.insert(old.decisoes, {
			admin = adminId,
			acao = "reverter",
			nota = sanitizeText(note, self._config.maxNoteLength),
			ts = now,
		})
		return old
	end, expectedVersion)
	if not result then
		return false, "transicao recusada (estado ou versao)"
	end
	self:_indexRemove("aplicado", caseId)
	self:_indexAdd("revertido", caseId)
	self:_metric("case.revertido")
	self:_publish("reverted", caseId, "revertido")
	return true, nil
end

-- ─── Notas, arquivamento e merge ─────────────────────────────────────────────

function ACReviewQueue.AddNote(self: any, caseId: string, adminId: number, text: any): (boolean, string?)
	if not isAdminId(adminId) then
		return false, "admin invalido"
	end
	local note = sanitizeText(text, self._config.maxNoteLength)
	if note == nil or note == "" then
		return false, "nota invalida"
	end
	local result = self:_update(caseId, function(old: any): any
		if not old then
			return nil
		end
		table.insert(old.decisoes, { admin = adminId, acao = "nota", nota = note, ts = self._clock() })
		while #old.decisoes > self._config.maxDecisions do
			table.remove(old.decisoes, 1)
		end
		return old
	end)
	return result ~= nil, if result then nil else "caso inexistente"
end

function ACReviewQueue.Archive(self: any, caseId: string, reason: any?): boolean
	local previous: string? = nil
	local result = self:_update(caseId, function(old: any): any
		if not old or (old.status ~= "aberto" and old.status ~= "confirmado") then
			return nil
		end
		previous = old.status
		old.status = "arquivado"
		old.claim = nil
		table.insert(old.decisoes, {
			admin = 0,
			acao = "arquivar",
			nota = sanitizeText(reason, self._config.maxNoteLength) or "expirado",
			ts = self._clock(),
		})
		return old
	end)
	if not result then
		return false
	end
	if previous then
		self:_indexRemove(previous, caseId)
	end
	self:_indexAdd("arquivado", caseId)
	self:_metric("case.arquivado")
	return true
end

function ACReviewQueue.Merge(self: any, caseId: string, intoCaseId: string, adminId: number?): (boolean, string?)
	if not isId(intoCaseId) or caseId == intoCaseId then
		return false, "caso de destino invalido"
	end
	local target = self:Get(intoCaseId)
	if not target then
		return false, "caso de destino inexistente"
	end
	local result = self:_update(caseId, function(old: any): any
		if not old or old.status ~= "aberto" then
			return nil
		end
		old.status = "merged"
		old.mergeInto = intoCaseId
		table.insert(old.decisoes, {
			admin = if isAdminId(adminId) then adminId else 0,
			acao = "merge",
			nota = intoCaseId,
			ts = self._clock(),
		})
		return old
	end)
	if not result then
		return false, "merge recusado"
	end
	self:_indexRemove("aberto", caseId)
	self:_indexAdd("merged", caseId)
	self:_metric("case.merged")
	return true, nil
end

-- ─── Consulta ───────────────────────────────────────────────────────────────

function ACReviewQueue.List(self: any, status: string?, limit: number?): { any }
	status = status or "aberto"
	local index = self._store:GetAsync("idx/" .. status)
	local out = {}
	for _, caseId in (type(index) == "table" and index.ids) or {} do
		local record = self:Get(caseId)
		if record and record.status == status then
			table.insert(out, record)
		end
	end
	table.sort(out, function(a, b)
		if a.prioridade ~= b.prioridade then
			return a.prioridade > b.prioridade
		end
		return a.criado < b.criado
	end)
	if isFinite(limit) and #out > limit then
		local trimmed = {}
		for index = 1, limit do
			trimmed[index] = out[index]
		end
		return trimmed
	end
	return out
end

function ACReviewQueue.CountOpen(self: any): number
	return #self:List("aberto", self._config.maxIndexSize)
end

-- ─── Retencao e RTBF ────────────────────────────────────────────────────────

-- Expira casos abertos antigos e apaga casos terminais fora da retencao.
function ACReviewQueue.PurgeClosed(self: any, now: number?): number
	now = now or self._clock()
	local removed = 0

	for _, caseId in (self:List("aberto", self._config.maxIndexSize)) do
		if (now - (caseId.criado or now)) > self._config.archiveDays * 86400 then
			self:Archive(caseId.id, "expirado sem revisao")
		end
	end

	for _, status in { "arquivado", "merged", "falso_positivo", "revertido" } do
		local removedSet: { [string]: boolean } = {}
		local index = self._store:GetAsync("idx/" .. status)
		for _, caseId in (type(index) == "table" and index.ids) or {} do
			local record = self:Get(caseId)
			if record == nil or (now - (record.atualizado or now)) > self._config.retentionDays * 86400 then
				if record ~= nil then
					self._store:RemoveAsync("case/" .. caseId)
				end
				removedSet[caseId] = true
				removed += 1
			end
		end
		if next(removedSet) ~= nil then
			self._store:UpdateAsync("idx/" .. status, function(old: any): any
				old = old or { v = 0, ids = {} }
				local kept = {}
				for _, caseId in old.ids do
					if not removedSet[caseId] then
						table.insert(kept, caseId)
					end
				end
				old.ids = kept
				old.v += 1
				return old
			end)
		end
	end
	return removed
end

-- RTBF: remove dados pessoais do caso preservando veredito agregado.
function ACReviewQueue.RedactForErasure(self: any, caseId: string, uidHash: string?): boolean
	local result = self:_update(caseId, function(old: any): any
		if not old then
			return nil
		end
		old.alvo = { uid = 0, uidHash = uidHash, nome = "[redigido]" }
		old.eventos = {}
		old.resumo = { score = old.resumo and old.resumo.score or 0, nEventos = 0, janela = 0 }
		for _, decision in old.decisoes do
			if decision.nota ~= nil then
				decision.nota = "[redigido]"
			end
		end
		old.redigido = true
		return old
	end)
	return result ~= nil
end

return ACReviewQueue
