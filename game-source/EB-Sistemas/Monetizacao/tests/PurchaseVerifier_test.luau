-- Testes do PurchaseVerifier: compra de gamepass no servidor, idempotente,
-- com retry e sem nenhum caminho para o cliente conceder perk.
local Harness = require("../../../EB-Core/tests/harness")
local Fakes = require("./fakes")
local PerkAdapter = require("../src/PerkAdapter")
local PurchaseVerifier = require("../src/PurchaseVerifier")

local H = Harness.new("PurchaseVerifier")

local function make(options: any?)
	options = options or {}
	local clock = Fakes.clock(options.start or 1000)
	local marketplace = Fakes.marketplace(options.marketplace)
	local identity = Fakes.identity(options.identity)
	local audit = Fakes.audit(options.audit)
	local notify = Fakes.notify(options.notify)
	local prompt = Fakes.prompt()

	local perks = PerkAdapter.new({
		Marketplace = marketplace,
		ApplyPerks = function(player, perkSet, detail)
			identity:ApplyPerks(player, perkSet, detail)
		end,
		Clock = clock.now,
	})

	local verifier = PurchaseVerifier.new({
		Perks = perks,
		Marketplace = marketplace,
		Prompt = function(player, passId)
			prompt:Prompt(player, passId)
		end,
		Clock = clock.now,
		Notify = function(player, kind, payload)
			notify:Send(player, kind, payload)
		end,
		Audit = function(name, payload)
			audit:Emit(name, payload)
		end,
		Config = options.config or { RetryDelay = 1, MaxAttempts = 3 },
	})

	return {
		verifier = verifier,
		marketplace = marketplace,
		perks = perks,
		identity = identity,
		audit = audit,
		notify = notify,
		prompt = prompt,
		clock = clock,
	}
end

