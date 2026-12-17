-- Testes do AuditService (contrato AUD-01..07) - revisao pos code review.
-- Usa a instancia real de ACAuditLog (AntiCheat/src) injetada no construtor,
-- como no contrato: o AuditService nunca cria uma copia do modulo.
local Harness = require("./testkit_farias")
local ACAuditLog = require("../../AntiCheat/src/ACAuditLog")
local ACEvidence = require("../../AntiCheat/src/ACEvidence")
local AuditService = require("../src/AuditService")

local H = Harness.new("Audit")

local function newPermissions(allowed)
	return {
		Has = function(_self, _player, permission)
			return allowed[permission] == true
		end,
	}
end

local function newEvents()
	local api = { list = {} }
	function api:Emit(name, payload)
		table.insert(self.list, { name = name, payload = payload })
	end
	return api
end

local function newService(options)
	options = options or {}
	local store = options.store or ACAuditLog.NewMemoryStore()
	local svc = AuditService.new({
		auditLogModule = ACAuditLog,
		codec = ACEvidence,
		store = store,
		events = options.events,
		permissions = options.permissions,
		clock = options.clock,
		hmacKey = options.hmacKey,
		sessionId = options.sessionId or "test",
		maxBufferRecords = options.maxBufferRecords,
		rejectWhenFull = options.rejectWhenFull,
		allowSystemErase = options.allowSystemErase,
	})
	return svc, store
end

-- Handle fiel ao DataService.OpenGlobalStore: SO Get/Set/Update/Remove.
local function newGlobalHandle()
	local data = {}
	local handle = { data = data, failKeys = {} }
	local function copy(value)
		if type(value) ~= "table" then
			return value
		end
		local out = {}
		for key, child in pairs(value) do
			out[key] = copy(child)
		end
		return out
	end
	function handle:Get(key)
		if self.failKeys[key] then
			return nil -- falha de leitura indistinguivel de ausencia no handle real
		end
		return copy(data[key])
	end
	function handle:Set(key, value)
		data[key] = copy(value)
		return true
	end
	function handle:Update(key, transform)
		local old = copy(data[key])
		local new = transform(old)
		if new == nil then
			return nil
		end
		data[key] = copy(new)
		return copy(new)
	end
	function handle:Remove(key)
		local existed = data[key] ~= nil
		data[key] = nil
		return existed
	end
	return handle
end

