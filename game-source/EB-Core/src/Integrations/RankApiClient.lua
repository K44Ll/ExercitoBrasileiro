--!nonstrict
--[[
	RankApiClient - cliente HTTP da API de patentes (eb-bot).

	Decisao do coordenador (Q5, 2026-12-16): NAO mover a senha nem mudar para
	HTTPS nesta fase. Este modulo NAO contem segredo: baseUrl e password sao
	injetados pelo Bootstrap (o valor atual vive no LS).

	PR-09: todo o GetIdentity tem UM orcamento total (`timeout`, padrao 10 s),
	compartilhado pelas 4 rotas; cada requisicao e limitada pelo restante desse
	orcamento. Retry e controlado (`retries`, padrao 1) e nunca dorme alem do
	deadline. Cache curto de sucesso (`cacheTtl`, padrao 60 s) evita repetir as
	4 chamadas; `Invalidate(userId)` limpa para Refresh explicito.

	Sem `task` direto: spawn/sleep/clock sao injetados (defaults do Roblox).
	O timeout existe para o IdentityService nunca ficar pendurado (ID-01) e o
	fallback continua garantido: falha devolve (false, nil, codigo), nunca lanca.

	Regra de seguranca: mensagens de erro nunca carregam URL, senha ou a
	resposta bruta do HttpService.
]]

local DEFAULT_ROUTES = table.freeze({
	patente = "/patente/",
	division = "/div/divisao/",
	subdivision = "/subdiv/",
	course = "/curso/",
})

local POLL_INTERVAL = 0.05
local RETRY_BASE = 0.2
local DEFAULT_CACHE_LIMIT = 64

local RankApiClient = {}
RankApiClient.__index = RankApiClient

-- Extrai o campo "return" da resposta decodificada.
-- "0", "", "nil" e false viram nil (ausencia de dado, como no LS).
function RankApiClient.normalize(decoded)
	if type(decoded) ~= "table" then
		return nil
	end
	local value = decoded["return"]
	if value == nil or value == false then
		return nil
	end
	value = tostring(value)
	if value == "" or value == "0" or value == "nil" then
		return nil
	end
	return value
end

local function copyIdentity(identity)
	if type(identity) ~= "table" then
		return identity
	end
	local copy = {}
	for key, value in pairs(identity) do
		copy[key] = value
	end
	return copy
end

