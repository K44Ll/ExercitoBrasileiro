--!strict
--[[
	ACValidate - validadores puros por tipo (L1 do anti-cheat).

	Contrato de retorno (sempre dois valores):
	  sucesso: (true, valorSaneado)
	  falha:   (false, "motivo curto")

	Nenhum validador tem yield, conexão ou acesso a estado do jogo além de
	Players (para reconhecer Player de verdade). Validadores recebem um
	contexto opcional `{ player = Player?, depth = number? }` para os casos
	que dependem do dono do remote (Tool possuída, profundidade de tabela).

	Uso:
	  local V = require(script.Parent.ACValidate)
	  local ok, result = V.number(0, 10)(5)
]]

local Players = game:GetService("Players")

type Ctx = { player: Player?, depth: number? }

export type Validator = (value: unknown, ctx: Ctx?) -> (boolean, any)
export type Context = Ctx

local V = {}

local function ok(value: any): (boolean, any)
	return true, value
end

local function reject(reason: string): (boolean, any)
	return false, reason
end

-- Número finito dentro da faixa. NaN e ±inf são rejeitados antes da faixa,
-- porque NaN falha em toda comparação (`x < min` e `x > max` são falsos).
function V.number(min: number, max: number): Validator
	assert(type(min) == "number" and type(max) == "number" and min <= max, "ACValidate.number: faixa invalida")
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "number" then
			return reject("esperado number")
		end
		if not math.isfinite(value) then
			return reject("number nao finito")
		end
		if value < min or value > max then
			return reject(("fora da faixa %g..%g"):format(min, max))
		end
		return ok(value)
	end
end

function V.integer(min: number, max: number): Validator
	local base = V.number(min, max)
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		local passed, result = base(value, ctx)
		if not passed then
			return false, result
		end
		if result ~= math.floor(result) then
			return reject("esperado inteiro")
		end
		return ok(result)
	end
end

-- String UTF-8 válida com limite em bytes e padrão opcional de string.match.
function V.string(maxLength: number, pattern: string?): Validator
	assert(type(maxLength) == "number" and maxLength >= 0, "ACValidate.string: limite invalido")
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "string" then
			return reject("esperado string")
		end
		if #value > maxLength then
			return reject(("string maior que %d bytes"):format(maxLength))
		end
		if utf8.len(value) == nil then
			return reject("utf8 invalido")
		end
		if pattern and not string.match(value, pattern) then
			return reject("padrao invalido")
		end
		return ok(value)
	end
end

function V.boolean(): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "boolean" then
			return reject("esperado boolean")
		end
		return ok(value)
	end
end

-- Conjunto fechado: allowed[valor] ~= nil. Serve para strings, números e
-- EnumItem (use a chave exata do conjunto).
function V.enumOf(allowed: { [any]: any }): Validator
	assert(type(allowed) == "table", "ACValidate.enumOf: conjunto invalido")
	return function(value: unknown): (boolean, any)
		if value == nil then
			return reject("esperado enum")
		end
		if typeof(value) == "number" and not math.isfinite(value) then
			return reject("enum nao finito")
		end
		if allowed[value :: any] == nil then
			return reject("valor fora do enum")
		end
		return ok(value)
	end
end

-- EnumItem real, opcionalmente de um Enum específico (ex.: Enum.Material).
function V.enumItem(expectedEnum: Enum?): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "EnumItem" then
			return reject("esperado EnumItem")
		end
		local item = value :: EnumItem
		if expectedEnum and item.EnumType ~= expectedEnum then
			return reject("enum inesperado")
		end
		return ok(item)
	end
end

function V.vector3(maxMagnitude: number): Validator
	assert(type(maxMagnitude) == "number" and maxMagnitude >= 0, "ACValidate.vector3: limite invalido")
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Vector3" then
			return reject("esperado Vector3")
		end
		local v = value :: Vector3
		if not (math.isfinite(v.X) and math.isfinite(v.Y) and math.isfinite(v.Z)) then
			return reject("Vector3 nao finito")
		end
		if v.Magnitude > maxMagnitude then
			return reject("Vector3 grande demais")
		end
		return ok(v)
	end
end

