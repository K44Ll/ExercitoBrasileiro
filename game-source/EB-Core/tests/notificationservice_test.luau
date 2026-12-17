-- Testes do NotificationService (contrato NOT-01..05) - revisao pos code review.
local Harness = require("./testkit_farias")
local NotificationService = require("../src/NotificationService")

local H = Harness.new("Notify")

local function newClock()
	local state = { now = 0 }
	return function()
		return state.now
	end, function(seconds)
		state.now += seconds
	end
end

local function newInterface()
	local api = { opened = {}, huds = {}, failNext = false, failHud = false }
	function api:Open(player, screenId, payload)
		if self.failNext then
			self.failNext = false
			return false, "UNKNOWN_SCREEN"
		end
		table.insert(self.opened, { player = player, screenId = screenId, payload = payload })
		return true, nil
	end
	function api:SetHudState(player, hudId, state)
		if self.failHud then
			return false, "UNKNOWN_HUD"
		end
		self.huds[hudId] = state
		return true, nil
	end
	return api
end

local function newData()
	local api = { profiles = {}, updates = {}, failNextGet = false }
	function api:IsLoaded(player)
		return self.profiles[player] ~= nil
	end
	function api:Get(player, namespace)
		if self.failNextGet then
			self.failNextGet = false
			error("store indisponivel")
		end
		local profile = self.profiles[player]
		return profile and profile[namespace]
	end
	function api:Update(player, namespace, transform, options)
		table.insert(self.updates, { player = player, namespace = namespace, options = options })
		local profile = self.profiles[player]
		if profile == nil then
			return false, "NOT_LOADED"
		end
		profile[namespace] = transform(profile[namespace])
		return true, nil
	end
	function api:Seed(player, namespace, value)
		self.profiles[player] = self.profiles[player] or {}
		self.profiles[player][namespace] = value
	end
	return api
end

local function newEvents()
	local api = { list = {} }
	function api:Emit(name, payload)
		table.insert(self.list, { name = name, payload = payload })
	end
	return api
end

local function newService(options)
	options = options or {}
	local clock, advance
	if options.clock then
		clock = options.clock
		advance = options.advance
	else
		clock, advance = newClock()
	end
	local svc = NotificationService.new({
		interface = options.interface or newInterface(),
		data = options.data,
		events = options.events,
		playerGuard = Harness.playerGuard,
		getPlayers = options.getPlayers,
		clock = clock,
		rateLimit = options.rateLimit,
		inboxCap = options.inboxCap,
	})
	return svc, clock, advance
end

