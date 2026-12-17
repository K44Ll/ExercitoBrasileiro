-- Testes de RankApiClient: normalizacao, timeout, erro HTTP e sigilo da senha.
local Harness = require("./harness")
local RankApiClient = require("../src/Integrations/RankApiClient")

local H = Harness.new("RankApi")

local PASSWORD = "SEGREDO_DE_TESTE"

local function newHttp(responses)
	local http = { responses = responses, calls = 0 }
	function http:GetAsync(url)
		self.calls += 1
		local key = "patente"
		if string.find(url, "/div/divisao/", 1, true) then
			key = "division"
		elseif string.find(url, "/subdiv/", 1, true) then
			key = "subdivision"
		elseif string.find(url, "/curso/", 1, true) then
			key = "course"
		end
		return key
	end
	function http:JSONDecode(key)
		return self.responses[key]
	end
	return http
end

local function newClient(http, overrides)
	local clock = { value = 0 }
	local options = {
		baseUrl = "http://api.invalid",
		password = PASSWORD,
		http = http,
		timeout = 5,
		clock = function()
			return clock.value
		end,
		spawn = function(callback)
			callback()
		end,
		sleep = function(seconds)
			clock.value += seconds
		end,
	}
	for key, value in pairs(overrides or {}) do
		options[key] = value
	end
	return RankApiClient.new(options), clock
end

H:test("RA-01 normalize extrai return e rejeita vazio", function()
	Harness.equal(RankApiClient.normalize({ ["return"] = "[Sd]" }), "[Sd]")
	Harness.equal(RankApiClient.normalize({ ["return"] = "0" }), nil)
	Harness.equal(RankApiClient.normalize({ ["return"] = "" }), nil)
	Harness.equal(RankApiClient.normalize({ ["return"] = "nil" }), nil)
	Harness.equal(RankApiClient.normalize({ ["return"] = false }), nil)
	Harness.equal(RankApiClient.normalize(nil), nil)
	Harness.equal(RankApiClient.normalize("texto"), nil)
end)

H:test("RA-02 GetIdentity agrega as 4 rotas", function()
	local http = newHttp({
		patente = { ["return"] = "[Sd]" },
		division = { ["return"] = "[FE]" },
		subdivision = { ["return"] = "1" },
		course = { ["return"] = "CFO" },
	})
	local client = newClient(http)

	local ok, identity, code = client:GetIdentity(123)
	Harness.truthy(ok, "ok")
	Harness.equal(code, nil)
	Harness.equal(identity.patente, "[Sd]")
	Harness.equal(identity.division, "[FE]")
	Harness.equal(identity.subdivision, "1")
	Harness.equal(identity.course, "CFO")
	Harness.equal(http.calls, 4)
end)

H:test("RA-03 patente ausente e falha", function()
	local http = newHttp({ patente = { ["return"] = "0" } })
	local client = newClient(http)
	local ok, identity, code = client:GetIdentity(123)
	Harness.falsy(ok)
	Harness.equal(identity, nil)
	Harness.equal(code, "API_INVALID")
end)

H:test("RA-04 timeout nao pendura", function()
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local client = newClient(http, {
		spawn = function() end, -- requisicao nunca termina
	})
	local ok, identity, code = client:GetIdentity(123)
	Harness.falsy(ok)
	Harness.equal(identity, nil)
	Harness.equal(code, "API_TIMEOUT")
end)

H:test("RA-05 erro HTTP vira API_INVALID sem vazar URL/senha", function()
	local http = newHttp({})
	function http:GetAsync(url)
		error("HTTP 500 em " .. url)
	end
	local client = newClient(http)
	local ok, identity, code = client:GetIdentity(123)
	Harness.falsy(ok)
	Harness.equal(identity, nil)
	Harness.equal(code, "API_INVALID")
	Harness.notContains(code, PASSWORD, "senha no codigo")
	Harness.notContains(code, "api.invalid", "url no codigo")
end)

H:test("RA-06 JSON invalido vira API_INVALID", function()
	local http = newHttp({})
	function http:JSONDecode()
		error("json malformado")
	end
	local client = newClient(http)
	local ok, _, code = client:GetIdentity(123)
	Harness.falsy(ok)
	Harness.equal(code, "API_INVALID")
end)

H:test("RA-07 userId invalido", function()
	local client = newClient(newHttp({}))
	local ok, _, code = client:GetIdentity("123")
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
end)

H:test("RA-08 falha parcial de divisao nao derruba a identidade", function()
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local original = http.JSONDecode
	function http:JSONDecode(key)
		if key == "division" then
			error("timeout")
		end
		return original(self, key)
	end
	local client = newClient(http)
	local ok, identity = client:GetIdentity(123)
	Harness.truthy(ok)
	Harness.equal(identity.patente, "[Sd]")
	Harness.equal(identity.division, "N/A")
end)

H:test("PR-09 orcamento total: 4 rotas nunca passam do timeout", function()
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local spawnCalls = 0
	local client, clock = newClient(http, {
		timeout = 2,
		requestTimeout = 2,
		spawn = function(callback)
			spawnCalls += 1
			if spawnCalls == 1 then
				callback() -- so a patente responde; as demais penduram
			end
		end,
	})
	local ok, identity = client:GetIdentity(123)
	Harness.truthy(ok)
	Harness.equal(identity.patente, "[Sd]")
	Harness.equal(identity.division, "N/A")
	Harness.truthy(clock.value <= 2 + 0.001, "orcamento total respeitado: " .. tostring(clock.value))
end)

H:test("PR-09 cache curto evita repetir as 4 chamadas", function()
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local client, clock = newClient(http)
	Harness.truthy(client:GetIdentity(123))
	Harness.equal(http.calls, 4)
	Harness.truthy(client:GetIdentity(123))
	Harness.equal(http.calls, 4, "cache dentro do TTL")
	clock.value += 61
	Harness.truthy(client:GetIdentity(123))
	Harness.equal(http.calls, 8, "TTL expirado refaz as 4 rotas")
end)

H:test("PR-09 retry controlado: 1 repeticao apos falha e depois sucesso", function()
	local attempts = 0
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local original = http.GetAsync
	function http:GetAsync(url)
		if string.find(url, "/patente/", 1, true) then
			attempts += 1
			if attempts == 1 then
				error("falha transitoria")
			end
		end
		return original(self, url)
	end
	local client = newClient(http, { retries = 1 })
	local ok, identity = client:GetIdentity(123)
	Harness.truthy(ok)
	Harness.equal(identity.patente, "[Sd]")
	Harness.equal(attempts, 2)
end)

H:test("PR-09 Invalidate limpa o cache", function()
	local http = newHttp({ patente = { ["return"] = "[Sd]" } })
	local client = newClient(http)
	Harness.truthy(client:GetIdentity(123))
	Harness.equal(http.calls, 4)
	client:Invalidate(123)
	Harness.truthy(client:GetIdentity(123))
	Harness.equal(http.calls, 8)
end)

H:finish()
