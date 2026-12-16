-- ACBootstrap.server.lua
-- Script de servidor (RunContext = Server). Liga o AntiCheat em MODO SOMBRA.
-- Nao pune: observa, registra e encaminha para revisao. Nenhum kick/ban aqui.
--
-- Ordem de load (dependencias reais entre modulos):
--   ACConfig -> ACEvidence -> ACEventBus -> ACValidate -> ACRateLimiter
--   -> ACRemoteGuard -> ACGrants -> ACMovement -> ACDecisionEngine
--   -> ACSignalReceiver
--
-- Hierarquia esperada no Studio:
--   ServerScriptService.AntiCheat.ACBootstrap (Script)
--   ServerScriptService.AntiCheat.src.<Modulo> (ModuleScripts)
-- Tambem funciona com o Script dentro de src/ (resolve a pasta sozinho).
--
-- Reverter: desabilitar este Script ou a pasta AntiCheat. Nada mais e alterado.

local Players = game:GetService("Players")

-- Flags operacionais: rollback granular sem apagar codigo.
local ENABLED = true
local ENABLE_MOVEMENT = true
local ENABLE_GUARD = true
local ENABLE_ENGINE = true
local ENABLE_SIGNALS = true
local ENFORCE = false -- modo sombra obrigatorio nesta etapa
local MODULE_TIMEOUT = 15

if not ENABLED then
	return
end

local root = script.Parent
local modulesFolder = root:FindFirstChild("src") or root

local function log(message)
	print("[AntiCheat] " .. message)
end

-- Carrega um ModuleScript com erro isolado: um modulo quebrado nao derruba o resto.
local function loadModule(name)
	local instance = modulesFolder:FindFirstChild(name)
	if not instance then
		instance = modulesFolder:WaitForChild(name, MODULE_TIMEOUT)
	end
	if not instance then
		warn("[AntiCheat] modulo ausente: " .. name)
		return nil
	end
	local ok, result = pcall(require, instance)
	if not ok then
		warn("[AntiCheat] falha ao carregar " .. name .. ": " .. tostring(result))
		return nil
	end
	log("modulo carregado: " .. name)
	return result
end

local ACConfig = loadModule("ACConfig")
local ACEvidence = loadModule("ACEvidence")
local ACEventBus = loadModule("ACEventBus")
local ACValidate = loadModule("ACValidate")
local ACRateLimiter = loadModule("ACRateLimiter")
local ACRemoteGuard = loadModule("ACRemoteGuard")
local ACGrants = loadModule("ACGrants")
local ACMovement = loadModule("ACMovement")
local ACDecisionEngine = loadModule("ACDecisionEngine")
local ACSignalReceiver = loadModule("ACSignalReceiver")
local ACRemoteRegistry = loadModule("ACRemoteRegistry")
local ACRuntime = loadModule("ACRuntime")

log(("dependencias: config=%s evidence=%s bus=%s validate=%s limiter=%s guard=%s grants=%s movement=%s decision=%s signals=%s"):format(
	tostring(ACConfig ~= nil), tostring(ACEvidence ~= nil), tostring(ACEventBus ~= nil),
	tostring(ACValidate ~= nil), tostring(ACRateLimiter ~= nil), tostring(ACRemoteGuard ~= nil),
	tostring(ACGrants ~= nil), tostring(ACMovement ~= nil), tostring(ACDecisionEngine ~= nil),
	tostring(ACSignalReceiver ~= nil)
))

local config = nil
if ACConfig then
	local ok, result = pcall(ACConfig.WithOverrides, { enforce = ENFORCE })
	if ok then
		config = result
	else
		warn("[AntiCheat] ACConfig.WithOverrides falhou: " .. tostring(result))
	end
end

local bus = nil
if ACEventBus then
	local ok, result = pcall(ACEventBus.New)
	if ok then
		bus = result
		ACEventBus.SetErrorHandler(function(message)
			warn("[AntiCheat][bus] " .. tostring(message))
		end)
	else
		warn("[AntiCheat] ACEventBus.New falhou: " .. tostring(result))
	end
