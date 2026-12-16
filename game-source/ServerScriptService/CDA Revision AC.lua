-- CDA Revision AC
-- [RODADA 2 - SEGURANCA] Punicao automatica DESATIVADA.
-- Motivo: plr.Banned nunca existiu no DataModel (erro confirmado em playtest:
--   "Banned is not a valid member of Player"), e o sinal Eventos.Ok vem do
--   ACS_Framework no CLIENTE - qualquer executor pode disparar (ou silenciar)
--   esse sinal, entao ele nao e prova de exploit. Banir por ele puniria
--   inocentes (BodyGyro legitimo) e poderia ser abusado.
-- Mantido apenas LOG com rate limit ate a equipe de anti-cheat server-side
-- concluir. O ban real e persistente continua sendo o nativo do Roblox
-- (AdminService usa Players:BanAsync; Players.BanningEnabled deve estar ativo).

local rmt = game.ReplicatedStorage.Eventos.Ok
local LOG_COOLDOWN = 10
local lastLog = {}

rmt.OnServerEvent:Connect(function(plr)
	-- sinal nao confiavel: so registra, nunca pune
	local now = os.clock()
	if lastLog[plr] and now - lastLog[plr] < LOG_COOLDOWN then return end
	lastLog[plr] = now
	warn(("[CDA-AC] sinal Eventos.Ok de %s (%d) - apenas log, sem punicao"):format(plr.Name, plr.UserId))
end)

game.Players.PlayerRemoving:Connect(function(plr)
	lastLog[plr] = nil
end)
