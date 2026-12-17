-- Testes do InterfaceService (contrato UI-01..07) - revisao pos code review.
local Harness = require("./testkit_farias")
local InterfaceService = require("../src/InterfaceService")

local H = Harness.new("UI")

local function newTransport()
	local transport = { commands = {} }
	function transport:SendCommand(player, command)
		table.insert(self.commands, { player = player, command = command })
	end
	return transport
end

local function newPermissions(allowed)
	return {
		Has = function(_self, _player, permission)
			return allowed[permission] == true
		end,
	}
end

local function newEvents()
	local events = { list = {} }
	function events:Emit(name, payload)
		table.insert(self.list, { name = name, payload = payload })
	end
	return events
end

local function newClock()
	local state = { now = 0 }
	return function()
		return state.now
	end
end

local function newService(options)
	options = options or {}
	return InterfaceService.new({
		transport = options.transport or newTransport(),
		permissions = options.permissions,
		events = options.events,
		playerGuard = Harness.playerGuard,
		clock = options.clock or newClock(),
	})
end

H:test("UI-A RegisterScreen + Open envia UICommand", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	local player = Harness.player(1)
	Harness.truthy(svc:RegisterScreen({ id = "Shop", permission = nil }))
	local ok, code = svc:Open(player, "Shop", { item = "farda" })
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.equal(#transport.commands, 1)
	Harness.equal(transport.commands[1].command.kind, "open")
	Harness.equal(transport.commands[1].command.screenId, "Shop")
	Harness.equal(transport.commands[1].command.payload.item, "farda")
	Harness.truthy(svc:IsOpen(player, "Shop"))
	Harness.equal(svc:GetOpen(player)[1], "Shop")
end)

H:test("UI-B tela duplicada e desconhecida", function()
	local svc = newService()
	Harness.truthy(svc:RegisterScreen({ id = "Shop" }))
	local ok, code = svc:RegisterScreen({ id = "Shop" })
	Harness.falsy(ok)
	Harness.equal(code, "DUPLICATE_SCREEN")
	local opened, openCode = svc:Open(Harness.player(1), "NaoExiste")
	Harness.falsy(opened)
	Harness.equal(openCode, "UNKNOWN_SCREEN")
end)

H:test("UI-02 permissao nega a tela", function()
	local transport = newTransport()
	local events = newEvents()
	local svc = newService({
		transport = transport,
		events = events,
		permissions = newPermissions({ ["audit.read"] = false }),
	})
	svc:RegisterScreen({ id = "Audit", permission = "audit.read" })
	local ok, code = svc:Open(Harness.player(2), "Audit")
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	Harness.equal(#transport.commands, 0, "nada foi enviado")
	Harness.equal(events.list[1].name, "Interface.Denied")
end)

H:test("UI-03 payload invalido e rejeitado", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	svc:RegisterScreen({ id = "Shop" })
	local player = Harness.player(1)
	Harness.equal(select(2, svc:Open(player, "Shop", { a = { b = { c = 1 } } })), "INVALID_PAYLOAD")
	Harness.equal(select(2, svc:Open(player, "Shop", { n = 0 / 0 })), "INVALID_PAYLOAD")
	Harness.equal(select(2, svc:Open(player, "Shop", { s = string.rep("x", 300) })), "INVALID_PAYLOAD")
	local many = {}
	for index = 1, 17 do
		many["k" .. index] = index
	end
	Harness.equal(select(2, svc:Open(player, "Shop", many)), "INVALID_PAYLOAD")
	Harness.equal(select(2, svc:Open(player, "Shop", { s = string.rep("x", 800) })), "INVALID_PAYLOAD")
	Harness.equal(#transport.commands, 0)
end)

H:test("UI-C payloadSchema customizado", function()
	local svc = newService()
	svc:RegisterScreen({
		id = "Trade",
		payloadSchema = function(payload)
			if type(payload) == "table" and type(payload.amount) == "number" then
				return true, nil
			end
			return false, "amount obrigatorio"
		end,
	})
	local player = Harness.player(1)
	Harness.equal(select(2, svc:Open(player, "Trade", {})), "INVALID_PAYLOAD")
	Harness.truthy(svc:Open(player, "Trade", { amount = 10 }))
end)

H:test("UI-D singleton atualiza em vez de duplicar", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	svc:RegisterScreen({ id = "Shop", singleton = true })
	local player = Harness.player(1)
	svc:Open(player, "Shop", { step = 1 })
	svc:Open(player, "Shop", { step = 2 })
	Harness.equal(#svc:GetOpen(player), 1)
	Harness.equal(transport.commands[2].command.kind, "update")
	Harness.equal(transport.commands[2].command.payload.step, 2)
end)

H:test("PR-17 singleton = false empilha instancias", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	svc:RegisterScreen({ id = "Popup", singleton = false })
	local player = Harness.player(1)
	Harness.truthy(svc:Open(player, "Popup", { n = 1 }))
	Harness.truthy(svc:Open(player, "Popup", { n = 2 }))
	Harness.equal(#transport.commands, 2)
	Harness.equal(transport.commands[1].command.kind, "open")
	Harness.equal(transport.commands[2].command.kind, "open", "nao vira update")
	Harness.equal(#svc:GetOpen(player), 1, "uma tela no catalogo")
	Harness.truthy(svc:Close(player, "Popup"))
	Harness.equal(#transport.commands, 4, "um close por instancia")
	Harness.falsy(svc:IsOpen(player, "Popup"))
end)

H:test("UI-E Update exige tela aberta", function()
	local svc = newService()
	svc:RegisterScreen({ id = "Shop" })
	local player = Harness.player(1)
	local ok, code = svc:Update(player, "Shop", { x = 1 })
	Harness.falsy(ok)
	Harness.equal(code, "NOT_OPEN")
	svc:Open(player, "Shop", { a = 1 })
	Harness.truthy(svc:Update(player, "Shop", { b = 2 }))
end)

H:test("UI-F Close, CloseAll e Release", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	svc:RegisterScreen({ id = "A" })
	svc:RegisterScreen({ id = "B" })
	local player = Harness.player(1)
	svc:Open(player, "A")
	svc:Open(player, "B")
	Harness.truthy(svc:Close(player, "A"))
	Harness.falsy(svc:IsOpen(player, "A"))
	Harness.falsy(svc:Close(player, "A"), "fechar duas vezes")
	svc:CloseAll(player)
	Harness.equal(#svc:GetOpen(player), 0)
	svc:Open(player, "A")
	svc:Release(player)
	Harness.equal(#svc:GetOpen(player), 0)
end)

H:test("PR-17 HandleDeath e HandleTeamChange aplicam as politicas", function()
	local svc = newService()
	svc:RegisterScreen({ id = "Hud" }) -- closeOnDeath padrao = true
	svc:RegisterScreen({ id = "Map", closeOnDeath = false, closeOnTeamChange = true })
	svc:RegisterScreen({ id = "Chat", closeOnTeamChange = false })
	local player = Harness.player(1)
	svc:Open(player, "Hud")
	svc:Open(player, "Map")
	svc:Open(player, "Chat")
	Harness.equal(svc:HandleTeamChange(player), 1, "so Map fecha na troca de time")
	Harness.truthy(svc:IsOpen(player, "Chat"))
	Harness.equal(svc:HandleDeath(player), 2, "Hud e Chat fecham na morte; Map fica")
	Harness.falsy(svc:IsOpen(player, "Map"))
end)

H:test("UI-G OnAction + DispatchAction", function()
	local svc = newService()
	svc:RegisterScreen({ id = "Shop" })
	local player = Harness.player(1)
	local received = nil
	Harness.truthy(svc:OnAction("Shop", "buy", function(actor, payload)
		received = { actor = actor, payload = payload }
		return true, nil
	end))
	local ok, code = svc:OnAction("Shop", "buy", function()
		return true
	end)
	Harness.falsy(ok)
	Harness.equal(code, "DUPLICATE_ACTION")

	local notOpen, notOpenCode = svc:DispatchAction(player, "Shop", "buy", { id = 1 })
	Harness.falsy(notOpen)
	Harness.equal(notOpenCode, "NOT_OPEN")

	svc:Open(player, "Shop")
	Harness.truthy(svc:DispatchAction(player, "Shop", "buy", { id = 1 }))
	Harness.equal(received.payload.id, 1)

	local unknown, unknownCode = svc:DispatchAction(player, "Shop", "nada", {})
	Harness.falsy(unknown)
	Harness.equal(unknownCode, "UNKNOWN_ACTION")
end)

H:test("PR-17 DispatchAction valida o payloadSchema da tela", function()
	local svc = newService()
	svc:RegisterScreen({
		id = "Trade",
		payloadSchema = function(payload)
			if type(payload) == "table" and type(payload.amount) == "number" then
				return true, nil
			end
			return false, "amount obrigatorio"
		end,
	})
	local player = Harness.player(1)
	svc:OnAction("Trade", "confirm", function()
		return true
	end)
	svc:Open(player, "Trade", { amount = 1 })
	local ok, code = svc:DispatchAction(player, "Trade", "confirm", {})
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_PAYLOAD")
	Harness.truthy(svc:DispatchAction(player, "Trade", "confirm", { amount = 5 }))
end)

H:test("UI-H acao revalida permissao e isola erro do handler", function()
	local allowed = { ["shop.buy"] = true }
	local svc = newService({ permissions = newPermissions(allowed) })
	svc:RegisterScreen({ id = "Shop", permission = "shop.buy" })
	local player = Harness.player(1)
	svc:OnAction("Shop", "buy", function()
		return true
	end)
	svc:Open(player, "Shop")
	allowed["shop.buy"] = false
	local ok, code = svc:DispatchAction(player, "Shop", "buy", {})
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")

	allowed["shop.buy"] = true
	svc:OnAction("Shop", "explode", function()
		error("handler quebrou")
	end)
	local exploded, explodeCode = svc:DispatchAction(player, "Shop", "explode", {})
	Harness.falsy(exploded)
	Harness.equal(explodeCode, "HANDLER_ERROR")
end)

H:test("UI-04 rate limit de acoes", function()
	local svc = newService()
	svc:RegisterScreen({ id = "Shop", rate = { burst = 2, perSecond = 1 } })
	local player = Harness.player(1)
	svc:OnAction("Shop", "buy", function()
		return true
	end)
	svc:Open(player, "Shop")
	Harness.truthy(svc:DispatchAction(player, "Shop", "buy", {}))
	Harness.truthy(svc:DispatchAction(player, "Shop", "buy", {}))
	local ok, code = svc:DispatchAction(player, "Shop", "buy", {})
	Harness.falsy(ok)
	Harness.equal(code, "RATE_LIMITED")
end)

H:test("UI-I SetHudState exige HUD registrado", function()
	local transport = newTransport()
	local svc = newService({ transport = transport })
	local player = Harness.player(1)
	local ok, code = svc:SetHudState(player, "HUD", { hp = 10 })
	Harness.falsy(ok)
	Harness.equal(code, "UNKNOWN_HUD")
	Harness.truthy(svc:RegisterHud("HUD"))
	Harness.truthy(svc:SetHudState(player, "HUD", { hp = 10 }))
	Harness.equal(transport.commands[1].command.kind, "hud")
end)

H:test("PR-17 HUD tem rate limit proprio", function()
	local svc = newService()
	svc:RegisterHud("HUD", { rate = { burst = 2, perSecond = 1 } })
	local player = Harness.player(1)
	Harness.truthy(svc:SetHudState(player, "HUD", { hp = 1 }))
	Harness.truthy(svc:SetHudState(player, "HUD", { hp = 2 }))
	local ok, code = svc:SetHudState(player, "HUD", { hp = 3 })
	Harness.falsy(ok)
	Harness.equal(code, "RATE_LIMITED")
end)

H:test("UI-J jogador invalido", function()
	local svc = newService()
	svc:RegisterScreen({ id = "Shop" })
	local ok, code = svc:Open({ nao = "player" }, "Shop")
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
end)

H:finish()
