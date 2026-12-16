--!strict
--[[
	ACRemoteRegistry - schemas dos remotes reais do jogo.

	install(guard, deps?) -> Report

	- Apenas REGISTRA os schemas no ACRemoteGuard. Não liga enforcement
	  (força enforce = false em todo registro) e não conecta handlers.
	  A interceptação real acontece quando cada sistema migrar o seu
	  handler para o guard (reg:wrap + attach), documentado em
	  docs/Registro-de-Remotes.md.
	- deps é injetável para testes em Lune; sem deps, resolve do DataModel.
	- Requer ACRemoteGuard carregado antes (usa guard.Context).
]]

local ACValidate = require(script.Parent.ACValidate)

local V = ACValidate

type Rate = { burst: number, perSecond: number }

type HeistState = {
	isRobber: ((Player) -> boolean)?,
	isRobberyActive: (() -> boolean)?,
}

type Deps = {
	remotes: { [string]: any }?,
	workspace: any?,
	doorsFolder: any?,
	travelDestinations: { [string]: any }?,
	players: any?,
	heist: HeistState?,
	hasBreachTool: ((Player) -> boolean)?,
}

type BuiltSchema = {
	args: { any },
	maxArgs: number?,
	context: ((Player, { [number]: any }) -> (boolean, string?))?,
}

type Definition = {
	key: string,
	remoteName: string,
	category: string,
	ruleId: string,
	rate: Rate,
	build: (deps: Deps, ctx: any) -> BuiltSchema,
}

type Report = {
	registered: { string },
	skipped: { [string]: string },
	skippedCount: number,
	attached: { string },
	registrations: { [string]: any },
}

local ACRemoteRegistry = {}

-- ── Resolução de dependências ───────────────────────────────

-- Só é chamada fora de teste: usa os serviços do DataModel.
local function defaultDeps(): Deps
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Workspace = game:GetService("Workspace")
	local Players = game:GetService("Players")

	local eventos = ReplicatedStorage:FindFirstChild("Eventos")
	local engine = ReplicatedStorage:FindFirstChild("ACS_Engine")
	local acsEvents = engine and engine:FindFirstChild("Events")

	local doorsFolder = nil
	local acsWorkspace = Workspace:FindFirstChild("ACS_WorkSpace")
	if acsWorkspace then
		doorsFolder = acsWorkspace:FindFirstChild("Doors")
	end

	local travelDestinations: { [string]: any } = {}
	local travelFolder = Workspace:FindFirstChild("Viagem Rapida")
	if travelFolder then
		for _, child in ipairs(travelFolder:GetChildren()) do
			if child:IsA("BasePart") then
				travelDestinations[child.Name] = child
			end
		end
	end

	return {
		remotes = {
			Damage = acsEvents and acsEvents:FindFirstChild("Damage"),
			DoorEvent = acsEvents and acsEvents:FindFirstChild("DoorEvent"),
			Equip = acsEvents and acsEvents:FindFirstChild("Equip"),
			Stance = acsEvents and acsEvents:FindFirstChild("Stance"),
			Whizz = acsEvents and acsEvents:FindFirstChild("Whizz"),
			Suppression = acsEvents and acsEvents:FindFirstChild("Suppression"),
			HitEffect = acsEvents and acsEvents:FindFirstChild("HitEffect"),
			ServerBullet = acsEvents and acsEvents:FindFirstChild("ServerBullet"),
			SVLaser = acsEvents and acsEvents:FindFirstChild("SVLaser"),
			SVFlash = acsEvents and acsEvents:FindFirstChild("SVFlash"),
			Refil = acsEvents and acsEvents:FindFirstChild("Refil"),
			Heist_HackSubmit = eventos and eventos:FindFirstChild("Heist_HackSubmit"),
			ViagemRapidaEvent = eventos and eventos:FindFirstChild("ViagemRapidaEvent"),
			SegurarEvent = eventos and eventos:FindFirstChild("SegurarEvent"),
			LoadingFinished = ReplicatedStorage:FindFirstChild("LoadingFinished"),
			TorreEvent = ReplicatedStorage:FindFirstChild("TorreEvent"),
		},
		workspace = Workspace,
		doorsFolder = doorsFolder,
		travelDestinations = travelDestinations,
		players = Players,
	}
end

local function normalizeDeps(deps: Deps?): Deps
	if deps == nil then
		return defaultDeps()
	end
	return {
		remotes = deps.remotes or {},
		workspace = deps.workspace,
		doorsFolder = deps.doorsFolder,
		travelDestinations = deps.travelDestinations,
		players = deps.players,
		heist = deps.heist,
		hasBreachTool = deps.hasBreachTool,
	}
end

-- ── Schemas ─────────────────────────────────────────────────

