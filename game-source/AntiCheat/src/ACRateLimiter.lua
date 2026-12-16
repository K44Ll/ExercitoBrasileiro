--!strict
--[[
	ACRateLimiter - token bucket por (jogador, remote) + orçamento global (L1).

	API:
	  local limiter = ACRateLimiter.new(config)
	  local ok, retryAfter = limiter.consume(player, remote, custo)
	  limiter.setChannel(remote, burst, perSecond)
	  limiter.cleanup(player)   -- chamar no PlayerRemoving
	  limiter.reset()
	  limiter.snapshot()       -- debug/teste: tokens por chave

	Sem yield, sem conexões e sem serviços externos: o relógio é injetável
	(`config.clock`, padrão os.clock) para testes determinísticos.
	`consume` só desconta dos dois baldes quando ambos permitem.
]]

type Rate = { burst: number, perSecond: number }

type Bucket = {
	tokens: number,
	last: number,
	capacity: number,
	rate: number,
}

export type Limiter = {
	consume: (player: Player, remote: string, cost: number?) -> (boolean, number),
	setChannel: (remote: string, burst: number, perSecond: number) -> (),
	cleanup: (player: Player) -> (),
	reset: () -> (),
	snapshot: () -> { [string]: number },
}

type Config = {
	default: Rate?,
	global: Rate?,
	channels: { [string]: Rate }?,
	clock: (() -> number)?,
}

local RateLimiter = {}

local DEFAULT_RATE: Rate = { burst = 20, perSecond = 10 }
local DEFAULT_GLOBAL: Rate = { burst = 60, perSecond = 30 }
local GLOBAL_KEY = "*"

local function validateRate(rate: Rate, label: string)
	assert(
		type(rate) == "table"
			and type(rate.burst) == "number"
			and math.isfinite(rate.burst)
			and rate.burst > 0
			and type(rate.perSecond) == "number"
			and math.isfinite(rate.perSecond)
			and rate.perSecond > 0,
		"ACRateLimiter: rate invalido em " .. label
	)
end

local function newBucket(rate: Rate, now: number): Bucket
	return {
		tokens = rate.burst,
		last = now,
		capacity = rate.burst,
		rate = rate.perSecond,
	}
end

local function refill(bucket: Bucket, now: number)
	local elapsed = now - bucket.last
	if elapsed > 0 then
		bucket.tokens = math.min(bucket.capacity, bucket.tokens + elapsed * bucket.rate)
		bucket.last = now
	end
end

-- Cria um limitador independente (cada guard pode ter o seu).
function RateLimiter.new(config: Config?): Limiter
	local settings = config or {}
	local defaultRate: Rate = settings.default or DEFAULT_RATE
	local globalRate: Rate = settings.global or DEFAULT_GLOBAL
	validateRate(defaultRate, "default")
	validateRate(globalRate, "global")

	local clock = settings.clock or os.clock
	local channels: { [string]: Rate } = {}
	local buckets: { [string]: Bucket } = {}

	if settings.channels then
		for remote, rate in pairs(settings.channels) do
			validateRate(rate, remote)
			channels[remote] = rate
		end
	end

	local function consume(player: Player, remote: string, cost: number?): (boolean, number)
		if typeof(player) ~= "Instance" or not (player :: Instance):IsA("Player") then
			return false, 0
		end
		if type(remote) ~= "string" or #remote == 0 or #remote > 120 then
			return false, 0
		end
		local amount = cost or 1
		if type(amount) ~= "number" or not math.isfinite(amount) or amount <= 0 then
			return false, 0
		end

		local now = clock()
		local rate = channels[remote] or defaultRate
		local key = tostring(player.UserId) .. ":" .. remote
		local globalKey = tostring(player.UserId) .. ":" .. GLOBAL_KEY

		local bucket = buckets[key]
		if not bucket then
			bucket = newBucket(rate, now)
			buckets[key] = bucket
		end
		local globalBucket = buckets[globalKey]
		if not globalBucket then
			globalBucket = newBucket(globalRate, now)
			buckets[globalKey] = globalBucket
		end

		-- Pré-checagem: não desconta de um balde se o outro vai negar.
		refill(bucket, now)
		refill(globalBucket, now)

		local missingLocal = amount - bucket.tokens
		local missingGlobal = amount - globalBucket.tokens
		if missingLocal > 0 or missingGlobal > 0 then
			local waitLocal = if missingLocal > 0 then missingLocal / bucket.rate else 0
			local waitGlobal = if missingGlobal > 0 then missingGlobal / globalBucket.rate else 0
			return false, math.max(waitLocal, waitGlobal)
		end

		bucket.tokens -= amount
		globalBucket.tokens -= amount
		return true, 0
	end

	local function setChannel(remote: string, burst: number, perSecond: number)
		assert(type(remote) == "string" and #remote > 0 and #remote <= 120, "ACRateLimiter: remote invalido")
		local rate: Rate = { burst = burst, perSecond = perSecond }
		validateRate(rate, remote)
		channels[remote] = rate
	end

	-- Remove os baldes do jogador. O guard chama no PlayerRemoving.
	local function cleanup(player: Player)
		if typeof(player) ~= "Instance" or not (player :: Instance):IsA("Player") then
			return
		end
		local prefix = tostring(player.UserId) .. ":"
		for key in buckets do
			if string.sub(key, 1, #prefix) == prefix then
				buckets[key] = nil
			end
		end
	end

	local function reset()
		table.clear(buckets)
	end

	local function snapshot(): { [string]: number }
		local copy: { [string]: number } = {}
		for key, bucket in buckets do
			copy[key] = bucket.tokens
		end
		return copy
	end

	return {
		consume = consume,
		setChannel = setChannel,
		cleanup = cleanup,
		reset = reset,
		snapshot = snapshot,
	}
end

return RateLimiter
