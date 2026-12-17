-- Helpers dos testes das ferramentas de migracao (Lune puro).
local Helpers = {}

function Helpers.deepEqual(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		if not Helpers.deepEqual(value, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Coletor de warnings no formato collector(namespace, message).
function Helpers.collector()
	local messages = {}
	local collect = function(namespace, message)
		table.insert(messages, namespace .. ": " .. message)
	end
	return collect, messages
end

function Helpers.countKeys(source)
	local count = 0
	if type(source) == "table" then
		for _ in pairs(source) do
			count += 1
		end
	end
	return count
end

function Helpers.player(userId)
	return { UserId = userId }
end

-- Store que aceita qualquer chave (inclusive numerica) e delega a um mapa Lua.
function Helpers.rawStore(data)
	return {
		GetAsync = function(_self, key)
			return data[key]
		end,
	}
end

-- Store que RECUSA chave numerica (comportamento possivel do motor Roblox).
function Helpers.stringOnlyStore(data)
	return {
		GetAsync = function(_self, key)
			if type(key) ~= "string" then
				error("key must be a string")
			end
			return data[key]
		end,
	}
end

return Helpers
