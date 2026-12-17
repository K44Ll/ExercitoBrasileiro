-- Ambiente de teste compartilhado: EconomyService REAL + fakes do EB-Core.
-- Dependencia de leitura (nao editar): game-source/EB-Core/tests/fakes.luau e
-- game-source/EB-Core/src/EconomyService.lua. Se o EB-Core mover esses
-- arquivos, os caminhos abaixo (e o README) precisam ser atualizados.

local Fakes = require("../../../EB-Core/tests/fakes")
local EconomyService = require("../../../EB-Core/src/EconomyService")

local Env = {}
Env.__index = Env

-- Espelho por jogador (fiel ao IntValue Player.Economia.Dinheiro: um por Player).
local function playerMirror()
	local values = {}
	local mirror = {}
	function mirror:Get(player: any): number?
		return values[player.UserId]
	end
	function mirror:Set(player: any, value: number): ()
		values[player.UserId] = value
	end
	function mirror:Value(player: any): number?
		return values[player.UserId]
	end
	return mirror
end

function Env.new(options: any?): any
	options = options or {}
	local env = setmetatable({
		data = options.data or Fakes.data(),
		events = Fakes.eventSink(),
		mirror = options.mirror or playerMirror(),
		identity = Fakes.identity(),
		permission = Fakes.permission(),
		journal = if options.journal == false then nil else (options.journal or Fakes.journal()),
		clock = options.clock or Fakes.clock(1000),
		_counter = 0,
	}, Env)

	env.economy = EconomyService.new({
		Data = env.data,
		Identity = env.identity,
		Permission = env.permission,
		Events = env.events,
		Clock = env.clock.now,
		IsPlayer = Fakes.isPlayer,
		Mirror = env.mirror,
		Journal = env.journal,
		GenerateId = function(): string
			env._counter += 1
			return "op" .. env._counter
		end,
		Config = { transferCooldownSeconds = options.transferCooldown or 0 },
	})
	return env
end

-- Carrega o perfil e a carteira do jogador. Com money, faz um Credit inicial
-- (o cenario tipico: jogador já tem saldo antes da operacao testada).
function Env.addPlayer(self: any, userId: number, name: string?, money: number?): any
	local player = Fakes.player(userId, name)
	player.DisplayName = name or ("Player" .. tostring(userId))
	self.data:AwaitProfile(player)
	self.economy:AwaitWallet(player)
	if money ~= nil and money > 0 then
		local ok, code = self.economy:Credit(player, money, "Admin")
		assert(ok, "seed de saldo falhou: " .. tostring(code))
	end
	return player
end

function Env.balance(self: any, player: any): number?
	return self.economy:GetBalance(player)
end

return Env
