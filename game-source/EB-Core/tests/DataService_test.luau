-- Testes do DataService em Lune puro (sem servicos do Roblox).
-- Cobre: migracao (DATA-04), falha de leitura (DATA-07), session lock (DATA-02),
-- fila de save (DATA-08), Update/Set/Get, stores globais, sessao e release.
-- Correcoes do review (10 - Review do EB Core): PR-01, PR-04, PR-05, PR-11.
local Harness = require("./harness")
local Fakes = require("./fakes")
local DataService = require("../src/DataService")

local H = Harness.new("Data")
local P = Fakes.player(1)

local function makeService(store, clock, options)
	options = options or {}
	local events = Fakes.eventSink()
	local service = DataService.new({
		Events = events,
		Stores = {
			GetStore = function(_self, _name)
				return store
			end,
		},
		Clock = clock.now,
		WallClock = clock.wall,
		Sleep = clock.sleep,
		IsPlayer = Fakes.isPlayer,
		GenerateId = options.GenerateId or function()
			return "job-A"
		end,
	})
	if options.namespaces then
		for _, entry in ipairs(options.namespaces) do
			service:RegisterNamespace(entry[1], entry[2])
		end
	else
		service:RegisterNamespace("wallet", { version = 1, default = { amount = 0 } })
	end
	service:Start()
	return service, events
end

H:test("DATA-04 migracao v0 {Dinheiro} -> wallet v1 e idempotente", function()
	local clock = Fakes.clock()
	local store = Fakes.store({ ["profile_v2/1"] = { Dinheiro = 100 } })
	local migrates = 0
	local walletSpec = {
		version = 1,
		default = { amount = 0 },
		migrate = function(old, _fromVersion)
			migrates += 1
			local amount = 0
			if type(old) == "table" then
				if old.Dinheiro ~= nil then
					amount = old.Dinheiro
				elseif old.amount ~= nil then
					amount = old.amount
				end
			end
			return { amount = amount }
		end,
	}
	local service = makeService(store, clock, { namespaces = { { "wallet", walletSpec } } })
	Harness.truthy(service:LoadProfile(P))
	Harness.equal(service:Get(P, "wallet").amount, 100)
	Harness.equal(migrates, 1)
	Harness.truthy(service:Save(P))

	local raw = store:Raw("profile_v2/1")
	Harness.equal(raw.namespaces.wallet.amount, 100)
	Harness.equal(raw.__meta.namespaceVersions.wallet, 1)

	clock.advance(301) -- lock da primeira sessao expira
	local service2 = makeService(store, clock, { namespaces = { { "wallet", walletSpec } } })
	Harness.truthy(service2:LoadProfile(P))
	Harness.equal(service2:Get(P, "wallet").amount, 100)
	Harness.equal(migrates, 1, "migrate nao roda de novo com a versao atual")
end)

H:test("DATA-07 falha de leitura nao grava perfil vazio por cima", function()
	local clock = Fakes.clock()
	local original = {
		namespaces = { wallet = { amount = 7 } },
		__meta = { namespaceVersions = { wallet = 1 } },
	}
	local store = Fakes.store({ ["profile_v2/1"] = original })
	store.failNext = 10 -- todas as tentativas de retry falham
	local service = makeService(store, clock)

	local ok, code = service:LoadProfile(P)
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
	Harness.falsy(service:IsLoaded(P))
	Harness.equal(service:GetProfile(P), nil)
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 7, "dado original preservado")
end)

H:test("DATA-02 session lock: LOCKED e depois SESSION_REPLACED", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local A = makeService(store, clock, { GenerateId = function()
		return "job-A"
	end })
	local B = makeService(store, clock, { GenerateId = function()
		return "job-B"
	end })

	Harness.truthy(A:LoadProfile(P))
	local okB, codeB = B:LoadProfile(P)
	Harness.falsy(okB)
	Harness.equal(codeB, "LOCKED")

	clock.advance(301)
	Harness.truthy(B:LoadProfile(P))

	local okA, codeA = A:Save(P)
	Harness.falsy(okA)
	Harness.equal(codeA, "SESSION_REPLACED")
	Harness.truthy(B:Save(P))
end)

