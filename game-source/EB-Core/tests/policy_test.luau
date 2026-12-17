-- Testes de Policy: escada de patente, times, admins, grupo e permissoes por nivel.
local Harness = require("./harness")
local Policy = require("../src/Policy")

local H = Harness.new("Policy")

-- Fixture independente, copiada do legado (SegurarService.PATENTE_ORDEM).
local LEGACY = {
	["[C]"] = 1,
	["[Rcr]"] = 2, ["[Sd]"] = 3, ["[Cb]"] = 4,
	["[3° Sgt]"] = 5, ["[2° Sgt]"] = 6, ["[1° Sgt]"] = 7, ["[ST]"] = 8,
	["[Asp]"] = 9, ["[2° Ten]"] = 10, ["[1° Ten]"] = 11, ["[Cap]"] = 12,
	["[Maj]"] = 13, ["[Ten-Cel]"] = 14, ["[Cel]"] = 15,
	["[Gen-Brig]"] = 16, ["[Gen-Div]"] = 17, ["[Gen-Ex]"] = 18,
	["[SCmdt]"] = 19, ["[Cmdt]"] = 20,
}

H:test("POL-01 escada de patente identica ao legado (PERM-05)", function()
	local count = 0
	for patente, level in pairs(LEGACY) do
		Harness.equal(Policy.GetPatenteLevel(patente), level, patente)
		count += 1
	end
	Harness.equal(count, 20, "quantidade de patentes")
	Harness.equal(Policy.GetPatenteLevel("[Desconhecida]"), 0)
	Harness.equal(Policy.GetPatenteLevel(nil), 0)
end)

H:test("POL-02 time por patente e divisao (LS)", function()
	Harness.equal(Policy.GetTeamFor("[C]", "N/A"), "[C] Civil")
	Harness.equal(Policy.GetTeamFor("[Sd]", "N/A"), "[PR] Praças")
	Harness.equal(Policy.GetTeamFor("[3° Sgt]", "N/A"), "[GD] Graduados")
	Harness.equal(Policy.GetTeamFor("[Asp]", "N/A"), "[OF] Oficiais")
	Harness.equal(Policy.GetTeamFor("[Cmdt]", "N/A"), "[OF] Oficiais")
	-- divisao tem precedencia (dadivisao roda depois de datime)
	Harness.equal(Policy.GetTeamFor("[Sd]", "[CIE]"), "[CIE] Centro de Inteligência do Exército")
	Harness.equal(Policy.GetTeamFor("[Sd]", "[FE]"), "[FE] Forças Especiais")
	Harness.equal(Policy.GetTeamFor("[Sd]", "[Dev]"), "[OF] Oficiais")
	Harness.equal(Policy.GetTeamFor("[Desconhecida]", "N/A"), nil)
end)

H:test("POL-03 admins canonicos por UserId (Q2)", function()
	Harness.truthy(Policy.IsStaff(416122579))
	Harness.truthy(Policy.IsStaff(4315636604))
	Harness.truthy(Policy.IsStaff(8162835602))
	Harness.falsy(Policy.IsStaff(123), "estranho")
	Harness.falsy(Policy.IsOwner(416122579), "owner vazio nesta fase")
	Harness.falsy(Policy.IsReviewer(416122579), "reviewer vazio nesta fase")
end)

H:test("POL-04 grupo desligado nunca resolve rank (Q1)", function()
	Harness.equal(Policy.Group.Enabled, false)
	Harness.equal(Policy.Group.Id, 0)
	Harness.equal(Policy.GetGroupRole(255), nil)
	Harness.equal(Policy.GetGroupRole(nil), nil)
end)

H:test("POL-05 permissoes por nivel seguem o legado", function()
	local level3 = Policy.GetLevelPermissions(3)
	Harness.falsy(table.find(level3, "tools.prancheta"), "Cabo ainda nao")

	local level4 = Policy.GetLevelPermissions(4)
	Harness.truthy(table.find(level4, "tools.prancheta"), "Cabo: prancheta")
	Harness.truthy(table.find(level4, "tools.recrutamento"), "Cabo: recrutamento")
	Harness.falsy(table.find(level4, "tools.segurar"), "Cabo nao segura")

	local level5 = Policy.GetLevelPermissions(5)
	Harness.truthy(table.find(level5, "tools.segurar"), "Sargento: segurar")
	Harness.truthy(table.find(level5, "world.segurar"), "Sargento: world.segurar")
	Harness.falsy(table.find(level5, "world.prisonar"), "Sargento nao prende")

	local level9 = Policy.GetLevelPermissions(9)
	Harness.truthy(table.find(level9, "world.prisonar"), "Aspirante prende")
	Harness.truthy(table.find(level9, "world.torres"), "Aspirante opera torres")
end)

