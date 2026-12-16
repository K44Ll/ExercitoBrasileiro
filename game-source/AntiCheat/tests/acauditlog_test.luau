-- Testes de ACAuditLog: registro, sanitizacao, limite de 2 KB, buffer,
-- persistencia versionada, indice por UID, RTBF e expurgo.
local Harness = require("./harness")
local ACEvidence = require("../src/ACEvidence")
local ACAuditLog = require("../src/ACAuditLog")

local H = Harness.new("Audit")

local NOW = 1700000000
local SESSION = "srv1"

local function newLog(overrides)
	local options = {
		codec = ACEvidence,
		clock = function()
			return NOW
		end,
		hmacKey = "chave-de-teste",
		sessionId = SESSION,
	}
	for key, value in overrides or {} do
		options[key] = value
	end
	return ACAuditLog.New(options)
end

local function evidence(overrides)
	local spec = {
		timestamp = NOW,
		userId = 123,
		category = "Combat",
		source = "ServerScriptService.ACS_Server.Damage",
		ruleId = "COMBAT_DMG_NO_LOS",
		severity = "high",
		data = { distancia = 300 },
	}
	for key, value in overrides or {} do
		spec[key] = value
	end
	return ACEvidence.New(spec)
end

H:test("AU-01 registro valido e sequencia", function()
	local log = newLog()
	local first = log:Record(evidence())
	local second = log:Record(evidence())
	Harness.truthy(first ~= nil, "id do primeiro")
	Harness.truthy(first ~= second, "ids distintos")
	Harness.equal(log:GetBuffered(), 2)
	local records = log:PeekBuffer()
	Harness.equal(records[1].seq, 1)
	Harness.equal(records[2].seq, 2)
	Harness.equal(records[1].uid, 123)
	Harness.equal(records[1].cat, "Combat")
	Harness.equal(records[1].v, 1)
end)

H:test("AU-02 evidencia invalida e rejeitada", function()
	local log = newLog()
	Harness.equal(log:Record({}), nil)
	Harness.equal(log:Record(nil), nil)
	Harness.equal(log:Record("texto"), nil)
	Harness.equal(log:GetBuffered(), 0)
end)

H:test("AU-03 extra e sanitizado por allowlist", function()
	local log = newLog()
	Harness.truthy(log:Record(evidence(), {
		caseId = "../../etc",
		admin = 1.5,
		verdict = "hack",
		action = "ban_perm",
		meta = { webhook = "https://x", n = 1 },
	}))
	local record = log:PeekBuffer()[1]
	Harness.equal(record.caseId, nil)
	Harness.equal(record.admin, nil)
	Harness.equal(record.verdict, nil)
	Harness.equal(record.action, "ban_perm")
	Harness.equal(record.meta.webhook, "<redigido>")
	Harness.equal(record.meta.n, 1)
end)

H:test("AU-04 registro inteiro cabe em 2 KB", function()
	-- Dados proximos do teto do ACEvidence: o registro inteiro ainda precisa caber.
	local big = {}
	for index = 1, 8 do
		big["k" .. index] = string.rep("B", 240)
	end
	local log = newLog()
	Harness.truthy(log:Record(evidence({ data = big }), { meta = { origem = "teste" } }))
	local record = log:PeekBuffer()[1]
	Harness.truthy(ACEvidence.SizeOf(record) <= 2048, "tamanho do registro")
	Harness.truthy(record.meta and record.meta.truncated, "marca de truncamento")
end)