local Definitions: { Definition } = {
	{
		key = "acs.damage",
		remoteName = "Damage",
		category = "Combat",
		ruleId = "REMOTE_DAMAGE_SCHEMA",
		rate = { burst = 12, perSecond = 12 },
		build = function(_deps, ctx)
			return {
				maxArgs = 9,
				args = {
					V.optional(V.toolOwned()), -- arma (nil no auto-dano)
					V.optional(V.humanoid()), -- vítima
					V.optional(V.number(0, 5000)), -- distância declarada
					V.optional(V.integer(1, 3)), -- zona
					V.optional(V.boundedTable(96, 4)), -- WeaponData (só forma)
					V.optional(V.boundedTable(32, 3)), -- ModTable (só forma)
					V.optional(V.boolean()), -- flag de auto-dano
					V.optional(V.number(0, 100)), -- dano de auto-dano
					V.string(64), -- código ACS
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local victim = args[2]
					if victim ~= nil and victim.Health <= 0 then
						return false, "victim-dead"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.doorEvent",
		remoteName = "DoorEvent",
		category = "World",
		ruleId = "REMOTE_DOOR_SCHEMA",
		rate = { burst = 4, perSecond = 2 },
		build = function(deps, ctx)
			local doorValidator = if deps.doorsFolder ~= nil
				then V.instanceIn(deps.doorsFolder)
				else V.instanceOf("PVInstance")
			return {
				args = {
					doorValidator,
					V.integer(1, 4),
					V.optional(V.string(64)),
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local near, nearReason = ctx.near(player, args[1], 12)
					if not near then
						return false, nearReason
					end
					if args[2] == 4 and deps.hasBreachTool and not deps.hasBreachTool(player) then
						return false, "no-breach-tool"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "world.segurar",
		remoteName = "SegurarEvent",
		category = "World",
		ruleId = "REMOTE_GRAB_SCHEMA",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, ctx)
			return {
				args = {
					V.enumOf({ Toggle = true }),
					V.oneOf(V.player(), V.instanceOf("Model", deps.workspace)),
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local hasTool, toolReason = ctx.hasTool(player, "Segurar")
					if not hasTool then
						return false, toolReason
					end
					local target = args[2]
					local character = nil
					if typeof(target) == "Instance" and (target :: Instance):IsA("Player") then
						character = (target :: Player).Character
					elseif typeof(target) == "Instance" and (target :: Instance):IsA("Model") then
						character = target
					end
					if not character then
						return false, "target"
					end
					if character == player.Character then
						return false, "self"
					end
					if not character:FindFirstChildOfClass("Humanoid") then
						return false, "no-humanoid"
					end
					local near, nearReason = ctx.near(player, character, 8)
					if not near then
						return false, nearReason
					end
					return true
				end,
			}
		end,
	},
	{
		key = "heist.hackSubmit",
		remoteName = "Heist_HackSubmit",
		category = "World",
		ruleId = "REMOTE_HEIST_HACK_SCHEMA",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, _ctx)
			return {
				args = { V.string(32) }, -- resposta do anagrama; o servidor decide o sucesso
				context = function(player, _args)
					local heist = deps.heist
					if heist and heist.isRobber and not heist.isRobber(player) then
						return false, "not-robber"
					end
					if heist and heist.isRobberyActive and not heist.isRobberyActive() then
						return false, "no-robbery"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.equip",
		remoteName = "Equip",
		category = "Combat",
		ruleId = "REMOTE_EQUIP_SCHEMA",
		rate = { burst = 2, perSecond = 1 },
		build = function(_deps, ctx)
			return {
				args = {
					V.optional(V.toolOwned()),
					V.enumOf({ [1] = true, [2] = true }),
					V.optional(V.boundedTable(96, 4)), -- Settings (WeaponData)
					V.optional(V.boundedTable(48, 2)), -- Anim (ACS_Animations)
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local anim = args[4]
					if type(anim) == "table" then
						for _, key in { "SV_RightArmPos", "SV_LeftArmPos", "SV_GunPos" } do
							local value = anim[key]
							if value ~= nil then
								local ok = V.cframe(50)(value)
								if not ok then
									return false, "anim-" .. key
								end
							end
						end
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.stance",
		remoteName = "Stance",
		category = "Combat",
		ruleId = "REMOTE_STANCE_SCHEMA",
		rate = { burst = 8, perSecond = 4 },
		build = function(_deps, ctx)
			return {
				args = {
					V.integer(0, 2),
					V.enumOf({ [-1] = true, [0] = true, [1] = true }),
				},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local character = player.Character
					if not character or not character:FindFirstChild("ACS_Client") then
						return false, "no-acs"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.whizz",
		remoteName = "Whizz",
		category = "Combat",
		ruleId = "REMOTE_WHIZZ_SCHEMA",
		rate = { burst = 5, perSecond = 5 },
		build = function(_deps, ctx)
			return {
				args = { V.player() },
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "acs.suppression",
		remoteName = "Suppression",
		category = "Combat",
		ruleId = "REMOTE_SUPPRESSION_SCHEMA",
		rate = { burst = 5, perSecond = 5 },
		build = function(_deps, ctx)
			return {
				args = {
					V.player(),
					V.enumOf({ [1] = true }),
					V.optional(V.number(0, 1)),
					V.optional(V.number(0, 5)),
				},
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "acs.hitEffect",
		remoteName = "HitEffect",
		category = "Combat",
		ruleId = "REMOTE_HITEFFECT_SCHEMA",
		rate = { burst = 40, perSecond = 20 },
		build = function(deps, ctx)
			return {
				args = {
					V.vector3(1e5),
					V.instanceOf("BasePart", deps.workspace),
					V.unitVector(0.1),
					V.enumItem(Enum.Material),
					V.boundedTable(96, 4), -- Settings (WeaponData)
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local near, nearReason = ctx.near(player, args[1], 1000)
					if not near then
						return false, nearReason
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.serverBullet",
		remoteName = "ServerBullet",
		category = "Combat",
		ruleId = "REMOTE_SERVERBULLET_SCHEMA",
		rate = { burst = 40, perSecond = 20 },
		build = function(_deps, ctx)
			return {
				args = {
					V.vector3(1e5),
					V.unitVector(0.2),
					V.boundedTable(96, 4), -- WeaponData
					V.boundedTable(32, 3), -- ModTable (tem sub-tabelas de recoil)
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local near, nearReason = ctx.near(player, args[1], 50)
					if not near then
						return false, nearReason
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.svLaser",
		remoteName = "SVLaser",
		category = "Combat",
		ruleId = "REMOTE_SVLASER_SCHEMA",
		rate = { burst = 20, perSecond = 10 },
		build = function(_deps, ctx)
			return {
				args = {
					V.optional(V.vector3(1e5)),
					V.integer(1, 2),
					V.optional(V.color3()),
					V.boolean(),
					V.toolOwned(),
				},
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "acs.svFlash",
		remoteName = "SVFlash",
		category = "Combat",
		ruleId = "REMOTE_SVFLASH_SCHEMA",
		rate = { burst = 4, perSecond = 2 },
		build = function(_deps, ctx)
			return {
				args = { V.toolOwned(), V.boolean() },
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "world.torre",
		remoteName = "TorreEvent",
		category = "World",
		ruleId = "REMOTE_TORRE_SCHEMA",
		rate = { burst = 1, perSecond = 0.2 },
		build = function(_deps, ctx)
			return {
				args = {
					V.enumOf({ Start = true }),
					V.integer(5, 300), -- cliente legítimo usa 10..130
				},
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "world.viagemRapida",
		remoteName = "ViagemRapidaEvent",
		category = "World",
		ruleId = "REMOTE_TRAVEL_SCHEMA",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, ctx)
			return {
				args = { V.string(64) },
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if deps.travelDestinations and not deps.travelDestinations[args[1]] then
						return false, "destination"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "remote.loadingFinished",
		remoteName = "LoadingFinished",
		category = "Remote",
		ruleId = "REMOTE_LOADING_SCHEMA",
		rate = { burst = 1, perSecond = 0.2 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 0,
				args = {},
				context = function(player, _args)
					if not player.Character then
						return false, "no-character"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.refil",
		remoteName = "Refil",
		category = "Remote",
		ruleId = "REMOTE_REFIL_HONEYPOT",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 2,
				args = {
					V.optional(V.instanceOf("ValueBase")),
					V.optional(V.number(-1e12, 1e12)),
				},
				-- Nenhum cliente legítimo dispara Refil: qualquer chamada é sinal.
				context = function(_player, _args)
					return false, "honeypot"
				end,
			}
		end,
	},
}

-- ── Instalação ──────────────────────────────────────────────

function ACRemoteRegistry.install(guard: any, deps: Deps?): Report
	assert(type(guard) == "table" and type(guard.register) == "function", "ACRemoteRegistry: guard invalido")

	local ctx = guard.Context
	assert(type(ctx) == "table" and type(ctx.alive) == "function", "ACRemoteRegistry: guard sem Context")

	local resolved = normalizeDeps(deps)
	local report: Report = {
		registered = {},
		skipped = {},
		skippedCount = 0,
		attached = {},
		registrations = {},
	}

	for _, definition in ipairs(Definitions) do
		local remote = nil
		if resolved.remotes then
			remote = resolved.remotes[definition.remoteName]
		end
		if remote == nil then
			report.skipped[definition.key] = "remote ausente: " .. definition.remoteName
		else
			local built = definition.build(resolved, ctx)
			local schema = {
				remote = remote,
				args = built.args,
				maxArgs = built.maxArgs,
				context = built.context,
				rate = definition.rate,
				category = definition.category,
				ruleId = definition.ruleId,
				-- Nunca liga enforcement aqui: a Sônia controla as flags no bootstrap.
				enforce = false,
			}
			local ok, result = pcall(guard.register, guard, definition.key, schema)
			if ok then
				table.insert(report.registered, definition.key)
				report.registrations[definition.key] = result
			else
				report.skipped[definition.key] = tostring(result)
			end
		end
	end

	local skippedCount = 0
	for _ in report.skipped do
		skippedCount += 1
	end
	report.skippedCount = skippedCount

	return report
end

ACRemoteRegistry.definitions = Definitions

return ACRemoteRegistry