H:test("DATA-02 segundo servidor nao sobrescreve o primeiro", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local A = makeService(store, clock, { GenerateId = function()
		return "A"
	end })
	local B = makeService(store, clock, { GenerateId = function()
		return "B"
	end })

	Harness.truthy(A:LoadProfile(P))
	Harness.truthy(A:Set(P, "wallet", { amount = 42 }))
	Harness.falsy(B:LoadProfile(P))
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 42)

	clock.advance(301)
	Harness.truthy(B:LoadProfile(P))
	Harness.equal(B:Get(P, "wallet").amount, 42)
end)

H:test("PR-01 lock usa tempo de parede entre servidores com clocks locais diferentes", function()
	local wall = Fakes.wall(1700000000)
	local clockA = Fakes.clock(0, wall)
	local clockB = Fakes.clock(950000, wall) -- os.clock local totalmente diferente
	local store = Fakes.store({})
	local A = makeService(store, clockA, { GenerateId = function()
		return "A"
	end })
	local B = makeService(store, clockB, { GenerateId = function()
		return "B"
	end })

	Harness.truthy(A:LoadProfile(P))
	-- Com o bug antigo (os.clock), B julgaria o lock expirado e reivindicaria.
	local okB, codeB = B:LoadProfile(P)
	Harness.falsy(okB, "lock ativo reconhecido apesar do clock local de B")
	Harness.equal(codeB, "LOCKED")

	wall.advance(301)
	Harness.truthy(B:LoadProfile(P))
	local okA, codeA = A:Save(P)
	Harness.falsy(okA)
	Harness.equal(codeA, "SESSION_REPLACED")

	-- Terceiro servidor com clock local MENOR que o de B: o lock de B segue ativo.
	local clockC = Fakes.clock(0, wall)
	local C = makeService(store, clockC, { GenerateId = function()
		return "C"
	end })
	local okC, codeC = C:LoadProfile(P)
	Harness.falsy(okC, "lock nao parece eterno com clock local menor")
	Harness.equal(codeC, "LOCKED")
end)

H:test("PR-01 lock no formato antigo (os.clock) expira em vez de prender", function()
	local clock = Fakes.clock()
	local store = Fakes.store({
		["profile_v2/1"] = {
			__meta = { sessionLock = { sessionId = "legado", time = 12345 } },
		},
	})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))
	Harness.truthy(service:GetSession(P) ~= nil)
end)

H:test("PR-05 Start recusa sem GenerateId unico", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = DataService.new({
		Stores = {
			GetStore = function()
				return store
			end,
		},
		Clock = clock.now,
		WallClock = clock.wall,
		Sleep = clock.sleep,
		IsPlayer = Fakes.isPlayer,
	})
	local ok, code = service:Start()
	Harness.falsy(ok)
	Harness.equal(code, "INVALID_ARG")
	local okLoad, codeLoad = service:LoadProfile(P)
	Harness.falsy(okLoad)
	Harness.equal(codeLoad, "INVALID_ARG")

	-- Ids distintos => sessionIds distintos mesmo com clock local identico.
	local A = makeService(store, clock, { GenerateId = function()
		return "A"
	end })
	Harness.truthy(A:LoadProfile(P))
	local store2 = Fakes.store({})
	local B = makeService(store2, clock, { GenerateId = function()
		return "B"
	end })
	Harness.truthy(B:LoadProfile(P))
	Harness.truthy(A:GetSession(P).sessionId ~= B:GetSession(P).sessionId)
end)

