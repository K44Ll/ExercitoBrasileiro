--!strict
--[[
	EconomyService - autoridade unica sobre o saldo.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md, secao 7.4.
	Toda mutacao tem fonte, recibo, idempotencia (opId), limite e trilha. O saldo
	e derivado do ledger em memoria e persistido no namespace "wallet" via
	DataService; Player.Economia.Dinheiro e apenas espelho.

	Nao faz: processar recibo de Developer Product (Equipe 4), desenhar loja,
	decidir preco, persistir diretamente, julgar exploit (publica eventos).

	Invariantes:
	- amount inteiro, finito, > 0; o sinal e decidido pela operacao.
	- saldo em [0, 2^31-1] (limite do IntValue).
	- opId idempotente: repetir devolve o recibo original sem aplicar de novo.
	- 2xMoney so multiplica fontes da lista MULTIPLIABLE; a lista inicial e
	  vazia por decisao do dono (Q7) - nenhuma fonte dobra por padrao.
	- toda mutacao atualiza ledger, espelho e namespace wallet; falha de
	  persistencia REJEITA e reverte a mutacao (nunca sucesso silencioso).
	- Transfer e uma unidade com journal duravel + reconciliacao idempotente.
	- escrita externa no espelho e revertida e publicada como Economy.IllegalWrite.

	Dependencias injetadas: Data, Identity, Permission, Events, Clock, Mirror,
	GenerateId, Config. Testavel em Lune sem servicos do Roblox.
]]

export type Receipt = {
	opId: string,
	source: string,
	amount: number, -- positivo = credito, negativo = debito
	balanceBefore: number,
	balanceAfter: number,
	at: number,
	actor: number?,
}

export type Wallet = {
	amount: number,
	version: number,
}

-- Codigos: INVALID_ARG, NOT_LOADED, CAP_EXCEEDED, DUPLICATE_OP, UNKNOWN_SOURCE,
-- INSUFFICIENT_FUNDS, INVALID_TARGET, RATE_LIMITED, DENIED, SESSION_REPLACED.

local WALLET_NAMESPACE = "wallet"
local MAX_BALANCE = 2147483647 -- 2^31 - 1
local HISTORY_LIMIT = 100
local OPID_LIMIT = 200
local DEFAULT_TRANSFER_COOLDOWN = 30

local VALID_SOURCES: { [string]: boolean } = {
	Shop = true,
	Code = true,
	Heist = true,
	Pix = true,
	Admin = true,
	Reward = true,
	Refund = true,
	Migration = true,
}

-- 2xMoney so dobra fontes desta lista. Vazia por decisao do dono (Q7):
-- nenhuma fonte e inventada pela implementacao.
local MULTIPLIABLE: { [string]: boolean } = {}

-- Types compartilhado (PR-18). No Roblox: script.Parent.Types; no Lune: caminho
-- relativo, mantendo o modulo puro e testavel sem sandbox.
local function loadTypes(): any
	local current: any = script
	if current ~= nil then
		return require(current.Parent.Types)
	end
	return (require :: any)("./Types")
end

local Types = loadTypes()
local isFiniteNumber = Types.isFiniteNumber
local isInteger = Types.isInteger
local deepCopy = Types.deepCopy

local function isValidAmount(value: any): boolean
	return isInteger(value) and value > 0
end

local function defaultIsPlayer(value: any): boolean
	local globals: any = getfenv(0)
	local typeofFn = globals.typeof
	if typeofFn == nil then
		return type(value) == "table" and type((value :: any).UserId) == "number"
	end
	return typeofFn(value) == "Instance" and (value :: any):IsA("Player")
end

-- Espelho legado Player.Economia.Dinheiro (IntValue). E somente leitura para o
-- resto do jogo; este servico e o unico escritor autorizado.
local function defaultMirror(): any
	local function getMoney(player: any): any?
		local economia = player:FindFirstChild("Economia")
		local dinheiro = economia and economia:FindFirstChild("Dinheiro")
		return dinheiro
	end
	return {
		Get = function(_self: any, player: any): number?
			local dinheiro = getMoney(player)
			return if dinheiro then dinheiro.Value else nil
		end,
		Set = function(_self: any, player: any, value: number): ()
			local dinheiro = getMoney(player)
			if dinheiro then
				dinheiro.Value = value
			end
		end,
	}
end

