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
	kali: any?, -- Model/BasePart do NPC Kali (economia do heist)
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
local function findPath(root: Instance?, names: { string }): Instance?
	local node = root
	for _, name in ipairs(names) do
		if node == nil then
			return nil
		end
		node = node:FindFirstChild(name)
	end
	return node
end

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

	-- Kali fica em Workspace ou Workspace["LADO DE FORA"] (mesma busca do HeistJoalheriaV2).
	local kali: Instance? = Workspace:FindFirstChild("Kali")
	if kali == nil then
		local lado = Workspace:FindFirstChild("LADO DE FORA")
		if lado then
			kali = lado:FindFirstChild("Kali")
		end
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
			-- Extensão de cobertura (AM-32): remotes fora do guard.
			Grenade = acsEvents and acsEvents:FindFirstChild("Grenade"),
			Surrender = acsEvents and acsEvents:FindFirstChild("Surrender"),
			Drag = acsEvents and acsEvents:FindFirstChild("Drag"),
			Squad = acsEvents and acsEvents:FindFirstChild("Squad"),
			Atirar = acsEvents and acsEvents:FindFirstChild("Atirar"),
			GunStance = acsEvents and acsEvents:FindFirstChild("GunStance"),
			HeadRot = acsEvents and acsEvents:FindFirstChild("HeadRot"),
			Heist_BuyJammer = eventos and eventos:FindFirstChild("Heist_BuyJammer"),
			Heist_BuyFAL = eventos and eventos:FindFirstChild("Heist_BuyFAL"),
			Heist_SellJewels = eventos and eventos:FindFirstChild("Heist_SellJewels"),
			RadioAction = eventos and eventos:FindFirstChild("RadioAction"),
			ID = eventos and eventos:FindFirstChild("ID"),
			ArmarioEvent = eventos and eventos:FindFirstChild("ArmarioEvent"),
			MainMenuEvent = eventos and eventos:FindFirstChild("MainMenuEvent"),
			EnviarDevice = eventos and eventos:FindFirstChild("EnviarDevice"),
			Ok = eventos and eventos:FindFirstChild("Ok"),
			-- Criados em runtime: resolvidos se já existirem no boot (ver Registro de Remotes).
			SendPix = findPath(ReplicatedStorage:FindFirstChild("Knit"), { "Services", "MoneyService", "__comm__", "SendPix" }),
			PrivateCreateServer = findPath(ReplicatedStorage:FindFirstChild("PrivateServer"), { "Events", "CreateServer" }),
			PrivateJoinServer = findPath(ReplicatedStorage:FindFirstChild("PrivateServer"), { "Events", "JoinServer" }),
			RecrutamentoChatGate = ReplicatedStorage:FindFirstChild("RecrutamentoChatGate"),
		},
		workspace = Workspace,
		doorsFolder = doorsFolder,
		travelDestinations = travelDestinations,
		players = Players,
		kali = kali,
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
		kali = deps.kali,
	}
end

-- ── Contexto reutilizado pelos schemas ──────────────────────

-- Rádio: o handler só age com a licença (BoolValue "Radio") e a Tool equipada.
local function hasRadioLicense(player: Player): (boolean, string?)
	local radio = player:FindFirstChild("Radio")
	if not radio or not radio:IsA("ValueBase") then
		return false, "no-radio"
	end
	if not (radio :: any).Value then
		return false, "no-radio"
	end
	return true, nil
end

