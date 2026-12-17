-- Testes do OpsCenterService: hierarquia, agregacao, escrita, privacidade,
-- estados e integracao com Interface/Notification/Audit/DataService (fakes).
local Harness = require("./harness")
local Fakes = require("./fakes")
local Schema = require("../src/OpsCenterSchema")
local OpsCenterService = require("../src/OpsCenterService")

local H = Harness.new("OpsService")

-- ===== Fixtures =====

local P = {
	civil = Fakes.player(101, "Civil"),
	soldado = Fakes.player(102, "Soldado"),
	graduado = Fakes.player(103, "Graduado"),
	capitao = Fakes.player(104, "Capitao"),
	general = Fakes.player(105, "General"),
	staff = Fakes.player(106, "Staff"),
	cie = Fakes.player(107, "AgenteCIE"),
	pe = Fakes.player(108, "PolicialPE"),
	tenente = Fakes.player(109, "Tenente"),
	marechal = Fakes.player(110, "Marechal"),
}

local function standardPlayers()
	return {
		{ player = P.civil, level = 1, role = "civil", patente = "[C]", teamName = "[C] Civil" },
		{ player = P.soldado, level = 3, role = "praca", patente = "[Sd]", teamName = "[PR] Praças" },
		{ player = P.graduado, level = 6, role = "graduado", patente = "[3° Sgt]", teamName = "[GD] Graduados" },
		{ player = P.capitao, level = 12, role = "oficial", patente = "[Cap]", teamName = "[OF] Oficiais" },
		{ player = P.general, level = 17, role = "comando", patente = "[Gen-Ex]", teamName = "[OF] Oficiais" },
		{ player = P.staff, level = 18, role = "staff", patente = "[Cel]", teamName = "[OF] Oficiais" },
		{ player = P.cie, level = 6, role = "graduado", division = "[CIE]", patente = "[1° Sgt]", teamName = "[CIE] Centro de Inteligência do Exército" },
		{ player = P.pe, level = 7, role = "graduado", division = "[PE]", patente = "[ST]", teamName = "[PE] Polícia do Exército" },
		{ player = P.tenente, level = 10, role = "oficial", patente = "[1° Ten]", teamName = "[OF] Oficiais" },
		{ player = P.marechal, level = 19, role = "comando", patente = "[SCmdt]", teamName = "[OF] Oficiais" },
	}
end

-- Monta o servico com fakes. Cada teste recebe um mundo novo (Reset).
local function env(options)
	options = options or {}
	OpsCenterService:Reset()
	local clock, advance = Fakes.clock(options.now or 100000)
	local players = options.players or {}
	local granted, levels, roles = {}, {}, {}
	for _, entry in ipairs(players) do
		local level = entry.level or 0
		levels[entry.player.UserId] = level
		roles[entry.player.UserId] = entry.role
		granted[entry.player.UserId] = entry.granted
			or Schema.ProposedPermissionsFor(level, entry.division or "N/A", entry.role)
	end
	local identityEntries = options.identityEntries
	if identityEntries == nil then
		identityEntries = {}
		for _, entry in ipairs(players) do
			if entry.online ~= false then
				table.insert(identityEntries, {
					player = entry.player,
					identity = Fakes.identityRecord({
						userId = entry.player.UserId,
						name = entry.player.Name,
						patente = entry.patente,
						division = entry.division,
						teamName = entry.teamName,
						subdivision = entry.subdivision,
						device = entry.device,
						degraded = entry.degraded,
					}),
				})
			end
		end
	end
	local permissions = Fakes.permissions({ granted = granted, levels = levels, roles = roles })
	local identity = Fakes.identity(identityEntries, options.identityOptions)
	local events = Fakes.events()
	local interface = Fakes.interface()
	local notifications = Fakes.notifications()
	local audit = if options.audit == false then nil else Fakes.audit(options.auditOptions)
	local store = if options.store == false then nil else (options.store or Fakes.store({ initial = options.preload }))
	local data = Fakes.data(options.dataOptions)
	OpsCenterService.Init({
		schema = Schema,
		permissions = permissions,
		identity = identity,
		events = events,
		interface = interface,
		notifications = notifications,
		audit = audit,
		store = store,
		data = data,
		economy = options.economy,
		sources = Fakes.sources(options.sources),
		clock = clock,
		playerGuard = Fakes.playerGuard,
		textFilter = options.textFilter,
		logger = function() end,
		instanceId = options.instanceId,
	})
	OpsCenterService.Start()
	return {
		clock = clock,
		advance = advance,
		permissions = permissions,
		identity = identity,
		events = events,
		interface = interface,
		notifications = notifications,
		audit = audit,
		store = store,
		data = data,
	}