function V.unitVector(tolerance: number?): Validator
	local limit = tolerance or 0.05
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Vector3" then
			return reject("esperado Vector3")
		end
		local v = value :: Vector3
		if not (math.isfinite(v.X) and math.isfinite(v.Y) and math.isfinite(v.Z)) then
			return reject("Vector3 nao finito")
		end
		if math.abs(v.Magnitude - 1) > limit then
			return reject("vetor nao unitario")
		end
		return ok(v)
	end
end

function V.cframe(maxTranslation: number): Validator
	assert(type(maxTranslation) == "number" and maxTranslation >= 0, "ACValidate.cframe: limite invalido")
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "CFrame" then
			return reject("esperado CFrame")
		end
		local cf = value :: CFrame
		local components: { number } = { cf:GetComponents() }
		for _, component in ipairs(components) do
			if not math.isfinite(component) then
				return reject("CFrame nao finito")
			end
		end
		if cf.Position.Magnitude > maxTranslation then
			return reject("CFrame longe demais")
		end
		return ok(cf)
	end
end

function V.color3(): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Color3" then
			return reject("esperado Color3")
		end
		local color = value :: Color3
		local r, g, b = color.R, color.G, color.B
		if not (math.isfinite(r) and math.isfinite(g) and math.isfinite(b)) then
			return reject("Color3 nao finito")
		end
		if r < 0 or r > 1 or g < 0 or g > 1 or b < 0 or b > 1 then
			return reject("Color3 fora de 0..1")
		end
		return ok(color)
	end
end

-- Instance de verdade (typeof, não type) com classe e contêiner permitidos.
function V.instanceOf(className: string, container: Instance?): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Instance" then
			return reject("esperado Instance")
		end
		local instance = value :: Instance
		if not instance:IsA(className) then
			return reject("classe inesperada")
		end
		if container and not instance:IsDescendantOf(container) then
			return reject("fora do container")
		end
		return ok(instance)
	end
end

function V.instanceIn(container: Instance): Validator
	assert(typeof(container) == "Instance", "ACValidate.instanceIn: container invalido")
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Instance" then
			return reject("esperado Instance")
		end
		local instance = value :: Instance
		if not instance:IsDescendantOf(container) then
			return reject("fora do container")
		end
		return ok(instance)
	end
end

function V.player(): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Instance" then
			return reject("esperado Player")
		end
		local instance = value :: Instance
		if not instance:IsA("Player") then
			return reject("esperado Player")
		end
		if instance.Parent ~= Players then
			return reject("Player fora de Players")
		end
		return ok(instance)
	end
end

function V.humanoid(): Validator
	return function(value: unknown): (boolean, any)
		if typeof(value) ~= "Instance" then
			return reject("esperado Humanoid")
		end
		local instance = value :: Instance
		if not instance:IsA("Humanoid") then
			return reject("esperado Humanoid")
		end
		return ok(instance)
	end
end

-- Tool que pertence ao jogador do contexto (personagem ou Backpack).
-- Exige ctx.player; sem contexto, rejeita.
function V.toolOwned(): Validator
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		if typeof(value) ~= "Instance" then
			return reject("esperado Tool")
		end
		local tool = value :: Instance
		if not tool:IsA("Tool") then
			return reject("esperado Tool")
		end
		local player = ctx and ctx.player
		if not player then
			return reject("contexto sem player")
		end
		local character = player.Character
		local backpack = player:FindFirstChildOfClass("Backpack")
		local inCharacter = character ~= nil and tool:IsDescendantOf(character)
		local inBackpack = backpack ~= nil and tool:IsDescendantOf(backpack)
		if not inCharacter and not inBackpack then
			return reject("Tool nao pertence ao jogador")
		end
		return ok(tool)
	end
end

local function checkTableShape(value: any, maxKeys: number, maxDepth: number, depth: number): (boolean, string?)
	if typeof(value) ~= "table" then
		return false, "esperado table"
	end
	if getmetatable(value) ~= nil then
		return false, "table com metatable"
	end
	if depth > maxDepth then
		return false, "profundidade maxima"
	end
	local count = 0
	for key, item in next, value do
		count += 1
		if count > maxKeys then
			return false, "chaves demais"
		end
		local keyType = type(key)
		if keyType ~= "string" and keyType ~= "number" then
			return false, "tipo de chave"
		end
		local itemType = typeof(item)
		if itemType == "table" then
			local passed, reason = checkTableShape(item, maxKeys, maxDepth, depth + 1)
			if not passed then
				return false, reason
			end
		elseif itemType == "function" or itemType == "thread" or itemType == "userdata" then
			return false, "valor nao serializavel"
		end
	end
	return true, nil