H:test("PR-04 Release salva, libera o lock e permite rejoin imediato", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local A = makeService(store, clock, { GenerateId = function()
		return "A"
	end })
	Harness.truthy(A:LoadProfile(P))
	Harness.truthy(A:Set(P, "wallet", { amount = 42 }))

	local ok, code = A:Release(P)
	Harness.truthy(ok)
	Harness.equal(code, nil)
	Harness.falsy(A:IsLoaded(P))
	Harness.equal(store:Raw("profile_v2/1").__meta.sessionLock, nil, "lock liberado")

	-- Outro servidor entra de imediato, sem esperar os 300 s.
	local B = makeService(store, clock, { GenerateId = function()
		return "B"
	end })
	Harness.truthy(B:LoadProfile(P))
	Harness.equal(B:Get(P, "wallet").amount, 42)
end)

H:test("PR-04 Release durante save em voo drena a fila e libera", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))
	Harness.truthy(service:Set(P, "wallet", { amount = 7 }))

	local releaseResult = nil
	store.onUpdate = function()
		if store.onUpdate == nil then
			return
		end
		store.onUpdate = nil
		releaseResult = { service:Release(P) }
	end
	Harness.truthy(service:Save(P))
	Harness.truthy(releaseResult[1])
	Harness.equal(releaseResult[2], "PENDING")
	Harness.falsy(service:IsLoaded(P))
	Harness.equal(store:Raw("profile_v2/1").__meta.sessionLock, nil)
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 7)
end)

H:test("PR-04 rejoin substitui a sessao e o Release antigo nao apaga a nova", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	local P1 = Fakes.player(1)
	local P2 = Fakes.player(1) -- mesmo usuario, novo objeto Player (rejoin)
	Harness.truthy(service:LoadProfile(P1))
	Harness.truthy(service:LoadProfile(P2))
	Harness.truthy(service:GetSession(P2) ~= nil)

	local ok, code = service:Release(P1)
	Harness.falsy(ok)
	Harness.equal(code, "SESSION_REPLACED")
	Harness.truthy(service:IsLoaded(P2))
end)

H:test("PR-11 Update reverte em qualquer falha de save (retry nao aplica 2x)", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))

	store.failNext = 10
	local ok, code = service:Update(P, "wallet", function(old)
		return { amount = old.amount + 10 }
	end)
	Harness.falsy(ok)
	Harness.equal(code, "SAVE_FAILED")
	Harness.equal(service:Get(P, "wallet").amount, 0, "revertido")

	store.failNext = 0
	Harness.truthy(service:Update(P, "wallet", function(old)
		return { amount = old.amount + 10 }
	end))
	Harness.equal(service:Get(P, "wallet").amount, 10, "aplicado uma vez")
end)

H:test("DATA-08 fila: 1 save em voo, profundidade 5, excedente THROTTLED", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))

	local results = {}
	local fired = false
	store.onUpdate = function()
		if fired then
			return
		end
		fired = true
		store.onUpdate = nil
		for index = 1, 6 do
			local ok, code = service:Set(P, "wallet", { amount = index })
			table.insert(results, { ok = ok, code = code })
		end
	end

	Harness.truthy(service:Save(P))
	Harness.equal(#results, 6)
	for index = 1, 5 do
		-- PR-12: enfileirado nao e sucesso; o resultado final vem por evento.
		Harness.falsy(results[index].ok, "pedido " .. index .. " nao e sucesso")
		Harness.equal(results[index].code, "QUEUED")
	end
	Harness.falsy(results[6].ok)
	Harness.equal(results[6].code, "THROTTLED")
end)

H:test("PR-12 Save respeita o timeout e nao dorme alem do orcamento", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))

	store.failNext = 10
	local started = clock.now()
	local ok, code = service:Save(P, 0.1)
	Harness.falsy(ok)
	Harness.equal(code, "TIMEOUT")
	Harness.truthy(clock.now() - started <= 0.1 + 0.001, "nao esperou o backoff de 0.5 s")
end)

