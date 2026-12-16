local part = script.Parent
local mks = game:GetService("MarketplaceService")
local players = game:GetService("Players")
local teams = game:GetService("Teams")

local GAMEPASS_ID = 1836212393
local debounce = false

-- Tabela para guardar quem já tem a gamepass e não espamar a API do Roblox
local gamepassCache = {}

part.Touched:Connect(function(hit)
	-- Evita que o evento dispare 30 vezes seguidas
	if debounce then return end

	local char = hit.Parent
	local plr = players:GetPlayerFromCharacter(char)

	-- Só continua se quem encostou for realmente um jogador
	if plr then
		debounce = true

		-- Verifica se o jogador tem a Gamepass (usando Cache pra não travar o jogo)
		if gamepassCache[plr.UserId] == nil then
			local success, owns = pcall(function()
				return mks:UserOwnsGamePassAsync(plr.UserId, GAMEPASS_ID)
			end)
			gamepassCache[plr.UserId] = (success and owns) or false
		end

		local hasGamepass = gamepassCache[plr.UserId]

		-- Regras de passagem
		local isNotCivilOrPraca = (plr.Team ~= teams['[C] Civil'] and plr.Team ~= teams['[PR] Praças'])

		local ls = plr:FindFirstChild("leaderstats")
		local patente = ls and ls:FindFirstChild("Patente")
		local isCabo = (patente and patente.Value == "[Cb]")

		-- Se a pessoa tiver a Gamepass, OU tiver um time liberado, OU for Cabo: Abre a porta
		if hasGamepass or isNotCivilOrPraca or isCabo then
			part.CanCollide = false
			part.Transparency = 1 

			task.wait(1)

			part.CanCollide = true
			part.Transparency = 1
		else
			-- BARRADO! Checa se não é militar (Civil)
			if plr.Team == teams['[C] Civil'] then
				-- Remove armas seguradas na mão (Character)
				for _, item in ipairs(char:GetChildren()) do
					if item:IsA("Tool") then
						item:Destroy()
					end
				end

				-- Remove armas guardadas na mochila (Backpack)
				local backpack = plr:FindFirstChild("Backpack")
				if backpack then
					for _, item in ipairs(backpack:GetChildren()) do
						if item:IsA("Tool") then
							item:Destroy()
						end
					end
				end
			end

			-- Se for barrado, pede pra comprar a Gamepass
			mks:PromptGamePassPurchase(plr, GAMEPASS_ID)
			task.wait(2) -- Cooldown maior para a tela de compra não espamar
		end

		debounce = false
	end
end)
