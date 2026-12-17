-- Testes de MarketplaceAdapter: posse de gamepass vira perk booleano, sem erro.
local Harness = require("./harness")
local MarketplaceAdapter = require("../src/Integrations/MarketplaceAdapter")

local H = Harness.new("Marketplace")

local function newMarketplace(options)
	local marketplace = { owned = options.owned or {}, fail = options.fail or false, calls = 0 }
	function marketplace:UserOwnsGamePassAsync(_userId, passId)
		self.calls += 1
		if self.fail then
			error("marketplace indisponivel")
		end
		return self.owned[passId] == true
	end
	return marketplace
end

H:test("MP-01 posse vira perk", function()
	local marketplace = newMarketplace({ owned = { [1836212393] = true } })
	local adapter = MarketplaceAdapter.new({ marketplace = marketplace })
	local perks = adapter:GetPerks(1)
	Harness.truthy(perks.vip)
	Harness.falsy(perks.doubleMoney)
	Harness.falsy(perks.radio)
	Harness.equal(marketplace.calls, 3)
end)

H:test("MP-02 falha do marketplace vira tudo falso", function()
	local marketplace = newMarketplace({ fail = true })
	local adapter = MarketplaceAdapter.new({ marketplace = marketplace })
	local perks = adapter:GetPerks(1)
	Harness.falsy(perks.vip)
	Harness.falsy(perks.doubleMoney)
	Harness.falsy(perks.radio)
end)

H:test("MP-03 userId invalido nao consulta", function()
	local marketplace = newMarketplace({})
	local adapter = MarketplaceAdapter.new({ marketplace = marketplace })
	local perks = adapter:GetPerks("1")
	Harness.falsy(perks.vip)
	Harness.equal(marketplace.calls, 0)
end)

H:test("MP-04 IDs customizados sao respeitados", function()
	local marketplace = newMarketplace({ owned = { [999] = true } })
	local adapter = MarketplaceAdapter.new({
		marketplace = marketplace,
		gamePassIds = { vip = 999, doubleMoney = 1000, radio = 1001 },
	})
	local perks = adapter:GetPerks(1)
	Harness.truthy(perks.vip)
	Harness.falsy(perks.doubleMoney)
end)

H:finish()
