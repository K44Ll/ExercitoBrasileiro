--!strict
--[[
	ACClientSignals - detectores advisory no cliente (Bruno Sentinela).

	Regra de ouro: sinal, nunca prova. Este script apenas observa e envia
	lotes ao AntiCheatReport; nao pune, nao kicka e nao altera o jogo.
	Se o servidor nao responder, ele para de enviar (fila limitada).

	Protocolo (espelho de ACSignalReceiver, versao "ac-signals-1"):
	  - lote <= 8 KB / 32 eventos, a cada 15 s (heartbeat ocioso a cada 30 s);
	  - nonce da sessao + seq monotonica + MAC de integridade (nao e seguranca);
	  - schema fechado: apenas primitivos, profundidade e strings limitadas.

	Staging: ACConfig/ACEvidence sao irmãos em src/ (ou ReplicatedStorage na
	instalacao). O cliente usa apenas limites de sanitizacao, nunca pesos.
]]

-- 1) Servicos e jogador ─────────────────────────────────────
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui: PlayerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local playerScripts: Instance = player:WaitForChild("PlayerScripts")

-- 2) Modulos compartilhados ─────────────────────────────────
local function findShared(name: string): ModuleScript?
	local node: Instance? = script.Parent
	while node ~= nil do
		local found = node:FindFirstChild(name)
		if found and found:IsA("ModuleScript") then
			return found
		end
		node = node.Parent
	end
	local found = ReplicatedStorage:FindFirstChild(name, true)
	return if found and found:IsA("ModuleScript") then found else nil
end

local function tryRequire(name: string): any
	local module = findShared(name)
	if module == nil then
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok then
		warn("[ACClientSignals] falha ao carregar " .. name .. ": " .. tostring(result))
		return nil
	end
	return result
end

local FALLBACK_CONFIG: any = {
	evidence = { maxBytes = 2048, maxDepth = 4, maxKeys = 32, maxArray = 32, maxString = 256, maxKeyLength = 64 },
}
local ACConfig: any = tryRequire("ACConfig") or FALLBACK_CONFIG
local ACEvidence: any = tryRequire("ACEvidence")
local LIMITS: any = ACConfig.evidence or FALLBACK_CONFIG.evidence

-- 3) Constantes do protocolo ────────────────────────────────
local SCHEMA_VERSION = 1
local SIGNALS_VERSION = "ac-signals-1"
local MAX_EVENTS = 32
local MAX_BATCH_BYTES = 8192 - 64 -- reserva para o campo mac
local MAX_QUEUE = 64
local FLUSH_SECONDS = 15
local IDLE_HEARTBEAT_SECONDS = 30
local MIN_SEND_INTERVAL = 10
local DEDUP_SECONDS = 30
local SETTLE_SECONDS = 10

-- Limites de detalhe/contexto por evento: espelho do ACSignalReceiver.
local EVENT_LIMITS: any = {
	maxBytes = 2048, maxDepth = 3, maxKeys = 16,
	maxArray = 16, maxString = 96, maxKeyLength = 32,
}

local SIGNALS: { [string]: boolean } = {
	["G-01"] = true, ["G-02"] = true, ["G-03"] = true, ["G-04"] = true,
	["G-05"] = true, ["G-06"] = true, ["G-07"] = true,
	["E-01"] = true, ["E-02"] = true, ["E-03"] = true, ["E-04"] = true,
	["H-01"] = true, ["H-02"] = true, ["H-03"] = true, ["H-04"] = true,
	["P-01"] = true, ["P-02"] = true, ["P-03"] = true, ["P-05"] = true,
	["M-01"] = true, ["M-02"] = true, ["M-03"] = true,
}

-- Lista espelhada no servidor; manter as duas em sincronia (mesma versao).
local function isKnownSignal(signal: string): boolean
	return SIGNALS[signal] == true
end

