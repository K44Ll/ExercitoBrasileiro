local Players        = game:GetService("Players")
local TweenService   = game:GetService("TweenService")
local rs             = game:GetService("ReplicatedStorage")
local UITheme = require(rs:WaitForChild("UITheme"))
local localPlayer    = Players.LocalPlayer
local playerGui      = localPlayer:WaitForChild("PlayerGui")

local remotes         = rs:WaitForChild("PrisaoRemotes")
local AbrirGUI        = remotes:WaitForChild("AbrirGUI")
local ConfirmarPrisao = remotes:WaitForChild("ConfirmarPrisao")
local CancelarPrisao  = remotes:WaitForChild("CancelarPrisao")
local UpdateCountdown = remotes:WaitForChild("UpdateCountdown")
local LiberarPreso    = remotes:WaitForChild("LiberarPreso")

-- ========================
-- GUI DO OFICIAL (Formulário)
-- ========================

local oficialGui = nil

local function criarGUIOficial(nomeAlvo)
    if oficialGui then oficialGui:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "PrisaoOficialGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 50
    gui.Parent = playerGui

    -- Fundo escurecido
    local overlay = Instance.new("Frame")
    overlay.Size = UDim2.new(1, 0, 1, 0)
    overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
    overlay.BackgroundTransparency = 0.5
    overlay.BorderSizePixel = 0
    overlay.Parent = gui

    -- Painel central (responsivo: encolhe em telas pequenas)
    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Size = UDim2.new(1, -24, 0, 300)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.BackgroundColor3 = UITheme.Colors.Surface
    panel.BorderSizePixel = 0
    panel.Parent = overlay

    local panelSize = Instance.new("UISizeConstraint")
    panelSize.MaxSize = Vector2.new(420, 300)
    panelSize.Parent = panel

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = panel

    -- Barra superior
    local topbar = Instance.new("Frame")
    topbar.Size = UDim2.new(1, 0, 0, 48)
    topbar.BackgroundColor3 = UITheme.Colors.Danger
    topbar.BorderSizePixel = 0
    topbar.Parent = panel

    local topCorner = Instance.new("UICorner")
    topCorner.CornerRadius = UDim.new(0, 10)
    topCorner.Parent = topbar

    local fixCorner = Instance.new("Frame")
    fixCorner.Size = UDim2.new(1, 0, 0.5, 0)
    fixCorner.Position = UDim2.new(0, 0, 0.5, 0)
    fixCorner.BackgroundColor3 = UITheme.Colors.Danger
    fixCorner.BorderSizePixel = 0
    fixCorner.Parent = topbar

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 1, 0)
    title.BackgroundTransparency = 1
    title.Text = "\u{1F512}  Prender: " .. nomeAlvo
    title.TextColor3 = UITheme.Colors.Text
    title.Font = Enum.Font.GothamBold
    title.TextSize = 16
    title.Parent = topbar

    -- Campo Motivo
    local lblMotivo = Instance.new("TextLabel")
    lblMotivo.Size = UDim2.new(1, -40, 0, 20)
    lblMotivo.Position = UDim2.new(0, 20, 0, 58)
    lblMotivo.BackgroundTransparency = 1
    lblMotivo.Text = "Motivo da prisão:"
    lblMotivo.TextColor3 = UITheme.Colors.TextMuted
    lblMotivo.Font = Enum.Font.Gotham
    lblMotivo.TextSize = 14
    lblMotivo.TextXAlignment = Enum.TextXAlignment.Left
    lblMotivo.Parent = panel

    local inputMotivo = Instance.new("TextBox")
    inputMotivo.Size = UDim2.new(1, -40, 0, 50)
    inputMotivo.Position = UDim2.new(0, 20, 0, 80)
    inputMotivo.BackgroundColor3 = UITheme.Colors.SurfaceRaised
    inputMotivo.BorderSizePixel = 0
    inputMotivo.PlaceholderText = "Ex: Desobediência, agressão..."
    inputMotivo.Text = ""
    inputMotivo.TextColor3 = UITheme.Colors.Text
    inputMotivo.PlaceholderColor3 = UITheme.Colors.TextMuted
    inputMotivo.Font = Enum.Font.Gotham
    inputMotivo.TextSize = 14
    inputMotivo.ClearTextOnFocus = false
    inputMotivo.TextWrapped = true
    inputMotivo.MultiLine = true
    inputMotivo.MaxVisibleGraphemes = 100
    inputMotivo.Parent = panel

    local imCorner = Instance.new("UICorner")
    imCorner.CornerRadius = UDim.new(0, 6)
    imCorner.Parent = inputMotivo

    -- Campo Tempo
    local lblTempo = Instance.new("TextLabel")
    lblTempo.Size = UDim2.new(1, -40, 0, 20)
    lblTempo.Position = UDim2.new(0, 20, 0, 140)
    lblTempo.BackgroundTransparency = 1
    lblTempo.Text = "Tempo de prisão (minutos):"
    lblTempo.TextColor3 = UITheme.Colors.TextMuted
    lblTempo.Font = Enum.Font.Gotham
    lblTempo.TextSize = 14
    lblTempo.TextXAlignment = Enum.TextXAlignment.Left
    lblTempo.Parent = panel

    local inputTempo = Instance.new("TextBox")
    inputTempo.Size = UDim2.new(0, 100, 0, 36)
    inputTempo.Position = UDim2.new(0, 20, 0, 163)
    inputTempo.BackgroundColor3 = UITheme.Colors.SurfaceRaised
    inputTempo.BorderSizePixel = 0
    inputTempo.PlaceholderText = "1 - 60"
    inputTempo.Text = ""
    inputTempo.TextColor3 = UITheme.Colors.Text
    inputTempo.PlaceholderColor3 = UITheme.Colors.TextMuted
    inputTempo.Font = Enum.Font.GothamBold
    inputTempo.TextSize = 14
    inputTempo.ClearTextOnFocus = false
    inputTempo.Parent = panel

    local itCorner = Instance.new("UICorner")
    itCorner.CornerRadius = UDim.new(0, 6)
    itCorner.Parent = inputTempo

    -- Botão Confirmar
    local btnConfirmar = Instance.new("TextButton")
    btnConfirmar.Size = UDim2.new(0.5, -30, 0, 40)
    btnConfirmar.Position = UDim2.new(0, 20, 0, 240)
    btnConfirmar.BackgroundColor3 = UITheme.Colors.Danger
    btnConfirmar.BorderSizePixel = 0
    btnConfirmar.Text = "\u{2714}  PRENDER"
    btnConfirmar.TextColor3 = UITheme.Colors.Text
    btnConfirmar.Font = Enum.Font.GothamBold
    btnConfirmar.TextSize = 14
    btnConfirmar.Parent = panel

    local bcCorner = Instance.new("UICorner")
    bcCorner.CornerRadius = UDim.new(0, 6)
    bcCorner.Parent = btnConfirmar

    -- Botão Cancelar
    local btnCancelar = Instance.new("TextButton")
    btnCancelar.Size = UDim2.new(0.5, -30, 0, 40)
    btnCancelar.Position = UDim2.new(0.5, 10, 0, 240)
    btnCancelar.BackgroundColor3 = UITheme.Colors.Border
    btnCancelar.BorderSizePixel = 0
    btnCancelar.Text = "\u{2716}  CANCELAR"
    btnCancelar.TextColor3 = UITheme.Colors.TextMuted
    btnCancelar.Font = Enum.Font.GothamBold
    btnCancelar.TextSize = 14
    btnCancelar.Parent = panel

    local bccCorner = Instance.new("UICorner")
    bccCorner.CornerRadius = UDim.new(0, 6)
    bccCorner.Parent = btnCancelar

    -- Hover effects (cor visivelmente mais clara)
    local dangerHover = UITheme.Colors.Danger:Lerp(Color3.new(1, 1, 1), 0.18)
    local borderHover = UITheme.Colors.Border:Lerp(Color3.new(1, 1, 1), 0.25)
    btnConfirmar.MouseEnter:Connect(function()
        TweenService:Create(btnConfirmar, TweenInfo.new(0.15), {BackgroundColor3 = dangerHover}):Play()
    end)
    btnConfirmar.MouseLeave:Connect(function()
        TweenService:Create(btnConfirmar, TweenInfo.new(0.15), {BackgroundColor3 = UITheme.Colors.Danger}):Play()
    end)
    btnCancelar.MouseEnter:Connect(function()
        TweenService:Create(btnCancelar, TweenInfo.new(0.15), {BackgroundColor3 = borderHover}):Play()
    end)
    btnCancelar.MouseLeave:Connect(function()
        TweenService:Create(btnCancelar, TweenInfo.new(0.15), {BackgroundColor3 = UITheme.Colors.Border}):Play()
    end)

    btnConfirmar.Activated:Connect(function()
        local motivo = inputMotivo.Text
        local tempo  = tonumber(inputTempo.Text)
        if not motivo or motivo:gsub("%s", "") == "" then
            inputMotivo.PlaceholderText = "[!] Informe o motivo!"
            return
        end
        if not tempo or tempo < 1 or tempo > 60 then
            inputTempo.PlaceholderText = "[!] 1-60"
            return
        end
        ConfirmarPrisao:FireServer(motivo, tempo)
        gui:Destroy()
        oficialGui = nil
    end)

    btnCancelar.Activated:Connect(function()
        CancelarPrisao:FireServer()
        gui:Destroy()
        oficialGui = nil
    end)

    -- Animação de entrada
    panel.Position = UDim2.fromScale(0.5, 1.2)
    TweenService:Create(panel, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.fromScale(0.5, 0.5)
    }):Play()

    oficialGui = gui
