--!strict
--[[
	OpsCenterSchema - contrato de dados, catalogo e validacao do Centro de Operacoes.

	Contrato: vault/14 - EB Evolution/09 - Centro de Operacoes.md
	Consumidores: OpsCenterService (servidor) e o cliente do Centro (Equipe 6/8).

	Modulo puro: sem servicos do Roblox e sem require de irmaos. Roda no
	servidor e e testavel em Lune (C:\Users\Dell\.local\bin\lune.exe).

	O que este modulo NAO faz: autorizar jogador. A autorizacao real e sempre do
	PermissionService. As tabelas de "proposta" daqui (Tiers, LevelGrants,
	DivisionOverlays, ProposedPermissionsFor) descrevem a politica sugerida para
	a Equipe 1 codificar em Policy; o OpsCenterService nunca as usa como fonte de
	permissao - ele pergunta Has(player, permissao) ao PermissionService.

	Convencoes:
	  - ids de tela: "Ops.<Tela>" (estaveis, registrados no InterfaceService);
	  - ids de zona: curtos e estaveis ("qg", "academia", ...);
	  - tempos em segundos Unix (o Bootstrap injeta um clock os.time-like);
	  - texto de jogador sempre passa pelo textFilter do servidor antes de exibir.
]]

local OpsCenterSchema = {}

OpsCenterSchema.Version = "0.1.0"

-- ===== Limites =====

OpsCenterSchema.Limits = table.freeze({
	AnnouncementTitle = 64,
	AnnouncementBody = 512,
	AnnouncementList = 50,
	AgendaTitle = 64,
	AgendaDescription = 256,
	AgendaList = 100,
	TrainingMaxActive = 12,
	TrainingSeats = 60,
	TrainingInstructor = 32,
	RosterPageSize = 12,
	RosterPageSizeMax = 24,
	FilterLength = 32,
	NoteLength = 120,
	IdLength = 48,
	AuditQueryLimit = 25,
})

-- ===== Codigos de erro estaveis do Centro =====

OpsCenterSchema.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	DENIED = "DENIED",
	NOT_FOUND = "NOT_FOUND",
	LIMIT_REACHED = "LIMIT_REACHED",
	DUPLICATE = "DUPLICATE",
	CONFLICT = "CONFLICT",
	COOLDOWN = "COOLDOWN",
	NOT_READY = "NOT_READY",
	STORE_UNAVAILABLE = "STORE_UNAVAILABLE",
	UNKNOWN_SCREEN = "UNKNOWN_SCREEN",
	UNKNOWN_ACTION = "UNKNOWN_ACTION",
	INTERNAL = "INTERNAL",
})

-- ===== Enums =====

local function enumMap(list: { { id: string, label: string } }): ({ [string]: string }, { string })
	local map: { [string]: string } = {}
	local order: { string } = {}
	for _, item in ipairs(list) do
		map[item.id] = item.label
		table.insert(order, item.id)
	end
	return table.freeze(map), table.freeze(order)
end

OpsCenterSchema.Priorities, OpsCenterSchema.PriorityOrder = enumMap({
	{ id = "normal", label = "Normal" },
	{ id = "important", label = "Importante" },
	{ id = "urgent", label = "Urgente" },
})

OpsCenterSchema.AgendaKinds, OpsCenterSchema.AgendaKindOrder = enumMap({
	{ id = "formatura", label = "Formatura" },
	{ id = "treinamento", label = "Treinamento" },
	{ id = "cerimonia", label = "Cerimônia" },
	{ id = "operacao", label = "Operação" },
	{ id = "reuniao", label = "Reunião" },
	{ id = "outro", label = "Outro" },
})

OpsCenterSchema.ZoneStatuses, OpsCenterSchema.ZoneStatusOrder = enumMap({
	{ id = "operational", label = "Operacional" },
	{ id = "training", label = "Em treinamento" },
	{ id = "incident", label = "Ocorrência" },
	{ id = "restricted", label = "Restrita" },
	{ id = "closed", label = "Fechada" },
	{ id = "unknown", label = "Sem dados" },
})

