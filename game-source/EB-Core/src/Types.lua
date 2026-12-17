--!strict
--[[
	Types - contrato compartilhado do EB Core.

	Sem logica de jogo e sem segredo: so tipos documentados, codigos de erro
	estaveis e validadores primitivos usados pelos servicos.

	Local no jogo: ReplicatedStorage.EBCore.Types (o servidor tambem le daqui).
]]

local Types = {}

Types.Version = "0.1.0"

-- Codigos de erro estaveis (Contratos EB Core, §4.3).
Types.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	NOT_LOADED = "NOT_LOADED",
	UNKNOWN_PERMISSION = "UNKNOWN_PERMISSION",
	DENIED = "DENIED",
	GRANT_FAILED = "GRANT_FAILED",
	UNKNOWN_TEAM = "UNKNOWN_TEAM",
	INVALID_DEVICE = "INVALID_DEVICE",
	API_TIMEOUT = "API_TIMEOUT",
	API_INVALID = "API_INVALID",
	DUPLICATE = "DUPLICATE",
	ALREADY_STARTED = "ALREADY_STARTED",
	-- DataService
	ALREADY_LOADED = "ALREADY_LOADED",
	LOCKED = "LOCKED",
	STORE_UNAVAILABLE = "STORE_UNAVAILABLE",
	THROTTLED = "THROTTLED",
	QUEUED = "QUEUED",
	SAVE_FAILED = "SAVE_FAILED",
	SCHEMA_UNSUPPORTED = "SCHEMA_UNSUPPORTED",
	TIMEOUT = "TIMEOUT",
	UNKNOWN_NAMESPACE = "UNKNOWN_NAMESPACE",
	SESSION_REPLACED = "SESSION_REPLACED",
	-- EconomyService
	CAP_EXCEEDED = "CAP_EXCEEDED",
	DUPLICATE_OP = "DUPLICATE_OP",
	UNKNOWN_SOURCE = "UNKNOWN_SOURCE",
	INSUFFICIENT_FUNDS = "INSUFFICIENT_FUNDS",
	INVALID_TARGET = "INVALID_TARGET",
	RATE_LIMITED = "RATE_LIMITED",
	PENDING_RECONCILIATION = "PENDING_RECONCILIATION",
})

Types.Devices = table.freeze({ M = true, P = true, C = true })

export type Perks = {
	vip: boolean,
	doubleMoney: boolean,
	radio: boolean,
}

export type Identity = {
	userId: number,
	name: string,
	displayName: string,
	loadedAt: number,
	source: "api" | "cache" | "fallback",
	patente: string,
	division: string,
	subdivision: string,
	course: string,
	teamName: string,
	device: string?,
	groupRank: number,
	perks: Perks,
	degraded: boolean,
}

export type PermissionGrant = {
	permission: string,
	source: string,
	expiresAt: number?,
	actor: number?,
}

export type PermissionSnapshot = {
	version: number,
	role: string?,
	level: number,
	permissions: { [string]: boolean },
	grants: { PermissionGrant },
}

export type Failure = {
	code: string,
	detail: any?,
}

-- Numero finito (rejeita NaN, +inf e -inf).
function Types.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Inteiro finito (inclui negativos; o dominio decide o sinal).
function Types.isInteger(value: any): boolean
	return Types.isFiniteNumber(value) and value % 1 == 0
end

-- Copia profunda de dados JSON-like (tabelas aninhadas).
function Types.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = Types.deepCopy(child)
	end
	return copy
end

-- Congela em profundidade (imutavel para consumidores).
function Types.deepFreeze(value: any): any
	if type(value) ~= "table" then
		return value
	end
	for _, child in pairs(value) do
		Types.deepFreeze(child)
	end
	return table.freeze(value)
end

-- Copia congelada: o consumidor nunca altera o estado interno.
function Types.freezeCopy(value: any): any
	return Types.deepFreeze(Types.deepCopy(value))
end

-- String preenchida e limitada.
function Types.isBoundedString(value: any, maxLength: number): boolean
	return type(value) == "string" and #value > 0 and #value <= maxLength
end

function Types.isDevice(value: any): boolean
	return type(value) == "string" and Types.Devices[value] == true
end

-- Guarda generica de Player (Instance). Nunca lanca em ambiente sem Roblox:
-- usa typeof quando existe e cai para o formato dos jogadores de teste.
-- typeofFn e injetavel apenas em testes.
function Types.isPlayer(value: any, typeofFn: ((value: any) -> string)?): boolean
	if value == nil then
		return false
	end
	local checker = typeofFn or (getfenv(0) :: any).typeof
	if checker == nil then
		return type(value) == "table" and type((value :: any).UserId) == "number"
	end
	local ok, result = pcall(function()
		return checker(value) == "Instance" and (value :: any):IsA("Player")
	end)
	return ok and result == true
end

-- Normaliza texto vindo de API/instancia: trim, remove controle, limita.
-- Retorna nil para entrada invalida (nunca lanca).
function Types.cleanText(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$") :: string
	trimmed = string.gsub(trimmed, "%c", "")
	if trimmed == "" or #trimmed > maxLength then
		return nil
	end
	return trimmed
end

return Types
