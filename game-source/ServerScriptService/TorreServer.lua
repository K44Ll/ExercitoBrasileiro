local rs = game:GetService("ReplicatedStorage")
local event = rs:WaitForChild("TorreEvent")

local coursesNames = {"torre", "torre2", "parkour1", "parkour2", "parkour3", "parkour4", "parkur5", "parkour5"}
local courseData = {}

local forbiddenRanks = {
    ["[C]"] = true,
    ["[Rcr]"] = true,
    ["[Sd]"] = true,
    ["[Cb]"] = true,
    ["[3° Sgt]"] = true,
    ["[2° Sgt]"] = true,
    ["[1° Sgt]"] = true,
    ["[ST]"] = true
}

local courseEditing = {} -- [Player] = courseName
local MAX_TEST_DURATION = 180 -- segundos (maior prova oferecida pela UI: 130s)
local START_COOLDOWN = 5 -- segundos entre Starts do mesmo jogador
local lastStart = {}

local function findPart(name)
    for _, desc in ipairs(workspace:GetDescendants()) do
        if desc.Name == name and desc:IsA("BasePart") then
            return desc
        end
    end
    return nil
end

for _, name in ipairs(coursesNames) do
    local botao = findPart("botao-" .. name)
    local fim = findPart("fim-" .. name)
    local passou = findPart("Passou-" .. name)
    
    if botao then
        local data = {
            name = name,
            botao = botao,
            fim = fim,
            passou = passou,
            activeTest = false,
            testEndTime = 0,
            passedPlayers = {},
            connectionFim = nil,
            oldColor = fim and fim.Color or Color3.new(1,1,1)
        }
        courseData[name] = data
        
        local prompt = botao:FindFirstChildOfClass("ProximityPrompt") or Instance.new("ProximityPrompt")
        prompt.ActionText = "Configurar " .. string.upper(name)
        prompt.ObjectText = "Painel"
        prompt.HoldDuration = 0.5
        prompt.RequiresLineOfSight = false
        prompt.Parent = botao
        
        prompt.Triggered:Connect(function(plr)
            local ls = plr:FindFirstChild("leaderstats")
            if ls then
                local pat = ls:FindFirstChild("Patente")
                if pat and forbiddenRanks[pat.Value] then
                    return
                end
                courseEditing[plr] = name
                event:FireClient(plr, "OpenGui", name)
            end
        end)
    else
        warn("Botão não encontrado para a pista: " .. name)
    end
end

local function setupSurfaceGui(data)
    if not data.passou then return nil end
    
    local sg = data.passou:FindFirstChildOfClass("SurfaceGui")
    if not sg then
        sg = Instance.new("SurfaceGui")
        sg.Face = Enum.NormalId.Front
        sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        sg.PixelsPerStud = 50
        sg.Parent = data.passou
    end
    
    local f = sg:FindFirstChildOfClass("ScrollingFrame")
    if not f then
        f = Instance.new("ScrollingFrame")
        f.Size = UDim2.new(1, 0, 1, 0)
        f.BackgroundTransparency = 0.15
        f.BackgroundColor3 = Color3.fromRGB(12, 17, 14)
        f.CanvasSize = UDim2.new(0, 0, 0, 0)
        f.AutomaticCanvasSize = Enum.AutomaticSize.Y
        f.ScrollBarThickness = 6
        f.ScrollBarImageColor3 = Color3.fromRGB(84, 169, 101)
        f.Parent = sg
        
        local l = Instance.new("UIListLayout")
        l.SortOrder = Enum.SortOrder.LayoutOrder
        l.Padding = UDim.new(0, 2)
        l.Parent = f
        
        local p = Instance.new("UIPadding")
        p.PaddingTop = UDim.new(0, 5)
        p.PaddingLeft = UDim.new(0, 5)
        p.Parent = f
    end
    return f
end

local function updateSurfaceGui(data, timeLeft)
    local f = setupSurfaceGui(data)
    if not f then return end
    
    for _, c in pairs(f:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
    
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -10, 0, 40)
    if data.activeTest and timeLeft then
        title.Text = "PROVA ATIVA - " .. tostring(timeLeft) .. "s"
        title.TextColor3 = Color3.fromRGB(198, 69, 69)
    else
        title.Text = string.upper(data.name) .. " APROVADOS"
        title.TextColor3 = Color3.fromRGB(211, 169, 75)
    end
    title.Font = Enum.Font.GothamBlack
    title.TextScaled = true
    title.BackgroundTransparency = 1
    title.LayoutOrder = 0
    title.Parent = f
    
    for i, plrName in ipairs(data.passedPlayers) do
        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(1, -10, 0, 30)
        t.Text = i .. ". " .. plrName
        t.Font = Enum.Font.GothamBold
        t.TextSize = 22
        t.BackgroundTransparency = 1
        t.TextColor3 = Color3.fromRGB(238, 244, 239)
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.LayoutOrder = i
        t.Parent = f
    end
end

for name, data in pairs(courseData) do
    if data.passou then
        setupSurfaceGui(data)
        updateSurfaceGui(data)
    end
end

event.OnServerEvent:Connect(function(plr, action, value)
    if action == "Start" then
        local cName = courseEditing[plr]
        if not cName then return end
        local data = courseData[cName]
        if not data then return end

        local now = os.clock()
        if lastStart[plr] and now - lastStart[plr] < START_COOLDOWN then return end
        lastStart[plr] = now
        
        local ls = plr:FindFirstChild("leaderstats")
        if ls then
            local pat = ls:FindFirstChild("Patente")
            if pat and forbiddenRanks[pat.Value] then return end
        end
        
        local duration = tonumber(value)
        if not duration or duration ~= duration then return end
        duration = math.clamp(math.floor(duration), 1, MAX_TEST_DURATION)
        
        data.generation = (data.generation or 0) + 1
        local generation = data.generation

        data.activeTest = true
        data.testEndTime = os.time() + duration
        data.passedPlayers = {}
        
        if data.fim then
            data.fim.Color = Color3.fromRGB(0, 255, 0)
            if data.connectionFim then data.connectionFim:Disconnect() end
            
            data.connectionFim = data.fim.Touched:Connect(function(hit)
                if not data.activeTest or data.generation ~= generation then return end
                
                local char = hit.Parent
                local p = game.Players:GetPlayerFromCharacter(char)
                if p then
                    if not table.find(data.passedPlayers, p.Name) then
                        table.insert(data.passedPlayers, p.Name)
                        updateSurfaceGui(data, math.max(0, data.testEndTime - os.time()))
                    end
                end
            end)
        end
        
        task.spawn(function()
            while os.time() <= data.testEndTime and data.activeTest and data.generation == generation do
                updateSurfaceGui(data, data.testEndTime - os.time())
                task.wait(1)
            end
            if data.activeTest and data.generation == generation then
                data.activeTest = false
                if data.fim then data.fim.Color = data.oldColor end
                if data.connectionFim then
                    data.connectionFim:Disconnect()
                    data.connectionFim = nil
                end
                updateSurfaceGui(data)
            end
        end)
    end
end)

game.Players.PlayerRemoving:Connect(function(plr)
    lastStart[plr] = nil
    courseEditing[plr] = nil
end)