H:test("AU-05 flush grava parte versionada e indices", function()
	local store = ACAuditLog.NewMemoryStore()
	local log = newLog({ store = store })
	log:Record(evidence(), { caseId = "C202612160001" })
	local written, err = log:Flush()
	Harness.equal(written, 1)
	Harness.equal(err, nil)
	Harness.equal(log:GetBuffered(), 0)

	local part = store:GetAsync("log/" .. SESSION .. "/1")
	Harness.equal(#part.registros, 1)
	Harness.equal(part.versao, 1)

	local session = store:GetAsync("ses/" .. SESSION)
	Harness.equal(session.ultimaParte, 1)

	local user = store:GetAsync("usr/123")
	Harness.equal(#user.refs, 1)
	Harness.equal(user.refs[1].id, part.registros[1].id)
	Harness.equal(user.casos[1], "C202612160001")
	Harness.equal(#user.uidHash, 64)
end)

H:test("AU-06 falha no flush preserva o buffer", function()
	local store = ACAuditLog.NewMemoryStore()
	local original = store.UpdateAsync
	local failures = 1
	store.UpdateAsync = function(self, key, transform)
		if failures > 0 then
			failures -= 1
			error("indisponivel")
		end
		return original(self, key, transform)
	end
	local log = newLog({ store = store })
	log:Record(evidence())
	local written, err = log:Flush()
	Harness.equal(written, 0)
	Harness.contains(err, "indisponivel")
	Harness.equal(log:GetBuffered(), 1)
	Harness.equal(log:Flush(), 1)
	Harness.equal(log:GetBuffered(), 0)
end)

H:test("AU-07 parte cheia avanca para a proxima", function()
	local store = ACAuditLog.NewMemoryStore()
	local log = newLog({ store = store, maxRecordsPerPart = 2, maxBufferRecords = 2 })
	log:Record(evidence())
	log:Record(evidence())
	log:Flush()
	log:Record(evidence())
	log:Record(evidence())
	log:Flush()
	Harness.equal(#store:GetAsync("log/" .. SESSION .. "/1").registros, 2)
	Harness.equal(#store:GetAsync("log/" .. SESSION .. "/2").registros, 2)
	Harness.equal(log:Stats().parte, 2)
end)

H:test("AU-08 versao incrementa a cada flush", function()
	local store = ACAuditLog.NewMemoryStore()
	local log = newLog({ store = store })
	log:Record(evidence())
	log:Flush()
	log:Record(evidence())
	log:Flush()
	local part = store:GetAsync("log/" .. SESSION .. "/1")
	Harness.equal(part.versao, 2)
	Harness.equal(#part.registros, 2)
end)

H:test("AU-09 HMAC deterministico e sensivel a chave", function()
	local first = newLog({ hmacKey = "a" })
	local second = newLog({ hmacKey = "b" })
	Harness.equal(first:HashUid(7), first:HashUid(7))
	Harness.truthy(first:HashUid(7) ~= second:HashUid(7), "chaves diferentes")
	Harness.equal(#first:HashUid(7), 64)
	Harness.equal(ACAuditLog.New({ codec = ACEvidence, sessionId = SESSION }):HashUid(7), nil)
end)

H:test("AU-10 RTBF redige registros e apaga indice", function()
	local store = ACAuditLog.NewMemoryStore()
	local log = newLog({ store = store })
	log:Record(evidence(), { caseId = "C202612160001" })
	log:Flush()

	local handled = {}
	local summary, err = log:EraseUser(123, {
		caseHandler = function(caseId, uidHash)
			handled[caseId] = uidHash
			return true
		end,
	})
	Harness.equal(err, nil)
	Harness.equal(summary.eventos, 1)
	Harness.equal(summary.casos, 1)
	Harness.equal(store:GetAsync("usr/123"), nil)
	Harness.equal(handled.C202612160001, log:HashUid(123))

	local record = store:GetAsync("log/" .. SESSION .. "/1").registros[1]
	Harness.equal(record.uid, 0)
	Harness.equal(record.uidHash, log:HashUid(123))
	Harness.equal(record.src, "<redigido>")
	Harness.equal(record.data["<redigido>"], true)
	Harness.equal(record.data.distancia, nil)
end)

H:test("AU-11 RTBF sem chave falha", function()
	local log = ACAuditLog.New({ codec = ACEvidence, sessionId = SESSION })
	local summary, err = log:EraseUser(123)
	Harness.equal(summary, nil)
	Harness.contains(err, "hmacKey")
end)

H:test("AU-12 expurgo remove dias fora da retencao", function()
	local store = ACAuditLog.NewMemoryStore()
	local current = NOW
	local log = newLog({
		store = store,
		clock = function()
			return current
		end,
		retentionDays = 30,
	})
	log:Record(evidence())
	log:Flush()
	Harness.truthy(store:GetAsync("log/" .. SESSION .. "/1") ~= nil, "antes")
	current = NOW + 31 * 86400
	local removed = log:PurgeExpired()
	Harness.equal(removed, 1)
	Harness.equal(store:GetAsync("log/" .. SESSION .. "/1"), nil)
end)

H:test("AU-13 modo memoria sem store", function()
	local log = newLog()
	log:Record(evidence())
	Harness.equal(log:Flush(), 1)
	local part = log:ReadPart(SESSION, 1)
	Harness.truthy(part ~= nil, "parte em memoria")
	Harness.equal(#part.registros, 1)
end)

H:test("AU-14 limites de buffer descartam o mais antigo", function()
	local log = newLog({ maxBufferRecords = 2, maxRecordsPerPart = 2 })
	log:Record(evidence())
	log:Record(evidence())
	log:Record(evidence())
	Harness.equal(log:GetBuffered(), 2)
	Harness.equal(log:Stats().descartados, 1)
end)

H:test("AU-15 RecordSystem e sanitizado", function()
	local log = newLog()
	Harness.truthy(log:RecordSystem("PRIVACY_PURGE", { partes = 1, webhook = "x" }))
	local record = log:PeekBuffer()[1]
	Harness.equal(record.uid, 0)
	Harness.equal(record.rule, "PRIVACY_PURGE")
	Harness.equal(record.data.webhook, "<redigido>")
	Harness.equal(record.data.partes, 1)
	Harness.equal(log:RecordSystem("", {}), nil)
end)

H:test("AU-16 SHA-256 e HMAC com vetores conhecidos", function()
	Harness.equal(ACAuditLog.Sha256(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
	Harness.equal(ACAuditLog.Sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
	Harness.equal(
		ACAuditLog.Hmac("key", "The quick brown fox jumps over the lazy dog"),
		"f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8"
	)
end)

H:test("AU-17 stats refletem o estado", function()
	local log = newLog()
	log:Record(evidence())
	local stats = log:Stats()
	Harness.equal(stats.registrados, 1)
	Harness.equal(stats.gravados, 0)
	Harness.equal(stats.buffer, 1)
	Harness.equal(stats.sessao, SESSION)
end)

H:finish()
