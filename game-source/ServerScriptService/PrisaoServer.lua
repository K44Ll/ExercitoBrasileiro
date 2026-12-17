local Players       = game:GetService("Players")
local TweenService  = game:GetService("TweenService")
local DataStoreService = game:GetService("DataStoreService")
local RunService    = game:GetService("RunService")
local rs            = game:GetService("ReplicatedStorage")
local ss            = game:GetService("ServerStorage")
local TextSafety    = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local PRISON_TEXT_COOLDOWN = 30
local PRISON_REASON_MAX_LENGTH = 100
local PENALIDADE_FUGA = 5 * 60
local fechando = false

-- Remotes
local remotes        = rs:WaitForChild("PrisaoRemotes")
local AbrirGUI       = remotes:WaitForChild("AbrirGUI")
local ConfirmarPrisao = remotes:WaitForChild("ConfirmarPrisao")
local CancelarPrisao = remotes:WaitForChild("CancelarPrisao")
local UpdateCountdown = remotes:WaitForChild("UpdateCountdown")
local LiberarPreso   = remotes:WaitForChild("LiberarPreso")
local SolicitarAlvo  = remotes:WaitForChild("SolicitarAlvo")

-- DataStore para persistência
local PrisaoStore = DataStoreService:GetDataStore("PrisaoEB_v1")

-- [SEGURANCA] Lista POSITIVA: so estas patentes podem prender.
-- Patente desconhecida (ou com grafia diferente) fica sem a Tool.
local OFICIAIS = {
    ["[Asp]"]      = true,
    ["[2\xc2\xb0 Ten]"] = true,
    ["[1\xc2\xb0 Ten]"] = true,
    ["[Cap]"]      = true,
    ["[Maj]"]      = true,
    ["[Ten-Cel]"]  = true,
    ["[Cel]"]      = true,
    ["[Gen-Brig]"] = true,
    ["[Gen-Div]"]  = true,
    ["[Gen-Ex]"]   = true,
    ["[SCmdt]"]    = true,
    ["[Cmdt]"]     = true,
}

-- Estado das celas: celaState[i] = {ocupado=bool, preso=Player, countdown=int, thread=coroutine}
local NUM_CELAS = 8
local celaState = {}
for i = 1, NUM_CELAS do
    celaState[i] = {ocupado = false, preso = nil, countdown = 0}
end

-- Espera o alvo da GUI do oficial: oficialId -> alvoPlayer
local aguardandoConfirmacao = {}

-- Helper: verifica se patente é de oficial
local function isOficial(plr)
    local ls = plr:FindFirstChild("leaderstats")
    if not ls then return false end
    local pat = ls:FindFirstChild("Patente")
    if not pat then return false end
    return OFICIAIS[pat.Value] == true
end

-- Ordem hierarquica oficial (mesma do SegurarService/Policy: menor = mais baixo)
local PATENTE_ORDEM = {
    ["[C]"] = 1,
    ["[Rcr]"] = 2, ["[Sd]"] = 3, ["[Cb]"] = 4,
    ["[3\xc2\xb0 Sgt]"] = 5, ["[2\xc2\xb0 Sgt]"] = 6, ["[1\xc2\xb0 Sgt]"] = 7, ["[ST]"] = 8,
    ["[Asp]"] = 9, ["[2\xc2\xb0 Ten]"] = 10, ["[1\xc2\xb0 Ten]"] = 11, ["[Cap]"] = 12,
    ["[Maj]"] = 13, ["[Ten-Cel]"] = 14, ["[Cel]"] = 15,
    ["[Gen-Brig]"] = 16, ["[Gen-Div]"] = 17, ["[Gen-Ex]"] = 18,
    ["[SCmdt]"] = 19, ["[Cmdt]"] = 20,
}

local function rankOf(plr)
    local ls = plr and plr:FindFirstChild("leaderstats")
    local pat = ls and ls:FindFirstChild("Patente")
    return pat and PATENTE_ORDEM[pat.Value] or nil
end