H:test("POL-06 papel por nivel", function()
	Harness.equal(Policy.ResolveRankRole(1), "civil")
	Harness.equal(Policy.ResolveRankRole(2), "praca")
	Harness.equal(Policy.ResolveRankRole(5), "graduado")
	Harness.equal(Policy.ResolveRankRole(9), "oficial")
	Harness.equal(Policy.ResolveRankRole(16), "comando")
end)

H:test("POL-07 heranca de papeis", function()
	local staff = Policy.GetRolePermissions("staff")
	Harness.truthy(table.find(staff, "admin.commands"), "staff admin")
	Harness.truthy(table.find(staff, "admin.ban"), "staff ban")
	Harness.truthy(table.find(staff, "ui.admin_bar"), "staff barra")

	local owner = Policy.GetRolePermissions("owner")
	Harness.truthy(table.find(owner, "admin.commands"), "owner herda staff")
	Harness.truthy(table.find(owner, "data.erase"), "owner erase")

	local reviewer = Policy.GetRolePermissions("reviewer")
	Harness.truthy(table.find(reviewer, "audit.decide"), "reviewer decide")
	Harness.falsy(table.find(reviewer, "admin.commands"), "reviewer nao e admin")

	local civil = Policy.GetRolePermissions("civil")
	Harness.equal(#civil, 0, "civil sem permissoes de papel")
end)

H:test("POL-08 policy congelada", function()
	Harness.throws(function()
		Policy.BasePermissions[1] = "hack"
	end)
	Harness.throws(function()
		Policy.Roles.civil = nil
	end)
end)

H:test("POL-09 catalogo ops.* completo e congelado", function()
	local names = {
		"ops.access", "ops.map", "ops.map.restricted", "ops.divisions",
		"ops.roster", "ops.roster.detail", "ops.trainings", "ops.trainings.manage",
		"ops.board", "ops.broadcast", "ops.agenda.manage", "ops.stats",
		"ops.stats.full", "ops.admin",
	}
	for _, name in ipairs(names) do
		Harness.truthy(Policy.Permissions[name], name)
	end
	Harness.throws(function()
		Policy.Permissions["ops.access"] = nil
	end)
end)

H:test("POL-10 matriz ops.* por nivel de patente", function()
	local function has(level, permission)
		return table.find(Policy.GetLevelPermissions(level), permission) ~= nil
	end
	Harness.falsy(has(1, "ops.access"), "civil nao acessa")
	Harness.truthy(has(2, "ops.access"), "soldado acessa")
	Harness.truthy(has(2, "ops.board"), "soldado le o quadro")
	Harness.falsy(has(4, "ops.map"), "cabo sem mapa")
	Harness.truthy(has(5, "ops.map"), "sargento ve mapa")
	Harness.truthy(has(5, "ops.roster"), "sargento ve efetivo")
	Harness.falsy(has(8, "ops.stats"), "graduado sem estatisticas")
	Harness.truthy(has(9, "ops.stats"), "oficial ve estatisticas")
	Harness.truthy(has(9, "ops.divisions"), "oficial ve divisoes")
	Harness.truthy(has(9, "ops.trainings.manage"), "oficial gerencia treinamento")
	Harness.falsy(has(15, "ops.admin"), "oficial sem painel administrativo")
	Harness.truthy(has(16, "ops.broadcast"), "comando publica")
	Harness.truthy(has(16, "ops.map.restricted"), "comando ve zona restrita")
	Harness.truthy(has(16, "ops.stats.full"), "comando ve economia")
	Harness.falsy(has(20, "ops.admin"), "comando nao ganha ops.admin (e de staff)")
end)

H:test("POL-11 sobreposicoes de divisao", function()
	local function has(division, permission)
		return table.find(Policy.GetDivisionPermissions(division), permission) ~= nil
	end
	Harness.truthy(has("[CIE]", "ops.map.restricted"))
	Harness.truthy(has("[PE]", "ops.roster.detail"))
	Harness.truthy(has("[BAC]", "ops.trainings.manage"))
	Harness.truthy(has("[FE]", "ops.trainings.manage"))
	Harness.falsy(has("[CIE]", "ops.stats"), "divisao nao substitui hierarquia")
	Harness.falsy(has("N/A", "ops.map.restricted"))
	Harness.equal(#Policy.GetDivisionPermissions(nil), 0)
end)

H:finish()
