local tool = script.Parent
tool.RequiresHandle = false

local player = game.Players.LocalPlayer

local animation = Instance.new("Animation")
animation.AnimationId = "rbxassetid://138612448361197"

local track

tool.Equipped:Connect(function()

	local character = player.Character or player.CharacterAdded:Wait()

	local humanoid = character:WaitForChild("Humanoid")

	track = humanoid:LoadAnimation(animation)

	track.Priority = Enum.AnimationPriority.Action

	track.Looped = false

	track:Play()

	-- congela no último frame
	task.wait(track.Length - 0.05)

	track:AdjustSpeed(0)

end)

tool.Unequipped:Connect(function()

	if track then
		track:Stop()
	end

end)
