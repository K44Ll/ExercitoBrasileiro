--!strict
-- ACDecisionEngine: score por jogador com decaimento, saturacao e combos.
-- Nenhum tier pune: a saida e um veredito + encaminhamento. A acao
-- (kick/ban) pertence ao ACActionExecutor, nunca a este modulo.
-- Modulo puro: relogio injetavel, sem servicos do Roblox.

export type RuleConfig = {
	category: string?,
	weight: number,
	maxScore: number?,
	advisory: boolean?,
	decayHalfLife: number?,
}

export type ScoringConfig = {
	saturation: number?,
	decayHalfLifeSeconds: number?,
	comboMultiplier: number?,
	comboMax: number?,
	comboWindowSeconds: number?,
	crossRuleWindowSeconds: number?,
	crossRuleThreshold: number?,
	crossRuleMultiplier: number?,
	minEntryScore: number?,
	maxEntryScore: number?,
	entryMaxAgeSeconds: number?,
}

export type TierConfig = {
	min: number,
	name: string,
	verdict: string,
	referral: string?,
}

export type EngineConfig = {
	rules: { [string]: RuleConfig },
	scoring: ScoringConfig?,
	tiers: { TierConfig },
	limits: { maxEntriesPerPlayer: number? }?,
}

export type Contribution = {
	ruleId: string,
	category: string,
	score: number,
	hits: number,
	advisory: boolean,
}

export type Decision = {
	userId: number,
	score: number, -- 0..100
	tier: number, -- 0..4 (indice do tier)
	tierName: string,
	verdict: string,
	referral: string?,
	advisoryOnly: boolean,
	comboMultiplier: number,
	contributions: { Contribution },
	reasons: { string },
}

type Entry = {
	ruleId: string,
	score: number,
	hits: number,
	lastSeen: number,
	halfLife: number?,
}

type PlayerState = {
	rules: { [string]: Entry },
	lastTouch: number,
}

local DEFAULTS: ScoringConfig = {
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
}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local ACDecisionEngine: any = {}
local Engine = {}
Engine.__index = Engine

-- Resolve o scoring: campos ausentes/invalidos caem no default.
local function resolveScoring(overrides: any): any
	local resolved = {}
	for key, default in pairs(DEFAULTS) do
		local value = if type(overrides) == "table" then overrides[key] else nil
		if type(value) == "number" and isFinite(value) and value > 0 then
			resolved[key] = value
		else
			resolved[key] = default
		end
	end
	return resolved
end

function ACDecisionEngine.New(config: EngineConfig, clock: (() -> number)?): any
	if type(config) ~= "table" then
		error("[ACDecisionEngine] config invalida: tabela obrigatoria", 2)
	end
	if type(config.rules) ~= "table" then
		error("[ACDecisionEngine] config invalida: rules", 2)
	end
	if type(config.tiers) ~= "table" or #config.tiers == 0 then
		error("[ACDecisionEngine] config invalida: tiers", 2)
	end

	local tiers = table.clone(config.tiers)
	for index, tier in tiers do
		if type(tier) ~= "table" or type(tier.min) ~= "number" or type(tier.name) ~= "string" or type(tier.verdict) ~= "string" then
			error(string.format("[ACDecisionEngine] config invalida: tiers[%d]", index), 2)
		end
	end
	table.sort(tiers, function(a: TierConfig, b: TierConfig): boolean
		return a.min < b.min
	end)
	if tiers[1].min > 0 then
		-- Nao mutar a tabela original (pode estar congelada): troca a referencia.
		tiers[1] = { min = 0, name = tiers[1].name, verdict = tiers[1].verdict, referral = tiers[1].referral }
	end

	if clock ~= nil and type(clock) ~= "function" then
		error("[ACDecisionEngine] config invalida: clock deve ser funcao", 2)
	end

	local maxEntries = 32
	local limits = config.limits
	if type(limits) == "table" and type(limits.maxEntriesPerPlayer) == "number" then
		maxEntries = math.max(1, math.floor(limits.maxEntriesPerPlayer))
	end

	return setmetatable({
		_config = config,
		_scoring = resolveScoring(config.scoring),
		_tiers = tiers,
		_clock = clock or os.clock,
		_players = {},
		_maxEntries = maxEntries,
	}, Engine)
end

local function entryHalfLife(self: any, entry: Entry): number
	return entry.halfLife or self._scoring.decayHalfLifeSeconds
end

-- Aceita apenas instante finito; caso contrario usa o relogio injetado.
local function resolveNow(self: any, now: number?): number
	if type(now) == "number" and isFinite(now) then
		return now
	end
	return self._clock()
end

-- Remove entradas expiradas/irrelevantes e limita o total por jogador.
function Engine._Prune(self: any, state: PlayerState, now: number): ()
	for ruleId, entry in pairs(state.rules) do
		if entry.score < self._scoring.minEntryScore or (now - entry.lastSeen) > self._scoring.entryMaxAgeSeconds then
			state.rules[ruleId] = nil
		end
	end
	local ids = {}
	for ruleId in pairs(state.rules) do
		table.insert(ids, ruleId)
	end
	if #ids <= self._maxEntries then
		return
	end
	table.sort(ids, function(a: string, b: string): boolean
		return state.rules[a].score > state.rules[b].score
	end)
	for index = self._maxEntries + 1, #ids do
		state.rules[ids[index]] = nil
	end
end

function Engine._TierFor(self: any, score: number): any
	local chosen = self._tiers[1]
	local chosenIndex = 0
	for index, tier in self._tiers do
		if score >= tier.min then
			chosen = tier
			chosenIndex = index - 1
		else
			break
		end
	end
	return { config = chosen, index = chosenIndex }
end

