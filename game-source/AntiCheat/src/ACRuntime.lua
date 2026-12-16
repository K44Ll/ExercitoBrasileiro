--!strict
--[[
	ACRuntime - ponte entre o ACBootstrap e os handlers do jogo.

	O ACBootstrap cria o guard, instala os schemas e publica aqui. Cada
	script de sistema busca o registro do seu remote e faz bind:

	  ACRuntime.bindEvent("world.torre", remote, handler)
	  ACRuntime.bindFunction("acs.damage", remote, handler)

	O Registration devolvido pelo ACRemoteGuard usa API DOT (sem self):
	  registration.wrap(handler)
	  registration.attach()
	  registration.setEnforce(enabled)

	- Se o anti-cheat estiver presente, o guard vira o dono da conexão;
	  se não estiver, mantém a conexão antiga (o jogo não quebra).
	- Se qualquer passo do bind falhar, o handler original é reconectado:
	  nenhum remote fica sem handler. A falha vai para getFailures() e warn.
	- A espera é limitada (task.wait) porque a ordem de execução dos Scripts
	  do servidor não é garantida.
	- Nenhum serviço do Roblox é usado aqui: é um módulo de estado puro.
]]

type Registration = {
	name: string,
	wrap: (handler: any) -> any,
	attach: () -> any,
	setEnforce: (enabled: boolean) -> (),
}

export type Failure = { key: string, reason: string, timestamp: number }

local ACRuntime = {}

local guard: any = nil
local registrations: { [string]: Registration } = {}
local failures: { Failure } = {}

-- Remotes com enforcement LIGADO. Qualquer outro registrado fica em sombra
-- (valida e registra, mas não bloqueia).
--
-- Critério: só liga onde o payload legítimo é conhecido e limitado.
--   * Stance, SVFlash, SVLaser: números/enums/bool + Tool do jogador.
--   * Whizz, Suppression: vítima é sempre um Player (confirmado no ACS_Framework).
--   * TorreEvent: ("Start", 10..130) confirmado no TorreUI.
--   * ViagemRapidaEvent: nome de destino existente no Workspace.
--   * Heist_HackSubmit: resposta do anagrama (string ≤32); a autoridade fica no handler.
--   * Refil: honeypot, nenhum cliente legítimo dispara.
--   * Equip, HitEffect, ServerBullet: promovidos após playtest com AK-47 real sem
--     rejeições de schema nos payloads legítimos (limites medidos no DataModel).
--
-- Em sombra até observar tráfego legítimo com evidência:
--   * Damage: 1 sessão de tiro real sem rejeição arg5/arg6 + autoridade do ACCombatGuard.
--   * DoorEvent: portas legítimas (comum, com chave, modo 2/3) sem rejeição de container/distância.
--   * SegurarEvent: apreensão legítima por patente autorizada sem rejeição de Tool/distância.
ACRuntime.ENFORCED = {
	["acs.stance"] = true,
	["acs.svFlash"] = true,
	["acs.svLaser"] = true,
	["acs.whizz"] = true,
	["acs.suppression"] = true,
	["acs.equip"] = true,
	["acs.hitEffect"] = true,
	["acs.serverBullet"] = true,
	["heist.hackSubmit"] = true,
	["world.torre"] = true,
	["world.viagemRapida"] = true,
	["acs.refil"] = true,
}

function ACRuntime.publish(newGuard: any, newRegistrations: { [string]: Registration }): ()
	guard = newGuard
	registrations = newRegistrations or {}
end

function ACRuntime.getGuard(): any
	return guard
end

function ACRuntime.getRegistration(key: string): Registration?
	return registrations[key]
end

-- Falhas de wiring desde o boot (para admin/log; não são SecurityEvents
-- porque não há jogador envolvido).
function ACRuntime.getFailures(): { Failure }
	return failures
end

local function recordFailure(key: string, reason: string)
	table.insert(failures, { key = key, reason = reason, timestamp = os.time() })
	if #failures > 50 then
		table.remove(failures, 1)
	end
	warn(("[ACRuntime] bind falhou em %s: %s"):format(key, reason))
end

-- Espera o bootstrap publicar. Retorna nil após o timeout.
function ACRuntime.awaitRegistration(key: string, timeout: number?): Registration?
	local deadline = os.clock() + (timeout or 5)
	while os.clock() <= deadline do
		local registration = registrations[key]
		if registration then
			return registration
		end
		task.wait(0.1)
	end
	return nil
end

function ACRuntime.isEnforced(key: string): boolean
	return ACRuntime.ENFORCED[key] == true
end

-- Liga um handler de RemoteEvent ao guard (ou conecta direto, sem anti-cheat).
function ACRuntime.bindEvent(key: string, remote: any, handler: (...any) -> ()): ()
	if typeof(remote) ~= "Instance" or not remote:IsA("RemoteEvent") then
		recordFailure(key, "remote nao e RemoteEvent")
		return
	end
	if type(handler) ~= "function" then
		recordFailure(key, "handler nao e funcao")
		return
	end

	local registration = ACRuntime.awaitRegistration(key, 5)
	if not registration then
		remote.OnServerEvent:Connect(handler)
		return
	end

	local okWrap, wrapErr = pcall(registration.wrap, handler)
	if not okWrap then
		recordFailure(key, "wrap: " .. tostring(wrapErr))
		remote.OnServerEvent:Connect(handler) -- nunca deixa o remote sem handler
		return
	end

	local okAttach, attachErr = pcall(registration.attach)
	if not okAttach then
		recordFailure(key, "attach: " .. tostring(attachErr))
		remote.OnServerEvent:Connect(handler)
		return
	end

	local okEnforce, enforceErr = pcall(registration.setEnforce, ACRuntime.isEnforced(key))
	if not okEnforce then
		-- já conectado pelo guard; não reconecta para não duplicar
		recordFailure(key, "setEnforce: " .. tostring(enforceErr))
	end
end

-- Liga um handler de RemoteFunction ao guard (ou atribui direto, sem anti-cheat).
function ACRuntime.bindFunction(key: string, remote: any, handler: (...any) -> any): ()
	if typeof(remote) ~= "Instance" or not remote:IsA("RemoteFunction") then
		recordFailure(key, "remote nao e RemoteFunction")
		return
	end
	if type(handler) ~= "function" then
		recordFailure(key, "handler nao e funcao")
		return
	end

	local registration = ACRuntime.awaitRegistration(key, 5)
	if not registration then
		remote.OnServerInvoke = handler
		return
	end

	local okWrap, wrapErr = pcall(registration.wrap, handler)
	if not okWrap then
		recordFailure(key, "wrap: " .. tostring(wrapErr))
		remote.OnServerInvoke = handler
		return
	end

	local okAttach, attachErr = pcall(registration.attach)
	if not okAttach then
		recordFailure(key, "attach: " .. tostring(attachErr))
		remote.OnServerInvoke = handler
		return
	end

	local okEnforce, enforceErr = pcall(registration.setEnforce, ACRuntime.isEnforced(key))
	if not okEnforce then
		recordFailure(key, "setEnforce: " .. tostring(enforceErr))
	end
end

return ACRuntime
