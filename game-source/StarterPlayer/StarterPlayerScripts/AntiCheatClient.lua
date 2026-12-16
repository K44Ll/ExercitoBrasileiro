--!strict
-- StarterPlayerScripts/AntiCheatClient.client.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AntiCheatConfig = require(ReplicatedStorage:WaitForChild("AntiCheatConfig") :: ModuleScript)
local AntiCheatRemote = require(ReplicatedStorage:WaitForChild("AntiCheatRemote") :: ModuleScript)

local player = Players.LocalPlayer
local remote = AntiCheatRemote.getRemote()

local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local playerScripts = player:WaitForChild("PlayerScripts")

local initialGuiElements: { [Instance]: string } = {}

-- Utilitário para verificar Whitelist do PlayerGui
local function isWhitelistedGui(instance: Instance): boolean
	if AntiCheatConfig.WhitelistedPlayerGuiNames[instance.Name] then
		return true
	end
	return false
end

-- 1. Detecção: Adição não scriptada ao PlayerGui
playerGui.ChildAdded:Connect(function(child: Instance)
	task.wait(0.1)
	if not isWhitelistedGui(child) then
		remote:FireServer(
			"PLAYER_GUI_ADDITION",
			string.format("Elemento de UI suspeito '%s' (Classe: %s) adicionado ao PlayerGui.", child.Name, child.ClassName)
		)
	else
		initialGuiElements[child] = child.Name
	end
end)

-- 2. Detecção: Remoção não scriptada de elementos do PlayerGui
playerGui.ChildRemoved:Connect(function(child: Instance)
	if initialGuiElements[child] and isWhitelistedGui(child) then
		remote:FireServer(
			"PLAYER_GUI_REMOVAL",
			string.format("Elemento de UI legítimo '%s' (Classe: %s) foi removido do PlayerGui.", child.Name, child.ClassName)
		)
	end
end)

-- Registrar elementos iniciais
for _, child in playerGui:GetChildren() do
	initialGuiElements[child] = child.Name
end

-- 3. Detecção: Adição de scripts não previstos ao PlayerScripts
playerScripts.ChildAdded:Connect(function(child: Instance)
	task.wait(0.1)
	if not AntiCheatConfig.WhitelistedPlayerScriptsNames[child.Name] then
		if child:IsA("LocalScript") or child:IsA("ModuleScript") or child:IsA("Script") then
			remote:FireServer(
				"PLAYER_SCRIPTS_ADDITION",
				string.format("Script não previsto '%s' (Classe: %s) adicionado ao PlayerScripts.", child.Name, child.ClassName)
			)
		end
	end
end)

-- 4. Detecção de Ambiente de Executores
local function checkExecutorEnvironment()
	local env = getfenv()
	local suspiciousGlobals = {
		"getgenv", "hookmetatable", "getrawmetatable", "identifyexecutor",
		"syn", "fluxus", "krnl", "celery", "solara", "wave", "secure_call", "checkcaller"
	}

	for _, globalName in suspiciousGlobals do
		if env[globalName] ~= nil or (_G and _G[globalName] ~= nil) then
			remote:FireServer(
				"EXECUTOR_DETECTED",
				string.format("Ambiente de executor/exploit detectado (Global '%s' encontrada).", globalName)
			)
			return
		end
	end

	-- Checar UIs famosas de exploit injetadas
	local suspiciousUINames = { "Dex", "DarkDex", "RemoteSpy", "SimpleSpy", "Infinite Yield", "Hydroxide" }
	for _, uiName in suspiciousUINames do
		if playerGui:FindFirstChild(uiName) then
			remote:FireServer(
				"EXECUTOR_DETECTED",
				string.format("Interface de Exploit/Executor '%s' detectada no PlayerGui.", uiName)
			)
			return
		end
	end
end

-- Loop periódico de verificações no cliente
task.spawn(function()
	while true do
		task.wait(3)
		checkExecutorEnvironment()

		-- Checagem adicional de WalkSpeed / JumpPower no Humanoide pelo cliente
		local char = player.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum then
				if hum.WalkSpeed > AntiCheatConfig.MaxWalkSpeed + 2 then
					remote:FireServer(
						"CLIENT_SPEED_HACK",
						string.format("Velocidade alterada no cliente: %d (Máx: %d)", hum.WalkSpeed, AntiCheatConfig.MaxWalkSpeed)
					)
				end
				if (hum.UseJumpPower and hum.JumpPower > AntiCheatConfig.MaxJumpPower + 5) or (not hum.UseJumpPower and hum.JumpHeight > AntiCheatConfig.MaxJumpHeight + 2) then
					remote:FireServer(
						"CLIENT_JUMP_HACK",
						string.format("Pulo/Jump Weight alterado no cliente: Power %d / Height %.1f", hum.JumpPower, hum.JumpHeight)
					)
				end
			end
		end
	end
end)

print("[AntiCheatClient] Proteção de cliente inicializada com sucesso!")
