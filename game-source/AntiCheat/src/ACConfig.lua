--!strict
-- ACConfig: configuracao central do anti-cheat.
-- Modulo puro: nao usa servicos do Roblox e pode rodar em Lune.
-- Tudo aqui e somente leitura: a tabela retornada e congelada em profundidade.

export type RuleConfig = {
	category: string,
	level: string, -- N0..N5 (nivel minimo de evidencia do evento)
	weight: number,
	maxScore: number,
	advisory: boolean,
	decayHalfLife: number?,
	description: string,
}

export type TierConfig = {
	min: number,
	name: string,
	verdict: string,
	referral: string?,
}

export type ScoringConfig = {
	saturation: number,
	decayHalfLifeSeconds: number,
	comboMultiplier: number,
	comboMax: number,
	comboWindowSeconds: number,
	crossRuleWindowSeconds: number,
	crossRuleThreshold: number,
	crossRuleMultiplier: number,
	minEntryScore: number,
	maxEntryScore: number,
	entryMaxAgeSeconds: number,
	stateTtlSeconds: number,
}

export type EvidenceLimits = {
	maxBytes: number,
	maxDepth: number,
	maxKeys: number,
	maxArray: number,
	maxString: number,
	maxKeyLength: number,
}

export type Config = {
	version: string,
	enforce: boolean,
	scoring: ScoringConfig,
	tiers: { TierConfig },
	rules: { [string]: RuleConfig },
	evidence: EvidenceLimits,
	limits: {
		eventsPerSecondPerPlayer: number,
		dedupWindowSeconds: number,
		maxEntriesPerPlayer: number,
		maxBundlesPerPlayerHour: number,
	},
	retention: {
		evidenceDays: number,
		auditDays: number,
	},
}

-- Congela recursivamente; evita que um modulo altere a configuracao de outro.
local function deepFreeze(value: any): any
	if type(value) ~= "table" then
		return value
	end
	for _, child in pairs(value) do
		deepFreeze(child)
	end
	return table.freeze(value)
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

