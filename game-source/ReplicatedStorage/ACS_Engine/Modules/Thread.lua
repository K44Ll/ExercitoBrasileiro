-- Shim de compatibilidade (K-15): mantém a API pública antiga (Wait/Spawn/Delay)
-- sobre a task library. Consumidor atual: StarterPlayer...ACS_Client.ACS_Framework.
-- O módulo original usava Heartbeat:Wait() e BindableEvent.Event:connect.
local Thread = {}

function Thread:Wait(t)
	task.wait(t)
end

function Thread:Spawn(callback)
	task.spawn(callback)
end

function Thread:Delay(t, callback)
	task.delay(t, callback)
end

return Thread
