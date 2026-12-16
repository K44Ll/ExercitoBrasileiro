--!strict
-- ACMetrics: metricas em memoria do anti-cheat (contadores, gauges, histogramas).
-- Puro: sem servico externo e sem dependencia do Roblox. O bootstrap pode
-- publicar o Snapshot() no AuditLog ou num webhook, mas nada aqui cede thread.

export type Histogram = {
	count: number,
	sum: number,
	min: number,
	max: number,
	buckets: { [string]: number },
}

export type Snapshot = {
	counters: { [string]: number },
	gauges: { [string]: number },
	histograms: { [string]: Histogram },
	taxas: { [string]: number },
}

export type Options = {
	clock: (() -> number)?,
	buckets: { number }?,
}

local DEFAULT_BUCKETS = { 1, 5, 15, 60, 300, 900, 3600 }

local ACMetrics: any = {}
ACMetrics.__index = ACMetrics

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in pairs(value) do
		copy[deepCopy(key)] = deepCopy(child)
	end
	return copy
end

local function checkName(name: any): string
	if type(name) ~= "string" or name == "" or #name > 80 then
		error("[ACMetrics] nome invalido", 3)
	end
	return name
end

function ACMetrics.New(options: any?): any
	options = options or {}
	local buckets = table.clone(options.buckets or DEFAULT_BUCKETS)
	table.sort(buckets)
	return setmetatable({
		_clock = options.clock or os.clock,
		_buckets = buckets,
		_counters = {},
		_gauges = {},
		_histograms = {},
	}, ACMetrics)
end

function ACMetrics.Increment(self: any, name: string, amount: number?): boolean
	checkName(name)
	local value = amount or 1
	if not isFinite(value) then
		return false
	end
	self._counters[name] = (self._counters[name] or 0) + value
	return true
end

function ACMetrics.Gauge(self: any, name: string, value: number): boolean
	checkName(name)
	if not isFinite(value) then
		return false
	end
	self._gauges[name] = value
	return true
end

function ACMetrics.Observe(self: any, name: string, value: number): boolean
	checkName(name)
	if not isFinite(value) then
		return false
	end
	local histogram = self._histograms[name]
	if not histogram then
		histogram = { count = 0, sum = 0, min = value, max = value, buckets = {} }
		for _, bound in self._buckets do
			histogram.buckets["<=" .. tostring(bound)] = 0
		end
		histogram.buckets[">" .. tostring(self._buckets[#self._buckets])] = 0
		self._histograms[name] = histogram
	end
	histogram.count += 1
	histogram.sum += value
	histogram.min = math.min(histogram.min, value)
	histogram.max = math.max(histogram.max, value)
	local placed = false
	for _, bound in self._buckets do
		if value <= bound then
			histogram.buckets["<=" .. tostring(bound)] += 1
			placed = true
			break
		end
	end
	if not placed then
		histogram.buckets[">" .. tostring(self._buckets[#self._buckets])] += 1
	end
	return true
end

-- Taxa de falso positivo: FP / (FP + confirmados). Sem casos = 0.
function ACMetrics.FalsePositiveRate(self: any): number
	local falsePositives = self._counters["case.falso_positivo"] or 0
	local confirmed = self._counters["case.confirmado"] or 0
	local total = falsePositives + confirmed
	if total == 0 then
		return 0
	end
	return falsePositives / total
end

-- Tempo medio de decisao em segundos (histograma do ReviewQueue).
function ACMetrics.AverageDecisionTime(self: any): number
	local histogram = self._histograms["case.decision_seconds"]
	if not histogram or histogram.count == 0 then
		return 0
	end
	return histogram.sum / histogram.count
end

function ACMetrics.Snapshot(self: any): Snapshot
	local snapshot: any = {
		counters = deepCopy(self._counters),
		gauges = deepCopy(self._gauges),
		histograms = deepCopy(self._histograms),
		taxas = {
			falso_positivo = self:FalsePositiveRate(),
			decisao_media = self:AverageDecisionTime(),
		},
	}
	return snapshot
end

function ACMetrics.Reset(self: any): ()
	self._counters = {}
	self._gauges = {}
	self._histograms = {}
end

-- Resumo curto para o comando administrativo `ac metricas`.
function ACMetrics.Format(self: any): string
	local lines = { "metricas do anti-cheat" }
	local names = {}
	for name in self._counters do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		table.insert(lines, string.format("  %-32s %d", name, self._counters[name]))
	end
	table.insert(lines, string.format("  %-32s %.2f", "taxa.falso_positivo", self:FalsePositiveRate()))
	table.insert(lines, string.format("  %-32s %.1fs", "tempo.decisao_medio", self:AverageDecisionTime()))
	return table.concat(lines, "\n")
end

return ACMetrics
