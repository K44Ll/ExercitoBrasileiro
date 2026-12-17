-- Fakes e adaptadores para testes puros em Lune (sem servicos do Roblox).
local Fakes = {}

function Fakes.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = Fakes.deepCopy(child)
	end
	return copy
end

function Fakes.player(userId, name)
	return { UserId = userId, Name = name or ("Player" .. tostring(userId)) }
end

function Fakes.isPlayer(value)
	return type(value) == "table" and type(value.UserId) == "number"
end

-- Relogio determinista: sleep avanca o tempo local (nunca espera de verdade).
-- O tempo de parede (WallClock) e separado do relogio local: dois "servidores"
-- podem ter clocks locais diferentes e compartilhar o mesmo wall clock.
function Fakes.wall(start)
	local state = { now = start or 1700000000 }
	local wall = {}
	wall.now = function()
		return state.now
	end
	wall.advance = function(seconds)
		state.now += seconds
	end
	return wall
end

function Fakes.clock(start, wallClock)
	local state = { now = start or 1000 }
	local wall = wallClock or Fakes.wall()
	local clock = {}
	clock.now = function()
		return state.now
	end
	clock.wall = wall.now
	clock.advance = function(seconds)
		state.now += seconds
		wall.advance(seconds)
	end
	clock.advanceLocal = function(seconds)
		state.now += seconds
	end
	clock.advanceWall = wall.advance
	clock.sleep = function(seconds)
		state.now += seconds
	end
	return clock
end

-- EventService falso: coleta os eventos emitidos.
function Fakes.eventSink()
	local sink = { events = {} }
	function sink:Emit(name, payload)
		table.insert(self.events, { name = name, payload = payload })
		return true
	end
	function sink:Of(name)
		local found = {}
		for _, event in self.events do
			if event.name == name then
				table.insert(found, event.payload)
			end
		end
		return found
	end
	function sink:Last(name)
		local found = self:Of(name)
		return found[#found]
	end
	return sink
end

-- DataStore falso com semantica de UpdateAsync do Roblox:
-- transform(old) -- nil => nao grava e devolve old; senao grava e devolve new.
-- failNext injeta erros; onUpdate permite reentrancia deterministica.
function Fakes.store(initial)
	local store = {
		_data = Fakes.deepCopy(initial or {}),
		failNext = 0,
		onUpdate = nil,
		calls = { get = 0, set = 0, update = 0, remove = 0 },
	}

	function store:_maybeFail()
		if self.failNext > 0 then
			self.failNext -= 1
			error("DataStore indisponivel (fake)")
		end
	end

	function store:GetAsync(key)
		self.calls.get += 1
		self:_maybeFail()
		return Fakes.deepCopy(self._data[key])
	end

	function store:SetAsync(key, value)
		self.calls.set += 1
		self:_maybeFail()
		self._data[key] = Fakes.deepCopy(value)
	end

	function store:UpdateAsync(key, transform)
		self.calls.update += 1
		if self.onUpdate ~= nil then
			self.onUpdate(key)
		end
		self:_maybeFail()
		local old = Fakes.deepCopy(self._data[key])
		local new = transform(old)
		if new ~= nil then
			self._data[key] = Fakes.deepCopy(new)
			return Fakes.deepCopy(new)
		end
		return Fakes.deepCopy(old)
	end

	function store:RemoveAsync(key)
		self.calls.remove += 1
		self:_maybeFail()
		local old = self._data[key]
		self._data[key] = nil
		return Fakes.deepCopy(old)
	end

	function store:Raw(key)
		return self._data[key]
	end

	return store
end

-- DataService falso para os testes do EconomyService (subset do contrato).
function Fakes.data()
	local data = {
		_rows = {},
		_loaded = {},
		failNextSet = 0,
		failCode = nil,
		failSetForUser = {},
		setCalls = 0,
	}
	function data:AwaitProfile(player)
		self._loaded[player.UserId] = true
		return { userId = player.UserId }
	end
	function data:IsLoaded(player)
		return self._loaded[player.UserId] == true
	end
	function data:Get(player, namespace)
		local row = self._rows[player.UserId]
		return row and row[namespace]
	end
	function data:Set(player, namespace, value)
		self.setCalls += 1
		if not self._loaded[player.UserId] then
			return false, "NOT_LOADED"
		end
		local userFailure = self.failSetForUser[player.UserId]
		if userFailure ~= nil then
			self.failSetForUser[player.UserId] = nil
			return false, userFailure
		end
		if self.failNextSet > 0 then
			self.failNextSet -= 1
			return false, self.failCode or "SAVE_FAILED"
		end
		self._rows[player.UserId] = self._rows[player.UserId] or {}
		self._rows[player.UserId][namespace] = Fakes.deepCopy(value)
		return true
	end
	function data:Update(player, namespace, transform)
		local new = transform(self:Get(player, namespace))
		return self:Set(player, namespace, new)
	end
	return data
end

-- Journal duravel de transferencias (fake): intencao antes de mover dinheiro.
function Fakes.journal()
	local journal = { _entries = {}, failNextSet = 0 }
	function journal:Set(id, entry)
		if self.failNextSet > 0 then
			self.failNextSet -= 1
			return false
		end
		self._entries[id] = Fakes.deepCopy(entry)
		return true
	end
	function journal:Get(id)
		return self._entries[id]
	end
	function journal:Remove(id)
		self._entries[id] = nil
		return true
	end
	function journal:List()
		local list = {}
		for _, entry in pairs(self._entries) do
			table.insert(list, Fakes.deepCopy(entry))
		end
		return list
	end
	return journal
end

function Fakes.identity()
	local identity = { _perks = {} }
	function identity:GetPerk(_player, perk)
		return self._perks[perk] == true
	end
	function identity:SetPerk(perk, value)
		self._perks[perk] = value
	end
	return identity
end

function Fakes.permission()
	local permission = { _allowed = {} }
	function permission:Has(_player, name)
		return self._allowed[name] == true
	end
	function permission:Allow(name)
		self._allowed[name] = true
	end
	return permission
end

-- Espelho Player.Economia.Dinheiro falso (IntValue-like).
function Fakes.mirror(value)
	local mirror = { _value = value or 0 }
	function mirror:Get(_player)
		return self._value
	end
	function mirror:Set(_player, newValue)
		self._value = newValue
	end
	return mirror
end

return Fakes
