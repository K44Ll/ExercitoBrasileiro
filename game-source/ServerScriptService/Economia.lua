local players = game:GetService("Players")
local ds = game:GetService("DataStoreService")
local store = ds:GetDataStore("PlayerData")
local Knit = require(game.ReplicatedStorage.Packages.Knit)

local function onPlayerAdded(plr)

	local dados

	local sucesso, erro = pcall(function()
		dados = store:GetAsync(plr.UserId)
	end)

	if not sucesso then
		plr:Kick("Problema ao carregar seus dados. Por favor, entre novamente.")
		return
	end	

	-- Pasta Economia deve existir independente de novos dados ou não
	local eco = plr:FindFirstChild("Economia") or Instance.new("Folder")
	eco.Name = "Economia"
	eco.Parent = plr

	local dinheiro = eco:FindFirstChild("Dinheiro") or Instance.new("IntValue")
	dinheiro.Name = "Dinheiro"
	dinheiro.Parent = eco

	-- Valores que devem existir para o jogador
	local function createValue(className, name, parent, defaultValue)
		local val = parent:FindFirstChild(name) or Instance.new(className)
		val.Name = name
		if not parent:FindFirstChild(name) then
			val.Value = defaultValue
		end
		val.Parent = parent
		return val
	end

	createValue("BoolValue", "VIP", plr, false)
	createValue("BoolValue", "2xMoney", plr, false)
	createValue("BoolValue", "Radio", plr, false)
	createValue("Folder", "AutoEquip", plr)

	if not dados then
		dinheiro.Value = 0
	else
		dinheiro.Value = dados.Dinheiro or 0
	end
end

players.PlayerAdded:Connect(onPlayerAdded)

local function onPlayerRemoving(plr)
	local eco = plr:FindFirstChild("Economia")
	if eco then
		local dinheiro = eco:FindFirstChild("Dinheiro")
		local dadosParaSalvar = {
			Dinheiro = dinheiro and dinheiro.Value or 0
		}
		pcall(function()
			store:SetAsync(plr.UserId, dadosParaSalvar)
		end)
	end
end

players.PlayerRemoving:Connect(onPlayerRemoving)

game:BindToClose(function()
	for _, plr in ipairs(players:GetPlayers()) do
		task.spawn(function() onPlayerRemoving(plr) end)
	end
	task.wait(1)
end)

for _, plr in ipairs(players:GetPlayers()) do
	task.spawn(onPlayerAdded, plr)
end
