--!strict
--[[
	Policy - fonte unica de verdade de autorizacao do EB Core.

	Server-only: NUNCA replicar (Contratos EB Core, §6.2).
	Nao ha segredo aqui: IDs de admin e limiares de rank sao configuracao.

	Decisoes do coordenador (2026-12-16):
	  Q1 - suporte a grupo Roblox existe, mas fica DESLIGADO (Id = 0) ate o
	       dono informar o grupo real. Nunca chamar GetRankInGroup(0).
	  Q2 - os 3 UserIds canonicos sao a fonte de verdade desta fase.
	  Q3 - HD Admin nao e integrado.

	Fontes das tabelas de patente/time (rastreabilidade):
	  PatenteLevels   -> ServerScriptService.services.SegurarService.PATENTE_ORDEM
	  TeamsByPatente  -> ServerScriptService.LS.datime
	  TeamsByDivision -> ServerScriptService.LS.dadivisao
	  LevelPermissions:
	    nivel 4 (Cabo+)  -> LS.DaItem (Prancheta/Recrutamento)
	    nivel 5 (Sargento+) -> LS.DaItem (Segurar) + SegurarService
	    nivel 9 (Asp+)   -> PrisaoServer.OFICIAIS + TorreServer.forbiddenRanks
]]

local Policy = {}

Policy.Version = "1.0.0"

-- ===== Identidade administrativa =====

-- Reservado ao criador/dono. Vazio nesta fase: nenhum membro.
Policy.OwnerUserIds = table.freeze({})

-- Admins canonicos desta fase (decisao Q2). Lista unica do jogo.
Policy.StaffUserIds = table.freeze({
	416122579,
	4315636604,
	8162835602,
})

-- Revisores de casos/auditoria. Vazio nesta fase.
Policy.ReviewerUserIds = table.freeze({})

-- ===== Grupo Roblox (Q1) =====

Policy.Group = table.freeze({
	Id = 0,
	Enabled = false,
	MinimumAdminRank = 200,
})

-- ===== Escada de patente (PERM-05) =====

-- Mesma numeracao do SegurarService: [C] = 1 ... [Cmdt] = 20.
-- 0 significa "sem identidade/patente desconhecida".
Policy.PatenteLevels = table.freeze({
	["[C]"] = 1,
	["[Rcr]"] = 2, ["[Sd]"] = 3, ["[Cb]"] = 4,
	["[3° Sgt]"] = 5, ["[2° Sgt]"] = 6, ["[1° Sgt]"] = 7, ["[ST]"] = 8,
	["[Asp]"] = 9, ["[2° Ten]"] = 10, ["[1° Ten]"] = 11, ["[Cap]"] = 12,
	["[Maj]"] = 13, ["[Ten-Cel]"] = 14, ["[Cel]"] = 15,
	["[Gen-Brig]"] = 16, ["[Gen-Div]"] = 17, ["[Gen-Ex]"] = 18,
	["[SCmdt]"] = 19, ["[Cmdt]"] = 20,
})

-- ===== Times =====

Policy.TeamsByPatente = table.freeze({
	["[C]"] = "[C] Civil",
	["[Rcr]"] = "[PR] Praças", ["[Sd]"] = "[PR] Praças", ["[Cb]"] = "[PR] Praças",
	["[3° Sgt]"] = "[GD] Graduados", ["[2° Sgt]"] = "[GD] Graduados",
	["[1° Sgt]"] = "[GD] Graduados", ["[ST]"] = "[GD] Graduados",
	["[Asp]"] = "[OF] Oficiais", ["[2° Ten]"] = "[OF] Oficiais",
	["[1° Ten]"] = "[OF] Oficiais", ["[Cap]"] = "[OF] Oficiais",
	["[Maj]"] = "[OF] Oficiais", ["[Ten-Cel]"] = "[OF] Oficiais",
	["[Cel]"] = "[OF] Oficiais", ["[Gen-Brig]"] = "[OF] Oficiais",
	["[Gen-Div]"] = "[OF] Oficiais", ["[Gen-Ex]"] = "[OF] Oficiais",
	["[SCmdt]"] = "[OF] Oficiais", ["[Cmdt]"] = "[OF] Oficiais",
})

