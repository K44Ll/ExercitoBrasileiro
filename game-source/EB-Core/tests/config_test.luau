-- Testes de Config: catalogo de eventos cobre o que os servicos emitem.
local fs = require("@lune/fs")
local Harness = require("./harness")
local Config = require("../src/Config")

local H = Harness.new("Config")

H:test("CFG-01 catalogo cobre todos os Data.* emitidos pelo DataService", function()
	local source = fs.readFile("src/DataService.lua")
	local missing = {}
	local seen = 0
	for name in string.gmatch(source, 'emit%(self, "(Data%.[%w_]+)"') do
		seen += 1
		if Config.Events[name] == nil then
			table.insert(missing, name)
		end
	end
	Harness.truthy(seen > 0, "nenhum evento encontrado no DataService")
	Harness.equal(#missing, 0, "sem catalogo: " .. table.concat(missing, ", "))
end)

H:test("CFG-02 cada evento tem description e owner", function()
	for name, spec in pairs(Config.Events) do
		Harness.equal(type(name), "string", "nome")
		Harness.truthy(string.find(name, "^[%w]+%.[%w_]+$"), "formato Dominio.Acao: " .. name)
		Harness.equal(type(spec.description), "string", name .. ".description")
		Harness.equal(type(spec.owner), "string", name .. ".owner")
	end
end)

H:test("CFG-03 Config e congelada", function()
	Harness.throws(function()
		Config.Events = {}
	end)
	Harness.throws(function()
		Config.Events["Data.Loaded"] = nil
	end)
end)

H:finish()
