local Knit = require(game.ReplicatedStorage.Packages.Knit)

local ServerScriptService = game:GetService("ServerScriptService")

-- Carrega serviço por serviço para que a falha de um não impeça os demais.
for _, child in ipairs(ServerScriptService.services:GetChildren()) do
	if child:IsA("ModuleScript") then
		local ok, err = pcall(require, child)
		if not ok then
			warn("[KnitServer] Falha ao carregar " .. child:GetFullName() .. ": " .. tostring(err))
		end
	end
end

Knit.Start():catch(function(err)
	warn("[KnitServer] Knit.Start falhou: " .. tostring(err))
end)