-- 4) Estado ────────────────────────────────────────────────
local remote: RemoteEvent? = nil
local nonce: string? = nil
local seq = 0
local dropped = 0
local queue: { any } = {}
local samples: { [string]: number } = { Gui = 0, Executor = 0, Hooks = 0, Properties = 0, Movement = 0 }
local lastEmit: { [string]: number } = {}
local lastSendAt = 0
local lastHelloAt = 0
local helloAttempts = 0
local settleUntil = os.clock() + SETTLE_SECONDS
local graceUntil = 0
local currentFps = 60

-- 5) Utilidades ────────────────────────────────────────────
local function truncate(value: string, limit: number): string
	if #value <= limit then
		return value
	end
	return string.sub(value, 1, limit) .. "..."
end

local function numberOrText(value: number): any
	if math.isfinite(value) then
		return math.round(value * 100) / 100
	end
	return tostring(value)
end

local function vecText(value: Vector3): string
	return string.format("%.0f,%.0f,%.0f", value.X, value.Y, value.Z)
end

local function pathOf(instance: Instance): string
	local ok, full = pcall(function()
		return instance:GetFullName()
	end)
	if ok and type(full) == "string" then
		return truncate(full, 96)
	end
	return truncate(instance.Name, 48)
end

-- Janela por chave: evita repetir o mesmo sinal no mesmo intervalo.
local function shouldEmit(key: string, window: number): boolean
	local now = os.clock()
	local last = lastEmit[key]
	if last ~= nil and now - last < window then
		return false
	end
	lastEmit[key] = now
	return true
end

local function newBucket(burst: number, perSecond: number): (number) -> boolean
	local tokens = burst
	local last = os.clock()
	return function(cost: number): boolean
		local now = os.clock()
		tokens = math.min(burst, tokens + (now - last) * perSecond)
		last = now
		if tokens < cost then
			return false
		end
		tokens -= cost
		return true
	end
end

local eventBucket = newBucket(40, 2) -- 120 eventos/min
local batchBucket = newBucket(10, 0.1) -- 6 lotes/min

local function sanitize(value: any, limits: any?): any
	if ACEvidence ~= nil and type(ACEvidence.Sanitize) == "function" then
		local ok, result = pcall(ACEvidence.Sanitize, value, limits or LIMITS)
		if ok then
			return result
		end
	end
	return value
end

-- Estimativa usada quando ACEvidence nao esta disponivel.
local function estimateSize(value: any, depth: number): number
	if depth > 8 then
		return 8
	end
	local valueType = type(value)
	if valueType == "string" then
		return #value + 2
	elseif valueType == "number" then
		return 12
	elseif valueType == "boolean" then
		return 5
	elseif valueType == "table" then
		local total = 2
		for key, child in pairs(value) do
			total += estimateSize(key, depth + 1) + estimateSize(child, depth + 1) + 2
			if total > MAX_BATCH_BYTES * 2 then
				return total
			end
		end
		return total
	end
	return 8
end

local function sizeOf(value: any): number
	if ACEvidence ~= nil and type(ACEvidence.SizeOf) == "function" then
		local ok, result = pcall(ACEvidence.SizeOf, value)
		if ok and type(result) == "number" then
			return result
		end
	end
	return estimateSize(value, 0)
end

-- MAC de integridade: o cliente conhece o nonce, logo nao autentica honestidade.
local function sign(batch: any, sessionNonce: string): string
	if ACEvidence == nil or type(ACEvidence.Serialize) ~= "function" or type(ACEvidence.Hash) ~= "function" then
		return ""
	end
	local unsigned: any = {}
	for key, value in pairs(batch) do
		if key ~= "mac" then
			unsigned[key] = value
		end
	end
	local ok, result = pcall(function()
		return ACEvidence.Hash(ACEvidence.Serialize(unsigned) .. sessionNonce)
	end)
	return if ok and type(result) == "string" then result else ""
end

-- 6) Contexto ─────────────────────────────────────────────
local function deviceClass(): string
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "M"
	end
	if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "C"
	end
	return "P"
end

local function pingSeconds(): number
	local ok, value = pcall(function()
		return player:GetNetworkPing()
	end)
	if ok and type(value) == "number" and math.isfinite(value) and value >= 0 then
		return math.min(value, 1)
	end
	return 0
