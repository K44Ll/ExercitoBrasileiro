-- Namespaces de migracao do DataService (fase W1) - wallet, codes, autoEquip, prison.
--
-- Contrato: vault/14 - EB Evolution/11 - Plano de Migracao de Dados.md §3.1.
-- Regras:
--  - migrate e TOTAL: nunca lanca, qualquer que seja a entrada (nil, numero,
--    string, tabela ciclica, NaN, infinito, boolean...).
--  - migrate e IDEMPOTENTE: migrate(migrate(x)) == migrate(x).
--  - migrate reconhece 3 formatos: fixture cru legado ({Dinheiro=100}),
--    bundle composto ({__legacy = {...}}) e valor ja migrado.
--  - Nenhum valor de jogador e impresso: warnings so descrevem tipo/forma.
--
-- Modulo puro: nao acessa DataStore nem servicos do Roblox. Testado em Lune.

local Namespaces = {}

Namespaces.MAX_MONEY = 2147483647 -- Int32: espelho Player.Economia.Dinheiro
-- PROVISORIO: regra de negocio da Equipe 5 (decisao 12.5 do plano). 7 dias.
Namespaces.MAX_PENA = 604800
Namespaces.MAX_AUTO_EQUIP = 9
Namespaces.MAX_CODE_LENGTH = 64

Namespaces.ORDER = { "wallet", "codes", "autoEquip", "prison" }

