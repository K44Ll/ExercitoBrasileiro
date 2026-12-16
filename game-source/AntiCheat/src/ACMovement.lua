--!strict
-- ACMovement: autoridade de movimento por amostragem no servidor.
--
-- O que faz:
--   * amostra posição/velocidade/estado do personagem a 10 Hz;
--   * compara o deslocamento horizontal com o teto do estado + tolerância de ping;
--   * detecta speed, fly/hover, noclip, teleporte sem grant, impulso e posição inválida;
--   * acumula pontuação de evidência e mitiga (log -> watch -> rubber-band -> restrição);
--   * NUNCA bane, expulsa ou decide punição. Emite Evidence (ACEvidence) para ACEventBus/ACEvidenceStore.
--
-- Staging: game-source/AntiCheat/src/ACMovement.lua (ModuleScript de servidor).
-- Dependência: ACGrants (mesma pasta). ACEvidence é opcional via `configure`.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local AntiCheatFolder = script.Parent :: Instance
local ACGrants = require(AntiCheatFolder:WaitForChild("ACGrants"))

-- ACEvidence é opcional: sem ele, o evento cai no mesmo formato, sem hash.
local ACEvidence: any = nil
local ACEvidenceModule = AntiCheatFolder:FindFirstChild("ACEvidence")
if ACEvidenceModule then
	local ok, loaded = pcall(require, ACEvidenceModule)
	if ok then
		ACEvidence = loaded
	end
end

local ACMovement = {}

-- ===== Tipos públicos =====

-- Espelha ACEvidence.Evidence (schemaVersion 1): formato de evento do ACMovement.
export type EvidenceLike = {
	schemaVersion: number,
	timestamp: number,
	userId: number,
	category: string,
	source: string,
	ruleId: string,
	severity: string,
	confidence: number,
	data: { [any]: any },
	redacted: boolean,
	hash: string,
	ruleVersion: string,
}

export type Anomaly = {
	player: Player,
	kind: string,
	measured: number,
	allowed: number,
	ratio: number?,
	position: Vector3?,
	grant: string?,
	extra: { [string]: string | number | boolean }?,
}

type EvidenceSink = (event: EvidenceLike) -> ()
type MetricsSink = (name: string) -> ()

type Config = {
	mode: string, -- "shadow" (só evidência) | "enforce" (mitiga)
	sampleHz: number,
	windowSeconds: number,
	windowsToFlag: number,
	baseMargin: number,
	pingFactor: number,
	pingFactorMax: number,
	highPing: number,
	runCap: number,
	teleportStudsPerSecond: number,
	teleportMin: number,
	fallStudsPerSecond: number,
	flyUpStuds: number,
	flyAirSeconds: number,
	hoverSeconds: number,
	noclipHz: number,
	impulseVelocity: number,
	impulseGrace: number,
	scoreWatch: number,
	scoreRubber: number,
	scoreRestrict: number,
	decayPer10s: number,
	restrictSeconds: number,
	autoRespawnOnNaN: boolean,
	evidenceSink: EvidenceSink?,
	metricsSink: MetricsSink?,
}

type PlayerState = {
	player: Player,
	character: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	characterConnections: { RBXScriptConnection },
	characterAddedConnection: RBXScriptConnection?,
	lastPos: Vector3,
	lastSafe: Vector3,
	lastClock: number,
	lastSample: number,
	lastDecay: number,
	lastNoclip: number,
	lastMitigation: number,
	lastViolation: number,
	lastEventAt: { [string]: number },
	windowDistance: number,
	windowTime: number,
	overWindows: number,
	airUp: number,
	airTime: number,
	impulseUntil: number,
	score: number,
	watch: boolean,
	restrictedUntil: number,
	mitigations: number,
	evidence: { EvidenceLike },
	eventIds: { string },
	violations: { [string]: number },
}

-- ===== Configuração =====

