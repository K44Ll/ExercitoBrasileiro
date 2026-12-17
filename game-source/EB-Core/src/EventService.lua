--!strict
-- EventService: catalogo tipado de eventos de dominio do servidor.
--
-- Contrato (vault/14 - EB Evolution/01 - EB Core - Contratos.md, §7.8):
--   * Servidor -> servidor. Nao existe transporte para cliente.
--   * Handler roda isolado: erro de um nao impede os demais.
--   * Handler que tenta yield e descartado com aviso (guarda LIGADA por padrao).
--   * Define depois de Start e erro de logica (retorna ALREADY_STARTED).
--   * Payload entregue aos handlers e uma copia congelada em profundidade.
--
-- Modulo puro: sem servicos do Roblox; testavel em Lune.

export type Handler = (payload: any) -> ()

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type EventSpec = {
	payload: ((payload: any) -> (boolean, string?))?,
	description: string,
	owner: string,
}

export type Options = {
	-- Padrao true: handler que cede e descartado (contrato §4.4).
	strictYields: boolean?,
	-- "auto" (padrao): so usa corrotina quando o thread atual PODE ceder
	-- (coroutine.isyieldable). "always"/"never" existem para benchmarks.
	yieldGuard: "auto" | "always" | "never"?,
	-- Injetado pela plataforma (task.wait). Sem ele, Wait nao bloqueia.
	sleep: ((seconds: number) -> ())?,
	errorHandler: ((message: string) -> ())?,
}

local EventService: any = {}
EventService.__index = EventService
EventService.Name = "EventService"
EventService.Dependencies = {}

EventService.ErrorCodes = table.freeze({
	INVALID_ARG = "INVALID_ARG",
	DUPLICATE = "DUPLICATE",
	ALREADY_STARTED = "ALREADY_STARTED",
})

-- ─── Utilidades locais (modulos autossuficientes no staging) ────────────────

local function deepFreezeCopy(value: any, seen: { [any]: any }?): any
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] ~= nil then
		return seen[value]
	end
	local copy = {}
	seen[value] = copy
	for key, child in pairs(value) do
		copy[deepFreezeCopy(key, seen)] = deepFreezeCopy(child, seen)
	end
	return table.freeze(copy)
end

-- ─── Conexao e Signal interno ────────────────────────────────────────────────
-- Mesmo modelo do ACEventBus: sem pacote externo, disparo sincrono, snapshot
-- dos handlers e isolamento de erro.

local Connection: any = {}
Connection.__index = Connection

function Connection.Disconnect(self: any): ()
	if not self.Connected then
		return
	end
	self.Connected = false
	local signal = self._signal
	if signal._firing > 0 then
		-- Disparo em andamento: so marca; a compactacao acontece no fim.
		signal._dirty = true
		return
	end
	local index = table.find(signal._handlers, self)
	if index then
		table.remove(signal._handlers, index)
	end
end

local function tracebackHandler(message: any): string
	return debug.traceback(tostring(message), 2)
end

local function newSignal(strictYields: boolean, guardMode: string, report: (message: string) -> ()): any
	local signal: any = {
		_handlers = {},
		_strictYields = strictYields,
		_guardMode = guardMode,
		_firing = 0,
		_dirty = false,
	}

	function signal.Connect(self: any, handler: Handler): Connection
		local connection = setmetatable({
			Connected = true,
			_handler = handler,
			_signal = self,
		}, Connection)
		table.insert(self._handlers, connection)
		return connection
	end

	-- Remove conexoes desconectadas durante o disparo (copy-on-write barato:
	-- sem clonar a lista a cada Emit no caminho comum).
	function signal._compact(self: any): ()
		if not self._dirty then
			return
		end
		self._dirty = false
		local kept = {}
		for _, connection in self._handlers do
			if connection.Connected then
				table.insert(kept, connection)
			end
		end
		self._handlers = kept
	end

	function signal.Fire(self: any, payload: any): ()
		local handlers = self._handlers
		local total = #handlers
		if total == 0 then
			return
		end
		self._firing += 1

		-- Guarda de yield so quando o thread atual pode ceder: em contexto
		-- nao-yieldable um yield ja seria erro capturado pelo xpcall.
		local needsGuard = self._strictYields
		if needsGuard then
			local mode = self._guardMode
			if mode == "never" then
				needsGuard = false
			elseif mode ~= "always" then
				needsGuard = coroutine.isyieldable()
			end
		end

		if not needsGuard then
			for position = 1, total do
				local connection = handlers[position]
				if connection.Connected then
					local ok, err = xpcall(connection._handler, tracebackHandler, payload)
					if not ok then
						report("handler falhou: " .. tostring(err))
					end
				end
			end
		else
			-- UMA corrotina por disparo (nao por handler): no caminho normal o
			-- custo e 1 create/resume; um handler que cede e descartado e os
			-- restantes continuam em nova corrotina.
			local index = 1
			while index <= total do
				local start = index
				local thread = coroutine.create(function()
					for position = start, total do
						index = position
						local connection = handlers[position]
						if connection.Connected then
							connection._handler(payload)
						end
					end
					index = total + 1
				end)
				local ok, err = coroutine.resume(thread, payload)
				if not ok then
					report("handler falhou: " .. tostring(err))
					index = math.max(index, start) + 1
				elseif coroutine.status(thread) == "suspended" then
					-- Nao retomamos: yield e proibido no barramento.
					report("handler tentou yield; proibido e descartado")
					index = math.max(index, start) + 1
				else
					index = total + 1
				end
			end
		end

		self._firing -= 1
		if self._firing == 0 then
			self:_compact()
		end
	end

	return signal
