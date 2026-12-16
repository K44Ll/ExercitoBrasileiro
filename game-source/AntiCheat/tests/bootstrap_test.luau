-- Valida o bootstrap sem executa-lo: compila em sandbox, confere que todo
-- loadModule("X") tem src/X.lua e que o modo sombra continua obrigatorio.
local Harness = require("./harness")
local Sandbox = require("./sandbox")

local H = Harness.new("Boot")
local source = Sandbox.readSource("src/ACBootstrap.server.lua")

H:test("BOOT-01 compila", function()
	local chunk, err = loadstring(source, "ACBootstrap")
	Harness.truthy(chunk ~= nil, "erro de sintaxe: " .. tostring(err))
end)

H:test("BOOT-02 modulos referenciados existem", function()
	local missing = {}
	local count = 0
	for name in string.gmatch(source, 'loadModule%("([%w_]+)"%)') do
		count += 1
		local ok = pcall(Sandbox.readSource, "src/" .. name .. ".lua")
		if not ok then
			table.insert(missing, name)
		end
	end
	Harness.truthy(count >= 9, "esperado >= 9 modulos, encontrado " .. count)
	Harness.equal(#missing, 0, "faltando: " .. table.concat(missing, ", "))
end)

H:test("BOOT-03 sem chamadas de punicao", function()
	for _, forbidden in { ":Kick(", "BanAsync", ":Ban(" } do
		Harness.falsy(string.find(source, forbidden, 1, true), "encontrado: " .. forbidden)
	end
end)

H:test("BOOT-04 flags de modo sombra", function()
	Harness.truthy(string.find(source, "ENFORCE = false", 1, true) ~= nil, "ENFORCE = false")
	Harness.truthy(string.find(source, 'mode = "shadow"', 1, true) ~= nil, "movement em shadow")
end)

H:finish()
