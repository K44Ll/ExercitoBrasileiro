-- Testes do PixFlow: PIX (Transfer + taxa) sobre o EconomyService real.
local Harness = require("../../../EB-Core/tests/harness")
local Env = require("./economy_env")
local PixFlow = require("../src/PixFlow")

local H = Harness.new("PixFlow")

local function make(options: any?)
	options = options or {}
	local env = Env.new(options)
	local players = options.players or {}
	local flow = PixFlow.new({
		Economy = env.economy,
		GetPlayers = function(): { any }
			return players
		end,
		Clock = env.clock.now,
		Cooldown = options.cooldown,
		FeePercent = function(): number
			return options.feePercent or 20
		end,
		GenerateId = function(): string
			env._counter += 1
			return "p" .. env._counter
		end,
	})
	return env, flow, players
end

H:test("envio feliz: emissor perde o valor, receptor ganha valor - taxa", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	local ok, message, detail = flow:Send(ana, "Bia", 50)
	Harness.truthy(ok)
	Harness.equal(message, "Pix enviado com sucesso!")
	Harness.equal(detail.fee, 10)
	Harness.falsy(detail.feePending)
	Harness.equal(env:balance(ana), 50)
	Harness.equal(env:balance(bia), 40, "recebe 50 - 10 de taxa")
end)

H:test("destino: Name exato vence; DisplayName so quando unico; ambiguo recusa", function()
	local env, flow, players = make({ cooldown = 0 })
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	local carla = env:addPlayer(3, "Carla", 0)
	bia.DisplayName = "Biazinha"
	carla.DisplayName = "Gêmea"
	table.insert(players, ana)
	table.insert(players, bia)
	table.insert(players, carla)

	Harness.truthy(flow:Send(ana, "bia", 10), "Name case-insensitive")
	Harness.truthy(flow:Send(ana, "Biazinha", 10), "DisplayName unico")
	local ok = flow:Send(ana, "Gêmea", 10)
	Harness.truthy(ok, "DisplayName unico de outro jogador tambem resolve")
	Harness.equal(env:balance(carla), 8, "Carla recebe 10 - 20% de taxa")
end)

H:test("dois DisplayName iguais recusam com mensagem de ambiguidade", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	local carla = env:addPlayer(3, "Carla", 0)
	bia.DisplayName = "Gêmea"
	carla.DisplayName = "Gêmea"
	table.insert(players, ana)
	table.insert(players, bia)
	table.insert(players, carla)
	local ok, message = flow:Send(ana, "Gêmea", 10)
	Harness.falsy(ok)
	Harness.equal(message, "Mais de um jogador usa esse nome de exibição. Use o nome de usuário.")
end)

H:test("autoenvio, destino inexistente e valor invalido sao recusados", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 100)
	table.insert(players, ana)

	local selfOk, selfMsg = flow:Send(ana, "Ana", 10)
	Harness.falsy(selfOk)
	Harness.equal(selfMsg, "Você não pode enviar um Pix para si mesmo.")

	local ghostOk, ghostMsg = flow:Send(ana, "Fantasma", 10)
	Harness.falsy(ghostOk)
	Harness.equal(ghostMsg, "Jogador não encontrado no servidor.")

	for _, bad in ipairs({ 0, -5, 1.5, 0 / 0, math.huge }) do
		local ok = flow:Send(ana, "Ana", bad)
		Harness.falsy(ok)
	end
	Harness.equal(env:balance(ana), 100)
end)

H:test("cooldown de 30 s bloqueia e libera apos avancar o relogio", function()
	local env, flow, players = make({ cooldown = 30 })
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	Harness.truthy(flow:Send(ana, "Bia", 10))
	local ok, message = flow:Send(ana, "Bia", 10)
	Harness.falsy(ok)
	Harness.contains(message, "Aguarde")
	Harness.equal(env:balance(ana), 90)

	env.clock.advance(31)
	Harness.truthy(flow:Send(ana, "Bia", 10))
	Harness.equal(env:balance(ana), 80)
end)

H:test("saldo insuficiente nao move nada (nem taxa)", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 10)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	local ok, message = flow:Send(ana, "Bia", 50)
	Harness.falsy(ok)
	Harness.equal(message, "Você não tem saldo suficiente.")
	Harness.equal(env:balance(ana), 10)
	Harness.equal(env:balance(bia), 0)
end)

H:test("retry com o mesmo requestId devolve o resultado cacheado sem mover de novo", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	local ok1, _, first = flow:Send(ana, "Bia", 50, "req-1")
	Harness.truthy(ok1)
	local ok2, _, second = flow:Send(ana, "Bia", 50, "req-1")
	Harness.truthy(ok2)
	Harness.equal(second.receipt.opId, first.receipt.opId)
	Harness.equal(env:balance(ana), 50, "nao debita duas vezes")
	Harness.equal(env:balance(bia), 40, "nao credita duas vezes")
end)

H:test("taxa 0% transfere o valor integral", function()
	local env, flow, players = make({ feePercent = 0 })
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	local _, _, detail = flow:Send(ana, "Bia", 30)
	Harness.equal(detail.fee, 0)
	Harness.equal(env:balance(ana), 70)
	Harness.equal(env:balance(bia), 30)
end)

H:test("falha de persistencia no Transfer: Pix falha, taxa nao e cobrada", function()
	local env, flow, players = make()
	local ana = env:addPlayer(1, "Ana", 100)
	local bia = env:addPlayer(2, "Bia", 0)
	table.insert(players, ana)
	table.insert(players, bia)

	env.data.failSetForUser[bia.UserId] = "SAVE_FAILED"
	local ok, code = flow:Send(ana, "Bia", 50)
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	-- Sender foi persistido; destinatario ficou no journal para reconciliacao.
	Harness.equal(env.data:Get(ana, "wallet").amount, 50)
	Harness.equal(env.data:Get(bia, "wallet"), nil)
	Harness.equal(#env.journal:List(), 1)

	Harness.equal(env.economy:ReconcileTransfers(), 1)
	Harness.equal(env:balance(bia), 50, "reconciliacao credita o valor cheio")
	Harness.equal(env:balance(ana), 50)
	-- Limitacao documentada: a taxa se perde neste caminho (Transfer + taxa
	-- nao sao atomicos). O design pede `fee` no Transfer a Equipe 1.
end)

H:finish()
