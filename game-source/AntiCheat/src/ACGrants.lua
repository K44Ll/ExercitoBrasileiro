--!strict
-- ACGrants: registro central de janelas de graça, estados de movimento e
-- allowances (velocidade/pulo) por jogador. Os sistemas legítimos chamam
-- este módulo; o ACMovement consome.
--
-- Staging: game-source/AntiCheat/src/ACGrants.lua (ModuleScript de servidor).
-- Nenhuma dependência de cliente. Não decide punição.

local Players = game:GetService("Players")

local ACGrants = {}

export type GrantData = { [string]: any }

type Grant = {
	reason: string,
	expires: number,
	data: GrantData?,
}

type PlayerData = {
	grants: { Grant },
	states: { [string]: any },
	speedAllowance: number?,
	jumpAllowance: number?,
	trusted: boolean,
}

-- Motivos canônicos (evitam strings soltas espalhadas pelo jogo).
ACGrants.Reasons = table.freeze({
	Spawn = "Spawn",
	FastTravel = "ViagemRapida",
	Prison = "Prisao",
	PrisonRelease = "PrisaoLiberado",
	AdminTeleport = "AdminTeleport",
	AdminSpeed = "AdminSpeed",
	AdminJump = "AdminJump",
	Carried = "Carregado",
	Dragged = "Arrastado",
	Seat = "Sentado",
	Unseat = "AssentoLiberado",
	Impulse = "Impulso",
	Reconcile = "Reconciliacao",
}) :: { [string]: string }

local registry: { [Player]: PlayerData } = {}

local function getData(player: Player): PlayerData
	local data: PlayerData? = registry[player]
	if not data then
		data = {
			grants = {},
			states = {},
			speedAllowance = nil,
			jumpAllowance = nil,
			trusted = false,
		}
		registry[player] = data
	end
	return data
end

Players.PlayerRemoving:Connect(function(player: Player)
	registry[player] = nil
end)

-- Concede uma janela de graça. `data.destination` (Vector3) e `data.radius`
-- restringem o grant a um destino; sem destino, o grant vale em qualquer lugar.
function ACGrants.grant(player: Player, reason: string, duration: number?, data: GrantData?): ()
	if not player or not player:IsA("Player") then
		return
	end
	if typeof(reason) ~= "string" or reason == "" then
		return
	end
	local store = getData(player)
	table.insert(store.grants, {
		reason = reason,
		-- Teto duro: nenhum grant dura mais que 30 s.
		expires = os.clock() + math.clamp(duration or 2, 0, 30),
		data = data,
	})
end

-- Atalho compatível com TrustFlags.allowTeleport(player, motivo).
function ACGrants.allowTeleport(player: Player, reason: string, destination: Vector3?, radius: number?): ()
	ACGrants.grant(player, reason, 2, {
		destination = destination,
		radius = radius,
	})
end

-- Consome o primeiro grant válido para a posição final (destino dentro do raio).
-- Retorna o motivo consumido ou nil. Grants vencidos são descartados.
function ACGrants.consume(player: Player, position: Vector3): string?
	local store: PlayerData? = registry[player]
	if not store then
		return nil
	end
	local now = os.clock()
	local consumed: string? = nil
	for index = #store.grants, 1, -1 do
		local grant = store.grants[index]
		if grant.expires < now then
			table.remove(store.grants, index)
		elseif not consumed then
			local data = grant.data
			local destination = if data then data.destination else nil
			local radius = if data and typeof(data.radius) == "number" then data.radius else 40
			if destination == nil or (position - destination).Magnitude <= radius then
				consumed = grant.reason
				table.remove(store.grants, index)
			end
		end
	end
	return consumed
end

-- Descarta grants vencidos (chamado pelo loop do ACMovement).
function ACGrants.prune(): ()
	local now = os.clock()
	for _, store in registry do
		for index = #store.grants, 1, -1 do
			if store.grants[index].expires < now then
				table.remove(store.grants, index)
			end
		end
	end
end

function ACGrants.setState(player: Player, name: string, data: any?): ()
	if not player then
		return
	end
	local store = getData(player)
	store.states[name] = if data == nil then true else data
end

function ACGrants.clearState(player: Player, name: string): ()
	local store: PlayerData? = registry[player]
	if store then
		store.states[name] = nil
	end
end

function ACGrants.hasState(player: Player, name: string): boolean
	local store: PlayerData? = registry[player]
	return store ~= nil and store.states[name] ~= nil
end

