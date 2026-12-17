-- Testes do OpsCenterSchema: catalogo, hierarquia proposta e validadores.
local Harness = require("./harness")
local Schema = require("../src/OpsCenterSchema")

local H = Harness.new("OpsSchema")

local function permissionSet(): { [string]: boolean }
	local set = {}
	for _, entry in ipairs(Schema.PermissionCatalog) do
		set[entry.id] = true
	end
	return set
end

H:test("SC-01 telas tem id unico, ordem unica e permissao do catalogo", function()
	local catalog = permissionSet()
	local ids, orders = {}, {}
	for _, screen in ipairs(Schema.Screens) do
		Harness.falsy(ids[screen.id], "id duplicado: " .. screen.id)
		Harness.falsy(orders[screen.order], "ordem duplicada: " .. tostring(screen.order))
		ids[screen.id] = true
		orders[screen.order] = true
		Harness.truthy(catalog[screen.permission], "permissao fora do catalogo: " .. screen.id)
		Harness.truthy(screen.payloadBudget >= 1024, "orçamento de payload")
		Harness.truthy(screen.refreshSeconds > 0, "refresh")
	end
	Harness.equal(#Schema.Screens, 9)
	Harness.equal(Schema.GetScreen("Ops.Map").title, "Mapa do Complexo")
	Harness.equal(Schema.GetScreen("NaoExiste"), nil)
end)

H:test("SC-02 acoes referenciam tela e permissao existentes", function()
	local catalog = permissionSet()
	local total = 0
	for key, spec in pairs(Schema.ActionSpecs) do
		total += 1
		local screenId = string.match(key, "^(.-):")
		Harness.truthy(Schema.GetScreen(screenId), "tela inexistente em " .. key)
		Harness.equal(spec.screen, screenId, "campo screen de " .. key)
		Harness.truthy(catalog[spec.permission], "permissao fora do catalogo em " .. key)
		Harness.truthy(type(spec.cooldown) == "number" and spec.cooldown >= 0, "cooldown de " .. key)
	end
	Harness.truthy(total >= 10)
	Harness.equal(Schema.GetActionSpec("Ops.Announcements", "publish").permission, "ops.broadcast")
	Harness.equal(Schema.GetActionSpec("Ops.Announcements", "nope"), nil)
end)

H:test("SC-03 zonas unicas, dentro do mapa e com sensibilidade conhecida", function()
	local ids = {}
	local sensitivities = { public = true, internal = true, restricted = true }
	local divisions = {}
	for _, division in ipairs(Schema.Divisions) do
		divisions[division.code] = true
	end
	for _, zone in ipairs(Schema.Zones) do
		Harness.falsy(ids[zone.id], "zona duplicada: " .. zone.id)
		ids[zone.id] = true
		Harness.truthy(zone.map.x >= 0 and zone.map.x <= 1, "x de " .. zone.id)
		Harness.truthy(zone.map.y >= 0 and zone.map.y <= 1, "y de " .. zone.id)
		Harness.truthy(sensitivities[zone.sensitivity], "sensibilidade de " .. zone.id)
		if zone.division ~= nil then
			Harness.truthy(divisions[zone.division], "divisao desconhecida em " .. zone.id)
		end
	end
	Harness.truthy(#Schema.Zones >= 10)
	Harness.equal(Schema.GetZone("qg").name, "Quartel-General")
	Harness.equal(Schema.GetZone(nil), nil)
end)

H:test("SC-04 hierarquia proposta e monotonica por nivel", function()
	local previous = {}
	for level = 2, 20 do
		local current = Schema.ProposedPermissionsFor(level, "N/A", "civil")
		for permission in pairs(previous) do
			Harness.truthy(current[permission], ("nivel %d perdeu %s"):format(level, permission))
		end
		previous = current
	end
	Harness.falsy(next(Schema.ProposedPermissionsFor(1, "N/A", "civil")), "civil nao acessa")
	Harness.truthy(Schema.ProposedPermissionsFor(2, "N/A")["ops.access"], "praça acessa")
	Harness.falsy(Schema.ProposedPermissionsFor(3, "N/A")["ops.map"], "praça ainda nao ve mapa")
	Harness.truthy(Schema.ProposedPermissionsFor(5, "N/A")["ops.map"], "graduado ve mapa")
	Harness.truthy(Schema.ProposedPermissionsFor(9, "N/A")["ops.divisions"], "oficial ve divisoes")
	Harness.falsy(Schema.ProposedPermissionsFor(9, "N/A")["ops.stats.full"], "oficial nao ve estatistica completa")
	Harness.truthy(Schema.ProposedPermissionsFor(16, "N/A")["ops.stats.full"], "comando ve estatistica completa")
	Harness.falsy(Schema.ProposedPermissionsFor(16, "N/A")["ops.admin"], "comando nao administra")
	Harness.truthy(Schema.ProposedPermissionsFor(16, "N/A", "staff")["ops.admin"], "staff administra")
	Harness.truthy(Schema.ProposedPermissionsFor(16, "N/A", "staff")["audit.read"], "staff audita")
end)

H:test("SC-05 sobreposicoes de divisao e owner", function()
	Harness.truthy(Schema.ProposedPermissionsFor(5, "[CIE]")["ops.map.restricted"], "CIE ve zona restrita")
	Harness.truthy(Schema.ProposedPermissionsFor(5, "[PE]")["ops.roster.detail"], "PE ve detalhe do efetivo")
	Harness.truthy(Schema.ProposedPermissionsFor(5, "[BAC]")["ops.trainings.manage"], "BAC gerencia treinamento")
	Harness.falsy(Schema.ProposedPermissionsFor(5, "[CIE]")["ops.broadcast"], "CIE nao publica")
	local owner = Schema.ProposedPermissionsFor(16, "N/A", "owner")
	for permission in pairs(permissionSet()) do
		Harness.truthy(owner[permission], "owner tem " .. permission)
	end
end)

H:test("SC-06 ValidateAnnouncement aceita valido e rejeita campo a campo", function()
	local ok, field, cleaned = Schema.ValidateAnnouncement({ title = "  Retorno do batalhao ", body = "Linha 1\nLinha 2", priority = "urgent", audience = "oficiais" })
	Harness.truthy(ok)
	Harness.equal(field, nil)
	Harness.equal(cleaned.title, "Retorno do batalhao")
	Harness.equal(cleaned.body, "Linha 1\nLinha 2")
	Harness.equal(cleaned.priority, "urgent")
	Harness.equal(cleaned.pinned, false)
	Harness.equal(select(2, Schema.ValidateAnnouncement(nil)), "spec")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = "ab", body = "corpo" })), "title")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = "Titulo", body = "" })), "body")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = "Titulo", body = "corpo", priority = "x" })), "priority")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = "Titulo", body = "corpo", audience = "x" })), "audience")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = "Titulo", body = "corpo", expiresAt = 0 / 0 })), "expiresAt")
	Harness.equal(select(2, Schema.ValidateAnnouncement({ title = string.rep("x", 65), body = "corpo" })), "title")