end

local function findById(list, id)
	for _, item in ipairs(list or {}) do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function findDivision(list, code)
	for _, item in ipairs(list or {}) do
		if item.code == code then
			return item
		end
	end
	return nil
end

local function findZone(view, zoneId)
	for _, zone in ipairs(view.data.zones) do
		if zone.id == zoneId then
			return zone
		end
	end
	return nil
end

-- ===== Ciclo de vida =====

H:test("SV-01 ciclo de vida Init/Start/Stop/Reset", function()
	OpsCenterService:Reset()
	local permissions = Fakes.permissions()
	local function clock()
		return 0
	end
	OpsCenterService.Init({ schema = Schema, permissions = permissions, clock = clock, playerGuard = Fakes.playerGuard })
	Harness.throws(function()
		OpsCenterService.Init({ schema = Schema, permissions = permissions, clock = clock })
	end, "Init chamado duas vezes")
	OpsCenterService.Start()
	Harness.throws(function()
		OpsCenterService.Start()
	end, "Start chamado duas vezes")
	OpsCenterService.Stop()
	OpsCenterService:Reset()
	Harness.throws(function()
		OpsCenterService.Init({ schema = Schema, clock = clock })
	end, "deps.permissions.Has obrigatorio")
end)

-- ===== Hierarquia e leitura =====

H:test("SV-02 nega sem permissao e lista telas por nivel", function()
	local world = env({ players = standardPlayers() })
	local ok, code = OpsCenterService:GetView(P.civil, "Ops.Overview")
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.truthy(world.events:Find("OpsCenter.ActionDenied"))

	local function availability(player)
		local result = {}
		for _, screen in ipairs(OpsCenterService:GetScreens(player)) do
			result[screen.id] = screen.available
		end
		return result
	end

	local soldier = availability(P.soldado)
	Harness.truthy(soldier["Ops.Overview"])
	Harness.truthy(soldier["Ops.Announcements"])
	Harness.truthy(soldier["Ops.Agenda"])
	Harness.falsy(soldier["Ops.Map"])
	Harness.falsy(soldier["Ops.Stats"])

	local capitao = availability(P.capitao)
	Harness.truthy(capitao["Ops.Map"])
	Harness.truthy(capitao["Ops.Divisions"])
	Harness.truthy(capitao["Ops.Stats"])
	Harness.falsy(capitao["Ops.Admin"])

	local general = availability(P.general)
	Harness.truthy(general["Ops.Map"])
	Harness.falsy(general["Ops.Admin"])

	local staff = availability(P.staff)
	Harness.truthy(staff["Ops.Admin"])

	local cie = availability(P.cie)
	Harness.truthy(cie["Ops.Map"])

	Harness.equal(select(2, OpsCenterService:GetView(P.general, "Ops.Nope")), "UNKNOWN_SCREEN")
	Harness.equal(select(2, OpsCenterService:GetView({}, "Ops.Overview")), "INVALID_ARG")
end)

