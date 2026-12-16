-- ======================================================
-- MobileOptimizer LocalScript
-- Ajusta TODAS as GUIs para serem convenientes no mobile
-- Criado automaticamente pelo Antigravity
-- ======================================================

local UIS = game:GetService("UserInputService")
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Detecta se eh mobile
local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled

if not isMobile then return end

print("[MobileOptimizer] Dispositivo mobile detectado! Otimizando GUIs...")

-- Utilitario: espera a gui aparecer e retorna
local function waitGui(name, timeout)
    return playerGui:WaitForChild(name, timeout or 10)
end

local function shouldSkipGlobal(instance)
    return instance:FindFirstAncestor("HDAdminInterface")
        or instance:FindFirstAncestor("TopbarStandard")
        or instance:FindFirstAncestor("Chat")
end

task.defer(function()
    task.wait(1)

    -- 1. DESABILITAR CUSTOM CURSOR (desnecessario no mobile)
    local customCursor = waitGui("CustomCursorGUI", 5)
    if customCursor then
        customCursor.Enabled = false
        print("[MobileOptimizer] CustomCursorGUI desabilitado no mobile")
    end

    -- 2. RADIO GUI - Aumentar botao e ajustar painel
    local radioGUI = waitGui("RadioGUI", 5)
    if radioGUI then
        local btnRadio = radioGUI:FindFirstChild("BTN_RADIO")
        if btnRadio then
            btnRadio.Size = UDim2.new(0, 65, 0, 65)
            btnRadio.Position = UDim2.new(0.02, 0, 0.22, 0)
        end

        local guiRadio = radioGUI:FindFirstChild("GUI_RADIO")
        if guiRadio then
            guiRadio.Size = UDim2.new(0.92, 0, 0.8, 0)
            guiRadio.Position = UDim2.new(0.5, 0, 0.5, 0)
            guiRadio.AnchorPoint = Vector2.new(0.5, 0.5)
            local aspect = guiRadio:FindFirstChildOfClass("UIAspectRatioConstraint")
            if aspect then aspect:Destroy() end
        end
        print("[MobileOptimizer] RadioGUI otimizado")
    end

    -- 3. LOJA - Aumentar botao e ajustar painel
    local lojaGUI = waitGui("Loja", 5)
    if lojaGUI then
        local btnLoja = lojaGUI:FindFirstChild("BTN_OPENLOJA")
        if btnLoja then
            btnLoja.Size = UDim2.new(0, 65, 0, 65)
            btnLoja.Position = UDim2.new(0.02, 0, 0.35, 0)
        end

        local frame = lojaGUI:FindFirstChild("Frame")
        if frame then
            frame.Size = UDim2.new(0.94, 0, 0.88, 0)
            frame.Position = UDim2.new(0.5, 0, 0.5, 0)
            frame.AnchorPoint = Vector2.new(0.5, 0.5)
            local aspect = frame:FindFirstChildOfClass("UIAspectRatioConstraint")
            if aspect then aspect:Destroy() end
        end
        print("[MobileOptimizer] Loja otimizada")
    end

    -- 4. ARMARIO - Ajustar painel para tela cheia no mobile
    local armarioGUI = waitGui("Armario-Armario", 5)
    if armarioGUI then
        local bg = armarioGUI:FindFirstChild("bg")
        if bg then
            bg.Size = UDim2.new(0.96, 0, 0.9, 0)
            bg.Position = UDim2.new(0.5, 0, 0.5, 0)
            bg.AnchorPoint = Vector2.new(0.5, 0.5)
            local aspect = bg:FindFirstChildOfClass("UIAspectRatioConstraint")
            if aspect then aspect:Destroy() end
        end
        print("[MobileOptimizer] Armario otimizado")
    end

    -- 5. KILLFEED - Reposicionar e redimensionar
    local killFeed = waitGui("KillFeedGUI", 5)
    if killFeed then
        local listFrame = killFeed:FindFirstChild("ListFrame")
        if listFrame then
            listFrame.Size = UDim2.new(0.45, 0, 0.25, 0)
            listFrame.Position = UDim2.new(0.98, 0, 0.02, 0)
            listFrame.AnchorPoint = Vector2.new(1, 0)
        end
        print("[MobileOptimizer] KillFeedGUI otimizado")
    end

    -- 6. TORRE UI - Ajustar painel
    local torreUI = waitGui("TorreUI", 5)
    if torreUI then
        local frame = torreUI:FindFirstChild("Frame")
        if frame then
            frame.Size = UDim2.new(0.85, 0, 0.7, 0)
            frame.Position = UDim2.new(0.5, 0, 0.5, 0)
            frame.AnchorPoint = Vector2.new(0.5, 0.5)

            for _, child in ipairs(frame:GetChildren()) do
                if child:IsA("TextButton") then
                    local sizeY = child.Size.Y
                    if sizeY.Offset > 0 and sizeY.Offset < 50 then
                        child.Size = UDim2.new(child.Size.X.Scale, child.Size.X.Offset, 0, 50)
                    end
                end
            end
        end
        print("[MobileOptimizer] TorreUI otimizado")
    end

    -- 7. CONFIGURACOES UI - Botao maior e painel responsivo
    local configUI = waitGui("ConfiguracoesUI", 5)
    if configUI then
        local openBtn = configUI:FindFirstChild("OpenConfigBtn")
        if openBtn then
            openBtn.Size = UDim2.new(0, 65, 0, 65)
            openBtn.Position = UDim2.new(0.02, 0, 0.48, 0)
        end

        local mainPanel = configUI:FindFirstChild("MainPanel")
        if mainPanel then
            mainPanel.Size = UDim2.new(0.94, 0, 0.88, 0)
            mainPanel.Position = UDim2.new(0.5, 0, 0.5, 0)
            mainPanel.AnchorPoint = Vector2.new(0.5, 0.5)
            local aspect = mainPanel:FindFirstChildOfClass("UIAspectRatioConstraint")
            if aspect then aspect:Destroy() end
        end
        print("[MobileOptimizer] ConfiguracoesUI otimizado")
    end

    -- 8. VIAGEM RAPIDA - Painel responsivo
    local viagemGUI = waitGui("ViagemRapidaGUI", 5)
    if viagemGUI then
        local mainFrame = viagemGUI:FindFirstChild("MainFrame")
        if mainFrame then
            mainFrame.Size = UDim2.new(0.94, 0, 0.88, 0)
            mainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
            mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
            local aspect = mainFrame:FindFirstChildOfClass("UIAspectRatioConstraint")
            if aspect then aspect:Destroy() end
        end
        print("[MobileOptimizer] ViagemRapidaGUI otimizado")
    end

    -- 9. PRANCHETA - Ajustar layout para mobile
    local prancheta = waitGui("Prancheta", 5)
    if prancheta then
        local fundo = prancheta:FindFirstChild("Fundo")
        if fundo then
            fundo.Size = UDim2.new(0.55, 0, 0.7, 0)
            fundo.Position = UDim2.new(0.02, 0, 0.5, 0)
        end

        for _, btnName in ipairs({"BTN_Lista", "Limpa", "Click"}) do
            local btn = prancheta:FindFirstChild(btnName)
            if btn then
                btn.Size = UDim2.new(0, 55, 0, 55)
            end
        end

        for _, panelName in ipairs({"ListaPainel", "POPUP_LISTA"}) do
            local panel = prancheta:FindFirstChild(panelName)
            if panel then
                panel.Size = UDim2.new(0.9, 0, 0.7, 0)
                panel.Position = UDim2.new(0.5, 0, 0.5, 0)
                panel.AnchorPoint = Vector2.new(0.5, 0.5)
            end
        end

        local exportFrame = prancheta:FindFirstChild("ExportFrame")
        if exportFrame then
            exportFrame.Size = UDim2.new(0.9, 0, 0.7, 0)
        end
        print("[MobileOptimizer] Prancheta otimizada")
    end

    -- 10. OTIMIZACAO GLOBAL - Todos os TextButtons pequenos
    for _, gui in ipairs(playerGui:GetDescendants()) do
        if shouldSkipGlobal(gui) then
            continue
        end

        if gui:IsA("TextButton") or gui:IsA("ImageButton") then
            local sizeX = gui.Size.X
            local sizeY = gui.Size.Y
            if sizeX.Scale == 0 and sizeX.Offset > 0 and sizeX.Offset < 44 then
                gui.Size = UDim2.new(0, math.max(sizeX.Offset, 48), sizeY.Scale, math.max(sizeY.Offset, 48))
            end
            if sizeY.Scale == 0 and sizeY.Offset > 0 and sizeY.Offset < 44 then
                gui.Size = UDim2.new(sizeX.Scale, math.max(sizeX.Offset, 48), 0, math.max(sizeY.Offset, 48))
            end
        end

        if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
            if gui.TextSize > 0 and gui.TextSize < 14 then
                gui.TextSize = 14
            end
        end
    end
    print("[MobileOptimizer] Otimizacao global de botoes e texto concluida")

    print("[MobileOptimizer] Todas as GUIs foram otimizadas para mobile!")
end)
