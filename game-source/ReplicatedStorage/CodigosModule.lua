-- CodigosModule
-- Módulo central de códigos. Adicione seus códigos aqui!
-- Tipos de recompensa:
--   money(player, numero)     → dá dinheiro ao jogador
--   item(player, localizacao) → dá um item (clone de um objeto no ReplicatedStorage)

local CodigosModule = {}

-- ===================================================
-- TABELA DE CÓDIGOS
-- Formato:
--   ["CODIGO"] = {
--       rewardType  = "money" | "item",
--       amount      = número  (se rewardType == "money"),
--       location    = caminho (se rewardType == "item"), ex: "Armas.Pistola"
--       description = "texto exibido no popup"
--   }
-- ===================================================
CodigosModule.Codigos = {

	["BEMVINDO"] = {
		rewardType  = "money",
		amount      = 500,
		description = "Bônus de boas-vindas! +$500"
	},

	["MILITAR100"] = {
		rewardType  = "money",
		amount      = 1000,
		description = "Código militar especial! +$1.000"
	},
	
	-- ["DEVTEST"] removido na Rodada 2 (Seguranca): codigo de teste com 10^9 nao pode existir em producao.

}

-- ===================================================
-- FUNÇÕES UTILITÁRIAS (usadas no servidor)
-- ===================================================

--- Dá dinheiro ao jogador
---@param player Player
---@param amount number
function CodigosModule.money(player, amount)
	local eco = player:FindFirstChild("Economia")
	if eco then
		local din = eco:FindFirstChild("Dinheiro")
		if din then
			din.Value = din.Value + amount
			return true
		end
	end
	return false
end

--- Dá um item ao jogador clonando do ReplicatedStorage
--- location: string no formato "Pasta.NomeDoItem" (relativo ao ReplicatedStorage)
---@param player Player
---@param location string
function CodigosModule.item(player, location)
	local rs = game:GetService("ReplicatedStorage")

	local obj = rs
	for _, part in ipairs(string.split(location, ".")) do
		obj = obj:FindFirstChild(part)
		if not obj then
			warn("[CodigosModule] Item não encontrado:", location)
			return false
		end
	end

	local backpack = player:FindFirstChild("Backpack")
	if not backpack then
		warn("[CodigosModule] Backpack do jogador não encontrado:", player.Name)
		return false
	end

	local clone = obj:Clone()
	clone.Parent = backpack
	return true
end

return CodigosModule