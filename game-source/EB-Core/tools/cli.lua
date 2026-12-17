-- Runner de staging das ferramentas de migracao (nao roda no jogo).
--
-- Uso:
--   lune run tools/cli.lua census --fixture tools/tests/fixtures/census_sample.json
--   lune run tools/cli.lua census --fixture ... --json --out report.json
--   lune run tools/cli.lua dryrun --fixture tools/tests/fixtures/dryrun_sample.json --user 1001
--   lune run tools/cli.lua dryrun --fixture ... --user 1001 --out diff.md
--
-- No Roblox (dados reais) as entradas sao Census.runInRoblox() e
-- DryRun.runForUser(userId) - ver docs/Migracao-W0-W1.md.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")

local Census = require("./census")
local DryRun = require("./dryrun")
local MemoryStore = require("./memory_store")

local function parseArgs(argv)
	local flags = {}
	local positionals = {}
	local index = 1
	while index <= #argv do
		local value = argv[index]
		if value == "--" then
			index += 1
		elseif string.sub(value, 1, 2) == "--" then
			local name = string.sub(value, 3)
			local nextValue = argv[index + 1]
			if nextValue ~= nil and string.sub(nextValue, 1, 2) ~= "--" then
				flags[name] = nextValue
				index += 2
			else
				flags[name] = true
				index += 1
			end
		else
			table.insert(positionals, value)
			index += 1
		end
	end
	return flags, positionals
end

local function readFixture(path)
	if path == nil or path == true then
		error("--fixture <arquivo.json> e obrigatorio", 0)
	end
	return serde.decode("json", fs.readFile(path))
end

local function emit(text, out)
	if out ~= nil and out ~= true then
		fs.writeFile(out, text)
		print("relatorio salvo em " .. out)
	else
		print(text)
	end
end

local function splitList(text)
	local list = {}
	for part in string.gmatch(text, "[^,]+") do
		table.insert(list, part)
	end
	return list
end

local function runCensus(flags)
	local fixture = readFixture(flags.fixture)
	local stores = MemoryStore.stores(fixture.stores or fixture)
	local report = Census.run({
		Stores = stores,
		stores = if type(flags.stores) == "string" then splitList(flags.stores) else nil,
		pageSize = tonumber(flags["page-size"]),
		maxKeys = tonumber(flags.limit),
	})
	local text = if flags.json then Census.toJSON(report) else Census.toMarkdown(report)
	emit(text, flags.out)
end

local function runDryRun(flags)
	local fixture = readFixture(flags.fixture)
	local userId = tonumber(flags.user or flags.uid)
	if userId == nil then
		error("--user <UserId> e obrigatorio", 0)
	end
	local stores = MemoryStore.stores(fixture.stores or fixture)
	local result = DryRun.run({ Stores = stores, UserId = userId })
	emit(DryRun.toMarkdown(result), flags.out)
	if result.status ~= "SIMULATED" then
		process.exit(1)
	end
end

local flags, positionals = parseArgs(process.args)
local command = positionals[1]
if command == "census" then
	runCensus(flags)
elseif command == "dryrun" then
	runDryRun(flags)
else
	print("uso: lune run tools/cli.lua <census|dryrun> --fixture <arquivo.json> [opcoes]")
	print("  census: [--stores a,b] [--page-size N] [--limit N] [--json] [--out arquivo]")
	print("  dryrun: --user <UserId> [--out arquivo]")
	process.exit(1)
end
