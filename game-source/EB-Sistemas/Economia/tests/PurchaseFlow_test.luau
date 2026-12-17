-- Testes do PurchaseFlow: compra idempotente por opId sobre o EconomyService real.
local Harness = require("../../../EB-Core/tests/harness")
local Env = require("./economy_env")
local PurchaseFlow = require("../src/PurchaseFlow")

local H = Harness.new("PurchaseFlow")

local function make(options: any?)
	local env = Env.new(options)
	local deliveries = {}
	local flowOptions = {
		Economy = env.economy,
		Deliver = function(player: any, request: any, receipt: any): (boolean, string?)
			table.insert(deliveries, { player = player, request = request, receipt = receipt })
			if options and options.deliverFails then
				return false, "OUT_OF_STOCK"
			end
			if options and options.deliverThrows then
				error("falha na entrega")
			end
			return true, nil
		end,
	}
	if options and options.noDeliver then
		flowOptions.Deliver = nil
	end
	local flow = PurchaseFlow.new(flowOptions)
	return env, flow, deliveries
end

H:test("compra idempotente: debita uma vez, entrega apos o recibo", function()
	local env, flow, deliveries = make()
	local player = env:addPlayer(1, "Ana", 100)
	local ok, code, receipt = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(receipt.amount, -30)
	Harness.equal(receipt.source, "Shop")
	Harness.equal(env:balance(player), 70)
	Harness.equal(#deliveries, 1)
	Harness.equal(deliveries[1].receipt.opId, receipt.opId)
end)

H:test("retry com o mesmo requestId nao cobra de novo nem reentrega", function()
	local env, flow, deliveries = make()
	local player = env:addPlayer(1, "Ana", 100)
	local _, _, first = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	local ok, code, second = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.truthy(ok)
	Harness.equal(code, "ALREADY_APPLIED")
	Harness.equal(second.opId, first.opId)
	Harness.equal(env:balance(player), 70)
	Harness.equal(#deliveries, 1, "entrega nao repete")
end)

H:test("mesmo requestId com preco diferente e OPID_CONFLICT (nao cobra)", function()
	local env, flow = make()
	local player = env:addPlayer(1, "Ana", 100)
	Harness.truthy(flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 }))
	local ok, code = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 50 })
	Harness.falsy(ok)
	Harness.equal(code, "OPID_CONFLICT")
	Harness.equal(env:balance(player), 70)
end)

H:test("requestId diferente cobra de novo", function()
	local env, flow = make()
	local player = env:addPlayer(1, "Ana", 100)
	Harness.truthy(flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 }))
	Harness.truthy(flow:Purchase(player, { requestId = "r2", itemId = "FN FAL", price = 30 }))
	Harness.equal(env:balance(player), 40)
end)

