local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local eventos = ReplicatedStorage:WaitForChild("Eventos")
local viagemEvent = eventos:WaitForChild("ViagemRapidaEvent")

-- Tabela para rastrear o tempo de combate
local inCombat = {}
local COMBAT_TIMEOUT = 15

local function SetupCombatTracker(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		local lastHealth = humanoid.Health
		humanoid.HealthChanged:Connect(function(health)
			if health < lastHealth then
				-- Jogador tomou dano, entra em combat log
				inCombat[player] = tick()
			end
			lastHealth = health
		end)
	end
end

game.Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(char)
		SetupCombatTracker(player, char)
	end)
end)

for _, player in ipairs(game.Players:GetPlayers()) do
	if player.Character then
		SetupCombatTracker(player, player.Character)
	end
end

viagemEvent.OnServerEvent:Connect(function(player, destinoName)
	-- [RP] Preso nao pode usar a Viagem Rapida para sair da cela
	if player:GetAttribute("Preso") then return end
	if player.Team and player.Team.Name == "[C] Civil" then return end
	
	local pastaViagem = Workspace:FindFirstChild("Viagem Rapida")
	if not pastaViagem then return end
	
	local destinoPart = pastaViagem:FindFirstChild(destinoName)
	if not destinoPart then return end
	
	local excl = destinoPart:FindFirstChild("ExclusiveTeam")
	if excl and excl.Value ~= "" then
		if not player.Team or player.Team.Name ~= excl.Value then
			return -- Not authorized!
		end
	end
	
	-- Anti-Combat Log (15 segundos)
	if inCombat[player] and (tick() - inCombat[player]) < COMBAT_TIMEOUT then
		return
	end

	if destinoPart and destinoPart:IsA("BasePart") then
		local character = player.Character
		if character and character.PrimaryPart then
			character:PivotTo(destinoPart.CFrame * CFrame.new(0, 4, 0))
		end
	end
end)