end

local function snapshotContext(): { [string]: any }
	local character = player.Character
	local humanoidInstance = character and character:FindFirstChildOfClass("Humanoid")
	local humanoid: Humanoid? = if humanoidInstance then humanoidInstance :: Humanoid else nil
	return {
		fps = math.round(currentFps),
		ping = math.round(pingSeconds() * 1000) / 1000,
		dev = deviceClass(),
		hum = if humanoid then humanoid:GetState().Name else "none",
		ws = if humanoid then math.round(humanoid.WalkSpeed) else 0,
		menu = playerGui:FindFirstChild("MainMenu") ~= nil,
	}
end

-- 7) Fila, lote e envio ───────────────────────────────────
local function detailKey(detail: any): string
	if type(detail) ~= "table" then
		return ""
	end
	return tostring(
		detail.caminho or detail.campo or detail.api or detail.global
			or detail.propriedade or detail.motivo or detail.ui or detail.nome or ""
	)
end

local function queueSignal(signal: string, detail: any, context: any?): ()
	if not eventBucket(1) then
		dropped += 1
		return
	end
	if not shouldEmit(signal .. "|" .. detailKey(detail), DEDUP_SECONDS) then
		return
	end
	if #queue >= MAX_QUEUE then
		dropped += 1
		return
	end
	table.insert(queue, {
		s = signal,
		t = os.clock(),
		st = Workspace:GetServerTimeNow(),
		d = sanitize(detail or {}, EVENT_LIMITS),
		c = sanitize(context or snapshotContext(), EVENT_LIMITS),
	})
end

local function report(signal: string, detail: any, context: any?): ()
	if not isKnownSignal(signal) then
		return
	end
	queueSignal(signal, detail, context)
end

-- Nunca deixa um detector derrubar o script; conta a amostra mesmo em erro.
local function safely(counter: string, fn: () -> ()): ()
	samples[counter] = (samples[counter] or 0) + 1
	local ok, err = pcall(fn)
	if not ok and shouldEmit("erro:" .. counter, 60) then
		warn("[ACClientSignals] detector " .. counter .. " falhou: " .. tostring(err))
	end
end

local function flush(): ()
	local target = remote
	local sessionNonce = nonce
	if target == nil or sessionNonce == nil then
		return
	end
	local now = os.clock()
	if #queue == 0 and now - lastSendAt < IDLE_HEARTBEAT_SECONDS then
		return
	end
	if now - lastSendAt < MIN_SEND_INTERVAL then
		return
	end
	if not batchBucket(1) then
		return
	end

	local batch: any = {
		v = SCHEMA_VERSION,
		ver = SIGNALS_VERSION,
		seq = seq,
		nonce = sessionNonce,
		mac = "",
		t0 = now,
		st0 = Workspace:GetServerTimeNow(),
		dropped = dropped,
		samples = table.clone(samples),
		events = {},
	}

	local sent = 0
	for _, event in ipairs(queue) do
		if #batch.events >= MAX_EVENTS then
			break
		end
		table.insert(batch.events, event)
		if sizeOf(batch) > MAX_BATCH_BYTES then
			table.remove(batch.events)
			break
		end
		sent += 1
	end
	if sent == 0 and #queue > 0 then
		-- Primeiro evento nao cabe: descarta para nao travar a fila para sempre.
		dropped += #queue
		table.clear(queue)
	else
		for _ = 1, sent do
			table.remove(queue, 1)
		end
	end

	batch.mac = sign(batch, sessionNonce)
	seq += 1
	lastSendAt = now
	local ok, err = pcall(function()
		target:FireServer(batch)
	end)
	if not ok then
		dropped += #batch.events
		warn("[ACClientSignals] envio falhou: " .. tostring(err))
	end
end

