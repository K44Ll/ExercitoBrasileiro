
local InsertService = game:GetService("InsertService")

local head = script.Parent
local rig = head.Parent
local humanoid = rig:WaitForChild("Humanoid")

-- Configurar animação do NPC
local animator = humanoid:FindFirstChildOfClass("Animator")

if not animator then
	animator = Instance.new("Animator")
	animator.Parent = humanoid
end

local animation = Instance.new("Animation")
animation.AnimationId = "rbxassetid://92411210435875"

local track

local sucessoAnim, resultadoAnim = pcall(function()
	track = animator:LoadAnimation(animation)
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Action
end)

if not sucessoAnim then
	warn("Não foi possível carregar a animação:", resultadoAnim)
end

local function tocarAnimacao()
	if track and not track.IsPlaying then
		track:Play()
	end
end

local function pararAnimacao()
	if track and track.IsPlaying then
		track:Stop()
	end
end

-- Criar diálogo
local dialog = Instance.new("Dialog")
dialog.Name = "DialogGarcom"
dialog.InitialPrompt = "Olá, guerreiro! Seja bem-vindo!"
dialog.GoodbyeDialog = "Volte sempre, guerreiro!"
dialog.Purpose = Enum.DialogPurpose.Shop
dialog.Parent = head

local itens = {
	{
		nome = "Feijão",
		id = 103358098,
		fala = "Aqui está o seu feijão, aproveite e bom apetite, guerreiro."
	},
	{
		nome = "Bloxaide",
		id = 15112053831,
		fala = "Aqui está o seu bloxaide, aproveite e bom apetite, guerreiro."
	},
	{
		nome = "Pizza",
		id = 22596452,
		fala = "Aqui está a sua pizza, aproveite e bom apetite, guerreiro."
	},
	{
		nome = "Chocolate",
		id = 39258329,
		fala = "Aqui está o seu chocolate, aproveite e bom apetite, guerreiro."
	}
}

local cumprimento = Instance.new("DialogChoice")
cumprimento.Name = "Cumprimentar"
cumprimento.UserDialog = "Olá!"
cumprimento.ResponseDialog = "O que deseja hoje, guerreiro?"
cumprimento.Parent = dialog

-- Iniciar animação quando o jogador cumprimentar
dialog.DialogChoiceSelected:Connect(function(player, choice)
	if choice == cumprimento then
		tocarAnimacao()
	end
end)

local escolhasPorDialogo = {}

for _, item in ipairs(itens) do
	local escolha = Instance.new("DialogChoice")
	escolha.Name = item.nome
	escolha.UserDialog = item.nome
	escolha.ResponseDialog = item.fala
	escolha.Parent = cumprimento

	escolhasPorDialogo[escolha] = item
end

dialog.DialogChoiceSelected:Connect(function(player, escolha)
	local item = escolhasPorDialogo[escolha]

	if not item then
		return
	end

	local sucesso, asset = pcall(function()
		return InsertService:LoadAsset(item.id)
	end)

	if not sucesso then
		warn("Erro ao carregar " .. item.nome .. ": " .. tostring(asset))
		return
	end

	local tool = asset:FindFirstChildWhichIsA("Tool", true)

	if tool then
		tool.Parent = player:WaitForChild("Backpack")
	else
		warn("O asset " .. item.nome .. " não contém uma Tool.")
	end

	asset:Destroy()
end)
