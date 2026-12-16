local Knit = require(game.ReplicatedStorage.Packages.Knit)
local rs = game:GetService("ReplicatedStorage")
local teams = game:GetService("Teams")
local Players = game:GetService("Players")

local arma = rs:WaitForChild("Armas"):WaitForChild("FN FAL")
local fardas = rs:WaitForChild("Character"):WaitForChild("Fardas")
local loadingFinished = rs:WaitForChild("LoadingFinished")

local PatenteService = Knit.CreateService{
	Name = "PatenteService"
}

local playerLoaded = {}

local function isCivil(plr)
	return plr.Team and plr.Team.Name == "[C] Civil"
end

function PatenteService:LimpaCorpo(char)
	-- Aguarda um pouco para garantir que o avatar carregou antes de limpar
	task.wait(0.1)

	for _, v in ipairs(char:GetChildren()) do

		if v:IsA("Shirt")
			or v:IsA("Pants")
			or v:IsA("ShirtGraphic")
			or (v:IsA("Accessory") and v.Name ~= "Radio") then

			v:Destroy()

		end

	end
end



function PatenteService:BotaFarda(plr)
	local team = plr.Team
	local char = plr.Character or plr.CharacterAdded:Wait()

	if not team then
		warn("[PatenteService] Sem time:", plr.Name)
		return
	end

	local humanoid = char:WaitForChild("Humanoid", 10)
	if not humanoid then return end

	-- Civil nao recebe farda e nao pode ter acessorios removidos por este sistema.
	if isCivil(plr) then
		return
	end

	-- PEGA FARDA
	local pastaFarda = fardas:FindFirstChild(team.Name)

	if not pastaFarda then
		warn("[PatenteService] Farda não encontrada para o time:", team.Name)
		return
	end

	-- REMOVE ACESSÓRIOS E ROUPAS ANTIGAS APENAS DOS TIMES COM FARDA
	self:LimpaCorpo(char)

	-- CLONA
	local shirt = pastaFarda:FindFirstChildOfClass("Shirt")
	local pants = pastaFarda:FindFirstChildOfClass("Pants")

	if shirt then
		shirt:Clone().Parent = char
	end

	if pants then
		pants:Clone().Parent = char
	end

end

function PatenteService:DaArma(plr) 
	if not isCivil(plr) then
		-- Verifica se o jogador já possui a arma antes de dar outra
		local possuiArma = plr.Backpack:FindFirstChild(arma.Name) or (plr.Character and plr.Character:FindFirstChild(arma.Name))
		
		if not possuiArma then
			local armaclone = arma:Clone()
			armaclone.Parent = plr.Backpack
		end
	end
end

function PatenteService:KnitStart()
	
	loadingFinished.OnServerEvent:Connect(function(plr)
		playerLoaded[plr.UserId] = true
		
		local char = plr.Character
		if char then
			print("[PatenteService] Loading finalizado para", plr.Name, "- Entregando itens.")
			self:BotaFarda(plr)
			self:DaArma(plr)
			
			local trigger = game.ReplicatedStorage:FindFirstChild("Eventos") and game.ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip")
			if trigger then trigger:Fire(plr) end
		end
	end)

	local function setupCharacter(plr, char)
		-- Se o jogador não for civil, garante que os acessórios sejam removidos repetidamente se necessário
		-- (Roblox às vezes recarrega acessórios após o spawn)
		if not isCivil(plr) then
			task.spawn(function()
				for i = 1, 2 do
					self:LimpaCorpo(char)
					task.wait(0.5)
					-- Se já tiver vestido a farda, remove acessórios que possam ter voltado
					if playerLoaded[plr.UserId] then
						self:BotaFarda(plr)
						local trigger = game.ReplicatedStorage:FindFirstChild("Eventos") and game.ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip")
						if trigger then trigger:Fire(plr) end
					end
				end
			end)
		end

		-- Se o jogador já carregou antes (ex: morreu), dá os itens normalmente
		if playerLoaded[plr.UserId] then
			task.wait(0.2)
			self:BotaFarda(plr)
			self:DaArma(plr)
			
			local trigger = game.ReplicatedStorage:FindFirstChild("Eventos") and game.ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip")
			if trigger then trigger:Fire(plr) end
		end
	end

	local function onPlayerAdded(plr)
		plr.CharacterAppearanceLoaded:Connect(function(char)
			setupCharacter(plr, char)
		end)
		
		if plr.Character then
			task.spawn(setupCharacter, plr, plr.Character)
		end
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	
	for _, plr in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, plr)
	end

	-- Reage a mudanças de Team (cobre o caso da patente ser setada depois do avatar carregar)
	Players.PlayerAdded:Connect(function(plr)
		plr:GetPropertyChangedSignal("Team"):Connect(function()
			local char = plr.Character
			if not char or not char:FindFirstChildOfClass("Humanoid") then
				return
			end

			if isCivil(plr) then
				return
			end

			self:LimpaCorpo(char)
			self:BotaFarda(plr)
			self:DaArma(plr)
			
			local trigger = game.ReplicatedStorage:FindFirstChild("Eventos") and game.ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip")
			if trigger then trigger:Fire(plr) end
		end)
	end)
	
	Players.PlayerRemoving:Connect(function(plr)
		playerLoaded[plr.UserId] = nil
	end)

end

return PatenteService
