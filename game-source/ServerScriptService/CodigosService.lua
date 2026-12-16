-- CodigosService (ServerScriptService)
-- Ouve o RemoteEvent "ResgataCode" e valida/recompensa o jogador
-- Codigos sao persistidos por conta via DataStore (1 uso por conta)

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local DS      = game:GetService("DataStoreService")
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local CODE_COOLDOWN = 30
local MAX_CODE_LENGTH = 32

local CodigosModule = require(RS:WaitForChild("CodigosModule"))

-- DataStore exclusivo para codigos resgatados
local codesStore = DS:GetDataStore("CodigosUsados_v1")
-- DataStore de economia dos jogadores
local ecoStore = DS:GetDataStore("PlayerData")

-- Cache em memoria: evita multiplas leituras ao DS na mesma sessao
-- cache[userId] = { CODIGO1 = true, CODIGO2 = true, ... }
local cache = {}

-- Cria pasta de eventos se nao existir
local Eventos = RS:FindFirstChild("Eventos") or Instance.new("Folder", RS)
Eventos.Name = "Eventos"

local resgataEvent = Eventos:FindFirstChild("ResgataCode")
if not resgataEvent then
	resgataEvent = Instance.new("RemoteEvent")
	resgataEvent.Name = "ResgataCode"
	resgataEvent.Parent = Eventos
end

local codeResult = Eventos:FindFirstChild("CodeResult")
if not codeResult then
	codeResult = Instance.new("RemoteEvent")
	codeResult.Name = "CodeResult"
	codeResult.Parent = Eventos
end

-- ===================================================
-- Carrega os codigos ja usados do DataStore ao entrar
-- ===================================================
Players.PlayerAdded:Connect(function(player)
	local uid = tostring(player.UserId)
	local ok, data = pcall(function()
		return codesStore:GetAsync(uid)
	end)
	if ok and type(data) == "table" then
		cache[uid] = data
	else
		cache[uid] = {}
		if not ok then
			warn("[CodigosService] Erro ao carregar codigos de", player.Name, ":", data)
		end
	end
end)

-- ===================================================
-- Salva e limpa ao sair
-- ===================================================
Players.PlayerRemoving:Connect(function(player)
	local uid = tostring(player.UserId)
	if cache[uid] then
		pcall(function()
			codesStore:SetAsync(uid, cache[uid])
		end)
		cache[uid] = nil
	end
end)

-- Salva todos ao fechar o servidor
game:BindToClose(function()
	for uid, dados in pairs(cache) do
		pcall(function()
			codesStore:SetAsync(uid, dados)
		end)
	end
end)

-- ===================================================
-- Resgate de codigo
-- ===================================================
resgataEvent.OnServerEvent:Connect(function(player, codigo)
	if type(codigo) ~= "string" or #codigo > 64 then return end
	codigo = string.upper(string.gsub(codigo, "%s+", ""))

	local validatedCode = TextSafety.ValidateIdentifier(codigo, MAX_CODE_LENGTH, "^[A-Z0-9_-]+$")
	if not validatedCode then return end
	codigo = validatedCode

	local allowed, remaining = TextSafety.CheckRateLimit(player, "RedeemCode", CODE_COOLDOWN)
	if not allowed then
		codeResult:FireClient(player, false, ("Aguarde %ds para tentar outro codigo."):format(remaining), "cooldown")
		return
	end

	local uid = tostring(player.UserId)

	-- Cache ainda nao carregado (player entrou muito rapido)
	if not cache[uid] then
		codeResult:FireClient(player, false, "Aguarde, dados carregando...", "loading")
		return
	end

	-- Verifica se o codigo existe
	local data = CodigosModule.Codigos[codigo]
	if not data then
		codeResult:FireClient(player, false, "Codigo invalido!", "invalid")
		return
	end

	-- Verifica se ja foi usado (persistente por conta)
	if cache[uid][codigo] then
		codeResult:FireClient(player, false, "Voce ja usou esse codigo!", "used")
		return
	end

	-- Aplica recompensa
	local ok = false
	if data.rewardType == "money" then
		ok = CodigosModule.money(player, data.amount)
	elseif data.rewardType == "item" then
		ok = CodigosModule.item(player, data.location)
	end

	if not ok then
		codeResult:FireClient(player, false, "Erro ao aplicar recompensa.", "error")
		return
	end

	-- Marca como usado no cache e salva imediatamente no DataStore de codigos
	cache[uid][codigo] = true
	pcall(function()
		codesStore:SetAsync(uid, cache[uid])
	end)
	
	-- Salva o dinheiro do jogador imediatamente no DataStore da economia
	if data.rewardType == "money" then
		local eco = player:FindFirstChild("Economia")
		local dinheiro = eco and eco:FindFirstChild("Dinheiro")
		if dinheiro then
			pcall(function()
				ecoStore:SetAsync(player.UserId, {
					Dinheiro = dinheiro.Value
				})
			end)
		end
	end

	codeResult:FireClient(player, true, data.description, "ok")
	print(string.format("[CodigosService] %s resgatou '%s'", player.Name, codigo))
end)

-- Pre-carrega jogadores ja conectados (caso o script recarregue)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(function()
		local uid = tostring(player.UserId)
		if not cache[uid] then
			local ok, data = pcall(function()
				return codesStore:GetAsync(uid)
			end)
			cache[uid] = (ok and type(data) == "table") and data or {}
		end
	end)
end