local function hasACSClient(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:FindFirstChild("ACS_Client") ~= nil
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
					local near, nearReason = ctx.near(player, character, 12) -- alinhado ao MAX_GRAB_DISTANCE do SegurarService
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

	-- ── Cobertura estendida (AM-32) ─────────────────────────────
	-- Somente registro: os handlers ainda não foram migrados para o guard.
	-- Tudo em sombra (o install força enforce = false) até playtest de
	-- tráfego legítimo. Payloads conferidos no código do handler/cliente.

	-- Economia do heist: compras/venda da Kali.
	{
		key = "economy.heistBuyJammer",
		remoteName = "Heist_BuyJammer",
		category = "Economy",
		ruleId = "REMOTE_HEIST_BUY_JAMMER",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, ctx)
			return {
				maxArgs = 0,
				args = {},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if deps.kali ~= nil then
						local near, nearReason = ctx.near(player, deps.kali, 35) -- KALI_MAX_DISTANCE
						if not near then
							return false, nearReason
						end
					end
					if player:FindFirstChildOfClass("Backpack") == nil then
						return false, "no-backpack"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "economy.heistBuyFAL",
		remoteName = "Heist_BuyFAL",
		category = "Economy",
		ruleId = "REMOTE_HEIST_BUY_FAL",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, ctx)
			return {
				maxArgs = 0,
				args = {},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if deps.kali ~= nil then
						local near, nearReason = ctx.near(player, deps.kali, 35)
						if not near then
							return false, nearReason
						end
					end
					if player:FindFirstChildOfClass("Backpack") == nil then
						return false, "no-backpack"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "economy.heistSellJewels",
		remoteName = "Heist_SellJewels",
		category = "Economy",
		ruleId = "REMOTE_HEIST_SELL_JEWELS",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(deps, ctx)
			return {
				maxArgs = 0,
				args = {},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if deps.kali ~= nil then
						local near, nearReason = ctx.near(player, deps.kali, 35)
						if not near then
							return false, nearReason
						end
					end
					local jewels = player:GetAttribute("Joias")
					if type(jewels) ~= "number" or jewels <= 0 then
						return false, "no-jewels"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "economy.sendPix",
		remoteName = "SendPix",
		category = "Economy",
		ruleId = "REMOTE_SENDPIX_SCHEMA",
		rate = { burst = 5, perSecond = 0.5 },
		build = function(_deps, _ctx)
			return {
				args = {
					V.string(50), -- Name/DisplayName do destino (TextSafety valida de novo)
					V.number(1, 2147483647), -- valor > 0; saldo e destino ficam no handler
				},
				context = function(player, args)
					local eco = player:FindFirstChild("Economia")
					local money = eco and eco:FindFirstChild("Dinheiro")
					if not money then
						return false, "no-economy"
					end
					if money.Value < args[2] then
						return false, "saldo"
					end
					return true
				end,
			}
		end,
	},
	-- Rádio (RadioAction e o remote legado ID).
	{
		key = "world.radioAction",
		remoteName = "RadioAction",
		category = "World",
		ruleId = "REMOTE_RADIO_SCHEMA",
		rate = { burst = 10, perSecond = 2 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 2,
				args = {
					V.enumOf({ Play = true, Pause = true, Volume = true, Speed = true, Show = true, Hide = true }),
					V.optional(V.oneOf(V.integer(0, 1e9), V.string(20, "^%d+$"))),
				},
				context = function(player, _args)
					local ok, reason = hasRadioLicense(player)
					if not ok then
						return false, reason
					end
					return true
				end,
			}
		end,
	},
	{
		key = "world.radioId",
		remoteName = "ID",
		category = "World",
		ruleId = "REMOTE_RADIO_ID_SCHEMA",
		rate = { burst = 3, perSecond = 0.5 },
		build = function(_deps, _ctx)
			return {
				args = { V.oneOf(V.integer(0, 1e9), V.string(20, "^%d+$")) },
				context = function(player, _args)
					local ok, reason = hasRadioLicense(player)
					if not ok then
						return false, reason
					end
					return true
				end,
			}
		end,
	},
	-- Armário: ação fechada + nome do acessório.
	{
		key = "world.armario",
		remoteName = "ArmarioEvent",
		category = "World",
		ruleId = "REMOTE_ARMARIO_SCHEMA",
		rate = { burst = 3, perSecond = 2 },
		build = function(_deps, ctx)
			return {
				maxArgs = 2,
				args = {
					V.enumOf({ Equip = true, Add = true, Sync = true }),
					V.optional(V.string(128)), -- nome do acessório, resolvido no handler
				},
				context = function(player, args)
					if args[1] == "Sync" then
						return true
					end
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if args[2] == nil then
						return false, "missing-item"
					end
					return true
				end,
			}
		end,
	},
	-- Menu: força respawn (1x por sessão + debounce no handler).
	{
		key = "world.mainMenu",
		remoteName = "MainMenuEvent",
		category = "Remote",
		ruleId = "REMOTE_MAINMENU_SCHEMA",
		rate = { burst = 1, perSecond = 0.2 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 1,
				args = { V.enumOf({ Play = true }) },
				-- Sem contexto de personagem: o menu roda ANTES do LoadCharacter.
			}
		end,
	},
	{
		key = "world.enviarDevice",
		remoteName = "EnviarDevice",
		category = "Remote",
		ruleId = "REMOTE_DEVICE_SCHEMA",
		rate = { burst = 1, perSecond = 0.1 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 1,
				args = { V.enumOf({ M = true, P = true, C = true }) },
			}
		end,
	},
	-- Servidor privado: remotes criados em runtime pelo PrivateServerService.
	{
		key = "world.privateCreate",
		remoteName = "PrivateCreateServer",
		category = "World",
		ruleId = "REMOTE_PRIVATE_CREATE_SCHEMA",
		rate = { burst = 2, perSecond = 0.2 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 1,
				args = { V.optional(V.boundedTable(8, 2)) }, -- trainingInfo { type = ... }
				context = function(_player, args)
					local info = args[1]
					if info ~= nil and type(info.type) ~= "string" then
						return false, "training-type"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "world.privateJoin",
		remoteName = "PrivateJoinServer",
		category = "World",
		ruleId = "REMOTE_PRIVATE_JOIN_SCHEMA",
		rate = { burst = 2, perSecond = 0.2 },
		build = function(_deps, _ctx)
			return {
				args = { V.string(64) }, -- código cru; o handler normaliza e limita a 20
			}
		end,
	},
	-- Recrutamento: RF do chat de instrução (falas canônicas).
	{
		key = "world.recruitmentChat",
		remoteName = "RecrutamentoChatGate",
		category = "World",
		ruleId = "REMOTE_RECRUITMENT_CHAT_SCHEMA",
		rate = { burst = 2, perSecond = 0.1 },
		build = function(_deps, ctx)
			return {
				args = {
					V.integer(1, 70), -- índice da fala
					V.string(1024), -- conteúdo; o handler exige igualdade com a fala canônica
				},
				context = function(player, _args)
					local hasTool = ctx.hasTool(player, "Recrutamento")
					if not hasTool then
						return false, "no-tool"
					end
					return true
				end,
			}
		end,
	},
	-- Sinal CDA (Eventos.Ok): sem argumentos; o handler só registra.
	{
		key = "remote.cdaSignal",
		remoteName = "Ok",
		category = "Remote",
		ruleId = "REMOTE_CDA_SIGNAL_SCHEMA",
		rate = { burst = 1, perSecond = 0.1 },
		build = function(_deps, _ctx)
			return {
				maxArgs = 0,
				args = {},
			}
		end,
	},
	-- Relays/granadas do ACS ainda fora do guard.
	{
		key = "acs.grenade",
		remoteName = "Grenade",
		category = "Combat",
		ruleId = "REMOTE_GRENADE_SCHEMA",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(_deps, ctx)
			return {
				args = {
					V.toolOwned(), -- granada equipada
					V.boundedTable(96, 4), -- WeaponData (forma)
					V.cframe(50), -- CFrame da câmera: perto do jogador
					V.unitVector(0.1), -- LookVector do arremesso
					V.number(0, 150), -- Power do cliente (cicla 50/100/150)
					V.string(64), -- código ACS
				},
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					local near, nearReason = ctx.near(player, args[3].Position, 50)
					if not near then
						return false, nearReason
					end
					local data = args[2]
					if type(data) ~= "table" or data.Type ~= "Grenade" or type(data.gunName) ~= "string" then
						return false, "not-grenade"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.surrender",
		remoteName = "Surrender",
		category = "Combat",
		ruleId = "REMOTE_SURRENDER_SCHEMA",
		rate = { burst = 2, perSecond = 0.5 },
		build = function(_deps, ctx)
			return {
				maxArgs = 1,
				args = { V.optional(V.player()) }, -- o handler só aceita nil ou o próprio jogador
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "acs.drag",
		remoteName = "Drag",
		category = "Combat",
		ruleId = "REMOTE_DRAG_SCHEMA",
		rate = { burst = 4, perSecond = 1 },
		build = function(_deps, ctx)
			return {
				maxArgs = 1,
				args = { V.optional(V.player()) },
				context = function(player, args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if not hasACSClient(player) then
						return false, "no-acs"
					end
					local victim = args[1]
					if victim ~= nil then
						if victim == player then
							return false, "self"
						end
						if victim.Character == nil then
							return false, "target-no-character"
						end
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.squad",
		remoteName = "Squad",
		category = "Combat",
		ruleId = "REMOTE_SQUAD_SCHEMA",
		rate = { burst = 6, perSecond = 1 },
		build = function(_deps, ctx)
			return {
				maxArgs = 2,
				args = {
					V.enumOf({ Alpha = true, Bravo = true, Charlie = true, Delta = true, [""] = true }),
					V.optional(V.color3()), -- ignorado pelo servidor: a cor vem do nome
				},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if not hasACSClient(player) then
						return false, "no-acs"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.atirar",
		remoteName = "Atirar",
		category = "Combat",
		ruleId = "REMOTE_ATIRAR_SCHEMA",
		rate = { burst = 40, perSecond = 20 }, -- mesmo teto do allowRelay no handler
		build = function(_deps, ctx)
			return {
				args = {
					V.toolOwned(), -- arma equipada
					V.optional(V.boolean()), -- supressor
					V.optional(V.boolean()), -- flash hider
				},
				context = function(player, _args)
					return ctx.alive(player)
				end,
			}
		end,
	},
	{
		key = "acs.gunStance",
		remoteName = "GunStance",
		category = "Combat",
		ruleId = "REMOTE_GUNSTANCE_SCHEMA",
		rate = { burst = 30, perSecond = 15 }, -- mesmo teto do allowRelay no handler
		build = function(_deps, ctx)
			return {
				maxArgs = 2,
				args = {
					V.integer(-2, 3),
					V.optional(V.boundedTable(48, 2)), -- AnimData (ACS_Animations)
				},
				context = function(player, _args)
					local alive, reason = ctx.alive(player)
					if not alive then
						return false, reason
					end
					if not hasACSClient(player) then
						return false, "no-acs"
					end
					return true
				end,
			}
		end,
	},
	{
		key = "acs.headRot",
		remoteName = "HeadRot",
		category = "Combat",
		ruleId = "REMOTE_HEADROT_SCHEMA",
		rate = { burst = 10, perSecond = 5 }, -- mesmo teto do allowRelay no handler
		build = function(_deps, ctx)
			return {
				args = { V.cframe(1e5) }, -- C1 do Neck; limite generoso: não há emissor legítimo conhecido
				context = function(player, _args)
					return ctx.alive(player)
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