end)

H:test("SC-07 ValidateAgendaEntry", function()
	local ok, _, cleaned = Schema.ValidateAgendaEntry({ title = "Formatura", kind = "formatura", startsAt = 1000, durationMin = 90, audience = "comando", zoneId = "patio" })
	Harness.truthy(ok)
	Harness.equal(cleaned.durationMin, 90)
	Harness.equal(select(2, Schema.ValidateAgendaEntry({ title = "Formatura", startsAt = 1000, kind = "x" })), "kind")
	Harness.equal(select(2, Schema.ValidateAgendaEntry({ title = "Formatura", startsAt = 0 / 0 })), "startsAt")
	Harness.equal(select(2, Schema.ValidateAgendaEntry({ title = "Formatura", startsAt = 1000, durationMin = 5 })), "durationMin")
	Harness.equal(select(2, Schema.ValidateAgendaEntry({ title = "Formatura", startsAt = 1000, zoneId = "marte" })), "zoneId")
end)

H:test("SC-08 ValidateTraining", function()
	local ok, _, cleaned = Schema.ValidateTraining({ course = "BASIC", location = "patio" })
	Harness.truthy(ok)
	Harness.equal(cleaned.seats, 12)
	Harness.equal(select(2, Schema.ValidateTraining({ course = "X", location = "patio" })), "course")
	Harness.equal(select(2, Schema.ValidateTraining({ course = "BASIC", location = "marte" })), "location")
	Harness.equal(select(2, Schema.ValidateTraining({ course = "BASIC", location = "patio", seats = 0 })), "seats")
	Harness.equal(select(2, Schema.ValidateTraining({ course = "BASIC", location = "patio", seats = 1.5 })), "seats")
	Harness.equal(select(2, Schema.ValidateTraining({ course = "BASIC", location = "patio", startsAt = 0 / 0 })), "startsAt")
end)