function Engine._Decision(self: any, userId: number, now: number): Decision
	local state = self._players[userId]
	local contributions: { Contribution } = {}
	local reasons: { string } = {}
	local raw = 0
	local activeCount = 0
	local advisoryCount = 0
	local recentRules = 0
	local windowStart = now - self._scoring.crossRuleWindowSeconds

	if state then
		for ruleId, entry in pairs(state.rules) do
			local dt = math.max(0, now - entry.lastSeen)
			local projected = entry.score * (0.5 ^ (dt / entryHalfLife(self, entry)))
			if projected >= self._scoring.minEntryScore then
				local rule = self._config.rules[ruleId]
				local advisory = type(rule) == "table" and rule.advisory == true
				activeCount += 1
				if advisory then
					advisoryCount += 1
				end
				if entry.lastSeen >= windowStart then
					recentRules += 1
				end
				table.insert(contributions, {
					ruleId = ruleId,
					category = if type(rule) == "table" and type(rule.category) == "string" then rule.category else "Unknown",
					score = projected,
					hits = entry.hits,
					advisory = advisory,
				})
				raw += projected
			end
		end
	end

	table.sort(contributions, function(a: Contribution, b: Contribution): boolean
		return a.score > b.score
	end)
	while #contributions > 8 do
		table.remove(contributions)
	end

	local crossCombo = if recentRules >= self._scoring.crossRuleThreshold then self._scoring.crossRuleMultiplier else 1
	local saturated = self._scoring.saturation * (1 - math.exp(-raw / self._scoring.saturation))
	local total = math.clamp(saturated * crossCombo, 0, 100)
	local rounded = math.floor(total + 0.5)
	local tier = self:_TierFor(rounded)

	local advisoryOnly = activeCount > 0 and advisoryCount == activeCount
	local referral = tier.config.referral
	if advisoryOnly or raw == 0 then
		referral = nil
	end

	if crossCombo > 1 then
		table.insert(reasons, string.format("combo entre regras x%.2f", crossCombo))
	end
	if advisoryOnly then
		table.insert(reasons, "somente sinais advisory (N0): sem encaminhamento")
	end
	if #contributions > 0 then
		table.insert(reasons, string.format("%d regra(s) ativa(s); principal: %s", activeCount, contributions[1].ruleId))
	end

	return {
		userId = userId,
		score = rounded,
		tier = tier.index,
		tierName = tier.config.name,
		verdict = tier.config.verdict,
		referral = referral,
		advisoryOnly = advisoryOnly,
		comboMultiplier = crossCombo,
		contributions = contributions,
		reasons = reasons,
	}
end

-- Registra um evento e devolve a decisao atualizada.
-- Evento invalido ou regra desconhecida nao altera o estado.
function Engine.Observe(self: any, event: any, now: number?): Decision
	local time = resolveNow(self, now)
	local userId = if type(event) == "table" then event.userId else nil
	local ruleId = if type(event) == "table" then event.ruleId else nil
	if type(userId) ~= "number" or not isFinite(userId) or userId < 0 or userId ~= math.floor(userId) then
		return self:_Decision(0, time)
	end
	if type(ruleId) ~= "string" or ruleId == "" then
		return self:_Decision(userId, time)
	end
	local rule = self._config.rules[ruleId]
	if type(rule) ~= "table" then
		return self:_Decision(userId, time)
	end

	local state = self._players[userId]
	if not state then
		state = { rules = {}, lastTouch = time }
		self._players[userId] = state
	end
	state.lastTouch = time
	self:_Prune(state, time)

	local entry = state.rules[ruleId]
	if not entry then
		entry = { ruleId = ruleId, score = 0, hits = 0, lastSeen = time, halfLife = rule.decayHalfLife }
		state.rules[ruleId] = entry
	end

	-- Decaimento desde a ultima ocorrencia.
	local dt = math.max(0, time - entry.lastSeen)
	entry.score = entry.score * (0.5 ^ (dt / entryHalfLife(self, entry)))
	entry.lastSeen = time

	-- Combo por repeticao da mesma regra.
	if dt <= self._scoring.comboWindowSeconds then
		entry.hits += 1
	else
		entry.hits = 1
	end

	local confidence = event.confidence
	if type(confidence) ~= "number" or not isFinite(confidence) then
		confidence = 1
	end
	confidence = math.clamp(confidence, 0, 1)

	local combo = self._scoring.comboMultiplier ^ math.min(entry.hits - 1, self._scoring.comboMax - 1)
	local maxScore = if type(rule.maxScore) == "number" then rule.maxScore else self._scoring.maxEntryScore
	entry.score = math.min(maxScore, entry.score + (rule.weight * confidence * combo))

	return self:_Decision(userId, time)
end

-- Leitura sem mutacao: projeta o decaimento e devolve a decisao.
function Engine.Decide(self: any, userId: number, now: number?): Decision
	local time = resolveNow(self, now)
	if type(userId) ~= "number" or not isFinite(userId) or userId < 0 then
		return self:_Decision(0, time)
	end
	return self:_Decision(userId, time)
end

function Engine.Reset(self: any, userId: number): ()
	self._players[userId] = nil
end

function Engine.ResetAll(self: any): ()
	self._players = {}
end

-- Limpeza de estados ociosos (chamar periodicamente pelo bootstrap).
function Engine.Prune(self: any, now: number?): ()
	local time = resolveNow(self, now)
	for userId, state in pairs(self._players) do
		if (time - state.lastTouch) > self._scoring.stateTtlSeconds then
			self._players[userId] = nil
		end
	end
end

function Engine.StateCount(self: any): number
	local count = 0
	for _ in pairs(self._players) do
		count += 1
	end
	return count
end

return ACDecisionEngine
