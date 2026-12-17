local button = script.Parent
local list = script.Parent.List
local debounce = false

-- Activated cobre toque, mouse e gamepad (QA-08); TouchTap so existia no toque
button.Activated:Connect(function()
	if debounce == false then
		debounce = true
		if list.Visible == false then
			list.Visible = true
		elseif list.Visible == true then
			list.Visible = false
		end
		task.wait(0.01) debounce = false
	end
end)