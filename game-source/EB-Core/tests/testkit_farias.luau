-- Kit de testes do Miguel Farias (Equipe 1): harness minimo + helpers.
-- Arquivo de dono unico: o harness compartilhado da pasta pode mudar por
-- outros agentes em paralelo; os testes do lote de Farias usam este aqui.
local TestKit = {}
TestKit.__index = TestKit

function TestKit.new(name)
	return setmetatable({
		name = name,
		passed = 0,
		failed = 0,
		failures = {},
	}, TestKit)
end

function TestKit:test(name, fn)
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

function TestKit:finish()
	print(("RESUMO %s: %d pass, %d fail"):format(self.name, self.passed, self.failed))
	if self.failed > 0 then
		error(("suite %s com %d falha(s)"):format(self.name, self.failed), 0)
	end
end

function TestKit.equal(actual, expected, label)
	if actual ~= expected then
		error(("%s: esperado %s, recebido %s"):format(label or "assert", tostring(expected), tostring(actual)), 2)
	end
end

function TestKit.truthy(value, label)
	if not value then
		error((label or "assert") .. ": esperado valor verdadeiro", 2)
	end
end

function TestKit.falsy(value, label)
	if value then
		error((label or "assert") .. ": esperado valor falso, recebido " .. tostring(value), 2)
	end
end

function TestKit.contains(text, part, label)
	if type(text) ~= "string" or not string.find(text, part, 1, true) then
		error(("%s: esperado conter %q, recebido %q"):format(label or "assert", tostring(part), tostring(text)), 2)
	end
end

function TestKit.throws(fn, part, label)
	local ok, err = pcall(fn)
	if ok then
		error((label or "assert") .. ": esperado erro, mas retornou sucesso", 2)
	end
	if part then
		TestKit.contains(tostring(err), part, label)
	end
	return tostring(err)
end

-- Jogador falso: a guarda injetada reconhece tabelas com __player.
function TestKit.player(userId)
	return { __player = true, UserId = userId, Name = "Player" .. tostring(userId) }
end

function TestKit.playerGuard(value)
	return type(value) == "table" and value.__player == true
end

return TestKit
