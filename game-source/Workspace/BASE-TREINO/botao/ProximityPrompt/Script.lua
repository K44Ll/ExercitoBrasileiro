local prompt = script.Parent
local portao = workspace["BASE-TREINO"]["PORTAO-TREINO"]
local tweenService = game:GetService("TweenService")
local sound = portao.Sound
local aberto = portao.Aberto
local teams = game:GetService("Teams")

local goalvai = Vector3.new(3120.683, -6.375, 5046)
local goalvolta = Vector3.new(3120.683, 9.625, 5046)

prompt.Triggered:Connect(function(plr)
	if plr.Team == teams['[PR] Praças'] or plr.Team == teams['[GD] Graduados'] or plr.Team == teams['[C] Civil'] then return end
	if not aberto.Value then
		tweenService:Create(
			portao,
			TweenInfo.new(5),
			{Position = goalvai}
		):Play()

		aberto.Value = true
		sound:Play()
	else
		tweenService:Create(
			portao,
			TweenInfo.new(5),
			{Position = goalvolta}
		):Play()

		aberto.Value = false
		sound:Play()
	end
end)
