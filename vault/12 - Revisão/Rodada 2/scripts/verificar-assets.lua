--!nonstrict
-- verificar-assets.lua
-- Verificação pós-importação dos props 3D do Exército Brasileiro [EB].
-- Alvo: execute_luau (datamodel_type = "Edit", studio_id f4086611-5482-4136-b54c-4a6a44edff81).
--
-- Padrão = SOMENTE LEITURA: não insere, não ancora, não corrige, não salva.
-- A inserção (equivalente Luau do insert_asset do MCP) só acontece com
-- CONFIG.permitirInsercao = true, em rodada de correção autorizada.
--
-- Manifesto montado a partir dos .glb em C:\Users\Dell\ExercitoBrasileiro\assets-3d:
-- dimsEsperadas = accessor POSITION min/max do glTF convertido para studs
-- (metros / 0.28). Inferido: transforms de nó ignoradas, glTF em metros.

local CONFIG = {
	permitirInsercao = false, -- true só com autorização: usa InsertService:LoadAsset se o modelo não estiver no jogo
	pastaStaging = "Workspace.EB_Assets_Importados", -- pasta de destino dos props importados
	toleranciaMaiorDimensao = 0.15, -- 15% na maior dimensão
	toleranciaPorEixo = 0.20, -- 20% eixo a eixo (pega modelo deitado/rotacionado)
}

local MANIFEST = {
	{ nome = "12-armario-quartel", assetId = "", dimsEsperadas = Vector3.new(3.6, 6.5, 2.0) },
	{ nome = "12-beliche-militar", assetId = "", dimsEsperadas = Vector3.new(6.8, 6.1, 3.1) },
	{ nome = "12-cone-transito", assetId = "", dimsEsperadas = Vector3.new(1.3, 2.0, 1.3) },
	{ nome = "12-mesa-oficial", assetId = "", dimsEsperadas = Vector3.new(5.0, 3.9, 2.5) },
	{ nome = "12-placa-unidade", assetId = "", dimsEsperadas = Vector3.new(4.0, 1.5, 0.2) },
	{ nome = "12-poste-bandeira", assetId = "", dimsEsperadas = Vector3.new(1.3, 10.9, 1.4) },
	{ nome = "luminaria-pendente", assetId = "", dimsEsperadas = Vector3.new(3.7, 6.0, 3.7) },
	{ nome = "poste-iluminacao", assetId = "", dimsEsperadas = Vector3.new(8.4, 26.6, 2.4) },
}

for _, entrada in MANIFEST do
	entrada.path = CONFIG.pastaStaging .. "." .. entrada.nome
end

local function resolverInstancia(path)
	local atual = game
	for trecho in string.gmatch(path, "[^%.]+") do
		local filho = atual:FindFirstChild(trecho)
		if not filho then
			return nil
		end
		atual = filho
	end
	return atual
end

local function arredondar(n)
	return math.round(n * 10) / 10
end

local function vetorParaTabela(v)
	return { x = arredondar(v.X), y = arredondar(v.Y), z = arredondar(v.Z) }
end