end

-- ========================
-- GUI DO PRESO (Countdown)
-- ========================

local presoGui = nil
local countdownLabel = nil
local motivoLabel = nil
local countdownFrame = nil
local celaAtual = nil

local function formatarTempo(seg)
    local m = math.floor(seg / 60)
    local s = seg % 60
    return string.format("%02d:%02d", m, s)
end

local function criarGUIPreso(tempoInicial, motivo, nomeOficial)
    if presoGui then presoGui:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "PrisaoPresoGui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 100
    gui.Parent = playerGui

    -- Barra no topo
    local topBar = Instance.new("Frame")
    topBar.Size = UDim2.new(1, 0, 0, 80)
    topBar.Position = UDim2.new(0, 0, 0, 0)
    topBar.BackgroundColor3 = UITheme.Colors.Background
    topBar.BackgroundTransparency = 0.15
    topBar.BorderSizePixel = 0
    topBar.Parent = gui

    -- Título
    local titulo = Instance.new("TextLabel")
    titulo.Size = UDim2.new(1, 0, 0, 30)
    titulo.Position = UDim2.new(0, 0, 0, 8)
    titulo.BackgroundTransparency = 1
    titulo.Text = "\u{1F512}  VOCÊ ESTÁ PRESO"
    titulo.TextColor3 = UITheme.Colors.Danger
    titulo.Font = Enum.Font.GothamBold
    titulo.TextSize = 20
    titulo.Parent = topBar

    -- Motivo
    local lblMotivo = Instance.new("TextLabel")
    lblMotivo.Size = UDim2.new(0.8, 0, 0, 22)
    lblMotivo.Position = UDim2.new(0.1, 0, 0, 38)
    lblMotivo.BackgroundTransparency = 1
    lblMotivo.Text = "Motivo: " .. motivo .. "  |  Preso por: " .. nomeOficial
    lblMotivo.TextColor3 = UITheme.Colors.TextMuted
    lblMotivo.Font = Enum.Font.Gotham
    lblMotivo.TextSize = 14
    lblMotivo.TextWrapped = true
    lblMotivo.Parent = topBar
    motivoLabel = lblMotivo

    -- Countdown central
    local cdFrame = Instance.new("Frame")
    cdFrame.Size = UDim2.new(0, 200, 0, 70)
    cdFrame.Position = UDim2.new(0.5, -100, 0, 90)
    cdFrame.BackgroundColor3 = UITheme.Colors.Danger
    cdFrame.BorderSizePixel = 0
    cdFrame.Parent = gui
    countdownFrame = cdFrame

    local cdCorner = Instance.new("UICorner")
    cdCorner.CornerRadius = UDim.new(0, 10)
    cdCorner.Parent = cdFrame

    countdownLabel = Instance.new("TextLabel")
    countdownLabel.Size = UDim2.new(1, 0, 1, 0)
    countdownLabel.BackgroundTransparency = 1
    countdownLabel.Text = formatarTempo(tempoInicial)
    countdownLabel.TextColor3 = UITheme.Colors.Text
    countdownLabel.Font = Enum.Font.GothamBold
    countdownLabel.TextSize = 36
    countdownLabel.Parent = cdFrame

    presoGui = gui
