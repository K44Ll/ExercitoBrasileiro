--!strict
--[[
	Config - configuracoes estaticas do EB Core (server-only).

	Nao e um framework de config: valores vivos de producao ficam no
	ConfigService da Roblox (decisao de consolidacao do contrato, §3).
	Nenhum segredo aqui.
]]

local Config = {
	Version = "0.1.0",

	Identity = {
		AwaitTimeout = 30,
		AwaitPollInterval = 0.05,
		MaxTextLength = 32,
		DefaultPatente = "[C]",
		DefaultTeam = "[C] Civil",
		DefaultDivision = "N/A",
		DefaultSubdivision = "N/A",
		DefaultCourse = "N/A",
		CacheNamespace = "identity",
		DeviceIcons = {
			M = "📱",
			P = "💻",
			C = "🎮",
		},
	},

	Permission = {
		MaxGrantSeconds = 7 * 24 * 60 * 60,
		MaxSourceLength = 64,
		MaxPermissionLength = 64,
	},
}

local function deepFreeze(value: any): any
	if type(value) ~= "table" then
		return value
	end
	for _, child in pairs(value) do
		deepFreeze(child)
	end
	return table.freeze(value)
end

return deepFreeze(Config)
