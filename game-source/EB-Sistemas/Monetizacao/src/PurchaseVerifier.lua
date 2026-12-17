--!strict
--[[
	PurchaseVerifier - fluxo de compra de gamepass no servidor.

	Contrato: vault/14 - EB Evolution/01 - EB Core - Contratos.md §7.1/§7.2
	Design:   vault/14 - EB Evolution/17 - Monetizacao e Perks.md

	Regra unica: o cliente envia INTENCAO (nome do perk). Prompt, posse,
	entrega e escrita dos perks ficam no servidor. Nenhuma funcao aceita
	"perks" ou "admin" vindos do cliente.

	Fluxo:
	  1. RequestPurchase(player, perk) -> valida o perk no mapa do
	     MarketplaceAdapter e chama PromptGamePassPurchase no SERVIDOR;
	  2. PromptGamePassPurchaseFinished(player, passId, wasPurchased) chega no
	     servidor e vai para HandlePurchaseFinished;
	  3. o verifier reconsulta a posse pelo PerkAdapter (nunca confia so no
	     evento), aplica o perk no retrato e audita/notifica UMA vez;
	  4. evento repetido -> ALREADY_APPLIED sem efeito colateral;
	  5. posse atrasada/falha -> retry com backoff (Recheck), sem dormir aqui.

	Idempotencia: o perk e booleano no retrato; nao existe saldo nem item a
	creditar. Nao ha recibo de Developer Product (o jogo nao vende nenhum).
]]

export type Detail = {
	perk: string?,
	passId: number?,
	source: string?,
	attempts: number?,
	retryIn: number?,
	lastCode: string?,
}

export type Deps = {
	Perks: any, -- PerkAdapter: Refresh(player) -> (ok, code, snapshot)
	Marketplace: any, -- GetPerkForPass(passId) -> perk?, GetPassId(perk) -> number?
	Prompt: ((any, number) -> ())?,
	Clock: (() -> number)?,
	Notify: ((any, string, any) -> ())?,
	Audit: ((string, any) -> ())?,
	IsPlayer: ((any) -> boolean)?,
	Logger: ((...any) -> ())?,
	Config: {
		MaxAttempts: number?,
		RetryDelay: number?,
		MaxRetryDelay: number?,
		PromptCooldown: number?,
	}?,
}

local DEFAULT_MAX_ATTEMPTS = 5
local DEFAULT_RETRY_DELAY = 2
local DEFAULT_MAX_RETRY_DELAY = 30
local DEFAULT_PROMPT_COOLDOWN = 3

local PurchaseVerifier = {}
PurchaseVerifier.__index = PurchaseVerifier

local function defaultIsPlayer(value: any): boolean
	return type(value) == "table" and type(value.UserId) == "number"
end