function ACGrants.getState(player: Player, name: string): any
	local store: PlayerData? = registry[player]
	if not store then
		return nil
	end
	return store.states[name]
end

function ACGrants.getStateNames(player: Player): { string }
	local names: { string } = {}
	local store: PlayerData? = registry[player]
	if not store then
		return names
	end
	for name in store.states do
		table.insert(names, name)
	end
	return names
end

function ACGrants.describe(player: Player): string
	local names = ACGrants.getStateNames(player)
	if #names == 0 then
		return "Normal"
	end
	return table.concat(names, "+")
end

function ACGrants.setSpeedAllowance(player: Player, speed: number?): ()
	local store = getData(player)
	store.speedAllowance = speed
end

function ACGrants.getSpeedAllowance(player: Player): number?
	local store: PlayerData? = registry[player]
	if not store then
		return nil
	end
	return store.speedAllowance
end

function ACGrants.setJumpAllowance(player: Player, power: number?): ()
	local store = getData(player)
	store.jumpAllowance = power
end

function ACGrants.getJumpAllowance(player: Player): number?
	local store: PlayerData? = registry[player]
	if not store then
		return nil
	end
	return store.jumpAllowance
end

-- Admin/HD Admin: não mitigar movimento (teleportes e speed legítimos).
function ACGrants.setTrusted(player: Player, trusted: boolean): ()
	local store = getData(player)
	store.trusted = trusted
end

function ACGrants.isTrusted(player: Player): boolean
	local store: PlayerData? = registry[player]
	return store ~= nil and store.trusted
end

-- Limpa grants, estados e allowances de um personagem novo.
-- O flag `trusted` (admin) persiste.
function ACGrants.reset(player: Player): ()
	local store: PlayerData? = registry[player]
	if not store then
		return
	end
	store.grants = {}
	store.states = {}
	store.speedAllowance = nil
	store.jumpAllowance = nil
end

-- Remove o jogador do registro (chamado no stop do ACMovement).
function ACGrants.clear(player: Player): ()
	registry[player] = nil
end

-- ===== Atalhos para os sistemas legítimos =====

function ACGrants.spawn(player: Player): ()
	ACGrants.grant(player, ACGrants.Reasons.Spawn, 3)
end

function ACGrants.fastTravel(player: Player, destination: Vector3): ()
	ACGrants.grant(player, ACGrants.Reasons.FastTravel, 2, {
		destination = destination,
		radius = 40,
	})
end

function ACGrants.prison(player: Player, center: Vector3, radius: number?): ()
	ACGrants.setState(player, "Preso", { center = center, radius = radius or 25 })
	ACGrants.grant(player, ACGrants.Reasons.Prison, 3, {
		destination = center,
		radius = 40,
	})
end

function ACGrants.releasePrison(player: Player): ()
	ACGrants.clearState(player, "Preso")
	ACGrants.grant(player, ACGrants.Reasons.PrisonRelease, 3)
end

function ACGrants.adminTeleport(player: Player, destination: Vector3?): ()
	ACGrants.grant(player, ACGrants.Reasons.AdminTeleport, 2, {
		destination = destination,
		radius = 40,
	})
end

function ACGrants.adminSpeed(player: Player, speed: number?): ()
	ACGrants.setSpeedAllowance(player, speed)
end

function ACGrants.adminJump(player: Player, power: number?): ()
	ACGrants.setJumpAllowance(player, power)
end

function ACGrants.carried(player: Player, holder: Player): ()
	ACGrants.setState(player, ACGrants.Reasons.Carried, { holder = holder })
end

function ACGrants.dragged(player: Player, by: Player): ()
	ACGrants.setState(player, ACGrants.Reasons.Dragged, { by = by })
end

function ACGrants.releaseHold(player: Player): ()
	ACGrants.clearState(player, ACGrants.Reasons.Carried)
	ACGrants.clearState(player, ACGrants.Reasons.Dragged)
end

function ACGrants.seat(player: Player, seat: Instance?): ()
	ACGrants.setState(player, ACGrants.Reasons.Seat, {
		seat = if seat then seat:GetFullName() else nil,
	})
end

function ACGrants.unseat(player: Player): ()
	ACGrants.clearState(player, ACGrants.Reasons.Seat)
	ACGrants.grant(player, ACGrants.Reasons.Unseat, 2)
end

function ACGrants.impulse(player: Player): ()
	ACGrants.grant(player, ACGrants.Reasons.Impulse, 1)
end

return ACGrants
