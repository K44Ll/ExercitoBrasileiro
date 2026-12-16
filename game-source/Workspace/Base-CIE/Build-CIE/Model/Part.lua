local part = script.Parent
local sound = script.Parent.Sound
local light = script.Parent.PointLight

while true do
	wait(math.random(0.1,1))
	part.Color = Color3.new(0, 0, 0)
	light.Enabled = false

	wait(math.random(0.1,1))
	part.Color = Color3.new(1, 0, 0)
	light.Enabled = true
	sound:Play()
end
