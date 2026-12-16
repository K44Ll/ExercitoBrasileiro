-- KaliShopService (ServerScriptService)
-- Processa compras de armas do NPC Kali

local RS = game:GetService("ReplicatedStorage")

-- Preços das armas disponíveis na Kali (Excluindo golden AK-47)
local WeaponPrices = {
	["FN FAL"] = 1500,
}

-- Cria pasta de eventos se não existir
local Eventos = RS:FindFirstChild("Eventos") or Instance.new("Folder", RS)
Eventos.Name = "Eventos"

-- Cria o RemoteEvent para compra
local compraEvent = Eventos:FindFirstChild("CompraArmaKali")
if not compraEvent then
	compraEvent = Instance.new("RemoteEvent")
	compraEvent.Name = "CompraArmaKali"
	compraEvent.Parent = Eventos
end

-- RemoteEvent para responder o cliente (feedback visual)
local compraResult = Eventos:FindFirstChild("CompraArmaKaliResult")
if not compraResult then
	compraResult = Instance.new("RemoteEvent")
	compraResult.Name = "CompraArmaKaliResult"
	compraResult.Parent = Eventos
end

compraEvent.OnServerEvent:Connect(function(player, weaponName)
	if type(weaponName) ~= "string" then return end
	
	-- Segurança: impede compra de armas proibidas (como golden AK-47)
	if weaponName == "golden AK-47" or weaponName == "goldenAK" then
		compraResult:FireClient(player, false, "Você não pode comprar esta arma aqui!")
		return
	end
	
	local price = WeaponPrices[weaponName]
	if not price then
		compraResult:FireClient(player, false, "Arma inválida!")
		return
	end
	
	-- Verifica economia
	local eco = player:FindFirstChild("Economia")
	local din = eco and eco:FindFirstChild("Dinheiro")
	
	if not din then
		compraResult:FireClient(player, false, "Sistema de economia não carregado.")
		return
	end
	
	if din.Value < price then
		compraResult:FireClient(player, false, "Dinheiro insuficiente! Custa $" .. price)
		return
	end
	
	-- Verifica se a arma existe na pasta de Armas
	local armasFolder = RS:FindFirstChild("Armas")
	local weaponTemplate = armasFolder and armasFolder:FindFirstChild(weaponName)
	
	if not weaponTemplate then
		compraResult:FireClient(player, false, "Arma não disponível no estoque do servidor.")
		return
	end
	
	-- Só cobra se a entrega for possível (Backpack só existe com o personagem vivo)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		compraResult:FireClient(player, false, "Personagem não carregado. Tente novamente.")
		return
	end

	local weaponClone = weaponTemplate:Clone()
	local starterGear = player:FindFirstChild("StarterGear")
	local sgClone = starterGear and weaponTemplate:Clone() or nil

	-- Desconta dinheiro e entrega a arma
	din.Value = din.Value - price
	weaponClone.Parent = backpack
	if sgClone then
		sgClone.Parent = starterGear
	end
	
	compraResult:FireClient(player, true, "Arma " .. weaponName .. " comprada com sucesso!")
	print(string.format("[KaliShop] %s comprou %s por $%d", player.Name, weaponName, price))
end)