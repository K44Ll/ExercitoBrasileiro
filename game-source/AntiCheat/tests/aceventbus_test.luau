-- Testes de ACEventBus (cenarios BUS-xx de docs/Testes-manuais-Sonia.md).
local Harness = require("./harness")
local ACEventBus = require("../src/ACEventBus")

local H = Harness.new("ACBus")

H:test("BUS-01 assinatura e disparo por categoria", function()
	local bus = ACEventBus.New()
	local calls = {}
	local conn = bus:Subscribe("Combat", function(event)
		table.insert(calls, event.n)
	end)
	Harness.truthy(bus:Publish({ category = "Combat", n = 1 }))
	Harness.equal(#calls, 1)
	Harness.equal(calls[1], 1)
	conn:Disconnect()
end)

H:test("BUS-02 isolamento entre categorias", function()
	local bus = ACEventBus.New()
	local combatCalls, economyCalls = 0, 0
	bus:Subscribe("Combat", function()
		combatCalls += 1
	end)
	bus:Subscribe("Economy", function()
		economyCalls += 1
	end)
	bus:Publish({ category = "Combat" })
	Harness.equal(combatCalls, 1)
	Harness.equal(economyCalls, 0)
end)

H:test("BUS-03 multiplos handlers na ordem", function()
	local bus = ACEventBus.New()
	local order = {}
	for index = 1, 3 do
		bus:Subscribe("Combat", function()
			table.insert(order, index)
		end)
	end
	bus:Publish({ category = "Combat" })
	Harness.equal(table.concat(order, ","), "1,2,3")
end)

H:test("BUS-04 wildcard", function()
	local bus = ACEventBus.New()
	local calls = 0
	bus:SubscribeAll(function()
		calls += 1
	end)
	bus:Publish({ category = "Combat" })
	bus:Publish({ category = "Economy" })
	Harness.equal(calls, 2)
end)

H:test("BUS-05 erro em handler nao derruba o barramento", function()
	local messages = {}
	ACEventBus.SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	local bus = ACEventBus.New()
	local healthyRan = false
	bus:Subscribe("X", function()
		error("boom")
	end)
	bus:Subscribe("X", function()
		healthyRan = true
	end)
	bus:Publish({ category = "X" })
	ACEventBus.SetErrorHandler(nil)
	Harness.truthy(healthyRan, "handler sadio executou")
	Harness.equal(#messages, 1, "uma mensagem de erro")
	Harness.contains(messages[1], "boom")
end)

H:test("BUS-06 yield e contrariado em modo estrito", function()
	local messages = {}
	ACEventBus.SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	local bus = ACEventBus.New({ strictYields = true })
	local yielded = false
	local afterRan = false
	bus:Subscribe("Y", function()
		yielded = true
		coroutine.yield()
	end)
	bus:Subscribe("Y", function()
		afterRan = true
	end)
	bus:Publish({ category = "Y" })
	ACEventBus.SetErrorHandler(nil)
	Harness.truthy(yielded, "handler comecou")
	Harness.truthy(afterRan, "proximo handler executou")
	Harness.contains(table.concat(messages, "|"), "yield")
end)

H:test("BUS-07 modo normal nao cria corrotina", function()
	local bus = ACEventBus.New()
	local outer = coroutine.running()
	local inner = nil
	bus:Subscribe("Z", function()
		inner = coroutine.running()
	end)
	bus:Publish({ category = "Z" })
	Harness.equal(inner, outer)
end)

H:test("BUS-08 desconectar durante o disparo", function()
	local bus = ACEventBus.New()
	local order = {}
	local connB
	bus:Subscribe("Q", function()
		table.insert(order, "A")
		connB:Disconnect()
	end)
	connB = bus:Subscribe("Q", function()
		table.insert(order, "B")
	end)
	bus:Publish({ category = "Q" })
	Harness.equal(table.concat(order, ","), "A")
end)

H:test("BUS-09 inscrever durante o disparo", function()
	local bus = ACEventBus.New()
	local order = {}
	local connC = nil
	bus:Subscribe("R", function()
		table.insert(order, "A")
		if not connC then
			connC = bus:Subscribe("R", function()
				table.insert(order, "C")
			end)
		end
	end)
	bus:Publish({ category = "R" })
	Harness.equal(table.concat(order, ","), "A", "C nao roda no mesmo disparo")
	bus:Publish({ category = "R" })
	Harness.equal(table.concat(order, ","), "A,A,C", "C roda no proximo")
end)

H:test("BUS-10 evento invalido", function()
	local bus = ACEventBus.New()
	local calls = 0
	bus:SubscribeAll(function()
		calls += 1
	end)
	Harness.falsy(bus:Publish(nil))
	Harness.falsy(bus:Publish({}))
	Harness.falsy(bus:Publish({ category = 1 }))
	Harness.equal(calls, 0)
end)

H:test("BUS-11 categoria vazia", function()
	local bus = ACEventBus.New()
	Harness.falsy(bus:Publish({ category = "" }))
end)

H:test("BUS-12 categoria longa", function()
	local bus = ACEventBus.New()
	Harness.falsy(bus:Publish({ category = string.rep("x", 100) }))
end)

H:test("BUS-13 conexao idempotente", function()
	local bus = ACEventBus.New()
	local calls = 0
	local conn = bus:Subscribe("X", function()
		calls += 1
	end)
	conn:Disconnect()
	conn:Disconnect()
	bus:Publish({ category = "X" })
	Harness.equal(calls, 0)
end)

H:test("BUS-14 contagem de handlers", function()
	local bus = ACEventBus.New()
	bus:Subscribe("Combat", function() end)
	bus:Subscribe("Combat", function() end)
	bus:SubscribeAll(function() end)
	Harness.equal(bus:HandlerCount("Combat"), 2)
	Harness.equal(bus:HandlerCount("X"), 0)
	Harness.equal(bus:HandlerCount(), 3)
end)

H:test("BUS-15 Clear", function()
	local bus = ACEventBus.New()
	local calls = 0
	bus:Subscribe("X", function()
		calls += 1
	end)
	bus:Clear()
	bus:Publish({ category = "X" })
	Harness.equal(calls, 0)
	Harness.equal(bus:HandlerCount(), 0)
end)

H:test("BUS-16 Publish e sincrono", function()
	local bus = ACEventBus.New()
	bus:Subscribe("X", function()
		return 1
	end)
	Harness.truthy(bus:Publish({ category = "X" }))
end)

H:test("BUS-17 independente do Roblox", function()
	Harness.equal(type(ACEventBus.New()), "table")
end)

H:finish()
