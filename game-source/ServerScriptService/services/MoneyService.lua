local Knit = require(game.ReplicatedStorage.Packages.Knit)
local TextSafety = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local PIX_COOLDOWN = 30
local MAX_TARGET_NAME_LENGTH = 50

local MoneyService = Knit.CreateService {
	Name = "MoneyService",
	Client = {}
}

function MoneyService:AddMoney(plr, q)
	if type(q) ~= "number" or q ~= q or q == math.huge or q == -math.huge then return end
	local money2x = plr:FindFirstChild("2xMoney") or plr:WaitForChild("2xMoney", 5)
	local dinheiro = plr:WaitForChild("Economia"):WaitForChild("Dinheiro")
	if money2x and money2x.Value == true then
		dinheiro.Value += q * 2
	else
		dinheiro.Value += q
	end

end

function MoneyService:Pix(emissor, remetente, q)
	q = math.floor(q)
	if q ~= q or q <= 0 or q == math.huge then
		return false
	end
	local ecoEmissor = emissor:FindFirstChild("Economia")
	local ecoRemetente = remetente:FindFirstChild("Economia")
	local dinheiroemissor = ecoEmissor and ecoEmissor:FindFirstChild("Dinheiro")
	local dinheiroremetente = ecoRemetente and ecoRemetente:FindFirstChild("Dinheiro")
	if not dinheiroemissor or not dinheiroremetente then
		return false
	end
	if dinheiroemissor.Value < q then
		return false
	end
	local taxat = math.random(10, 30)
	local taxa = q * (taxat / 100)
	dinheiroemissor.Value -= q
	dinheiroremetente.Value += q - math.floor(taxa)
	return true

end


function MoneyService.Client:SendPix(player, targetName, amount)
	if type(targetName) ~= "string" or type(amount) ~= "number" then
		return false, "Dados inválidos."
	end

	if amount ~= amount or amount == math.huge or amount == -math.huge then
		return false, "Valor inválido."
	end

	targetName = TextSafety.ValidateIdentifier(targetName, MAX_TARGET_NAME_LENGTH)
	if not targetName then
		return false, "Nome de jogador invalido."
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
	
	-- Prioriza o Name (único). DisplayName só é aceito se não houver ambiguidade.
	local targetPlayer = nil
	local displayMatches = {}
	local lowerTarget = string.lower(targetName)
	for _, p in ipairs(game.Players:GetPlayers()) do
		if string.lower(p.Name) == lowerTarget then
			targetPlayer = p
			break
		elseif string.lower(p.DisplayName) == lowerTarget then
			table.insert(displayMatches, p)
		end
	end
	if not targetPlayer and #displayMatches == 1 then
		targetPlayer = displayMatches[1]
	elseif not targetPlayer and #displayMatches > 1 then
		return false, "Mais de um jogador usa esse nome de exibição. Use o nome de usuário."
	end
	
	if not targetPlayer then
		return false, "Jogador não encontrado no servidor."
	end
	
	if targetPlayer == player then
		return false, "Você não pode enviar um Pix para si mesmo."
	end
	
	local allowed, remaining = TextSafety.CheckRateLimit(player, "PixTransfer", PIX_COOLDOWN)
	if not allowed then
		return false, ("Aguarde %ds antes de enviar outro Pix."):format(remaining)
	end
	
	local ok, transferiu = pcall(function()
		return self.Server:Pix(player, targetPlayer, amount)
	end)
	if not ok or not transferiu then
		return false, "Não foi possível concluir o Pix."
	end
	
	return true, "Pix enviado com sucesso!"
end

function MoneyService:KnitStart()
	print("[MONEY] MoneyService iniciado")

end

return MoneyService