OpsCenterSchema.TrainingStatuses, OpsCenterSchema.TrainingStatusOrder = enumMap({
	{ id = "scheduled", label = "Programado" },
	{ id = "active", label = "Ativo" },
	{ id = "finished", label = "Encerrado" },
})

OpsCenterSchema.IncidentSeverities, OpsCenterSchema.IncidentSeverityOrder = enumMap({
	{ id = "baixa", label = "Baixa" },
	{ id = "media", label = "Média" },
	{ id = "alta", label = "Alta" },
	{ id = "critica", label = "Crítica" },
})

OpsCenterSchema.RsvpStatuses, OpsCenterSchema.RsvpOrder = enumMap({
	{ id = "yes", label = "Confirmado" },
	{ id = "no", label = "Ausente" },
	{ id = "maybe", label = "Talvez" },
})

OpsCenterSchema.ViewStates, OpsCenterSchema.ViewStateOrder = enumMap({
	{ id = "ready", label = "Pronto" },
	{ id = "empty", label = "Vazio" },
	{ id = "degraded", label = "Degradado" },
	{ id = "denied", label = "Negado" },
	{ id = "error", label = "Erro" },
})

-- ===== Audiencias (quem recebe comunicado/agenda) =====

OpsCenterSchema.Audiences = table.freeze({
	tropa = table.freeze({ id = "tropa", label = "Tropa", minLevel = 2 }),
	oficiais = table.freeze({ id = "oficiais", label = "Oficiais", minLevel = 9 }),
	comando = table.freeze({ id = "comando", label = "Comando", minLevel = 16 }),
})

OpsCenterSchema.AudienceOrder = table.freeze({ "tropa", "oficiais", "comando" })

-- ===== Catalogo de permissoes do Centro (proposta para Policy) =====

-- Ordem = menor privilegio -> maior. A autorizacao real continua no
-- PermissionService; esta tabela so documenta e valida o catalogo.
OpsCenterSchema.Permissions = table.freeze({
	access = "ops.access",
	board = "ops.board",
	map = "ops.map",
	mapRestricted = "ops.map.restricted",
	roster = "ops.roster",
	rosterDetail = "ops.roster.detail",
	divisions = "ops.divisions",
	trainings = "ops.trainings",
	trainingsManage = "ops.trainings.manage",
	stats = "ops.stats",
	statsFull = "ops.stats.full",
	broadcast = "ops.broadcast",
	agendaManage = "ops.agenda.manage",
	admin = "ops.admin",
	audit = "audit.read",
})

OpsCenterSchema.PermissionCatalog = table.freeze({
	{ id = "ops.access", label = "Abrir o Centro de Operações" },
	{ id = "ops.board", label = "Ler comunicados e agenda" },
	{ id = "ops.map", label = "Ver o mapa do complexo" },
	{ id = "ops.map.restricted", label = "Ver detalhe de zonas restritas" },
	{ id = "ops.roster", label = "Ver efetivo online nominal" },
	{ id = "ops.roster.detail", label = "Ver detalhe sensível do efetivo" },
	{ id = "ops.divisions", label = "Ver situação das divisões" },
	{ id = "ops.trainings", label = "Ver treinamentos" },
	{ id = "ops.trainings.manage", label = "Abrir/encerrar treinamentos" },
	{ id = "ops.stats", label = "Ver estatísticas agregadas" },
	{ id = "ops.stats.full", label = "Ver estatísticas completas" },
	{ id = "ops.broadcast", label = "Publicar comunicados" },
	{ id = "ops.agenda.manage", label = "Gerenciar a agenda" },
	{ id = "ops.admin", label = "Painel administrativo do Centro" },
	{ id = "audit.read", label = "Consultar a trilha de auditoria (EB Core)" },
})

-- ===== Hierarquia proposta por patente/time =====
-- level segue Policy.PatenteLevels (1 = [C] ... 20 = [Cmdt]).

OpsCenterSchema.Tiers = table.freeze({
	{ id = "praca", label = "Praças", minLevel = 2, maxLevel = 4, team = "[PR] Praças" },
	{ id = "graduado", label = "Graduados", minLevel = 5, maxLevel = 8, team = "[GD] Graduados" },
	{ id = "oficial", label = "Oficiais", minLevel = 9, maxLevel = 15, team = "[OF] Oficiais" },
	{ id = "comando", label = "Comando", minLevel = 16, maxLevel = 20, team = "[OF] Oficiais" },
})

