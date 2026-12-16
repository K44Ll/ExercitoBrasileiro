local Players = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")
local ev_device = rs:WaitForChild("Eventos"):WaitForChild("EnviarDevice")
local http = game:GetService("HttpService")
local teams = game:GetService("Teams")

local API_BASE = "http://node62.lunes.host:3233"
local API_PASSWORD = "<segredo>"

-- Nunca escrever a senha no Output, nem quando a mensagem de erro do HttpService traz a URL.
local function redact(value)
	local text = tostring(value)
	local start = text:find(API_PASSWORD, 1, true)
	while start do
		text = text:sub(1, start - 1) .. "<segredo>" .. text:sub(start + #API_PASSWORD)
		start = text:find(API_PASSWORD, 1, true)
	end
	return text
end

function puxapat(plr)

	print("[DEBUG] Iniciando puxapat para:", plr.Name)

	local url = API_BASE .. "/patente/" .. API_PASSWORD .. "/" .. plr.UserId

	local success, result = pcall(function()

		print("[DEBUG] Enviando GET...")

		local response = http:GetAsync(url)

		print("[DEBUG] Resposta recebida:")
		print(response)

		local data = http:JSONDecode(response)

		print("[DEBUG] JSON decodificado")

		if not data["return"] then
			warn("[DEBUG] Campo return não encontrado, assumindo Civil")
			return "[C]"
		end

		local patente = tostring(data["return"])

		print("[DEBUG] Patente recebida:", patente)

		-- conversão especial
		if patente == "0" then
			print("[DEBUG] Patente 0 detectada, convertendo para [C]")
			patente = "[C]"
		end

		return patente

	end)

	if success then

		print("[DEBUG] Patente obtida com sucesso:", result)

		return result

	else

		warn("[ERRO] Falha ao puxar patente:")
		warn(redact(result))

		return "[C]"

	end
end

function datime(plr, pat)

	local pat_div = {
		['[C]'] = teams['[C] Civil'],

		['[Rcr]'] = teams['[PR] Praças'],
		['[Sd]'] = teams['[PR] Praças'],
		['[Cb]'] = teams['[PR] Praças'],

		['[3° Sgt]'] = teams['[GD] Graduados'],
		['[2° Sgt]'] = teams['[GD] Graduados'],
		['[1° Sgt]'] = teams['[GD] Graduados'],
		['[ST]'] = teams['[GD] Graduados'],

		['[Asp]'] = teams['[OF] Oficiais'],
		['[2° Ten]'] = teams['[OF] Oficiais'],
		['[1° Ten]'] = teams['[OF] Oficiais'],
		['[Cap]'] = teams['[OF] Oficiais'],
		['[Maj]'] = teams['[OF] Oficiais'],
		['[Ten-Cel]'] = teams['[OF] Oficiais'],
		['[Cel]'] = teams['[OF] Oficiais'],
		['[Gen-Brig]'] = teams['[OF] Oficiais'],
		['[Gen-Div]'] = teams['[OF] Oficiais'],
		['[Gen-Ex]'] = teams['[OF] Oficiais'],
		['[SCmdt]'] = teams['[OF] Oficiais'],
		['[Cmdt]'] = teams['[OF] Oficiais']
	}

	local team = pat_div[pat]

	if team then

		plr.Team = team

		print("[DEBUG] Time aplicado:", team.Name)

	else

		warn("[ERRO] Nenhum time encontrado para patente:", pat)

	end
end

function dadivisao(plr)
	print("[DEBUG] Iniciando puxar divisão para:", plr.Name)
	local url = API_BASE .. "/div/divisao/" .. API_PASSWORD .. "/" .. plr.UserId
	local success, result = pcall(function()
		local response = http:GetAsync(url)
		local data = http:JSONDecode(response)
		if not data["return"] or data["return"] == "0" then
			return "N/A"
		end
		return tostring(data["return"])
	end)
	
	local divisaoStr = "N/A"
	if success then
		print("[DEBUG] Divisão obtida com sucesso:", result)
		divisaoStr = result
	else
		warn("[ERRO] Falha ao puxar divisão:")
		warn(redact(result))
	end
	
	local mapDiv = {
		['[CIE]'] = teams['[CIE] Centro de Inteligência do Exército'],
		['[BAC]'] = teams['[BAC] Comandos'],
		['[FE]'] = teams['[FE] Forças Especiais'],
		['[PE]'] = teams['[PE] Polícia do Exército'],
		['[Dev]'] = teams['[OF] Oficiais'],
		['[Co-Dev]'] = teams['[OF] Oficiais']
	}
	
	if divisaoStr ~= "N/A" and mapDiv[divisaoStr] then
		plr.Team = mapDiv[divisaoStr]
		print("[DEBUG] Time de divisão aplicado:", mapDiv[divisaoStr].Name)
	end
	
	return divisaoStr
end

local function buscarDadoPerfil(plr, rota)
	local url = API_BASE .. "/" .. rota .. "/" .. API_PASSWORD .. "/" .. plr.UserId
	local success, result = pcall(function()
		local response = http:GetAsync(url)
		local data = http:JSONDecode(response)
		local value = data and data["return"]
		if value == nil or value == false then
			return "N/A"
		end
		value = tostring(value)
		if value == "" or value == "0" or value == "nil" then
			return "N/A"
		end
		return value
	end)

	if not success then
		warn("[PERFIL] Falha ao carregar " .. rota .. " de " .. plr.Name .. ": " .. redact(result))
		return "N/A"
	end

	return result
end

function DaItem(plr)
	local ls = plr:WaitForChild("leaderstats")
	local patente = ls:WaitForChild("Patente")

	while patente.Value == 'CARREGANDO...' do
		task.wait(0.1)
	end
	
	local teamName = plr.Team and plr.Team.Name or ""
	
	-- Regras da Prancheta
	local isCaboOrHigher = false
	local pat = patente.Value
	if pat ~= "[Rcr]" and pat ~= "[Sd]" and pat ~= "[C]" then
		-- Se não for recruta, soldado ou civil, então é Cabo+
		isCaboOrHigher = true
	end
	
	local notPracaOrCivil = (teamName ~= "[PR] Praças" and teamName ~= "[C] Civil")
	
	local hasPrancheta = isCaboOrHigher or notPracaOrCivil
	local hasSegurar = notPracaOrCivil
	
	-- Give Prancheta e Recrutamento
	if hasPrancheta then
		local prancheta = rs.Gd:FindFirstChild("Prancheta")
		if prancheta then
			prancheta:Clone().Parent = plr.Backpack
			if plr:FindFirstChild("StarterGear") then
				prancheta:Clone().Parent = plr.StarterGear
			end
		end
		
		local recrutamento = rs.Gd:FindFirstChild("Recrutamento")
		if recrutamento then
			recrutamento:Clone().Parent = plr.Backpack
			if plr:FindFirstChild("StarterGear") then
				recrutamento:Clone().Parent = plr.StarterGear
			end
		end
	end
	
	-- Give Segurar
	if hasSegurar then
		local segurar = rs.Gd:FindFirstChild("Segurar")
		if segurar then
			segurar:Clone().Parent = plr.Backpack
			if plr:FindFirstChild("StarterGear") then
				segurar:Clone().Parent = plr.StarterGear
			end
		end
	end
end

local function onPlayerAdded(plr)

	if plr:FindFirstChild("leaderstats") then
		return
	end

	print("[TAG SYSTEM] Player entrou:", plr.Name)

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = plr

	print("[DEBUG] Leaderstats criado")

	local Patente = Instance.new("StringValue")
	Patente.Name = "Patente"
	Patente.Value = "CARREGANDO..."
	Patente.Parent = leaderstats

	print("[DEBUG] Patente criada")

	local Div = Instance.new("StringValue")
	Div.Name = "Divisão"
	Div.Value = "CARREGANDO..."
	Div.Parent = leaderstats

	print("[DEBUG] Divisão criada")

	local Subdivisao = Instance.new("StringValue")
	Subdivisao.Name = "Subdivisão"
	Subdivisao.Value = "CARREGANDO..."
	Subdivisao.Parent = leaderstats

	local Curso = Instance.new("StringValue")
	Curso.Name = "Curso"
	Curso.Value = "CARREGANDO..."
	Curso.Parent = leaderstats

	local Dispositivo = Instance.new("StringValue")
	Dispositivo.Name = "Dispositivo"
	Dispositivo.Value = "-"
	Dispositivo.Parent = leaderstats

	-- Sinal explícito de "carregamento do servidor concluído" (o atributo homônimo é mantido por compatibilidade).
	local Ready = Instance.new("BoolValue")
	Ready.Name = "Ready"
	Ready.Value = false
	Ready.Parent = leaderstats

	print("[DEBUG] Dispositivo criado")

	task.spawn(function()

		print("[DEBUG] Iniciando carregamento da patente")

		local patente = puxapat(plr)

		print("[DEBUG] Valor retornado:", patente)

		datime(plr, patente)

		Div.Value = dadivisao(plr)

		print("[DEBUG] Divisão aplicada:", Div.Value)

		Subdivisao.Value = buscarDadoPerfil(plr, "subdiv")
		Curso.Value = buscarDadoPerfil(plr, "curso")

		print("[DEBUG] Subdivisão aplicada:", Subdivisao.Value)
		print("[DEBUG] Curso aplicado:", Curso.Value)

		Patente.Value = patente

		print("[DEBUG] Patente aplicada ao player")

		local ok, err = pcall(DaItem, plr)
		if not ok then
			warn("[ERRO] Falha ao entregar itens para " .. plr.Name .. ": " .. tostring(err))
		end

		if leaderstats.Parent then
			Ready.Value = true
			leaderstats:SetAttribute("Ready", true)
		end

	end)

end

Players.PlayerAdded:Connect(onPlayerAdded)

for _, plr in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, plr)
end

ev_device.OnServerEvent:Connect(function(plr, device)

	print("[DEBUG] Device recebido:", plr.Name, device)

	local allowed = {
		M = "📱",
		P = "💻",
		C = "🎮"
	}

	local icon = allowed[device]

	if not icon then
		warn("[ERRO] Dispositivo inválido:", plr.Name, device)
		return
	end

	if plr:FindFirstChild("leaderstats")
		and plr.leaderstats:FindFirstChild("Dispositivo")
	then

		plr.leaderstats.Dispositivo.Value = icon

		print("[DEBUG] Dispositivo atualizado para:", icon)

	else

		warn("[ERRO] Leaderstats/Dispositivo não encontrado para:", plr.Name)

	end
end)
