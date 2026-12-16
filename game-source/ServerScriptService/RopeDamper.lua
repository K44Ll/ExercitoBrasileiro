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
))--[[
	RopeDamper — ServerScriptService

	Previne que parts conectadas via RopeConstraint girem excessivamente
	quando players aplicam torque nelas (ex: placas de parkour penduradas).

	Funciona aplicando amortecimento angular (angular damping) via Heartbeat:
	  • Varre o Workspace por RopeConstraints ao iniciar e via DescendantAdded
	  • Para cada Part conectada (nao-Anchored), monitora o AssemblyAngularVelocity
	  • Se a velocidade angular ultrapassar MAX_ANGULAR_SPEED, aplica um torque
	    de resistencia proporcional para desacelera-la suavemente
	  • Usa BodyAngularVelocity para controle suave (sem teleporte brusco)

	CONFIGURACAO:
	  MAX_ANGULAR_SPEED  — limite de velocidade angular (rad/s) antes de amortecer
	  DAMPING_STRENGTH   — forca do amortecimento (0 a 1, onde 1 = para instantaneo)
	  SCAN_INTERVAL      — intervalo de re-scan para novas ropes (segundos)
--]]

local RunService = game:GetService("RunService")

-- ─── Configuracao ────────────────────────────────────────────────────────────
local MAX_ANGULAR_SPEED = 1.5    -- rad/s (velocidade maxima permitida antes de amortecer)
local DAMPING_STRENGTH  = 0.85   -- fator de reducao por frame (0.85 = reduz 15% por frame)
local TARGET_SPEED_MULT = 0.05   -- quando acima do limite, reduz pra essa fracao do limite
local SCAN_INTERVAL     = 5      -- segundos entre re-scans do workspace

-- ─── Registro de parts ───────────────────────────────────────────────────────
local trackedParts = {} -- [BasePart] = true

local function isAlreadyTracked(part)
	return trackedParts[part] == true
end

local function registerPart(part)
	if not part:IsA("BasePart") then return end
	if part.Anchored then return end
	if isAlreadyTracked(part) then return end

	trackedParts[part] = true

	-- Remove da lista se a part for destruida
	part.AncestryChanged:Connect(function()
		if not part:IsDescendantOf(workspace) then
			trackedParts[part] = nil
		end
	end)
end

local function scanForRopeParts(root)
	root = root or workspace
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("RopeConstraint") then
			-- Registra as parts nos dois extremos da corda
			if desc.Attachment0 then
				local part = desc.Attachment0.Parent
				if part and part:IsA("BasePart") and not part.Anchored then
					registerPart(part)
				end
			end
			if desc.Attachment1 then
				local part = desc.Attachment1.Parent
				if part and part:IsA("BasePart") and not part.Anchored then
					registerPart(part)
				end
			end
		end
	end
end

-- ─── Detecta novas ropes dinamicamente ───────────────────────────────────────
workspace.DescendantAdded:Connect(function(desc)
	if desc:IsA("RopeConstraint") then
		task.defer(function()
			if desc.Attachment0 then
				local part = desc.Attachment0.Parent
				if part and part:IsA("BasePart") and not part.Anchored then
					registerPart(part)
				end
			end
			if desc.Attachment1 then
				local part = desc.Attachment1.Parent
				if part and part:IsA("BasePart") and not part.Anchored then
					registerPart(part)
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

-- ─── Loop de amortecimento ────────────────────────────────────────────────────
RunService.Heartbeat:Connect(function()
	for part in pairs(trackedParts) do
		-- Garante que a part ainda existe e nao foi ancorada
		if not part.Parent or part.Anchored then
			trackedParts[part] = nil
			continue
		end

		local angVel = part.AssemblyAngularVelocity
		local speed  = angVel.Magnitude

		if speed > MAX_ANGULAR_SPEED then
			-- Amortece: reduz a velocidade angular para dentro do limite
			-- Aplica um fator de damping exponencial para suavizar sem brusquidade
			local targetSpeed = MAX_ANGULAR_SPEED * TARGET_SPEED_MULT
			local newSpeed = speed * DAMPING_STRENGTH
			newSpeed = math.max(newSpeed, targetSpeed)

			-- Mantém a direcao, apenas reduz a magnitude
			part.AssemblyAngularVelocity = (angVel / speed) * newSpeed
		end
	end
end)

print("[RopeDamper] Sistema de amortecimento carregado. Parts rastreadas: " .. (function()
	local count = 0
	for _ in pairs(trackedParts) do count += 1 end
	return count
end)())