-- Concessoes por nivel minimo (proposta para Policy).
OpsCenterSchema.LevelGrants = table.freeze({
	{ minLevel = 2, permissions = table.freeze({ "ops.access", "ops.board" }) },
	{ minLevel = 5, permissions = table.freeze({ "ops.map", "ops.roster", "ops.trainings" }) },
	{ minLevel = 9, permissions = table.freeze({ "ops.divisions", "ops.stats", "ops.trainings.manage" }) },
	{ minLevel = 16, permissions = table.freeze({
		"ops.map.restricted", "ops.roster.detail", "ops.stats.full", "ops.agenda.manage", "ops.broadcast",
	}) },
})

-- Sobreposicoes por divisao (a divisao vem do IdentityService, ex. "[CIE]").
OpsCenterSchema.DivisionOverlays = table.freeze({
	["[CIE]"] = table.freeze({ "ops.map.restricted" }),
	["[PE]"] = table.freeze({ "ops.roster.detail" }),
	["[BAC]"] = table.freeze({ "ops.trainings.manage" }),
	["[FE]"] = table.freeze({ "ops.trainings.manage" }),
})

OpsCenterSchema.TeamOverlays = table.freeze({
	-- Times de divisao herdam a sobreposicao acima pelo campo division do Identity.
})

local ALL_PERMISSIONS: { string } = {}
for _, entry in ipairs(OpsCenterSchema.PermissionCatalog) do
	table.insert(ALL_PERMISSIONS, entry.id)
end

-- PROPOSTA de politica. Nao usar para autorizar em runtime: o servico pergunta
-- ao PermissionService. Existe para testes de coerencia e para a documentacao.
function OpsCenterSchema.ProposedPermissionsFor(level: number?, division: string?, role: string?): { [string]: boolean }
	local result: { [string]: boolean } = {}
	if type(level) ~= "number" then
		return result
	end
	for _, grant in ipairs(OpsCenterSchema.LevelGrants) do
		if level >= grant.minLevel then
			for _, permission in ipairs(grant.permissions) do
				result[permission] = true
			end
		end
	end
	if type(division) == "string" then
		local overlay = OpsCenterSchema.DivisionOverlays[division]
		if overlay then
			for _, permission in ipairs(overlay) do
				result[permission] = true
			end
		end
	end
	if role == "reviewer" then
		result["audit.read"] = true
	end
	if role == "staff" or role == "owner" then
		result["ops.admin"] = true
		result["audit.read"] = true
	end
	if role == "owner" then
		for _, permission in ipairs(ALL_PERMISSIONS) do
			result[permission] = true
		end
	end
	return result
end

function OpsCenterSchema.TierForLevel(level: any): any?
	if type(level) ~= "number" then
		return nil
	end
	for _, tier in ipairs(OpsCenterSchema.Tiers) do
		if level >= tier.minLevel and level <= tier.maxLevel then
			return tier
		end
	end
	return nil
end

function OpsCenterSchema.AudienceForLevel(level: any): string?
	if type(level) ~= "number" then
		return nil
	end
	local best: string? = nil
	for _, id in ipairs(OpsCenterSchema.AudienceOrder) do
		if level >= OpsCenterSchema.Audiences[id].minLevel then
			best = id
		end
	end
	return best
end

-- ===== Telas =====
-- permission = autorizacao exigida pelo InterfaceService/PermissionService.
-- payloadBudget = maxPayloadBytes registrado no InterfaceService.
-- states = estados que a tela pode assumir (alem do padrao).

OpsCenterSchema.ScreenIds = table.freeze({
	Overview = "Ops.Overview",
	Map = "Ops.Map",
	Divisions = "Ops.Divisions",
	Roster = "Ops.Roster",
	Trainings = "Ops.Trainings",
	Announcements = "Ops.Announcements",
	Agenda = "Ops.Agenda",
	Stats = "Ops.Stats",
	Admin = "Ops.Admin",
})