-- Signal minima para OnChanged (sem depender de pacote externo).
local function connect(list: { any }, handler: any): any
	local connection: any = { Connected = true, _handler = handler }
	function connection.Disconnect(self: any): ()
		if not self.Connected then
			return
		end
		self.Connected = false
		local index = table.find(list, self)
		if index ~= nil then
			table.remove(list, index)
		end
	end
	table.insert(list, connection)
	return connection
end

local function fire(list: { any }, ...: any): ()
	for _, connection in table.clone(list) do
		if connection.Connected then
			local ok, err = pcall(connection._handler, ...)
			if not ok then
				print("[EconomyService] handler de OnChanged falhou: " .. tostring(err))
			end
		end
	end
end

local function newWallet(stored: any): any
	local amount = 0
	local version = 0
	local history: { any } = {}
	local opIds: { [string]: any } = {}
	local opOrder: { string } = {}

	if type(stored) == "table" then
		if isInteger(stored.amount) and stored.amount >= 0 and stored.amount <= MAX_BALANCE then
			amount = stored.amount
		end
		if isInteger(stored.version) and stored.version >= 0 then
			version = stored.version
		end
		if type(stored.history) == "table" then
			history = deepCopy(stored.history)
		end
		if type(stored.opIds) == "table" then
			opIds = deepCopy(stored.opIds)
		end
		if type(stored.opOrder) == "table" then
			opOrder = deepCopy(stored.opOrder)
		end
	end

	return {
		amount = amount,
		version = version,
		history = history,
		opIds = opIds,
		opOrder = opOrder,
	}
end

-- Journal duravel de transferencias sobre um store global do DataService
-- (handle: Get/Set/Update/Remove). Uma unica chave com o mapa de pendencias:
-- UpdateAsync garante leitura-modificacao-escrita atomica por chave.
local JOURNAL_KEY = "transfers"

local function makeGlobalJournal(handle: any): any
	local journal = { name = "EBEconomyTx_v1" }
	function journal:Set(id: string, entry: any): boolean
		local updated = handle:Update(JOURNAL_KEY, function(all: any): any
			all = all or {}
			all[id] = entry
			return all
		end)
		return updated ~= nil
	end
	function journal:Get(id: string): any?
		local all = handle:Get(JOURNAL_KEY)
		return if type(all) == "table" then all[id] else nil
	end
	function journal:Remove(id: string): boolean
		local updated = handle:Update(JOURNAL_KEY, function(all: any): any
			if type(all) == "table" then
				all[id] = nil
			end
			return all
		end)
		return updated ~= nil
	end
	function journal:List(): { any }
		local all = handle:Get(JOURNAL_KEY)
		local list = {}
		if type(all) == "table" then
			for _, entry in pairs(all) do
				table.insert(list, entry)
			end
		end
		return list
	end
	return journal
end

local Service = {}
Service.__index = Service

function Service.new(deps: any?): any
	local self = setmetatable({
		_deps = {},
		_wallets = {},
		_handlers = {},
		_lastTransfer = {},
		_transferCooldown = DEFAULT_TRANSFER_COOLDOWN,
		_opCounter = 0,
	}, Service)
	self:_configure(deps)
	return self
end

-- Interno: chamado apenas por new(deps).
function Service._configure(self: any, deps: any): ()
	assert(type(deps) == "table", "[EconomyService] deps obrigatorias")
	assert(deps.Data ~= nil, "[EconomyService] DataService nao injetado")

	-- Journal duravel: injetado nos testes; em producao, store global do Data.
	local journal = deps.Journal
	if journal == nil and type(deps.Data.OpenGlobalStore) == "function" then
		local handle = deps.Data:OpenGlobalStore("EBEconomyTx_v1", "EconomyService")
		if handle ~= nil then
			journal = makeGlobalJournal(handle)
		end
	end

	self._deps = {
		Data = deps.Data,
		Identity = deps.Identity or {
			GetPerk = function(_player: any, _perk: string): boolean
				return false
			end,
		},
		Permission = deps.Permission or {
			Has = function(_player: any, _permission: string): boolean
				return false
			end,
		},
		Events = deps.Events,
		Clock = deps.Clock or os.clock,
		IsPlayer = deps.IsPlayer or defaultIsPlayer,
		Mirror = deps.Mirror or defaultMirror(),
		Journal = journal,
		GenerateId = deps.GenerateId,
		Config = deps.Config or {},
	}
	local cooldown = self._deps.Config.transferCooldownSeconds
	self._transferCooldown = if isFiniteNumber(cooldown) and cooldown >= 0 then cooldown else DEFAULT_TRANSFER_COOLDOWN
