local players = game:GetService('Players')
local knit = require(game.ReplicatedStorage.Packages.Knit)

local function startService()
	local GamepassesService = knit.GetService('GamepassesService')

	players.PlayerAdded:Connect(function(plr)
		if GamepassesService.CheckAndApplyAttributes then
			GamepassesService:CheckAndApplyAttributes(plr)
		else
			-- Fallback caso o método mude
			GamepassesService:VIP(plr)
			GamepassesService:Money2x(plr)
			GamepassesService:Radio(plr)
		end
	end)

	for _, plr in ipairs(players:GetPlayers()) do
		task.spawn(function()
			if GamepassesService.CheckAndApplyAttributes then
				GamepassesService:CheckAndApplyAttributes(plr)
			else
				GamepassesService:VIP(plr)
				GamepassesService:Money2x(plr)
				GamepassesService:Radio(plr)
			end
		end)
	end
end

if knit.Started then
	startService()
else
	knit.OnStart():andThen(startService):catch(warn)
end