OpsCenterSchema.Screens = table.freeze({
	{
		id = "Ops.Overview", title = "Visão Geral", order = 10, permission = "ops.access",
		icon = "map", refreshSeconds = 30, payloadBudget = 4096,
		emptyState = "Sem dados operacionais.", degradable = true,
	},
	{
		id = "Ops.Map", title = "Mapa do Complexo", order = 20, permission = "ops.map",
		icon = "map", refreshSeconds = 20, payloadBudget = 8192,
		emptyState = "Complexo sem zonas publicadas.", degradable = true,
	},
	{
		id = "Ops.Divisions", title = "Situação das Divisões", order = 30, permission = "ops.divisions",
		icon = "esquadrao", refreshSeconds = 30, payloadBudget = 4096,
		emptyState = "Nenhuma divisão com efetivo.", degradable = true,
	},
	{
		id = "Ops.Roster", title = "Efetivo Online", order = 40, permission = "ops.roster",
		icon = "jogador", refreshSeconds = 30, payloadBudget = 8192,
		emptyState = "Nenhum militar online.", degradable = true,
	},
	{
		id = "Ops.Trainings", title = "Treinamentos", order = 50, permission = "ops.trainings",
		icon = "prancheta", refreshSeconds = 30, payloadBudget = 4096,
		emptyState = "Nenhum treinamento ativo.", degradable = true,
	},
	{
		id = "Ops.Announcements", title = "Comunicados", order = 60, permission = "ops.board",
		icon = "info", refreshSeconds = 60, payloadBudget = 8192,
		emptyState = "Nenhum comunicado.", degradable = true,
	},
	{
		id = "Ops.Agenda", title = "Agenda", order = 70, permission = "ops.board",
		icon = "relogio", refreshSeconds = 60, payloadBudget = 8192,
		emptyState = "Agenda vazia.", degradable = true,
	},
	{
		id = "Ops.Stats", title = "Estatísticas", order = 80, permission = "ops.stats",
		icon = "info", refreshSeconds = 60, payloadBudget = 8192,
		emptyState = "Sem métricas coletadas.", degradable = true,
	},
	{
		id = "Ops.Admin", title = "Administração", order = 90, permission = "ops.admin",
		icon = "ajustes", refreshSeconds = 120, payloadBudget = 4096,
		emptyState = "Sem informação administrativa.", degradable = false,
	},
})

-- ===== Acoes (cliente -> servidor) =====
-- Chave: "<screenId>:<action>". permission = exigida para a acao.
-- cooldown = segundos por jogador. write = persiste / audita.

OpsCenterSchema.ActionSpecs = table.freeze({
	["Ops.Announcements:markRead"] = table.freeze({ screen = "Ops.Announcements", permission = "ops.board", cooldown = 0.5, write = true }),
	["Ops.Announcements:publish"] = table.freeze({ screen = "Ops.Announcements", permission = "ops.broadcast", cooldown = 15, write = true }),
	["Ops.Announcements:pin"] = table.freeze({ screen = "Ops.Announcements", permission = "ops.broadcast", cooldown = 2, write = true }),
	["Ops.Agenda:addEntry"] = table.freeze({ screen = "Ops.Agenda", permission = "ops.agenda.manage", cooldown = 5, write = true }),
	["Ops.Agenda:removeEntry"] = table.freeze({ screen = "Ops.Agenda", permission = "ops.agenda.manage", cooldown = 2, write = true }),
	["Ops.Agenda:rsvp"] = table.freeze({ screen = "Ops.Agenda", permission = "ops.board", cooldown = 1, write = true }),
	["Ops.Trainings:start"] = table.freeze({ screen = "Ops.Trainings", permission = "ops.trainings.manage", cooldown = 5, write = true }),
	["Ops.Trainings:finish"] = table.freeze({ screen = "Ops.Trainings", permission = "ops.trainings.manage", cooldown = 2, write = true }),
	["Ops.Trainings:enlist"] = table.freeze({ screen = "Ops.Trainings", permission = "ops.trainings", cooldown = 1, write = true }),
	["Ops.Roster:setFilter"] = table.freeze({ screen = "Ops.Roster", permission = "ops.roster", cooldown = 0.2, write = false }),
	["Ops.Map:selectZone"] = table.freeze({ screen = "Ops.Map", permission = "ops.map", cooldown = 0.2, write = false }),
	["Ops.Admin:queryAudit"] = table.freeze({ screen = "Ops.Admin", permission = "ops.admin", cooldown = 3, write = false }),
	["Ops.Admin:refresh"] = table.freeze({ screen = "Ops.Admin", permission = "ops.admin", cooldown = 1, write = false }),
})