local DEFAULT_CONFIG: Config = {
	mode = "shadow",
	sampleHz = 10,
	windowSeconds = 0.5,
	windowsToFlag = 2,
	baseMargin = 3,
	pingFactor = 0.5,
	pingFactorMax = 0.25,
	highPing = 0.4,
	runCap = 24,
	teleportStudsPerSecond = 600,
	teleportMin = 60,
	fallStudsPerSecond = 500,
	flyUpStuds = 15,
	flyAirSeconds = 1.0,
	hoverSeconds = 2.0,
	noclipHz = 2,
	impulseVelocity = 500,
	impulseGrace = 1.0,
	scoreWatch = 3,
	scoreRubber = 6,
	scoreRestrict = 10,
	decayPer10s = 1,
	restrictSeconds = 10,
	autoRespawnOnNaN = true,
	evidenceSink = nil,
	metricsSink = nil,
}

local config: Config = table.clone(DEFAULT_CONFIG)

local CONFIG_VERSION = "acmovement-1"

local states: { [Player]: PlayerState } = {}

-- ===== Utilidades =====

local function now(): number
	return os.clock()
end

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isFiniteVector(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

-- ACEvidence rejeita NaN/±inf no payload; troca por um valor finito.
local function finiteOr(value: number, fallback: number): number
	return if isFiniteNumber(value) then value else fallback
end

local function getPing(player: Player): number
	local ok, ping = pcall(player.GetNetworkPing, player)
	if ok and typeof(ping) == "number" and isFiniteNumber(ping) then
		return math.clamp(ping, 0, 1)
	end
	return 0.15 -- estimativa conservadora se a API falhar
end

local function stateLabel(state: PlayerState): string
	return ACGrants.describe(state.player)
end

local function hasACSFlag(character: Model?, name: string): boolean
	if not character then
		return false
	end
	local acsClient = character:FindFirstChild("ACS_Client")
	if acsClient and acsClient:IsA("Configuration") then
		return acsClient:GetAttribute(name) == true
	end
	return false
end

-- Teto do estado. Sinais do ACS só REDUZEM o teto: nunca autorizam acima do
-- máximo legítimo de locomoção (correr = 24).
local function resolveCap(state: PlayerState): number
	local player = state.player
	local cap = config.runCap

	local crouched = ACGrants.hasState(player, "Agachado")
	local prone = ACGrants.hasState(player, "Deitado")
	local injured = ACGrants.hasState(player, "Ferido") or hasACSFlag(state.character, "Injured")
	local collapsed = ACGrants.hasState(player, "Caido") or hasACSFlag(state.character, "Collapsed")

	if prone then
		cap = math.min(cap, 3)
	end
	if crouched then
		cap = math.min(cap, if injured then 4 else 6)
	end
	if injured then
		cap = math.min(cap, 8)
	end
	if collapsed then
		cap = math.min(cap, 3)
	end
	if ACGrants.hasState(player, "Algemado") then
		cap = math.min(cap, 6)
	end
	if ACGrants.hasState(player, "Preso") then
		cap = math.min(cap, 12)
	end
	if hasACSFlag(state.character, "Surrender") then
		cap = math.min(cap, 3)
	end

	local allowance = ACGrants.getSpeedAllowance(player)
	if allowance then
		cap = math.max(cap, allowance)
	end
	return cap
end

local function allowedSpeed(state: PlayerState): number
	local ping = getPing(state.player)
	local factor = math.min(config.pingFactorMax, ping * config.pingFactor)
	return resolveCap(state) * (1 + factor) + config.baseMargin
end

-- ===== Evidência =====

local LEVEL_BY_KIND: { [string]: string } = {
	Speed = "N2",
	Fly = "N2",
	Hover = "N2",
	Noclip = "N2",
	Teleport = "N2",
	Bond = "N2",
	PrisonEscape = "N2",
	Impulse = "N1",
	Integrity = "N3",
}

local RULE_BY_KIND: { [string]: string } = {
	Speed = "MOV_SPEED",
	Fly = "MOV_FLY_SUSPECT",
	Hover = "MOV_FLY_SUSPECT",
	Noclip = "MOV_NOCLIP",
	Teleport = "MOV_TELEPORT",
	Bond = "MOV_BOND",
	PrisonEscape = "MOV_PRISON_ESCAPE",
	Impulse = "MOV_IMPULSE",
	Integrity = "MOV_INTEGRITY",
}

local function levelFor(kind: string, score: number): string
	local base = LEVEL_BY_KIND[kind] or "N2"
	if base == "N2" and score >= 20 then
		return "N4"
	elseif base == "N2" and score >= 10 then
		return "N3"
	end
	return base
end

local SEVERITY_BY_LEVEL: { [string]: string } = {
	N0 = "info",
	N1 = "low",
	N2 = "medium",
	N3 = "high",
	N4 = "critical",
	N5 = "critical",
}

-- Monta o Evidence via ACEvidence; sem ele, devolve o mesmo formato sem hash.
local function buildEvidence(spec: any): EvidenceLike
	if ACEvidence then
		local ok, result = ACEvidence.TryNew(spec)
		if ok and result then
			return result
		end
	end
	return {
		schemaVersion = 1,
		timestamp = spec.timestamp,
		userId = spec.userId,
		category = spec.category,
		source = spec.source,
		ruleId = spec.ruleId,
		severity = spec.severity,
		confidence = spec.confidence,
		data = spec.data,
		redacted = true,
		hash = "",
		ruleVersion = spec.ruleVersion,
	}
end

local function emit(
	state: PlayerState,
	kind: string,
	measured: number,
	allowed: number,
	ratio: number,
	extra: { [string]: string | number | boolean }?
): EvidenceLike
	local humanoid = state.humanoid
	local root = state.root
	local position = if root then root.Position else Vector3.zero
	local level = levelFor(kind, state.score)
	local summary = string.format("%s medido %.1f limite %.1f", kind, measured, allowed)

	local payload: { [any]: any } = {
		level = level,
		summary = summary,
		measured = finiteOr(measured, 1e9),
		allowed = finiteOr(allowed, 0),
		ratio = finiteOr(ratio, 1e9),
		state = stateLabel(state),
		ping = getPing(state.player),
		humanoidState = if humanoid then tostring(humanoid:GetState()) else "nil",
		floor = if humanoid then tostring(humanoid.FloorMaterial) else "nil",
		walkSpeed = if humanoid then humanoid.WalkSpeed else -1,
		jumpPower = if humanoid then humanoid.JumpPower else -1,
		position = string.format("%.1f,%.1f,%.1f", position.X, position.Y, position.Z),
	}
	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end

	local spec = {
		timestamp = os.time(),
		userId = state.player.UserId,
		category = "Movement",
		source = "ACMovement",
		ruleId = RULE_BY_KIND[kind] or ("MOV_" .. string.upper(kind)),
		severity = SEVERITY_BY_LEVEL[level] or "medium",
		confidence = 0.9, -- invariante de servidor
		data = payload,
		ruleVersion = CONFIG_VERSION,
	}

	local event = buildEvidence(spec)

	table.insert(state.evidence, event)
	if #state.evidence > 50 then
		table.remove(state.evidence, 1)
	end
	local identity = if event.hash ~= "" then event.hash else HttpService:GenerateGUID(false)
	table.insert(state.eventIds, identity)
	if #state.eventIds > 50 then
		table.remove(state.eventIds, 1)
	end
	state.violations[event.ruleId] = (state.violations[event.ruleId] or 0) + 1

	local sink = config.evidenceSink
	if sink then
		local ok, err = pcall(sink, event)
		if not ok then
			warn("[ACMovement] evidenceSink falhou:", err)
		end
	else
		warn(string.format(
			"[ACMovement] %s %s user=%d %s",
			level, event.ruleId, event.userId, summary
		))
	end

	local metrics = config.metricsSink
	if metrics then
		pcall(metrics, event.ruleId)
	end

	return event
end


local function pointsFor(kind: string, ratio: number): number
	if kind == "Speed" then
		return math.min(5, math.floor(math.max(0, ratio - 1) * 10) + 1)
	elseif kind == "Fly" or kind == "Hover" then
		return 6
	elseif kind == "Noclip" then
		return 3
	elseif kind == "Teleport" then
		return 4
	elseif kind == "Bond" then
		return 2
	elseif kind == "PrisonEscape" then
		return 8
	elseif kind == "Integrity" then
		return 10
	end
	return 0
end

local function mitigate(state: PlayerState, t: number): ()
	if config.mode ~= "enforce" then
		return
	end
	if t - state.lastMitigation < 2 then
		return
	end
	if state.score < config.scoreRubber then
		return
	end
	if getPing(state.player) > config.highPing or ACGrants.isTrusted(state.player) then
		return -- ping ruim ou admin: só evidência
	end

	local root = state.root
	if not root or not root.Parent then
		return
	end

	state.lastMitigation = t
	state.mitigations += 1

	-- Rubber-band: devolve à última posição segura e zera a velocidade.
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.new(state.lastSafe)
	ACGrants.grant(state.player, ACGrants.Reasons.Reconcile, 1, {
		destination = state.lastSafe,
		radius = 10,
	})

	-- Restrição: trava o limite no teto do estado por alguns segundos.
	if state.score >= config.scoreRestrict then
		local humanoid = state.humanoid
		if humanoid then
			humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, resolveCap(state))
			humanoid.JumpPower = 50
		end
		state.restrictedUntil = math.max(state.restrictedUntil, t + config.restrictSeconds)
	end