Policy.TeamsByDivision = table.freeze({
	["[CIE]"] = "[CIE] Centro de Inteligência do Exército",
	["[BAC]"] = "[BAC] Comandos",
	["[FE]"] = "[FE] Forças Especiais",
	["[PE]"] = "[PE] Polícia do Exército",
	["[Dev]"] = "[OF] Oficiais",
	["[Co-Dev]"] = "[OF] Oficiais",
})

-- Sobreposicoes de divisao (09 - Centro de Operacoes §6.3):
-- NAO substituem a hierarquia de patente; apenas acrescentam permissoes.
Policy.DivisionPermissions = table.freeze({
	["[CIE]"] = table.freeze({ "ops.map.restricted" }),
	["[PE]"] = table.freeze({ "ops.roster.detail" }),
	["[BAC]"] = table.freeze({ "ops.trainings.manage" }),
	["[FE]"] = table.freeze({ "ops.trainings.manage" }),
})

-- ===== Catalogo de permissoes =====

Policy.Permissions = table.freeze({
	["admin.commands"] = "Usar comandos administrativos",
	["admin.ban"] = "Aplicar banimentos",
	["audit.read"] = "Consultar a trilha de auditoria",
	["audit.decide"] = "Decidir casos de revisao",
	["economy.grant"] = "Conceder dinheiro",
	["economy.debit"] = "Debitar dinheiro de outro jogador",
	["economy.transfer"] = "Enviar PIX",
	["economy.configure"] = "Alterar configuracao economica",
	["data.erase"] = "Apagar dados de jogador (RTBF)",
	["world.prisonar"] = "Prender jogadores",
	["world.segurar"] = "Algemar/segurar jogadores",
	["world.recrutar"] = "Recrutar jogadores",
	["world.torres"] = "Operar testes das torres",
	["world.heist"] = "Participar do assalto a joalheria",
	["tools.prancheta"] = "Receber a Prancheta",
	["tools.recrutamento"] = "Receber a ferramenta de Recrutamento",
	["tools.segurar"] = "Receber a ferramenta de Segurar",
	["ui.admin_bar"] = "Ver a barra de admin",
	-- Centro de Operacoes (Equipe 8). Catalogo em 09 - Centro de Operacoes §6.1.
	["ops.access"] = "Abrir o Centro de Operacoes",
	["ops.map"] = "Ver o mapa do complexo",
	["ops.map.restricted"] = "Ver detalhe de zonas restritas",
	["ops.divisions"] = "Ver situacao das divisoes",
	["ops.roster"] = "Ver efetivo online nominal",
	["ops.roster.detail"] = "Ver detalhe sensivel do efetivo",
	["ops.trainings"] = "Ver treinamentos",
	["ops.trainings.manage"] = "Abrir/encerrar treinamentos",
	["ops.board"] = "Ler comunicados e agenda",
	["ops.broadcast"] = "Publicar/fixar comunicados",
	["ops.agenda.manage"] = "Gerenciar a agenda",
	["ops.stats"] = "Ver estatisticas agregadas",
	["ops.stats.full"] = "Ver estatistica economica",
	["ops.admin"] = "Painel administrativo do Centro de Operacoes",
})

-- Permissoes de todos os jogadores carregados.
Policy.BasePermissions = table.freeze({
	"economy.transfer",
	"world.heist",
})

-- Permissoes por nivel minimo de patente (ver cabecalho para a fonte).
Policy.LevelPermissions = table.freeze({
	[2] = table.freeze({ "ops.access", "ops.board" }),
	[4] = table.freeze({ "tools.prancheta", "tools.recrutamento", "world.recrutar" }),
	[5] = table.freeze({ "tools.segurar", "world.segurar", "ops.map", "ops.roster", "ops.trainings" }),
	[9] = table.freeze({ "world.prisonar", "world.torres", "ops.divisions", "ops.stats", "ops.trainings.manage" }),
	[16] = table.freeze({ "ops.map.restricted", "ops.roster.detail", "ops.stats.full", "ops.agenda.manage", "ops.broadcast" }),
})
Policy.LevelThresholds = table.freeze({ 2, 4, 5, 9, 16 })

-- ===== Papeis =====

