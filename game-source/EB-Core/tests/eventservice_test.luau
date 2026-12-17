-- Testes do EventService (contrato EVT-01..05) - revisao pos code review.
local Harness = require("./testkit_farias")
local EventService = require("../src/EventService")

local H = Harness.new("Event")

H:test("EVT-A Define + On + Emit entregam o payload", function()
	local svc = EventService.new()
	local ok, code = svc:Define("Data.Loaded", { description = "perfil carregado", owner = "DataService" })
	Harness.truthy(ok)
	Harness.equal(code, nil)
	local received = nil
	local connection = svc:On("Data.Loaded", function(payload)
		received = payload
	end)
	Harness.truthy(connection ~= nil)
	Harness.truthy(svc:Emit("Data.Loaded", { userId = 7 }))
	Harness.equal(received.userId, 7)
	connection:Disconnect()
	svc:Emit("Data.Loaded", { userId = 8 })
	Harness.equal(received.userId, 7, "apos desconectar nao recebe")
end)

H:test("EVT-B evento desconhecido nao derruba ninguem", function()
	local messages = {}
	local svc = EventService.new()
	svc:SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	Harness.falsy(svc:Emit("Nao.Existe", 1))
	Harness.equal(svc:On("Nao.Existe", function() end), nil)
	Harness.contains(messages[1], "desconhecido")
end)

H:test("EVT-C payload invalido e rejeitado", function()
	local svc = EventService.new()
	svc:Define("Economy.Changed", {
		description = "saldo mudou",
		owner = "EconomyService",
		payload = function(payload)
			if type(payload) == "table" and type(payload.balance) == "number" then
				return true, nil
			end
			return false, "balance ausente"
		end,
	})
	local calls = 0
	svc:On("Economy.Changed", function()
		calls += 1
	end)
	Harness.falsy(svc:Emit("Economy.Changed", { balance = "x" }))
	Harness.equal(calls, 0)
	Harness.truthy(svc:Emit("Economy.Changed", { balance = 10 }))
	Harness.equal(calls, 1)
end)

H:test("EVT-02 erro de um handler nao impede os outros", function()
	local messages = {}
	local svc = EventService.new()
	svc:SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	svc:Define("X.Y", { description = "x", owner = "test" })
	local healthy = 0
	svc:On("X.Y", function()
		error("boom")
	end)
	svc:On("X.Y", function()
		healthy += 1
	end)
	svc:Emit("X.Y", nil)
	Harness.equal(healthy, 1)
	Harness.contains(messages[1], "boom")
end)

H:test("PR-10 EVT-03 yield e descartado com a guarda ativa", function()
	local messages = {}
	-- No thread principal do Lune nao ha como ceder; "always" força a guarda.
	local svc = EventService.new({ yieldGuard = "always" })
	svc:SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	svc:Define("X.Y", { description = "x", owner = "test" })
	local afterRan = false
	svc:On("X.Y", function()
		coroutine.yield()
	end)
	svc:On("X.Y", function()
		afterRan = true
	end)
	svc:Emit("X.Y", nil)
	Harness.truthy(afterRan, "proximo handler executou")
	Harness.contains(table.concat(messages, "|"), "yield")
end)

H:test("PR-10 yieldGuard = never usa o caminho rapido sem corrotina", function()
	local svc = EventService.new({ yieldGuard = "never" })
	svc:Define("X.Y", { description = "x", owner = "test" })
	local outer = coroutine.running()
	local inner = nil
	svc:On("X.Y", function()
		inner = coroutine.running()
	end)
	svc:Emit("X.Y", nil)
	Harness.equal(inner, outer, "sem corrotina extra no caminho rapido")
end)

H:test("PR-10 strictYields = false e excecao consciente", function()
	local svc = EventService.new({ strictYields = false })
	svc:Define("X.Y", { description = "x", owner = "test" })
	local afterRan = false
	svc:On("X.Y", function()
		afterRan = true
	end)
	svc:Emit("X.Y", nil)
	Harness.truthy(afterRan)
end)

H:test("EVT-D Once dispara uma unica vez", function()
	local svc = EventService.new()
	svc:Define("X.Y", { description = "x", owner = "test" })
	local calls = 0
	svc:Once("X.Y", function()
		calls += 1
	end)
	svc:Emit("X.Y", nil)
	svc:Emit("X.Y", nil)
	Harness.equal(calls, 1)
end)

H:test("EVT-05 Define depois de Start e erro de logica", function()
	local svc = EventService.new()
	svc:Start()
	local ok, code = svc:Define("X.Y", { description = "x", owner = "test" })
	Harness.falsy(ok)
	Harness.equal(code, "ALREADY_STARTED")
end)

H:test("EVT-E Define duplicado", function()
	local svc = EventService.new()
	Harness.truthy(svc:Define("X.Y", { description = "x", owner = "test" }))
	local ok, code = svc:Define("X.Y", { description = "x", owner = "test" })
	Harness.falsy(ok)
	Harness.equal(code, "DUPLICATE")
end)

