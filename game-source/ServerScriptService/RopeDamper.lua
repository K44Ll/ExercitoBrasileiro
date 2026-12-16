--[[
	RopeDamper — ServerScriptService

	Previne que parts penduradas via RopeConstraint girem/oscilem excessivamente.
	A placa pode inclinar levemente ao ser pisada, mas desacelera e estabiliza
	de forma natural em ~1 segundo sem travar a fisica.

	Mecanismo:
	  1. Damping PASSIVO  — aplica exponential decay toda frame (fica cada vez mais lento).
	     O resultado é que qualquer rotacao decai naturalmente como se houvesse ar/resistencia.
	  2. Hard cap       — impede velocidade acima de MAX_ANGULAR_SPEED seja qual for a causa.
	  3. Scan dinamico  — detecta RopeConstraints novas sem precisar reiniciar.

	CONFIGURACAO (ajuste aqui se precisar de mais ou menos balanco):
--]]

local RunService = game:GetService("RunService")

-- ─── Configuracao ────────────────────────────────────────────────────────────

-- Quao rapido a rotacao decai a cada frame @ 60fps
-- 0.80 = perde 20% por frame => para em ~1s | 0.90 = mais lento | 0.60 = quase instantaneo
local PASSIVE_DAMPING   = 0.78

-- Limite absoluto de velocidade angular (rad/s).
-- 0.5 = inclina levemente | 0.2 = quase nada | 1.0 = bastante
local MAX_ANGULAR_SPEED = 0.50

-- Abaixo desse valor a fisica e ignorada (evita custo desnecessario)
local MIN_SPEED_THRESHOLD = 0.01

-- Intervalo de re-scan por novas RopeConstraints (segundos)
local SCAN_INTERVAL = 5

-- Frame de referencia para damping frame-rate-independent (60fps)
local DT_REFERENCE = 1 / 60

-- ─── Registro de parts ───────────────────────────────────────────────────────

local trackedParts = {}

local function registerPart(part)
	if not part:IsA("BasePart") then return end
	if part.Anchored then return end
	if trackedParts[part] then return end

	trackedParts[part] = true

	part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) then
			trackedParts[part] = nil
		end
	end)
end

local function scanForRopeParts(root)
	for _, desc in ipairs((root or workspace):GetDescendants()) do
		if desc:IsA("RopeConstraint") then
			if desc.Attachment0 then
				local p = desc.Attachment0.Parent
				if p and p:IsA("BasePart") and not p.Anchored then registerPart(p) end
			end
			if desc.Attachment1 then
				local p = desc.Attachment1.Parent
				if p and p:IsA("BasePart") and not p.Anchored then registerPart(p) end
			end
		end
	end
end

-- ─── Detecta novas ropes em tempo real ──────────────────────────────────────────
workspace.DescendantAdded:Connect(function(desc)
	if desc:IsA("RopeConstraint") then
		task.defer(function()
			for _, att in ipairs({ desc.Attachment0, desc.Attachment1 }) do
				if att then
					local p = att.Parent
					if p and p:IsA("BasePart") and not p.Anchored then registerPart(p) end
				end
			end
		end)
	end
end)

-- ─── Scan inicial e periodico ─────────────────────────────────────────────────
scanForRopeParts()

task.spawn(function()
	while true do
		task.wait(SCAN_INTERVAL)
		scanForRopeParts()
	end
end)

-- ─── Loop principal de amortecimento (Heartbeat) ───────────────────────────────────
RunService.Heartbeat:Connect(function(dt)
	-- Calcula o fator de damping correto para o dt atual (frame-rate independent)
	-- Ex: @ 30fps o damping sera PASSIVE_DAMPING^2 (duas vezes mais que @ 60fps)
	local dampFactor = PASSIVE_DAMPING ^ (dt / DT_REFERENCE)

	for part in pairs(trackedParts) do
		if not part.Parent or part.Anchored then
			trackedParts[part] = nil
			continue
		end

		local angVel = part.AssemblyAngularVelocity
		local speed  = angVel.Magnitude

		-- Ignora parts que mal se movem (economiza processamento)
		if speed < MIN_SPEED_THRESHOLD then continue end

		-- 1) Decaimento passivo exponencial (natural, como resistencia do ar)
		local newVel = angVel * dampFactor

		-- 2) Hard cap: nunca ultrapassar MAX_ANGULAR_SPEED independente do impacto
		local newSpeed = newVel.Magnitude
		if newSpeed > MAX_ANGULAR_SPEED then
			newVel = newVel * (MAX_ANGULAR_SPEED / newSpeed)
		end

		part.AssemblyAngularVelocity = newVel
	end
end)

print(string.format("[RopeDamper] Carregado. Parts: %d | MaxSpeed: %.2f rad/s | Damping: %.0f%%/frame",
	(function() local c = 0; for _ in pairs(trackedParts) do c += 1 end; return c end)(),
	MAX_ANGULAR_SPEED,
	(1 - PASSIVE_DAMPING) * 100
))