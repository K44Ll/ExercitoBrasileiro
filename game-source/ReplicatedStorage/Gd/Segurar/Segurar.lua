local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SegurarEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("SegurarEvent")

local tool = script.Parent
local player = Players.LocalPlayer
local mouse = player:GetMouse()

local currentHighlight = nil
local hoveredChar = nil
local isEquipped = false

local function clearHighlight()
	if currentHighlight then
		currentHighlight:Destroy()
		currentHighlight = nil
	end
	hoveredChar = nil
end

local function applyHighlight(char)
	if hoveredChar == char then return end
	clearHighlight()
	
	hoveredChar = char
	currentHighlight = Instance.new("Highlight")
	currentHighlight.Name = "HoverHighlight"
	currentHighlight.FillColor = Color3.fromRGB(255, 255, 255)
	currentHighlight.OutlineColor = Color3.fromRGB(255, 50, 50)
	currentHighlight.FillTransparency = 0.8
	currentHighlight.Parent = char
end

tool.Equipped:Connect(function()
	isEquipped = true
end)

tool.Unequipped:Connect(function()
	isEquipped = false
	clearHighlight()
end)

RunService.RenderStepped:Connect(function()
	if not isEquipped then return end
	
	local target = mouse.Target
	local charToHighlight = nil
	
	if target then
		local current = target
		while current and current ~= workspace do
			if current:IsA("Model") and current:FindFirstChild("Humanoid") then
				charToHighlight = current
				break
			end
			current = current.Parent
		end
	end
	
	if charToHighlight then
		if charToHighlight ~= player.Character then
			applyHighlight(charToHighlight)
		else
			clearHighlight()
		end
	else
		clearHighlight()
	end
end)

tool.Activated:Connect(function()
	if not hoveredChar then return end
	-- Servidor espera Player para personagem de jogador (Model e rejeitado)
	local targetPlayer = Players:GetPlayerFromCharacter(hoveredChar)
	SegurarEvent:FireServer("Toggle", targetPlayer or hoveredChar)
end)