-- 8) Handshake da sessao ──────────────────────────────────
local function requestSession(): ()
	local target = remote
	if target == nil or helloAttempts >= 5 then
		return
	end
	helloAttempts += 1
	lastHelloAt = os.clock()
	pcall(function()
		target:FireServer({ v = SCHEMA_VERSION, ver = SIGNALS_VERSION, hello = true })
	end)
end

local function waitRemote(): RemoteEvent?
	local found = ReplicatedStorage:FindFirstChild("AntiCheatReport", true)
	if found and found:IsA("RemoteEvent") then
		return found
	end
	local folder = ReplicatedStorage:WaitForChild("AntiCheatRemotes", 20)
	if folder then
		local candidate = folder:WaitForChild("AntiCheatReport", 20)
		if candidate and candidate:IsA("RemoteEvent") then
			return candidate
		end
	end
	return nil
end

-- 9) Detectores ──────────────────────────────────────────
local GUI_ALLOWLIST: { [string]: boolean } = {
	-- StarterGui
	["RadioGUI"] = true, ["Armario-Armario"] = true, ["Loja"] = true,
	["Prancheta"] = true, ["CustomCursorGUI"] = true, ["KillFeedGUI"] = true,
	["TorreUI"] = true, ["ConfiguracoesUI"] = true, ["EconomiaGUI"] = true,
	["ViagemRapidaGUI"] = true,
	-- criadas em runtime (UIController.managedScreens e servicos)
	["MainMenu"] = true, ["PrisaoOficialGui"] = true, ["PrisaoPresoGui"] = true,
	["PrivateServerGui"] = true, ["HeistHUD"] = true, ["HackMinigameGUI"] = true,
	["LojaKaliGUI"] = true, ["PixGUI"] = true, ["AdminBarGui"] = true,
	-- terceiros / engine
	["TopbarStandard"] = true, ["TopbarCentered"] = true,
	["HDAdminInterface"] = true, ["Chat"] = true,
}
if type(ACConfig.clientGuiAllowlist) == "table" then
	GUI_ALLOWLIST = ACConfig.clientGuiAllowlist
end
local PROTECTED_GUIS: { [string]: boolean } = {}
if type(ACConfig.clientProtectedGui) == "table" then
	PROTECTED_GUIS = ACConfig.clientProtectedGui
end

local IGNORED_GUI_ROOTS: { [string]: boolean } = {
	TopbarStandard = true, TopbarCentered = true, HDAdminInterface = true, Chat = true,
}

local registeredGuis: { [Instance]: boolean } = {}

local function isIgnoredGui(instance: Instance): boolean
	for name in IGNORED_GUI_ROOTS do
		if instance.Name == name or instance:FindFirstAncestor(name) ~= nil then
			return true
		end
	end
	return false
end

local function guiDetail(instance: Instance): { [string]: any }
	local detail: { [string]: any } = {
		caminho = pathOf(instance),
		classe = instance.ClassName,
		nome = truncate(instance.Name, 48),
	}
	if instance:IsA("ScreenGui") then
		local screen = instance :: ScreenGui
		detail.ordem = screen.DisplayOrder
		detail.reset = screen.ResetOnSpawn
		detail.habilitada = screen.Enabled
	end
	return detail
end

local function watchProtected(instance: Instance): ()
	if not instance:IsA("ScreenGui") then
		return
	end
	local screen = instance :: ScreenGui
	screen:GetPropertyChangedSignal("Enabled"):Connect(function()
		safely("Gui", function()
			if not screen.Enabled then
				report("G-04", { caminho = pathOf(screen), campo = "Enabled", valor = false })
			end
		end)
	end)
	screen:GetPropertyChangedSignal("DisplayOrder"):Connect(function()
		safely("Gui", function()
			report("G-04", { caminho = pathOf(screen), campo = "DisplayOrder", valor = screen.DisplayOrder })
		end)
	end)
	screen.AncestryChanged:Connect(function(_, parent)
		safely("Gui", function()
			if parent == nil then
				report("G-03", { caminho = pathOf(screen), campo = "Parent", valor = "nil" })
			end
		end)
	end)
	-- G-02: descendente novo em GUI protegida (scripts sao tratados como G-05).
	screen.DescendantAdded:Connect(function(descendant: Instance)
		safely("Gui", function()
			if descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") or descendant:IsA("Script") then
				return
			end
			report("G-02", { caminho = pathOf(descendant), classe = descendant.ClassName })
		end)
	end)
