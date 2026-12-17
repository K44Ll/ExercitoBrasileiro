-- Testes do EconomyService em Lune puro (sem servicos do Roblox).
-- Cobre: recibo/espelho (ECO-01), invariante (ECO-02), idempotencia (ECO-03),
-- saldo insuficiente (ECO-04), teto Int32 (ECO-05), escrita ilegal (ECO-06),
-- 2xMoney (ECO-08), transferencia, compra, grant, historico e OnChanged.
-- Correcoes do review (10 - Review do EB Core): PR-02, PR-03, PR-08.
local Harness = require("./harness")
local Fakes = require("./fakes")
local EconomyService = require("../src/EconomyService")

local H = Harness.new("Economy")

local function makeEconomy(options)
	options = options or {}
	local clock = options.clock or Fakes.clock(1000)
	local events = Fakes.eventSink()
	local data = options.data or Fakes.data()
	local mirror = options.mirror or Fakes.mirror(0)
	local identity = Fakes.identity()
	local permission = Fakes.permission()
	local journal = if options.journal == false then nil else (options.journal or Fakes.journal())
	local counter = 0

	local service = EconomyService.new({
		Data = data,
		Identity = identity,
		Permission = permission,
		Events = events,
		Clock = clock.now,
		IsPlayer = Fakes.isPlayer,
		Mirror = mirror,
		Journal = journal,
		GenerateId = function()
			counter += 1
			return "op" .. counter
		end,
		Config = { transferCooldownSeconds = options.cooldown or 0 },
	})

	local player = options.player or Fakes.player(1)
	if options.load ~= false then
		data:AwaitProfile(player)
		service:AwaitWallet(player)
	end

	return {
		service = service,
		data = data,
		events = events,
		mirror = mirror,
		identity = identity,
		permission = permission,
		journal = journal,
		clock = clock,
		player = player,
	}
end

H:test("AwaitWallet carrega saldo persistido e espelha", function()
	local player = Fakes.player(1)
	local data = Fakes.data()
	data:AwaitProfile(player)
	data:Set(player, "wallet", { amount = 50, version = 3 })
	local mirror = Fakes.mirror(0)
	local env = makeEconomy({ data = data, player = player, mirror = mirror })
	Harness.equal(env.service:GetBalance(env.player), 50)
	Harness.equal(mirror._value, 50)
end)

