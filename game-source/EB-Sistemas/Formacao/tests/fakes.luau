-- Fakes dos contratos do EB Core para os testes da Formacao em Lune puro.
-- Cada fake reproduz apenas o subconjunto usado pelo TrainingService.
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

-- PermissionService falso: permissao por nome (global) e nivel por jogador.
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
	function permission:GetLevel(player)
		return self._levels[player.UserId] or 0
	end
	return permission
end

-- DataService falso: namespace registrado, perfil carregado, Get/Update com
-- validacao do spec e falha injetavel (mesma diferenca consciente da Carreira:
-- no fake a falha nao deixa a alteracao em memoria).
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
	function data:Unload(player)
		self._loaded[player.UserId] = nil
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

-- Store global falso (DataService.OpenGlobalStore) com falha por chave.
function Fakes.store()
	local store = { rows = {}, failNext = {}, updates = 0 }
	function store:Get(key)
		return Fakes.deepCopy(self.rows[key])
	end
	function store:Set(key, value)
		self.rows[key] = Fakes.deepCopy(value)
		return true
	end
	function store:Update(key, transform)
		if (self.failNext[key] or 0) > 0 then
			self.failNext[key] -= 1
			return false, "SAVE_FAILED"
		end
		local newValue = transform(Fakes.deepCopy(self.rows[key]))
		self.rows[key] = Fakes.deepCopy(newValue)
		self.updates += 1
		return true, Fakes.deepCopy(newValue)
	end
	function store:FailNext(key, count)
		self.failNext[key] = (self.failNext[key] or 0) + (count or 1)
	end
	return store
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

-- Porta da carreira: registra chamadas de Certify e responde com falha injetavel.
-- HasCompletedCourse consulta um conjunto marcado pelo teste.
function Fakes.career()
	local career = { calls = {}, completed = {}, failNext = 0, failCode = nil }
	function career:Certify(actor, target, spec)
		table.insert(self.calls, { actor = actor.UserId, target = target.UserId, spec = Fakes.deepCopy(spec) })
		if self.failNext > 0 then
			self.failNext -= 1
			return false, self.failCode or "SAVE_FAILED", nil
		end
		return true, nil, { certificateId = spec.certificateId, courseId = spec.courseId }
	end
	function career:HasCompletedCourse(player, courseId)
		local courses = self.completed[player.UserId]
		return courses ~= nil and courses[courseId] == true
	end
	function career:MarkCompleted(player, courseId)
		self.completed[player.UserId] = self.completed[player.UserId] or {}
		self.completed[player.UserId][courseId] = true
	end
	return career
end

return Fakes