H:test("PR-12 AwaitProfile respeita o timeout total mesmo com store lento", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	store.failNext = 10

	local started = clock.now()
	local result = service:AwaitProfile(P, 0.05)
	Harness.equal(result, nil)
	local elapsed = clock.now() - started
	Harness.truthy(elapsed >= 0.05, "esperou o orcamento")
	Harness.truthy(elapsed <= 0.2, "nao estourou para os 10 s padrao")
end)

H:test("PR-20 valor persistido corrompido nao vira default gravado por cima", function()
	local clock = Fakes.clock()
	local store = Fakes.store({ ["profile_v2/1"] = "corrompido" })
	local service = makeService(store, clock)

	local ok, code = service:LoadProfile(P)
	Harness.falsy(ok)
	Harness.equal(code, "SCHEMA_UNSUPPORTED")
	Harness.falsy(service:IsLoaded(P))
	Harness.equal(store:Raw("profile_v2/1"), "corrompido", "dado original preservado")
end)

H:test("PR-20 validate roda no load e dado invalido e rejeitado", function()
	local clock = Fakes.clock()
	local store = Fakes.store({
		["profile_v2/1"] = {
			namespaces = { wallet = { amount = -5 } },
			__meta = { namespaceVersions = { wallet = 1 } },
		},
	})
	local service = makeService(store, clock, {
		namespaces = {
			{ "wallet", {
				version = 1,
				default = { amount = 0 },
				validate = function(value)
					if type(value) ~= "table" or type(value.amount) ~= "number" or value.amount < 0 then
						return false, "amount invalido"
					end
					return true, nil
				end,
			} },
		},
	})

	local ok, code = service:LoadProfile(P)
	Harness.falsy(ok)
	Harness.equal(code, "SCHEMA_UNSUPPORTED")
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, -5, "dado original preservado")
end)

H:test("N-01 drenagem de Release pendente nao apaga a sessao do rejoin", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	local P1 = Fakes.player(1)
	local P2 = Fakes.player(1) -- mesmo usuario, novo objeto Player (rejoin)
	Harness.truthy(service:LoadProfile(P1))
	Harness.truthy(service:Set(P1, "wallet", { amount = 10 }))

	local releaseResult = nil
	local rejoinResult = nil
	local fired = false
	store.onUpdate = function()
		if fired then
			return
		end
		fired = true
		store.onUpdate = nil
		releaseResult = { service:Release(P1) }
		rejoinResult = { service:LoadProfile(P2) }
	end

	local outerOk, outerCode = service:Save(P1)
	-- O save externo pertence a sessao antiga, substituida no rejoin.
	Harness.falsy(outerOk)
	Harness.equal(outerCode, "SESSION_REPLACED")
	Harness.truthy(releaseResult[1])
	Harness.equal(releaseResult[2], "PENDING")
	Harness.truthy(rejoinResult[1], "rejoin carregou")
	Harness.truthy(service:IsLoaded(P2), "a drenagem nao apagou a sessao nova")
	Harness.truthy(service:GetProfile(P2) ~= nil, "perfil da sessao nova presente")
end)

H:test("Update/Set: NOT_LOADED, UNKNOWN_NAMESPACE e copia congelada", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)

	local ok, code = service:Set(P, "wallet", { amount = 1 })
	Harness.falsy(ok)
	Harness.equal(code, "NOT_LOADED")

	Harness.truthy(service:LoadProfile(P))
	local ok2, code2 = service:Update(P, "nope", function(value)
		return value
	end)
	Harness.falsy(ok2)
	Harness.equal(code2, "UNKNOWN_NAMESPACE")

	Harness.truthy(service:Set(P, "wallet", { amount = 5 }))
	local copy = service:Get(P, "wallet")
	Harness.equal(copy.amount, 5)
	local assignOk = pcall(function()
		copy.amount = 999
	end)
	Harness.falsy(assignOk, "copia e congelada")
	Harness.equal(service:Get(P, "wallet").amount, 5)
