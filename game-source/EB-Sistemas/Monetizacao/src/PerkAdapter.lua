--!strict
--[[
	PerkAdapter - dono unico do conjunto efetivo de perks de um jogador.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md §7.1 (perks do Identity)
	Design:   vault/14 - EB Evolution/17 - Monetizacao e Perks.md

	Integra IdentityService e MarketplaceAdapter sem confiar no cliente:
	  - posse de gamepass e consultada SEMPRE no servidor
	    (Marketplace.CheckOwnership -> MarketplaceService:UserOwnsGamePassAsync);
	  - o conjunto efetivo e a UNIAO de fontes (posse + grants), nunca um
	    contador: comprar de novo, repetir o evento ou repetir o mesmo grant
	    nao duplica o perk;
	  - falha da consulta NAO revoga perk ja verificado (stale-while-error);
	    na primeira carga, sem verificacao, o perk e falso (fail-closed);
	  - grants temporarios expiram pelo Clock injetado; grants de papel
	    (source "role:<nome>") sao concedidos/revogados pelo dono do papel
	    (PermissionService) - este modulo nao decide papel.

	Modulo puro: sem servicos do Roblox. Interfaces injetadas:
	  Marketplace : { CheckOwnership(userId, perk) -> (ok, owns, code?) }
	  ApplyPerks  : ((player, perks, detail) -> ())?   -- IdentityService:ApplyPerks no jogo
	  Clock       : () -> number (segundos)
]]

export type PerkSet = { [string]: boolean }

export type Grant = {
	perk: string,
	source: string,
	kind: string,
	expiresAt: number?,
	grantedAt: number,
}

export type Snapshot = {
	userId: number,
	perks: PerkSet,
	ownership: PerkSet,
	verified: PerkSet,
	grants: { Grant },
	stale: boolean,
	verifiedAt: number?,
}

export type Deps = {
	Marketplace: any,
	ApplyPerks: ((any, PerkSet, any) -> ())?,
	Clock: (() -> number)?,
	Logger: ((...any) -> ())?,
	Config: {
		Perks: { string }?,
		MaxGrants: number?,
	}?,
}

local DEFAULT_PERKS = table.freeze({ "vip", "doubleMoney", "radio" })
local MAX_SOURCE_LENGTH = 64
local DEFAULT_MAX_GRANTS = 32

local PerkAdapter = {}
PerkAdapter.__index = PerkAdapter

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function defaultIsPlayer(value: any): boolean
	return type(value) == "table" and type(value.UserId) == "number"
end

local function copyMap(map: PerkSet): PerkSet
	local copy = {}
	for key, value in pairs(map) do
		copy[key] = value
	end
	return copy
end

local function kindOf(source: string): string
	return string.match(source, "^([%w_%-]+):") or "manual"
end

function PerkAdapter.new(deps: Deps): any
	assert(type(deps) == "table", "[PerkAdapter] deps obrigatorio")
	assert(
		type(deps.Marketplace) == "table" and type(deps.Marketplace.CheckOwnership) == "function",
		"[PerkAdapter] Marketplace.CheckOwnership obrigatorio"
	)

	local perkList = (deps.Config and deps.Config.Perks) or DEFAULT_PERKS
	local perkSet = {}
	local names = {}
	for _, name in ipairs(perkList) do
		assert(type(name) == "string" and name ~= "", "[PerkAdapter] nome de perk invalido")
		assert(perkSet[name] == nil, "[PerkAdapter] perk duplicado: " .. name)
		perkSet[name] = true
		table.insert(names, name)
	end

	return setmetatable({
		_marketplace = deps.Marketplace,
		_applyPerks = deps.ApplyPerks,
		_clock = deps.Clock or os.clock,
		_logger = deps.Logger or print,
		_perkNames = names,
		_perkSet = perkSet,
		_maxGrants = (deps.Config and deps.Config.MaxGrants) or DEFAULT_MAX_GRANTS,
		_states = {},
	}, PerkAdapter)
