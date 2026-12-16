--!strict
--[[
	ACRuntime - ponte entre o ACBootstrap e os handlers do jogo.

	O ACBootstrap cria o guard, instala os schemas e publica aqui. Cada
	script de sistema busca o registro do seu remote e faz bind:

	  local registration = ACRuntime.awaitRegistration("world.torre", 5)
	  ACRuntime.bindEvent("world.torre", remote, handler)

	- bindEvent/bindFunction: se o anti-cheat estiver presente, o guard vira o
	  dono da conexão (wrap + attach + setEnforce conforme ACRuntime.ENFORCED);
	  se não estiver, mantém a conexão antiga (o jogo não quebra).
	- A espera é limitada (task.wait) porque a ordem de execução dos Scripts do
	  servidor não é garantida.
	- Nenhum serviço do Roblox é usado aqui: é um módulo de estado puro.
]]

type Registration = {
	name: string,
	wrap: (handler: any) -> any,
	attach: () -> any,
	setEnforce: (enabled: boolean) -> (),
}

local ACRuntime = {}

local guard: any = nil
local registrations: { [string]: Registration } = {}

-- Remotes com enforcement LIGADO. Qualquer outro registrado fica em sombra
-- (valida e registra, mas não bloqueia).
--
-- Critério: só liga onde o payload legítimo é conhecido e limitado.
--   * Stance, SVFlash, SVLaser: números/enums/bool + Tool do jogador.
--   * Whizz, Suppression: vítima é sempre um Player (confirmado no ACS_Framework).
--   * TorreEvent: ("Start", 10..130) confirmado no TorreUI.
--   * ViagemRapidaEvent: nome de destino existente no Workspace.
--   * Heist_HackSubmit: booleano do minigame (autoridade fica no handler).
--   * Refil: honeypot, nenhum cliente legítimo dispara.
--
-- Em sombra até calibrar com playtest:
--   * Damage, DoorEvent, SegurarEvent, Equip, HitEffect, ServerBullet.
ACRuntime.ENFORCED = {
	["acs.stance"] = true,
	["acs.svFlash"] = true,
	["acs.svLaser"] = true,
	["acs.whizz"] = true,
	["acs.suppression"] = true,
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
	local registration = ACRuntime.awaitRegistration(key, 5)
	if not registration then
		remote.OnServerEvent:Connect(handler)
		return
	end
	registration:wrap(handler)
	registration:attach()
	registration:setEnforce(ACRuntime.isEnforced(key))
end

-- Liga um handler de RemoteFunction ao guard (ou atribui direto, sem anti-cheat).
function ACRuntime.bindFunction(key: string, remote: any, handler: (...any) -> any): ()
	local registration = ACRuntime.awaitRegistration(key, 5)
	if not registration then
		remote.OnServerInvoke = handler
		return
	end
	registration:wrap(handler)
	registration:attach()
	registration:setEnforce(ACRuntime.isEnforced(key))
end

return ACRuntime