Policy.Roles = table.freeze({
	civil = table.freeze({ permissions = table.freeze({}) }),
	praca = table.freeze({ inherits = table.freeze({ "civil" }) }),
	graduado = table.freeze({ inherits = table.freeze({ "praca" }) }),
	oficial = table.freeze({ inherits = table.freeze({ "graduado" }) }),
	comando = table.freeze({ inherits = table.freeze({ "oficial" }) }),
	reviewer = table.freeze({
		inherits = table.freeze({ "civil" }),
		permissions = table.freeze({ "audit.read", "audit.decide" }),
	}),
	staff = table.freeze({
		inherits = table.freeze({ "comando" }),
		permissions = table.freeze({
			"admin.commands",
			"admin.ban",
			"economy.grant",
			"economy.debit",
			"audit.read",
			"ui.admin_bar",
			"ops.access", "ops.map", "ops.map.restricted", "ops.divisions",
			"ops.roster", "ops.roster.detail", "ops.trainings", "ops.trainings.manage",
			"ops.board", "ops.broadcast", "ops.agenda.manage", "ops.stats",
			"ops.stats.full", "ops.admin",
		}),
	}),
	owner = table.freeze({
		inherits = table.freeze({ "staff" }),
		permissions = table.freeze({ "data.erase", "economy.configure", "audit.decide" }),
	}),
})

-- Ordem de exibicao/precedencia de papel (maior primeiro).
Policy.RoleOrder = table.freeze({
	"owner", "staff", "reviewer", "comando", "oficial", "graduado", "praca", "civil",
})

-- ===== Funcoes puras =====

function Policy.IsOwner(userId: any): boolean
	return type(userId) == "number" and table.find(Policy.OwnerUserIds, userId) ~= nil
end

function Policy.IsStaff(userId: any): boolean
	return type(userId) == "number" and table.find(Policy.StaffUserIds, userId) ~= nil
end

function Policy.IsReviewer(userId: any): boolean
	return type(userId) == "number" and table.find(Policy.ReviewerUserIds, userId) ~= nil
end

function Policy.GetPatenteLevel(patente: any): number
	if type(patente) ~= "string" then
		return 0
	end
	return Policy.PatenteLevels[patente] or 0
end

function Policy.GetTeamFor(patente: any, division: any): string?
	if type(division) == "string" then
		local byDivision = Policy.TeamsByDivision[division]
		if byDivision then
			return byDivision
		end
	end
	if type(patente) == "string" then
		return Policy.TeamsByPatente[patente]
	end
	return nil
end

function Policy.GetDivisionPermissions(division: any): { string }
	if type(division) ~= "string" then
		return {}
	end
	return Policy.DivisionPermissions[division] or {}
end

-- Permissoes do papel com heranca (sem ciclo).
local roleCache: { [string]: { string } } = {}

local function collectRole(role: string, visiting: { [string]: boolean }): { string }
	local cached = roleCache[role]
	if cached then
		return cached
	end
	if visiting[role] then
		error("Policy: heranca circular no papel " .. role)
	end
	local spec = Policy.Roles[role]
	if not spec then
		return {}
	end
	visiting[role] = true
	local result: { string } = {}
	for _, parent in ipairs(spec.inherits or {}) do
		for _, permission in ipairs(collectRole(parent, visiting)) do
			table.insert(result, permission)
		end
	end
	for _, permission in ipairs(spec.permissions or {}) do
		table.insert(result, permission)
	end
	visiting[role] = nil
	roleCache[role] = result
	return result
end

function Policy.GetRolePermissions(role: any): { string }
	if type(role) ~= "string" then
		return {}
	end
	return collectRole(role, {})
end

function Policy.GetLevelPermissions(level: any): { string }
	local result: { string } = {}
	if type(level) ~= "number" or level ~= level then
		return result
	end
	for _, threshold in ipairs(Policy.LevelThresholds) do
		if level >= threshold then
			for _, permission in ipairs(Policy.LevelPermissions[threshold]) do
				table.insert(result, permission)
			end
		end
	end
	return result
end

function Policy.ResolveRankRole(level: number): string
	if level >= 16 then
		return "comando"
	elseif level >= 9 then
		return "oficial"
	elseif level >= 5 then
		return "graduado"
	elseif level >= 2 then
		return "praca"
	end
	return "civil"
end

-- Suporte a grupo: DESLIGADO enquanto Enabled = false ou Id = 0 (Q1).
function Policy.GetGroupRole(rank: any): string?
	if not Policy.Group.Enabled or Policy.Group.Id <= 0 then
		return nil
	end
	if type(rank) ~= "number" or rank ~= rank then
		return nil
	end
	if rank >= Policy.Group.MinimumAdminRank then
		return "staff"
	end
	return nil
end

return Policy