end)

H:test("RegisterNamespace: duplicado, invalido e ALREADY_STARTED", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = DataService.new({
		Stores = {
			GetStore = function()
				return store
			end,
		},
		Clock = clock.now,
		WallClock = clock.wall,
		Sleep = clock.sleep,
		IsPlayer = Fakes.isPlayer,
		GenerateId = function()
			return "job-test"
		end,
	})
	Harness.truthy(service:RegisterNamespace("wallet", { version = 1, default = {} }))
	Harness.falsy(service:RegisterNamespace("wallet", { version = 1, default = {} }))
	Harness.falsy(service:RegisterNamespace("x", { version = 0, default = {} }))
	service:Start()
	Harness.falsy(service:RegisterNamespace("y", { version = 1, default = {} }))
end)

H:test("Save/FlushAll: NOT_LOADED, sucesso e falha com retry", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)

	local ok, code = service:Save(P)
	Harness.falsy(ok)
	Harness.equal(code, "NOT_LOADED")

	Harness.truthy(service:LoadProfile(P))
	local saved, failed = service:FlushAll()
	Harness.equal(saved, 1)
	Harness.equal(failed, 0)

	store.failNext = 10
	local ok2, code2 = service:Save(P)
	Harness.falsy(ok2)
	Harness.equal(code2, "SAVE_FAILED")
	local saved2, failed2 = service:FlushAll()
	Harness.equal(saved2, 0)
	Harness.equal(failed2, 1)
end)

H:test("OpenGlobalStore: dono unico e operacoes", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)

	local a = service:OpenGlobalStore("EBAudit_v1", "AuditService")
	local b = service:OpenGlobalStore("EBAudit_v1", "AuditService")
	Harness.truthy(a)
	Harness.equal(a, b)
	Harness.equal(service:OpenGlobalStore("EBAudit_v1", "Outro"), nil)

	Harness.truthy(a:Set("k", { v = 1 }))
	Harness.equal(a:Get("k").v, 1)
	local updated = a:Update("k", function(old)
		return { v = old.v + 1 }
	end)
	Harness.equal(updated.v, 2)
	Harness.truthy(a:Remove("k"))
	Harness.equal(a:Get("k"), nil)
end)

H:test("GetSession e Release", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service, events = makeService(store, clock)

	Harness.truthy(service:LoadProfile(P))
	local session = service:GetSession(P)
	Harness.truthy(session)
	Harness.contains(session.sessionId, "job-A")
	Harness.equal(session.key, "profile_v2/1")
	Harness.equal(type(session.startedAt), "number")

	Harness.truthy(service:Release(P))
	Harness.falsy(service:IsLoaded(P))
	Harness.equal(service:GetSession(P), nil)
	Harness.equal(service:Get(P, "wallet"), nil)
	Harness.equal(#events:Of("Data.Loaded"), 1)
	Harness.equal(#events:Of("Data.Released"), 1)
end)

H:test("GetProfile publico sem __meta e namespaces congelados", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))

	local profile = service:GetProfile(P)
	Harness.truthy(profile)
	Harness.equal(profile.__meta, nil)
	Harness.equal(profile.sessionId, service:GetSession(P).sessionId)
	local assignOk = pcall(function()
		profile.namespaces.wallet = { amount = 999 }
	end)
	Harness.falsy(assignOk, "namespaces congelados")
end)

H:test("Update com options.flush=false adia a persistencia", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	Harness.truthy(service:LoadProfile(P))

	Harness.truthy(service:Update(P, "wallet", function()
		return { amount = 9 }
	end, { flush = false }))
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 0)

	Harness.truthy(service:Save(P))
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 9)
end)

