local Players       = game:GetService("Players")
local TweenService  = game:GetService("TweenService")
local DataStoreService = game:GetService("DataStoreService")
local RunService    = game:GetService("RunService")
local rs            = game:GetService("ReplicatedStorage")
local ss            = game:GetService("ServerStorage")
local TextSafety    = require(game:GetService("ServerScriptService"):WaitForChild("TextSafety"))

local PRISON_TEXT_COOLDOWN = 30
local PRISON_REASON_MAX_LENGTH = 100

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
                        PrisaoStore:SetAsync(key, {tempo = op.value})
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
    else
        table.insert(fila.ops, op)
    end
    processarFila(userId)
end

-- Salva pendência no DataStore (enfileirado, com retry)
local function salvarPendencia(userId, tempoRestante)
    if type(tempoRestante) ~= "number" or tempoRestante <= 0 then return end
    enqueueWrite(userId, {kind = "set", value = tempoRestante})
end

local function limparPendencia(userId)
    enqueueWrite(userId, {kind = "remove"})
end

local function carregarPendencia(userId)
    local success, data = pcall(function()
        return PrisaoStore:GetAsync(tostring(userId))
    end)
    if success and data and data.tempo and data.tempo > 0 then
        return data.tempo
    end
    return nil
end

-- Inicia o countdown de um preso numa cela
local function iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
    celaState[celaIndex].ocupado = true
    celaState[celaIndex].preso = preso
    celaState[celaIndex].countdown = tempoSegundos

    -- [RP] Estado de prisao exposto aos outros sistemas (Viagem Rapida, Segurar, ...)
    preso:SetAttribute("Preso", true)

    -- Mantem o preso na cela mesmo apos morrer/respawnar
    local respawnConn
    respawnConn = preso.CharacterAdded:Connect(function(char)
        if celaState[celaIndex].preso ~= preso then
            if respawnConn then respawnConn:Disconnect() end
            return
        end
        local hrp = char:WaitForChild("HumanoidRootPart", 5)
        local cf = getCelaSpawnCFrame(celaIndex)
        if hrp and cf then
            hrp.CFrame = cf * CFrame.new(0, 3, 0)
        end
    end)

    fecharPorta(celaIndex)

    -- Notifica o cliente
    UpdateCountdown:FireClient(preso, tempoSegundos, motivo, nomeOficial, celaIndex)

    local thread = task.spawn(function()
        local remaining = tempoSegundos
        while remaining > 0 do
            task.wait(1)
            -- A cela pode ter sido liberada e reutilizada: nao escrever no estado de outro preso
            if celaState[celaIndex].preso ~= preso then return end
            remaining -= 1
            celaState[celaIndex].countdown = remaining
            -- Atualiza a cada segundo (ou a cada 5 para economizar)
            if preso and preso.Parent then
                UpdateCountdown:FireClient(preso, remaining, motivo, nomeOficial, celaIndex)
                -- Salva a cada 10 segundos
                if remaining % 10 == 0 then
                    salvarPendencia(preso.UserId, remaining)
                end
            else
                -- Preso saiu
                salvarPendencia(preso.UserId, remaining)
                break
            end
        end

        -- Tempo acabou: libera somente se a cela ainda pertence a este preso
        if celaState[celaIndex].preso ~= preso then return end
        if respawnConn then respawnConn:Disconnect() end
        preso:SetAttribute("Preso", nil)
        if preso and preso.Parent then
            limparPendencia(preso.UserId)
            celaState[celaIndex].ocupado = false
            celaState[celaIndex].preso = nil
            abrirPorta(celaIndex)
            LiberarPreso:FireClient(preso)
        else
            -- Preso já saiu, cela fica livre
            celaState[celaIndex].ocupado = false
            celaState[celaIndex].preso = nil
            abrirPorta(celaIndex)
        end
    end)
end

-- Teleporta e prende
local function prenderJogador(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
    local cf = getCelaSpawnCFrame(celaIndex)
    if not cf then
        warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!")
        return
    end

    -- Aguarda personagem
    if typeof(preso) == "Instance" and preso:IsA("Model") then local hrp = preso:FindFirstChild("HumanoidRootPart") or preso.PrimaryPart; if hrp then hrp.CFrame = cf * CFrame.new(0,3,0) end; celaState[celaIndex].ocupado = true; celaState[celaIndex].preso = preso; celaState[celaIndex].countdown = tempoSegundos; fecharPorta(celaIndex); task.spawn(function() local r = tempoSegundos; while r > 0 do task.wait(1); r -= 1; celaState[celaIndex].countdown = r; if not preso or not preso.Parent then break end end; celaState[celaIndex].ocupado = false; celaState[celaIndex].preso = nil; abrirPorta(celaIndex) end); return end; local char = preso.Character
    if not char then
        char = preso.CharacterAdded:Wait()
    end
    local hrp = char:WaitForChild("HumanoidRootPart", 5)
    if not hrp then
        warn("[PrisaoServer] HumanoidRootPart do alvo não encontrado; prisão cancelada")
        return
    end
    -- Teletransporta ligeiramente acima do pivot da cela
    hrp.CFrame = cf * CFrame.new(0, 3, 0)

    iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
end

-- === Conexoes de Remotes ===

-- Oficial clica na tool num alvo
local MAX_PRISON_DISTANCE = 15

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

    if (oficialRoot.Position - alvoRoot.Position).Magnitude > MAX_PRISON_DISTANCE then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou prender alvo fora do alcance")
        return
    end
    if not hasClearPath(oficialRoot, alvoRoot) then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou prender alvo sem linha de visão")
        return
    end

    -- Verifica se o alvo já está preso (normaliza Player x personagem)
    local alvoChar = alvo:IsA("Player") and alvo.Character or alvo
    for i = 1, NUM_CELAS do
        local ocupante = celaState[i].preso
        if ocupante == alvo or (alvoChar and ocupante == alvoChar) then
            warn("[PrisaoServer] " .. alvo.Name .. " já está preso")
            return
        end
    end

    aguardandoConfirmacao[oficial.UserId] = alvo
    -- Abre a GUI no cliente do oficial
    AbrirGUI:FireClient(oficial, alvoNome, alvoUserId)
end)

