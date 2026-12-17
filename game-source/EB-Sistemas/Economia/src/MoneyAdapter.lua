--!strict
--[[
	MoneyAdapter - shim da interface legada de dinheiro sobre o EconomyService.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md §7.4
	Design:   vault/14 - EB Evolution/15 - Integracao da Economia.md

	Substitui (sem alterar a assinatura dos chamadores antigos):
	  MoneyService:AddMoney(plr, q)    -> EconomyService:Credit(player, q, source, { opId })
	  MoneyService:RemoveMoney(plr, q) -> EconomyService:Debit(player, q, source, { opId })

	O que este shim NAO faz (de proposito):
	  - nao le nem escreve Player.Economia.Dinheiro (o espelho e do EconomyService);
	  - nao le o BoolValue 2xMoney: o multiplicador e decisao do EconomyService
	    (lista MULTIPLIABLE, hoje vazia por decisao do dono - Q7);
	  - nao persiste nada: ledger, recibo e persistencia sao do EconomyService.

	Retorno aditivo: (ok, codigo?, recibo?). Chamadores legados ignoram os
	retornos; consumidores novos usam o recibo para idempotencia e extrato.
]]

export type Options = {
	source: string?,
	opId: string?,
}

export type Deps = {
	Economy: any,
	CreditSource: string?,
	DebitSource: string?,
}

local Service = {}
Service.__index = Service

-- Normaliza para inteiro positivo. Rejeita NaN/inf/<= 0; floor preserva o
-- comportamento legado do IntValue (que so guarda inteiros).
local function normalizeAmount(value: any): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	local amount = math.floor(value)
	if amount <= 0 then
		return nil
	end
	return amount
end

function Service.new(deps: Deps): any
	assert(type(deps) == "table" and deps.Economy ~= nil, "[MoneyAdapter] EconomyService nao injetado")
	return setmetatable({
		_economy = deps.Economy,
		_creditSource = deps.CreditSource or "Reward",
		_debitSource = deps.DebitSource or "Shop",
	}, Service)
end

function Service.AddMoney(self: any, player: any, amount: any, options: Options?): (boolean, string?, any?)
	local normalized = normalizeAmount(amount)
	if normalized == nil then
		return false, "INVALID_ARG", nil
	end
	options = options or {}
	return self._economy:Credit(player, normalized, options.source or self._creditSource, { opId = options.opId })
end

function Service.RemoveMoney(self: any, player: any, amount: any, options: Options?): (boolean, string?, any?)
	local normalized = normalizeAmount(amount)
	if normalized == nil then
		return false, "INVALID_ARG", nil
	end
	options = options or {}
	return self._economy:Debit(player, normalized, options.source or self._debitSource, { opId = options.opId })
end

-- Consulta (nunca erro por ausencia): saldo do ledger ou nil.
function Service.GetBalance(self: any, player: any): number?
	return self._economy:GetBalance(player)
end

return Service
