local Workspace = game:GetService("Workspace")

local function addPromptToModel(model)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if root then
		for _, p in ipairs(root:GetChildren()) do
			if p:IsA("ProximityPrompt") and p.Name == "PixPrompt" then
				p:Destroy()
			end
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PixPrompt"
		prompt.ActionText = "Acessar Caixa Eletrônico"
		prompt.ObjectText = "Fazer um PIX"
		prompt.HoldDuration = 1
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 15
		prompt.Parent = root
	end
end

local bank = Workspace:WaitForChild("BankBuild")
for _, child in ipairs(bank:GetChildren()) do
	if child.Name == "CaixaEletronico" then
		addPromptToModel(child)
	end
end

bank.ChildAdded:Connect(function(child)
	if child.Name == "CaixaEletronico" then
		task.wait(1)
		addPromptToModel(child)
	end
end)