-- Oficial confirmou a prisao
ConfirmarPrisao.OnServerEvent:Connect(function(oficial, motivo, tempoMinutos)
    if not isOficial(oficial) then return end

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

    -- Nao consome o cooldown de 30 s do motivo se nao ha cela livre
    local temCelaLivre = false
    for i = 1, NUM_CELAS do
        if not celaState[i].ocupado then
            temCelaLivre = true
            break
        end
    end
    if not temCelaLivre then
        warn("[PrisaoServer] Todas as celas ocupadas; prisao nao aplicada")
        return
    end

    local validatedReason, validationError = TextSafety.ValidateFreeText(motivo, PRISON_REASON_MAX_LENGTH)
    if not validatedReason then
        warn("[PrisaoServer] Motivo rejeitado:", validationError)
        return
    end

    local allowed, remaining = TextSafety.CheckRateLimit(oficial, "PrisonReason", PRISON_TEXT_COOLDOWN)
    if not allowed then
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
            warn("[PrisaoServer] Falha ao filtrar motivo; prisao cancelada:", filterError)
            return
        end
    else
        -- NPCs nao recebem a interface de motivo; nunca replique texto livre para eles.
        safeReason = "Detencao"
    end

    local tempoNumero = tonumber(tempoMinutos)
    if not tempoNumero then return end
    local tempo = math.clamp(math.floor(tempoNumero), 1, 60) * 60

    aguardandoConfirmacao[oficial.UserId] = nil
    local celaIndex = escolherCela()
    if not celaIndex then
        warn("[PrisaoServer] Todas as celas ocupadas; prisao nao aplicada")
        return
    end
    prenderJogador(alvo, celaIndex, tempo, safeReason, oficial.Name)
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

    -- Aguarda carregar (pode estar CARREGANDO...)
    local waited = 0
    while pat.Value == "CARREGANDO..." and waited < 15 do
        task.wait(0.5)
        waited += 0.5
    end

    if not isOficial(plr) then return end

    local bp = plr:WaitForChild("Backpack", 10)
    if not bp then return end

    -- Evita duplicata
    if not bp:FindFirstChild("Prisão") then
        toolTemplate:Clone().Parent = bp
    end

    -- Tambem coloca no StarterGear para persistir apos morte
    local sg = plr:FindFirstChild("StarterGear")
    if sg and not sg:FindFirstChild("Prisão") then
        toolTemplate:Clone().Parent = sg
    end

    -- Reage a mudanca de patente
    pat:GetPropertyChangedSignal("Value"):Connect(function()
        task.wait(0.1)
        if isOficial(plr) then
            local bpNow = plr:FindFirstChild("Backpack")
            if bpNow and not bpNow:FindFirstChild("Prisão") then
                toolTemplate:Clone().Parent = bpNow
            end
            local sgNow = plr:FindFirstChild("StarterGear")
            if sgNow and not sgNow:FindFirstChild("Prisão") then
                toolTemplate:Clone().Parent = sgNow
            end
        else
            -- Remove a tool se não é mais oficial (Backpack E StarterGear)
            local bpNow = plr:FindFirstChild("Backpack")
            if bpNow then
                local t = bpNow:FindFirstChild("Prisão")
                if t then t:Destroy() end
            end
            local sgNow = plr:FindFirstChild("StarterGear")
            if sgNow then
                local t = sgNow:FindFirstChild("Prisão")
                if t then t:Destroy() end
            end
        end
    end)
end

-- Verifica pendências ao entrar
local function verificarPendencia(plr)
    local tempoRestante = carregarPendencia(plr.UserId)
    if tempoRestante and tempoRestante > 0 then
        -- Aplica punição: 5 minutos (não mais o tempo original - por ter fugido)
        local penalidade = 5 * 60
        task.wait(2) -- aguarda personagem spawnar
        local celaIndex = escolherCela()
        if not celaIndex then return end
        prenderJogador(plr, celaIndex, penalidade, "Fuga durante cumprir pena", "Sistema")
    end
end

Players.PlayerAdded:Connect(function(plr)
    task.spawn(darTool, plr)
    task.spawn(verificarPendencia, plr)
end)

Players.PlayerRemoving:Connect(function(plr)
    aguardandoConfirmacao[plr.UserId] = nil
    plr:SetAttribute("Preso", nil)
    -- Verifica se estava preso
    for i = 1, NUM_CELAS do
        if celaState[i].preso == plr then
            local remaining = celaState[i].countdown
            if remaining and remaining > 0 then
                salvarPendencia(plr.UserId, remaining)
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
    for i = 1, NUM_CELAS do
        local preso = celaState[i].preso
        if typeof(preso) == "Instance" and preso:IsA("Player") and preso.Parent then
            local remaining = celaState[i].countdown
            if remaining and remaining > 0 then
                salvarPendencia(preso.UserId, remaining)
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