end

-- Recebe atualizacao do servidor
UpdateCountdown.OnClientEvent:Connect(function(tempoRestante, motivo, nomeOficial, celaIndex)
    -- Nova pena (outra cela): recria a GUI em vez de misturar com a anterior
    if presoGui and celaIndex ~= nil and celaAtual ~= nil and celaIndex ~= celaAtual then
        presoGui:Destroy()
        presoGui = nil
        countdownLabel = nil
        motivoLabel = nil
        countdownFrame = nil
    end
    celaAtual = celaIndex
    if not presoGui then
        criarGUIPreso(tempoRestante, motivo, nomeOficial)
    elseif motivoLabel then
        motivoLabel.Text = "Motivo: " .. motivo .. "  |  Preso por: " .. nomeOficial
    end
    if countdownLabel then
        countdownLabel.Text = formatarTempo(tempoRestante)
        -- Pisca vermelho quando falta menos de 30s
        if tempoRestante <= 30 then
            TweenService:Create(countdownLabel, TweenInfo.new(0.3), {TextColor3 = UITheme.Colors.Danger}):Play()
        end
    end
end)

-- Preso liberado
LiberarPreso.OnClientEvent:Connect(function()
    if presoGui then
        -- Animação de saída no quadro do countdown (referencia guardada)
        if countdownFrame then
            TweenService:Create(countdownFrame, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
        end
        task.wait(0.5)
        presoGui:Destroy()
        presoGui = nil
        countdownLabel = nil
        motivoLabel = nil
        countdownFrame = nil
        celaAtual = nil
    end
end)

-- Morte/respawn: a pena continua no servidor, mas a UI antiga nao deve sobreviver ao personagem
localPlayer.CharacterAdded:Connect(function()
    if presoGui then
        presoGui:Destroy()
        presoGui = nil
        countdownLabel = nil
        motivoLabel = nil
        countdownFrame = nil
        celaAtual = nil
    end
end)

-- Abre GUI do oficial
AbrirGUI.OnClientEvent:Connect(function(nomeAlvo)
    criarGUIOficial(nomeAlvo)
end)
