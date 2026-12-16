local TeleportService = game:GetService("TeleportService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local function createShutdownGUI()
    local sg = Instance.new("ScreenGui")
    sg.Name = "SoftShutdownUI"
    sg.ResetOnSpawn = false
    sg.IgnoreGuiInset = true
    sg.DisplayOrder = 99999
    
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 1, 0)
    frame.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    frame.BorderSizePixel = 0
    frame.Parent = sg
    
    local textLabel = Instance.new("TextLabel")
    textLabel.Size = UDim2.new(1, 0, 1, 0)
    textLabel.BackgroundTransparency = 1
    textLabel.Text = "Por favor, aguarde...\nAtualizando servidores."
    textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    textLabel.TextScaled = true
    textLabel.Font = Enum.Font.GothamMedium
    textLabel.Parent = frame
    
    local uiPadding = Instance.new("UIPadding")
    uiPadding.PaddingTop = UDim.new(0.4, 0)
    uiPadding.PaddingBottom = UDim.new(0.4, 0)
    uiPadding.PaddingLeft = UDim.new(0.1, 0)
    uiPadding.PaddingRight = UDim.new(0.1, 0)
    uiPadding.Parent = textLabel
    
    return sg
end

game:BindToClose(function()
    if RunService:IsStudio() then return end
    if #Players:GetPlayers() == 0 then return end

    if game.VIPServerId ~= "" and game.VIPServerOwnerId == 0 then
        -- This is the reserved server for the soft shutdown
        task.wait(5)
        return
    end

    -- Normal server shutting down
    local okReserve, jobId = pcall(function()
        return TeleportService:ReserveServer(game.PlaceId)
    end)
    if not okReserve then
        warn("Failed to reserve server for soft shutdown: " .. tostring(jobId))
        return
    end
    local players = Players:GetPlayers()

    for _, player in ipairs(players) do
        local gui = createShutdownGUI()
        gui.Parent = player:WaitForChild("PlayerGui")
    end

    local success, err = pcall(function()
        TeleportService:TeleportToPrivateServer(game.PlaceId, jobId, players)
    end)
    if not success then
        warn("Failed to teleport players for soft shutdown: " .. tostring(err))
    end

    -- Wait until all players leave (BindToClose has a ~30 s budget; never block forever)
    local waitUntil = os.clock() + 20
    while #Players:GetPlayers() > 0 and os.clock() < waitUntil do
        task.wait(1)
    end
end)

Players.PlayerAdded:Connect(function(player)
    if game.VIPServerId ~= "" and game.VIPServerOwnerId == 0 then
        -- Player joined the reserved server
        local gui = createShutdownGUI()
        gui.Parent = player:WaitForChild("PlayerGui")
        
        task.wait(2)
        local success, err = pcall(function()
            TeleportService:TeleportAsync(game.PlaceId, {player})
        end)
        if not success then
            warn("Failed to teleport player back from reserved server: " .. tostring(err))
        end
    end
end)