end

local function record(
	state: PlayerState,
	kind: string,
	measured: number,
	allowed: number,
	ratio: number,
	extra: { [string]: string | number | boolean }?
): ()
	local t = now()
	-- Deduplicação: no máximo um evento do mesmo tipo a cada 0,5 s.
	if t - (state.lastEventAt[kind] or 0) < 0.5 then
		return
	end
	state.lastEventAt[kind] = t
	state.lastViolation = t

	local points = pointsFor(kind, ratio)
	state.score += points
	if state.score >= config.scoreWatch then
		state.watch = true
	end

	emit(state, kind, measured, allowed, ratio, extra)
	if points > 0 then
		mitigate(state, t)
	end
end

-- ===== Amostragem =====

local function rebase(state: PlayerState, position: Vector3, t: number): ()
	state.lastPos = position
	state.lastSafe = position
	state.lastClock = t
	state.windowDistance = 0
	state.windowTime = 0
	state.overWindows = 0
	state.airUp = 0
	state.airTime = 0
end

local characterCache: { Model } = {}
local characterCacheAt = 0

local function refreshCharacterCache(t: number): ()
	if t - characterCacheAt < 1 then
		return
	end
	characterCacheAt = t
	table.clear(characterCache)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(characterCache, character)
		end
	end
end

