local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local connectedPrompts = {}
local gui = nil

local function getGui()
	if gui and gui.Parent then
		return gui
	end
	gui = playerGui:FindFirstChild("Armario-Armario")
	return gui
end

local function openGui()
	local screenGui = getGui()
	if screenGui then
		screenGui.Enabled = true
	else
		warn("[Armario] GUI Armario-Armario ainda nao carregou no PlayerGui.")
	end
end

local function connectPrompt(prompt)
	if connectedPrompts[prompt] then return end
	connectedPrompts[prompt] = true
	prompt.Destroying:Connect(function()
		connectedPrompts[prompt] = nil
	end)
	prompt.Triggered:Connect(function(triggeringPlayer)
		if triggeringPlayer and triggeringPlayer ~= player then return end
		openGui()
	end)
end

local function tryConnectArmario(model)
	if not model:IsA("Model") or model.Name ~= "Armario-armario" then return end
	local door = model:FindFirstChild("Door", true)
	if not door then return end
	local prompt = door:FindFirstChildOfClass("ProximityPrompt") or door:FindFirstChild("ProximityPrompt", true)
	if prompt and prompt:IsA("ProximityPrompt") then
		connectPrompt(prompt)
	end
end

for _, descendant in ipairs(workspace:GetDescendants()) do
	tryConnectArmario(descendant)
	if descendant:IsA("ProximityPrompt") then
		local model = descendant:FindFirstAncestor("Armario-armario")
		if model then
			connectPrompt(descendant)
		end
	end
end

workspace.DescendantAdded:Connect(function(descendant)
	task.defer(function()
		tryConnectArmario(descendant)
		local model = descendant:FindFirstAncestor("Armario-armario")
		if descendant:IsA("ProximityPrompt") and model then
			connectPrompt(descendant)
		elseif model then
			tryConnectArmario(model)
		end
	end)
end)

playerGui.ChildAdded:Connect(function(child)
	if child.Name == "Armario-Armario" and child:IsA("ScreenGui") then
		gui = child
	end
end)

gui = playerGui:FindFirstChild("Armario-Armario")
