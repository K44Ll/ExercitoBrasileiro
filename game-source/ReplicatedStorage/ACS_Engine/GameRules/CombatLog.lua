
-- CombatLog (K-07): tabela compartilhada de entradas do log de combate.
-- NÃO rebinde esta tabela em outro script (ex.: `CombatLog = {}`) — isso não limpa
-- a tabela do módulo. Use CombatLog.Push(entrada) e CombatLog.Clear().
local CombatLog = {}

CombatLog.MaxEntries = 50

function CombatLog.Push(entry)
	table.insert(CombatLog, entry)
	if #CombatLog > CombatLog.MaxEntries then
		table.remove(CombatLog, 1)
	end
end

function CombatLog.Clear()
	table.clear(CombatLog)
end

return CombatLog