H:test("SC-09 ValidateRosterFilter", function()
	local ok, _, cleaned = Schema.ValidateRosterFilter({ query = "  Silva ", page = 2, division = "CIE", sort = "nome" })
	Harness.truthy(ok)
	Harness.equal(cleaned.query, "Silva")
	Harness.equal(cleaned.page, 2)
	Harness.equal(select(2, Schema.ValidateRosterFilter({ page = 0 })), "page")
	Harness.equal(select(2, Schema.ValidateRosterFilter({ page = 1.5 })), "page")
	Harness.equal(select(2, Schema.ValidateRosterFilter({ division = "ZZZ" })), "division")
	Harness.equal(select(2, Schema.ValidateRosterFilter({ sort = "idade" })), "sort")
	Harness.equal(select(2, Schema.ValidateRosterFilter({ query = string.rep("a", 40) })), "query")
	Harness.truthy(Schema.ValidateRosterFilter(nil))
end)

H:test("SC-10 ValidateAuditQuery", function()
	local ok, _, cleaned = Schema.ValidateAuditQuery({ category = "Admin", actorUid = 42 }, 10)
	Harness.truthy(ok)
	Harness.equal(cleaned.limit, 10)
	Harness.equal(select(2, Schema.ValidateAuditQuery({ actorUid = -1 })), "actorUid")
	Harness.equal(select(2, Schema.ValidateAuditQuery({ category = string.rep("a", 40) })), "category")
	Harness.equal(select(2, Schema.ValidateAuditQuery({}, 0)), "limit")
	Harness.equal(select(2, Schema.ValidateAuditQuery({}, 999)), "limit")
end)

H:test("SC-11 CleanText normaliza e nunca lanca", function()
	Harness.equal(Schema.CleanText("  ola  ", 10), "ola")
	Harness.equal(Schema.CleanText("a\nb", 10, true), "a\nb")
	Harness.equal(Schema.CleanText("a\nb", 10, false), "a b")
	Harness.equal(Schema.CleanText("a\0b\1c", 10), "abc")
	Harness.equal(Schema.CleanText(string.rep("x", 11), 10), nil)
	Harness.equal(Schema.CleanText("   ", 10), nil)
	Harness.equal(Schema.CleanText(42, 10), nil)
end)

H:test("SC-12 audiencias e faixas de nivel", function()
	Harness.equal(Schema.AudienceForLevel(1), nil)
	Harness.equal(Schema.AudienceForLevel(2), "tropa")
	Harness.equal(Schema.AudienceForLevel(8), "tropa")
	Harness.equal(Schema.AudienceForLevel(9), "oficiais")
	Harness.equal(Schema.AudienceForLevel(16), "comando")
	Harness.equal(Schema.TierForLevel(0), nil)
	Harness.equal(Schema.TierForLevel(3).id, "praca")
	Harness.equal(Schema.TierForLevel(6).id, "graduado")
	Harness.equal(Schema.TierForLevel(12).id, "oficial")
	Harness.equal(Schema.TierForLevel(20).id, "comando")
end)

H:test("SC-13 divisoes mapeiam tag desconhecida para GERAL", function()
	Harness.equal(Schema.GetDivisionFor("[CIE]").code, "CIE")
	Harness.equal(Schema.GetDivisionFor("[PE]").code, "PE")
	Harness.equal(Schema.GetDivisionFor("[Dev]").code, "GERAL")
	Harness.equal(Schema.GetDivisionFor("N/A").code, "GERAL")
	Harness.equal(Schema.GetDivisionFor(nil).code, "GERAL")
	Harness.equal(Schema.GetDivision("FE").name, "Forças Especiais")
end)

H:finish()
