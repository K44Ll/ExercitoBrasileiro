--!strict
-- NotificationService: notificacoes autorais do servidor (toast + inbox).
--
-- Contrato (vault/14 - EB Evolution/01 - EB Core - Contratos.md, §7.6):
--   * Nunca aceita texto do jogador: template do servidor ou chamada do servidor.
--   * Dedupe por tag (mesma tag em 5 s substitui a anterior).
--   * Limite de 20/min por jogador; excedente vira 1 resumo a cada 30 s.
--   * Inbox persistido no namespace `notifications` (cap 50).
--   * Interface degradada: fica no inbox e e entregue no proximo join.
--
-- Modulo puro: InterfaceService, DataService e EventService sao injetados.

export type NotifySpec = {
	template: string?,
	title: string?,
	body: string?,
	severity: "info" | "success" | "warning" | "danger"?,
	channel: "toast" | "inbox" | "both"?,
	duration: number?,
	tag: string?,
	data: { [string]: string | number | boolean }?,
}

export type Template = {
	title: string,
	body: string,
	severity: string?,
}

export type Entry = {
	id: string,
	title: string,
	body: string,
	severity: string,
	channel: string,
	at: number,
	read: boolean,
}

export type Deps = {
	interface: any?, -- InterfaceService
	data: any?, -- DataService (Get/Update/IsLoaded)
	events: any?, -- EventService
	playerGuard: ((player: any) -> boolean)?,
	getPlayers: (() -> { any })?, -- plataforma: jogadores conectados
	clock: (() -> number)?,
	toastScreenId: string?,
	inboxHudId: string?,
	inboxCap: number?,
	dedupeSeconds: number?,
	rateLimit: { perMinute: number?, summarySeconds: number? }?,
	maxTitle: number?,
	maxBody: number?,
}

local NotificationService: any = {}
NotificationService.__index = NotificationService
NotificationService.Name = "NotificationService"
NotificationService.Dependencies = { "InterfaceService", "DataService", "EventService" }

NotificationService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	UNKNOWN_TEMPLATE = "UNKNOWN_TEMPLATE",
	RATE_LIMITED = "RATE_LIMITED",
	NOT_LOADED = "NOT_LOADED",
})

local SEVERITIES: { [string]: boolean } = {
	info = true,
	success = true,
	warning = true,
	danger = true,
}

local INBOX_NAMESPACE = "notifications"
local DEFAULT_TOAST_SCREEN = "Notification.Toast"
local DEFAULT_INBOX_HUD = "Notification.Inbox"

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
local defaultPlayerGuard = Types.isPlayer
local deepCopy = Types.deepCopy