local function spec(overrides)
	local base = {
		category = "Admin",
		type = "admin.command",
		actor = { kind = "player", uid = 10 },
		target = { kind = "player", uid = 20 },
		action = "give",
		outcome = "success",
		severity = "medium",
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

H:test("AUD-A Record grava na instancia unica do ACAuditLog", function()
	local events = newEvents()
	local svc = newService({ events = events })
	local id = svc:Record(spec())
	Harness.truthy(type(id) == "string")
	local buffer = svc:PeekBuffer()
	Harness.equal(#buffer, 1)
	Harness.equal(buffer[1].cat, "Admin")
	Harness.equal(buffer[1].rule, "admin.command")
	Harness.equal(buffer[1].uid, 10)
	Harness.equal(buffer[1].meta.categoria, "Admin")
	Harness.equal(events.list[1].name, "Audit.Recorded")
end)

H:test("AUD-B atalhos de dominio", function()
	local svc = newService()
	local player = Harness.player(10)
	local target = Harness.player(20)
	Harness.truthy(svc:RecordAdmin(player, "ban", target, "success", { reason = "teste" }))
	Harness.truthy(svc:RecordEconomy(player, "credit", 100, "Admin", { opId = "op-1", balanceAfter = 100 }))
	Harness.truthy(svc:RecordPermission(player, target, "admin.commands", "grant"))
	Harness.truthy(svc:RecordData(target, "save", "failed", { store = "profile_v2" }))
	local buffer = svc:PeekBuffer()
	Harness.equal(#buffer, 4)
	Harness.equal(buffer[1].cat, "Admin")
	Harness.equal(buffer[2].cat, "Economy")
	Harness.equal(buffer[3].cat, "Admin")
	Harness.equal(buffer[4].cat, "DataStore")
end)

H:test("QUAL-05 Record retorna so o id (nil na falha) e emite Audit.Rejected", function()
	local events = newEvents()
	local svc = newService({ events = events })
	Harness.equal(type(svc:Record(spec())), "string")
	Harness.equal(svc:Record(spec({ category = "Hacker" })), nil)
	local rejected = nil
	for _, event in events.list do
		if event.name == "Audit.Rejected" then
			rejected = event
		end
	end
	Harness.truthy(rejected ~= nil)
	Harness.equal(rejected.payload.reason, "INVALID_ARG")
	Harness.equal(svc:Stats().rejected, 1)
end)

H:test("AUD-C specs invalidas sao rejeitadas", function()
	local svc = newService()
	Harness.equal(svc:Record(spec({ category = "Hacker" })), nil)
	Harness.equal(svc:Record(spec({ actor = { kind = "deus" } })), nil)
	Harness.equal(svc:Record(spec({ outcome = "talvez" })), nil)
	Harness.equal(svc:Record(spec({ detail = { nested = { a = 1 } } })), nil)
	Harness.equal(svc:Record(spec({ detail = { texto = string.rep("x", 300) } })), nil)
	Harness.equal(svc:Record(spec({ severity = "urgente" })), nil)
	Harness.equal(svc:Record(spec({ type = "" })), nil)
	Harness.equal(#svc:PeekBuffer(), 0)
	Harness.equal(svc:Stats().rejected, 7)
end)

H:test("AUD-03 detalhe e redigido e sanitizado", function()
	local svc = newService()
	local id = svc:Record(spec({
		detail = { password = "segredo", webhook = "https://x", motivo = "teste" },
	}))
	Harness.truthy(id ~= nil)
	local record = svc:PeekBuffer()[1]
	Harness.equal(record.data.detail.password, "<redigido>")
	Harness.equal(record.data.detail.webhook, "<redigido>")
	Harness.equal(record.data.detail.motivo, "teste")
end)

H:test("AUD-04 buffer cheio descarta o mais antigo e expoe contador", function()
	local svc = newService({ maxBufferRecords = 2 })
	svc:Record(spec({ type = "admin.um" }))
	svc:Record(spec({ type = "admin.dois" }))
	svc:Record(spec({ type = "admin.tres" }))
	local stats = svc:Stats()
	Harness.equal(stats.registrados, 3)
	Harness.equal(stats.descartados, 1)
	Harness.equal(#svc:PeekBuffer(), 2)
end)

H:test("AUD-04b rejectWhenFull retorna BUFFER_FULL", function()
	local svc = newService({ maxBufferRecords = 1, rejectWhenFull = true })
	Harness.truthy(svc:Record(spec()))
	Harness.equal(svc:Record(spec()), nil)
	Harness.equal(svc:Stats().rejected, 1)
end)

H:test("AUD-05 Query sem audit.read e negado e registrado", function()
	local svc = newService({ permissions = newPermissions({}) })
	local ok, code = svc:Query({ requester = Harness.player(1) })
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	local buffer = svc:PeekBuffer()
	Harness.equal(buffer[1].rule, "audit.query.denied")
end)

H:test("AUD-06 Query autorizado filtra por categoria/tipo", function()
	local permissions = newPermissions({ ["audit.read"] = true })
	local svc = newService({ permissions = permissions })
	svc:Record(spec({ type = "admin.ban" }))
	svc:Record(spec({ type = "admin.give" }))
	svc:Record(spec({ category = "Economy", type = "economy.credit" }))
	local written, err = svc:Flush()
	Harness.equal(err, nil)
	Harness.truthy(written >= 3)

	local admin = Harness.player(99)
	local ok, records = svc:Query({ category = "Admin", requester = admin }, 10)
	Harness.truthy(ok)
	Harness.equal(#records, 2)
	local one, filtered = svc:Query({ type = "economy.credit", requester = admin }, 10)
	Harness.truthy(one)
	Harness.equal(#filtered, 1)
end)

H:test("PR-07 Query usa o handle global do DataService (Get/Set/Update/Remove)", function()
	local handle = newGlobalHandle()
	Harness.equal(handle.GetAsync, nil, "handle fiel: sem GetAsync")
	local permissions = newPermissions({ ["audit.read"] = true })
	local svc = newService({ store = handle, permissions = permissions })
	svc:Record(spec({ type = "admin.ban" }))
	svc:Record(spec({ type = "admin.give" }))
	local written, err = svc:Flush()
	Harness.equal(err, nil)
	Harness.truthy(written >= 2)

	local ok, records = svc:Query({ category = "Admin", requester = Harness.player(1) }, 10)
	Harness.truthy(ok, "Query nao pode quebrar com o handle real")
	Harness.equal(#records, 2)
end)

H:test("N-06 Query devolve STORE_UNAVAILABLE quando a leitura falha no meio", function()
	local handle = newGlobalHandle()
	local permissions = newPermissions({ ["audit.read"] = true })
	local svc = newService({ store = handle, permissions = permissions })
	svc:Record(spec({ type = "admin.ban" }))
	svc:Flush()
	handle.failKeys["log/test/1"] = true
	local ok, code = svc:Query({ requester = Harness.player(1) })
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
end)

H:test("PR-07 store incompativel e recusado no construtor", function()
	local ok = pcall(function()
		AuditService.new({
			auditLogModule = ACAuditLog,
			codec = ACEvidence,
			store = { Foo = function() end },
		})
	end)
	Harness.falsy(ok)
end)

H:test("AUD-06b Query sem store retorna STORE_UNAVAILABLE", function()
	local permissions = newPermissions({ ["audit.read"] = true })
	local svc = AuditService.new({
		auditLogModule = ACAuditLog,
		codec = ACEvidence,
		permissions = permissions,
	})
	local ok, code = svc:Query({ requester = Harness.player(1) })
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
end)

H:test("PR-06 EraseUser sem ator e negado por padrao", function()
	local svc = newService({ hmacKey = "chave-de-teste" })
	local ok, code = svc:EraseUser(42)
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
	local denial = nil
	for _, record in svc:PeekBuffer() do
		if record.rule == "privacy.erase.denied" then
			denial = record
		end
	end
	Harness.truthy(denial ~= nil, "negacao registrada")
end)

H:test("PR-06 EraseUser com data.erase e autorizado", function()
	local svc = newService({
		hmacKey = "chave-de-teste",
		permissions = newPermissions({ ["data.erase"] = true }),
	})
	local ok = svc:EraseUser(42, Harness.player(1))
	Harness.truthy(ok)
end)

H:test("PR-06 EraseUser com ator sem permissao e negado", function()
	local svc = newService({
		hmacKey = "chave-de-teste",
		permissions = newPermissions({}),
	})
	local ok, code = svc:EraseUser(42, Harness.player(1))
	Harness.falsy(ok)
	Harness.equal(code, "DENIED")
end)

H:test("PR-06 token de sistema explicito (allowSystemErase)", function()
	local svc = newService({ hmacKey = "chave-de-teste", allowSystemErase = true })
	local ok = svc:EraseUser(42, "system")
	Harness.truthy(ok)
end)

H:test("AUD-07 EraseUser redige indice preservando veredito agregado", function()
	local store = ACAuditLog.NewMemoryStore()
	local svc = newService({
		store = store,
		hmacKey = "chave-de-teste",
		permissions = newPermissions({ ["data.erase"] = true }),
	})
	local uid = 42
	svc:Record(spec({ actor = { kind = "player", uid = uid }, target = { kind = "none" } }))
	svc:Record(spec({ actor = { kind = "player", uid = uid }, target = { kind = "none" }, outcome = "denied" }))
	svc:Flush()
	local index = store:GetAsync("usr/" .. tostring(uid))
	Harness.truthy(index ~= nil, "indice criado no flush")

	local ok = svc:EraseUser(uid, Harness.player(1))
	Harness.truthy(ok)
	Harness.equal(store:GetAsync("usr/" .. tostring(uid)), nil, "indice apagado")

	local part = store:GetAsync("log/test/1")
	local redacted = 0
	for _, record in part.registros do
		if record.redigido then
			redacted += 1
			Harness.equal(record.uid, 0, "uid removido")
			Harness.equal(record.cat, "Admin", "categoria preservada")
			Harness.equal(record.rule, "admin.command", "tipo preservado")
			Harness.equal(record.data["<redigido>"], true)
		end
	end
	Harness.equal(redacted, 2, "veredito/registros preservados e redigidos")
end)

H:test("AUD-06c Flush reporta TIMEOUT quando estoura o orcamento", function()
	local ticks = 0
	local clock = function()
		ticks += 1
		return ticks
	end
	local svc = newService({ clock = clock })
	svc:Record(spec())
	local written, code = svc:Flush(0)
	Harness.truthy(written >= 1)
	Harness.equal(code, "TIMEOUT")
end)

H:test("AUD-D PurgeExpired delega ao engine", function()
	local svc = newService()
	svc:Record(spec())
	svc:Flush()
	local removed = svc:PurgeExpired()
	Harness.equal(type(removed), "number")
end)

H:test("AUD-02 Record nao cede e e rapido", function()
	local svc = newService()
	local started = os.clock()
	for index = 1, 2000 do
		svc:Record(spec({ type = "admin.perf" .. tostring(index % 10) }))
	end
	local elapsed = os.clock() - started
	print(("      AUD-02 2000 Records: %.1f ms (media %.3f ms)"):format(elapsed * 1000, elapsed * 1000 / 2000))
	Harness.truthy(elapsed < 2, ("2000 Records em %.3fs (media %.3f ms)"):format(elapsed, elapsed / 2))
end)

H:finish()
