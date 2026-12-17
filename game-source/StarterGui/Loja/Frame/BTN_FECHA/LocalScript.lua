local btn = script.Parent
local loja = script.Parent.Parent

btn.Activated:Connect(function()
	loja.Visible = false
end)