H:test("NOT-A template vira toast e inbox", function()
	local interface = newInterface()
	local svc = newService({ interface = interface })
	Harness.truthy(svc:RegisterTemplate("Heist.Notification", { title = "Heist", body = "Voce ganhou {amount}" }))
	local player = Harness.player(1)
	local ok, code = svc:Notify(player, { template = "Heist.Notification", channel = "both", data = { amount = 500 } })
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(#interface.opened, 1)
	Harness.equal(interface.opened[1].payload.body, "Voce ganhou 500")
	local inbox = svc:GetInbox(player)
	Harness.equal(#inbox, 1)
	Harness.equal(inbox[1].read, false)
end)

H:test("NOT-B template desconhecido", function()
	local svc = newService()
	local ok, code = svc:Notify(Harness.player(1), { template = "Nada" })
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_TEMPLATE")
end)

H:test("NOT-C spec sem titulo/corpo", function()
	local svc = newService()
	local ok, code = svc:Notify(Harness.player(1), {})
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
end)

H:test("NOT-02 dedupe por tag em 5 s", function()
	local interface = newInterface()
	local svc = newService({ interface = interface })
	local player = Harness.player(1)
	svc:Notify(player, { title = "A", body = "1", channel = "inbox", tag = "heist" })
	svc:Notify(player, { title = "A", body = "2", channel = "inbox", tag = "heist" })
	local inbox = svc:GetInbox(player)
	Harness.equal(#inbox, 1, "uma entrada, nao duas")
	Harness.equal(inbox[1].body, "2", "conteudo substituido")
end)

H:test("NOT-01 limite 20/min e resumo a cada 30 s", function()
	local interface = newInterface()
	local svc, _clock, advance = newService({ interface = interface, rateLimit = { perMinute = 3, summarySeconds = 30 } })
	local player = Harness.player(1)
	for index = 1, 3 do
		Harness.truthy(svc:Notify(player, { title = "N" .. index }))
	end
	local ok, code = svc:Notify(player, { title = "N4" })
	Harness.falsy(ok)
	Harness.equal(code, "RATE_LIMITED")
	advance(31)
	local summaryOk = svc:Notify(player, { title = "N5" })
	Harness.truthy(summaryOk)
	Harness.equal(interface.opened[#interface.opened].payload.title, "Notificacoes")
	Harness.contains(interface.opened[#interface.opened].payload.body, "2")
end)

H:test("NOT-03 inbox cortado no cap", function()
	local svc = newService({ inboxCap = 5, rateLimit = { perMinute = 1000 } })
	local player = Harness.player(1)
	for index = 1, 7 do
		Harness.truthy(svc:Notify(player, { title = "N" .. index, channel = "inbox", tag = "t" .. index }))
	end
	local inbox = svc:GetInbox(player)
	Harness.equal(#inbox, 5)
	Harness.equal(inbox[1].title, "N3")
	Harness.equal(inbox[5].title, "N7")
end)

H:test("NOT-D MarkRead e Dismiss", function()
	local interface = newInterface()
	local svc = newService({ interface = interface })
	local player = Harness.player(1)
	svc:Notify(player, { title = "A", channel = "inbox" })
	local id = svc:GetInbox(player)[1].id
	Harness.truthy(svc:MarkRead(player, id))
	Harness.equal(svc:GetInbox(player)[1].read, true)
	Harness.equal(interface.huds["Notification.Inbox"].unread, 0)
	Harness.truthy(svc:Dismiss(player, id))
	Harness.equal(#svc:GetInbox(player), 0)
	Harness.falsy(svc:MarkRead(player, "nao-existe"))
end)

H:test("NOT-E inbox carrega e persiste via DataService", function()
	local data = newData()
	local svc = newService({ data = data })
	local player = Harness.player(1)
	data:Seed(player, "notifications", {
		{ id = "old-1", title = "Antiga", body = "", severity = "info", channel = "inbox", at = 1, read = true },
	})
	Harness.truthy(svc:Notify(player, { title = "Nova", channel = "inbox" }))
	local inbox = svc:GetInbox(player)
	Harness.equal(#inbox, 2, "antiga carregada + nova")
	local persisted = data.profiles[player].notifications
	Harness.equal(#persisted, 2)
end)

H:test("NOT-F inbox exige perfil carregado", function()
	local data = newData()
	local svc = newService({ data = data })
	local ok, code = svc:Notify(Harness.player(1), { title = "X", channel = "inbox" })
	Harness.falsy(ok)
	Harness.equal(code, "NOT_LOADED")
	local toastOk = svc:Notify(Harness.player(1), { title = "X", channel = "toast" })
	Harness.truthy(toastOk)
end)

H:test("PR-15 inbox carregado depois do perfil e cortado no cap", function()
	local data = newData()
	local svc = newService({ data = data, inboxCap = 50 })
	local player = Harness.player(1)
	svc:Track(player) -- perfil ainda nao carregou: estado criado vazio
	local persisted = {}
	for index = 1, 60 do
		persisted[index] = {
			id = "old-" .. index,
			title = "T" .. index,
			body = "",
			severity = "info",
			channel = "inbox",
			at = index,
			read = true,
		}
	end
	data:Seed(player, "notifications", persisted)
	svc:Track(player) -- agora o perfil esta disponivel: funde e corta
	local inbox = svc:GetInbox(player)
	Harness.equal(#inbox, 50, "cap aplicado no load")
	Harness.equal(inbox[1].id, "old-11", "mais antigos descartados")
	Harness.equal(inbox[50].id, "old-60")
end)

H:test("PR-15 Release descarrega o inbox com flush", function()
	local data = newData()
	local svc = newService({ data = data })
	local player = Harness.player(1)
	data:Seed(player, "notifications", {})
	Harness.truthy(svc:Notify(player, { title = "X", channel = "inbox" }))
	Harness.equal(data.updates[#data.updates].options.flush, false, "notify adia")
	svc:Release(player)
	local last = data.updates[#data.updates]
	Harness.equal(last.options.flush, true, "release grava agora")
end)

H:test("NOT-05 falha de entrega nao vira erro e emite Notification.Failed", function()
	local interface = newInterface()
	interface.failNext = true
	interface.failHud = true
	local events = newEvents()
	local svc = newService({ interface = interface, events = events })
	local ok = svc:Notify(Harness.player(1), { title = "X" })
	Harness.truthy(ok)
	local failed = nil
	for _, event in events.list do
		if event.name == "Notification.Failed" then
			failed = event
		end
	end
	Harness.truthy(failed ~= nil)
end)

H:test("NOT-G NotifyAll entrega para a lista", function()
	local svc = newService()
	local players = { Harness.player(1), Harness.player(2), Harness.player(3) }
	Harness.equal(svc:NotifyAll({ title = "Geral" }, players), 3)
	Harness.equal(#svc:GetInbox(players[1]), 0, "toast nao vai ao inbox")
end)

H:test("PR-16 NotifyAll usa a fonte da plataforma e cria estado sob demanda", function()
	local connected = { Harness.player(7), Harness.player(8) }
	local svc = newService({ getPlayers = function()
		return connected
	end })
	Harness.equal(#svc:GetInbox(connected[1]), 0, "sem estado previo")
	Harness.equal(svc:NotifyAll({ title = "Geral" }), 2)
	Harness.equal(#svc:GetInbox(connected[1]), 0)
	Harness.truthy(svc:Track(connected[1]))
end)

H:test("NOT-H texto sanitizado", function()
	local interface = newInterface()
	local svc = newService({ interface = interface })
	local player = Harness.player(1)
	svc:Notify(player, { title = "A\1B", body = string.rep("x", 600), channel = "both" })
	Harness.equal(interface.opened[1].payload.title, "A?B")
	Harness.equal(#interface.opened[1].payload.body, 512, "corpo cortado")
end)

H:test("N-03 APIs de inbox com jogador invalido nao lancam", function()
	local svc = newService()
	Harness.equal(#svc:GetInbox({}), 0)
	Harness.falsy(svc:MarkRead({}, "x"))
	Harness.falsy(svc:Dismiss({}, "x"))
end)

H:test("N-04 falha transitoria na leitura do inbox e re-tentada", function()
	local data = newData()
	local svc = newService({ data = data })
	local player = Harness.player(1)
	data:Seed(player, "notifications", {
		{ id = "old-1", title = "Antiga", body = "", severity = "info", channel = "inbox", at = 1, read = true },
	})
	data.failNextGet = true
	svc:Track(player) -- leitura falha: nao marca carregado
	Harness.equal(#svc:GetInbox(player), 1, "re-tentou e carregou o inbox")
end)

H:test("NOT-I jogador invalido", function()
	local svc = newService()
	local ok, code = svc:Notify({}, { title = "X" })
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
end)

H:finish()
