-- Testes de ACValidate (datatypes reais via @lune/roblox) e ACRemoteRegistry.
-- Nao substitui os testes de ACValidate/ACRemoteGuard ja existentes.
local Harness = require("./harness")
local Sandbox = require("./sandbox")
local roblox = require("@lune/roblox")

local gameMock = {
	GetService = function(_self, name)
		if name == "Players" then
			return { GetPlayers = function()
				return {}
			end }
		end
		return {}
	end,
}

local ACRateLimiter = Sandbox.load("src/ACRateLimiter.lua", { typeof = Sandbox.typeofWithMocks })

local ACRemoteGuard = Sandbox.load("src/ACRemoteGuard.lua", {
	typeof = Sandbox.typeofWithMocks,
	game = gameMock,
	script = { Parent = { ACRateLimiter = ACRateLimiter } },
	require = function(_target)
		return ACRateLimiter
	end,
})

local ACValidate = Sandbox.load("src/ACValidate.lua", { game = gameMock })

local ACRemoteRegistry = Sandbox.load("src/ACRemoteRegistry.lua", {
	script = { Parent = { ACValidate = ACValidate } },
	require = function(_target)
		return ACValidate
	end,
	Enum = roblox.Enum, -- HitEffect valida Enum.Material na construção
})

local H = Harness.new("ACReg")

-- ── ACValidate com datatypes reais ──────────────────────────

H:test("REG-01 Vector3 valido", function()
	local ok, result = ACValidate.vector3(10)(roblox.Vector3.new(1, 2, 3))
	Harness.equal(ok, true)
	Harness.equal(result, roblox.Vector3.new(1, 2, 3))
end)

H:test("REG-02 Vector3 NaN", function()
	local ok, reason = ACValidate.vector3(10)(roblox.Vector3.new(0 / 0, 0, 0))
	Harness.equal(ok, false)
	Harness.equal(reason, "Vector3 nao finito")
end)

H:test("REG-03 Vector3 grande", function()
	local ok, reason = ACValidate.vector3(10)(roblox.Vector3.new(20, 0, 0))
	Harness.equal(ok, false)
	Harness.equal(reason, "Vector3 grande demais")
end)

H:test("REG-04 CFrame valido", function()
	local ok = ACValidate.cframe(10)(roblox.CFrame.new(1, 2, 3))
	Harness.equal(ok, true)
end)

H:test("REG-05 CFrame longe", function()
	local ok, reason = ACValidate.cframe(10)(roblox.CFrame.new(100, 0, 0))
	Harness.equal(ok, false)
	Harness.equal(reason, "CFrame longe demais")
end)

H:test("REG-06 Color3 valido", function()
	local ok = ACValidate.color3()(roblox.Color3.new(0.5, 0.5, 0.5))
	Harness.equal(ok, true)
end)

H:test("REG-07 EnumItem esperado", function()
	local ok = ACValidate.enumItem(roblox.Enum.Material)(roblox.Enum.Material.Plastic)
	Harness.equal(ok, true)
end)

H:test("REG-08 EnumItem de outro Enum", function()
	local ok, reason = ACValidate.enumItem(roblox.Enum.Material)(roblox.Enum.PartType.Ball)
	Harness.equal(ok, false)
	Harness.equal(reason, "enum inesperado")
end)

H:test("REG-09 Instance real", function()
	local folder = roblox.Instance.new("Folder")
	Harness.equal(ACValidate.instanceOf("Folder")(folder), true)
	local ok, reason = ACValidate.instanceOf("Model")(folder)
	Harness.equal(ok, false)
	Harness.equal(reason, "classe inesperada")
end)

-- ── ACRemoteRegistry ────────────────────────────────────────

local function newFakeGuard()
	local registered = {}
	local guard = {
		Context = ACRemoteGuard.Context,
		register = function(_self, name, schema)
			registered[name] = schema
			return {
				name = name,
				wrap = function(handler)
					return handler
				end,
				attach = function()
					return nil
				end,
				setEnforce = function() end,
			}
		end,
	}
	return guard, registered
end

