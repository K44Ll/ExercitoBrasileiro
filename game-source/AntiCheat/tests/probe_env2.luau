-- Probe 2: loadstring existe? _G.typeof compartilhado com modulos requeridos?
print("loadstring:", loadstring ~= nil)

local realTypeof = typeof
_G.typeof = function(value)
	if type(value) == "table" and value.__mockInstance then
		return "Instance"
	end
	return realTypeof(value)
end

local ACRateLimiter = require("../src/ACRateLimiter")
local limiter = ACRateLimiter.new({ clock = function()
	return 0
end })

local fakePlayer = {
	__mockInstance = true,
	UserId = 1,
	IsA = function(_self, className)
		return className == "Player"
	end,
}

local ok, retry = limiter.consume(fakePlayer, "teste", 1)
print("consume mock:", ok, retry)

_G.typeof = realTypeof