-- Texto servidor: remove controles e corta no limite. Vazio vira nil.
local function sanitizeText(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	local cleaned = string.gsub(value, "[%z\1-\31\127]", "?")
	if #cleaned > maxLength then
		cleaned = string.sub(cleaned, 1, maxLength)
	end
	if cleaned == "" then
		return nil
	end
	return cleaned
end

local function interpolate(text: string, data: any): string
	return (string.gsub(text, "{([%w_]+)}", function(key: string): string
		local value = data[key]
		local valueType = type(value)
		if valueType == "string" or valueType == "number" or valueType == "boolean" then
			return tostring(value)
		end
		return "{" .. key .. "}"
	end))
end

-- ─── Construtor (Init) ───────────────────────────────────────────────────────

function NotificationService.new(deps: Deps?): any
	deps = deps or {}
	local rate = deps.rateLimit or {}
	return setmetatable({
		_interface = deps.interface,
		_data = deps.data,
		_events = deps.events,
		_playerGuard = deps.playerGuard or defaultPlayerGuard,
		_getPlayers = deps.getPlayers,
		_clock = deps.clock or os.clock,
		_toastScreenId = deps.toastScreenId or DEFAULT_TOAST_SCREEN,
		_inboxHudId = deps.inboxHudId or DEFAULT_INBOX_HUD,
		_inboxCap = deps.inboxCap or 50,
		_dedupeSeconds = deps.dedupeSeconds or 5,
		_ratePerMinute = rate.perMinute or 20,
		_summarySeconds = rate.summarySeconds or 30,
		_maxTitle = deps.maxTitle or 120,
		_maxBody = deps.maxBody or 512,
		_templates = {},
		_states = {},
		_started = false,
	}, NotificationService)
end

-- ─── Internos ───────────────────────────────────────────────────────────────

function NotificationService._log(self: any, message: string): ()
	print("[NotificationService] " .. message)
end

function NotificationService._emit(self: any, name: string, payload: any): ()
	local events = self._events
	if events ~= nil and type(events.Emit) == "function" then
		events:Emit(name, payload)
	end
end

function NotificationService._userId(self: any, player: any): number
	local uid = player.UserId
	if isFinite(uid) then
		return math.floor(uid)
	end
	return 0
end

function NotificationService._dataLoaded(self: any, player: any): boolean
	local data = self._data
	if data == nil then
		return true -- sem persistencia (testes/staging): inbox em memoria
	end
	local ok, loaded = pcall(function()
		return data:IsLoaded(player)
	end)
	if not ok then
		self:_log("falha ao consultar IsLoaded: " .. tostring(loaded))
		return false
	end
	return loaded == true
end

local function sanitizeEntry(entry: any): any?
	if type(entry) ~= "table" or type(entry.id) ~= "string" or entry.id == "" then
		return nil
	end
	return {
		id = entry.id,
		title = if type(entry.title) == "string" then entry.title else "",
		body = if type(entry.body) == "string" then entry.body else "",
		severity = if type(entry.severity) == "string" then entry.severity else "info",
		channel = if type(entry.channel) == "string" then entry.channel else "inbox",
		at = if isFinite(entry.at) then entry.at else 0,
		read = entry.read == true,
	}
end

-- Carrega o inbox persistido quando o perfil fica disponivel (uma vez).
-- Funde com o que ja existe em memoria, aplica o cap e recalcula o nao lido.
function NotificationService._mergeInbox(self: any, player: any, state: any): ()
	local data = self._data
	if data == nil or state.profileLoaded or not self:_dataLoaded(player) then
		return
	end
	local ok, persisted = pcall(function()
		return data:Get(player, INBOX_NAMESPACE)
	end)
	if not ok then
		self:_log("falha ao carregar inbox: " .. tostring(persisted))
		return
	end
	-- So marca carregado apos leitura bem-sucedida: falha transitoria re-tenta (N-04).
	state.profileLoaded = true
	if type(persisted) ~= "table" then
		return
	end

	local merged = {}
	local function accept(entry: any): ()
		local safe = sanitizeEntry(entry)
		if safe == nil then
			return
		end
		for index = #merged, 1, -1 do
			if merged[index].id == safe.id then
				table.remove(merged, index)
			end
		end
		table.insert(merged, safe)
	end
	for _, entry in persisted do
		accept(entry)
	end
	-- Entradas criadas antes do perfil carregar sao mais novas que as persistidas.
	for _, entry in state.inbox do
		accept(entry)
	end
	while #merged > self._inboxCap do
		table.remove(merged, 1)
	end
	state.inbox = merged
	state.unread = 0
	for _, entry in merged do
		if entry.read ~= true then
			state.unread += 1
		end
	end
end

-- Persiste o inbox. `flush` grava agora (Release/BindToClose); senao adia.
function NotificationService._persist(self: any, player: any, flush: boolean?): boolean
	local data = self._data
	local state = self._states[player]
	if data == nil or state == nil or not self:_dataLoaded(player) then
		return false
	end
	local snapshot = deepCopy(state.inbox)
	local ok, saved, code = pcall(function()
		return data:Update(player, INBOX_NAMESPACE, function(_old: any): any
			return snapshot
		end, { flush = flush == true })
	end)
	if not ok then
		self:_log("falha ao persistir inbox: " .. tostring(saved))
		self:_emit("Notification.PersistFailed", { reason = tostring(saved) })
		return false
	end
	if saved == false then
		self:_log("inbox nao persistido: " .. tostring(code))
		self:_emit("Notification.PersistFailed", { reason = tostring(code) })
		return false
	end
	return true
end

-- Estado por jogador; carrega o inbox persistido assim que o perfil carregar.
function NotificationService._stateFor(self: any, player: any): any
	local state = self._states[player]
	if state == nil then
		state = {
			inbox = {},
			times = {},
			suppressed = 0,
			lastSummaryAt = 0,
			dedupe = {},
			sequence = 0,
			unread = 0,
			profileLoaded = false,
		}
		self._states[player] = state
	end
	self:_mergeInbox(player, state)
	return state
end

function NotificationService._updateHud(self: any, player: any, state: any): ()
	local interface = self._interface
	if interface == nil then
		return
	end
	local ok, err = pcall(function()
		interface:SetHudState(player, self._inboxHudId, { unread = state.unread, total = #state.inbox })
	end)
	if not ok then
		self:_log("falha ao atualizar HUD do inbox: " .. tostring(err))
	end
end

function NotificationService._toast(self: any, player: any, entry: any, duration: number?): boolean
	local interface = self._interface
	if interface == nil then
		self:_emit("Notification.Failed", { id = entry.id, reason = "NO_INTERFACE" })
		return false
	end
	local payload = {
		id = entry.id,
		title = entry.title,
		body = entry.body,
		severity = entry.severity,
	}
	if isFinite(duration) and duration > 0 then
		payload.duration = math.min(duration, 30)
	end
	local ok, reason = interface:Open(player, self._toastScreenId, payload)
	if not ok then
		local hudOk = interface:SetHudState(player, self._toastScreenId, payload)
		if not hudOk then
			self:_emit("Notification.Failed", { id = entry.id, reason = tostring(reason) })
			return false
		end
	end
	self:_emit("Notification.Delivered", { id = entry.id, channel = entry.channel })
	return true
end

function NotificationService._resolve(self: any, spec: any): (string?, string?, string, string?)
	local severity = spec.severity or "info"
	if not SEVERITIES[severity] then
		return nil, nil, "info", "INVALID_ARG"
	end
	local data = if type(spec.data) == "table" then spec.data else {}
	local title: string? = nil
	local body: string? = nil
	if spec.template ~= nil then
		if type(spec.template) ~= "string" then
			return nil, nil, severity, "INVALID_ARG"
		end
		local template = self._templates[spec.template]
		if template == nil then
			return nil, nil, severity, "UNKNOWN_TEMPLATE"
		end
		title = sanitizeText(interpolate(template.title, data), self._maxTitle)
		body = sanitizeText(interpolate(template.body, data), self._maxBody) or ""
		if spec.severity == nil then
			severity = template.severity or "info"
		end
	else
		title = sanitizeText(spec.title, self._maxTitle)
		body = sanitizeText(spec.body or "", self._maxBody) or ""
	end
	if title == nil then
		return nil, nil, severity, "INVALID_ARG"
	end
	return title, body, severity, nil
end

-- ─── API publica ────────────────────────────────────────────────────────────

function NotificationService.RegisterTemplate(self: any, key: string, template: Template): (boolean, string?)
	if type(key) ~= "string" or key == "" or #key > 64 then
		return false, "INVALID_ARG"
	end
	if type(template) ~= "table" then
		return false, "INVALID_ARG"
	end
	local title = sanitizeText(template.title, self._maxTitle)
	local body = sanitizeText(template.body, self._maxBody)
	if title == nil or body == nil then
		return false, "INVALID_ARG"
	end
	local severity = template.severity or "info"
	if not SEVERITIES[severity] then
		return false, "INVALID_ARG"
	end
	self._templates[key] = { title = title, body = body, severity = severity }
	return true, nil
end

function NotificationService.Notify(self: any, player: any, spec: NotifySpec): (boolean, string?)
	if not self._playerGuard(player) then
		return false, "INVALID_ARG"
	end
	if type(spec) ~= "table" then
		return false, "INVALID_ARG"
	end

	local title, body, severity, resolveCode = self:_resolve(spec)
	if title == nil then
		return false, resolveCode or "INVALID_ARG"
	end

	local channel = spec.channel or "toast"
	if channel ~= "toast" and channel ~= "inbox" and channel ~= "both" then
		return false, "INVALID_ARG"
	end

	local state = self:_stateFor(player)
	local now = self._clock()

	-- Janela de 60 s.
	for index = #state.times, 1, -1 do
		if now - state.times[index] > 60 then
			table.remove(state.times, index)
		end
	end
	if #state.times >= self._ratePerMinute then
		state.suppressed += 1
		if now - state.lastSummaryAt >= self._summarySeconds then
			state.lastSummaryAt = now
			local suppressed = state.suppressed
			state.suppressed = 0
			state.sequence += 1
			local summary = {
				id = string.format("ntf-%d-%06d", self:_userId(player), state.sequence),
				title = "Notificacoes",
				body = string.format("%d notificacoes suprimidas", suppressed),
				severity = "warning",
				channel = "toast",
				at = now,
				read = false,
			}
			self:_toast(player, summary, nil)
			return true, nil
		end
		return false, "RATE_LIMITED"
	end
	table.insert(state.times, now)

	-- Dedupe por tag: mesma tag em 5 s reutiliza o id.
	local id: string? = nil
	local tag = spec.tag
	for existingTag, entry in state.dedupe do
		if now - entry.at > self._dedupeSeconds then
			state.dedupe[existingTag] = nil
		end
	end
	if type(tag) == "string" and tag ~= "" then
		local existing = state.dedupe[tag]
		if existing ~= nil then
			id = existing.id
			existing.at = now
		end
	end
	if id == nil then
		state.sequence += 1
		id = string.format("ntf-%d-%06d", self:_userId(player), state.sequence)
		if type(tag) == "string" and tag ~= "" then
			state.dedupe[tag] = { id = id, at = now }
		end
	end

	local entry = {
		id = id,
		title = title,
		body = body,
		severity = severity,
		channel = channel,
		at = now,
		read = false,
	}

	local wantsInbox = channel == "inbox" or channel == "both"
	if wantsInbox then
		if not self:_dataLoaded(player) then
			return false, "NOT_LOADED"
		end
		for index = #state.inbox, 1, -1 do
			if state.inbox[index].id == id then
				if state.inbox[index].read ~= true then
					state.unread = math.max(0, state.unread - 1)
				end
				table.remove(state.inbox, index)
			end
		end
		table.insert(state.inbox, entry)
		state.unread += 1
		while #state.inbox > self._inboxCap do
			local removed = table.remove(state.inbox, 1)
			if removed ~= nil and removed.read ~= true then
				state.unread = math.max(0, state.unread - 1)
			end
		end
		self:_persist(player)
	end

	if channel == "toast" or channel == "both" then
		self:_toast(player, entry, spec.duration)
	end
	if wantsInbox then
		self:_updateHud(player, state)
	end
	return true, nil
end

function NotificationService.NotifyAll(self: any, spec: NotifySpec, players: { any }?): number
	local list: { any } = {}
	if players ~= nil then
		list = players
	elseif type(self._getPlayers) == "function" then
		local ok, result = pcall(self._getPlayers)
		if ok and type(result) == "table" then
			list = result
		elseif not ok then
			self:_log("getPlayers falhou: " .. tostring(result))
		end
	else
		for player in self._states do
			table.insert(list, player)
		end
	end
	local delivered = 0
	for _, player in list do
		if self:Notify(player, spec) then
			delivered += 1
		end
	end
	return delivered
end

function NotificationService.GetInbox(self: any, player: any): { Entry }
	if not self._playerGuard(player) then
		return {}
	end
	local state = self:_stateFor(player)
	return deepCopy(state.inbox)
end

function NotificationService.MarkRead(self: any, player: any, id: string): boolean
	if not self._playerGuard(player) then
		return false
	end
	local state = self:_stateFor(player)
	for _, entry in state.inbox do
		if entry.id == id then
			if entry.read ~= true then
				entry.read = true
				state.unread = math.max(0, state.unread - 1)
				self:_persist(player)
				self:_updateHud(player, state)
				self:_emit("Notification.Read", { id = id })
			end
			return true
		end
	end
	return false
end

function NotificationService.Dismiss(self: any, player: any, id: string): boolean
	if not self._playerGuard(player) then
		return false
	end
	local state = self:_stateFor(player)
	for index = #state.inbox, 1, -1 do
		local entry = state.inbox[index]
		if entry.id == id then
			if entry.read ~= true then
				state.unread = math.max(0, state.unread - 1)
			end
			table.remove(state.inbox, index)
			self:_persist(player)
			self:_updateHud(player, state)
			return true
		end
	end
	return false
end

-- Registra o jogador sem notificar (util no PlayerAdded).
function NotificationService.Track(self: any, player: any): boolean
	if not self._playerGuard(player) then
		return false
	end
	self:_stateFor(player)
	return true
end

-- Cede quando ha persistencia: grava o inbox pendente antes de esquecer o jogador.
function NotificationService.Release(self: any, player: any): ()
	if self._states[player] == nil then
		return
	end
	self:_persist(player, true)
	self._states[player] = nil
end

-- ─── Ciclo de vida ──────────────────────────────────────────────────────────

function NotificationService.Start(self: any): ()
	self._started = true
end

function NotificationService.Stop(self: any): ()
	self._started = false
end

-- Apenas para testes.
function NotificationService.Reset(self: any): ()
	self._templates = {}
	self._states = {}
	self._started = false
end

return NotificationService