local function fullDeps()
	local remotes = {}
	for _, definition in ipairs(ACRemoteRegistry.definitions) do
		remotes[definition.remoteName] = {} -- o registry repassa ao guard; o fake aceita
	end
	return {
		remotes = remotes,
		workspace = roblox.Instance.new("Folder"),
		travelDestinations = { DestinoA = roblox.Instance.new("Folder") },
	}
end

H:test("REG-10 registra todos os schemas", function()
	local guard, registered = newFakeGuard()
	local report = ACRemoteRegistry.install(guard, fullDeps())
	Harness.equal(report.skippedCount, 0)
	Harness.equal(#report.registered, #ACRemoteRegistry.definitions)
	for _, definition in ipairs(ACRemoteRegistry.definitions) do
		Harness.truthy(registered[definition.key], "registrado: " .. definition.key)
		Harness.truthy(report.registrations[definition.key], "registration: " .. definition.key)
	end
end)

H:test("REG-11 nenhum registro liga enforcement", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	for name, schema in pairs(registered) do
		Harness.equal(schema.enforce, false, "enforce de " .. name)
	end
end)

H:test("REG-12 Damage tem schema completo", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local damage = registered["acs.damage"]
	Harness.equal(damage.maxArgs, 9)
	Harness.equal(damage.rate.burst, 12)
	Harness.equal(#damage.args, 9)
end)

H:test("REG-13 Torre rejeita duracao fora da faixa", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local schema = registered["world.torre"]
	Harness.equal(schema.args[1]("Start"), true)
	Harness.equal(schema.args[1]("Stop"), false)
	Harness.equal(schema.args[2](10), true)
	Harness.equal(schema.args[2](5.5), false)
	Harness.equal(schema.args[2](301), false)
end)

H:test("REG-14 Refil e honeypot", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local player = Sandbox.fakePlayer(1)
	local ok, reason = registered["acs.refil"].context(player, { n = 0 })
	Harness.equal(ok, false)
	Harness.equal(reason, "honeypot")
end)

H:test("REG-15 contexto de Damage exige personagem", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local player = Sandbox.fakePlayer(1)
	local ok, reason = registered["acs.damage"].context(player, { n = 9 })
	Harness.equal(ok, false)
	Harness.equal(reason, "dead")
end)

H:test("REG-16 remote ausente e ignorado", function()
	local guard = newFakeGuard()
	local report = ACRemoteRegistry.install(guard, { remotes = { Damage = {} } })
	Harness.equal(report.skippedCount, #ACRemoteRegistry.definitions - 1)
	Harness.contains(report.skipped["acs.doorEvent"], "remote ausente")
end)

H:test("REG-17 erro do guard nao interrompe os outros", function()
	local count = 0
	local guard = {
		Context = ACRemoteGuard.Context,
		register = function(_self, _name, _schema)
			count += 1
			error("boom")
		end,
	}
	local report = ACRemoteRegistry.install(guard, fullDeps())
	Harness.equal(report.skippedCount, #ACRemoteRegistry.definitions)
	Harness.contains(report.skipped["acs.damage"], "boom")
	Harness.equal(count, #ACRemoteRegistry.definitions)
end)

H:test("REG-18 ACRuntime publica, resolve e faz bind", function()
	local ACRuntime = Sandbox.load("src/ACRuntime.lua", { typeof = Sandbox.typeofWithMocks })
	local calls = {}
	-- Registration usa API DOT (sem self), como o ACRemoteGuard devolve.
	local registration = {
		wrap = function(handler)
			calls.wrap = handler
		end,
		attach = function()
			calls.attach = true
		end,
		setEnforce = function(enabled)
			calls.enforce = enabled
		end,
	}
	ACRuntime.publish({}, { ["world.torre"] = registration })
	Harness.equal(ACRuntime.getRegistration("world.torre"), registration)
	Harness.equal(ACRuntime.isEnforced("world.torre"), true)
	Harness.equal(ACRuntime.isEnforced("acs.damage"), false)

	local connected = nil
	local remote = {
		__mockInstance = true,
		IsA = function(_self, className)
			return className == "RemoteEvent"
		end,
		OnServerEvent = {
			Connect = function(_self, handler)
				connected = handler
			end,
		},
	}
	local handler = function() end
	ACRuntime.bindEvent("world.torre", remote, handler)
	Harness.equal(calls.wrap, handler)
	Harness.equal(calls.attach, true)
	Harness.equal(calls.enforce, true)
	Harness.equal(connected, nil, "o guard e o dono da conexao")
end)

H:test("REG-19 ACRuntime reconecta o handler se o wrap falhar", function()
	local ACRuntime = Sandbox.load("src/ACRuntime.lua", { typeof = Sandbox.typeofWithMocks })
	ACRuntime.publish({}, {
		["acs.damage"] = {
			wrap = function()
				error("boom")
			end,
			attach = function() end,
			setEnforce = function() end,
		},
	})
	local connected = nil
	local remote = {
		__mockInstance = true,
		IsA = function(_self, className)
			return className == "RemoteEvent"
		end,
		OnServerEvent = {
			Connect = function(_self, handler)
				connected = handler
			end,
		},
	}
	local handler = function() end
	ACRuntime.bindEvent("acs.damage", remote, handler)
	Harness.equal(connected, handler, "fallback deve reconectar o handler original")
	Harness.equal(#ACRuntime.getFailures(), 1)
	Harness.contains(ACRuntime.getFailures()[1].reason, "boom")
end)

H:test("REG-20 ACRuntime faz fallback de RemoteFunction", function()
	local ACRuntime = Sandbox.load("src/ACRuntime.lua", { typeof = Sandbox.typeofWithMocks })
	ACRuntime.publish({}, {
		["acs.damage"] = {
			wrap = function()
				error("boom")
			end,
			attach = function() end,
			setEnforce = function() end,
		},
	})
	local remote = {
		__mockInstance = true,
		IsA = function(_self, className)
			return className == "RemoteFunction"
		end,
	}
	local handler = function() end
	ACRuntime.bindFunction("acs.damage", remote, handler)
	Harness.equal(remote.OnServerInvoke, handler)
end)

local function realisticWeaponData()
	local t = {}
	for i = 1, 61 do
		t["campo" .. i] = i
	end
	t.camRecoil = { camRecoilUp = { 12, 15 }, camRecoilTilt = { 10, 15 } }
	t.gunRecoil = { gunRecoilUp = { 20, 25 } }
	t.FireModes = { Semi = true, Auto = true }
	t.TracerColor = roblox.Color3.new(1, 1, 1)
	return t
end

local function realisticModTable()
	return {
		camRecoilMod = { RecoilTilt = 1, RecoilUp = 1, RecoilLeft = 1, RecoilRight = 1 },
		gunRecoilMod = { RecoilUp = 1, RecoilTilt = 1, RecoilLeft = 1, RecoilRight = 1 },
		ZoomValue = 70, Zoom2Value = 70, AimRM = 1, SpreadRM = 1, DamageMod = 1, minDamageMod = 1,
		MinRecoilPower = 1, MaxRecoilPower = 1, RecoilPowerStepAmount = 1,
		MinSpread = 1, MaxSpread = 1, AimInaccuracyStepAmount = 1, AimInaccuracyDecrease = 1,
		WalkMult = 1, adsTime = 1, MuzzleVelocity = 1,
	}
end

local function realisticAnim()
	local t = {}
	for i = 1, 29 do
		t["campo" .. i] = 1
	end
	t.SV_RightArmPos = roblox.CFrame.new()
	t.SV_LeftArmPos = roblox.CFrame.new()
	t.SV_GunPos = roblox.CFrame.new()
	return t
end

H:test("REG-21 payloads reais do ACS passam nos limites calibrados", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local weapon = realisticWeaponData()
	local mods = realisticModTable()

	Harness.equal(registered["acs.damage"].args[5](weapon), true, "Damage WeaponData")
	Harness.equal(registered["acs.damage"].args[6](mods), true, "Damage ModTable")
	Harness.equal(registered["acs.equip"].args[3](weapon), true, "Equip Settings")
	Harness.equal(registered["acs.equip"].args[4](realisticAnim()), true, "Equip Anim")
	Harness.equal(registered["acs.hitEffect"].args[5](weapon), true, "HitEffect Settings")
	Harness.equal(registered["acs.serverBullet"].args[3](weapon), true, "ServerBullet WeaponData")
	Harness.equal(registered["acs.serverBullet"].args[4](mods), true, "ServerBullet ModTable")
end)

H:test("REG-22 limites continuam rejeitando abuso", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local weaponValidator = registered["acs.hitEffect"].args[5]

	local deep = { a = { b = { c = { d = { e = 1 } } } } }
	Harness.equal(weaponValidator(deep), false, "profundidade 5")

	local huge = {}
	for i = 1, 10000 do
		huge["k" .. i] = i
	end
	Harness.equal(weaponValidator(huge), false, "10k chaves")

	Harness.equal(weaponValidator({ a = function() end }), false, "funcao")
	Harness.equal(weaponValidator(setmetatable({}, {})), false, "metatable")
end)

H:test("REG-23 enforcement promovido por evidencia", function()
	local ACRuntime = Sandbox.load("src/ACRuntime.lua", {})
	for _, key in { "acs.equip", "acs.hitEffect", "acs.serverBullet", "world.torre", "acs.stance" } do
		Harness.equal(ACRuntime.isEnforced(key), true, key)
	end
	for _, key in { "acs.damage", "acs.doorEvent", "world.segurar", "remote.loadingFinished" } do
		Harness.equal(ACRuntime.isEnforced(key), false, key)
	end
end)

-- ── Cobertura estendida (AM-32) ─────────────────────────────

local EXTENDED_KEYS = {
	"economy.heistBuyJammer", "economy.heistBuyFAL", "economy.heistSellJewels", "economy.sendPix",
	"world.radioAction", "world.radioId", "world.armario", "world.mainMenu", "world.enviarDevice",
	"world.privateCreate", "world.privateJoin", "world.recruitmentChat", "remote.cdaSignal",
	"acs.grenade", "acs.surrender", "acs.drag", "acs.squad", "acs.atirar", "acs.gunStance", "acs.headRot",
}

H:test("REG-24 cobertura estendida registrada com rate e arity coerentes", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	for _, key in ipairs(EXTENDED_KEYS) do
		local schema = registered[key]
		Harness.truthy(schema, "registrado: " .. key)
		Harness.equal(schema.enforce, false, "sombra: " .. key)
		Harness.truthy(schema.rate.burst > 0 and schema.rate.perSecond > 0, "rate: " .. key)
		local maxArgs = schema.maxArgs or #schema.args
		Harness.truthy(maxArgs >= #schema.args, "maxArgs >= args: " .. key)
	end
	Harness.equal(#ACRemoteRegistry.definitions, 36)
end)

H:test("REG-25 Grenade rejeita CFrame longe, direcao nao unitaria e Power fora da faixa", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local schema = registered["acs.grenade"]
	Harness.equal(schema.args[3](roblox.CFrame.new(10, 0, 0)), true, "CFrame perto")
	Harness.equal(schema.args[3](roblox.CFrame.new(100, 0, 0)), false, "CFrame longe")
	Harness.equal(schema.args[4](roblox.Vector3.new(0, 0, 1)), true, "LookVector unitario")
	Harness.equal(schema.args[4](roblox.Vector3.new(0, 0, 2)), false, "LookVector nao unitario")
	Harness.equal(schema.args[5](150), true, "Power 150")
	Harness.equal(schema.args[5](151), false, "Power 151")
	Harness.equal(schema.args[5](0 / 0), false, "Power NaN")
end)

H:test("REG-26 SendPix rejeita NaN, infinito, valor fora da faixa e nome longo", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local amount = registered["economy.sendPix"].args[2]
	local name = registered["economy.sendPix"].args[1]
	Harness.equal(amount(100), true)
	Harness.equal(amount(2147483647), true)
	Harness.equal(amount(0 / 0), false, "NaN")
	Harness.equal(amount(math.huge), false, "inf")
	Harness.equal(amount(-1), false, "negativo")
	Harness.equal(amount(2147483648), false, "acima do teto")
	Harness.equal(name(("a"):rep(50)), true)
	Harness.equal(name(("a"):rep(51)), false)
end)

H:test("REG-27 RadioAction aceita acoes reais e rejeita acao desconhecida", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local action = registered["world.radioAction"].args[1]
	local value = registered["world.radioAction"].args[2]
	for _, real in { "Play", "Pause", "Volume", "Speed", "Show", "Hide" } do
		Harness.equal(action(real), true, real)
	end
	Harness.equal(action("Explode"), false)
	Harness.equal(value(2), true)
	Harness.equal(value("123456"), true)
	Harness.equal(value("abc"), false)
	Harness.equal(value(1.5), false, "id fracionario")
	Harness.equal(value(nil), true, "opcional")
end)

H:test("REG-28 Squad aceita os nomes do HUD e rejeita time inexistente", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local squad = registered["acs.squad"].args[1]
	for _, real in { "Alpha", "Bravo", "Charlie", "Delta", "" } do
		Harness.equal(squad(real), true, "[" .. real .. "]")
	end
	Harness.equal(squad("Echo"), false)
	Harness.equal(registered["acs.squad"].args[2](roblox.Color3.new(1, 0, 0)), true)
	Harness.equal(registered["acs.squad"].args[2]("vermelho"), false)
end)

H:test("REG-29 Armario so aceita acoes conhecidas", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local action = registered["world.armario"].args[1]
	for _, real in { "Equip", "Add", "Sync" } do
		Harness.equal(action(real), true, real)
	end
	Harness.equal(action("Remove"), false)
	Harness.equal(registered["world.armario"].args[2]("Acessorio"), true)
	Harness.equal(registered["world.armario"].args[2](123), false)
end)

H:test("REG-30 Recrutamento limita indice e tamanho da fala", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local index = registered["world.recruitmentChat"].args[1]
	local msg = registered["world.recruitmentChat"].args[2]
	Harness.equal(index(1), true)
	Harness.equal(index(70), true)
	Harness.equal(index(0), false)
	Harness.equal(index(71), false)
	Harness.equal(index(1.5), false)
	Harness.equal(msg(("a"):rep(1024)), true)
	Harness.equal(msg(("a"):rep(1025)), false)
end)

H:test("REG-31 CreateServer valida trainingInfo", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local schema = registered["world.privateCreate"]
	Harness.equal(schema.args[1](nil), true, "nil")
	Harness.equal(schema.args[1]({ type = "Treinamento" }), true)
	Harness.equal(schema.args[1]({ type = { 1 } }), true, "forma limitada; contexto decide")
	Harness.equal(schema.context(nil, { nil }), true)
	Harness.equal(schema.context(nil, { { type = "Treinamento" } }), true)
	Harness.equal(schema.context(nil, { { type = { 1 } } }), false, "tipo tabela")
	Harness.equal(schema.context(nil, { { outro = 1 } }), false, "sem type")
end)

H:test("REG-32 Surrender/Drag aceitam nil e rejeitam tipos errados", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	for _, key in { "acs.surrender", "acs.drag" } do
		local validator = registered[key].args[1]
		Harness.equal(validator(nil), true, key .. " nil")
		Harness.equal(validator("player"), false, key .. " string")
		Harness.equal(validator(123), false, key .. " number")
	end
end)

H:test("REG-33 MainMenu e EnviarDevice usam enums fechados", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	Harness.equal(registered["world.mainMenu"].args[1]("Play"), true)
	Harness.equal(registered["world.mainMenu"].args[1]("Stop"), false)
	for _, real in { "M", "P", "C" } do
		Harness.equal(registered["world.enviarDevice"].args[1](real), true, real)
	end
	Harness.equal(registered["world.enviarDevice"].args[1]("X"), false)
end)

H:test("REG-34 relays ACS mantem os tetos do handler", function()
	local guard, registered = newFakeGuard()
	ACRemoteRegistry.install(guard, fullDeps())
	local expected = {
		["acs.atirar"] = { burst = 40, perSecond = 20 },
		["acs.gunStance"] = { burst = 30, perSecond = 15 },
		["acs.headRot"] = { burst = 10, perSecond = 5 },
	}
	for key, rate in pairs(expected) do
		Harness.equal(registered[key].rate.burst, rate.burst, key)
		Harness.equal(registered[key].rate.perSecond, rate.perSecond, key)
	end
	Harness.equal(registered["acs.gunStance"].args[1](3), true)
	Harness.equal(registered["acs.gunStance"].args[1](4), false)
	Harness.equal(registered["acs.gunStance"].args[1](-3), false)
end)

H:finish()
