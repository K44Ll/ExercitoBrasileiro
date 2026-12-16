local Knit = require(game.ReplicatedStorage.Packages.Knit)
local rs = game:GetService("ReplicatedStorage")
local MKPS = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local VIPID = 1836212393
local MNY2xID = 1836554340
local RADIOID = 1840927349

local armavip = rs.Armas:FindFirstChild("golden AK-47")
local radioacs = rs.Character:FindFirstChild("Radio")
local loadingFinished = rs:WaitForChild("LoadingFinished")

local GamepassesService = Knit.CreateService{
	Name = "GamepassesService"
}

local playerLoaded = {}

function GamepassesService:VIP(plr)
	local sucesso, possui = pcall(function()
		return MKPS:UserOwnsGamePassAsync(plr.UserId, VIPID)
	end)

	if sucesso and possui then
		local vipVal = plr:WaitForChild("VIP", 5)
		if vipVal then vipVal.Value = true end

		-- Só entrega a arma se o player já passou pelo loading E não possui a arma
		if playerLoaded[plr.UserId] and armavip then
			local possuiArma = plr.Backpack:FindFirstChild(armavip.Name) or (plr.Character and plr.Character:FindFirstChild(armavip.Name))
			if not possuiArma then
				local armaclone = armavip:Clone()
				armaclone.Parent = plr.Backpack
			end
		end
	else
		local vipVal = plr:FindFirstChild("VIP")
		if vipVal then vipVal.Value = false end
	end
end

function GamepassesService:Money2x(plr)
	local sucesso, possui = pcall(function()
		return MKPS:UserOwnsGamePassAsync(plr.UserId, MNY2xID)
	end)

	if sucesso and possui then
		local mnyVal = plr:WaitForChild("2xMoney", 5)
		if mnyVal then mnyVal.Value = true end
	else
		local mnyVal = plr:FindFirstChild("2xMoney")
		if mnyVal then mnyVal.Value = false end
	end
end

function GamepassesService:Radio(plr)
	local sucesso, possui = pcall(function()
		return MKPS:UserOwnsGamePassAsync(plr.UserId, RADIOID)
	end)

	if sucesso and possui then
		local radioVal = plr:WaitForChild("Radio", 5)
		if radioVal then radioVal.Value = true end

		if radioacs then
			task.spawn(function()
				local char = plr.Character or plr.CharacterAdded:Wait()
				if not char:FindFirstChild("Radio") then
					local radioclone = radioacs:Clone()
					radioclone.Parent = char
				end
			end)
		end
	else
		local radioVal = plr:FindFirstChild("Radio")
		if radioVal then radioVal.Value = false end
	end
end

function GamepassesService:CheckAndApplyAttributes(plr)
	self:VIP(plr)
	self:Money2x(plr)
	self:Radio(plr)
end

function GamepassesService:KnitStart()
	print("[GamepassesService] Iniciado")

	loadingFinished.OnServerEvent:Connect(function(plr)
		playerLoaded[plr.UserId] = true
		-- Quando termina o loading, aplica novamente para garantir a entrega dos itens VIP
		self:VIP(plr)
	end)

	-- Reentrega a arma VIP (e demais itens) sempre que o personagem respawnar (ex: após morrer)
	local function hookCharacterAdded(plr)
		plr.CharacterAdded:Connect(function()
			if playerLoaded[plr.UserId] then
				self:VIP(plr)
			end
		end)
	end

	Players.PlayerAdded:Connect(hookCharacterAdded)
	for _, plr in ipairs(Players:GetPlayers()) do
		hookCharacterAdded(plr)
	end

	Players.PlayerRemoving:Connect(function(plr)
		playerLoaded[plr.UserId] = nil
	end)
end	

return GamepassesService