H:test("SV-03 visao geral agrega efetivo, divisoes, comunicados e agenda", function()
	env({
		players = standardPlayers(),
		preload = {
			announcements = {
				["AN-1"] = { title = "Retorno ao quartel", body = "Apresentar no pátio.", priority = "important", audience = "tropa", authorName = "Comando", createdAt = 99000, pinned = false },
			},
			agenda = {
				["AG-1"] = { title = "Formatura", kind = "formatura", startsAt = 101000, durationMin = 60, audience = "tropa", authorName = "Comando", rsvps = {} },
			},
		},
	})
	local ok, _, view = OpsCenterService:GetView(P.soldado, "Ops.Overview")
	Harness.truthy(ok)
	Harness.equal(view.state, "ready")
	Harness.equal(view.data.status.code, "normal")
	Harness.equal(view.data.cards[1].id, "online")
	Harness.equal(view.data.cards[1].value, 10)
	Harness.equal(view.data.cards[3].value, 1, "comunicado nao lido")
	Harness.equal(view.data.announcements.latest.title, "Retorno ao quartel")
	Harness.equal(view.data.agenda.next.title, "Formatura")
	Harness.equal(findDivision(view.data.divisions, "GERAL").online, 8)
	Harness.equal(findDivision(view.data.divisions, "CIE").online, 1)
	Harness.equal(findDivision(view.data.divisions, "PE").online, 1)
	Harness.equal(#view.data.screens, 9)
	for _, screen in ipairs(view.data.screens) do
		if screen.id == "Ops.Announcements" then
			Harness.truthy(screen.available, "praça ve comunicados")
		elseif screen.id == "Ops.Admin" then
			Harness.falsy(screen.available, "praça nao ve admin")
		end
	end
end)

-- ===== Comunicados =====

H:test("SV-04 publica comunicado com auditoria, evento, notificacao e cooldown", function()
	local world = env({ players = standardPlayers() })
	local ok, code, record = OpsCenterService:PublishAnnouncement(P.staff, {
		title = "Ordem do dia",
		body = "Apresentar no pátio às 18h.",
		priority = "urgent",
		audience = "tropa",
	})
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.truthy(record.id)
	Harness.equal(record.authorName, "Staff")
	Harness.equal(world.store.values.announcements[record.id].title, "Ordem do dia")
	Harness.equal(world.audit.records[1].type, "ops.announcement.published")
	Harness.equal(world.notifications.all[1].template, "OpsCenter.Announcement")
	Harness.truthy(world.events:Find("OpsCenter.AnnouncementPublished"))

	local again, againCode = OpsCenterService:PublishAnnouncement(P.staff, { title = "Outra ordem", body = "Corpo" })
	Harness.falsy(again)
	Harness.equal(againCode, "COOLDOWN")
	world.advance(16)
	Harness.truthy(OpsCenterService:PublishAnnouncement(P.staff, { title = "Outra ordem", body = "Corpo" }))

	local _, invalidCode, detail = OpsCenterService:PublishAnnouncement(P.staff, { title = "x", body = "Corpo" })
	Harness.equal(invalidCode, "INVALID_ARG")
	Harness.equal(detail.field, "title")
	Harness.equal(select(2, OpsCenterService:PublishAnnouncement(P.capitao, { title = "Sem poder", body = "Corpo" })), "DENIED")
end)

H:test("SV-05 comunicado por audiencia, leitura e contagem", function()
	local world = env({ players = standardPlayers() })
	OpsCenterService:PublishAnnouncement(P.staff, { title = "Reunião de oficiais", body = "Somente oficiais.", audience = "oficiais" })

	local _, _, soldierView = OpsCenterService:GetView(P.soldado, "Ops.Announcements")
	Harness.equal(soldierView.data.total, 0, "praça não vê comunicado de oficiais")

	local _, _, officerView = OpsCenterService:GetView(P.capitao, "Ops.Announcements")
	Harness.equal(officerView.data.total, 1)
	local id = officerView.data.items[1].id
	Harness.falsy(officerView.data.items[1].read)

	local ok, _, result = OpsCenterService:MarkAnnouncementRead(P.capitao, id)
	Harness.truthy(ok)
	Harness.equal(result.unread, 0)
	Harness.truthy(world.data.updates >= 1)
	Harness.equal(select(2, OpsCenterService:MarkAnnouncementRead(P.soldado, id)), "NOT_FOUND")
	Harness.equal(select(2, OpsCenterService:MarkAnnouncementRead(P.capitao, "AN-inexistente")), "NOT_FOUND")

	local _, _, after = OpsCenterService:GetView(P.capitao, "Ops.Announcements")
	Harness.truthy(after.data.items[1].read)
end)

H:test("SV-06 filtro de texto e validacao bloqueiam publicacao", function()
	local world = env({
		players = standardPlayers(),
		textFilter = function(text)
			if string.find(text, "proibido", 1, true) then
				return false, "texto proibido"
			end
			return true, nil
		end,
	})
	local _, code, detail = OpsCenterService:PublishAnnouncement(P.staff, { title = "Assunto", body = "Conteúdo proibido" })
	Harness.equal(code, "INVALID_ARG")
	Harness.equal(detail.field, "text")
	Harness.equal(#world.audit.records, 0, "nada auditado quando rejeitado")
	Harness.truthy(OpsCenterService:PublishAnnouncement(P.staff, { title = "Assunto", body = "Conteúdo permitido" }))
end)

H:test("SV-07 falha de store degrada sem perder o aviso", function()
	local world = env({ players = standardPlayers(), store = Fakes.store({ failWrites = true }) })
	local ok, code = OpsCenterService:PublishAnnouncement(P.staff, { title = "Sem persistência", body = "Corpo" })
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
	local _, _, view = OpsCenterService:GetView(P.staff, "Ops.Announcements")
	Harness.equal(view.state, "degraded")
	Harness.equal(view.data.total, 0, "nada entra em memoria quando o store falha")
	Harness.truthy(#view.notices >= 1)
	Harness.equal(view.notices[1].severity, "warning")
	Harness.truthy(world.events:Find("OpsCenter.Degraded"))
end)

H:test("SV-08 carga do store valida registros e limite de comunicados", function()
	local store = Fakes.store({
		initial = {
			announcements = {
				["AN-ok"] = { title = "Válido", body = "Corpo", priority = "normal", audience = "tropa", createdAt = 1 },
				["AN-bad"] = { title = "Sem corpo", priority = "normal", audience = "tropa" },
				["AN-bad2"] = "nem tabela",
			},
		},
	})
	env({ players = standardPlayers(), store = store })
	local _, _, view = OpsCenterService:GetView(P.staff, "Ops.Announcements")
	Harness.equal(view.data.total, 1, "só o registro válido carrega")
	Harness.equal(view.data.items[1].title, "Válido")

	local many = {}
	for index = 1, Schema.Limits.AnnouncementList do
		many["AN-" .. index] = { title = "Aviso " .. index, body = "Corpo", priority = "normal", audience = "tropa", createdAt = index }
	end
	env({ players = standardPlayers(), preload = { announcements = many } })
	Harness.equal(select(2, OpsCenterService:PublishAnnouncement(P.staff, { title = "Excedente", body = "Corpo" })), "LIMIT_REACHED")
end)

-- ===== Agenda =====

H:test("SV-09 agenda: adiciona, valida, RSVP, secoes e remove", function()
	local now = 100000
	local world = env({ players = standardPlayers(), now = now })
	local ok, _, entry = OpsCenterService:AddAgendaEntry(P.general, {
		title = "Formatura geral",
		kind = "formatura",
		startsAt = now + 3600,
		durationMin = 90,
		audience = "tropa",
		zoneId = "patio",
	})
	Harness.truthy(ok)
	Harness.equal(entry.kind, "formatura")
	Harness.equal(select(2, OpsCenterService:AddAgendaEntry(P.general, { title = "Atrasada", startsAt = now - 10 })), "CONFLICT")

	world.advance(6)
	local rsvpOk, _, rsvp = OpsCenterService:SetRsvp(P.soldado, entry.id, "yes")
	Harness.truthy(rsvpOk)
	Harness.equal(rsvp.counts.yes, 1)
	Harness.equal(select(2, OpsCenterService:SetRsvp(P.soldado, entry.id, "talvez")), "INVALID_ARG")

	local _, _, view = OpsCenterService:GetView(P.soldado, "Ops.Agenda")
	Harness.equal(view.data.sections[1].id, "hoje")
	Harness.equal(#view.data.sections[1].items, 1)
	Harness.equal(view.data.sections[1].items[1].rsvp, "yes")
	Harness.equal(view.data.sections[1].items[1].locationName, "Pátio de Formaturas")

	Harness.equal(select(2, OpsCenterService:AddAgendaEntry(P.soldado, { title = "Sem poder", startsAt = now + 100 })), "DENIED")

	world.advance(3)
	Harness.truthy(OpsCenterService:RemoveAgendaEntry(P.general, entry.id))
	Harness.equal(select(2, OpsCenterService:RemoveAgendaEntry(P.general, entry.id)), "NOT_FOUND")
end)

H:test("SV-10 agenda respeita audiencia do item", function()
	local now = 100000
	env({ players = standardPlayers(), now = now })
	local _, _, entry = OpsCenterService:AddAgendaEntry(P.general, { title = "Conselho de comando", kind = "reuniao", startsAt = now + 100, audience = "comando" })
	local _, _, soldierView = OpsCenterService:GetView(P.soldado, "Ops.Agenda")
	local total = 0
	for _, section in ipairs(soldierView.data.sections) do
		total += #section.items
	end
	Harness.equal(total, 0, "praça não vê item do comando")
	local _, _, generalView = OpsCenterService:GetView(P.general, "Ops.Agenda")
	Harness.equal(#generalView.data.sections[1].items, 1)
	Harness.equal(select(2, OpsCenterService:SetRsvp(P.soldado, entry.id, "yes")), "NOT_FOUND")
end)

-- ===== Treinamentos =====

H:test("SV-11 treinamentos: abre, valida, alista, encerra e reflete no mapa", function()
	local world = env({ players = standardPlayers() })
	local ok, _, training = OpsCenterService:StartTraining(P.capitao, { course = "BASIC", location = "patio", seats = 1 })
	Harness.truthy(ok)
	Harness.equal(training.status, "active")
	Harness.equal(training.instructorName, "Capitao")
	Harness.equal(select(2, OpsCenterService:StartTraining(P.capitao, { course = "BASIC", location = "academia" })), "DUPLICATE")

	local _, courseCode, courseDetail = OpsCenterService:StartTraining(P.capitao, { course = "COMMAND", location = "qg" })
	Harness.equal(courseCode, "DENIED")
	Harness.equal(courseDetail.field, "course")

	Harness.truthy(OpsCenterService:EnlistTraining(P.graduado, training.id))
	Harness.equal(select(2, OpsCenterService:EnlistTraining(P.graduado, training.id)), "DUPLICATE")
	Harness.equal(select(2, OpsCenterService:EnlistTraining(P.cie, training.id)), "LIMIT_REACHED")

	local _, _, mapView = OpsCenterService:GetView(P.capitao, "Ops.Map")
	local patio = findZone(mapView, "patio")
	Harness.equal(patio.status, "training")
	Harness.contains(patio.note, "Treinamento ativo")

	world.advance(3)
	Harness.truthy(OpsCenterService:FinishTraining(P.capitao, training.id))
	Harness.equal(select(2, OpsCenterService:FinishTraining(P.capitao, training.id)), "CONFLICT")
	local _, _, afterMap = OpsCenterService:GetView(P.capitao, "Ops.Map")
	Harness.equal(findZone(afterMap, "patio").status, "operational")
end)

-- ===== Efetivo =====

H:test("SV-12 efetivo: paginacao, filtros, busca e persistencia do filtro", function()
	local players = standardPlayers()
	for index = 1, 5 do
		table.insert(players, {
			player = Fakes.player(200 + index, "Extra" .. index),
			level = 3,
			role = "praca",
			patente = "[Sd]",
			teamName = "[PR] Praças",
		})
	end
	local world = env({ players = players })
	local _, _, view = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(view.data.total, 15)
	Harness.equal(view.data.pageSize, 12)
	Harness.equal(view.data.pages, 2)
	Harness.equal(#view.data.entries, 12)
	Harness.equal(view.data.entries[1].name, "Marechal", "ordenado por patente")

	Harness.truthy(OpsCenterService:SetRosterFilter(P.general, { page = 2 }))
	local _, _, page2 = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(page2.data.page, 2)
	Harness.equal(#page2.data.entries, 3)

	world.advance(1)
	Harness.truthy(OpsCenterService:SetRosterFilter(P.general, { query = "extra" }))
	local _, _, search = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(search.data.total, 5)

	world.advance(1)
	Harness.truthy(OpsCenterService:SetRosterFilter(P.general, { division = "CIE" }))
	local _, _, division = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(division.data.total, 1)
	Harness.equal(division.data.entries[1].name, "AgenteCIE")

	Harness.equal(select(2, OpsCenterService:SetRosterFilter(P.soldado, { page = 1 })), "DENIED")
end)

H:test("SV-13 efetivo: detalhe mascarado por permissao e por precedencia", function()
	env({ players = standardPlayers() })
	local _, _, generalView = OpsCenterService:GetView(P.general, "Ops.Roster")
	local byName = {}
	for _, entry in ipairs(generalView.data.entries) do
		byName[entry.name] = entry
	end
	Harness.truthy(generalView.data.canSeeDetail)
	Harness.equal(byName["General"].detail, "full", "ve o proprio detalhe")
	Harness.equal(byName["Capitao"].detail, "full", "17 >= 12")
	Harness.equal(byName["Marechal"].detail, "masked", "19 > 17")
	Harness.equal(byName["Marechal"].device, nil)
	Harness.equal(byName["Marechal"].subdivision, nil)

	local _, _, captainView = OpsCenterService:GetView(P.capitao, "Ops.Roster")
	Harness.falsy(captainView.data.canSeeDetail)
	for _, entry in ipairs(captainView.data.entries) do
		Harness.equal(entry.detail, "hidden")
		Harness.equal(entry.device, nil)
	end

	local _, _, peView = OpsCenterService:GetView(P.pe, "Ops.Roster")
	Harness.truthy(peView.data.canSeeDetail, "PE recebe a sobreposicao")
	local peByName = {}
	for _, entry in ipairs(peView.data.entries) do
		peByName[entry.name] = entry
	end
	Harness.equal(peByName["Soldado"].detail, "full")
	Harness.equal(peByName["General"].detail, "masked")
end)

-- ===== Mapa =====

H:test("SV-14 mapa: zonas restritas mascaradas e ocorrencia por sensibilidade", function()
	env({
		players = standardPlayers(),
		sources = {
			zoneStatus = {
				qg = { status = "incident", note = "Princípio de incêndio", occupants = 4 },
				cie = { status = "operational", occupants = 3 },
			},
			incidents = {
				{ zoneId = "qg", severity = "alta", summary = "Incêndio na cozinha" },
			},
		},
	})
	local _, _, graduatedView = OpsCenterService:GetView(P.graduado, "Ops.Map")
	local cie = findZone(graduatedView, "cie")
	Harness.truthy(cie.masked)
	Harness.equal(cie.status, "restricted")
	Harness.equal(cie.occupants, nil)
	local qg = findZone(graduatedView, "qg")
	Harness.falsy(qg.masked)
	Harness.equal(qg.status, "incident")
	Harness.equal(qg.occupants, 4)
	Harness.equal(qg.incident.severity, "alta")
	Harness.equal(qg.incident.summary, nil, "resumo exige ops.map.restricted")

	local _, _, generalView = OpsCenterService:GetView(P.general, "Ops.Map")
	Harness.falsy(findZone(generalView, "cie").masked)
	Harness.equal(findZone(generalView, "cie").occupants, 3)
	Harness.equal(findZone(generalView, "qg").incident.summary, "Incêndio na cozinha")

	local _, _, cieView = OpsCenterService:GetView(P.cie, "Ops.Map")
	Harness.falsy(findZone(cieView, "cie").masked, "divisao dona ve a propria base")
	Harness.falsy(findZone(cieView, "bac").masked, "CIE tem ops.map.restricted")

	local _, _, peView = OpsCenterService:GetView(P.pe, "Ops.Map")
	Harness.falsy(findZone(peView, "pe").masked, "PE ve a propria base")
	Harness.truthy(findZone(peView, "cie").masked, "PE nao ve a base do CIE")

	Harness.truthy(OpsCenterService:SelectZone(P.graduado, "qg"))
	Harness.equal(select(2, OpsCenterService:SelectZone(P.graduado, "marte")), "NOT_FOUND")
end)

-- ===== Estatisticas =====

H:test("SV-15 estatisticas agregadas e economia gated por ops.stats.full", function()
	env({
		players = standardPlayers(),
		sources = {
			incidents = {
				{ zoneId = "qg", severity = "media", summary = "A" },
				{ zoneId = "pe", severity = "alta", summary = "B" },
			},
		},
		economy = {
			GetSummary = function()
				return { circulating = 123456, operations24h = 42 }
			end,
		},
	})
	local _, _, captainView = OpsCenterService:GetView(P.capitao, "Ops.Stats")
	Harness.equal(captainView.data.online.total, 10)
	Harness.equal(captainView.data.incidents.open, 2)
	Harness.equal(captainView.data.incidents.bySeverity.alta, 1)
	Harness.falsy(captainView.data.economy.available, "oficial nao ve economia")
	Harness.equal(captainView.data.levels.comando, 3)
	Harness.equal(captainView.data.levels.graduado, 3)

	local _, _, generalView = OpsCenterService:GetView(P.general, "Ops.Stats")
	Harness.truthy(generalView.data.economy.available)
	Harness.equal(generalView.data.economy.circulating, 123456)
	Harness.equal(generalView.data.economy.operations24h, 42)
end)

-- ===== Administracao e auditoria =====

H:test("SV-16 administracao mostra snapshot e consulta auditoria com permissao", function()
	env({ players = standardPlayers(), auditOptions = { entries = { { id = "AUD-1", type = "ops.announcement.published" } } } })
	local _, _, view = OpsCenterService:GetView(P.staff, "Ops.Admin")
	Harness.equal(view.data.viewer.role, "staff")
	Harness.truthy(table.find(view.data.viewer.permissions, "ops.admin"))
	Harness.equal(view.data.dependencies.audit, "ok")
	Harness.truthy(view.data.audit.canQuery)
	Harness.equal(view.data.service.started, true)

	local ok, _, result = OpsCenterService:QueryAudit(P.staff, { category = "Admin" }, 5)
	Harness.truthy(ok)
	Harness.equal(result.entries[1].id, "AUD-1")
	Harness.equal(result.filter.category, "Admin")
	Harness.equal(select(2, OpsCenterService:QueryAudit(P.staff, {}, 999)), "INVALID_ARG")
end)

H:test("SV-17 auditoria nega sem audit.read e trata servico ausente", function()
	local custom = { ["ops.access"] = true, ["ops.admin"] = true }
	env({
		players = {
			{ player = P.tenente, level = 10, role = "oficial", granted = custom },
		},
	})
	Harness.equal(select(2, OpsCenterService:QueryAudit(P.tenente, {}, 5)), "DENIED")

	env({ players = standardPlayers(), audit = false })
	Harness.equal(select(2, OpsCenterService:QueryAudit(P.staff, {}, 5)), "NOT_READY")

	env({ players = standardPlayers(), auditOptions = { failQuery = true } })
	Harness.equal(select(2, OpsCenterService:QueryAudit(P.staff, {}, 5)), "STORE_UNAVAILABLE")
end)

-- ===== Interface e acoes =====

H:test("SV-18 interface: registra telas, abre com payload e roteia acoes", function()
	local world = env({ players = standardPlayers() })
	local ok, _, payload = OpsCenterService:Open(P.general, "Ops.Overview")
	Harness.truthy(ok)
	Harness.equal(world.interface.commands[1].kind, "open")
	Harness.equal(world.interface.commands[1].screenId, "Ops.Overview")
	Harness.equal(world.interface.commands[1].payload, payload)
	Harness.equal(world.interface.hudStates.OpsStatus.status, "normal")
	Harness.equal(world.interface.screens["Ops.Map"].permission, "ops.map")
	Harness.truthy(world.interface.actions["Ops.Announcements:publish"])
	Harness.truthy(world.events:Find("OpsCenter.Opened"))

	local denied = OpsCenterService:Open(P.civil)
	Harness.falsy(denied)
	Harness.equal(#world.interface.commands, 1, "negado nao envia comando")

	local published = world.interface.actions["Ops.Announcements:publish"](P.staff, { title = "Via UI", body = "Corpo" })
	Harness.truthy(published)
	Harness.equal(select(2, OpsCenterService:HandleAction(P.soldado, "Ops.Announcements", "publish", {})), "DENIED")
	Harness.equal(select(2, OpsCenterService:HandleAction(P.staff, "Ops.Announcements", "nope", {})), "UNKNOWN_ACTION")
end)

H:test("SV-19 payloads sao congelados e o filtro interno nao vaza", function()
	env({ players = standardPlayers() })
	local _, _, view = OpsCenterService:GetView(P.general, "Ops.Overview")
	Harness.falsy(pcall(function()
		view.data.cards[1].label = "alterado"
	end))
	Harness.falsy(pcall(function()
		view.viewer.name = "alterado"
	end))
	local _, _, roster = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.falsy(pcall(function()
		roster.data.entries[1].name = "alterado"
	end))
end)

H:test("SV-20 Release limpa filtro, cooldown e fecha telas", function()
	local world = env({ players = standardPlayers() })
	OpsCenterService:SetRosterFilter(P.general, { query = "general" })
	local _, _, before = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(before.data.filter.query, "general")
	OpsCenterService:Release(P.general)
	Harness.truthy(world.interface.commands[#world.interface.commands].kind == "closeAll")
	local _, _, after = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.equal(after.data.filter.query, "")
end)

H:test("SV-21 identidade com falha degrada a visao sem derrubar o servico", function()
	env({ players = standardPlayers(), identityOptions = { failIterate = true } })
	local ok, _, view = OpsCenterService:GetView(P.general, "Ops.Roster")
	Harness.truthy(ok)
	Harness.equal(view.state, "degraded")
	Harness.equal(view.data.total, 0)
	local notice = view.notices[1]
	Harness.equal(notice.severity, "warning")
end)

H:test("SV-22 ids unicos com salt de instancia e store opcional", function()
	local world = env({ players = standardPlayers(), instanceId = "job-abc123" })
	local _, _, first = OpsCenterService:PublishAnnouncement(P.staff, { title = "Primeiro", body = "Corpo" })
	Harness.equal(string.sub(first.id, -6), "job-ab")
	world.advance(16)
	local _, _, second = OpsCenterService:PublishAnnouncement(P.staff, { title = "Segundo", body = "Corpo" })
	Harness.truthy(first.id ~= second.id)

	env({ players = standardPlayers(), store = false })
	Harness.truthy(OpsCenterService:PublishAnnouncement(P.staff, { title = "Sem store", body = "Corpo" }))
	local _, _, admin = OpsCenterService:GetView(P.staff, "Ops.Admin")
	Harness.equal(admin.data.dependencies.store, "off")
	Harness.equal(admin.data.collections.announcements, 1)
end)

H:test("SV-23 eventos de dominio sao definidos no Start", function()
	local world = env({ players = standardPlayers() })
	for _, name in ipairs(Schema.EventOrder) do
		Harness.truthy(world.events.defined[name], "evento nao definido: " .. name)
	end
	Harness.truthy(world.events:Find("OpsCenter.Started"))
end)

H:finish()
