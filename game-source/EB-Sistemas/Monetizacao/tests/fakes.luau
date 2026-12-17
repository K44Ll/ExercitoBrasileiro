-- Fakes locais dos testes de Monetizacao (sem servicos do Roblox).
-- Mantidos aqui (e nao em EB-Core/tests) para o staging nao depender de
-- detalhes internos de outra equipe; apenas o Harness e reutilizado.

local Fakes = {}

function Fakes.player(userId, name)
	return { UserId = userId, Name = name or ("Player" .. tostring(userId)) }
end

function Fakes.clock(start)
	local state = { now = start or 1000 }
	local clock = {}
	clock.now = function()
		return state.now
	end
	clock.advance = function(seconds)
		state.now += seconds
	end
	return clock
end

-- MarketplaceAdapter falso: posse por perk, falhas programaveis e IDs fixos.
-- CheckOwnership segue o contrato (ok, owns, code?); GetPerkForPass/GetPassId
-- sao o mapa unico de IDs.
function Fakes.marketplace(options)
	options = options or {}
	local marketplace = {
		owned = options.owned or {},
		ownedByUser = options.ownedByUser or {},
		failNext = options.failNext or 0,
		calls = 0,
		passIds = options.passIds or { vip = 101, doubleMoney = 102, radio = 103 },
	}
	function marketplace:CheckOwnership(userId, perk)
		self.calls += 1
		if self.failNext > 0 then
			self.failNext -= 1
			return false, false, "MARKETPLACE_UNAVAILABLE"
		end
		local owned = self.owned[perk]
		if self.ownedByUser[userId] ~= nil then
			owned = self.ownedByUser[userId][perk]
		end
		return true, owned == true
	end
	function marketplace:GetPerkForPass(passId)
		for perk, id in pairs(self.passIds) do
			if id == passId then
				return perk
			end
		end
		return nil
	end
	function marketplace:GetPassId(perk)
		return self.passIds[perk]
	end
	return marketplace
end

-- IdentityService falso: registra ApplyPerks (retrato + espelhos) e pode falhar.
function Fakes.identity(options)
	options = options or {}
	local identity = { calls = {}, fail = options.fail == true }
	function identity:ApplyPerks(player, perks, detail)
		if self.fail then
			error("apply falhou")
		end
		local copy = {}
		for key, value in pairs(perks) do
			copy[key] = value
		end
		table.insert(self.calls, { userId = player.UserId, perks = copy, detail = detail })
	end
	return identity
end

-- Trilha de auditoria falsa; fail = true simula AuditService fora do ar.
function Fakes.audit(options)
	options = options or {}
	local sink = { events = {}, fail = options.fail == true }
	function sink:Emit(name, payload)
		if self.fail then
			error("audit falhou")
		end
		table.insert(self.events, { name = name, payload = payload })
	end
	function sink:Count(name)
		local count = 0
		for _, event in ipairs(self.events) do
			if event.name == name then
				count += 1
			end
		end
		return count
	end
	return sink
end

-- NotificationService falso; fail = true simula transporte quebrado.
function Fakes.notify(options)
	options = options or {}
	local sink = { calls = {}, fail = options.fail == true }
	function sink:Send(player, kind, payload)
		if self.fail then
			error("notify falhou")
		end
		table.insert(self.calls, { userId = player.UserId, kind = kind, payload = payload })
	end
	return sink
end

-- PromptGamePassPurchase falso (server-side).
function Fakes.prompt()
	local sink = { calls = {}, fail = false }
	function sink:Prompt(player, passId)
		if self.fail then
			error("prompt falhou")
		end
		table.insert(self.calls, { userId = player.UserId, passId = passId })
	end
	return sink
end

return Fakes
