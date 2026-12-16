local RunService = game:GetService("RunService")

local SPEED = math.rad(90)
local ANGULO_ABERTURA = math.rad(90)
local TEMPO_ABERTA = 2

local portas = {}

-- Procura todos os Models que possuem uma Part chamada "Porta"
for _, objeto in ipairs(workspace:GetDescendants()) do
	if objeto:IsA("Model") and objeto:FindFirstChild("Porta") then

		local porta = objeto.Porta

		portas[objeto] = {
			model = objeto,
			porta = porta,
			aberta = false,
			movendo = false
		}

		porta.Touched:Connect(function(hit)
			local dados = portas[objeto]

			if not dados or dados.movendo then
				return
			end

			-- Garante que foi um personagem que tocou
			local character = hit.Parent
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")

			if not humanoid then
				return
			end

			dados.movendo = true

			local pivotInicial = objeto:GetPivot()
			local angulo = 0

			-- ABRIR
			local conexao

			conexao = RunService.Heartbeat:Connect(function(dt)
				local delta = math.min(
					SPEED * dt,
					ANGULO_ABERTURA - angulo
				)

				angulo += delta

				objeto:PivotTo(
					pivotInicial * CFrame.Angles(0, angulo, 0)
				)

				if angulo >= ANGULO_ABERTURA then
					conexao:Disconnect()
				end
			end)

			-- Fica aberta por 2 segundos
			task.wait(TEMPO_ABERTA)

			-- FECHAR
			conexao = RunService.Heartbeat:Connect(function(dt)
				local delta = math.min(
					SPEED * dt,
					angulo
				)

				angulo -= delta

				objeto:PivotTo(
					pivotInicial * CFrame.Angles(0, angulo, 0)
				)

				if angulo <= 0 then
					conexao:Disconnect()

					-- Volta exatamente para a posição original
					objeto:PivotTo(pivotInicial)

					dados.movendo = false
				end
			end)
		end)
	end
end