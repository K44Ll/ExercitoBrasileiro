--!strict
--[[
	PurchaseFlow - compra idempotente com opId sobre o EconomyService.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md §7.4
	Design:   vault/14 - EB Evolution/15 - Integracao da Economia.md

	Problema legado: KaliShopService e HeistJoalheriaV2 debitavam
	Dinheiro.Value direto; dois cliques (ou remotes repetidos) cobravam duas
	vezes e a entrega podia falhar depois da cobranca.

	Fluxo:
	  1. valida o pedido;
	  2. opId = "buy:<itemId>:<requestId>" - o requestId e do cliente/retry e
	     NAO muda entre tentativas da mesma compra;
	  3. EconomyService:Purchase debita uma unica vez por opId;
	  4. retry com o mesmo opId -> ALREADY_APPLIED + recibo original (nunca
	     cobra de novo);
	  5. mesmo requestId com item/preco/fonte diferente -> OPID_CONFLICT;
	  6. falha de entrega -> a cobranca e mantida (DELIVERY_FAILED, retryable):
	     o retry entrega de novo sem cobrar. A entrega DEVE ser idempotente por
	     receipt.opId (contrato do Deliver): um crash entre entregar e
	     responder pode repetir a chamada.
]]

local Service = {}
Service.__index = Service

local MAX_REQUEST_ID = 64
local MAX_ITEM_ID = 80
local REQUEST_ID_PATTERN = "^[%w_%-%.]+$"

export type Request = {
	requestId: string,
	itemId: string,
	price: number,
	source: string?,
}

export type Deps = {
	Economy: any,
	-- Entrega o item DEPOIS do debito. Deve ser idempotente por receipt.opId.
	-- Retorna (entregue: boolean, codigo: string?).
	Deliver: ((player: any, request: Request, receipt: any) -> (boolean, string?))?,
	-- Marcador DURAVEL de entrega por opId (ex.: namespace `purchases` via
	-- DataService). Sem ele o marcador e so em memoria e um retry de requestId
	-- antigo, depois de rejoin, reentrega sem cobrar. MarkDelivered deve ser
	-- gravado ANTES de responder ao cliente (write-ahead).
	DeliveryLedger: {
		IsDelivered: (self: any, opId: string) -> boolean,
		MarkDelivered: (self: any, opId: string) -> (),
	}?,
}

local function isValidRequestId(value: any): boolean
	return type(value) == "string"
		and #value >= 1
		and #value <= MAX_REQUEST_ID
		and string.match(value, REQUEST_ID_PATTERN) ~= nil
end

local function isValidPrice(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
		and value > 0
end

function Service.new(deps: Deps): any
	assert(type(deps) == "table" and deps.Economy ~= nil, "[PurchaseFlow] EconomyService nao injetado")
	return setmetatable({
		_economy = deps.Economy,
		_deliver = deps.Deliver,
		_ledger = deps.DeliveryLedger,
		_delivered = {},
	}, Service)
end

function Service._isDelivered(self: any, opId: string): boolean
	if self._ledger ~= nil then
		return self._ledger:IsDelivered(opId) == true
	end
	return self._delivered[opId] == true
end

function Service._markDelivered(self: any, opId: string): ()
	if self._ledger ~= nil then
		self._ledger:MarkDelivered(opId)
	else
		self._delivered[opId] = true
	end
end

function Service.BuildOpId(itemId: string, requestId: string): string
	return string.format("buy:%s:%s", itemId, requestId)
end

function Service._deliverOnce(self: any, player: any, request: Request, receipt: any): (boolean, string?)
	if self._deliver == nil then
		return true, nil
	end
	local opId = receipt and receipt.opId
	if type(opId) == "string" and self:_isDelivered(opId) then
		return true, nil
	end
	local ok, delivered, code = pcall(self._deliver, player, request, receipt)
	if not ok then
		return false, "DELIVER_ERROR"
	end
	if delivered ~= true then
		return false, code or "DELIVER_FAILED"
	end
	if type(opId) == "string" then
		self:_markDelivered(opId)
	end
	return true, nil
end

function Service.Purchase(self: any, player: any, request: Request?): (boolean, string?, any?)
	if type(request) ~= "table" then
		return false, "INVALID_ARG", nil
	end
	local itemId = request.itemId
	if type(itemId) ~= "string" or itemId == "" or #itemId > MAX_ITEM_ID then
		return false, "INVALID_ARG", nil
	end
	if not isValidRequestId(request.requestId) then
		return false, "INVALID_ARG", nil
	end
	if not isValidPrice(request.price) then
		return false, "INVALID_ARG", nil
	end
	local source = request.source or "Shop"
	local opId = Service.BuildOpId(itemId, request.requestId)

	local ok, code, receipt = self._economy:Purchase(player, itemId, request.price, source, { opId = opId })
	if ok then
		local delivered, deliverCode = self:_deliverOnce(player, request, receipt)
		if not delivered then
			return false, "DELIVERY_FAILED", { receipt = receipt, code = deliverCode, retryable = true }
		end
		return true, nil, receipt
	end

	if code == "DUPLICATE_OP" then
		-- O opId ja foi aplicado: so e retry seguro se for a MESMA compra.
		if type(receipt) ~= "table" or receipt.source ~= source or receipt.amount ~= -request.price then
			return false, "OPID_CONFLICT", receipt
		end
		local delivered, deliverCode = self:_deliverOnce(player, request, receipt)
		if not delivered then
			return false, "DELIVERY_FAILED", { receipt = receipt, code = deliverCode, retryable = true }
		end
		return true, "ALREADY_APPLIED", receipt
	end

	return false, code, receipt
end

return Service
