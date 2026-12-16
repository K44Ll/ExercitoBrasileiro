local tool = script.Parent
local player = game:GetService("Players").LocalPlayer
local mouse = player:GetMouse()
local rs = game:GetService("ReplicatedStorage")
local remotes = rs:WaitForChild("PrisaoRemotes")
local SolicitarAlvo = remotes:WaitForChild("SolicitarAlvo")

local equipped = false

tool.Equipped:Connect(function()
    equipped = true
    mouse.Icon = "rbxasset://SystemCursors/Cross"
end)

tool.Unequipped:Connect(function()
    equipped = false
    mouse.Icon = ""
end)

tool.Activated:Connect(function()
    if not equipped then return end
    local target = mouse.Target
    if not target then return end
    local char = target:FindFirstAncestorOfClass("Model")
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return end
    if char == player.Character then return end

    local targetPlayer = game:GetService("Players"):GetPlayerFromCharacter(char)
    if targetPlayer then
        if targetPlayer == player then return end
        SolicitarAlvo:FireServer(targetPlayer)
    else
        SolicitarAlvo:FireServer(char)
    end
end)
