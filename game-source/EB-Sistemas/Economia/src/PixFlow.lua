--!strict
--[[
	PixFlow - PIX sobre EconomyService:Transfer, com taxa demonstrada em saga.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md §7.4
	Design:   vault/14 - EB Evolution/15 - Integracao da Economia.md

	Legado: MoneyService:Pix(emissor, remetente, q) movia Dinheiro.Value dos
	dois jogadores direto e queimava a taxa (10-30% aleatoria) sem recibo.

	Novo:
	  1. resolve o destino por Name exato; DisplayName so quando unico;
	  2. cooldown de 30 s por jogador (relogio injetavel);
	  3. Transfer(player, target, q, "Pix", { opId }) - unidade com journal;
	  4. taxa = floor(q * pct / 100), debitada do RECEPTOR: mesmo resultado
	     economico do legado (emissor perde q, receptor ganha q - taxa).
	     O debito da taxa e uma segunda operacao idempotente (opId .. ":fee");
	     se falhar, o envio continua valido e a taxa fica pendente no recibo.

	Limitacao conhecida (documentada no design): Transfer + taxa nao sao
	atomicos. O pedido para a Equipe 1 e um `fee` opcional no Transfer (ou uma
	API de destino da taxa) para eliminar a janela.
]]

local Service = {}
Service.__index = Service

local MAX_TARGET_NAME = 50
local DEFAULT_COOLDOWN = 30
local MAX_CACHE = 200

export type Deps = {
	Economy: any,
	GetPlayers: (() -> { any })?,
	Clock: (() -> number)?,
	Cooldown: number?,
	FeePercent: ((player: any) -> number)?,
	GenerateId: (() -> string)?,
}

-- Name exato (case-insensitive) tem prioridade; DisplayName so se unico.
-- Puro: recebe uma lista de players (ou player-like) e devolve (player?, codigo?).
function Service.resolvePlayer(players: { any }, targetName: string): (any?, string?)
	local lower = string.lower(targetName)
	local byName = nil
	local displayMatches = {}
	for _, player in ipairs(players) do
		if string.lower(player.Name) == lower then
			byName = player
			break
		elseif type(player.DisplayName) == "string" and string.lower(player.DisplayName) == lower then
			table.insert(displayMatches, player)
		end
	end
	if byName ~= nil then
		return byName, nil
	end
	if #displayMatches == 1 then
		return displayMatches[1], nil
	end
	if #displayMatches > 1 then
		return nil, "AMBIGUOUS"
	end
	return nil, "NOT_FOUND"
end

local function normalizeAmount(value: any): number?
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	local amount = math.floor(value)
	if amount <= 0 then
		return nil
	end
	return amount
end

function Service.new(deps: Deps): any
	assert(type(deps) == "table" and deps.Economy ~= nil, "[PixFlow] EconomyService nao injetado")
	return setmetatable({
		_economy = deps.Economy,
		_getPlayers = deps.GetPlayers or function()
			return {}
		end,
		_clock = deps.Clock or os.clock,
		_cooldown = deps.Cooldown or DEFAULT_COOLDOWN,
		_feePercent = deps.FeePercent or function()
			return math.random(10, 30)
		end,
		_generateId = deps.GenerateId,
		_lastSend = {},
		_cache = {},
		_cacheOrder = {},
		_counter = 0,
	}, Service)
end

function Service._remember(self: any, opId: string, result: any): ()
	self._cache[opId] = result
	table.insert(self._cacheOrder, opId)
	while #self._cacheOrder > MAX_CACHE do
		local oldest = table.remove(self._cacheOrder, 1)
		self._cache[oldest] = nil
	end
end

function Service.Send(self: any, player: any, targetName: any, amount: any, requestId: any): (boolean, string, any?)
	if type(player) ~= "table" or type(player.UserId) ~= "number" then
		return false, "INVALID_ARG", nil
	end
	if type(targetName) ~= "string" or #targetName == 0 or #targetName > MAX_TARGET_NAME then
		return false, "Nome de jogador invalido.", nil
	end
	local normalized = normalizeAmount(amount)
	if normalized == nil then
		return false, "O valor deve ser maior que zero.", nil
	end

	local target, resolveCode = Service.resolvePlayer(self._getPlayers(), targetName)
	if target == nil then
		if resolveCode == "AMBIGUOUS" then
			return false, "Mais de um jogador usa esse nome de exibição. Use o nome de usuário.", nil
		end
		return false, "Jogador não encontrado no servidor.", nil
	end
	if target.UserId == player.UserId then
		return false, "Você não pode enviar um Pix para si mesmo.", nil
	end

	local base: string
	if requestId ~= nil then
		if type(requestId) ~= "string" or #requestId < 1 or #requestId > 64 then
			return false, "INVALID_ARG", nil
		end
		base = "pix:" .. requestId
		local cached = self._cache[base]
		if cached ~= nil then
			return cached.ok, cached.message, cached.detail
		end
	else
		self._counter += 1
		if self._generateId ~= nil then
			base = "pix:" .. self._generateId()
		else
			base = "pix:" .. tostring(math.floor(self._clock() * 1000)) .. ":" .. tostring(self._counter)
		end
	end

	local now = self._clock()
	local last = self._lastSend[player.UserId]
	if last ~= nil and (now - last) < self._cooldown then
		local remaining = math.ceil(self._cooldown - (now - last))
		return false, ("Aguarde %ds antes de enviar outro Pix."):format(remaining), nil
	end

	local balance = self._economy:GetBalance(player)
	if balance == nil then
		return false, "Erro na economia.", nil
	end
	if balance < normalized then
		return false, "Você não tem saldo suficiente.", nil
	end

	local ok, code, receipt = self._economy:Transfer(player, target, normalized, "Pix", { opId = base })
	if not ok and code ~= "DUPLICATE_OP" then
		return false, code or "TRANSFER_FAILED", nil
	end

	local percent = self._feePercent(player)
	if type(percent) ~= "number" or percent ~= percent then
		percent = 0
	end
	percent = math.clamp(percent, 0, 100)
	local fee = math.clamp(math.floor(normalized * percent / 100), 0, normalized - 1)
	local feePending = false
	if fee > 0 then
		local feeOk, feeCode = self._economy:Debit(target, fee, "Pix", { opId = base .. ":fee" })
		if not feeOk and feeCode ~= "DUPLICATE_OP" then
			feePending = true
		end
	end

	self._lastSend[player.UserId] = now
	local message = if feePending then "Pix enviado; taxa pendente." else "Pix enviado com sucesso!"
	local detail = { receipt = receipt, fee = fee, feePending = feePending }
	self:_remember(base, { ok = true, message = message, detail = detail })
	return true, message, detail
end

return Service
