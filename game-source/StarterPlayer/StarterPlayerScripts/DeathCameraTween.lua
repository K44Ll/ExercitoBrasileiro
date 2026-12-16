local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local player = Players.LocalPlayer

local hookedCharacters = setmetatable({}, {__mode = "k"})

local function setupCharacter(character)
	if hookedCharacters[character] then return end
	hookedCharacters[character] = true
	local camera = workspace.CurrentCamera
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then return end
	
	-- Se a camera ainda estiver Scriptable da morte anterior, fazemos o tween de volta
	if camera.CameraType == Enum.CameraType.Scriptable then
		local hrp = character:WaitForChild("HumanoidRootPart", 5) or character:WaitForChild("Head", 5)
		if hrp then
			local endCFrame = CFrame.new(hrp.Position + hrp.CFrame.LookVector * -10 + Vector3.new(0, 5, 0), hrp.Position)
			local tweenInfo = TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local tween = TweenService:Create(camera, tweenInfo, {CFrame = endCFrame})
			tween:Play()
			tween.Completed:Wait()
		end
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end

	humanoid.Died:Connect(function()
		camera.CameraType = Enum.CameraType.Scriptable
		local hrp = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
		if hrp then
			local endCFrame = CFrame.new(hrp.Position + Vector3.new(0, 40, 0), hrp.Position)
			local tweenInfo = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			local tween = TweenService:Create(camera, tweenInfo, {CFrame = endCFrame})
			tween:Play()
		end
	end)
end

player.CharacterAdded:Connect(setupCharacter)
if player.Character then
	setupCharacter(player.Character)
end