-- [SEGURANCA] Hierarquia: oficial só prende quem for estritamente mais baixo.
-- Rank desconhecido de qualquer lado nega (fail-closed); NPC não tem patente.
local function podePrender(oficial, alvo)
    if not alvo:IsA("Player") then return true end
    local meu = rankOf(oficial)
    local dele = rankOf(alvo)
    if not meu or not dele then return false end
    return meu > dele
end

-- Normaliza alvo (Player ou personagem) para comparar com o que já está na cela
local function alvoNormalizado(alvo)
    if alvo:IsA("Player") then return alvo, alvo.Character end
    return alvo, alvo
end

-- [SEGURANCA] Alvo já preso ou já reservado por outro oficial?
local function alvoIndisponivel(oficial, alvo)
    local alvoObj, alvoChar = alvoNormalizado(alvo)
    for i = 1, NUM_CELAS do
        local ocupante = celaState[i].preso
        if ocupante == alvoObj or (alvoChar and ocupante == alvoChar) then
            return true, "ja esta preso"
        end
    end
    for uid, pendente in pairs(aguardandoConfirmacao) do
        if uid ~= oficial.UserId then
            local pendObj, pendChar = alvoNormalizado(pendente)
            if pendObj == alvoObj or (alvoChar and pendChar == alvoChar) then
                return true, "ja esta sendo preso por outro oficial"
            end
        end
    end
    return false, nil
end

-- Helper: localiza a cela. As celas vivem em Workspace.PRISAO (Cela1..Cela8);
-- o fallback mantem compatibilidade com o layout antigo (CelaN na raiz do Workspace).
local function getCela(celaIndex)
    local prisao = workspace:FindFirstChild("PRISAO")
    local cela = prisao and prisao:FindFirstChild("Cela" .. celaIndex)
    if cela then return cela end
    return workspace:FindFirstChild("Cela" .. celaIndex)
end

-- Helper: abre/fecha porta via Tween (desliza para cima para abrir)
local portaOrigins = {}
local portaTweens = {}

local function getPorta(celaIndex)
    local cela = getCela(celaIndex)
    if not cela then return nil end
    return cela:FindFirstChild("Porta")
end

local function tweenPorta(celaIndex, offset)
    local porta = getPorta(celaIndex)
    if not porta then return end
    if not portaOrigins[celaIndex] then
        portaOrigins[celaIndex] = porta.CFrame
    end
    local anterior = portaTweens[celaIndex]
    if anterior then anterior:Cancel() end
    porta.Anchored = true
    local targetCF = portaOrigins[celaIndex] + (offset or Vector3.new(0, 0, 0))
    local tween = TweenService:Create(porta, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {CFrame = targetCF})
    portaTweens[celaIndex] = tween
    tween:Play()
end

local function fecharPorta(celaIndex)
    -- CanCollide=true ja no inicio do fechamento
    local porta = getPorta(celaIndex)
    if porta then porta.CanCollide = true end
    tweenPorta(celaIndex)
end

local function abrirPorta(celaIndex)
    local porta = getPorta(celaIndex)
    if not porta then return end
    -- CanCollide=false ja no inicio da abertura: a liberacao nunca fica presa atras do tween
    porta.CanCollide = false
    tweenPorta(celaIndex, Vector3.new(0, 5.5, 0))
end

-- Helper: calcula centro geometrico da cela
local function getCelaSpawnCFrame(celaIndex)
    local cela = getCela(celaIndex)
    if not cela then return nil end
    return cela:GetPivot()
end

-- [COORDENACAO] portaconfig gira qualquer Model com uma Part "Porta" ao toque - inclusive as celas.
-- As celas sao controladas por este servidor: desliga o toque nas portas para nao brigar com o controlador.
for i = 1, NUM_CELAS do
    local porta = getPorta(i)
    if porta then
        porta.CanTouch = false
    end
end

