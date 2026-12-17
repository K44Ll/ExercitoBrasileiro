-- Testes do PerkAdapter: posse verificada no servidor + grants (papel/temporarios)
-- formam o conjunto efetivo de perks aplicado ao retrato do jogador.
local Harness = require("../../../EB-Core/tests/harness")
local Fakes = require("./fakes")
local PerkAdapter = require("../src/PerkAdapter")

local H = Harness.new("PerkAdapter")

local function make(options: any?)
	options = options or {}
	local clock = Fakes.clock(options.start or 1000)
	local marketplace = Fakes.marketplace(options.marketplace)
	local identity = Fakes.identity(options.identity)
	local adapter = PerkAdapter.new({
		Marketplace = marketplace,
		ApplyPerks = function(player, perks, detail)
			identity:ApplyPerks(player, perks, detail)
		end,
		Clock = clock.now,
		Config = options.config,
	})
	return adapter, marketplace, identity, clock
end

H:test("PA-01 posse do servidor vira perk no retrato, com uma unica aplicacao", function()
	local adapter, marketplace, identity = make({ marketplace = { owned = { vip = true } } })
	local player = Fakes.player(1)

	local ok, code, snapshot = adapter:Refresh(player)
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(marketplace.calls, 3, "consulta os 3 perks no servidor")
	Harness.truthy(snapshot.perks.vip)
	Harness.falsy(snapshot.perks.doubleMoney)
	Harness.equal(#identity.calls, 1)
	Harness.truthy(identity.calls[1].perks.vip)
	Harness.equal(identity.calls[1].detail.reason, "refresh")
	Harness.truthy(adapter:GetPerks(player).vip)
end)

H:test("PA-02 falha da consulta nao revoga perk verificado (stale-while-error)", function()
	local adapter, marketplace = make({ marketplace = { owned = { vip = true } } })
	local player = Fakes.player(1)
	Harness.truthy(adapter:Refresh(player))

	marketplace.owned.vip = false
	marketplace.failNext = 3
	local ok, code, snapshot = adapter:Refresh(player)
	Harness.falsy(ok)
	Harness.equal(code, "MARKETPLACE_UNAVAILABLE")
	Harness.truthy(snapshot.stale, "snapshot marcado como stale")
	Harness.truthy(adapter:GetPerks(player).vip, "falha nao pode revogar perk")

	local ok2 = adapter:Refresh(player)
	Harness.truthy(ok2)
	Harness.falsy(adapter:GetPerks(player).vip, "revogacao real (refund) remove o perk")
end)

H:test("PA-03 grant e idempotente por (perk, fonte): nao duplica nem estende", function()
	local adapter = make()
	local player = Fakes.player(1)

	Harness.truthy(adapter:Grant(player, "radio", "role:radio", 1005))
	Harness.truthy(adapter:Grant(player, "radio", "role:radio", 2000))

	local snapshot = adapter:GetSnapshot(player)
	Harness.equal(#snapshot.grants, 1)
	Harness.equal(snapshot.grants[1].expiresAt, 1005, "segundo grant nao estende o primeiro")
	Harness.truthy(adapter:GetPerks(player).radio)
end)

H:test("PA-04 grant expirado sai no Sweep e no proximo Refresh", function()
	local adapter, _, _, clock = make()
	local player = Fakes.player(1)
	Harness.truthy(adapter:Grant(player, "vip", "event:weekend", 1005))
	clock.advance(10)
	Harness.equal(adapter:Sweep(), 1)
	Harness.falsy(adapter:GetPerks(player).vip)

	Harness.truthy(adapter:Grant(player, "vip", "event:weekend2", 1012))
	clock.advance(2)
	adapter:Refresh(player) -- sweep preguicoso tambem no Refresh
	Harness.falsy(adapter:GetPerks(player).vip)
	Harness.equal(#adapter:GetSnapshot(player).grants, 0)
end)

H:test("PA-05 perks sao uniao de fontes, nunca contador", function()
	local adapter, marketplace = make({ marketplace = { owned = { vip = true } } })
	local player = Fakes.player(1)
	adapter:Refresh(player)
	adapter:Grant(player, "vip", "role:vip")

	Harness.equal(#adapter:GetSnapshot(player).grants, 1)
	Harness.truthy(adapter:GetPerks(player).vip)

	adapter:Revoke(player, "vip", "role:vip")
	Harness.truthy(adapter:GetPerks(player).vip, "posse mantem o perk apos revogar o grant")

	marketplace.owned.vip = false
	adapter:Refresh(player)
	Harness.falsy(adapter:GetPerks(player).vip)
end)

H:test("PA-06 grant permanente de papel so sai com Revoke", function()
	local adapter, _, _, clock = make()
	local player = Fakes.player(1)
	Harness.truthy(adapter:Grant(player, "vip", "role:vip"))
	clock.advance(1000000)
	Harness.equal(adapter:Sweep(), 0, "grant sem expiracao nunca expira")
	Harness.truthy(adapter:GetPerks(player).vip)

	Harness.truthy(adapter:Revoke(player, "vip", "role:vip"))
	Harness.falsy(adapter:GetPerks(player).vip)
	local ok, code = adapter:Revoke(player, "vip", "role:vip")
	Harness.falsy(ok)
	Harness.equal(code, "NOT_GRANTED")
end)

H:test("PA-07 validacao do grant e limite de grants", function()
	local adapter = make({ config = { MaxGrants = 2 } })
	local player = Fakes.player(1)

	local ok1, code1 = adapter:Grant(player, "hacker", "role:x")
	Harness.falsy(ok1)
	Harness.equal(code1, "UNKNOWN_PERK")

	local ok2, code2 = adapter:Grant(player, "vip", "")
	Harness.falsy(ok2)
	Harness.equal(code2, "INVALID_SOURCE")

	local ok3, code3 = adapter:Grant(player, "vip", string.rep("x", 65))
	Harness.falsy(ok3)
	Harness.equal(code3, "INVALID_SOURCE")

	local ok4, code4 = adapter:Grant(player, "vip", "event:old", 999)
	Harness.falsy(ok4)
	Harness.equal(code4, "INVALID_EXPIRY", "expiracao no passado")

	local ok5, code5 = adapter:Grant(player, "vip", "event:nan", 0 / 0)
	Harness.falsy(ok5)
	Harness.equal(code5, "INVALID_EXPIRY")

	Harness.truthy(adapter:Grant(player, "vip", "a"))
	Harness.truthy(adapter:Grant(player, "vip", "b"))
	local ok6, code6 = adapter:Grant(player, "vip", "c")
	Harness.falsy(ok6)
	Harness.equal(code6, "GRANT_LIMIT")
end)

H:test("PA-08 falha do ApplyPerks nao publica o perk e e retentavel", function()
	local adapter, _, identity = make({ marketplace = { owned = { vip = true } }, identity = { fail = true } })
	local player = Fakes.player(1)

	local ok, code = adapter:Refresh(player)
	Harness.falsy(ok)
	Harness.equal(code, "APPLY_FAILED")
	Harness.falsy(adapter:GetPerks(player).vip, "so publica depois de aplicar")

	identity.fail = false
	local ok2 = adapter:Refresh(player)
	Harness.truthy(ok2)
	Harness.truthy(adapter:GetPerks(player).vip)
end)

H:test("PA-09 jogador invalido retorna INVALID_ARG", function()
	local adapter = make()
	local ok, code = adapter:Refresh(nil)
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
	local grantOk, grantCode = adapter:Grant({ Name = "sem id" }, "vip", "role:x")
	Harness.falsy(grantOk)
	Harness.equal(grantCode, "INVALID_ARG")
	Harness.equal(adapter:GetSnapshot(nil), nil)
end)

H:test("PA-10 snapshot e copia: muta-lo nao altera o estado interno", function()
	local adapter = make()
	local player = Fakes.player(1)
	adapter:Grant(player, "vip", "role:vip")

	local snapshot = adapter:GetSnapshot(player)
	snapshot.perks.vip = false
	snapshot.grants[1].source = "hacked"

	local fresh = adapter:GetSnapshot(player)
	Harness.truthy(fresh.perks.vip)
	Harness.equal(fresh.grants[1].source, "role:vip")
end)

H:test("PA-11 Release limpa o estado da sessao", function()
	local adapter = make()
	local player = Fakes.player(1)
	adapter:Grant(player, "vip", "role:vip")
	adapter:Release(player)
	Harness.equal(adapter:GetSnapshot(player), nil)
	Harness.falsy(adapter:GetPerks(player).vip)
end)

H:finish()