end

-- ===== Estado interno =====

function PerkAdapter:_state(player: any): any?
	if not defaultIsPlayer(player) then
		return nil
	end
	local state = self._states[player]
	if state == nil then
		local ownership, verified, perks = {}, {}, {}
		for _, name in ipairs(self._perkNames) do
			ownership[name] = false
			verified[name] = false
			perks[name] = false
		end
		state = {
			player = player,
			userId = player.UserId,
			ownership = ownership,
			verified = verified,
			perks = perks,
			grants = {},
			applied = false,
			stale = false,
			verifiedAt = nil,
		}
		self._states[player] = state
	end
	return state
end

function PerkAdapter:_sweepState(state: any, now: number): number
	local kept = {}
	local removed = 0
	for _, grant in ipairs(state.grants) do
		if grant.expiresAt ~= nil and grant.expiresAt <= now then
			removed += 1
		else
			table.insert(kept, grant)
		end
	end
	state.grants = kept
	return removed
end

function PerkAdapter:_effective(state: any): PerkSet
	local perks = {}
	for _, name in ipairs(self._perkNames) do
		perks[name] = state.ownership[name] == true
	end
	for _, grant in ipairs(state.grants) do
		if self._perkSet[grant.perk] then
			perks[grant.perk] = true
		end
	end
	return perks
end

function PerkAdapter:_sources(state: any): any
	local sources = {}
	for _, name in ipairs(self._perkNames) do
		sources[name] = {}
	end
	for _, name in ipairs(self._perkNames) do
		if state.ownership[name] then
			table.insert(sources[name], { source = "gamepass", kind = "ownership", expiresAt = nil })
		end
	end
	for _, grant in ipairs(state.grants) do
		if sources[grant.perk] ~= nil then
			table.insert(sources[grant.perk], {
				source = grant.source,
				kind = grant.kind,
				expiresAt = grant.expiresAt,
			})
		end
	end
	return sources
end

-- Aplica no retrato somente quando o conjunto muda e so publica o novo estado
-- se a aplicacao funcionar (falha fica retentavel no proximo Refresh/Apply).
function PerkAdapter:_apply(state: any, reason: string, now: number): (boolean, string?)
	local effective = self:_effective(state)
	local changed = not state.applied
	if not changed then
		for name, value in pairs(effective) do
			if state.perks[name] ~= value then
				changed = true
				break
			end
		end
	end
	if not changed then
		return true, nil
	end

	if self._applyPerks ~= nil then
		local ok, err = pcall(self._applyPerks, state.player, copyMap(effective), {
			reason = reason,
			userId = state.userId,
			sources = self:_sources(state),
			at = now,
		})
		if not ok then
			self._logger("[PerkAdapter] ApplyPerks falhou: " .. tostring(err))
			return false, "APPLY_FAILED"
		end
	end

	state.perks = effective
	state.applied = true
	return true, nil
end

function PerkAdapter:_snapshot(state: any): Snapshot
	local grants = {}
	for _, grant in ipairs(state.grants) do
		table.insert(grants, {
			perk = grant.perk,
			source = grant.source,
			kind = grant.kind,
			expiresAt = grant.expiresAt,
			grantedAt = grant.grantedAt,
		})
	end
	return {
		userId = state.userId,
		perks = copyMap(state.perks),
		ownership = copyMap(state.ownership),
		verified = copyMap(state.verified),
		grants = grants,
		stale = state.stale,
		verifiedAt = state.verifiedAt,
	}
end

-- ===== API publica =====