end

local engine = nil
if ENABLE_ENGINE and ACDecisionEngine and config then
	local ok, result = pcall(ACDecisionEngine.New, config)
	if ok then
		engine = result
		log("decision engine pronto (tiers nao punem: apenas veredito/encaminhamento)")
	else
		warn("[AntiCheat] ACDecisionEngine.New falhou: " .. tostring(result))
	end
end

-- Classifica eventos de remote nos IDs de regra do ACConfig.
-- Eventos do guard chegam como REMOTE_<NOME>; o motivo fino vira a regra.
local function ruleFor(event)
	if type(event.ruleId) == "string" and config and config:GetRule(event.ruleId) then
		return event.ruleId
	end
	local reason = if type(event.evidence) == "table" then event.evidence.reason else nil
	if type(reason) ~= "string" then
		return nil
	end
	if string.find(reason, "^arg%d:") or reason == "arity" then
		return "REMOTE_ARG"
	end
	if string.find(reason, "^rate:") then
		return "REMOTE_RATE"
	end
	if reason == "not-player" then
		return "REMOTE_CONTEXT"
	end
	return "REMOTE_CONTEXT"
end

-- Consome um evento de segurança. Em sombra, apenas registra e pontua.
local function handleEvent(event)
	if type(event) ~= "table" or type(event.userId) ~= "number" then
		return
	end
	local ruleId = ruleFor(event)
	log(("[%s] %s user=%d %s"):format(
		tostring(event.level or "?"),
		tostring(event.ruleId or "?"),
		event.userId,
		tostring(event.summary or "")
	))
	if engine and ruleId then
		local decision = engine:Observe({
			userId = event.userId,
			ruleId = ruleId,
			confidence = event.trust or 1,
		}, os.clock())
		if decision.referral ~= nil then
			log(("[decisao] user=%d score=%d tier=%s -> %s (sombra: sem acao)"):format(
				event.userId, decision.score, decision.tierName, decision.referral
			))
		end
	end
end

local busConnection = nil
if bus then
	busConnection = bus:SubscribeAll(function(event)
		local ok, err = pcall(handleEvent, event)
		if not ok then
			warn("[AntiCheat] handler de evento falhou: " .. tostring(err))
		end
	end)
end

-- ── Remote guard (observacao) ────────────────────────────────
local guard = nil
if ENABLE_GUARD and ACRemoteGuard then
	-- ACRemoteGuard exporta o proprio Guard: o construtor e .new (minusculo).
	local ok, result = pcall(ACRemoteGuard.new, {
		enforce = ENFORCE,
		discover = false,
		eventBus = bus,
		logger = function(message)
			log("guard: " .. tostring(message))
		end,
	})
	if ok then
		guard = result
		pcall(guard.start, guard)
		pcall(guard.setEnabled, guard, true)
		log("remote guard em observacao (registros por sistema ficam para a etapa de enforcement)")
	else
		warn("[AntiCheat] ACRemoteGuard.new falhou: " .. tostring(result))
	end
end

-- ── Schemas dos remotes (registro apenas; sem attach) ───────
-- Enforcement continua desligado: as flags do topo nao mudam aqui.
if guard and ACRemoteRegistry then
	local ok, report = pcall(ACRemoteRegistry.install, guard)
	if ok and type(report) == "table" then
		if ACRuntime then
			ACRuntime.publish(guard, report.registrations)
		end
		log(("remote registry: %d registrados, %d ignorados (attach pendente por sistema)"):format(
			#(report.registered or {}),
			report.skippedCount or 0
		))
	else
		warn("[AntiCheat] ACRemoteRegistry.install falhou: " .. tostring(report))
	end
end

