--!nonstrict
--[[
	MarketplaceAdapter - le posse de gamepasses e devolve perks booleanos.

	IDs publicos da Loja (GamepassesService):
	  VIP 1836212393 · 2xMoney 1836554340 · Radio 1840927349

	Nunca lanca: falha do MarketplaceService vira perk falso (o jogador nao
	ganha vantagem indevida e o jogo continua).
]]

local DEFAULT_IDS = table.freeze({
	vip = 1836212393,
	doubleMoney = 1836554340,
	radio = 1840927349,
})

local MarketplaceAdapter = {}
MarketplaceAdapter.__index = MarketplaceAdapter

function MarketplaceAdapter.new(options)
	assert(type(options) == "table", "MarketplaceAdapter: options obrigatorio")
	assert(type(options.marketplace) == "table", "MarketplaceAdapter: marketplace obrigatorio")
	local self = setmetatable({}, MarketplaceAdapter)
	self._marketplace = options.marketplace
	self._ids = options.gamePassIds or DEFAULT_IDS
	self._logger = options.logger or print
	return self
end

function MarketplaceAdapter:_owns(userId, passId)
	if type(passId) ~= "number" then
		return false
	end
	local ok, owns = pcall(self._marketplace.UserOwnsGamePassAsync, self._marketplace, userId, passId)
	if not ok then
		return false
	end
	return owns == true
end

function MarketplaceAdapter:GetPerks(userId)
	if type(userId) ~= "number" then
		return { vip = false, doubleMoney = false, radio = false }
	end
	return {
		vip = self:_owns(userId, self._ids.vip),
		doubleMoney = self:_owns(userId, self._ids.doubleMoney),
		radio = self:_owns(userId, self._ids.radio),
	}
end

return MarketplaceAdapter
