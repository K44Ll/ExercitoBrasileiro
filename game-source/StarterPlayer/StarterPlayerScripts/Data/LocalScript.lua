local uis = game:GetService("UserInputService")
local OnMobile = Instance.new("BoolValue")

local function updateMobile()
	local preferred = uis.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		OnMobile.Value = true
	elseif preferred == Enum.PreferredInput.KeyboardAndMouse or preferred == Enum.PreferredInput.Gamepad then
		OnMobile.Value = false
	end
end

updateMobile()

OnMobile.Name = "OnMobile"
OnMobile.Parent = script.Parent

uis:GetPropertyChangedSignal("PreferredInput"):Connect(updateMobile)