-- Reconsulta a posse no servidor e reaplica o conjunto efetivo.
-- Retorno: (verificado, codigo?, snapshot). Falha de consulta mantem o ultimo
-- valor verificado; o snapshot informa stale = true.
function PerkAdapter:Refresh(player: any): (boolean, string?, Snapshot?)
	local state = self:_state(player)
	if state == nil then
		return false, "INVALID_ARG", nil
	end

	local now = self._clock()
	self:_sweepState(state, now)

	local allOk = true
	local firstCode: string? = nil
	for _, name in ipairs(self._perkNames) do
		local callOk, ok, owns, code = pcall(
			self._marketplace.CheckOwnership,
			self._marketplace,
			state.userId,
			name
		)
		if callOk and ok == true then
			state.ownership[name] = owns == true
			state.verified[name] = true
		else
			allOk = false
			firstCode = firstCode or (if callOk then code else "MARKETPLACE_ERROR") or "MARKETPLACE_UNAVAILABLE"
		end
	end

	state.stale = not allOk
	state.verifiedAt = now

	local applied, applyCode = self:_apply(state, "refresh", now)
	local ok = allOk and applied
	return ok, (if not allOk then firstCode else applyCode), self:_snapshot(state)
end

-- Reaplica o conjunto efetivo sem consultar a plataforma (ex.: apos mudanca de papel).
function PerkAdapter:Apply(player: any): (boolean, string?)
	local state = self:_state(player)
	if state == nil then
		return false, "INVALID_ARG"
	end
	local now = self._clock()
	self:_sweepState(state, now)
	return self:_apply(state, "apply", now)
end

-- Grant idempotente por (perk, fonte): repetir nao duplica nem estende.
-- expiresAt nil = permanente ate Revoke (papel); numero = epoch de expiracao.
function PerkAdapter:Grant(player: any, perk: string, source: string, expiresAt: number?): (boolean, string?)
	local state = self:_state(player)
	if state == nil then
		return false, "INVALID_ARG"
	end
	if not self._perkSet[perk] then
		return false, "UNKNOWN_PERK"
	end
	if type(source) ~= "string" or source == "" or #source > MAX_SOURCE_LENGTH then
		return false, "INVALID_SOURCE"
	end

	local now = self._clock()
	if expiresAt ~= nil and (not isFiniteNumber(expiresAt) or expiresAt <= now) then
		return false, "INVALID_EXPIRY"
	end

	self:_sweepState(state, now)
	for _, grant in ipairs(state.grants) do
		if grant.perk == perk and grant.source == source then
			return true, nil
		end
	end
	if #state.grants >= self._maxGrants then
		return false, "GRANT_LIMIT"
	end

	table.insert(state.grants, {
		perk = perk,
		source = source,
		kind = kindOf(source),
		expiresAt = expiresAt,
		grantedAt = now,
	})
	return self:_apply(state, "grant", now)
end

function PerkAdapter:Revoke(player: any, perk: string, source: string): (boolean, string?)
	local state = self:_state(player)
	if state == nil then
		return false, "INVALID_ARG"
	end
	if not self._perkSet[perk] then
		return false, "UNKNOWN_PERK"
	end
	local now = self._clock()
	self:_sweepState(state, now)
	for index, grant in ipairs(state.grants) do
		if grant.perk == perk and grant.source == source then
			table.remove(state.grants, index)
			return self:_apply(state, "revoke", now)
		end
	end
	return false, "NOT_GRANTED"
end

-- Remove grants expirados de todos os jogadores. Retorna quantos saiu.
function PerkAdapter:Sweep(): number
	local now = self._clock()
	local removed = 0
	for _, state in pairs(self._states) do
		local count = self:_sweepState(state, now)
		if count > 0 then
			removed += count
			self:_apply(state, "expired", now)
		end
	end
	return removed
end

-- Consulta: conjunto efetivo publicado (nunca erro por ausencia).
function PerkAdapter:GetPerks(player: any): PerkSet
	local state = self._states[player]
	local perks = {}
	for _, name in ipairs(self._perkNames) do
		perks[name] = state ~= nil and state.perks[name] == true
	end
	return perks
end

function PerkAdapter:GetSnapshot(player: any): Snapshot?
	local state = self._states[player]
	if state == nil then
		return nil
	end
	return self:_snapshot(state)
end

function PerkAdapter:Release(player: any): ()
	self._states[player] = nil
end

return PerkAdapter
