local UIS = game:GetService("UserInputService")
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local ev = game:GetService("ReplicatedStorage"):WaitForChild("Eventos"):WaitForChild("EnviarDevice")

local function detectDevice()
	local last = UIS:GetLastInputType()

	if last == Enum.UserInputType.Touch then
		return "M"
	elseif last == Enum.UserInputType.Gamepad1 then
		return "C"
	else
		return "P"
	end
end

-- manda só UMA vez ao entrar
task.wait(2)
ev:FireServer(detectDevice())