-- Descricao segura de um valor para o relatorio: tipo e forma, nunca o conteudo
-- inteiro (codigos podem ser longos e valores podem ser dados de jogador).
local function describe(value)
	local kind = type(value)
	if kind == "string" then
		if #value > 24 then
			return ("string de %d caracteres"):format(#value)
		end
		return ("string %q"):format(value)
	end
	if kind == "number" then
		if value ~= value then
			return "number NaN"
		end
		if value == math.huge then
			return "number inf"
		end
		if value == -math.huge then
			return "number -inf"
		end
		return ("number %s"):format(tostring(value))
	end
	return kind
end

-- O bundle composto e o unico formato com __legacy; evita ambiguidade com
-- dicionarios crus (um codigo chamado "used", por exemplo).
local function bundleOf(old)
	if type(old) == "table" and type(old.__legacy) == "table" then
		return old.__legacy
	end
	return nil
end

local function noWarn(_namespace, _message) end

-- wallet: PlayerData.Dinheiro -> { amount } inteiro em [0, MAX_MONEY].
function Namespaces.wallet(old, warn)
	warn = warn or noWarn
	local raw = nil
	local bundle = bundleOf(old)
	if bundle ~= nil then
		local playerData = bundle.playerData
		if type(playerData) == "table" then
			raw = playerData.Dinheiro
			if raw == nil then
				raw = playerData.amount
			end
		elseif playerData ~= nil then
			warn("wallet", "playerData legado nao e tabela (" .. describe(playerData) .. "); usando 0")
		end
	elseif type(old) == "table" then
		raw = old.Dinheiro
		if raw == nil then
			raw = old.amount
		end
	elseif old ~= nil then
		warn("wallet", "fonte legada de tipo inesperado (" .. describe(old) .. "); usando 0")
	end

	if raw == nil then
		return { amount = 0 }
	end
	if type(raw) == "string" then
		local converted = tonumber(raw)
		if converted == nil then
			warn("wallet", "Dinheiro string nao numerica; usando 0")
			return { amount = 0 }
		end
		warn("wallet", "Dinheiro era string; convertido para numero")
		raw = converted
	end
	if type(raw) ~= "number" then
		warn("wallet", "Dinheiro de tipo inesperado (" .. describe(raw) .. "); usando 0")
		return { amount = 0 }
	end
	if raw ~= raw or raw == math.huge or raw == -math.huge then
		warn("wallet", "Dinheiro nao finito (" .. describe(raw) .. "); usando 0")
		return { amount = 0 }
	end

	local amount = math.floor(raw)
	if amount ~= raw then
		warn("wallet", "Dinheiro fracionario; truncado para inteiro")
	end
	if amount < 0 then
		warn("wallet", "Dinheiro negativo; clampado em 0")
		amount = 0
	end
	if amount > Namespaces.MAX_MONEY then
		warn("wallet", "Dinheiro acima do limite Int32; clampado")
		amount = Namespaces.MAX_MONEY
	end
	return { amount = amount }
end

-- codes: { [CODIGO] = true } -> { used = { [CODIGO] = true } }.
-- Dicionario cru, {used={...}} e bundle sao aceitos. Historico nunca e apagado:
-- chaves longas (> 64) sao preservadas com warning.
function Namespaces.codes(old, warn)
	warn = warn or noWarn
	local source = nil
	local bundle = bundleOf(old)
	if bundle ~= nil then
		source = bundle.codes
	elseif type(old) == "table" and type(old.used) == "table" then
		source = old.used
	else
		source = old
	end

	local used = {}
	if source == nil then
		return { used = used }
	end
	if type(source) ~= "table" then
		warn("codes", "fonte legada de codigos nao e tabela (" .. describe(source) .. "); ignorada")
		return { used = used }
	end

	for key, value in pairs(source) do
		if value then
			local name = key
			if type(name) == "number" then
				warn("codes", "chave de codigo numerica; convertida para string")
				name = tostring(name)
			end
			if type(name) ~= "string" or name == "" then
				warn("codes", "chave de codigo invalida (" .. describe(key) .. "); ignorada")
			else
				if #name > Namespaces.MAX_CODE_LENGTH then
					warn("codes", "codigo com mais de 64 caracteres preservado (historico)")
				end
				used[name] = true
			end
		end
	end
	return { used = used }
end

-- autoEquip: array de nomes de acessorios -> { items }, filtrado, sem
-- duplicatas e no maximo MAX_AUTO_EQUIP (9).
function Namespaces.autoEquip(old, warn)
	warn = warn or noWarn
	local source = nil
	local bundle = bundleOf(old)
	if bundle ~= nil then
		source = bundle.autoEquip
	elseif type(old) == "table" and type(old.items) == "table" then
		source = old.items
	else
		source = old
	end

	local items = {}
	if source == nil then
		return { items = items }
	end
	if type(source) ~= "table" then
		warn("autoEquip", "fonte legada nao e tabela (" .. describe(source) .. "); ignorada")
		return { items = items }
	end

	local seen = {}
	local dropped = 0
	local duplicated = 0
	for _, item in ipairs(source) do
		if type(item) == "string" and item ~= "" then
			if seen[item] then
				duplicated += 1
			elseif #items < Namespaces.MAX_AUTO_EQUIP then
				seen[item] = true
				table.insert(items, item)
			else
				dropped += 1
			end
		else
			dropped += 1
		end
	end
	for key in pairs(source) do
		if type(key) ~= "number" then
			warn("autoEquip", "entrada nao-array ignorada")
			break
		end
	end
	if duplicated > 0 then
		warn("autoEquip", ("%d duplicado(s) removido(s)"):format(duplicated))
	end
	if dropped > 0 then
		warn("autoEquip", ("%d item(ns) descartado(s) ou truncado(s) no limite de 9"):format(dropped))
	end
	return { items = items }
end

-- prison: PrisaoEB_v1.tempo -> { remaining } inteiro em [0, MAX_PENA].
function Namespaces.prison(old, warn)
	warn = warn or noWarn
	local source = old
	local bundle = bundleOf(old)
	if bundle ~= nil then
		source = bundle.prison
	end
	local raw = source
	if type(source) == "table" then
		raw = source.tempo
		if raw == nil then
			raw = source.remaining
		end
	end

	if raw == nil then
		return { remaining = 0 }
	end
	if type(raw) == "string" then
		local converted = tonumber(raw)
		if converted == nil then
			warn("prison", "tempo string nao numerico; usando 0")
			return { remaining = 0 }
		end
		warn("prison", "tempo era string; convertido para numero")
		raw = converted
	end
	if type(raw) ~= "number" then
		warn("prison", "tempo de tipo inesperado (" .. describe(raw) .. "); usando 0")
		return { remaining = 0 }
	end
	if raw ~= raw or raw == math.huge or raw == -math.huge then
		warn("prison", "tempo nao finito (" .. describe(raw) .. "); usando 0")
		return { remaining = 0 }
	end

	local remaining = math.floor(raw)
	if remaining ~= raw then
		warn("prison", "tempo fracionario; truncado para inteiro")
	end
	if remaining < 0 then
		warn("prison", "tempo negativo; clampado em 0")
		remaining = 0
	end
	if remaining > Namespaces.MAX_PENA then
		warn("prison", "tempo acima de MAX_PENA; clampado")
		remaining = Namespaces.MAX_PENA
	end
	return { remaining = remaining }
end

-- Validadores usados pelo DataService no load (prepareProfile -> validate).
-- Dado invalido rejeita o load; nunca e sobrescrito por default.

function Namespaces.validateWallet(value)
	if type(value) ~= "table" then
		return false, "wallet nao e tabela"
	end
	local amount = value.amount
	if type(amount) ~= "number" or amount ~= amount then
		return false, "amount nao e numero"
	end
	if amount ~= math.floor(amount) or amount < 0 or amount > Namespaces.MAX_MONEY then
		return false, "amount fora de [0, MAX_MONEY] ou nao inteiro"
	end
	return true, nil
end

function Namespaces.validateCodes(value)
	if type(value) ~= "table" or type(value.used) ~= "table" then
		return false, "codes.used nao e tabela"
	end
	for key, flag in pairs(value.used) do
		if type(key) ~= "string" or key == "" then
			return false, "chave de codigo invalida"
		end
		if flag ~= true then
			return false, "valor de codigo diferente de true"
		end
	end
	return true, nil
end

function Namespaces.validateAutoEquip(value)
	if type(value) ~= "table" or type(value.items) ~= "table" then
		return false, "autoEquip.items nao e tabela"
	end
	local items = value.items
	if #items > Namespaces.MAX_AUTO_EQUIP then
		return false, "mais de 9 itens"
	end
	for index = 1, #items do
		local item = items[index]
		if type(item) ~= "string" or item == "" then
			return false, "item invalido na posicao " .. index
		end
	end
	return true, nil
end

function Namespaces.validatePrison(value)
	if type(value) ~= "table" then
		return false, "prison nao e tabela"
	end
	local remaining = value.remaining
	if type(remaining) ~= "number" or remaining ~= remaining then
		return false, "remaining nao e numero"
	end
	if remaining ~= math.floor(remaining) or remaining < 0 or remaining > Namespaces.MAX_PENA then
		return false, "remaining fora de [0, MAX_PENA] ou nao inteiro"
	end
	return true, nil
end

-- Constroi as 4 specs no formato de DataService.RegisterNamespace.
-- collector(namespace, message) e opcional: recebe os warnings da migracao.
function Namespaces.build(collector)
	local function warn(namespace, message)
		if collector ~= nil then
			collector(namespace, message)
		end
	end
	return {
		wallet = {
			version = 1,
			default = { amount = 0 },
			migrate = function(old, _fromVersion)
				return Namespaces.wallet(old, warn)
			end,
			validate = Namespaces.validateWallet,
		},
		codes = {
			version = 1,
			default = { used = {} },
			migrate = function(old, _fromVersion)
				return Namespaces.codes(old, warn)
			end,
			validate = Namespaces.validateCodes,
		},
		autoEquip = {
			version = 1,
			default = { items = {} },
			migrate = function(old, _fromVersion)
				return Namespaces.autoEquip(old, warn)
			end,
			validate = Namespaces.validateAutoEquip,
		},
		prison = {
			version = 1,
			default = { remaining = 0 },
			migrate = function(old, _fromVersion)
				return Namespaces.prison(old, warn)
			end,
			validate = Namespaces.validatePrison,
		},
	}
end

return Namespaces