H:test("saldo insuficiente nao cobra nem entrega", function()
	local env, flow, deliveries = make()
	local player = env:addPlayer(1, "Ana", 10)
	local ok, code = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.falsy(ok)
	Harness.equal(code, "INSUFFICIENT_FUNDS")
	Harness.equal(env:balance(player), 10)
	Harness.equal(#deliveries, 0)
end)

H:test("pedido invalido e rejeitado antes de tocar na economia", function()
	local env, flow = make()
	local player = env:addPlayer(1, "Ana", 100)
	local invalid = {
		nil,
		{ requestId = "", itemId = "FN FAL", price = 10 },
		{ requestId = "com espaço", itemId = "FN FAL", price = 10 },
		{ requestId = "r1", itemId = "", price = 10 },
		{ requestId = "r1", itemId = "FN FAL", price = 0 },
		{ requestId = "r1", itemId = "FN FAL", price = -1 },
		{ requestId = "r1", itemId = "FN FAL", price = 1.5 },
		{ requestId = "r1", itemId = "FN FAL", price = 0 / 0 },
	}
	for _, request in ipairs(invalid) do
		local ok, code = flow:Purchase(player, request)
		Harness.falsy(ok)
		Harness.equal(code, "INVALID_ARG")
	end
	Harness.equal(env:balance(player), 100)
end)

H:test("falha de entrega mantem a cobranca; retry entrega sem cobrar", function()
	local env, flow = make({ deliverFails = true })
	local player = env:addPlayer(1, "Ana", 100)
	local ok, code, detail = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.falsy(ok)
	Harness.equal(code, "DELIVERY_FAILED")
	Harness.equal(detail.code, "OUT_OF_STOCK")
	Harness.truthy(detail.retryable)
	Harness.equal(env:balance(player), 70, "cobranca mantida ate a entrega")

	local retryEnv, retryFlow, deliveries = make()
	local retryPlayer = retryEnv:addPlayer(1, "Ana", 100)
	Harness.truthy(retryFlow:Purchase(retryPlayer, { requestId = "r1", itemId = "FN FAL", price = 30 }))
	Harness.equal(#deliveries, 1)
end)

H:test("retry apos falha de entrega entrega sem cobrar de novo", function()
	local env = Env.new()
	local player = env:addPlayer(1, "Ana", 100)
	local fail = true
	local deliveries = 0
	local flow = PurchaseFlow.new({
		Economy = env.economy,
		Deliver = function(): (boolean, string?)
			deliveries += 1
			if fail then
				return false, "OUT_OF_STOCK"
			end
			return true, nil
		end,
	})
	local ok = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.falsy(ok)
	fail = false
	local retryOk, retryCode = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.truthy(retryOk)
	Harness.equal(retryCode, "ALREADY_APPLIED")
	Harness.equal(env:balance(player), 70, "cobrado uma unica vez")
	Harness.equal(deliveries, 2, "duas tentativas de entrega, um debito")
end)

H:test("Deliver que lanca erro vira DELIVERY_FAILED/DELIVER_ERROR", function()
	local env, flow = make({ deliverThrows = true })
	local player = env:addPlayer(1, "Ana", 100)
	local ok, code, detail = flow:Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.falsy(ok)
	Harness.equal(code, "DELIVERY_FAILED")
	Harness.equal(detail.code, "DELIVER_ERROR")
end)

H:test("sem Deliver a compra conclui normalmente e aceita fonte customizada", function()
	local env, flow = make({ noDeliver = true })
	local player = env:addPlayer(1, "Ana", 100)
	local ok, _, receipt = flow:Purchase(player, { requestId = "r1", itemId = "Jammer", price = 20, source = "Heist" })
	Harness.truthy(ok)
	Harness.equal(receipt.source, "Heist")
	Harness.equal(env:balance(player), 80)
end)

H:test("DeliveryLedger duravel evita reentrega apos 'rejoin' (nova instancia)", function()
	local env = Env.new()
	local player = env:addPlayer(1, "Ana", 100)
	local marks = {}
	local ledger = {
		IsDelivered = function(_self: any, opId: string): boolean
			return marks[opId] == true
		end,
		MarkDelivered = function(_self: any, opId: string): ()
			marks[opId] = true
		end,
	}
	local deliveries = 0
	local function newFlow(): any
		return PurchaseFlow.new({
			Economy = env.economy,
			DeliveryLedger = ledger,
			Deliver = function(): (boolean, string?)
				deliveries += 1
				return true, nil
			end,
		})
	end

	Harness.truthy(newFlow():Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 }))
	Harness.equal(deliveries, 1)
	-- "rejoin": nova instancia, mesma economia e mesmo ledger duravel
	local ok, code = newFlow():Purchase(player, { requestId = "r1", itemId = "FN FAL", price = 30 })
	Harness.truthy(ok)
	Harness.equal(code, "ALREADY_APPLIED")
	Harness.equal(deliveries, 1, "nao reentrega sem cobrar")
	Harness.equal(env:balance(player), 70)
end)

H:finish()
