local btn = script.Parent
local loja = script.Parent.Parent

btn.MouseButton1Click:Connect(function()
	loja.Visible = false
end)