-- [[ Services ]] --
local PlayersService = game:GetService('Players')
local RunService = game:GetService('RunService')
local StarterGui = game:GetService('StarterGui')
local TweenService = game:GetService('TweenService')
local Debris = game:GetService('Debris')

-- [[ Variable ]] --
local Settings = require(script:WaitForChild('config', 95))
local LocalPlayer = PlayersService.LocalPlayer
local CurrentCamera = workspace.CurrentCamera
local Char = script.Parent.Parent
local Humanoid = Char.Humanoid

local CurrentHealth = Humanoid.Health

-- [[ TweenInfos ]] --

local TI_O = TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, 0, false, 0)
local TI_D = TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0)

-- [[ Start-up ]]--

for i,v in pairs({ BS = 'ColorCorrectionEffect', BO = 'ColorCorrectionEffect', DorFX = 'BlurEffect' }) do
	if not CurrentCamera:FindFirstChild(i) then
		local Ins = Instance.new(v)
		Ins.Name = i
		Ins.Parent = CurrentCamera
	end
end

-- [[ Effects ]] --

local BS = CurrentCamera:FindFirstChild('BS')
local BO = CurrentCamera:FindFirstChild('BO')
local DorFX = CurrentCamera:FindFirstChild('DorFX')

BS.Saturation = 0
BO.Saturation = 0
BS.TintColor = Color3.new(1,1,1)
BO.TintColor = Color3.new(1,1,1)

for i,v in next, { TweenService:Create(BS, TI_O, { Contrast = 0 }), TweenService:Create(BO, TI_O, { Brightness = 0 }), TweenService:Create(DorFX, TI_D, { Size = 0 }) } do
	task.spawn(function()
		v:Play()
	end)
end

-- [[ Events ]] --

Humanoid.HealthChanged:Connect(function(Health)
	if Health < CurrentHealth and Health < Humanoid.MaxHealth/2  then
		local Hurt = CurrentHealth > 0 and ((Health/CurrentHealth) - 1) * -1 or 1
		local TI_HURT = TweenInfo.new(3 * Hurt, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, 0)
		local BlurEffect = script.FX.Blur:Clone()
		-- ColorEffect disabled
		BlurEffect.Parent = game.Workspace.CurrentCamera
		
		BlurEffect.Size = math.max(0, ((Health/Humanoid.MaxHealth/2) - 1) * -35)
		
		TweenService:Create(BlurEffect, TI_HURT, { Size = 0 }):Play()
		
		Debris:AddItem(BlurEffect, 3 * Hurt)
		
	end
	CurrentHealth = Health
end)