local function raycastFilter(state: PlayerState): { Instance }
	local filter: { Instance } = {}
	for _, character in characterCache do
		table.insert(filter, character)
	end
	if state.character then
		table.insert(filter, state.character)
	end
	return filter
end

local function sample(state: PlayerState, t: number): ()
	local character = state.character
	local humanoid = state.humanoid
	local root = state.root
	if not (character and character.Parent and humanoid and humanoid.Parent and root and root.Parent) then
		state.lastClock = t
		return
	end

	if humanoid.Health <= 0 then
		state.lastPos = root.Position
		state.lastSafe = root.Position
		state.lastClock = t
		return
	end

	local position = root.Position
	if not isFiniteVector(position) then
		record(state, "Integrity", math.huge, 0, math.huge)
		if config.autoRespawnOnNaN then
			state.player:LoadCharacter()
		end
		return
	end

	local dt = t - state.lastClock
	if dt <= 0 or dt > 1 then -- pausa do servidor: rebase sem julgar
		state.lastPos = position
		state.lastClock = t
		return
	end

	local delta = position - state.lastPos
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	state.lastPos = position
	state.lastClock = t

	-- Sentado/ancorado: física do assento ou admin freeze.
	if humanoid.SeatPart ~= nil or root.Anchored or ACGrants.hasState(state.player, "Congelado") then
		rebase(state, position, t)
		return
	end

	-- Restrição ativa: reaplica o teto a cada amostra.
	if t < state.restrictedUntil then
		humanoid.WalkSpeed = math.min(humanoid.WalkSpeed, resolveCap(state))
	end

	-- Impulso: velocidade muito acima do normal (explosão/fling). Evidência
	-- apenas; não conta como speed/teleporte.
	if t >= state.impulseUntil then
		local velocity = root.AssemblyLinearVelocity
		local speed = velocity.Magnitude
		if isFiniteNumber(speed) and speed > config.impulseVelocity then
			record(state, "Impulse", speed, config.impulseVelocity, speed / config.impulseVelocity)
			state.impulseUntil = t + config.impulseGrace
			rebase(state, position, t)
			return
		end
	end
	if t < state.impulseUntil then
		rebase(state, position, t)
		return
	end

	-- Teleporte: salto grande em uma amostra. Só é legítimo com grant.
	local teleportThreshold = math.max(config.teleportMin, config.teleportStudsPerSecond * dt)
	local fallThreshold = math.max(config.teleportMin, config.fallStudsPerSecond * dt)
	if horizontal > teleportThreshold or math.abs(delta.Y) > fallThreshold then
		local reason = ACGrants.consume(state.player, position)
		if not reason then
			record(state, "Teleport", delta.Magnitude, 0, math.huge)
		end
		rebase(state, position, t)
		return
	end

	-- Carregado/arrastado: valida vínculo com o portador, não velocidade.
	local bond = ACGrants.getState(state.player, "Carregado") or ACGrants.getState(state.player, "Arrastado")
	if typeof(bond) == "table" then
		local holder: Player? = bond.holder or bond.by
		local holderCharacter = if holder then holder.Character else nil
		local holderRoot: BasePart? = nil
		if holderCharacter then
			local found = holderCharacter:FindFirstChild("HumanoidRootPart")
			if found and found:IsA("BasePart") then
				holderRoot = found
			end
		end
		local distance = if holderRoot then (position - holderRoot.Position).Magnitude else math.huge
		if distance <= 10 then
			rebase(state, position, t)
			return
		end
		record(state, "Bond", distance, 10, distance / 10)
	end

	-- Preso: não sair do raio da cela.
	local prison = ACGrants.getState(state.player, "Preso")
	if typeof(prison) == "table" and prison.center ~= nil then
		local center: Vector3 = prison.center
		local radius: number = if typeof(prison.radius) == "number" then prison.radius else 25
		local distance = (position - center).Magnitude
		if distance > radius then
			record(state, "PrisonEscape", distance, radius, distance / radius)
		end
	end

	-- Fly/hover: soma vertical desde o último contato com o chão.
	if humanoid.FloorMaterial == Enum.Material.Air then
		local humanoidState = humanoid:GetState()
		if humanoidState ~= Enum.HumanoidStateType.Swimming
			and humanoidState ~= Enum.HumanoidStateType.Climbing then
			state.airTime += dt
			state.airUp += math.max(0, delta.Y)
		else
			state.airTime, state.airUp = 0, 0
		end
	else
		state.airTime, state.airUp = 0, 0
	end

	if state.airTime >= config.flyAirSeconds
		and state.airUp >= config.flyUpStuds
		and not ACGrants.getJumpAllowance(state.player) then
		record(state, "Fly", state.airUp, config.flyUpStuds, state.airUp / config.flyUpStuds)
		state.airUp = 0 -- evita repetir o mesmo trecho; record já deduplica
	end

	-- Hover: parado no ar, sem chão abaixo (checagem limitada a 1 Hz).
	if state.airTime >= config.hoverSeconds
		and math.abs(delta.Y) < 2
		and t - (state.lastEventAt.Hover or 0) >= 1 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		params.RespectCanCollide = true
		local ground = Workspace:Raycast(position, Vector3.new(0, -12, 0), params)
		if not ground then
			record(state, "Hover", state.airTime, config.hoverSeconds, state.airTime / config.hoverSeconds)
		end
	end

	-- Noclip: raycast na direção do deslocamento, limitado a 2 Hz.
	refreshCharacterCache(t)
	if horizontal > 0.5 and t - state.lastNoclip >= 1 / config.noclipHz then
		state.lastNoclip = t
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = raycastFilter(state)
		params.RespectCanCollide = true
		local hit = Workspace:Raycast(position - delta, delta, params)
		if hit then
			local depth = -(position - hit.Position):Dot(hit.Normal)
			if depth > 1 then
				record(state, "Noclip", depth, 1, depth)
			end
		end
	end

	-- Velocidade por janela fixa.
	state.windowDistance += horizontal
	state.windowTime += dt
	if state.windowTime < config.windowSeconds then
		return
	end

	local average = state.windowDistance / state.windowTime
	local allowed = allowedSpeed(state)
	local ratio = average / math.max(allowed, 0.001)
	state.windowDistance, state.windowTime = 0, 0

	if ratio > 1 then
		state.overWindows += 1
		if state.overWindows >= config.windowsToFlag then
			record(state, "Speed", average, allowed, ratio)
			state.overWindows = 0
		end
	else
		state.overWindows = 0
		state.lastSafe = position
	end
