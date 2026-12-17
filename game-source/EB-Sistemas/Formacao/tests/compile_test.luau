-- Compila todos os modulos do staging sem executa-los (erro de sintaxe).
local fs = require("@lune/fs")
local Harness = require("./harness")

local H = Harness.new("Compile")

local function collect(directory, out)
	local ok, entries = pcall(fs.readDir, directory)
	if not ok then
		return
	end
	for _, name in entries do
		local path = directory .. "/" .. name
		if string.sub(name, -4) == ".lua" then
			table.insert(out, path)
		else
			collect(path, out)
		end
	end
end

local files = {}
collect("src", files)
table.sort(files)

for _, path in ipairs(files) do
	H:test("COMPILE " .. path, function()
		local source = fs.readFile(path)
		local chunk, err = loadstring(source, path)
		Harness.truthy(chunk, tostring(err))
	end)
end

H:finish()