function OpsCenterSchema.GetActionSpec(screenId: any, action: any): any?
	if type(screenId) ~= "string" or type(action) ~= "string" then
		return nil
	end
	return OpsCenterSchema.ActionSpecs[screenId .. ":" .. action]
end

function OpsCenterSchema.GetScreen(screenId: any): any?
	if type(screenId) ~= "string" then
		return nil
	end
	for _, screen in ipairs(OpsCenterSchema.Screens) do
		if screen.id == screenId then
			return screen
		end
	end
	return nil
end

-- ===== Zonas do complexo (mapa interativo esquematico) =====
-- map.x/map.y sao coordenadas normalizadas (0..1) do mapa 2D - nao sao o
-- mundo 3D. sensitivity: public | internal | restricted.
-- division, quando existe, restringe o detalhe da zona aquela divisao.

OpsCenterSchema.Zones = table.freeze({
	{ id = "qg", name = "Quartel-General", kind = "comando", sensitivity = "internal", map = { x = 0.28, y = 0.10 }, description = "Gabinete do comando e sala de situação." },
	{ id = "torre", name = "Torre de Observação", kind = "seguranca", sensitivity = "internal", map = { x = 0.72, y = 0.10 }, description = "Vigilância do perímetro e do pátio." },
	{ id = "patio", name = "Pátio de Formaturas", kind = "cerimonial", sensitivity = "public", map = { x = 0.50, y = 0.28 }, description = "Formaturas, cerimônias e instrução geral." },
	{ id = "academia", name = "Academia de Formação", kind = "formacao", sensitivity = "public", map = { x = 0.18, y = 0.44 }, description = "Cursos, exames e instrução teórica." },
	{ id = "enfermaria", name = "Enfermaria", kind = "saude", sensitivity = "public", map = { x = 0.50, y = 0.44 }, description = "Atendimento médico e recuperação." },
	{ id = "cie", name = "Base do CIE", kind = "inteligencia", sensitivity = "restricted", division = "CIE", map = { x = 0.82, y = 0.44 }, description = "Centro de Inteligência do Exército." },
	{ id = "garagem", name = "Garagem e Logística", kind = "logistica", sensitivity = "internal", map = { x = 0.18, y = 0.60 }, description = "Viaturas, carga e depósito." },
	{ id = "pe", name = "Quartel da Polícia do Exército", kind = "seguranca", sensitivity = "restricted", division = "PE", map = { x = 0.50, y = 0.60 }, description = "Polícia do Exército e custódia." },
	{ id = "bac", name = "Centro de Comandos", kind = "operacoes", sensitivity = "restricted", division = "BAC", map = { x = 0.82, y = 0.60 }, description = "Comandos e operações especiais." },
	{ id = "armaria", name = "Armarias", kind = "seguranca", sensitivity = "restricted", map = { x = 0.18, y = 0.78 }, description = "Controle de armamento e munição." },
	{ id = "prisao", name = "Prisão Militar", kind = "seguranca", sensitivity = "restricted", division = "PE", map = { x = 0.50, y = 0.78 }, description = "Custódia disciplinar." },
	{ id = "fe", name = "Base das Forças Especiais", kind = "operacoes", sensitivity = "restricted", division = "FE", map = { x = 0.82, y = 0.78 }, description = "Forças Especiais." },
	{ id = "portaria", name = "Portaria Principal", kind = "acesso", sensitivity = "public", map = { x = 0.50, y = 0.92 }, description = "Controle de entrada e saída do complexo." },
})

OpsCenterSchema.ZonesById = (function()
	local map: { [string]: any } = {}
	for _, zone in ipairs(OpsCenterSchema.Zones) do
		map[zone.id] = zone
	end
	return table.freeze(map)
end)()

