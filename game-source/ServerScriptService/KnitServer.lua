local Knit = require(game.ReplicatedStorage.Packages.Knit)

local ServerScriptService = game:GetService("ServerScriptService")

Knit.AddServices(ServerScriptService.services)

Knit.Start():catch(warn)