end

-- ===== Ciclo de vida =====

local function disconnectCharacter(state: PlayerState): ()
	for _, connection in state.characterConnections do
		connection:Disconnect()
	end
	table.clear(state.characterConnections)
end

local function bindCharacter(state: PlayerState, character: Model): ()
	disconnectCharacter(state)
	-- Personagem novo: estados e allowances do antigo não valem mais.
	ACGrants.reset(state.player)
	state.character = character

	local humanoid = character:WaitForChild("Humanoid", 5)
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not humanoid or not root then
		warn("[ACMovement] personagem sem Humanoid/HumanoidRootPart:", state.player.Name)
		return
	end
	state.humanoid = humanoid :: Humanoid
	state.root = root :: BasePart
	state.lastPos = (root :: BasePart).Position
	state.lastSafe = state.lastPos
	state.lastClock = now()
	state.windowDistance, state.windowTime, state.overWindows = 0, 0, 0
	state.airUp, state.airTime = 0, 0
	state.impulseUntil = 0

	ACGrants.spawn(state.player)

	local humanoidTyped = state.humanoid :: Humanoid
	table.insert(state.characterConnections, humanoidTyped.Seated:Connect(function(active, seatPart)
		if active then
			ACGrants.seat(state.player, seatPart)
		else
			ACGrants.unseat(state.player)
		end
	end))
	table.insert(state.characterConnections, humanoidTyped.Died:Connect(function()
		ACGrants.releaseHold(state.player)
	end))
