--!strict
--[[
	EBCoreBootstrap - driver real do EB Core em MODO OBSERVACAO.

	O que faz:
	  * carrega e registra o status de todos os modulos (Observation*);
	  * instancia e inicia apenas os servicos com Start seguro nesta fase:
	    EventService e DataService (lease do session lock);
	  * carrega o perfil de cada jogador em profile_v2 (store NOVO; nunca toca
	    o PlayerData do Economia);
	  * renova o lease a cada 15 s (RefreshLock) para jogadores com sessao;
	  * chama Release no PlayerRemoving e ReleaseAll no BindToClose;
	  * registra o status do driver na pasta EBCore.

	O que NAO faz (de proposito):
	  * nao migra consumidores legados: Knit, MoneyService, Economia, LS,
	    AdminService e o anti-cheat continuam ativos e intocados;
	  * nao inicia IdentityService nem EconomyService: ambos escreveriam em
	    leaderstats/Dinheiro, que o legado ainda possui;
	  * nao inicia PermissionService (depende de Identity), InterfaceService
	    nem NotificationService (sem consumidor/transporte) nem AuditService
	    (sem store e sem eventos de dominio ainda);
	  * nao cria remotes, GUIs, nem substitui nenhuma tela.

	Rollback: desabilitar este Script (Enabled = false) ou apagar a pasta EBCore.
]]

local EBCore = script.Parent

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

-- Mesmo LOCK_REFRESH do DataService: renovar bem antes do TTL de 45 s.
local LOCK_REFRESH_SECONDS = 15

local MANIFEST = {
	"Types",
	"Config",
	"Policy",
	"EventService",
	"PermissionService",
	"IdentityService",
	"DataService",
	"EconomyService",
	"InterfaceService",
	"NotificationService",
	"AuditService",
	"Platform",
	"Integrations.RankApiClient",
	"Integrations.MarketplaceAdapter",
}

local function resolve(path: string): Instance?
	local node: Instance? = EBCore
	for _, segment in ipairs(string.split(path, ".")) do
		node = if node ~= nil then node:FindFirstChild(segment) else nil
	end
	return node
end

local modules: { [string]: any } = {}
local loaded: { string } = {}
local failed: { string } = {}

for _, path in ipairs(MANIFEST) do
	local node = resolve(path)
	if node ~= nil and node:IsA("ModuleScript") then
		local ok, result = pcall(require, node)
		if ok then
			modules[path] = result
			table.insert(loaded, path)
		else
			table.insert(failed, path .. ": " .. tostring(result))
		end
	else
		table.insert(failed, path .. ": ausente")
	end
end

EBCore:SetAttribute("ObservationLoaded", #loaded)
EBCore:SetAttribute("ObservationFailed", #failed)
EBCore:SetAttribute("ObservationAt", os.time())

print(("[EBCore] modo observacao: %d carregados, %d falhas"):format(#loaded, #failed))
for _, name in ipairs(loaded) do
	print("[EBCore] ok " .. name)
end
for _, name in ipairs(failed) do
	warn("[EBCore] falha " .. name)
end

-- ===== Driver: servicos com Start seguro =====

local EventService = modules.EventService
local DataService = modules.DataService
if EventService == nil or DataService == nil then
	warn("[EBCore] driver nao iniciado: EventService/DataService ausentes")
	return
end

local events = EventService.new({})

-- Catalogo de eventos de dominio (Config.Events): sem isto, DataService
-- emite "Data.*" para eventos desconhecidos e o EventService descarta.
local eventCatalog = if modules.Config ~= nil and type(modules.Config.Events) == "table" then modules.Config.Events else {}
for name, spec in pairs(eventCatalog) do
	local defined, code = events:Define(name, spec)
	if not defined then
		warn("[EBCore] evento nao registrado: " .. name .. " (" .. tostring(code) .. ")")
	end
end
events:Start()

local stores = {
	GetStore = function(_self: any, name: string): any
		return DataStoreService:GetDataStore(name)
	end,
}

local data = DataService.new({
	Events = events,
	Stores = stores,
	GenerateId = function(): string
		return HttpService:GenerateGUID(false)
	end,
})
data:Start()

local driverServices = { "EventService", "DataService" }
local shuttingDown = false

local function onPlayerAdded(player: Player): ()
	local ok, result = pcall(function()
		return data:LoadProfile(player)
	end)
	if not ok then
		warn("[EBCore] falha ao carregar perfil de " .. player.Name .. ": " .. tostring(result))
	elseif result ~= true then
		warn("[EBCore] perfil nao carregado para " .. player.Name .. ": " .. tostring(result))
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(onPlayerAdded, player)
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	if shuttingDown then
		return
	end
	local ok, err = pcall(function()
		data:Release(player)
	end)
	if not ok then
		warn("[EBCore] Release falhou para " .. player.Name .. ": " .. tostring(err))
	end
end)

-- Heartbeat do lease: mantem o lock vivo enquanto a sessao existir.
task.spawn(function()
	while not shuttingDown do
		task.wait(LOCK_REFRESH_SECONDS)
		if not shuttingDown then
			for _, player in ipairs(Players:GetPlayers()) do
				if data:GetSession(player) ~= nil then
					pcall(function()
						data:RefreshLock(player)
					end)
				end
			end
		end
	end
end)

game:BindToClose(function()
	shuttingDown = true
	local released, failedCount, pending = data:ReleaseAll()
	-- R-08: PENDING nao e liberado; aguarda a drenagem dentro dos 30 s do Roblox.
	local remaining = if pending > 0 then data:DrainPendingReleases(25) else 0
	print(("[EBCore] shutdown: %d sessoes liberadas, %d falhas, %d pendentes apos drenagem"):format(
		released,
		failedCount,
		remaining
	))
end)

EBCore:SetAttribute("DriverMode", "Observation")
EBCore:SetAttribute("DriverServices", table.concat(driverServices, ","))
EBCore:SetAttribute("DriverStartedAt", os.time())
print("[EBCore] driver em modo observacao: " .. table.concat(driverServices, ", "))