end

local function registerGui(instance: Instance): ()
	if registeredGuis[instance] then
		return
	end
	registeredGuis[instance] = true
	if PROTECTED_GUIS[instance.Name] then
		watchProtected(instance)
	end
end

-- Executor: ambiente, APIs de identidade, closures Lua em APIs C.
local EXECUTOR_GLOBALS: { string } = {
	"getgenv", "getrenv", "getreg", "hookfunction", "hookmetatable", "hookmetamethod",
	"getrawmetatable", "setreadonly", "make_writeable", "identifyexecutor", "getexecutorname",
	"checkcaller", "is_synapse_function", "getthreadidentity", "setthreadidentity",
	"getnilinstances", "getloadedmodules", "gethiddenproperty", "sethiddenproperty",
	"firetouchinterest", "fireclickdetector", "queue_on_teleport", "request", "http_request",
}

local EXECUTOR_UI_NAMES: { [string]: boolean } = {
	Dex = true, DarkDex = true, RemoteSpy = true, SimpleSpy = true,
	["Infinite Yield"] = true, Hydroxide = true, Synapse = true, KRNL = true,
	Fluxus = true, Delta = true, Solara = true, Wave = true, Hydrogen = true,
}

local function envTable(): any
	local ok, env = pcall(getfenv, 0)
	if ok and type(env) == "table" then
		return env
	end
	return _G
end

-- true = funcao C; false = closure Lua; nil = nao foi possivel medir.
local function isCFunction(fn: any): boolean?
	if type(fn) ~= "function" then
		return nil
	end
	local ok, line = pcall(debug.info, fn, "l")
	if not ok or type(line) ~= "number" then
		return nil
	end
	return line == -1
end

local function checkExecutor(): ()
	local env: any = envTable()
	local getgenvFn = env.getgenv
	if type(getgenvFn) == "function" then
		local ok, result = pcall(getgenvFn)
		if ok and type(result) == "table" then
			env = result
		end
	end
	for _, name in EXECUTOR_GLOBALS do
		if env[name] ~= nil or (_G :: any)[name] ~= nil then
			report("E-01", { global = name })
			break
		end
	end
	for _, name in { "checkcaller", "getthreadidentity", "setthreadidentity", "getidentity", "setidentity" } do
		if env[name] ~= nil then
			report("E-02", { api = name })
			break
		end
	end
	-- Se a propria ferramenta de inspecao foi embrulhada, nao confiamos nela.
	if isCFunction(debug.info) == false then
		report("E-03", { api = "debug.info" })
	end
	for name in EXECUTOR_UI_NAMES do
		if playerGui:FindFirstChild(name, true) ~= nil then
			report("E-04", { ui = name })
			break
		end
	end
	-- G-07: CoreGui acessivel e sinal de executor (fora do Studio).
	if not RunService:IsStudio() then
		local okCore = pcall(function()
			return game:GetService("CoreGui")
		end)
		if okCore then
			report("G-07", { campo = "CoreGui" })
		end
	end
end

local function checkHooks(): ()
	local gameMt = getmetatable(game)
	local workspaceMt = getmetatable(Workspace)
	if type(gameMt) == "table" then
		local mt: any = gameMt
		if type(mt.__namecall) == "function" and isCFunction(mt.__namecall) == false then
			report("H-01", { campo = "__namecall" })
		end
		if type(mt.__index) == "function" and isCFunction(mt.__index) == false then
			report("H-01", { campo = "__index" })
		end
		if type(workspaceMt) == "table" and mt.__namecall ~= (workspaceMt :: any).__namecall then
			report("H-04", { campo = "__namecall" })
		end
	end

	local critical: { [string]: () -> any } = {
		["Instance.new"] = function()
			return Instance.new
		end,
		["game.GetService"] = function()
			return game.GetService
		end,
		["workspace.GetChildren"] = function()
			return Workspace.GetChildren
		end,
	}
	for label, getter in pairs(critical) do
		local ok, fn = pcall(getter)
		if ok and isCFunction(fn) == false then
			report("H-02", { api = label })
		end
	end

	local builtins: { [string]: any } = {
		tostring = tostring, pairs = pairs, ipairs = ipairs, pcall = pcall,
		["math.floor"] = math.floor, ["string.find"] = string.find,
	}
	for name, fn in pairs(builtins) do
		if isCFunction(fn) == false then
			report("H-03", { api = name })
		end
	end