end

function Service.Start(self: any): ()
	self._started = true
end

function Service.Stop(self: any): ()
	self._started = false
end

-- Apenas testes.
function Service.Reset(self: any): ()
	self._wallets = {}
	self._handlers = {}
	self._lastTransfer = {}
	self._opCounter = 0
	self._started = false
end

function Service._emit(self: any, name: string, payload: any): ()
	local events = self._deps.Events
	if events ~= nil and type(events.Emit) == "function" then
		events:Emit(name, payload)
	end
end

function Service._syncMirror(self: any, player: any, wallet: any): ()
	local mirror = self._deps.Mirror
	if mirror ~= nil then
		mirror:Set(player, wallet.amount)
	end
end

-- Detecta escrita externa no espelho, reverte para o ledger e publica.
function Service._guardMirror(self: any, player: any, wallet: any): boolean
	local mirror = self._deps.Mirror
	if mirror == nil then
		return true
	end
	local current = mirror:Get(player)
	if current == nil or current == wallet.amount then
		return true
	end
	mirror:Set(player, wallet.amount)
	self:_emit("Economy.IllegalWrite", {
		userId = player.UserId,
		expected = wallet.amount,
		found = current,
	})
	return false
end

function Service._remember(self: any, wallet: any, receipt: any): ()
	table.insert(wallet.history, receipt)
	if #wallet.history > HISTORY_LIMIT then
		table.remove(wallet.history, 1)
	end
	if type(receipt.opId) == "string" and receipt.opId ~= "" then
		wallet.opIds[receipt.opId] = receipt
		table.insert(wallet.opOrder, receipt.opId)
		while #wallet.opOrder > OPID_LIMIT do
			local oldest = table.remove(wallet.opOrder, 1)
			wallet.opIds[oldest] = nil
		end
	end
end

