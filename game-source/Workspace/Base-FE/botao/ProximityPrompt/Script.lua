local prompt = script.Parent
local portao = script.Parent.Parent.Parent["PORTAO-BAC"]
local tweenService = game:GetService("TweenService")
local sound = portao.Sound
local aberto = portao.Aberto
local teams = game:GetService("Teams")
local goalvai = Vector3.new(2619.709, -2.715, 4316)
local goalvolta = Vector3.new(2619.709, 6.77, 4316)

prompt.Triggered:Connect(function(plr)
	if plr.Team ~= teams["[FE] Forças Especiais"] then return end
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