end

-- GUI nao registrada / adulterada.
local function handleGuiChild(child: Instance): ()
	if isIgnoredGui(child) then
		return
	end
	if child:IsA("ScreenGui") then
		if GUI_ALLOWLIST[child.Name] then
			registerGui(child)
		else
			report("G-01", guiDetail(child))
		end
	elseif child:IsA("LocalScript") or child:IsA("ModuleScript") or child:IsA("Script") then
		report("G-05", { caminho = pathOf(child), classe = child.ClassName, origem = "PlayerGui" })
	elseif child:IsA("Tool") then
		report("P-03", { caminho = pathOf(child), motivo = "Tool no PlayerGui" })
	end
end

local function setupGuiDetectors(): ()
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and (GUI_ALLOWLIST[child.Name] or isIgnoredGui(child)) then
			registerGui(child)
		end
	end
	playerGui.ChildAdded:Connect(function(child: Instance)
		task.defer(function()
			safely("Gui", function()
				handleGuiChild(child)
			end)
		end)
	end)
	playerGui.DescendantAdded:Connect(function(descendant: Instance)
		if os.clock() < settleUntil then
			return
		end
		if not (descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") or descendant:IsA("Script")) then
			return
		end
		if isIgnoredGui(descendant) then
			return
		end
		task.defer(function()
			safely("Gui", function()
				if descendant.Parent == nil then
					return
				end
				report("G-05", { caminho = pathOf(descendant), classe = descendant.ClassName, origem = "descendente" })
			end)
		end)
	end)
end

local function setupScriptDetectors(): ()
	local knownScripts: { [Instance]: boolean } = {}
	for _, descendant in playerScripts:GetDescendants() do
		knownScripts[descendant] = true
	end
	playerScripts.ChildAdded:Connect(function(child: Instance)
		task.defer(function()
			if os.clock() < settleUntil then
				return
			end
			safely("Gui", function()
				if knownScripts[child] then
					return
				end
				if child:IsA("LocalScript") or child:IsA("ModuleScript") or child:IsA("Script") then
					report("G-05", { caminho = pathOf(child), classe = child.ClassName, origem = "PlayerScripts" })
				end
			end)
		end)
	end)
end

-- Propriedades: Humanoid, personagem e Backpack.
local watchedHumanoids: { [Humanoid]: boolean } = {}
local watchedBackpacks: { [Instance]: boolean } = {}

local function checkHumanoid(humanoid: Humanoid): ()
	local walk = humanoid.WalkSpeed
	if not math.isfinite(walk) or walk < 0 or walk > 50 then
		report("P-01", { campo = "WalkSpeed", valor = numberOrText(walk) })
	end
	if humanoid.UseJumpPower then
		if not math.isfinite(humanoid.JumpPower) or humanoid.JumpPower > 120 then
			report("P-01", { campo = "JumpPower", valor = numberOrText(humanoid.JumpPower) })
		end
	elseif not math.isfinite(humanoid.JumpHeight) or humanoid.JumpHeight > 120 then
		report("P-01", { campo = "JumpHeight", valor = numberOrText(humanoid.JumpHeight) })
	end
end

local function watchCharacter(character: Model): ()
	local humanoidInstance = character:WaitForChild("Humanoid", 5)
	if humanoidInstance == nil or not humanoidInstance:IsA("Humanoid") then
		return
	end
	local humanoid = humanoidInstance :: Humanoid
	if watchedHumanoids[humanoid] then
		return
	end
	watchedHumanoids[humanoid] = true
	for _, property in { "WalkSpeed", "JumpPower", "JumpHeight", "UseJumpPower" } do
		humanoid:GetPropertyChangedSignal(property):Connect(function()
			safely("Properties", function()
				checkHumanoid(humanoid)
			end)
		end)
	end
end

local function watchBackpack(): ()
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack == nil or watchedBackpacks[backpack] then
		return
	end
	watchedBackpacks[backpack] = true
	backpack.ChildAdded:Connect(function(child: Instance)
		task.defer(function()
			safely("Properties", function()
				if not child:IsA("Tool") then
					return
				end
				for _, other in backpack:GetChildren() do
					if other ~= child and other.Name == child.Name and other:IsA("Tool") then
						report("P-03", { motivo = "Tool duplicada", nome = truncate(child.Name, 48) })
						break
					end
				end
			end)
		end)
	end)
end

local function checkCharacter(): ()
	local character = player.Character
	if character == nil then
		return
	end
	local humanoidInstance = character:FindFirstChildOfClass("Humanoid")
	if humanoidInstance == nil then
		return
	end
	local humanoid = humanoidInstance :: Humanoid
	if humanoid.Health <= 0 then
		return
	end
	if humanoid.PlatformStand and not humanoid.Seated then
		report("P-02", { campo = "PlatformStand" })
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") and (root :: BasePart).Anchored then
		report("P-02", { campo = "HRP.Anchored" })
	end
	local total, noCollide = 0, 0
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			total += 1
			if not (descendant :: BasePart).CanCollide then
				noCollide += 1
			end
		end
	end
	if total >= 6 and noCollide / total > 0.85 and not humanoid.Seated then
		report("P-02", { campo = "CanCollide", semColisao = noCollide, total = total })
	end
end

local LIGHTING_PROPERTIES: { string } = { "Ambient", "Brightness", "ClockTime", "GlobalShadows", "FogEnd", "ExposureCompensation" }

-- Propriedades escritas pelo ciclo dia/noite (StarterPlayerScripts.WorldAmbienceClient).
-- Enquanto Workspace.WorldClockEnabled ~= false a mudança é legítima e não é sinal;
-- com o ciclo desligado, uma mudança abrupta de ClockTime continua sendo reportada.
local CYCLE_PROPERTIES: { [string]: boolean } = { ClockTime = true }

local function setupLightingWatcher(): ()
	task.delay(SETTLE_SECONDS, function()
		local baseline: { [string]: any } = {}
		for _, property in LIGHTING_PROPERTIES do
			baseline[property] = (Lighting :: any)[property]
		end
		for _, property in LIGHTING_PROPERTIES do
			Lighting:GetPropertyChangedSignal(property):Connect(function()
				safely("Properties", function()
					local value = (Lighting :: any)[property]
					if value ~= baseline[property] then
						baseline[property] = value
						if CYCLE_PROPERTIES[property] and Workspace:GetAttribute("WorldClockEnabled") ~= false then
							return
						end
						report("P-05", { propriedade = property })
					end
				end)
			end)
		end
	end)
end

-- Movimento: apenas corroboracao; o cliente e dono da propria fisica.
local lastPosition: Vector3? = nil
local lastSampleAt = os.clock()
local speedStrikes = 0

local function sampleMovement(dt: number): ()
	lastSampleAt = os.clock()
	if dt <= 0 then
		return
	end

	local character = player.Character
	local rootInstance = character and character:FindFirstChild("HumanoidRootPart")
	local humanoidInstance = character and character:FindFirstChildOfClass("Humanoid")
	if rootInstance == nil or not rootInstance:IsA("BasePart") or humanoidInstance == nil then
		lastPosition = nil
		return
	end
	local humanoid = humanoidInstance :: Humanoid
	local root = rootInstance :: BasePart
	local position = root.Position
	if os.clock() < graceUntil or humanoid.Health <= 0 or humanoid.Seated or humanoid.PlatformStand then
		lastPosition = position
		speedStrikes = 0
		return
	end
	if Workspace:GetAttribute("ACTeleportGrace") ~= nil then
		lastPosition = position
		return
	end

	local previous = lastPosition
	lastPosition = position
	if previous == nil or dt > 2 then
		return
	end
	local delta = position - previous
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local allowance = (math.max(humanoid.WalkSpeed, 24) + 8) * dt * 1.5 + 5
	if horizontal > allowance then
		speedStrikes += 1
	else
		speedStrikes = math.max(0, speedStrikes - 1)
	end
	if speedStrikes >= 2 then
		speedStrikes = 0
		report("M-01", {
			medido = math.round(horizontal / dt),
			permitido = math.round(allowance / dt),
			walkSpeed = math.round(humanoid.WalkSpeed),
			ping = math.round(pingSeconds() * 1000) / 1000,
		})
	end
	if delta.Magnitude > 80 then
		report("M-02", { de = vecText(previous), para = vecText(position), distancia = math.round(delta.Magnitude) })
	end
	local state = humanoid:GetState()
	if delta.Y > 40 and state ~= Enum.HumanoidStateType.Jumping and state ~= Enum.HumanoidStateType.Freefall then
		report("M-03", { subida = math.round(delta.Y) })
	end
end

-- 10) Ligacao e loop principal ─────────────────────────────
local target = waitRemote()
if target == nil then
	warn("[ACClientSignals] AntiCheatReport ausente; deteccao advisory desligada")
	return