end

local function decay(t: number): ()
	for _, state in states do
		-- Só decai depois de 10 s sem nenhuma violação.
		if state.score > 0 and t - state.lastViolation >= 10 and t - state.lastDecay >= 10 then
			state.lastDecay = t
			state.score = math.max(0, state.score - config.decayPer10s)
		end
	end
end

local heartbeat: RBXScriptConnection? = nil

local function ensureLoop(): ()
	if heartbeat then
		return
	end
	heartbeat = RunService.Heartbeat:Connect(function()
		local t = now()
		for _, state in states do
			if t - state.lastSample >= 1 / config.sampleHz then
				state.lastSample = t
				local ok, err = pcall(sample, state, t)
				if not ok then
					warn("[ACMovement] amostra falhou:", err)
				end
			end
		end
		decay(t)
		ACGrants.prune()
	end)
end

function ACMovement.start(player: Player, character: Model?): ()
	local existing = states[player]
	if existing then
		if character and existing.character ~= character then
			bindCharacter(existing, character)
		end
		return
	end

	local state: PlayerState = {
		player = player,
		character = nil,
		humanoid = nil,
		root = nil,
		characterConnections = {},
		characterAddedConnection = nil,
		lastPos = Vector3.zero,
		lastSafe = Vector3.zero,
		lastClock = now(),
		lastSample = 0,
		lastDecay = 0,
		lastNoclip = 0,
		lastMitigation = -math.huge,
		lastViolation = 0,
		lastEventAt = {},
		windowDistance = 0,
		windowTime = 0,
		overWindows = 0,
		airUp = 0,
		airTime = 0,
		impulseUntil = 0,
		score = 0,
		watch = false,
		restrictedUntil = 0,
		mitigations = 0,
		evidence = {},
		eventIds = {},
		violations = {},
	}
	states[player] = state
	state.characterAddedConnection = player.CharacterAdded:Connect(function(newCharacter: Model)
		bindCharacter(state, newCharacter)
	end)

	if character then
		bindCharacter(state, character)
	elseif player.Character then
		bindCharacter(state, player.Character)
	end
	ensureLoop()
