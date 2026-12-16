local prompt = script.Parent
local porta = game.Workspace["Portao-base"].Portao.Basepart

local TweenService = game:GetService("TweenService")
local Teams = game:GetService("Teams")

local sound = porta.Sound
local aberto = porta.aberto

local vai_tweenInfo = TweenInfo.new(
	4,
	Enum.EasingStyle.Sine,
	Enum.EasingDirection.InOut
)

local volta_tweenInfo = TweenInfo.new(
	4,
	Enum.EasingStyle.Sine,
	Enum.EasingDirection.InOut
)

local goal_vai = {
	Position = Vector3.new(1404.5, -3.031, 5213.002)
}

local goal_volta = {
	Position = Vector3.new(1404.5, 5.752, 5213.002)
}

prompt.Triggered:Connect(function(plr)

	local ls = plr:FindFirstChild("leaderstats")
	if not ls then return end

	local patente = ls:FindFirstChild("Patente")
	if not patente then return end

	local ehCabo = patente.Value == "[Cb] Cabo"

	local permitido =
		plr.Team ~= Teams["[C] Civil"]
		and plr.Team ~= Teams["[PR] Praças"]

	if ehCabo or permitido then

		if aberto.Value == false then

			local vai_tween = TweenService:Create(
				porta,
				vai_tweenInfo,
				goal_vai
			)

			vai_tween:Play()
			sound:Play()

			aberto.Value = true

		else

			local volta_tween = TweenService:Create(
				porta,
				volta_tweenInfo,
				goal_volta
			)

			volta_tween:Play()
			sound:Play()

			aberto.Value = false

		end
	end
end)