function OpsCenterSchema.GetZone(zoneId: any): any?
	if type(zoneId) ~= "string" then
		return nil
	end
	return OpsCenterSchema.ZonesById[zoneId]
end

-- ===== Divisoes =====
-- tag e o valor que o IdentityService devolve em identity.division.

OpsCenterSchema.Divisions = table.freeze({
	{ code = "CIE", tag = "[CIE]", name = "Centro de Inteligência do Exército", team = "[CIE] Centro de Inteligência do Exército", priority = 1 },
	{ code = "BAC", tag = "[BAC]", name = "Comandos", team = "[BAC] Comandos", priority = 2 },
	{ code = "FE", tag = "[FE]", name = "Forças Especiais", team = "[FE] Forças Especiais", priority = 3 },
	{ code = "PE", tag = "[PE]", name = "Polícia do Exército", team = "[PE] Polícia do Exército", priority = 4 },
	{ code = "GERAL", tag = "N/A", name = "Quadro Geral", team = "[OF] Oficiais", priority = 5 },
})

OpsCenterSchema.DivisionsByCode = (function()
	local map: { [string]: any } = {}
	for _, division in ipairs(OpsCenterSchema.Divisions) do
		map[division.code] = division
	end
	return table.freeze(map)
end)()

-- Mapeia identity.division (tag) para a divisao do Centro. Desconhecidas
-- (inclui [Dev], [Co-Dev] e N/A) caem em GERAL.
function OpsCenterSchema.GetDivisionFor(divisionTag: any): any
	if type(divisionTag) == "string" then
		for _, division in ipairs(OpsCenterSchema.Divisions) do
			if division.tag == divisionTag then
				return division
			end
		end
	end
	return OpsCenterSchema.DivisionsByCode.GERAL
end

function OpsCenterSchema.GetDivision(code: any): any?
	if type(code) ~= "string" then
		return nil
	end
	return OpsCenterSchema.DivisionsByCode[code]
end

-- ===== Cursos de treinamento =====

OpsCenterSchema.Courses = table.freeze({
	{ id = "BASIC", name = "Formação Básica", minLevel = 2 },
	{ id = "PRACA", name = "Curso de Praças", minLevel = 3 },
	{ id = "CORPORAL", name = "Curso de Cabo", minLevel = 4 },
	{ id = "SERGEANT", name = "Curso de Sargento", minLevel = 5 },
	{ id = "OFFICER", name = "Curso de Oficial", minLevel = 9 },
	{ id = "COMMAND", name = "Curso de Comando", minLevel = 16 },
	{ id = "CIE", name = "Especialização CIE", minLevel = 5 },
	{ id = "BAC", name = "Especialização Comandos", minLevel = 5 },
	{ id = "FE", name = "Especialização Forças Especiais", minLevel = 5 },
	{ id = "PE", name = "Especialização Polícia do Exército", minLevel = 5 },
})

OpsCenterSchema.CoursesById = (function()
	local map: { [string]: any } = {}
	for _, course in ipairs(OpsCenterSchema.Courses) do
		map[course.id] = course
	end
	return table.freeze(map)
end)()

function OpsCenterSchema.GetCourse(courseId: any): any?
	if type(courseId) ~= "string" then
		return nil
	end
	return OpsCenterSchema.CoursesById[courseId]
end

-- ===== Eventos de dominio publicados pelo Centro =====

OpsCenterSchema.Events = table.freeze({
	Started = "OpsCenter.Started",
	Stopped = "OpsCenter.Stopped",
	Opened = "OpsCenter.Opened",
	Closed = "OpsCenter.Closed",
	AnnouncementPublished = "OpsCenter.AnnouncementPublished",
	AnnouncementRead = "OpsCenter.AnnouncementRead",
	AgendaChanged = "OpsCenter.AgendaChanged",
	TrainingStarted = "OpsCenter.TrainingStarted",
	TrainingEnlisted = "OpsCenter.TrainingEnlisted",
	TrainingFinished = "OpsCenter.TrainingFinished",
	ActionDenied = "OpsCenter.ActionDenied",
	Degraded = "OpsCenter.Degraded",
})