local function verificarModelo(entrada, model)
	local motivos = {}
	local avisos = {}
	local meshes, texturizadas, desancoradas = 0, 0, 0

	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			meshes += 1
			local sa = d:FindFirstChildWhichIsA("SurfaceAppearance")
			if (sa and sa.ColorMap ~= "") or d.TextureID ~= "" then
				texturizadas += 1
			end
		end
		if d:IsA("BasePart") and not d.Anchored then
			desancoradas += 1
		end
	end

	if meshes == 0 then
		table.insert(motivos, "nenhum MeshPart")
	end
	if texturizadas == 0 then
		table.insert(motivos, "nenhuma textura (ColorMap/TextureID vazios)")
	elseif texturizadas < meshes then
		table.insert(avisos, string.format("%d de %d MeshParts sem textura", meshes - texturizadas, meshes))
	end
	if desancoradas > 0 then
		table.insert(motivos, string.format("%d BasePart(s) desancorada(s)", desancoradas))
	end

	local okBox, _, tamanho = pcall(function()
		return model:GetBoundingBox()
	end)

	local info = {
		meshParts = meshes,
		texturizadas = texturizadas,
		desancoradas = desancoradas,
	}

	if okBox and tamanho then
		info.tamanhoStuds = vetorParaTabela(tamanho)
		info.esperadoStuds = vetorParaTabela(entrada.dimsEsperadas)
		local maiorEsperada = math.max(entrada.dimsEsperadas.X, entrada.dimsEsperadas.Y, entrada.dimsEsperadas.Z)
		local maiorAtual = math.max(tamanho.X, tamanho.Y, tamanho.Z)
		if maiorAtual <= 1e-6 then
			table.insert(motivos, "bounding box degenerada")
		else
			local fator = maiorEsperada / maiorAtual
			info.fatorEscalaSugerido = arredondar(fator)
			if math.abs(maiorAtual - maiorEsperada) / maiorEsperada > CONFIG.toleranciaMaiorDimensao then
				table.insert(motivos, string.format(
					"escala: maior dimensão %.1f studs vs %.1f esperados (fator sugerido %.2f)",
					maiorAtual, maiorEsperada, fator))
			end
		end
		-- eixo a eixo: dimensões ordenadas batem, mas Y diverge => modelo deitado/rotacionado
		local esperados = { entrada.dimsEsperadas.X, entrada.dimsEsperadas.Y, entrada.dimsEsperadas.Z }
		local atuais = { tamanho.X, tamanho.Y, tamanho.Z }
		table.sort(esperados)
		table.sort(atuais)
		local ordenadosOk = true
		for i = 1, 3 do
			if math.abs(atuais[i] - esperados[i]) / math.max(esperados[i], 1e-3) > CONFIG.toleranciaPorEixo then
				ordenadosOk = false
			end
		end
		if math.abs(tamanho.Y - entrada.dimsEsperadas.Y) / math.max(entrada.dimsEsperadas.Y, 1e-3) > CONFIG.toleranciaPorEixo then
			if ordenadosOk then
				table.insert(avisos, "Y diverge mas dimensões ordenadas batem: possível rotação/deitado")
			end
		end
	else
		table.insert(motivos, "GetBoundingBox falhou: " .. tostring(tamanho))
	end

	return {
		nome = entrada.nome,
		assetId = entrada.assetId,
		status = (#motivos > 0) and "FAIL" or "OK",
		motivos = motivos,
		avisos = avisos,
		info = info,
	}
end

local function inserirPorId(entrada)
	local InsertService = game:GetService("InsertService")
	local pasta = resolverInstancia(CONFIG.pastaStaging)
	if not pasta then
		pasta = Instance.new("Folder")
		pasta.Name = string.match(CONFIG.pastaStaging, "[^%.]+$")
		pasta.Parent = game:GetService("Workspace")
	end
	local assetIdNumero = tonumber(entrada.assetId)
	if not assetIdNumero then
		return nil, "assetId inválido: " .. tostring(entrada.assetId)
	end
	local ok, model = pcall(function()
		return InsertService:LoadAsset(assetIdNumero)
	end)
	if not ok or not model then
		return nil, "LoadAsset falhou: " .. tostring(model)
	end
	model.Name = entrada.nome
	model.Parent = pasta
	game:GetService("ChangeHistoryService"):SetWaypoint("Inserir " .. entrada.nome)
	return model, "inserido agora via InsertService:LoadAsset"
end

local resultados = {}
local resumo = { OK = 0, FAIL = 0, PENDENTE = 0 }

for _, entrada in MANIFEST do
	local model = resolverInstancia(entrada.path)
	local nota = nil

	if not model and CONFIG.permitirInsercao and entrada.assetId ~= "" then
		model, nota = inserirPorId(entrada)
	end

	if model and model:IsA("Model") then
		local resultado = verificarModelo(entrada, model)
		if nota then
			table.insert(resultado.avisos, nota)
		end
		resumo[resultado.status] += 1
		table.insert(resultados, resultado)
	else
		resumo.PENDENTE += 1
		table.insert(resultados, {
			nome = entrada.nome,
			assetId = entrada.assetId,
			status = "PENDENTE",
			motivo = entrada.assetId == "" and "sem assetId e sem instância no DataModel"
				or "assetId presente, mas modelo não encontrado no path",
		})
	end
end

return { resumo = resumo, resultados = resultados, modoInsercao = CONFIG.permitirInsercao }