end
remote = target

target.OnClientEvent:Connect(function(message: any)
	if type(message) ~= "table" or message.kind ~= "session" then
		return
	end
	if type(message.nonce) ~= "string" or #message.nonce < 8 or #message.nonce > 64 then
		return
	end
	if message.v ~= SCHEMA_VERSION or message.ver ~= SIGNALS_VERSION then
		return
	end
	nonce = message.nonce
	seq = 0
end)

requestSession()

-- FPS para o contexto (media de 1 s).
local frameAccum, frameCount = 0, 0
RunService.RenderStepped:Connect(function(dt: number)
	frameAccum += dt
	frameCount += 1
	if frameAccum >= 1 then
		currentFps = frameCount / frameAccum
		frameAccum = 0
		frameCount = 0
	end
end)

local accumulatedDt = 0
RunService.Heartbeat:Connect(function(dt: number)
	accumulatedDt += dt
	if os.clock() - lastSampleAt < 0.5 then
		return
	end
	local elapsed = accumulatedDt
	accumulatedDt = 0
	safely("Movement", function()
		sampleMovement(elapsed)
	end)
end)

player.CharacterAdded:Connect(function(character: Model)
	graceUntil = os.clock() + 3
	watchCharacter(character)
	watchBackpack()
end)
if player.Character then
	watchCharacter(player.Character)
	watchBackpack()
end
player.ChildAdded:Connect(function(child: Instance)
	if child:IsA("Backpack") then
		watchBackpack()
	end
end)

setupGuiDetectors()
setupScriptDetectors()
setupLightingWatcher()

local lastRun: { [string]: number } = {}
local function periodic(counter: string, interval: number, fn: () -> ()): ()
	local now = os.clock()
	if now - (lastRun[counter] or 0) < interval then
		return
	end
	lastRun[counter] = now
	safely(counter, fn)
end

task.spawn(function()
	while true do
		task.wait(1)
		periodic("Executor", 5, checkExecutor)
		periodic("Hooks", 10, checkHooks)
		periodic("Properties", 2, function()
			checkCharacter()
			watchBackpack()
		end)
		if nonce == nil and os.clock() - lastHelloAt > 20 then
			requestSession()
		end
		local ok, err = pcall(flush)
		if not ok then
			warn("[ACClientSignals] flush falhou: " .. tostring(err))
		end
	end
end)

print("[ACClientSignals] detectores advisory iniciados (v" .. SIGNALS_VERSION .. ")")