OpsCenterSchema.EventOrder = table.freeze({
	"OpsCenter.Started", "OpsCenter.Stopped", "OpsCenter.Opened", "OpsCenter.Closed",
	"OpsCenter.AnnouncementPublished", "OpsCenter.AnnouncementRead", "OpsCenter.AgendaChanged",
	"OpsCenter.TrainingStarted", "OpsCenter.TrainingEnlisted", "OpsCenter.TrainingFinished",
	"OpsCenter.ActionDenied", "OpsCenter.Degraded",
})

-- ===== Texto =====

-- Normaliza texto: trim, remove controles (opcionalmente preserva \n),
-- limita tamanho. Retorna nil para entrada invalida - nunca lanca.
function OpsCenterSchema.CleanText(value: any, maxLength: number, allowNewlines: boolean?): string?
	if type(value) ~= "string" then
		return nil
	end
	local text = string.match(value, "^%s*(.-)%s*$") :: string
	if allowNewlines then
		text = string.gsub(text, "\r\n", "\n")
		text = string.gsub(text, "\r", "\n")
		text = string.gsub(text, "[%z\1-\9\11\12\14-\31\127]", "")
		text = string.gsub(text, "\n\n\n+", "\n\n")
	else
		text = string.gsub(text, "%s+", " ")
		text = string.gsub(text, "%c", "")
	end
	if text == "" or #text > maxLength then
		return nil
	end
	return text
end

-- ===== Validadores =====
-- Retorno: (ok, campoInvalido?, valorNormalizado?)

function OpsCenterSchema.ValidateAnnouncement(spec: any): (boolean, string?, any?)
	if type(spec) ~= "table" then
		return false, "spec"
	end
	local title = OpsCenterSchema.CleanText(spec.title, OpsCenterSchema.Limits.AnnouncementTitle, false)
	if title == nil or #title < 3 then
		return false, "title"
	end
	local body = OpsCenterSchema.CleanText(spec.body, OpsCenterSchema.Limits.AnnouncementBody, true)
	if body == nil or #body < 3 then
		return false, "body"
	end
	local priority = spec.priority or "normal"
	if OpsCenterSchema.Priorities[priority] == nil then
		return false, "priority"
	end
	local audience = spec.audience or "tropa"
	if OpsCenterSchema.Audiences[audience] == nil then
		return false, "audience"
	end
	local expiresAt = spec.expiresAt
	if expiresAt ~= nil and (type(expiresAt) ~= "number" or not math.isfinite(expiresAt) or expiresAt <= 0) then
		return false, "expiresAt"
	end
	return true, nil, table.freeze({
		title = title,
		body = body,
		priority = priority,
		audience = audience,
		expiresAt = expiresAt,
		pinned = spec.pinned == true,
	})
end

function OpsCenterSchema.ValidateAgendaEntry(spec: any): (boolean, string?, any?)
	if type(spec) ~= "table" then
		return false, "spec"
	end
	local title = OpsCenterSchema.CleanText(spec.title, OpsCenterSchema.Limits.AgendaTitle, false)
	if title == nil or #title < 3 then
		return false, "title"
	end
	local description = nil
	if spec.description ~= nil then
		description = OpsCenterSchema.CleanText(spec.description, OpsCenterSchema.Limits.AgendaDescription, true)
		if description == nil then
			return false, "description"
		end
	end
	local kind = spec.kind or "outro"
	if OpsCenterSchema.AgendaKinds[kind] == nil then
		return false, "kind"
	end
	if type(spec.startsAt) ~= "number" or not math.isfinite(spec.startsAt) then
		return false, "startsAt"
	end
	local durationMin = spec.durationMin or 60
	if type(durationMin) ~= "number" or not math.isfinite(durationMin) or durationMin < 15 or durationMin > 480 then
		return false, "durationMin"
	end
	local audience = spec.audience or "tropa"
	if OpsCenterSchema.Audiences[audience] == nil then
		return false, "audience"
	end
	local zoneId = spec.zoneId
	if zoneId ~= nil and OpsCenterSchema.GetZone(zoneId) == nil then
		return false, "zoneId"
	end
	return true, nil, table.freeze({
		title = title,
		description = description,
		kind = kind,
		startsAt = spec.startsAt,
		durationMin = math.floor(durationMin),
		audience = audience,
		zoneId = zoneId,
	})
