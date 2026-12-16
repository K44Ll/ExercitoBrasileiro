local Players = game:GetService("Players")

local BILLBOARD_SIZE = UDim2.new(0, 340, 0, 58)

print("[TAG SYSTEM] Script iniciado")

Players.PlayerAdded:Connect(function(player)

	print("[TAG SYSTEM] Player entrou:", player.Name)

	local leaderstats = player:WaitForChild("leaderstats", 10)
	if not leaderstats then
		warn("[TAG SYSTEM] leaderstats NÃO encontrado:", player.Name)
		return
	end

	local divisao = leaderstats:WaitForChild("Divisão", 10)
	local patente = leaderstats:WaitForChild("Patente", 10)
	local dispositivo = leaderstats:WaitForChild("Dispositivo", 10)
	local subdivisao = leaderstats:WaitForChild("Subdivisão", 15)
	local curso = leaderstats:WaitForChild("Curso", 15)

	---------------------------------------------------
	-- FIX VIP (ROBUSTO)
	---------------------------------------------------
	local vip = player:FindFirstChild("VIP")

	if not vip then
		print("[TAG SYSTEM] VIP ainda não existe, aguardando...")
		vip = player:WaitForChild("VIP", 30)
	end

	if not divisao then warn("[TAG] Divisão não existe") return end
	if not patente then warn("[TAG] Patente não existe") return end
	if not dispositivo then warn("[TAG] Dispositivo não existe") return end
	if not subdivisao then warn("[TAG] Subdivisão não existe") return end
	if not curso then warn("[TAG] Curso não existe") return end
	if not vip then warn("[TAG] VIP não apareceu; a tag segue sem o dourado") end

	print("[TAG SYSTEM] Stats carregados:", player.Name)

	---------------------------------------------------
	-- FUNÇÃO DO CHARACTER
	---------------------------------------------------
	local function onCharacter(character)

		print("[TAG SYSTEM] Character spawnado:", player.Name)

		local head = character:WaitForChild("Head", 10)

		if not head then
			warn("[TAG SYSTEM] HEAD não encontrado:", player.Name)
			return
		end

		print("[TAG SYSTEM] Head encontrado:", player.Name)

		local old = head:FindFirstChild("PlayerTag")
		if old then
			print("[TAG SYSTEM] Removendo tag antiga")
			old:Destroy()
		end

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "PlayerTag"
		billboard.Parent = head

		print("[TAG SYSTEM] Billboard criado e parentado")

		billboard.Size = BILLBOARD_SIZE
		billboard.StudsOffset = Vector3.new(0, 2.95, 0)
		billboard.AlwaysOnTop = true
		billboard.MaxDistance = 100
		billboard.LightInfluence = 0

		local container = Instance.new("Frame")
		container.Name = "Container"
		container.Parent = billboard
		container.Size = UDim2.new(1, 0, 1, 0)
		container.BackgroundTransparency = 1

		local nome = Instance.new("TextLabel")
		nome.Name = "Nome"
		nome.Parent = container
		nome.Size = UDim2.new(1, 0, 0, 31)
		nome.BackgroundTransparency = 1
		nome.Font = Enum.Font.GothamBold
		nome.TextSize = 18
		nome.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		nome.TextStrokeTransparency = 0.35
		nome.TextXAlignment = Enum.TextXAlignment.Center
		nome.TextTruncate = Enum.TextTruncate.AtEnd

		local infos = Instance.new("TextLabel")
		infos.Name = "Informacoes"
		infos.Parent = container
		infos.Size = UDim2.new(1, 0, 0, 25)
		infos.Position = UDim2.new(0, 0, 0, 30)
		infos.BackgroundTransparency = 1
		infos.Font = Enum.Font.Gotham
		infos.TextSize = 14
		infos.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		infos.TextStrokeTransparency = 0.42
		infos.TextXAlignment = Enum.TextXAlignment.Center
		infos.TextTruncate = Enum.TextTruncate.AtEnd

		local function atualizar()

			print("[TAG SYSTEM] Atualizando tag:", player.Name)

			local teamColor = player.Team and player.Team.TeamColor.Color or Color3.fromRGB(255, 255, 255)
			-- Reconsulta o VIP: ele pode aparecer depois do timeout de 30 s
			local vipNow = player:FindFirstChild("VIP")
			local isVip = vipNow ~= nil and vipNow.Value == true
			local accentColor = isVip and Color3.fromRGB(255, 215, 0) or teamColor

			nome.TextColor3 = accentColor
			infos.TextColor3 = teamColor
			infos.Text = divisao.Value .. " | " .. subdivisao.Value .. " | " .. curso.Value

			if isVip then
				nome.Text = player.Name .. " - " .. patente.Value .. " [VIP]"
			else
				nome.Text = player.Name .. " - " .. patente.Value
			end

			print("[TAG SYSTEM] Nome:", nome.Text)
			print("[TAG SYSTEM] Infos:", divisao.Value, patente.Value, subdivisao.Value, curso.Value)
		end

		atualizar()

		---------------------------------------------------
		-- UPDATE AUTOMÁTICO
		---------------------------------------------------

		divisao:GetPropertyChangedSignal("Value"):Connect(atualizar)
		patente:GetPropertyChangedSignal("Value"):Connect(atualizar)
		subdivisao:GetPropertyChangedSignal("Value"):Connect(atualizar)
		curso:GetPropertyChangedSignal("Value"):Connect(atualizar)
		if vip then
			vip:GetPropertyChangedSignal("Value"):Connect(atualizar)
		end
		player:GetPropertyChangedSignal("Team"):Connect(atualizar)

		print("[TAG SYSTEM] Eventos conectados")

	end

	---------------------------------------------------
	-- FIX CHARACTER EXISTENTE
	---------------------------------------------------
	player.CharacterAdded:Connect(onCharacter)

	if player.Character then
		onCharacter(player.Character)
	end

end)