H:test("PV-01 compra valida aplica o perk uma vez; evento repetido nao duplica", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.owned.vip = true

	local ok, code, detail = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(detail.perk, "vip")
	Harness.truthy(env.perks:GetPerks(player).vip)
	Harness.equal(env.audit:Count("Monetization.Applied"), 1)
	Harness.equal(#env.notify.calls, 1)

	local ok2, code2 = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.truthy(ok2)
	Harness.equal(code2, "ALREADY_APPLIED")
	Harness.equal(env.audit:Count("Monetization.Applied"), 1, "sem auditoria duplicada")
	Harness.equal(#env.notify.calls, 1, "sem notificacao duplicada")
end)

H:test("PV-02 compra cancelada nao entrega nada", function()
	local env = make()
	local player = Fakes.player(1)
	local ok, code = env.verifier:HandlePurchaseFinished(player, 101, false)
	Harness.falsy(ok)
	Harness.equal(code, "CANCELLED")
	Harness.falsy(env.perks:GetPerks(player).vip)
	Harness.equal(#env.notify.calls, 0)
end)

H:test("PV-03 argumentos invalidos e passe desconhecido sao rejeitados", function()
	local env = make()
	local player = Fakes.player(1)

	local ok1, code1 = env.verifier:HandlePurchaseFinished(nil, 101, true)
	Harness.falsy(ok1)
	Harness.equal(code1, "INVALID_ARG")

	local ok2, code2 = env.verifier:HandlePurchaseFinished(player, "101", true)
	Harness.falsy(ok2)
	Harness.equal(code2, "INVALID_ARG")

	local ok3, code3 = env.verifier:HandlePurchaseFinished(player, 101, "sim")
	Harness.falsy(ok3)
	Harness.equal(code3, "INVALID_ARG")

	local ok4, code4 = env.verifier:HandlePurchaseFinished(player, 999, true)
	Harness.falsy(ok4)
	Harness.equal(code4, "UNKNOWN_PASS")

	local ok5, code5 = env.verifier:RequestPurchase(player, "hacker")
	Harness.falsy(ok5)
	Harness.equal(code5, "UNKNOWN_PERK")
end)

H:test("PV-04 posse atrasada: retry com backoff ate aplicar", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.owned.vip = false

	local ok, code, detail = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.falsy(ok)
	Harness.equal(code, "NOT_OWNED_YET")
	Harness.equal(detail.attempts, 1)
	Harness.equal(detail.retryIn, 1)

	local ok2, code2, detail2 = env.verifier:Recheck(player, 101)
	Harness.falsy(ok2)
	Harness.equal(code2, "RETRY_NOT_DUE")
	Harness.equal(detail2.retryIn, 1)

	env.clock.advance(1)
	env.marketplace.owned.vip = true
	local ok3, code3 = env.verifier:Recheck(player, 101)
	Harness.truthy(ok3)
	Harness.equal(code3, nil)
	Harness.truthy(env.perks:GetPerks(player).vip)
end)

H:test("PV-05 retry esgota apos MaxAttempts", function()
	local env = make({ config = { RetryDelay = 1, MaxAttempts = 2 } })
	local player = Fakes.player(1)
	env.marketplace.owned.vip = false

	local ok1, code1 = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.falsy(ok1)
	Harness.equal(code1, "NOT_OWNED_YET")

	env.clock.advance(1)
	local ok2, code2, detail2 = env.verifier:Recheck(player, 101)
	Harness.falsy(ok2)
	Harness.equal(code2, "RETRY_EXHAUSTED")
	Harness.equal(detail2.attempts, 2)

	env.clock.advance(100)
	local ok3, code3 = env.verifier:Recheck(player, 101)
	Harness.falsy(ok3)
	Harness.equal(code3, "RETRY_EXHAUSTED")
end)

H:test("PV-06 falha da consulta agenda retry e nao entrega", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.failNext = 3

	local ok, code, detail = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.falsy(ok)
	Harness.equal(code, "MARKETPLACE_UNAVAILABLE")
	Harness.equal(detail.attempts, 1)
	Harness.falsy(env.perks:GetPerks(player).vip)

	env.clock.advance(1)
	env.marketplace.owned.vip = true
	local ok2 = env.verifier:Recheck(player, 101)
	Harness.truthy(ok2)
	Harness.truthy(env.perks:GetPerks(player).vip)
end)

H:test("PV-07 prompt e do servidor, valida o perk e tem cooldown", function()
	local env = make()
	local player = Fakes.player(1)

	local ok = env.verifier:RequestPurchase(player, "vip")
	Harness.truthy(ok)
	Harness.equal(env.prompt.calls[1].passId, 101)
	Harness.equal(env.prompt.calls[1].userId, 1)

	local ok2, code2 = env.verifier:RequestPurchase(player, "vip")
	Harness.falsy(ok2)
	Harness.equal(code2, "RATE_LIMITED")

	env.clock.advance(3)
	Harness.truthy(env.verifier:RequestPurchase(player, "radio"))
	Harness.equal(env.prompt.calls[2].passId, 103)
end)

H:test("PV-08 falha de auditoria/notificacao nao desfaz a entrega", function()
	local env = make({ audit = { fail = true }, notify = { fail = true } })
	local player = Fakes.player(1)
	env.marketplace.owned.vip = true

	local ok = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.truthy(ok)
	Harness.truthy(env.perks:GetPerks(player).vip)
end)

H:test("PV-09 Release limpa dedupe e cooldown da sessao", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.owned.vip = true

	Harness.truthy(env.verifier:HandlePurchaseFinished(player, 101, true))
	Harness.truthy(env.verifier:IsApplied(player, 101))
	env.verifier:Release(player)
	Harness.falsy(env.verifier:IsApplied(player, 101))

	local ok, code = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.truthy(ok)
	Harness.equal(code, nil, "depois do Release e uma verificacao nova, nao ALREADY_APPLIED")
end)

H:test("PV-10 jogadores e passes independentes", function()
	local env = make()
	local p1 = Fakes.player(1, "Ana")
	local p2 = Fakes.player(2, "Bia")
	env.marketplace.ownedByUser[1] = { vip = true }
	env.marketplace.ownedByUser[2] = { radio = true }

	Harness.truthy(env.verifier:HandlePurchaseFinished(p1, 101, true))
	Harness.truthy(env.verifier:HandlePurchaseFinished(p2, 103, true))

	Harness.truthy(env.perks:GetPerks(p1).vip)
	Harness.falsy(env.perks:GetPerks(p1).radio)
	Harness.truthy(env.perks:GetPerks(p2).radio)
	Harness.falsy(env.perks:GetPerks(p2).vip)
end)

H:test("PV-11 nenhum argumento extra do cliente concede perk", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.owned.vip = false

	-- Argumentos extras sao ignorados: nao existe caminho para "perks" do cliente.
	local ok, code = env.verifier:HandlePurchaseFinished(player, 101, true, { vip = true, admin = true })
	Harness.falsy(ok)
	Harness.equal(code, "NOT_OWNED_YET")
	Harness.falsy(env.perks:GetPerks(player).vip)
end)

H:test("PV-12 comprar um passe nao entrega outro", function()
	local env = make()
	local player = Fakes.player(1)
	env.marketplace.owned.radio = true

	local ok, code = env.verifier:HandlePurchaseFinished(player, 101, true)
	Harness.falsy(ok)
	Harness.equal(code, "NOT_OWNED_YET")
	Harness.falsy(env.perks:GetPerks(player).vip, "o evento do VIP nao entrega o VIP")
	Harness.equal(env.audit:Count("Monetization.Applied"), 0)
end)

H:finish()