function RankApiClient.new(options)
	assert(type(options) == "table", "RankApiClient: options obrigatorio")
	assert(type(options.baseUrl) == "string" and #options.baseUrl > 0, "RankApiClient: baseUrl obrigatorio")
	assert(type(options.password) == "string", "RankApiClient: password obrigatorio")
	assert(type(options.http) == "table", "RankApiClient: http obrigatorio")

	local self = setmetatable({}, RankApiClient)
	self._baseUrl = options.baseUrl
	self._password = options.password
	self._http = options.http
	-- Orcamento TOTAL de GetIdentity (as 4 rotas juntas) - PR-09.
	self._timeout = options.timeout or 10
	-- Teto por requisicao (nunca maior que o restante do orcamento).
	self._requestTimeout = options.requestTimeout or self._timeout
	self._retries = options.retries or 1
	self._cacheTtl = options.cacheTtl or 60
	self._cacheLimit = options.cacheLimit or DEFAULT_CACHE_LIMIT
	self._cache = {}
	self._clock = options.clock or os.clock
	self._spawn = options.spawn or task.spawn
	self._sleep = options.sleep or task.wait
	self._routes = options.routes or DEFAULT_ROUTES
	return self
end

-- Limpa o cache (Refresh explicito). Sem argumento, limpa tudo.
function RankApiClient:Invalidate(userId)
	if userId == nil then
		self._cache = {}
	else
		self._cache[userId] = nil
	end
end

local function pruneCache(cache, now, limit)
	local count = 0
	for key, entry in pairs(cache) do
		if now >= entry.expiresAt then
			cache[key] = nil
		else
			count += 1
		end
	end
	if count >= limit then
		local oldestKey, oldestExpiry = nil, math.huge
		for key, entry in pairs(cache) do
			if entry.expiresAt < oldestExpiry then
				oldestKey, oldestExpiry = key, entry.expiresAt
			end
		end
		if oldestKey ~= nil then
			cache[oldestKey] = nil
		end
	end
end

function RankApiClient:_cacheIdentity(userId, identity)
	local now = self._clock()
	pruneCache(self._cache, now, self._cacheLimit)
	self._cache[userId] = {
		identity = copyIdentity(identity),
		expiresAt = now + self._cacheTtl,
	}
end

-- GET com timeout limitado ao restante do orcamento. Retorna (decoded?, code?)
-- - nunca lanca e nunca vaza a URL.
function RankApiClient:_request(route, userId, deadline)
	local remaining = deadline - self._clock()
	if remaining <= 0 then
		return nil, "API_TIMEOUT"
	end
	local timeout = math.min(self._requestTimeout, remaining)
	local url = self._baseUrl .. route .. self._password .. "/" .. tostring(userId)
	local done = false
	local ok = false
	local response = nil

	self._spawn(function()
		local callOk, result = pcall(self._http.GetAsync, self._http, url)
		ok = callOk
		response = result
		done = true
	end)

	local requestDeadline = self._clock() + timeout
	while not done and self._clock() < requestDeadline do
		self._sleep(POLL_INTERVAL)
	end

	if not done then
		return nil, "API_TIMEOUT"
	end
	if not ok then
		-- A mensagem do HttpService pode conter a URL com a senha: descartar.
		return nil, "API_INVALID"
	end

	local decodedOk, decoded = pcall(self._http.JSONDecode, self._http, response)
	if not decodedOk then
		return nil, "API_INVALID"
	end
	return decoded, nil
end

-- Retry controlado: no maximo `retries` repeticoes, sempre dentro do deadline.
function RankApiClient:_requestWithRetry(route, userId, deadline)
	local attempts = 1 + self._retries
	local lastCode = "API_TIMEOUT"
	for attempt = 1, attempts do
		if self._clock() >= deadline then
			return nil, "API_TIMEOUT"
		end
		local data, code = self:_request(route, userId, deadline)
		if code == nil then
			-- Requisicao concluida: `data` pode ser nil (campo ausente), mas nao
			-- e falha de transporte e nao deve ser repetida.
			return data, nil
		end
		lastCode = code
		if attempt < attempts then
			local pause = RETRY_BASE * attempt
			if self._clock() + pause >= deadline then
				break
			end
			self._sleep(pause)
		end
	end
	return nil, lastCode
end

-- (ok, identity?, code?)
function RankApiClient:GetIdentity(userId)
	if type(userId) ~= "number" or userId ~= userId then
		return false, nil, "INVALID_ARG"
	end

	local now = self._clock()
	local cached = self._cache[userId]
	if cached ~= nil and now < cached.expiresAt then
		return true, copyIdentity(cached.identity), nil
	end

	-- Um unico orcamento para as 4 rotas (antes: 4 x 10 s = 40 s).
	local deadline = now + self._timeout

	local patenteData, patenteError = self:_requestWithRetry(self._routes.patente, userId, deadline)
	if patenteError ~= nil then
		return false, nil, patenteError
	end
	local patente = RankApiClient.normalize(patenteData)
	if patente == nil then
		return false, nil, "API_INVALID"
	end

	local divisionData = self:_requestWithRetry(self._routes.division, userId, deadline)
	local subdivisionData = self:_requestWithRetry(self._routes.subdivision, userId, deadline)
	local courseData = self:_requestWithRetry(self._routes.course, userId, deadline)

	local identity = {
		patente = patente,
		division = RankApiClient.normalize(divisionData) or "N/A",
		subdivision = RankApiClient.normalize(subdivisionData) or "N/A",
		course = RankApiClient.normalize(courseData) or "N/A",
	}
	self:_cacheIdentity(userId, identity)
	return true, identity, nil
end

return RankApiClient
