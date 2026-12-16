local prompt = script.Parent
local portao = script.Parent.Parent.Parent["PORTAO-CIE"]
local tweenService = game:GetService("TweenService")
local sound = portao.Sound
local aberto = portao.Aberto
local teams = game:GetService("Teams")

local goalvai = Vector3.new(3098.924, -2.98, 4315.5)
local goalvolta = Vector3.new(3098.924, 6.77, 4315.5)

prompt.Triggered:Connect(function(plr)
	if plr.Team ~= teams["[CIE] Centro de Inteligência do Exército"] then return end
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