end

-- Tabela com forma limitada (sem whitelist de chaves). Para payloads que o
-- handler vai reinterpretar/ignorar, não para dados em que se confia.
function V.boundedTable(maxKeys: number, maxDepth: number?): Validator
	assert(type(maxKeys) == "number" and maxKeys >= 0, "ACValidate.boundedTable: limite invalido")
	local depthLimit = maxDepth or 3
	return function(value: unknown): (boolean, any)
		local passed, reason = checkTableShape(value, maxKeys, depthLimit, 1)
		if not passed then
			return false, reason
		end
		return ok(value)
	end
end

-- Tabela com whitelist de chaves: cada chave precisa de um validador.
-- Chave desconhecida é rejeitada (allowlist, nunca blocklist).
function V.tableOf(schema: { [string]: Validator }, maxKeys: number, maxDepth: number?): Validator
	assert(type(schema) == "table", "ACValidate.tableOf: schema invalido")
	assert(type(maxKeys) == "number" and maxKeys >= 0, "ACValidate.tableOf: limite invalido")
	local depthLimit = maxDepth or 3
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		if typeof(value) ~= "table" then
			return reject("esperado table")
		end
		if getmetatable(value) ~= nil then
			return reject("table com metatable")
		end
		local depth = (ctx and ctx.depth) or 0
		if depth >= depthLimit then
			return reject("profundidade maxima")
		end
		local childCtx: Ctx = { player = ctx and ctx.player, depth = depth + 1 }
		local source = value :: { [any]: any }
		local count = 0
		local clean: { [string]: any } = {}
		for key, item in next, source do
			count += 1
			if count > maxKeys then
				return reject("chaves demais")
			end
			if type(key) ~= "string" then
				return reject("chave nao-string")
			end
			local validator = schema[key]
			if not validator then
				return reject("chave nao permitida: " .. tostring(key))
			end
			local passed, result = validator(item, childCtx)
			if not passed then
				return reject(("%s: %s"):format(key, tostring(result)))
			end
			clean[key] = result
		end
		return ok(clean)
	end
end

function V.arrayOf(itemValidator: Validator, maxItems: number): Validator
	assert(type(itemValidator) == "function", "ACValidate.arrayOf: validador invalido")
	assert(type(maxItems) == "number" and maxItems >= 0, "ACValidate.arrayOf: limite invalido")
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		if typeof(value) ~= "table" then
			return reject("esperado array")
		end
		if getmetatable(value) ~= nil then
			return reject("array com metatable")
		end
		local source = value :: { [any]: any }
		local count = 0
		for index in next, source do
			if type(index) ~= "number" then
				return reject("indice nao-numerico")
			end
			count += 1
		end
		if count > maxItems then
			return reject("itens demais")
		end
		local clean: { [number]: any } = {}
		for index = 1, count do
			local passed, result = itemValidator(source[index], ctx)
			if not passed then
				return reject(("item %d: %s"):format(index, tostring(result)))
			end
			clean[index] = result
		end
		return ok(clean)
	end
end

-- nil ou o validador. Aceita ausência de argumento (nil) de propósito.
function V.optional(validator: Validator): Validator
	assert(type(validator) == "function", "ACValidate.optional: validador invalido")
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		if value == nil then
			return true, nil
		end
		return validator(value, ctx)
	end
end

-- Nenhum argumento: rejeita até nil explícito? Não: nil representa ausência.
function V.none(): Validator
	return function(value: unknown): (boolean, any)
		if value ~= nil then
			return reject("esperado nenhum argumento")
		end
		return true, nil
	end
end

-- Primeira opção que aceitar vence (ex.: Player ou Model de personagem).
function V.oneOf(...: Validator): Validator
	local options = { ... }
	assert(#options > 0, "ACValidate.oneOf: sem opcoes")
	return function(value: unknown, ctx: Ctx?): (boolean, any)
		local lastReason = "nenhuma opcao"
		for _, validator in ipairs(options) do
			local passed, result = validator(value, ctx)
			if passed then
				return true, result
			end
			lastReason = result
		end
		return false, lastReason
	end
end

-- Atalho para checar direto, sem guardar o validador.
function V.check(value: unknown, validator: Validator, ctx: Ctx?): (boolean, any)
	return validator(value, ctx)
end

return V