-- ── Sinais advisory do cliente (recebidos no servidor) ──────
-- O receiver cria o RemoteEvent AntiCheatReport e emite o nonce da sessao.
-- Roda no servidor, antes de qualquer jogador entrar.
local receiver = nil
if ENABLE_SIGNALS and ACSignalReceiver then
	local ok, result = pcall(ACSignalReceiver.new, {
		eventBus = bus,
		evidence = ACEvidence,
		decision = engine,
		config = config,
		discover = false,
		logger = function(...)
			local parts = {}
			for index = 1, select("#", ...) do
				parts[index] = tostring(select(index, ...))
			end
			log("signals: " .. table.concat(parts, " "))
		end,
	})
	if ok then
		receiver = result
		local startedOk, started = pcall(receiver.start, receiver)
		if startedOk and started then
			log("signal receiver ativo (AntiCheatReport criado; confianca advisory <= 0.2)")
		else
			warn("[AntiCheat] ACSignalReceiver.start falhou: " .. tostring(started))
		end
	else
		warn("[AntiCheat] ACSignalReceiver.new falhou: " .. tostring(result))
	end
end

-- ── Movement authority (sombra) ─────────────────────────────
local movementConnections = {}
local playerAddedConnection = nil
local playerRemovingConnection = nil

local function stopMovement(player)
	local connection = movementConnections[player]
	if connection then
		connection:Disconnect()
		movementConnections[player] = nil
	end
	if ACMovement then
		pcall(ACMovement.stop, player)
	end
end

local function startMovement(player)
	if not (ENABLE_MOVEMENT and ACMovement) then
		return
	end
	local ok, err = pcall(ACMovement.start, player, player.Character)
	if not ok then
		warn("[AntiCheat] ACMovement.start falhou: " .. tostring(err))
	end
	if movementConnections[player] then
		return
	end
	movementConnections[player] = player.CharacterAdded:Connect(function(character)
		local okStart, errStart = pcall(ACMovement.start, player, character)
		if not okStart then
			warn("[AntiCheat] ACMovement.start (respawn) falhou: " .. tostring(errStart))
		end
	end)
end

if ENABLE_MOVEMENT and ACMovement then
	local ok, err = pcall(ACMovement.configure, { mode = "shadow", autoRespawnOnNaN = false })
	if ok then
		log("movement authority em modo sombra")
	else
		warn("[AntiCheat] ACMovement.configure falhou: " .. tostring(err))
	end
	for _, player in Players:GetPlayers() do
		startMovement(player)
	end
	playerAddedConnection = Players.PlayerAdded:Connect(startMovement)
	playerRemovingConnection = Players.PlayerRemoving:Connect(stopMovement)
end

-- ── Shutdown limpo ──────────────────────────────────────────
local shuttingDown = false
local function shutdown(reason)
	if shuttingDown then
		return
	end
	shuttingDown = true
	log("shutdown: " .. reason)

	if receiver then
		pcall(receiver.stop, receiver)
	end

	if guard then
		pcall(guard.setEnabled, guard, false)
		pcall(guard.stop, guard)
	end

	local tracked = {}
	for player in pairs(movementConnections) do
		table.insert(tracked, player)
	end
	for _, player in tracked do
		stopMovement(player)
	end
	if ACMovement then
		for _, player in Players:GetPlayers() do
			pcall(ACMovement.stop, player)
		end
	end

	if playerAddedConnection then
		playerAddedConnection:Disconnect()
	end
	if playerRemovingConnection then
		playerRemovingConnection:Disconnect()
	end
	if busConnection then
		busConnection:Disconnect()
	end

	if guard then
		local pending = guard:drainEvents()
		if #pending > 0 then
			log(("eventos pendentes no shutdown: %d"):format(#pending))
		end
	end
end

game:BindToClose(function()
	shutdown("BindToClose")
end)

log(("bootstrap pronto: modo=%s movement=%s guard=%s engine=%s signals=%s"):format(
	ENFORCE and "enforce" or "shadow",
	tostring(ENABLE_MOVEMENT and ACMovement ~= nil),
	tostring(ENABLE_GUARD and guard ~= nil),
	tostring(engine ~= nil),
	tostring(ENABLE_SIGNALS and receiver ~= nil)
))