end

function ACMovement.stop(player: Player): ()
	local state: PlayerState? = states[player]
	if not state then
		return
	end
	if state.characterAddedConnection then
		state.characterAddedConnection:Disconnect()
	end
	disconnectCharacter(state)
	states[player] = nil
	ACGrants.clear(player)
end

-- ===== API pública =====

-- Ajusta a configuração (o ACConfig pode chamar no bootstrap).
function ACMovement.configure(overrides: { [string]: any }): ()
	local target = config :: any
	for key, value in overrides do
		target[key] = value
	end
end

-- Concede uma janela de graça (delegado ao ACGrants).
function ACMovement.grant(player: Player, motivo: string, duracao: number?, dados: { [string]: any }?): ()
	ACGrants.grant(player, motivo, duracao, dados)
end

function ACMovement.setState(player: Player, name: string, data: any?): ()
	ACGrants.setState(player, name, data)
end

function ACMovement.clearState(player: Player, name: string): ()
	ACGrants.clearState(player, name)
end

-- Contrato da arquitetura: ACMovement.report(anomaly).
-- Use para eventos detectados por outras camadas de movimento.
function ACMovement.report(anomaly: Anomaly): ()
	local state: PlayerState? = states[anomaly.player]
	if not state then
		return
	end
	record(state, anomaly.kind, anomaly.measured, anomaly.allowed, anomaly.ratio or math.huge, anomaly.extra)
end

function ACMovement.getEvidence(player: Player): { EvidenceLike }
	local state: PlayerState? = states[player]
	if not state then
		return {}
	end
	return table.clone(state.evidence)
end

function ACMovement.getEvidenceIds(player: Player): { string }
	local state: PlayerState? = states[player]
	if not state then
		return {}
	end
	return table.clone(state.eventIds)
end

function ACMovement.getScore(player: Player): number
	local state: PlayerState? = states[player]
	return if state then state.score else 0
end

function ACMovement.isWatched(player: Player): boolean
	local state: PlayerState? = states[player]
	return state ~= nil and state.watch
end

-- Snapshot curto para testes manuais e debug.
function ACMovement.getDebugSnapshot(player: Player): { [string]: any }
	local state: PlayerState? = states[player]
	if not state then
		return { active = false }
	end
	return {
		active = true,
		state = stateLabel(state),
		score = state.score,
		watch = state.watch,
		ping = getPing(player),
		cap = resolveCap(state),
		allowed = allowedSpeed(state),
		mitigations = state.mitigations,
		restricted = now() < state.restrictedUntil,
		violations = table.clone(state.violations),
		evidenceCount = #state.evidence,
	}
end

Players.PlayerRemoving:Connect(function(player: Player)
	ACMovement.stop(player)
end)

return ACMovement
