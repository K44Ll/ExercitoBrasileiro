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

local function setupBank(bank)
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
end

-- O BankBuild fica em Workspace["LADO DE FORA"] (2 modelos, 8 caixas).
-- Aceita também a raiz do Workspace para não quebrar se o modelo for movido um dia.
local bankCount = 0

local directBank = Workspace:FindFirstChild("BankBuild")
if directBank then
	setupBank(directBank)
	bankCount += 1
end

local outside = Workspace:FindFirstChild("LADO DE FORA")
if outside then
	for _, child in ipairs(outside:GetChildren()) do
		if child.Name == "BankBuild" then
			setupBank(child)
			bankCount += 1
		end
	end
end

if bankCount == 0 then
	warn("[BankSystemServer] BankBuild não encontrado em Workspace nem em Workspace.LADO DE FORA - o PIX ficará sem caixas.")
end
