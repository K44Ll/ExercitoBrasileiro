-- Sandbox: carrega modulos .lua dependentes do ambiente Roblox em Lune
-- com o minimo de compatibilidade (math.isfinite) e mocks explicitos.
local fs = require("@lune/fs")

local Sandbox = {}

-- _G no Lune nao contem as funcoes padrao; o ambiente global real vem de getfenv(0).
local GLOBALS = getfenv(0)

local CANDIDATES = { "", "game-source/AntiCheat/" }

function Sandbox.readSource(relative)
	for _, prefix in CANDIDATES do
		local ok, content = pcall(fs.readFile, prefix .. relative)
		if ok then
			return content
		end
	end
	error("sandbox: fonte nao encontrada: " .. relative)
end

-- math do Lune pode nao ter isfinite (adicao recente do Luau).
function Sandbox.mathCompat()
	local shim = setmetatable({}, { __index = math })
	if math.isfinite == nil then
		shim.isfinite = function(value)
			return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
		end
	end
	return shim
end

-- Carrega o modulo com ambiente proprio (setfenv), sem tocar no original.
function Sandbox.load(relative, overrides)
	local source = Sandbox.readSource(relative)
	local env = setmetatable(overrides or {}, { __index = GLOBALS })
	if env.math == nil then
		env.math = Sandbox.mathCompat()
	end
	local chunk = assert(loadstring(source, relative))
	setfenv(chunk, env)
	return chunk()
end

-- Jogador falso: suficiente para typeof(player) == "Instance" e :IsA("Player").
function Sandbox.fakePlayer(userId)
	return {
		__mockInstance = true,
		UserId = userId,
		IsA = function(_self, className)
			return className == "Player"
		end,
	}
end

-- typeof que reconhece os mocks do sandbox.
function Sandbox.typeofWithMocks(value)
	if type(value) == "table" and value.__mockInstance then
		return "Instance"
	end
	return typeof(value)
end

return Sandbox
