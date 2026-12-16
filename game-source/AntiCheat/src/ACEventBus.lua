--!strict
-- ACEventBus: barramento server-side simples com Signal proprio.
-- Modulo puro: sem servicos do Roblox e sem pacote externo.
-- Contrato: handlers nao podem yield. Em modo estrito (testes), um yield e
-- detectado e avisado; o thread abandonado nunca e retomado por este modulo.

export type Handler = (...any) -> ()

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

local ACEventBus: any = {}

-- Erros de handler nunca derrubam o barramento; o logger e injetavel.
local errorHandler: ((message: string) -> ())? = nil

local function reportError(message: string): ()
	if errorHandler then
		errorHandler(message)
	else
		print("[ACEventBus] " .. message)
	end
end

local function invokeSafe(handler: Handler, ...: any): ()
	local ok, err = xpcall(handler, function(message: any): string
		return debug.traceback(tostring(message), 2)
	end, ...)
	if not ok then
		reportError("handler falhou: " .. tostring(err))
	end
end

local function invokeStrict(handler: Handler, ...: any): ()
	local thread = coroutine.create(handler :: any)
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		reportError("handler falhou: " .. tostring(err))
	elseif coroutine.status(thread) == "suspended" then
		-- Nao retomamos: yield e proibido no barramento.
		reportError("handler tentou yield; proibido e descartado")
	end
end

-- Conexao: remover a si propria da lista do Signal.
local Connection = {}
Connection.__index = Connection

function Connection.Disconnect(self: any): ()
	if not self.Connected then
		return
	end
	self.Connected = false
	local handlers = self._signal._handlers
	local index = table.find(handlers, self)
	if index then
		table.remove(handlers, index)
	end
end

-- Signal: lista de handlers com disparo sincrono e isolamento de erro.
local Signal = {}
Signal.__index = Signal

function Signal.new(strictYields: boolean?): any
	return setmetatable({
		_handlers = {},
		_strictYields = strictYields == true,
	}, Signal)
end

function Signal.Connect(self: any, handler: Handler): Connection
	assert(type(handler) == "function", "[ACEventBus] handler deve ser funcao")
	local connection = setmetatable({
		Connected = true,
		_handler = handler,
		_signal = self,
	}, Connection)
	table.insert(self._handlers, connection)
	return connection :: any
end

function Signal.Fire(self: any, ...: any): ()
	-- Snapshot: conectar/desconectar durante o disparo nao afeta esta rodada.
	local snapshot = table.clone(self._handlers)
	for _, connection in snapshot do
		if connection.Connected then
			if self._strictYields then
				invokeStrict(connection._handler, ...)
			else
				invokeSafe(connection._handler, ...)
			end
		end
	end
end

function Signal.DisconnectAll(self: any): ()
	for _, connection in table.clone(self._handlers) do
		connection:Disconnect()
	end
end

-- Barramento: um Signal por categoria + um Signal global.
local Bus = {}
Bus.__index = Bus

function ACEventBus.New(options: { strictYields: boolean? }?): any
	local strictYields = if options then options.strictYields else nil
	return setmetatable({
		_signals = {},
		_all = Signal.new(strictYields),
	}, Bus)
end

function Bus.Subscribe(self: any, category: string, handler: Handler): Connection
	assert(type(category) == "string" and category ~= "" and #category <= 40, "[ACEventBus] categoria invalida")
	assert(type(handler) == "function", "[ACEventBus] handler deve ser funcao")
	local signal = self._signals[category]
	if not signal then
		signal = Signal.new(self._all._strictYields)
		self._signals[category] = signal
	end
	return signal:Connect(handler)
end

function Bus.SubscribeAll(self: any, handler: Handler): Connection
	assert(type(handler) == "function", "[ACEventBus] handler deve ser funcao")
	return self._all:Connect(handler)
end

-- Dispara para a categoria do evento e para os assinantes globais.
-- Retorna false para evento invalido (nunca lanca erro por payload).
function Bus.Publish(self: any, event: any): boolean
	if type(event) ~= "table" or type(event.category) ~= "string" then
		return false
	end
	local category = event.category
	if category == "" or #category > 40 then
		return false
	end
	local signal = self._signals[category]
	if signal then
		signal:Fire(event)
	end
	self._all:Fire(event)
	return true
end

function Bus.HandlerCount(self: any, category: string?): number
	if category == nil then
		local total = #self._all._handlers
		for _, signal in pairs(self._signals) do
			total += #signal._handlers
		end
		return total
	end
	local signal = self._signals[category]
	return if signal then #signal._handlers else 0
end

function Bus.Clear(self: any): ()
	for _, signal in pairs(self._signals) do
		signal:DisconnectAll()
	end
	self._signals = {}
	self._all:DisconnectAll()
end

ACEventBus.Signal = Signal
ACEventBus.SetErrorHandler = function(handler: ((message: string) -> ())?): ()
	errorHandler = handler
end

return ACEventBus