local function isPassId(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and math.floor(value) == value
end

function PurchaseVerifier.new(deps: Deps): any
	assert(type(deps) == "table", "[PurchaseVerifier] deps obrigatorio")
	assert(
		type(deps.Perks) == "table" and type(deps.Perks.Refresh) == "function",
		"[PurchaseVerifier] Perks.Refresh obrigatorio"
	)
	assert(
		type(deps.Marketplace) == "table"
			and type(deps.Marketplace.GetPerkForPass) == "function"
			and type(deps.Marketplace.GetPassId) == "function",
		"[PurchaseVerifier] Marketplace.GetPerkForPass/GetPassId obrigatorios"
	)

	local config = deps.Config or {}
	return setmetatable({
		_perks = deps.Perks,
		_marketplace = deps.Marketplace,
		_prompt = deps.Prompt,
		_clock = deps.Clock or os.clock,
		_notifyFn = deps.Notify,
		_auditFn = deps.Audit,
		_isPlayer = deps.IsPlayer or defaultIsPlayer,
		_logger = deps.Logger or print,
		_maxAttempts = config.MaxAttempts or DEFAULT_MAX_ATTEMPTS,
		_retryDelay = config.RetryDelay or DEFAULT_RETRY_DELAY,
		_maxRetryDelay = config.MaxRetryDelay or DEFAULT_MAX_RETRY_DELAY,
		_promptCooldown = config.PromptCooldown or DEFAULT_PROMPT_COOLDOWN,
		_applied = {}, -- [userId] = { [passId] = true }
		_pending = {}, -- [userId] = { [passId] = { attempts, nextAt } }
		_lastPrompt = {}, -- [userId] = number
	}, PurchaseVerifier)
end

-- ===== Efeitos externos (sempre isolados) =====

function PurchaseVerifier:_audit(name: string, payload: any): ()
	if self._auditFn == nil then
		return
	end
	local ok, err = pcall(self._auditFn, name, payload)
	if not ok then
		self._logger("[PurchaseVerifier] audit falhou: " .. tostring(err))
	end
end

function PurchaseVerifier:_notify(player: any, kind: string, payload: any): ()
	if self._notifyFn == nil then
		return
	end
	local ok, err = pcall(self._notifyFn, player, kind, payload)
	if not ok then
		self._logger("[PurchaseVerifier] notify falhou: " .. tostring(err))
	end
end

-- ===== Estado interno =====

function PurchaseVerifier:_appliedFor(userId: number): any
	local set = self._applied[userId]
	if set == nil then
		set = {}
		self._applied[userId] = set
	end
	return set
end

function PurchaseVerifier:_pendingFor(userId: number, passId: number): any
	local byUser = self._pending[userId]
	if byUser == nil then
		byUser = {}
		self._pending[userId] = byUser
	end
	local pending = byUser[passId]
	if pending == nil then
		pending = { attempts = 0, nextAt = 0 }
		byUser[passId] = pending
	end
	return pending
end

function PurchaseVerifier:_perkForPass(passId: number): string?
	local ok, perk = pcall(self._marketplace.GetPerkForPass, self._marketplace, passId)
	if not ok then
		self._logger("[PurchaseVerifier] GetPerkForPass falhou: " .. tostring(perk))
		return nil
	end
	if type(perk) ~= "string" then
		return nil
	end
	return perk
end

function PurchaseVerifier:_scheduleRetry(player: any, passId: number, perk: string, code: string): (boolean, string, Detail)
	local pending = self:_pendingFor(player.UserId, passId)
	pending.attempts += 1

	if pending.attempts >= self._maxAttempts then
		pending.nextAt = math.huge
		self:_audit("Monetization.RetryExhausted", {
			userId = player.UserId,
			perk = perk,
			passId = passId,
			attempts = pending.attempts,
			lastCode = code,
		})
		return false, "RETRY_EXHAUSTED", {
			perk = perk,
			passId = passId,
			attempts = pending.attempts,
			lastCode = code,
		}
	end

	local delay = math.min(self._retryDelay * (2 ^ (pending.attempts - 1)), self._maxRetryDelay)
	pending.nextAt = self._clock() + delay
	self:_audit("Monetization.RetryScheduled", {
		userId = player.UserId,
		perk = perk,
		passId = passId,
		attempts = pending.attempts,
		retryIn = delay,
		lastCode = code,
	})
	return false, code, {
		perk = perk,
		passId = passId,
		attempts = pending.attempts,
		retryIn = delay,
		lastCode = code,
	}
end

-- Verifica a posse no servidor e aplica uma unica vez.
function PurchaseVerifier:_verify(player: any, passId: number, perk: string, isNewAttempt: boolean): (boolean, string?, Detail?)
	local pending = self:_pendingFor(player.UserId, passId)
	local now = self._clock()

	if not isNewAttempt then
		if pending.attempts >= self._maxAttempts then
			return false, "RETRY_EXHAUSTED", { perk = perk, passId = passId, attempts = pending.attempts }
		end
		if now < pending.nextAt then
			return false, "RETRY_NOT_DUE", {
				perk = perk,
				passId = passId,
				attempts = pending.attempts,
				retryIn = pending.nextAt - now,
			}
		end
	end

	local ok, code, snapshot = self._perks:Refresh(player)
	if not ok then
		return self:_scheduleRetry(player, passId, perk, code or "VERIFY_FAILED")
	end
	if snapshot == nil or snapshot.ownership == nil or snapshot.ownership[perk] ~= true then
		return self:_scheduleRetry(player, passId, perk, "NOT_OWNED_YET")
	end

	self:_appliedFor(player.UserId)[passId] = true
	if self._pending[player.UserId] ~= nil then
		self._pending[player.UserId][passId] = nil
	end
	self:_audit("Monetization.Applied", {
		userId = player.UserId,
		perk = perk,
		passId = passId,
		source = "gamepass",
	})
	self:_notify(player, "perkGranted", { perk = perk, passId = passId })
	return true, nil, { perk = perk, passId = passId, source = "gamepass" }
end

-- ===== API publica =====

-- Intencao de compra vinda da UI: o cliente manda o perk, nunca o ID.
function PurchaseVerifier:RequestPurchase(player: any, perk: string): (boolean, string?)
	if not self._isPlayer(player) then
		return false, "INVALID_ARG"
	end
	if type(perk) ~= "string" or perk == "" then
		return false, "INVALID_ARG"
	end

	local okId, passId = pcall(self._marketplace.GetPassId, self._marketplace, perk)
	if not okId or not isPassId(passId) then
		return false, "UNKNOWN_PERK"
	end

	local now = self._clock()
	local last = self._lastPrompt[player.UserId]
	if last ~= nil and now - last < self._promptCooldown then
		return false, "RATE_LIMITED"
	end
	if self._prompt == nil then
		return false, "PROMPT_UNAVAILABLE"
	end

	local ok, err = pcall(self._prompt, player, passId)
	if not ok then
		self._logger("[PurchaseVerifier] prompt falhou: " .. tostring(err))
		return false, "PROMPT_FAILED"
	end
	self._lastPrompt[player.UserId] = now
	self:_audit("Monetization.Prompted", { userId = player.UserId, perk = perk, passId = passId })
	return true, nil
end

-- Handler do PromptGamePassPurchaseFinished (evento do servidor).
function PurchaseVerifier:HandlePurchaseFinished(player: any, passId: any, wasPurchased: any): (boolean, string?, Detail?)
	if not self._isPlayer(player) then
		return false, "INVALID_ARG", nil
	end
	if not isPassId(passId) then
		return false, "INVALID_ARG", nil
	end
	if type(wasPurchased) ~= "boolean" then
		return false, "INVALID_ARG", nil
	end

	local perk = self:_perkForPass(passId)
	if perk == nil then
		return false, "UNKNOWN_PASS", { passId = passId }
	end

	if wasPurchased == false then
		self:_audit("Monetization.Cancelled", { userId = player.UserId, perk = perk, passId = passId })
		return false, "CANCELLED", { perk = perk, passId = passId }
	end

	if self._applied[player.UserId] ~= nil and self._applied[player.UserId][passId] == true then
		return true, "ALREADY_APPLIED", { perk = perk, passId = passId }
	end

	return self:_verify(player, passId, perk, true)
end

-- Retry do driver (task.delay com detail.retryIn): sem dormir neste modulo.
function PurchaseVerifier:Recheck(player: any, passId: any): (boolean, string?, Detail?)
	if not self._isPlayer(player) then
		return false, "INVALID_ARG", nil
	end
	if not isPassId(passId) then
		return false, "INVALID_ARG", nil
	end
	local perk = self:_perkForPass(passId)
	if perk == nil then
		return false, "UNKNOWN_PASS", { passId = passId }
	end
	if self._applied[player.UserId] ~= nil and self._applied[player.UserId][passId] == true then
		return true, "ALREADY_APPLIED", { perk = perk, passId = passId }
	end
	return self:_verify(player, passId, perk, false)
end

function PurchaseVerifier:IsApplied(player: any, passId: number): boolean
	if not self._isPlayer(player) then
		return false
	end
	return self._applied[player.UserId] ~= nil and self._applied[player.UserId][passId] == true
end

-- PlayerRemoving: limpa dedupe, retries e cooldown desta sessao.
function PurchaseVerifier:Release(player: any): ()
	local userId = if type(player) == "table" then player.UserId else nil
	if userId == nil then
		return
	end
	self._applied[userId] = nil
	self._pending[userId] = nil
	self._lastPrompt[userId] = nil
end

return PurchaseVerifier