H:test("ECO-01 Credit gera recibo, atualiza espelho e persiste", function()
	local env = makeEconomy()
	local ok, code, receipt = env.service:Credit(env.player, 100, "Reward")
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(receipt.amount, 100)
	Harness.equal(receipt.balanceBefore, 0)
	Harness.equal(receipt.balanceAfter, 100)
	Harness.equal(receipt.source, "Reward")
	Harness.equal(env.service:GetBalance(env.player), 100)
	Harness.equal(env.mirror._value, 100)
	Harness.equal(env.data:Get(env.player, "wallet").amount, 100)
	Harness.equal(#env.events:Of("Economy.Changed"), 1)
end)

H:test("amounts invalidos e fonte desconhecida nao mudam nada", function()
	local env = makeEconomy()
	for _, bad in ipairs({ 0, -5, 1.5 }) do
		local ok, code = env.service:Credit(env.player, bad, "Reward")
		Harness.falsy(ok)
		Harness.equal(code, "INVALID_ARG")
	end
	local okNan = env.service:Credit(env.player, 0 / 0, "Reward")
	Harness.falsy(okNan)
	local okInf = env.service:Credit(env.player, math.huge, "Reward")
	Harness.falsy(okInf)
	local okSource, codeSource = env.service:Credit(env.player, 10, "Banco")
	Harness.falsy(okSource)
	Harness.equal(codeSource, "UNKNOWN_SOURCE")
	Harness.equal(env.service:GetBalance(env.player), 0)
end)

H:test("ECO-04 Debit acima do saldo retorna INSUFFICIENT_FUNDS", function()
	local env = makeEconomy()
	env.service:Credit(env.player, 10, "Reward")
	local ok, code, detail = env.service:Debit(env.player, 50, "Shop")
	Harness.falsy(ok)
	Harness.equal(code, "INSUFFICIENT_FUNDS")
	Harness.equal(detail.balance, 10)
	Harness.equal(detail.requested, 50)
	Harness.equal(env.service:GetBalance(env.player), 10)
end)

H:test("ECO-03 mesmo opId nao dobra o saldo", function()
	local env = makeEconomy()
	local ok1, _, first = env.service:Credit(env.player, 100, "Code", { opId = "op-1" })
	Harness.truthy(ok1)
	local ok2, code2, second = env.service:Credit(env.player, 100, "Code", { opId = "op-1" })
	Harness.falsy(ok2)
	Harness.equal(code2, "DUPLICATE_OP")
	Harness.equal(second, first)
	Harness.equal(env.service:GetBalance(env.player), 100)
end)

H:test("ECO-05 teto Int32: excedente rejeitado sem wrap", function()
	local env = makeEconomy()
	Harness.truthy(env.service:Credit(env.player, 2147483647, "Admin"))
	Harness.equal(env.service:GetBalance(env.player), 2147483647)
	local ok, code = env.service:Credit(env.player, 1, "Admin")
	Harness.falsy(ok)
	Harness.equal(code, "CAP_EXCEEDED")
	Harness.equal(env.service:GetBalance(env.player), 2147483647)
end)

H:test("PR-08 MULTIPLIABLE vazia: 2xMoney nao dobra nenhuma fonte por padrao", function()
	local env = makeEconomy()
	env.identity:SetPerk("doubleMoney", true)

	for _, source in ipairs({ "Reward", "Code", "Heist", "Pix", "Admin" }) do
		local receipt = select(3, env.service:Credit(env.player, 100, source))
		Harness.equal(receipt.amount, 100, "fonte " .. source .. " nao dobra")
	end
	-- a opcao existe para o futuro, mas nao forca dobra fora da lista
	Harness.equal(select(3, env.service:Credit(env.player, 100, "Reward", { multipliable = true })).amount, 100)
	Harness.equal(select(3, env.service:Credit(env.player, 100, "Reward", { multipliable = false })).amount, 100)
end)

H:test("ECO-02 invariante: soma do ledger == saldo", function()
	local env = makeEconomy()
	local expected = 0
	local seed = 7
	local function next()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed
	end
	for _ = 1, 100 do
		local amount = (next() % 50) + 1
		local delta = nil
		if next() % 2 == 0 then
			local ok, _, receipt = env.service:Credit(env.player, amount, "Reward")
			if ok then
				delta = receipt.amount
			end
		else
			local ok, _, receipt = env.service:Debit(env.player, amount, "Shop")
			if ok then
				delta = receipt.amount
			end
		end
		if delta ~= nil then
			expected += delta
		end
	end
	Harness.equal(env.service:GetBalance(env.player), expected)
	Harness.truthy(expected > 0)
end)

H:test("Transfer: sucesso, RATE_LIMITED, INVALID_TARGET e INSUFFICIENT_FUNDS", function()
	local clock = Fakes.clock(1000)
	local data = Fakes.data()
	local env = makeEconomy({ clock = clock, data = data, cooldown = 30 })
	local other = Fakes.player(2)
	data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	local ok, code, receipt = env.service:Transfer(env.player, other, 40, "Pix")
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(receipt.amount, -40)
	Harness.equal(env.service:GetBalance(env.player), 60)
	Harness.equal(env.service:GetBalance(other), 40)

	local ok2, code2 = env.service:Transfer(env.player, other, 10, "Pix")
	Harness.falsy(ok2)
	Harness.equal(code2, "RATE_LIMITED")

	clock.advance(31)
	Harness.truthy(env.service:Transfer(env.player, other, 10, "Pix"))

	local ok3, code3 = env.service:Transfer(env.player, env.player, 10, "Pix")
	Harness.falsy(ok3)
	Harness.equal(code3, "INVALID_TARGET")

	clock.advance(31)
	local ok4, code4 = env.service:Transfer(env.player, other, 9999, "Pix")
	Harness.falsy(ok4)
	Harness.equal(code4, "INSUFFICIENT_FUNDS")
end)

H:test("Purchase: sucesso, DUPLICATE_OP, INSUFFICIENT_FUNDS e INVALID_ARG", function()
	local env = makeEconomy()
	env.service:Credit(env.player, 100, "Admin")

	local ok, _, receipt = env.service:Purchase(env.player, "camisa", 30, "Shop", { opId = "buy-1" })
	Harness.truthy(ok)
	Harness.equal(receipt.amount, -30)

	local ok2, code2 = env.service:Purchase(env.player, "camisa", 30, "Shop", { opId = "buy-1" })
	Harness.falsy(ok2)
	Harness.equal(code2, "DUPLICATE_OP")

	local ok3, code3 = env.service:Purchase(env.player, "carro", 500, "Shop")
	Harness.falsy(ok3)
	Harness.equal(code3, "INSUFFICIENT_FUNDS")

	local ok4, code4 = env.service:Purchase(env.player, "", 10, "Shop")
	Harness.falsy(ok4)
	Harness.equal(code4, "INVALID_ARG")
end)

H:test("Grant: DENIED sem permissao e ator no recibo com permissao", function()
	local env = makeEconomy()
	local ok, code = env.service:Grant(env.player, 50, "Admin", env.player)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.equal(#env.events:Of("Economy.Rejected"), 1)

	env.permission:Allow("economy.grant")
	local ok2, _, receipt = env.service:Grant(env.player, 50, "Admin", env.player)
	Harness.truthy(ok2)
	Harness.equal(receipt.actor, env.player.UserId)
	Harness.equal(env.service:GetBalance(env.player), 50)
end)

H:test("ECO-06 escrita externa no espelho e revertida e publicada", function()
	local env = makeEconomy()
	env.service:Credit(env.player, 10, "Admin")

	env.mirror._value = 999
	local ok, code = env.service:VerifyMirror(env.player)
	Harness.falsy(ok)
	Harness.equal(code, "ILLEGAL_WRITE")
	Harness.equal(env.mirror._value, 10)
	local event = env.events:Last("Economy.IllegalWrite")
	Harness.equal(event.expected, 10)
	Harness.equal(event.found, 999)

	-- A proxima operacao corrige o espelho antes de aplicar.
	env.mirror._value = 500
	Harness.truthy(env.service:Credit(env.player, 5, "Admin"))
	Harness.equal(env.mirror._value, 15)
	Harness.equal(#env.events:Of("Economy.IllegalWrite"), 2)
end)

H:test("GetHistory (mais recente primeiro) e OnChanged", function()
	local env = makeEconomy()
	local changes = {}
	local connection = env.service:OnChanged(env.player, function(balance, receipt)
		table.insert(changes, { balance = balance, receipt = receipt })
	end)
	Harness.truthy(connection)

	env.service:Credit(env.player, 10, "Reward")
	env.service:Credit(env.player, 5, "Reward")
	env.service:Debit(env.player, 3, "Shop")
	Harness.equal(#changes, 3)
	Harness.equal(changes[3].balance, 12)

	local history = env.service:GetHistory(env.player, 2)
	Harness.equal(#history, 2)
	Harness.equal(history[1].amount, -3)
	Harness.equal(history[2].amount, 5)

	connection:Disconnect()
	env.service:Credit(env.player, 1, "Reward")
	Harness.equal(#changes, 3)
end)

H:test("PR-02 falha de persistencia REJEITA e reverte a mutacao", function()
	local env = makeEconomy()
	Harness.equal(env.service:GetBalance(env.player), 0)
	env.data.failNextSet = 1
	local ok, code = env.service:Credit(env.player, 10, "Reward")
	Harness.falsy(ok, "nao devolve sucesso")
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(env.service:GetBalance(env.player), 0, "saldo revertido")
	Harness.equal(env.mirror._value, 0)
	Harness.equal(env.service:GetHistory(env.player, 10)[1], nil, "recibo descartado")
	Harness.equal(#env.events:Of("Economy.Rejected"), 1)
	-- retry depois da falha aplica exatamente uma vez
	Harness.truthy(env.service:Credit(env.player, 10, "Reward"))
	Harness.equal(env.service:GetBalance(env.player), 10)
end)

H:test("PR-03 falha no destinatario: journal pendente e reconciliado 1x", function()
	local data = Fakes.data()
	local journal = Fakes.journal()
	local env = makeEconomy({ data = data, journal = journal })
	local other = Fakes.player(2)
	data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	data.failSetForUser[other.UserId] = "SAVE_FAILED"
	local ok, code = env.service:Transfer(env.player, other, 40, "Pix", { opId = "tx-1" })
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(data:Get(env.player, "wallet").amount, 60, "remetente gravado")
	Harness.equal(data:Get(other, "wallet"), nil, "destinatario nao gravado")
	Harness.equal(#journal:List(), 1, "intencao duravel mantida")

	local completed = env.service:ReconcileTransfers()
	Harness.equal(completed, 1)
	Harness.equal(data:Get(other, "wallet").amount, 40)
	Harness.equal(#journal:List(), 0)

	-- replay nao duplica
	Harness.equal(env.service:ReconcileTransfers(), 0)
	Harness.equal(data:Get(other, "wallet").amount, 40)
	Harness.equal(env.service:GetBalance(other), 40)
end)

H:test("PR-03 falha no remetente: nada gravado e reconciliacao aplica 1x", function()
	local data = Fakes.data()
	local journal = Fakes.journal()
	local env = makeEconomy({ data = data, journal = journal })
	local other = Fakes.player(2)
	data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	data.failSetForUser[env.player.UserId] = "SAVE_FAILED"
	local ok, code = env.service:Transfer(env.player, other, 40, "Pix", { opId = "tx-2" })
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(data:Get(env.player, "wallet").amount, 100, "remetente intacto no disco")
	Harness.equal(data:Get(other, "wallet"), nil)
	Harness.equal(#journal:List(), 1)

	Harness.equal(env.service:ReconcileTransfers(), 1)
	Harness.equal(data:Get(env.player, "wallet").amount, 60)
	Harness.equal(data:Get(other, "wallet").amount, 40)
end)

H:test("PR-03 retry com o mesmo opId reconcilia e devolve RECONCILED", function()
	local data = Fakes.data()
	local journal = Fakes.journal()
	local env = makeEconomy({ data = data, journal = journal })
	local other = Fakes.player(2)
	data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	data.failSetForUser[other.UserId] = "SAVE_FAILED"
	local first = { env.service:Transfer(env.player, other, 40, "Pix", { opId = "tx-3" }) }
	Harness.falsy(first[1])

	local ok, code, receipt = env.service:Transfer(env.player, other, 40, "Pix", { opId = "tx-3" })
	Harness.truthy(ok)
	Harness.equal(code, "RECONCILED")
	Harness.equal(receipt.opId, "tx-3")
	Harness.equal(env.service:GetBalance(env.player), 60)
	Harness.equal(env.service:GetBalance(other), 40)
	Harness.equal(#journal:List(), 0)
end)

H:test("PR-03 recuperacao apos recarga: journal completa exatamente 1x", function()
	local data = Fakes.data()
	local journal = Fakes.journal()
	local env = makeEconomy({ data = data, journal = journal })
	local other = Fakes.player(2)
	data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	data.failSetForUser[other.UserId] = "SAVE_FAILED"
	Harness.falsy(env.service:Transfer(env.player, other, 40, "Pix", { opId = "tx-4" }))
	Harness.equal(#journal:List(), 1)

	-- simula rejoin: memoria descartada, disco recarregado
	env.service:Release(env.player)
	env.service:Release(other)
	env.service:AwaitWallet(env.player)
	env.service:AwaitWallet(other)

	Harness.equal(env.service:GetBalance(env.player), 60)
	Harness.equal(env.service:GetBalance(other), 40)
	Harness.equal(data:Get(other, "wallet").amount, 40)
	Harness.equal(#journal:List(), 0)
end)

H:test("PR-03 sem journal: Transfer recusa e nao move nada", function()
	local env = makeEconomy({ journal = false })
	local other = Fakes.player(2)
	env.data:AwaitProfile(other)
	env.service:AwaitWallet(other)
	env.service:Credit(env.player, 100, "Admin")

	local ok, code = env.service:Transfer(env.player, other, 40, "Pix")
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
	Harness.equal(env.service:GetBalance(env.player), 100)
	Harness.equal(env.service:GetBalance(other), 0)
end)

H:test("jogador invalido e jogador sem wallet", function()
	local env = makeEconomy()
	Harness.equal(env.service:GetBalance(Fakes.player(99)), nil)
	Harness.equal(env.service:AwaitWallet("nao-e-player"), nil)
	local ok, code = env.service:Credit(nil, 10, "Reward")
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
end)

H:finish()