function Service._forget(self: any, wallet: any, receipt: any): ()
	if wallet.history[#wallet.history] == receipt then
		table.remove(wallet.history)
	end
	if type(receipt.opId) == "string" and wallet.opIds[receipt.opId] == receipt then
		wallet.opIds[receipt.opId] = nil
		local index = table.find(wallet.opOrder, receipt.opId)
		if index ~= nil then
			table.remove(wallet.opOrder, index)
		end
	end
end

function Service._newOpId(self: any, source: string): string
	self._opCounter += 1
	if self._deps.GenerateId ~= nil then
		return string.format("%s-%s", source, self._deps.GenerateId())
	end
	return string.format("%s-%d-%d", source, math.floor(self._deps.Clock() * 1000), self._opCounter)
end

function Service._persist(self: any, player: any, wallet: any): (boolean, string?)
	local ok, code = self._deps.Data:Set(player, WALLET_NAMESPACE, {
		amount = wallet.amount,
		version = wallet.version,
		history = deepCopy(wallet.history),
		opIds = deepCopy(wallet.opIds),
		opOrder = table.clone(wallet.opOrder),
	})
	if ok then
		return true, nil
	end
	-- Sem buffer implicito: quem chamou decide (Credit/Debit revertem;
	-- Transfer usa o journal duravel). Nunca devolver sucesso numa falha.
	local reason = code or "SAVE_FAILED"
	self:_emit("Economy.Rejected", { userId = player.UserId, code = reason })
	return false, reason
end

function Service._notify(self: any, userId: number, balance: number, receipt: any): ()
	local list = self._handlers[userId]
	if list ~= nil then
		fire(list, balance, receipt)
	end
end

function Service.AwaitWallet(self: any, player: any, timeout: number?): any?
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return nil
	end
	local userId = player.UserId
	local existing = self._wallets[userId]
	if existing ~= nil then
		existing.player = player -- rejoin: objeto Player novo, mesma carteira logica
		return { amount = existing.amount, version = existing.version }
	end
	local profile = self._deps.Data:AwaitProfile(player, timeout)
	if profile == nil then
		return nil
	end
	local stored = self._deps.Data:Get(player, WALLET_NAMESPACE)
	local wallet = newWallet(stored)
	wallet.player = player
	self._wallets[userId] = wallet
	self:_syncMirror(player, wallet)
	-- Completa transferencias pendentes em que este jogador participa.
	self:ReconcileTransfers(userId)
	return { amount = wallet.amount, version = wallet.version }
end

function Service.GetBalance(self: any, player: any): number?
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return nil
	end
	local wallet = self._wallets[player.UserId]
	return if wallet ~= nil then wallet.amount else nil
end

function Service.Credit(self: any, player: any, amount: number, source: string, options: any?): (boolean, string?, any?)
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return false, "INVALID_ARG", nil
	end
	local wallet = self._wallets[player.UserId]
	if wallet == nil then
		return false, "NOT_LOADED", nil
	end
	if not isValidAmount(amount) then
		return false, "INVALID_ARG", nil
	end
	if not VALID_SOURCES[source] then
		return false, "UNKNOWN_SOURCE", nil
	end
	options = options or {}

	local opId = options.opId
	if type(opId) == "string" and wallet.opIds[opId] ~= nil then
		return false, "DUPLICATE_OP", wallet.opIds[opId]
	end

	local effective = amount
	if MULTIPLIABLE[source] and options.multipliable ~= false then
		if self._deps.Identity:GetPerk(player, "doubleMoney") == true then
			effective = amount * 2
		end
	end

	local before = wallet.amount
	local after = before + effective
	if after > MAX_BALANCE then
		return false, "CAP_EXCEEDED", nil
	end

	self:_guardMirror(player, wallet)
	wallet.amount = after
	wallet.version += 1
	local receipt: any = {
		opId = if type(opId) == "string" and opId ~= "" then opId else self:_newOpId(source),
		source = source,
		amount = effective,
		balanceBefore = before,
		balanceAfter = after,
		at = self._deps.Clock(),
		actor = if isInteger(options.actor) then options.actor else nil,
	}
	self:_remember(wallet, receipt)
	self:_syncMirror(player, wallet)

	local persisted, code = self:_persist(player, wallet)
	if not persisted then
		wallet.amount = before
		wallet.version -= 1
		self:_forget(wallet, receipt)
		self:_syncMirror(player, wallet)
		return false, code, nil
	end

	self:_emit("Economy.Changed", {
		userId = player.UserId,
		amount = after,
		delta = effective,
		source = source,
		receipt = receipt,
	})
	self:_notify(player.UserId, after, receipt)
	return true, nil, receipt
end

function Service.Debit(self: any, player: any, amount: number, source: string, options: any?): (boolean, string?, any?)
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return false, "INVALID_ARG", nil
	end
	local wallet = self._wallets[player.UserId]
	if wallet == nil then
		return false, "NOT_LOADED", nil
	end
	if not isValidAmount(amount) then
		return false, "INVALID_ARG", nil
	end
	if not VALID_SOURCES[source] then
		return false, "UNKNOWN_SOURCE", nil
	end
	options = options or {}

	local opId = options.opId
	if type(opId) == "string" and wallet.opIds[opId] ~= nil then
		return false, "DUPLICATE_OP", wallet.opIds[opId]
	end

	local before = wallet.amount
	if before < amount then
		return false, "INSUFFICIENT_FUNDS", { balance = before, requested = amount }
	end
	local after = before - amount

	self:_guardMirror(player, wallet)
	wallet.amount = after
	wallet.version += 1
	local receipt: any = {
		opId = if type(opId) == "string" and opId ~= "" then opId else self:_newOpId(source),
		source = source,
		amount = -amount,
		balanceBefore = before,
		balanceAfter = after,
		at = self._deps.Clock(),
		actor = if isInteger(options.actor) then options.actor else nil,
	}
	self:_remember(wallet, receipt)
	self:_syncMirror(player, wallet)

	local persisted, code = self:_persist(player, wallet)
	if not persisted then
		wallet.amount = before
		wallet.version -= 1
		self:_forget(wallet, receipt)
		self:_syncMirror(player, wallet)
		return false, code, nil
	end

	self:_emit("Economy.Changed", {
		userId = player.UserId,
		amount = after,
		delta = -amount,
		source = source,
		receipt = receipt,
	})
	self:_notify(player.UserId, after, receipt)
	return true, nil, receipt
end

function Service.Transfer(self: any, from: any, to: any, amount: number, source: string, options: any?): (boolean, string?, any?)
	if self._deps.IsPlayer ~= nil and (not self._deps.IsPlayer(from) or not self._deps.IsPlayer(to)) then
		return false, "INVALID_ARG", nil
	end
	if from.UserId == to.UserId then
		return false, "INVALID_TARGET", nil
	end
	local fromWallet = self._wallets[from.UserId]
	local toWallet = self._wallets[to.UserId]
	if fromWallet == nil or toWallet == nil then
		return false, "NOT_LOADED", nil
	end
	if not isValidAmount(amount) then
		return false, "INVALID_ARG", nil
	end
	if not VALID_SOURCES[source] then
		return false, "UNKNOWN_SOURCE", nil
	end
	options = options or {}

	local journal = self._deps.Journal
	if journal == nil then
		return false, "STORE_UNAVAILABLE", nil
	end

	local now = self._deps.Clock()
	local last = self._lastTransfer[from.UserId]
	if last ~= nil and (now - last) < self._transferCooldown then
		return false, "RATE_LIMITED", nil
	end

	local baseId = if type(options.opId) == "string" and options.opId ~= "" then options.opId else self:_newOpId(source)

	-- Intencao pendente de uma tentativa anterior: resolve antes do dedupe,
	-- senao o recibo em memoria mascararia a reconciliacao.
	if journal:Get(baseId) ~= nil then
		self:ReconcileTransfers()
		local done = fromWallet.opIds[baseId]
		if done ~= nil and journal:Get(baseId) == nil then
			return true, "RECONCILED", done
		end
		return false, "PENDING_RECONCILIATION", nil
	end

	local existing = fromWallet.opIds[baseId]
	if existing ~= nil then
		return false, "DUPLICATE_OP", existing
	end

	if fromWallet.amount < amount then
		return false, "INSUFFICIENT_FUNDS", { balance = fromWallet.amount, requested = amount }
	end
	if toWallet.amount + amount > MAX_BALANCE then
		return false, "CAP_EXCEEDED", nil
	end

	-- Intencao duravel ANTES de mover dinheiro: cobre queda no meio.
	if not journal:Set(baseId, {
		id = baseId,
		fromUserId = from.UserId,
		toUserId = to.UserId,
		amount = amount,
		source = source,
		at = now,
		phase = "pending",
	}) then
		return false, "SAVE_FAILED", nil
	end

	self:_guardMirror(from, fromWallet)
	self:_guardMirror(to, toWallet)

	local fromBefore, toBefore = fromWallet.amount, toWallet.amount
	local outReceipt: any = {
		opId = baseId,
		source = source,
		amount = -amount,
		balanceBefore = fromBefore,
		balanceAfter = fromBefore - amount,
		at = now,
	}
	local inReceipt: any = {
		opId = baseId .. ":in",
		source = source,
		amount = amount,
		balanceBefore = toBefore,
		balanceAfter = toBefore + amount,
		at = now,
	}

	fromWallet.amount = fromBefore - amount
	fromWallet.version += 1
	toWallet.amount = toBefore + amount
	toWallet.version += 1
	self:_remember(fromWallet, outReceipt)
	self:_remember(toWallet, inReceipt)
	self:_syncMirror(from, fromWallet)
	self:_syncMirror(to, toWallet)

	-- Nao desfaz a memoria em falha de gravacao: o journal e a fonte da
	-- conclusao e a reconciliacao persiste exatamente uma vez por lado.
	local okFrom, codeFrom = self:_persist(from, fromWallet)
	if not okFrom then
		return false, codeFrom, nil
	end
	local okTo, codeTo = self:_persist(to, toWallet)
	if not okTo then
		return false, codeTo, nil
	end

	journal:Remove(baseId)
	self._lastTransfer[from.UserId] = now
	self:_emit("Economy.Changed", {
		userId = from.UserId,
		amount = fromWallet.amount,
		delta = -amount,
		source = source,
		receipt = outReceipt,
	})
	self:_emit("Economy.Changed", {
		userId = to.UserId,
		amount = toWallet.amount,
		delta = amount,
		source = source,
		receipt = inReceipt,
	})
	self:_notify(from.UserId, fromWallet.amount, outReceipt)
	self:_notify(to.UserId, toWallet.amount, inReceipt)
	return true, nil, outReceipt
end

-- Completa transferencias com intencao duravel pendente; idempotente por opId
-- de cada lado. Sem os dois wallets carregados, a entrada e mantida.
function Service.ReconcileTransfers(self: any, userId: number?): (number, number)
	local journal = self._deps.Journal
	if journal == nil then
		return 0, 0
	end
	local completed, failed = 0, 0
	for _, entry in journal:List() do
		local relevant = userId == nil or entry.fromUserId == userId or entry.toUserId == userId
		local fromWallet = self._wallets[entry.fromUserId]
		local toWallet = self._wallets[entry.toUserId]
		if relevant and fromWallet ~= nil and toWallet ~= nil then
			local ok = true
			if fromWallet.opIds[entry.id] == nil then
				if fromWallet.amount >= entry.amount then
					local receipt: any = {
						opId = entry.id,
						source = entry.source,
						amount = -entry.amount,
						balanceBefore = fromWallet.amount,
						balanceAfter = fromWallet.amount - entry.amount,
						at = self._deps.Clock(),
					}
					fromWallet.amount -= entry.amount
					fromWallet.version += 1
					self:_remember(fromWallet, receipt)
				else
					ok = false
					self:_emit("Economy.Rejected", { userId = entry.fromUserId, code = "INSUFFICIENT_FUNDS", source = entry.source })
				end
			end
			if ok and toWallet.opIds[entry.id .. ":in"] == nil then
				if toWallet.amount + entry.amount <= MAX_BALANCE then
					local receipt: any = {
						opId = entry.id .. ":in",
						source = entry.source,
						amount = entry.amount,
						balanceBefore = toWallet.amount,
						balanceAfter = toWallet.amount + entry.amount,
						at = self._deps.Clock(),
					}
					toWallet.amount += entry.amount
					toWallet.version += 1
					self:_remember(toWallet, receipt)
				else
					ok = false
					self:_emit("Economy.Rejected", { userId = entry.toUserId, code = "CAP_EXCEEDED", source = entry.source })
				end
			end
			if ok and fromWallet.opIds[entry.id] ~= nil and toWallet.opIds[entry.id .. ":in"] ~= nil then
				local okFrom = self:_persist(fromWallet.player, fromWallet)
				local okTo = self:_persist(toWallet.player, toWallet)
				if okFrom and okTo then
					journal:Remove(entry.id)
					completed += 1
				else
					failed += 1
				end
			else
				failed += 1
			end
		end
	end
	return completed, failed
end

function Service.Purchase(self: any, player: any, itemId: string, price: number, source: string, options: any?): (boolean, string?, any?)
	if type(itemId) ~= "string" or itemId == "" or #itemId > 80 then
		return false, "INVALID_ARG", nil
	end
	if not isValidAmount(price) then
		return false, "INVALID_ARG", nil
	end
	return self:Debit(player, price, source, options)
end

function Service.Grant(self: any, player: any, amount: number, source: string, actor: any): (boolean, string?, any?)
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(actor) then
		return false, "INVALID_ARG", nil
	end
	if not self._deps.Permission:Has(actor, "economy.grant") then
		self:_emit("Economy.Rejected", {
			userId = player.UserId,
			code = "DENIED",
			source = source,
		})
		return false, "DENIED", nil
	end
	return self:Credit(player, amount, source, { actor = actor.UserId })
end

-- Historico do mais recente para o mais antigo.
function Service.GetHistory(self: any, player: any, limit: number?): { any }
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return {}
	end
	local wallet = self._wallets[player.UserId]
	if wallet == nil then
		return {}
	end
	local total = #wallet.history
	local count = if isInteger(limit) and limit >= 0 then math.min(limit, total) else total
	local result = {}
	for index = total, total - count + 1, -1 do
		table.insert(result, deepCopy(wallet.history[index]))
	end
	return result
end

function Service.OnChanged(self: any, player: any, handler: any): any?
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return nil
	end
	if type(handler) ~= "function" then
		return nil
	end
	local userId = player.UserId
	local list = self._handlers[userId]
	if list == nil then
		list = {}
		self._handlers[userId] = list
	end
	return connect(list, handler)
end

-- Invariante do espelho exposta para o Bootstrap e para o anti-cheat.
function Service.VerifyMirror(self: any, player: any): (boolean, string?)
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return false, "INVALID_ARG"
	end
	local wallet = self._wallets[player.UserId]
	if wallet == nil then
		return false, "NOT_LOADED"
	end
	if self:_guardMirror(player, wallet) then
		return true, nil
	end
	return false, "ILLEGAL_WRITE"
end

function Service.Release(self: any, player: any): ()
	if self._deps.IsPlayer ~= nil and not self._deps.IsPlayer(player) then
		return
	end
	local userId = player.UserId
	self._wallets[userId] = nil
	self._handlers[userId] = nil
	self._lastTransfer[userId] = nil
end

return Service
