local Knit = require(game.ReplicatedStorage.Packages.Knit)
local ds = game:GetService("DataStoreService")
local store = ds:GetDataStore("PlayerData")
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local PIX_COOLDOWN = 30
local MAX_TARGET_NAME_LENGTH = 50

local MoneyService = Knit.CreateService {
	Name = "MoneyService",
	Client = {}
}

function MoneyService:AddMoney(plr, q)
	local money2x = plr:WaitForChild("Money2x")
	local dinheiro = plr:WaitForChild("Economia"):WaitForChild("Dinheiro")
	if money2x.Value == true then
		dinheiro.Value += q * 2
	else
		dinheiro.Value += q
	end

end

function MoneyService:RemoveMoney(plr, q)
	local dinheiro = plr:WaitForChild("Economia"):WaitForChild("Dinheiro")
	dinheiro.Value -= q

end

function MoneyService:Pix(emissor, remetente, q)
	local dinheiroemissor = emissor:WaitForChild("Economia"):WaitForChild("Dinheiro")
	local dinheiroremetente = remetente:WaitForChild("Economia"):WaitForChild("Dinheiro")
	local taxat = math.random(10, 30)
	local taxa = q * (taxat / 100)
	dinheiroemissor.Value -= q
	dinheiroremetente.Value += q - taxa

end


function MoneyService.Client:SendPix(player, targetName, amount)
	if type(targetName) ~= "string" or type(amount) ~= "number" then
		return false, "Dados inválidos."
	end

	targetName = TextSafety.ValidateIdentifier(targetName, MAX_TARGET_NAME_LENGTH)
	if not targetName then
		return false, "Nome de jogador invalido."
	end

	local allowed, remaining = TextSafety.CheckRateLimit(player, "PixTransfer", PIX_COOLDOWN)
	if not allowed then
		return false, ("Aguarde %ds antes de enviar outro Pix."):format(remaining)
	end
	
	amount = math.floor(amount)
	if amount <= 0 then
		return false, "O valor deve ser maior que zero."
	end
	
	local eco = player:FindFirstChild("Economia")
	if not eco then return false, "Erro na economia." end
	local dinheiro = eco:FindFirstChild("Dinheiro")
	
	if not dinheiro or dinheiro.Value < amount then
		return false, "Você não tem saldo suficiente."
	end
	
	local targetPlayer = nil
	for _, p in ipairs(game.Players:GetPlayers()) do
		if string.lower(p.Name) == string.lower(targetName) or string.lower(p.DisplayName) == string.lower(targetName) then
			targetPlayer = p
			break
		end
	end
	
	if not targetPlayer then
		return false, "Jogador não encontrado no servidor."
	end
	
	if targetPlayer == player then
		return false, "Você não pode enviar um Pix para si mesmo."
	end
	
	self.Server:Pix(player, targetPlayer, amount)
	
	return true, "Pix enviado com sucesso!"
end

function MoneyService:KnitStart()
	print("[MONEY] MoneyService iniciado")

end

return MoneyService
