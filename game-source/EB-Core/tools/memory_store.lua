-- DataStore em memoria - SOMENTE para ensaio, dry-run e testes.
--
-- Nunca e persistente: os dados vivem na tabela Lua do processo e somem ao
-- terminar. O dry-run usa este store como destino do DataService para provar o
-- caminho de migracao sem tocar em profile_v2 real.
--
-- Semantica de UpdateAsync igual a do Roblox: transform(old) retorna nil =>
-- nao grava (devolve old); retorna valor => grava e devolve o novo.
-- ListKeysAsync devolve DataStoreKeyPages falsas (GetCurrentPage /
-- AdvanceToNextPageAsync / IsFinished) para exercitar o censo sem rede.

local MemoryStore = {}

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[key] = deepCopy(child)
	end
	return copy
end

function MemoryStore.deepCopy(value)
	return deepCopy(value)
end

-- initial: { [key] = value } (chaves string ou numerica, como no DataStore real
-- so strings chegam ao motor - o numero fica distinto na tabela Lua de teste).
function MemoryStore.new(initial)
	local store = {
		_data = {},
		failNext = 0,
		failListAtPage = nil,
		onUpdate = nil,
		calls = { get = 0, set = 0, update = 0, remove = 0, list = 0 },
	}
	for key, value in pairs(initial or {}) do
		store._data[key] = deepCopy(value)
	end

	function store:_maybeFail()
		if self.failNext > 0 then
			self.failNext -= 1
			error("DataStore indisponivel (fake em memoria)")
		end
	end

	function store:GetAsync(key)
		self.calls.get += 1
		self:_maybeFail()
		return deepCopy(self._data[key])
	end

	function store:SetAsync(key, value)
		self.calls.set += 1
		self:_maybeFail()
		self._data[key] = deepCopy(value)
	end

	function store:UpdateAsync(key, transform)
		self.calls.update += 1
		if self.onUpdate ~= nil then
			self.onUpdate(key)
		end
		self:_maybeFail()
		local old = deepCopy(self._data[key])
		local new = transform(old)
		if new ~= nil then
			self._data[key] = deepCopy(new)
			return deepCopy(new)
		end
		return deepCopy(old)
	end

	function store:RemoveAsync(key)
		self.calls.remove += 1
		self:_maybeFail()
		local old = self._data[key]
		self._data[key] = nil
		return deepCopy(old)
	end

	function store:ListKeysAsync(prefix, pageSize)
		self.calls.list += 1
		if self.failListAtPage == 1 then
			error("ListKeysAsync indisponivel (fake em memoria)")
		end
		local keys = {}
		for key in pairs(self._data) do
			if type(key) == "string" and (prefix == nil or string.sub(key, 1, #prefix) == prefix) then
				table.insert(keys, key)
			end
		end
		table.sort(keys)

		local size = pageSize or 50
		if size < 1 then
			size = 50
		end
		local pages = {}
		for index = 1, #keys, size do
			local page = {}
			for offset = index, math.min(index + size - 1, #keys) do
				table.insert(page, { Key = keys[offset] })
			end
			table.insert(pages, page)
		end
		if #pages == 0 then
			pages = { {} }
		end

		local pagesObject = {
			_pages = pages,
			_index = 1,
			_failAtPage = self.failListAtPage,
			IsFinished = #pages == 1,
		}
		function pagesObject:GetCurrentPage()
			return self._pages[self._index]
		end
		function pagesObject:AdvanceToNextPageAsync()
			if self._failAtPage ~= nil and self._index + 1 == self._failAtPage then
				error("ListKeysAsync falhou na pagina seguinte (fake em memoria)")
			end
			if self._index >= #self._pages then
				self.IsFinished = true
				return
			end
			self._index += 1
			self.IsFinished = self._index >= #self._pages
		end
		return pagesObject
	end

	function store:Raw(key)
		return self._data[key]
	end

	function store:Seed(key, value)
		self._data[key] = deepCopy(value)
	end

	return store
end

-- Objeto Stores no formato aceito pelo DataService/Census/dry-run.
-- dataByStore: { [nomeDaStore] = { [chave] = valor } }
function MemoryStore.stores(dataByStore)
	local memo = {}
	return {
		GetStore = function(_self, name)
			if memo[name] == nil then
				memo[name] = MemoryStore.new((dataByStore or {})[name] or {})
			end
			return memo[name]
		end,
	}
end

return MemoryStore