end

function OpsCenterSchema.ValidateTraining(spec: any): (boolean, string?, any?)
	if type(spec) ~= "table" then
		return false, "spec"
	end
	local course = OpsCenterSchema.GetCourse(spec.course)
	if course == nil then
		return false, "course"
	end
	if OpsCenterSchema.GetZone(spec.location) == nil then
		return false, "location"
	end
	local seats = spec.seats or 12
	if type(seats) ~= "number" or seats ~= math.floor(seats) or seats < 1 or seats > OpsCenterSchema.Limits.TrainingSeats then
		return false, "seats"
	end
	local startsAt = spec.startsAt
	if startsAt ~= nil and (type(startsAt) ~= "number" or not math.isfinite(startsAt)) then
		return false, "startsAt"
	end
	return true, nil, table.freeze({
		course = course.id,
		location = spec.location,
		seats = seats,
		startsAt = startsAt,
	})
end

function OpsCenterSchema.ValidateRosterFilter(spec: any, limits: any?): (boolean, string?, any?)
	if spec == nil then
		spec = {}
	end
	if type(spec) ~= "table" then
		return false, "spec"
	end
	local maxPage = 1000
	local query = ""
	local maxFilter = (limits and limits.FilterLength) or OpsCenterSchema.Limits.FilterLength
	if spec.query ~= nil then
		if type(spec.query) ~= "string" then
			return false, "query"
		end
		local trimmed = string.match(spec.query, "^%s*(.-)%s*$") :: string
		if #trimmed > maxFilter then
			return false, "query"
		end
		query = OpsCenterSchema.CleanText(trimmed, maxFilter, false) or ""
	end
	local page = spec.page or 1
	if type(page) ~= "number" or page ~= math.floor(page) or page < 1 or page > maxPage then
		return false, "page"
	end
	local team = spec.team
	if team ~= nil and (type(team) ~= "string" or #team > 64) then
		return false, "team"
	end
	local division = spec.division
	if division ~= nil and OpsCenterSchema.GetDivision(division) == nil then
		return false, "division"
	end
	local sort = spec.sort or "patente"
	if sort ~= "patente" and sort ~= "nome" then
		return false, "sort"
	end
	return true, nil, table.freeze({
		query = query,
		page = page,
		team = team,
		division = division,
		sort = sort,
	})
end

function OpsCenterSchema.ValidateId(id: any): boolean
	return type(id) == "string" and #id > 0 and #id <= OpsCenterSchema.Limits.IdLength
end

function OpsCenterSchema.ValidateRsvpStatus(status: any): boolean
	return type(status) == "string" and OpsCenterSchema.RsvpStatuses[status] ~= nil
end

function OpsCenterSchema.ValidateAuditQuery(filter: any, limit: any?): (boolean, string?, any?)
	if filter == nil then
		filter = {}
	end
	if type(filter) ~= "table" then
		return false, "filter"
	end
	local sanitized: { [string]: any } = {}
	for _, field in ipairs({ "category", "type", "outcome" }) do
		local value = filter[field]
		if value ~= nil then
			local text = OpsCenterSchema.CleanText(value, 32, false)
			if text == nil then
				return false, field
			end
			sanitized[field] = text
		end
	end
	for _, field in ipairs({ "actorUid", "targetUid" }) do
		local value = filter[field]
		if value ~= nil then
			if type(value) ~= "number" or value ~= math.floor(value) or value <= 0 then
				return false, field
			end
			sanitized[field] = value
		end
	end
	local resolvedLimit = limit or 10
	if type(resolvedLimit) ~= "number" or resolvedLimit ~= math.floor(resolvedLimit) or resolvedLimit < 1
		or resolvedLimit > OpsCenterSchema.Limits.AuditQueryLimit then
		return false, "limit"
	end
	return true, nil, { filter = sanitized, limit = resolvedLimit }
end

return OpsCenterSchema
