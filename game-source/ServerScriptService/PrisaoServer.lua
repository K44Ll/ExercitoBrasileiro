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

-- Patentes que NAO podem prender
local NAO_OFICIAIS = {
    ["[C]"]     = true,
    ["[Rcr]"]   = true,
    ["[Sd]"]    = true,
    ["[Cb]"]    = true,
    ["[3\xc2\xb0 Sgt]"] = true,
    ["[2\xc2\xb0 Sgt]"] = true,
    ["[1\xc2\xb0 Sgt]"] = true,
    ["[ST]"]    = true,
    ["CARREGANDO..."] = true,
}

-- Estado das celas: celaState[i] = {ocupado=bool, preso=Player, countdown=int, thread=coroutine}
local NUM_CELAS = 8
local celaState = {}
for i = 1, NUM_CELAS do
    celaState[i] = {ocupado = false, preso = nil, countdown = 0}
end

-- Pendencias de prisao: userId -> {tempo=int (segundos)}
local pendencias = {}

-- Espera o alvo da GUI do oficial: oficialId -> alvoPlayer
local aguardandoConfirmacao = {}

-- Helper: verifica se patente é de oficial
local function isOficial(plr)
    local ls = plr:FindFirstChild("leaderstats")
    if not ls then return false end
    local pat = ls:FindFirstChild("Patente")
    if not pat then return false end
    return not NAO_OFICIAIS[pat.Value]
end

-- Helper: abre/fecha porta via Tween (desliza para cima para abrir)
local portaOrigins = {}

local function getPorta(celaIndex)
    local cela = workspace:FindFirstChild("Cela" .. celaIndex)
    if not cela then return nil end
    return cela:FindFirstChild("Porta")
end

local function fecharPorta(celaIndex)
    local porta = getPorta(celaIndex)
    if not porta then return end
    -- Garante que a posição original está salva
    if not portaOrigins[celaIndex] then
        portaOrigins[celaIndex] = porta.CFrame
    end
    local targetCF = portaOrigins[celaIndex]
    porta.Anchored = true
    porta.CanCollide = true
    local tween = TweenService:Create(porta, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {CFrame = targetCF})
    tween:Play()
end

local function abrirPorta(celaIndex)
    local porta = getPorta(celaIndex)
    if not porta then return end
    if not portaOrigins[celaIndex] then
        portaOrigins[celaIndex] = porta.CFrame
    end
    local origem = portaOrigins[celaIndex]
    local targetCF = origem + Vector3.new(0, 5.5, 0)
    porta.Anchored = true
    local tween = TweenService:Create(porta, TweenInfo.new(0.8, Enum.EasingStyle.Quad), {CFrame = targetCF})
    tween:Play()
    tween.Completed:Wait()
    porta.CanCollide = false
end

-- Helper: calcula centro geometrico da cela
local function getCelaSpawnCFrame(celaIndex)
    local cela = workspace:FindFirstChild("Cela" .. celaIndex)
    if not cela then return nil end
    return cela:GetPivot()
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
    -- 2) Menor numero de presos (todas ocupadas = 1 por cela, pega qualquer)
    -- Conta ocupantes
    local counts = {}
    for i = 1, NUM_CELAS do
        counts[i] = celaState[i].ocupado and 1 or 0
    end
    local menorCount = math.huge
    local candidatos = {}
    for i = 1, NUM_CELAS do
        if counts[i] < menorCount then
            menorCount = counts[i]
            candidatos = {i}
        elseif counts[i] == menorCount then
            table.insert(candidatos, i)
        end
    end
    return candidatos[math.random(1, #candidatos)]
end

-- Salva pendência no DataStore
local function salvarPendencia(userId, tempoRestante)
    task.spawn(function()
        pcall(function()
            PrisaoStore:SetAsync(tostring(userId), {tempo = tempoRestante})
        end)
    end)
end

local function limparPendencia(userId)
    task.spawn(function()
        pcall(function()
            PrisaoStore:RemoveAsync(tostring(userId))
        end)
    end)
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

    fecharPorta(celaIndex)

    -- Notifica o cliente
    UpdateCountdown:FireClient(preso, tempoSegundos, motivo, nomeOficial, celaIndex)

    local thread = task.spawn(function()
        local remaining = tempoSegundos
        while remaining > 0 do
            task.wait(1)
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

        -- Tempo acabou: libera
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
    if hrp then
        -- Teletransporta ligeiramente acima do pivot da cela
        hrp.CFrame = cf * CFrame.new(0, 3, 0)
    end

    iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
end

-- === Conexoes de Remotes ===

-- Oficial clica na tool num alvo
SolicitarAlvo.OnServerEvent:Connect(function(oficial, alvo)
    if not isOficial(oficial) then
        warn("[PrisaoServer] " .. oficial.Name .. " tentou usar a tool sem ser oficial")
        return
    end
    if not alvo then return end
    if typeof(alvo) == "Instance" and alvo:IsA("Model") and not alvo:IsA("Player") then aguardandoConfirmacao[oficial.UserId] = alvo; AbrirGUI:FireClient(oficial, alvo.Name, 0); return end; if alvo == oficial then return end

    -- Verifica se o alvo já está preso
    for i = 1, NUM_CELAS do
        if celaState[i].preso == alvo then
            warn("[PrisaoServer] " .. alvo.Name .. " já está preso")
            return
        end
    end

    aguardandoConfirmacao[oficial.UserId] = alvo
    -- Abre a GUI no cliente do oficial
    AbrirGUI:FireClient(oficial, alvo.Name, alvo.UserId)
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
        else
            -- Remove a tool se não é mais oficial
            local bpNow = plr:FindFirstChild("Backpack")
            if bpNow then
                local t = bpNow:FindFirstChild("Prisão")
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
        prenderJogador(plr, celaIndex, penalidade, "Fuga durante cumprir pena", "Sistema")
    end
end

Players.PlayerAdded:Connect(function(plr)
    task.spawn(darTool, plr)
    task.spawn(verificarPendencia, plr)
end)

Players.PlayerRemoving:Connect(function(plr)
    aguardandoConfirmacao[plr.UserId] = nil
    -- Verifica se estava preso
    for i = 1, NUM_CELAS do
        if celaState[i].preso == plr then
            local remaining = celaState[i].countdown
            if remaining and remaining > 0 then
                salvarPendencia(plr.UserId, remaining)
            end
            celaState[i].preso = nil
            -- Cela permanece "ocupada" pelo contador, mas sem preso ativo
            -- O thread do countdown cuida de liberar
        end
    end
end)

print("[PrisaoServer] Sistema de Prisão inicializado!")