-- Helper: escolhe cela para prender
local function escolherCela()
    -- 1) Cela desocupada aleatoria
    local livres = {}
    for i = 1, NUM_CELAS do
        if not celaState[i].ocupado then
            table.insert(livres, i)
        end
    end
    if #livres > 0 then
        return livres[math.random(1, #livres)]
    end
    -- 2) Todas ocupadas: NAO sobrepor presos (corromperia o estado das celas)
    return nil
end

-- Fila de escrita por jogador: serializa SetAsync/RemoveAsync e coalesce saves duplicados.
local writeQueues = {}
local SAVE_RETRIES = 4

local function backoff(attempt)
    return math.min(2 ^ attempt, 8) + math.random()
end

local function processarFila(userId)
    local key = tostring(userId)
    local fila = writeQueues[key]
    if not fila or fila.running then return end
    fila.running = true
    task.spawn(function()
        while #fila.ops > 0 do
            local op = table.remove(fila.ops, 1)
            local ok = false
            for attempt = 1, SAVE_RETRIES do
                if op.kind == "set" then
                    ok = pcall(function()
                        local payload = {tempo = op.value}
                        if op.semPenalidade then payload.semPenalidade = true end
                        PrisaoStore:SetAsync(key, payload)
                    end)
                else
                    ok = pcall(function()
                        PrisaoStore:RemoveAsync(key)
                    end)
                end
                if ok then break end
                task.wait(backoff(attempt))
            end
            if not ok then
                warn("[PrisaoServer] Falha ao persistir pena de", key, op.kind)
            end
        end
        fila.running = false
        if #fila.ops == 0 then writeQueues[key] = nil end
    end)
end

local function enqueueWrite(userId, op)
    local key = tostring(userId)
    local fila = writeQueues[key]
    if not fila then
        fila = { ops = {}, running = false }
        writeQueues[key] = fila
    end
    local last = fila.ops[#fila.ops]
    if op.kind == "set" and last and last.kind == "set" then
        last.value = op.value -- coalesce: o valor mais recente vence
        last.semPenalidade = op.semPenalidade
    else
        table.insert(fila.ops, op)
    end
    processarFila(userId)
end

-- Salva pendência no DataStore (enfileirado, com retry)
-- semPenalidade: no shutdown não se pune quem não fugiu
local function salvarPendencia(userId, tempoRestante, semPenalidade)
    if type(tempoRestante) ~= "number" or tempoRestante <= 0 or tempoRestante ~= tempoRestante then return end
    if fechando then semPenalidade = true end
    enqueueWrite(userId, {kind = "set", value = tempoRestante, semPenalidade = semPenalidade == true})
end

local function limparPendencia(userId)
    enqueueWrite(userId, {kind = "remove"})
end

local function carregarPendencia(userId)
    local success, data = pcall(function()
        return PrisaoStore:GetAsync(tostring(userId))
    end)
    if not success then
        warn("[PrisaoServer] Falha ao ler pena de " .. tostring(userId))
        return nil, false
    end
    if data and type(data.tempo) == "number" and data.tempo > 0 then
        return data.tempo, data.semPenalidade == true
    end
    return nil, false
end

-- [SEGURANCA/RP] Apreensao de Tools do preso: guarda para devolver na soltura.
-- Nao e um "rack" persistente: o stash vive so na sessao deste servidor.
local apreendidos = {} -- [Player] = { {tool=Tool, container="Backpack"|"StarterGear"|"Character"} }

local function registrarApreensao(plr, tool, containerNome)
    local lista = apreendidos[plr]
    if not lista then
        lista = {}
        apreendidos[plr] = lista
    end
    for _, entry in ipairs(lista) do
        if entry.tool == tool then return end
    end
    table.insert(lista, {tool = tool, container = containerNome})
end

local function apreenderDe(plr, container, containerNome)
    if not container then return end
    for _, child in ipairs(container:GetChildren()) do
        if child:IsA("Tool") then
            registrarApreensao(plr, child, containerNome)
            child.Parent = nil
        end
    end
end

local function apreenderTools(plr)
    if not plr.Parent then return end
    apreenderDe(plr, plr:FindFirstChild("Backpack"), "Backpack")
    apreenderDe(plr, plr:FindFirstChild("StarterGear"), "StarterGear")
    apreenderDe(plr, plr.Character, "Character")
end

local function devolverTools(plr)
    local lista = apreendidos[plr]
    apreendidos[plr] = nil
    if not lista then return end
    local bp = plr:FindFirstChild("Backpack")
    local sg = plr:FindFirstChild("StarterGear")
    for _, entry in ipairs(lista) do
        local tool = entry.tool
        -- Tool de prisao so volta para quem continua oficial
        if tool.Name == "Prisão" and not isOficial(plr) then
            tool:Destroy()
        else
            local destino
            if entry.container == "StarterGear" then
                destino = sg or bp
            else
                destino = bp or sg
            end
            if destino and not destino:FindFirstChild(tool.Name) then
                tool.Parent = destino
            else
                tool:Destroy()
            end
        end
    end
end

local function descartarApreensao(plr)
    local lista = apreendidos[plr]
    apreendidos[plr] = nil
    if lista then
        for _, entry in ipairs(lista) do
            entry.tool:Destroy()
        end
    end
end

-- Finaliza a pena de uma cela uma unica vez, mesmo se o countdown falhar.
local function finalizarPena(celaIndex, preso, respawnConn)
    if respawnConn then respawnConn:Disconnect() end
    if celaState[celaIndex].preso ~= preso then return end
    celaState[celaIndex].ocupado = false
    celaState[celaIndex].preso = nil
    celaState[celaIndex].countdown = 0
    if typeof(preso) == "Instance" and preso:IsA("Player") and preso.Parent then
        preso:SetAttribute("Preso", nil)
        limparPendencia(preso.UserId)
        devolverTools(preso)
        pcall(function() LiberarPreso:FireClient(preso) end)
    end
    abrirPorta(celaIndex)
end

-- Inicia o countdown de um preso numa cela (sempre com finalizacao garantida)
local function iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
    celaState[celaIndex].ocupado = true
    celaState[celaIndex].preso = preso
    celaState[celaIndex].countdown = tempoSegundos

    -- [RP] Estado de prisao exposto aos outros sistemas (Viagem Rapida, Segurar, ...)
    preso:SetAttribute("Preso", true)
    -- [SEGURANCA/RP] Preso nao fica armado: Tools vao para o stash da sessao
    apreenderTools(preso)

    -- Mantem o preso na cela mesmo apos morrer/respawnar
    local respawnConn
    respawnConn = preso.CharacterAdded:Connect(function(char)
        if celaState[celaIndex].preso ~= preso then
            if respawnConn then respawnConn:Disconnect() end
            return
        end
        task.spawn(function()
            local hrp
            for _ = 1, 30 do
                if not char.Parent then return end
                hrp = char:FindFirstChild("HumanoidRootPart")
                if hrp then break end
                task.wait(0.5)
            end
            if hrp and celaState[celaIndex].preso == preso then
                local cf = getCelaSpawnCFrame(celaIndex)
                if cf then hrp.CFrame = cf * CFrame.new(0, 3, 0) end
                apreenderTools(preso)
            end
        end)
    end)

    fecharPorta(celaIndex)

    -- Notifica o cliente (pcall: HUD quebrado nao pode matar a pena)
    pcall(function()
        UpdateCountdown:FireClient(preso, tempoSegundos, motivo, nomeOficial, celaIndex)
    end)

    task.spawn(function()
        local ok, err = pcall(function()
            local remaining = tempoSegundos
            local ticks = 0
            while remaining > 0 do
                task.wait(1)
                -- A cela pode ter sido liberada e reutilizada: nao escrever no estado de outro preso
                if celaState[celaIndex].preso ~= preso then return end
                remaining -= 1
                celaState[celaIndex].countdown = remaining
                if preso.Parent then
                    pcall(function()
                        UpdateCountdown:FireClient(preso, remaining, motivo, nomeOficial, celaIndex)
                    end)
                    apreenderTools(preso)
                    ticks += 1
                    -- Contencao: se saiu da cela (Drag, porta, falha de respawn), volta
                    if ticks % 5 == 0 then
                        local cf = getCelaSpawnCFrame(celaIndex)
                        local char = preso.Character
                        local hrp = char and char:FindFirstChild("HumanoidRootPart")
                        if cf and hrp and (hrp.Position - cf.Position).Magnitude > 30 then
                            hrp.CFrame = cf * CFrame.new(0, 3, 0)
                        end
                    end
                    -- Salva a cada 10 segundos
                    if remaining % 10 == 0 then
                        salvarPendencia(preso.UserId, remaining)
                    end
                else
                    -- Preso saiu
                    salvarPendencia(preso.UserId, remaining)
                    return
                end
            end
        end)
        if not ok then
            warn("[PrisaoServer] Countdown falhou: " .. tostring(err))
            local restante = celaState[celaIndex].countdown
            if typeof(preso) == "Instance" and preso:IsA("Player") and restante and restante > 0 then
                salvarPendencia(preso.UserId, restante)
            end
        end
        local okFin, errFin = pcall(finalizarPena, celaIndex, preso, respawnConn)
        if not okFin then
            warn("[PrisaoServer] Falha ao finalizar pena: " .. tostring(errFin))
            -- Liberacao minima mesmo se a notificacao/finalizacao falhar
            if celaState[celaIndex].preso == preso then
                celaState[celaIndex].ocupado = false
                celaState[celaIndex].preso = nil
                celaState[celaIndex].countdown = 0
                if typeof(preso) == "Instance" and preso:IsA("Player") and preso.Parent then
                    preso:SetAttribute("Preso", nil)
                end
                abrirPorta(celaIndex)
            end
        end
    end)
end

-- Teleporta e prende. Retorna true se a pena foi iniciada.
local function prenderJogador(preso, tempoSegundos, motivo, nomeOficial)
    -- Ramo NPC (Model): sem HUD, sem persistencia e sem atributo Preso.
    if typeof(preso) == "Instance" and preso:IsA("Model") then
        local hrp = preso:FindFirstChild("HumanoidRootPart") or preso.PrimaryPart
        if not hrp then return false end
        local celaIndex = escolherCela()
        if not celaIndex then
            warn("[PrisaoServer] Todas as celas ocupadas; NPC nao preso")
            return false
        end
        local cf = getCelaSpawnCFrame(celaIndex)
        if not cf then
            warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!")
            return false
        end
        celaState[celaIndex].ocupado = true
        celaState[celaIndex].preso = preso
        celaState[celaIndex].countdown = tempoSegundos
        hrp.CFrame = cf * CFrame.new(0, 3, 0)
        fecharPorta(celaIndex)
        task.spawn(function()
            local remaining = tempoSegundos
            while remaining > 0 do
                task.wait(1)
                if celaState[celaIndex].preso ~= preso then return end
                remaining -= 1
                celaState[celaIndex].countdown = remaining
                if not preso.Parent then break end
            end
            -- So libera se a cela ainda for deste NPC
            if celaState[celaIndex].preso ~= preso then return end
            celaState[celaIndex].ocupado = false
            celaState[celaIndex].preso = nil
            celaState[celaIndex].countdown = 0
            abrirPorta(celaIndex)
        end)
        return true
    end

    -- Ramo jogador: espera personagem/HRP com timeout antes de reservar a cela.
    local waited = 0
    while not (preso.Character and preso.Character:FindFirstChild("HumanoidRootPart")) and preso.Parent and waited < 15 do
        task.wait(0.5)
        waited += 0.5
    end
    if not preso.Parent then return false end
    if preso:GetAttribute("Preso") then return false end
    local char = preso.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then
        warn("[PrisaoServer] HumanoidRootPart do alvo não encontrado; prisão cancelada")
        return false
    end

    -- A cela so e escolhida depois de qualquer espera: duas prisões nunca pegam a mesma
    local celaIndex = escolherCela()
    if not celaIndex then
        warn("[PrisaoServer] Todas as celas ocupadas; prisao nao aplicada")
        return false
    end
    local cf = getCelaSpawnCFrame(celaIndex)
    if not cf then
        warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!")
        return false
    end

    -- Teletransporta ligeiramente acima do pivot da cela
    hrp.CFrame = cf * CFrame.new(0, 3, 0)

    iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
    return true
end

-- === Conexoes de Remotes ===

-- Oficial clica na tool num alvo
local MAX_PRISON_DISTANCE = 15
local SOLICITAR_COOLDOWN = 1
local ULTIMA_SOLICITACAO = {}

local function hasClearPath(fromPart, toPart)
    if not fromPart or not toPart then return false end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    params.RespectCanCollide = true
    params.FilterDescendantsInstances = {
        fromPart:FindFirstAncestorOfClass("Model"),
        toPart:FindFirstAncestorOfClass("Model"),
    }
    local origin = fromPart.Position
    local dir = toPart.Position - origin
    if dir.Magnitude < 0.1 then return true end
    local result = workspace:Raycast(origin, dir, params)
    if not result then return true end
    local name = result.Instance.Name
    if name == "Glass" or name == "Ignorable" or name == "Ignore" then return true end
    return false
end

SolicitarAlvo.OnServerEvent:Connect(function(oficial, alvo)
    if not isOficial(oficial) then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou usar a tool sem ser oficial")
        return
    end
    -- [SEGURANCA] Preso nao usa a Tool de prisao
    if oficial:GetAttribute("Preso") then return end
    -- Rate limit simples: cada chamada faz raycast
    local agora = os.clock()
    if agora - (ULTIMA_SOLICITACAO[oficial.UserId] or 0) < SOLICITAR_COOLDOWN then return end
    ULTIMA_SOLICITACAO[oficial.UserId] = agora
    if alvo == oficial then return end
    if not alvo or typeof(alvo) ~= "Instance" then return end

    local oficialRoot = oficial.Character and oficial.Character:FindFirstChild("HumanoidRootPart")
    if not oficialRoot then return end

    local alvoNome, alvoUserId, alvoRoot = nil, 0, nil
    if alvo:IsA("Player") then
        if alvo.Parent ~= Players then return end
        local char = alvo.Character
        alvoRoot = char and char:FindFirstChild("HumanoidRootPart")
        alvoNome = alvo.Name
        alvoUserId = alvo.UserId
    elseif alvo:IsA("Model") then
        -- [SEGURANCA] personagem de jogador nunca entra pelo ramo Model
        if Players:GetPlayerFromCharacter(alvo) then return end
        local hum = alvo:FindFirstChildOfClass("Humanoid")
        alvoRoot = alvo:FindFirstChild("HumanoidRootPart") or alvo.PrimaryPart
        if not hum or not alvoRoot then return end
        alvoNome = alvo.Name
    else
        return
    end
    if not alvoRoot then return end

    -- [SEGURANCA] Hierarquia: nao prende patente igual/superior
    if alvo:IsA("Player") and not podePrender(oficial, alvo) then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou prender patente igual/superior: " .. alvo.Name)
        return
    end

    if (oficialRoot.Position - alvoRoot.Position).Magnitude > MAX_PRISON_DISTANCE then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou prender alvo fora do alcance")
        return
    end
    if not hasClearPath(oficialRoot, alvoRoot) then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou prender alvo sem linha de visão")
        return
    end

    -- [SEGURANCA] Ja preso ou reservado por outro oficial?
    local indisponivel, motivoIndisponivel = alvoIndisponivel(oficial, alvo)
    if indisponivel then
        warn("[PrisaoServer] " .. alvo.Name .. " indisponivel: " .. tostring(motivoIndisponivel))
        return
    end

    aguardandoConfirmacao[oficial.UserId] = alvo
    -- Abre a GUI no cliente do oficial
    AbrirGUI:FireClient(oficial, alvoNome, alvoUserId)
end)

-- Oficial confirmou a prisao
ConfirmarPrisao.OnServerEvent:Connect(function(oficial, motivo, tempoMinutos)
    if not isOficial(oficial) then return end
    if oficial:GetAttribute("Preso") then return end

    local alvo = aguardandoConfirmacao[oficial.UserId]
    if not alvo or not alvo.Parent then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Alvo ja saiu do jogo")
        return
    end

    -- [SEGURANCA] revalida na confirmacao: o alvo pode ter morrido ou se afastado desde o clique
    local oficialRoot = oficial.Character and oficial.Character:FindFirstChild("HumanoidRootPart")
    if not oficialRoot then return end
    local alvoRoot, alvoHum
    if alvo:IsA("Player") then
        local char = alvo.Character
        alvoRoot = char and char:FindFirstChild("HumanoidRootPart")
        alvoHum = char and char:FindFirstChildOfClass("Humanoid")
    else
        alvoRoot = alvo:FindFirstChild("HumanoidRootPart") or alvo.PrimaryPart
        alvoHum = alvo:FindFirstChildOfClass("Humanoid")
    end
    if not alvoRoot or not alvoHum or alvoHum.Health <= 0 then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Alvo invalido no momento da confirmacao")
        return
    end
    if (oficialRoot.Position - alvoRoot.Position).Magnitude > MAX_PRISON_DISTANCE then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Alvo fora do alcance na confirmacao")
        return
    end
    if not hasClearPath(oficialRoot, alvoRoot) then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Sem linha de visao na confirmacao")
        return
    end
    -- [SEGURANCA] Revalida hierarquia e disponibilidade (o alvo pode ter mudado)
    if alvo:IsA("Player") and not podePrender(oficial, alvo) then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Hierarquia invalida na confirmacao")
        return
    end
    local indisponivel, motivoIndisponivel = alvoIndisponivel(oficial, alvo)
    if indisponivel then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Alvo indisponivel na confirmacao: " .. tostring(motivoIndisponivel))
        return
    end

    -- Nao consome o cooldown de 30 s do motivo se nao ha cela livre
    local temCelaLivre = false
    for i = 1, NUM_CELAS do
        if not celaState[i].ocupado then
            temCelaLivre = true
            break
        end
    end
    if not temCelaLivre then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Todas as celas ocupadas; prisao nao aplicada")
        return
    end

    local validatedReason, validationError = TextSafety.ValidateFreeText(motivo, PRISON_REASON_MAX_LENGTH)
    if not validatedReason then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn("[PrisaoServer] Motivo rejeitado:", validationError)
        return
    end

    local allowed, remaining = TextSafety.CheckRateLimit(oficial, "PrisonReason", PRISON_TEXT_COOLDOWN)
    if not allowed then
        aguardandoConfirmacao[oficial.UserId] = nil
        warn(("[PrisaoServer] Aguarde %ds antes de enviar outro motivo."):format(remaining))
        return
    end

    local safeReason
    if alvo:IsA("Player") then
        local filterError
        safeReason, filterError = TextSafety.FilterForUser(
            oficial,
            alvo,
            validatedReason,
            PRISON_REASON_MAX_LENGTH
        )
        if not safeReason then
            aguardandoConfirmacao[oficial.UserId] = nil
            warn("[PrisaoServer] Falha ao filtrar motivo; prisao cancelada:", filterError)
            return
        end
    else
        -- NPCs nao recebem a interface de motivo; nunca replique texto livre para eles.
        safeReason = "Detencao"
    end

    local tempoNumero = tonumber(tempoMinutos)
    if not tempoNumero or tempoNumero ~= tempoNumero then
        aguardandoConfirmacao[oficial.UserId] = nil
        return
    end
    local tempo = math.clamp(math.floor(tempoNumero), 1, 60) * 60

    aguardandoConfirmacao[oficial.UserId] = nil
    if not prenderJogador(alvo, tempo, safeReason, oficial.Name) then
        warn("[PrisaoServer] Prisao nao aplicada")
    end
end)

-- Oficial cancelou
CancelarPrisao.OnServerEvent:Connect(function(oficial)
    aguardandoConfirmacao[oficial.UserId] = nil
end)

-- Distribui a tool Prisao apenas para Oficiais
local toolTemplate = ss:WaitForChild("Prisão")

local function darTool(plr)
    -- Aguarda leaderstats e patente carregar
    local ls = plr:WaitForChild("leaderstats", 30)
    if not ls then return end
    local pat = ls:WaitForChild("Patente", 30)
    if not pat then return end

    local function removerTool()
        local containers = {plr:FindFirstChild("Backpack"), plr:FindFirstChild("StarterGear"), plr.Character}
        for _, container in ipairs(containers) do
            if container then
                local t = container:FindFirstChild("Prisão")
                if t then t:Destroy() end
            end
        end
    end

    local function atualizar()
        if isOficial(plr) and not plr:GetAttribute("Preso") then
            local bpNow = plr:FindFirstChild("Backpack") or plr:WaitForChild("Backpack", 10)
            local equipada = plr.Character and plr.Character:FindFirstChild("Prisão")
            if bpNow and not bpNow:FindFirstChild("Prisão") and not equipada then
                toolTemplate:Clone().Parent = bpNow
            end
            local sgNow = plr:FindFirstChild("StarterGear")
            if sgNow and not sgNow:FindFirstChild("Prisão") then
                toolTemplate:Clone().Parent = sgNow
            end
        else
            removerTool()
        end
    end

    -- Conecta antes de esperar: promocao no meio da sessao tambem ganha a Tool
    pat:GetPropertyChangedSignal("Value"):Connect(function()
        task.wait(0.1)
        atualizar()
    end)

    -- Aguarda carregar (pode estar CARREGANDO...)
    local waited = 0
    while pat.Value == "CARREGANDO..." and waited < 15 do
        task.wait(0.5)
        waited += 0.5
    end

    atualizar()
end

-- Verifica pendências ao entrar: pena restante + penalidade (nunca encurta)
local function verificarPendencia(plr)
    local tempoRestante, semPenalidade = carregarPendencia(plr.UserId)
    if not tempoRestante or tempoRestante <= 0 then return end
    local total = semPenalidade and tempoRestante or (tempoRestante + PENALIDADE_FUGA)
    task.wait(2) -- aguarda personagem spawnar
    local tentativas = 0
    -- Se todas as celas estiverem ocupadas, tenta de novo (a pena nao se perde)
    while plr.Parent == Players and tentativas < 60 do
        if plr:GetAttribute("Preso") then return end
        if prenderJogador(plr, total, "Fuga durante cumprir pena", "Sistema") then return end
        tentativas += 1
        task.wait(5)
    end
end

Players.PlayerAdded:Connect(function(plr)
    task.spawn(darTool, plr)
    task.spawn(verificarPendencia, plr)
end)

Players.PlayerRemoving:Connect(function(plr)
    aguardandoConfirmacao[plr.UserId] = nil
    ULTIMA_SOLICITACAO[plr.UserId] = nil
    descartarApreensao(plr)
    plr:SetAttribute("Preso", nil)
    -- Verifica se estava preso
    for i = 1, NUM_CELAS do
        if celaState[i].preso == plr then
            local remaining = celaState[i].countdown
            if remaining and remaining > 0 then
                salvarPendencia(plr.UserId, remaining, not fechando)
            end
            -- Libera a cela ja; o thread do countdown confere o dono antes de limpar
            celaState[i].preso = nil
            celaState[i].ocupado = false
            celaState[i].countdown = 0
            abrirPorta(i)
        end
    end
end)

-- Ao fechar o servidor: salva a pena restante dos presos e espera a fila drenar
game:BindToClose(function()
    fechando = true
    for i = 1, NUM_CELAS do
        local preso = celaState[i].preso
        if typeof(preso) == "Instance" and preso:IsA("Player") and preso.Parent then
            local remaining = celaState[i].countdown
            if remaining and remaining > 0 then
                salvarPendencia(preso.UserId, remaining, true)
            end
        end
    end

    local deadline = os.clock() + 25
    while os.clock() < deadline do
        local busy = false
        for _, fila in pairs(writeQueues) do
            if fila.running or #fila.ops > 0 then
                busy = true
                break
            end
        end
        if not busy then break end
        task.wait(0.2)
    end
end)

print("[PrisaoServer] Sistema de Prisão inicializado!")
