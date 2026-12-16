-- Harness minimo de testes: sem dependencias, saida PASS/FAIL e resumo.
local Harness = {}
Harness.__index = Harness

function Harness.new(name)
	return setmetatable({
		name = name,
		passed = 0,
		failed = 0,
		failures = {},
	}, Harness)
end

function Harness:test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		self.passed += 1
		print(("PASS  %-6s %s"):format(self.name, name))
	else
		self.failed += 1
		table.insert(self.failures, { name = name, err = tostring(err) })
		local detail = tostring(err):gsub("\n", "\n        ")
		print(("FAIL  %-6s %s\n        %s"):format(self.name, name, detail))
	end
end

function Harness:finish()
	print(("RESUMO %s: %d pass, %d fail"):format(self.name, self.passed, self.failed))
	if self.failed > 0 then
		error(("suite %s com %d falha(s)"):format(self.name, self.failed), 0)
	end
end

-- Helpers de assercao (funcoes, nao metodos).

function Harness.equal(actual, expected, label)
	if actual ~= expected then
		error(("%s: esperado %s, recebido %s"):format(
			label or "assert",
			tostring(expected),
			tostring(actual)
		), 2)
	end
end

function Harness.near(actual, expected, tolerance, label)
	if type(actual) ~= "number" or math.abs(actual - expected) > tolerance then
		error(("%s: esperado %s +/- %s, recebido %s"):format(
			label or "assert",
			tostring(expected),
			tostring(tolerance),
			tostring(actual)
		), 2)
	end
end

function Harness.truthy(value, label)
	if not value then
		error((label or "assert") .. ": esperado valor verdadeiro", 2)
	end
end

function Harness.falsy(value, label)
	if value then
		error((label or "assert") .. ": esperado valor falso, recebido " .. tostring(value), 2)
	end
end

function Harness.contains(text, part, label)
	if type(text) ~= "string" or not string.find(text, part, 1, true) then
		error(("%s: esperado conter %q, recebido %q"):format(
			label or "assert",
			tostring(part),
			tostring(text)
		), 2)
	end
end

function Harness.throws(fn, part, label)
	local ok, err = pcall(fn)
	if ok then
		error((label or "assert") .. ": esperado erro, mas retornou sucesso", 2)
	end
	if part then
		Harness.contains(tostring(err), part, label)
	end
	return tostring(err)
end

function Harness.countKeys(value)
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	return count
end

function Harness.findString(value, wanted)
	if value == wanted then
		return true
	end
	if type(value) ~= "table" then
		return false
	end
	for _, child in pairs(value) do
		if Harness.findString(child, wanted) then
			return true
		end
	end
	return false
end

return Harness
