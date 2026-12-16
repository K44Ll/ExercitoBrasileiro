-- Probe 3: loadstring + setfenv com typeof mockado.
local fs = require("@lune/fs")
local source = fs.readFile("src/ACRateLimiter.lua")

local realTypeof = typeof
local env = setmetatable({
	typeof = function(value)
		if type(value) == "table" and value.__mockInstance then
			return "Instance"
		end
		return realTypeof(value)
	end,
}, { __index = _G })

local chunk = loadstring(source, "ACRateLimiter")
setfenv(chunk, env)
local ACRateLimiter = chunk()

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
