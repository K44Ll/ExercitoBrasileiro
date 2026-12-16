-- Testes de ACRateLimiter (roteiro de docs/Testes-manuais.md, secao 2.2).
-- O modulo depende apenas de typeof(player) == "Instance"; o sandbox supre isso.
local Harness = require("./harness")
local Sandbox = require("./sandbox")

local ACRateLimiter = Sandbox.load("src/ACRateLimiter.lua", {
	typeof = Sandbox.typeofWithMocks,
})

local H = Harness.new("ACRate")

local function newClock(start)
	local value = start or 0
	return function()
		return value
	end, function(delta)
		value += delta
	end
end

local function newLimiter(clock, options)
	local config = {
		clock = clock,
		default = { burst = 3, perSecond = 1 },
		global = { burst = 5, perSecond = 2 },
	}
	for key, value in options or {} do
		config[key] = value
	end
	return ACRateLimiter.new(config)
end

H:test("RL-01 burst cheio", function()
	local clock = newClock(0)
	local limiter = newLimiter(clock)
	local player = Sandbox.fakePlayer(1)
	for index = 1, 3 do
		local ok, retry = limiter.consume(player, "teste")
		Harness.equal(ok, true, "chamada " .. index)
		Harness.equal(retry, 0, "retry " .. index)
	end
end)

H:test("RL-02 esgotou e retryAfter", function()
	local clock = newClock(0)
	local limiter = newLimiter(clock)
	local player = Sandbox.fakePlayer(1)
	for _ = 1, 3 do
		limiter.consume(player, "teste")
	end
	local ok, retry = limiter.consume(player, "teste")
	Harness.equal(ok, false)
	Harness.near(retry, 1.0, 0.001)
end)

H:test("RL-03 recarga apos 1 segundo", function()
	local clock, advance = newClock(0)
	local limiter = newLimiter(clock)
	local player = Sandbox.fakePlayer(1)
	for _ = 1, 3 do
		limiter.consume(player, "teste")
	end
	advance(1)
	local ok, retry = limiter.consume(player, "teste")
	Harness.equal(ok, true)
	Harness.equal(retry, 0)
end)

H:test("RL-04 orcamento global", function()
	local clock = newClock(0)
	local limiter = newLimiter(clock)
	local player = Sandbox.fakePlayer(1)
	for index = 1, 5 do
		Harness.equal(limiter.consume(player, "canal" .. index), true, "canal " .. index)
	end
	local ok, retry = limiter.consume(player, "canal6")
	Harness.equal(ok, false)
	Harness.near(retry, 0.5, 0.001)
end)

H:test("RL-05 negacao atomica nao desconta", function()
	local clock = newClock(0)
	local limiter = newLimiter(clock)
	local player = Sandbox.fakePlayer(1)
	for index = 1, 5 do
		limiter.consume(player, "canal" .. index)
	end
	local before = limiter.snapshot()
	limiter.consume(player, "canal5")
	local after = limiter.snapshot()
	Harness.equal(after["1:*"], before["1:*"], "global intacto")
	Harness.equal(after["1:canal5"], before["1:canal5"], "canal intacto")
end)

H:test("RL-06 custo", function()
	local clock, advance = newClock(0)
	local limiter = newLimiter(clock, {
		default = { burst = 2, perSecond = 1 },
		global = { burst = 10, perSecond = 10 },
	})
	local player = Sandbox.fakePlayer(1)
	Harness.equal(limiter.consume(player, "custo", 2), true, "custo 2 com burst 2")
	local ok, retry = limiter.consume(player, "custo", 2)
	Harness.equal(ok, false)
	Harness.near(retry, 2.0, 0.001)
	advance(1)
	Harness.equal(limiter.consume(player, "custo", 2), false, "1 token nao basta")
	advance(1)
	Harness.equal(limiter.consume(player, "custo", 2), true, "2 tokens bastam")
end)

H:test("RL-07 custo invalido", function()
	local limiter = newLimiter((newClock(0)))
	local player = Sandbox.fakePlayer(1)
	for _, cost in { 0 / 0, "1", -1, 0 } do
		local ok, retry = limiter.consume(player, "teste", cost)
		Harness.equal(ok, false, "custo " .. tostring(cost))
		Harness.equal(retry, 0)
	end
end)

H:test("RL-08 remote invalido", function()
	local limiter = newLimiter((newClock(0)))
	local player = Sandbox.fakePlayer(1)
	for _, remote in { "", nil, string.rep("x", 121) } do
		local ok, retry = limiter.consume(player, remote, 1)
		Harness.equal(ok, false, "remote " .. tostring(remote))
		Harness.equal(retry, 0)
	end
end)

H:test("RL-09 jogador invalido", function()
	local limiter = newLimiter((newClock(0)))
	local notPlayer = {
		__mockInstance = true,
		IsA = function()
			return false
		end,
	}
	for _, player in { {}, notPlayer, nil } do
		local ok, retry = limiter.consume(player, "teste", 1)
		Harness.equal(ok, false)
		Harness.equal(retry, 0)
	end
end)

H:test("RL-10 jogadores isolados", function()
	local limiter = newLimiter((newClock(0)))
	local first = Sandbox.fakePlayer(1)
	local second = Sandbox.fakePlayer(2)
	for _ = 1, 3 do
		limiter.consume(first, "teste")
	end
	Harness.equal(limiter.consume(first, "teste"), false)
	Harness.equal(limiter.consume(second, "teste"), true)
end)

H:test("RL-11 cleanup", function()
	local limiter = newLimiter((newClock(0)))
	local player = Sandbox.fakePlayer(1)
	limiter.consume(player, "teste")
	limiter.cleanup(player)
	local snapshot = limiter.snapshot()
	for key in pairs(snapshot) do
		Harness.falsy(string.sub(key, 1, 2) == "1:", "chave restante: " .. key)
	end
end)

H:test("RL-12 reset", function()
	local limiter = newLimiter((newClock(0)))
	limiter.consume(Sandbox.fakePlayer(1), "teste")
	limiter.reset()
	Harness.equal(next(limiter.snapshot()), nil)
end)

H:test("RL-13 setChannel", function()
	local clock = newClock(0)
	local limiter = newLimiter(clock)
	limiter.setChannel("especial", 1, 1)
	local player = Sandbox.fakePlayer(1)
	Harness.equal(limiter.consume(player, "especial"), true)
	Harness.equal(limiter.consume(player, "especial"), false)
	Harness.throws(function()
		limiter.setChannel("", 1, 1)
	end, "remote invalido")
end)

H:finish()
