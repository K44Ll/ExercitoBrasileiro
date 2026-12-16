-- Probe: carregar um modulo .lua num ambiente sandbox no Lune.
local fs = require("@lune/fs")

local source = fs.readFile("src/ACRateLimiter.lua")

print("_G existe:", _G ~= nil)
print("setfenv existe:", setfenv ~= nil)
print("load existe:", load ~= nil)

local env = setmetatable({
	typeof = function(value)
		if type(value) == "table" and value.__mockInstance then
			return "Instance"
		end
		return typeof(value)
	end,
}, { __index = _G })

local chunk = load(source, "ACRateLimiter", "t", env)
print("load com env:", chunk ~= nil)
if chunk then
	local module = chunk()
	print("modulo carregado:", type(module), type(module.new))
end
