-- Testes de ACRemoteGuard (roteiro de docs/Testes-manuais.md, secao 3).
-- Sem remotes reais e sem rede: o modulo e carregado em sandbox com mocks
-- minimos de game/script/require. Cenarios de attach com RemoteEvent real
-- ficam pendentes (exigem runtime Roblox).
local Harness = require("./harness")
local Sandbox = require("./sandbox")

local ACRateLimiter = Sandbox.load("src/ACRateLimiter.lua", { typeof = Sandbox.typeofWithMocks })

local gameMock = {
	GetService = function(_self, name)
		if name == "Players" then
			return {
				GetPlayers = function()
					return {}
				end,
				PlayerRemoving = { Connect = function()
					return { Disconnect = function() end }
				end },
			}
		end
		return {}
	end,
}

local ACRemoteGuard = Sandbox.load("src/ACRemoteGuard.lua", {
	typeof = Sandbox.typeofWithMocks,
	game = gameMock,
	script = { Parent = { ACRateLimiter = ACRateLimiter } },
	require = function(_target)
		return ACRateLimiter
	end,
})

local V = Sandbox.load("src/ACValidate.lua", { game = gameMock })

local H = Harness.new("ACGuard")
local player = Sandbox.fakePlayer(1)
player.Name = "TestPlayer"

local function newGuard(extra)
	local options = { enforce = false, discover = false, logger = function() end }
	for key, value in extra or {} do
		options[key] = value
	end
	return ACRemoteGuard.new(options)
end

local function newHarness(extra)
	local guard = newGuard(extra)
	local received = {}
	local registration = guard:register("teste.schema", {
		args = { V.number(0, 10), V.string(4) },
		rate = { burst = 3, perSecond = 1 },
		context = function(_player, args)
			if args[1] > 5 then
				return false, "maior-que-5"
			end
			return true
		end,
	})
	local safe = registration.wrap(function(_player, first, second)
		table.insert(received, { n = first, s = second })
		return "ok"
	end)
	return guard, safe, received
end

H:test("GRD-01 chamada valida passa", function()
	local guard, safe, received = newHarness()
	Harness.equal(safe(player, 5, "abcd"), "ok")
	Harness.equal(#received, 1)
	Harness.equal(#guard:drainEvents(), 0)
end)

H:test("GRD-02 sombra deixa passar e registra N1", function()
	local guard, safe, received = newHarness()
	Harness.equal(safe(player, 5, "abcd"), "ok")
	Harness.equal(safe(player, 0 / 0, "abcd"), "ok")
	Harness.equal(#received, 2)
	local events = guard:drainEvents()
	Harness.equal(#events, 1)
	Harness.equal(events[1].level, "N1")
end)

H:test("GRD-03 evento tem trust/remote/arg1 redigidos", function()
	local guard, safe = newHarness()
	safe(player, 0 / 0, "abcd")
	local event = guard:drainEvents()[1]
	Harness.equal(event.trust, 0.5)
	Harness.equal(event.redacted, true)
	Harness.equal(event.source, "ACRemoteGuard")
	Harness.equal(event.evidence.remote, "teste.schema")
	Harness.equal(event.evidence.arg1, "number:nao-finito")
end)

H:test("GRD-04 enforce bloqueia apos invalido", function()
	local guard, safe, received = newHarness()
	guard:setEnforce("teste.schema", true)
	local before = #received
	Harness.equal(safe(player, 0 / 0, "abcd"), nil)
	Harness.equal(#received, before)
end)

H:test("GRD-05 enforce bloqueia arg2 invalido", function()
	local guard, safe = newHarness()
	guard:setEnforce("teste.schema", true)
	Harness.equal(safe(player, 1, "abcde"), nil)
end)

H:test("GRD-06 arity", function()
	local guard, safe = newHarness()
	guard:setEnforce("teste.schema", true)
	Harness.equal(safe(player, 1, "ab", "extra"), nil)
end)

H:test("GRD-07 contexto rejeita", function()
	local guard, safe = newHarness()
	guard:setEnforce("teste.schema", true)
	Harness.equal(safe(player, 9, "abcd"), nil)
end)

H:test("GRD-08 rate limit do registro", function()
	local guard, safe = newHarness()
	guard:setEnforce("teste.schema", true)
	for index = 1, 3 do
		Harness.equal(safe(player, 1, "ab"), "ok", "chamada " .. index)
	end
	Harness.equal(safe(player, 1, "ab"), nil)
end)

H:test("GRD-09 kill switch devolve pass-through", function()
	local guard, safe, received = newHarness()
	guard:setEnabled(false)
	local before = #received
	Harness.equal(safe(player, 0 / 0, "abcd"), "ok")
	Harness.equal(#received, before + 1)
	Harness.equal(#guard:drainEvents(), 0)
end)

H:test("GRD-10 drainEvents limpa", function()
	local guard, safe = newHarness()
	safe(player, 0 / 0, "abcd")
	Harness.equal(#guard:drainEvents(), 1)
	Harness.equal(#guard:drainEvents(), 0)
end)

H:test("GRD-11 dedup de 10 invalidas", function()
	local guard = newGuard()
	local registration = guard:register("teste.dedup", {
		args = { V.number(0, 10) },
		rate = { burst = 100, perSecond = 100 },
	})
	local safe = registration.wrap(function()
		return "ok"
	end)
	guard:drainEvents()
	for _ = 1, 10 do
		safe(player, 0 / 0)
	end
	Harness.equal(#guard:drainEvents(), 1)
end)

H:test("GRD-12 sink ACEventBus (metodo capitalizado)", function()
	local published = {}
	local fakeBus = {
		Publish = function(_self, event)
			table.insert(published, event)
		end,
	}
	local guard = newGuard({ eventBus = fakeBus })
	local registration = guard:register("teste.sink", { args = { V.number(0, 1) } })
	local safe = registration.wrap(function()
		return "ok"
	end)
	safe(player, 0 / 0)
	Harness.equal(#published, 1)
	Harness.equal(published[1].level, "N1")
	Harness.equal(published[1].trust, 0.5)
	Harness.equal(published[1].redacted, true)
	Harness.equal(published[1].source, "ACRemoteGuard")
end)

H:finish()