-- Array = chaves 1..n consecutivas. Arrays sao substituidos, nunca mesclados.
local function isArray(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	local max = 0
	for key in pairs(value) do
		if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then
			return false
		end
		count += 1
		if key > max then
			max = key
		end
	end
	return count > 0 and count == max
end

local function merge(base: any, override: any): any
	if type(base) ~= "table" or type(override) ~= "table" then
		return deepCopy(override)
	end
	-- Tabela vazia explicita substitui (ex.: tiers = {} para teste de validacao).
	if next(override) == nil or isArray(base) or isArray(override) then
		return deepCopy(override)
	end
	local merged = deepCopy(base)
	for key, value in pairs(override) do
		if type(value) == "table" and type(merged[key]) == "table" then
			merged[key] = merge(merged[key], value)
		else
			merged[key] = deepCopy(value)
		end
	end
	return merged
end

local ACConfig: any = {
	version = "ac-config-1",

	-- Sombra por padrao: nenhuma punicao automatica ate calibracao.
	enforce = false,
}

ACConfig.scoring = {
	saturation = 100,
	decayHalfLifeSeconds = 60,
	comboMultiplier = 1.15,
	comboMax = 5,
	comboWindowSeconds = 5,
	crossRuleWindowSeconds = 10,
	crossRuleThreshold = 3,
	crossRuleMultiplier = 1.2,
	minEntryScore = 0.5,
	maxEntryScore = 100,
	entryMaxAgeSeconds = 3600,
	stateTtlSeconds = 7200,
}

ACConfig.tiers = {
	{ min = 0, name = "T0", verdict = "Observar", referral = nil },
	{ min = 20, name = "T1", verdict = "Sinalizar", referral = nil },
	{ min = 40, name = "T2", verdict = "Revisar", referral = "ACAuditLog" },
	{ min = 60, name = "T3", verdict = "Encaminhar", referral = "ACReviewQueue" },
	{ min = 80, name = "T4", verdict = "Escalar", referral = "AdminReview" },
}

-- Peso = contribuicao bruta antes da saturacao. Calibrar em modo sombra.
ACConfig.rules = {
	-- Combate
	COMBAT_DMG_NO_LOS = { category = "Combat", level = "N2", weight = 35, maxScore = 100, advisory = false, description = "Dano reportado sem linha de visao valida no servidor" },
	COMBAT_MODTABLE_OVER = { category = "Combat", level = "N2", weight = 40, maxScore = 100, advisory = false, description = "ModTable do cliente acima do teto do servidor" },
	COMBAT_VICTIM_OUT_OF_RANGE = { category = "Combat", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Vitima fora do alcance da arma" },
	COMBAT_FIRE_RATE = { category = "Combat", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Cadencia acima do possivel" },

	-- Movimento
	MOV_SPEED = { category = "Movement", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Velocidade horizontal acima do teto com tolerancia de ping" },
	MOV_TELEPORT = { category = "Movement", level = "N2", weight = 25, maxScore = 100, advisory = false, description = "Salto de posicao sem teleporte autorizado" },
	MOV_FLY_SUSPECT = { category = "Movement", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Sustentacao no ar incompativel com a fisica" },

	-- Remotes e relays
	REMOTE_ARG = { category = "Remote", level = "N1", weight = 5, maxScore = 100, advisory = false, description = "Argumento fora do schema" },
	REMOTE_RATE = { category = "Remote", level = "N1", weight = 5, maxScore = 100, advisory = false, description = "Rate limit excedido" },
	REMOTE_CONTEXT = { category = "Remote", level = "N2", weight = 15, maxScore = 100, advisory = false, description = "Contexto invalido (morto, sem tool, sem rank)" },
	RELAY_RATE = { category = "Remote", level = "N1", weight = 5, maxScore = 100, advisory = false, description = "Relay de efeito em excesso" },
	RELAY_VICTIM_SPOOF = { category = "Remote", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Vitima de efeito nao e jogador valido" },
	RELAY_INSTANCE = { category = "Remote", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Instancia arbitraria em relay" },
	MENU_RESPAWN_RATE = { category = "Remote", level = "N1", weight = 5, maxScore = 100, advisory = false, description = "Respawn forcado repetido" },
	GRENADE_RANGE = { category = "Remote", level = "N1", weight = 10, maxScore = 100, advisory = false, description = "Granada fora de alcance/posicao" },
	GRENADE_POWER = { category = "Remote", level = "N1", weight = 10, maxScore = 100, advisory = false, description = "Impulso de granada fora do limite" },
	EQUIP_SETTINGS_SCHEMA = { category = "Remote", level = "N1", weight = 5, maxScore = 100, advisory = false, description = "Settings/Anim do equip fora do schema" },

	-- Mundo e interacao
	WORLD_DOOR_NOT_OWNED = { category = "World", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Porta fora da lista do servidor" },
	WORLD_DOOR_DISTANCE = { category = "World", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Interacao com porta a distancia" },
	WORLD_GRAB_NO_TOOL = { category = "World", level = "N2", weight = 25, maxScore = 100, advisory = false, description = "Segurar sem a tool" },
	WORLD_GRAB_DISTANCE = { category = "World", level = "N2", weight = 25, maxScore = 100, advisory = false, description = "Segurar alvo a distancia" },
	WORLD_GRAB_RANK = { category = "World", level = "N2", weight = 25, maxScore = 100, advisory = false, description = "Segurar sem rank/time permitido" },
	HEIST_HACK_WITHOUT_STATE = { category = "World", level = "N3", weight = 45, maxScore = 100, advisory = false, description = "Resultado de hack sem estado valido" },
	PRISON_TARGET_MODEL = { category = "World", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Alvo de prisao nao e Player" },
	PRISON_DISTANCE = { category = "World", level = "N2", weight = 25, maxScore = 100, advisory = false, description = "Prisao a distancia sem LOS" },

	-- Economia e persistencia
	ECON_GRANT_NO_SOURCE = { category = "Economy", level = "N3", weight = 50, maxScore = 100, advisory = false, description = "Credito sem fonte/recibo" },
	ECON_RACE_SUSPECT = { category = "Economy", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Escrita concorrente na mesma chave" },
	ECON_DEV_CODE = { category = "Economy", level = "N3", weight = 60, maxScore = 100, advisory = false, description = "Resgate de codigo de teste" },
	DATA_WRITE_CONFLICT = { category = "DataStore", level = "N2", weight = 30, maxScore = 100, advisory = false, description = "Conflito de sessao na persistencia" },
	DATA_UNEXPLAINED_DELTA = { category = "DataStore", level = "N3", weight = 50, maxScore = 100, advisory = false, description = "Delta de valor sem operacao correspondente" },

	-- Administracao
	ADMIN_SENSITIVE = { category = "Admin", level = "N1", weight = 10, maxScore = 100, advisory = false, description = "Comando administrativo sensivel executado" },
	ADMIN_BAN_WITHOUT_EVIDENCE = { category = "Admin", level = "N2", weight = 20, maxScore = 100, advisory = false, description = "Banimento manual sem bundle de evidencia" },

	-- Advisory do cliente (nunca sobe sozinho)
	CLIENT_EXECUTOR = { category = "ClientAdvisory", level = "N0", weight = 5, maxScore = 100, advisory = true, description = "Ambiente de executor detectado no cliente" },
	CLIENT_GUI = { category = "ClientAdvisory", level = "N0", weight = 5, maxScore = 100, advisory = true, description = "GUI injetada no cliente" },
	CLIENT_SPEED = { category = "ClientAdvisory", level = "N0", weight = 8, maxScore = 100, advisory = true, description = "WalkSpeed local diverge do servidor" },
}

ACConfig.evidence = {
	maxBytes = 2048,
	maxDepth = 4,
	maxKeys = 32,
	maxArray = 32,
	maxString = 256,
	maxKeyLength = 64,
}

ACConfig.limits = {
	eventsPerSecondPerPlayer = 64,
	dedupWindowSeconds = 5,
	maxEntriesPerPlayer = 32,
	maxBundlesPerPlayerHour = 5,
}

ACConfig.retention = {
	evidenceDays = 30,
	auditDays = 30,
}

-- Regra conhecida ou nil. Regra desconhecida nunca pontua.
-- Aceita ACConfig.GetRule(id) e cfg:GetRule(id) (a segunda consulta a derivada).
function ACConfig.GetRule(selfOrRuleId: any, maybeRuleId: string?): RuleConfig?
	local config: any = ACConfig
	local ruleId: any = selfOrRuleId
	if type(selfOrRuleId) == "table" then
		config = selfOrRuleId
		ruleId = maybeRuleId
	end
	if type(ruleId) ~= "string" then
		return nil
	end
	return config.rules[ruleId]
end

-- Cópia profunda com overrides (usada por testes e por variantes de servidor).
function ACConfig.WithOverrides(overrides: any): any
	return deepFreeze(merge(ACConfig, overrides))
end

-- Valida a config. Aceita chamada com ponto (valida a base) ou dois-pontos (valida derivada).
function ACConfig.Validate(self: any?): (boolean, { string })
	local config: any = self or ACConfig
	local errors: { string } = {}

	if type(config.version) ~= "string" or config.version == "" then
		table.insert(errors, "version: string nao vazia")
	end
	if type(config.enforce) ~= "boolean" then
		table.insert(errors, "enforce: boolean")
	end

	local scoring = config.scoring
	if type(scoring) ~= "table" then
		table.insert(errors, "scoring: tabela obrigatoria")
	else
		for _, key in { "saturation", "decayHalfLifeSeconds", "comboMultiplier", "comboMax", "comboWindowSeconds", "crossRuleWindowSeconds", "crossRuleThreshold", "crossRuleMultiplier", "minEntryScore", "maxEntryScore", "entryMaxAgeSeconds", "stateTtlSeconds" } do
			local value = scoring[key]
			if type(value) ~= "number" or value ~= value or value <= 0 then
				table.insert(errors, "scoring." .. key .. ": numero positivo")
			end
		end
	end

	local tiers = config.tiers
	if type(tiers) ~= "table" or #tiers == 0 then
		table.insert(errors, "tiers: lista nao vazia")
	else
		if type(tiers[1]) ~= "table" or tiers[1].min ~= 0 then
			table.insert(errors, "tiers: primeiro min deve ser 0")
		end
		local last = -math.huge
		for index, tier in tiers do
			if type(tier) ~= "table" or type(tier.min) ~= "number" then
				table.insert(errors, string.format("tiers[%d]: min numerico", index))
			else
				if tier.min ~= tier.min or math.abs(tier.min) == math.huge then
					table.insert(errors, string.format("tiers[%d]: min finito", index))
				end
				if tier.min <= last then
					table.insert(errors, "tiers: min deve ser estritamente crescente")
				end
				if tier.min < 0 or tier.min > 100 then
					table.insert(errors, "tiers: min fora de 0..100")
				end
				last = tier.min
			end
			if type(tier) == "table" and (type(tier.name) ~= "string" or type(tier.verdict) ~= "string") then
				table.insert(errors, string.format("tiers[%d]: name/verdict string", index))
			end
		end
	end

	if type(config.rules) ~= "table" or next(config.rules) == nil then
		table.insert(errors, "rules: tabela nao vazia")
	else
		for ruleId, rule in pairs(config.rules) do
			if type(ruleId) ~= "string" or ruleId == "" then
				table.insert(errors, "rules: id string")
			end
			if type(rule) ~= "table" then
				table.insert(errors, string.format("rules.%s: tabela", tostring(ruleId)))
				continue
			end
			if type(rule.category) ~= "string" then
				table.insert(errors, string.format("rules.%s.category: string", ruleId))
			end
			if type(rule.level) ~= "string" then
				table.insert(errors, string.format("rules.%s.level: string", ruleId))
			end
			if type(rule.weight) ~= "number" or rule.weight < 0 then
				table.insert(errors, string.format("rules.%s.weight: numero >= 0", ruleId))
			end
			if type(rule.advisory) ~= "boolean" then
				table.insert(errors, string.format("rules.%s.advisory: boolean", ruleId))
			end
		end
	end

	local evidence = config.evidence
	if type(evidence) ~= "table" then
		table.insert(errors, "evidence: tabela obrigatoria")
	else
		if type(evidence.maxBytes) ~= "number" or evidence.maxBytes <= 0 or evidence.maxBytes > 2048 then
			table.insert(errors, "evidence.maxBytes: 1..2048")
		end
	end

	if type(config.retention) ~= "table" or type(config.retention.evidenceDays) ~= "number" or config.retention.evidenceDays < 1 then
		table.insert(errors, "retention.evidenceDays: numero >= 1")
	end

	return #errors == 0, errors
end

return deepFreeze(ACConfig)