H:test("AwaitProfile retorna nil no timeout sem pendurar", function()
	local clock = Fakes.clock()
	local store = Fakes.store({
		["profile_v2/1"] = {
			__meta = { sessionLock = { sessionId = "outro", time = clock.wall() } },
		},
	})
	local service = makeService(store, clock)
	local started = clock.now()
	local result = service:AwaitProfile(P, 0.3)
	Harness.equal(result, nil)
	Harness.truthy(clock.now() - started >= 0.3, "relogio avancou ate o timeout")
end)

H:test("sem Stores: STORE_UNAVAILABLE e nada quebra", function()
	local service = DataService.new({ IsPlayer = Fakes.isPlayer, GenerateId = function()
		return "job-test"
	end })
	service:RegisterNamespace("wallet", { version = 1, default = {} })
	service:Start()

	local ok, code = service:LoadProfile(P)
	Harness.falsy(ok)
	Harness.equal(code, "STORE_UNAVAILABLE")
	Harness.equal(service:OpenGlobalStore("X", "dono"), nil)
end)

H:test("LEASE: lock expira em LOCK_TTL; RefreshLock mantem a sessao viva", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local A = makeService(store, clock, { GenerateId = function()
		return "A"
	end })
	Harness.truthy(A:LoadProfile(P))

	-- heartbeat a cada 15 s por 3x o TTL: A continua dono
	for _ = 1, 9 do
		clock.advanceWall(15)
		Harness.truthy(A:RefreshLock(P))
	end
	local B = makeService(store, clock, { GenerateId = function()
		return "B"
	end })
	local okB, codeB = B:LoadProfile(P)
	Harness.falsy(okB)
	Harness.equal(codeB, "LOCKED")

	-- A para de renovar (servidor morto): o lease expira e B assume sozinho
	clock.advanceWall(46)
	Harness.truthy(B:LoadProfile(P))
	local okA, codeA = A:Save(P)
	Harness.falsy(okA)
	Harness.equal(codeA, "SESSION_REPLACED")
end)

H:test("ReleaseAll libera todas as sessoes e permite rejoin imediato", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	local P2 = Fakes.player(2)
	Harness.truthy(service:LoadProfile(P))
	Harness.truthy(service:LoadProfile(P2))

	local released, failed = service:ReleaseAll()
	Harness.equal(released, 2)
	Harness.equal(failed, 0)
	Harness.equal(store:Raw("profile_v2/1").__meta.sessionLock, nil)
	Harness.equal(store:Raw("profile_v2/2").__meta.sessionLock, nil)
	Harness.falsy(service:IsLoaded(P))

	local B = makeService(store, clock, { GenerateId = function()
		return "B"
	end })
	Harness.truthy(B:LoadProfile(P))
end)

H:test("R-08 ReleaseAll nao conta PENDING como liberado e a drenagem conclui", function()
	local clock = Fakes.clock()
	local store = Fakes.store({})
	local service = makeService(store, clock)
	local player = Fakes.player(1)
	Harness.truthy(service:LoadProfile(player))
	Harness.truthy(service:Set(player, "wallet", { amount = 5 }))

	-- Simula um save em voo (outra corrotina ainda dentro do UpdateAsync).
	local saveState = service._saveState[player.UserId]
	saveState.inFlight = true
	local ok, code = service:Release(player)
	Harness.truthy(ok)
	Harness.equal(code, "PENDING")

	local released, failed, pending = service:ReleaseAll()
	Harness.equal(released, 0)
	Harness.equal(failed, 0)
	Harness.equal(pending, 1, "PENDING nao conta como liberado")
	Harness.equal(service:PendingReleases(), 1)

	-- O save em voo termina; o BindToClose drena antes do shutdown.
	saveState.inFlight = false
	local remaining = service:DrainPendingReleases(1)
	Harness.equal(remaining, 0)
	Harness.equal(service:PendingReleases(), 0)
	Harness.falsy(service:IsLoaded(player))
	Harness.equal(store:Raw("profile_v2/1").__meta.sessionLock, nil)
	Harness.equal(store:Raw("profile_v2/1").namespaces.wallet.amount, 5)
end)

H:finish()