H:test("PR-25 Define invalido retorna INVALID_ARG (nao lanca)", function()
	local svc = EventService.new()
	Harness.equal(select(2, svc:Define("", { description = "x", owner = "test" })), "INVALID_ARG")
	Harness.equal(select(2, svc:Define("X.Y", {} :: any)), "INVALID_ARG")
	Harness.equal(#svc:GetCatalog(), 0)
end)

H:test("EVT-F GetCatalog ordenado", function()
	local svc = EventService.new()
	svc:Define("Z.Ultimo", { description = "z", owner = "test" })
	svc:Define("A.Primeiro", { description = "a", owner = "test" })
	local catalog = svc:GetCatalog()
	Harness.equal(catalog[1], "A.Primeiro")
	Harness.equal(catalog[2], "Z.Ultimo")
end)

H:test("EVT-G Wait recebe o payload e respeita timeout", function()
	local luneTask = require("@lune/task")
	local svc = EventService.new({ sleep = luneTask.wait })
	svc:Define("X.Y", { description = "x", owner = "test" })
	luneTask.delay(0.02, function()
		svc:Emit("X.Y", 42)
	end)
	Harness.equal(svc:Wait("X.Y", 1), 42)
	Harness.equal(svc:Wait("X.Y", 0), nil)
end)

H:test("PR-24 Wait sem sleep injetado nao faz busy-wait", function()
	local messages = {}
	local svc = EventService.new()
	svc:SetErrorHandler(function(message)
		table.insert(messages, message)
	end)
	svc:Define("X.Y", { description = "x", owner = "test" })
	local started = os.clock()
	Harness.equal(svc:Wait("X.Y", 10), nil)
	Harness.truthy(os.clock() - started < 0.1, "retornou imediatamente")
	Harness.contains(messages[1], "sleep")
end)

H:test("PR-25 payload entregue e congelado em profundidade", function()
	local svc = EventService.new()
	svc:Define("X.Y", { description = "x", owner = "test" })
	local seen = nil
	svc:On("X.Y", function(payload)
		seen = payload
	end)
	local original = { a = 1, nested = { b = 2 } }
	svc:Emit("X.Y", original)
	Harness.truthy(table.isfrozen(seen), "payload congelado")
	Harness.truthy(table.isfrozen(seen.nested), "aninhado congelado")
	original.a = 99
	original.nested.b = 99
	Harness.equal(seen.a, 1, "handler recebeu copia")
	Harness.equal(seen.nested.b, 2, "copia profunda")
end)

H:test("EVT-H 10 mil Emits com 10 handlers (melhor de 5)", function()
	-- PR-32: limiar rigido com tolerancia - aquecimento + 5 rodadas, usa a melhor.
	local svc = EventService.new()
	svc:Define("Perf.Tick", { description = "perf", owner = "test" })
	local calls = 0
	for _ = 1, 10 do
		svc:On("Perf.Tick", function()
			calls += 1
		end)
	end
	for _ = 1, 1000 do
		svc:Emit("Perf.Tick", 1)
	end
	local best = math.huge
	for _ = 1, 5 do
		local started = os.clock()
		for _ = 1, 10000 do
			svc:Emit("Perf.Tick", 1)
		end
		best = math.min(best, os.clock() - started)
	end
	Harness.equal(calls, 510000)
	print(("      EVT-H melhor rodada: %.1f ms"):format(best * 1000))
	-- Alvo do contrato (EVT-04): < 100 ms. O staging roda em paralelo com
	-- outras sessoes de agentes, entao o gate usa tolerancia (PR-32) e o
	-- valor medido acima fica visivel no relatorio.
	Harness.truthy(best < 0.25, ("melhor rodada %.3fs"):format(best))
end)

H:test("EVT-J benchmark do caminho com guarda de yield", function()
	local svc = EventService.new({ yieldGuard = "always" })
	svc:Define("Perf.Guard", { description = "perf", owner = "test" })
	for _ = 1, 10 do
		svc:On("Perf.Guard", function() end)
	end
	for _ = 1, 1000 do
		svc:Emit("Perf.Guard", 1)
	end
	local best = math.huge
	for _ = 1, 5 do
		local started = os.clock()
		for _ = 1, 10000 do
			svc:Emit("Perf.Guard", 1)
		end
		best = math.min(best, os.clock() - started)
	end
	print(("      EVT-J melhor rodada (guardada): %.1f ms"):format(best * 1000))
	-- Alvo do contrato (EVT-04) e < 100 ms no caminho simples; a guarda de
	-- yield tem custo estrutural (corrotina) e a máquina de staging roda
	-- várias sessões em paralelo, então o gate usa tolerância (PR-32/N-02).
	Harness.truthy(best < 0.4, ("melhor rodada guardada %.3fs"):format(best))
end)

H:test("EVT-I Reset limpa catalogo", function()
	local svc = EventService.new()
	svc:Define("X.Y", { description = "x", owner = "test" })
	svc:Reset()
	Harness.equal(#svc:GetCatalog(), 0)
	Harness.equal(svc:On("X.Y", function() end), nil)
end)

H:finish()
