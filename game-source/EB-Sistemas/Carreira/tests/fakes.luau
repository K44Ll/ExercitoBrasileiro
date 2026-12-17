-- Fakes dos contratos do EB Core para os testes da Carreira em Lune puro.
-- Cada fake reproduz apenas o subconjunto usado pelo CareerService.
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

-- Relogio determinista: sleep avanca o tempo (nunca espera de verdade).
function Fakes.clock(start)
	local state = { now = start or 1000 }
	local clock = {}
	clock.now = function()
		return state.now
	end
	clock.advance = function(seconds)
		state.now += seconds
	end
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

-- IdentityService falso: mapa userId -> identity.
function Fakes.identity(entries)
	local map = entries or {}
	local identity = {}
	function identity:Get(player)
		return map[player.UserId]
	end
	function identity:IsReady(player)
		return map[player.UserId] ~= nil
	end
	function identity:Set(player, value)
		map[player.UserId] = value
	end
	return identity
end

-- PermissionService falso: permissao por nome (global) e nivel por jogador
-- para Outranks.
function Fakes.permission()
	local permission = { _allowed = {}, _levels = {} }
	function permission:Has(_player, name)
		return self._allowed[name] == true
	end
	function permission:Allow(name)
		self._allowed[name] = true
	end
	function permission:Revoke(name)
		self._allowed[name] = nil
	end
	function permission:SetLevel(player, level)
		self._levels[player.UserId] = level
	end
	function permission:Outranks(actor, target)
		return (self._levels[actor.UserId] or 0) > (self._levels[target.UserId] or 0)
	end
	return permission
end

-- DataService falso com o subconjunto do contrato: namespace registrado,
-- perfil carregado, Get/Update com validacao do spec e falha injetavel.
-- Diferenca consciente do real: no fake uma falha de save NAO deixa a
-- alteracao em memoria (o real mantem o namespace e apenas nao persiste).
function Fakes.data()
	local data = {
		_rows = {},
		_loaded = {},
		_namespaces = {},
		failNextSet = 0,
		failCode = nil,
		updates = 0,
	}
	function data:RegisterNamespace(name, spec)
		self._namespaces[name] = spec
	end
	function data:Load(player)
		self._loaded[player.UserId] = true
		self._rows[player.UserId] = self._rows[player.UserId] or {}
	end
	function data:Seed(player, namespace, value)
		self:Load(player)
		self._rows[player.UserId][namespace] = Fakes.deepCopy(value)
	end
	function data:IsLoaded(player)
		return self._loaded[player.UserId] == true
	end
	function data:Get(player, namespace)
		if not self._loaded[player.UserId] then
			return nil
		end
		local row = self._rows[player.UserId]
		if row == nil then
			return nil
		end
		return Fakes.deepCopy(row[namespace])
	end
	function data:Update(player, namespace, transform)
		if not self._loaded[player.UserId] then
			return false, "NOT_LOADED"
		end
		local spec = self._namespaces[namespace]
		if spec == nil then
			return false, "UNKNOWN_NAMESPACE"
		end
		if self.failNextSet > 0 then
			self.failNextSet -= 1
			return false, self.failCode or "SAVE_FAILED"
		end
		local row = self._rows[player.UserId]
		local old = row[namespace]
		local new = transform(Fakes.deepCopy(old))
		if spec.validate ~= nil then
			local valid, why = spec.validate(new)
			if not valid then
				return false, "INVALID_ARG:" .. tostring(why)
			end
		end
		self.updates += 1
		row[namespace] = Fakes.deepCopy(new)
		return true, Fakes.deepCopy(new)
	end
	function data:Set(player, namespace, value)
		return self:Update(player, namespace, function()
			return value
		end)
	end
	return data
end

-- AuditService falso: guarda os AuditSpecs recebidos.
function Fakes.audit()
	local audit = { records = {} }
	function audit:Record(spec)
		table.insert(self.records, Fakes.deepCopy(spec))
		return "audit-" .. tostring(#self.records)
	end
	function audit:Of(recordType)
		local found = {}
		for _, spec in ipairs(self.records) do
			if spec.type == recordType then
				table.insert(found, spec)
			end
		end
		return found
	end
	return audit
end

-- Store global falso (DataService.OpenGlobalStore) para o archive.
function Fakes.archive()
	local archive = { entries = {}, fail = false }
	function archive:Set(key, value)
		if self.fail then
			error("archive indisponivel (fake)")
		end
		self.entries[key] = Fakes.deepCopy(value)
		return true
	end
	function archive:Get(key)
		return self.entries[key]
	end
	function archive:Count()
		local count = 0
		for _ in pairs(self.entries) do
			count += 1
		end
		return count
	end
	return archive
end

return Fakes