end

-- ─── Construtor (Init) ───────────────────────────────────────────────────────

function EventService.new(options: Options?): any
	options = options or {}
	return setmetatable({
		_definitions = {},
		_signals = {},
		_order = {},
		_started = false,
		-- PR-10: a guarda de yield e o padrao; `strictYields = false` e excecao
		-- consciente (ex.: benchmark de performance).
		_strictYields = options.strictYields ~= false,
		_guardMode = options.yieldGuard or "auto",
		_sleep = options.sleep,
		_errorHandler = options.errorHandler,
	}, EventService)
end

-- ─── Diagnostico ────────────────────────────────────────────────────────────

function EventService._report(self: any, message: string): ()
	local handler = self._errorHandler
	if type(handler) == "function" then
		local ok = pcall(handler, message)
		if ok then
			return
		end
	end
	print("[EventService] " .. message)
end

-- ─── API publica ────────────────────────────────────────────────────────────

-- Registra um evento no catalogo. So antes do Start.
-- Sempre retorna (ok, codigo) - nunca lanca por argumento de catalogo.
function EventService.Define(self: any, name: string, spec: EventSpec): (boolean, string?)
	if type(name) ~= "string" or name == "" or #name > 80 then
		return false, "INVALID_ARG"
	end
	if type(spec) ~= "table" or type(spec.description) ~= "string" or type(spec.owner) ~= "string" then
		return false, "INVALID_ARG"
	end
	if self._started then
		return false, "ALREADY_STARTED"
	end
	if self._definitions[name] ~= nil then
		return false, "DUPLICATE"
	end
	self._definitions[name] = spec
	self._signals[name] = newSignal(self._strictYields, self._guardMode, function(message: string): ()
		self:_report(message)
	end)
	table.insert(self._order, name)
	return true, nil
end

-- Dispara para os assinantes. Evento desconhecido ou payload invalido: false.
function EventService.Emit(self: any, name: string, payload: any): boolean
	local spec = self._definitions[name]
	if spec == nil then
		self:_report("evento desconhecido: " .. tostring(name))
		return false
	end
	if type(spec.payload) == "function" then
		local ok, valid = spec.payload(payload)
		if not ok or valid == false then
			self:_report("payload invalido em " .. name .. ": " .. tostring(valid))
			return false
		end
	end
	local signal = self._signals[name]
	if signal ~= nil then
		-- Copia congelada: um handler nao muta o payload do proximo.
		signal:Fire(deepFreezeCopy(payload))
	end
	return true
end

function EventService.On(self: any, name: string, handler: Handler): Connection?
	if type(handler) ~= "function" then
		error("[EventService] handler deve ser funcao", 2)
	end
	local signal = self._signals[name]
	if signal == nil then
		return nil
	end
	return signal:Connect(handler)
end

function EventService.Once(self: any, name: string, handler: Handler): Connection?
	if type(handler) ~= "function" then
		error("[EventService] handler deve ser funcao", 2)
	end
	local reference: any = nil
	local connection = self:On(name, function(payload: any): ()
		if reference ~= nil then
			reference:Disconnect()
			reference = nil
		end
		handler(payload)
	end)
	reference = connection
	return connection
end

-- Cede thread ate o evento chegar ou o timeout expirar.
-- O sleep e injetado (Options.sleep); sem ele Wait nao bloqueia (sem busy-wait).
function EventService.Wait(self: any, name: string, timeout: number?): any?
	if self._signals[name] == nil then
		return nil
	end
	local sleep = self._sleep
	if type(sleep) ~= "function" then
		self:_report("Wait exige Options.sleep injetado; retornando nil sem bloquear")
		return nil
	end
	local received: any = nil
	local got = false
	local connection = self:On(name, function(payload: any): ()
		received = payload
		got = true
	end)
	local started = os.clock()
	while not got do
		if timeout ~= nil and (os.clock() - started) >= timeout then
			break
		end
		sleep(0.02)
	end
	if connection ~= nil then
		connection:Disconnect()
	end
	return received
end

function EventService.GetCatalog(self: any): { string }
	local names = table.clone(self._order)
	table.sort(names)
	return names
end

function EventService.SetErrorHandler(self: any, handler: ((message: string) -> ())?): ()
	if handler ~= nil and type(handler) ~= "function" then
		error("[EventService] handler de erro deve ser funcao ou nil", 2)
	end
	self._errorHandler = handler
end

-- ─── Ciclo de vida ──────────────────────────────────────────────────────────

function EventService.Start(self: any): ()
	self._started = true
end

function EventService.Stop(self: any): ()
	self._started = false
end

-- Apenas para testes: limpa catalogo e assinantes. Nunca usar em producao.
function EventService.Reset(self: any): ()
	self._definitions = {}
	self._signals = {}
	self._order = {}
	self._started = false
	self._errorHandler = nil
end

return EventService
