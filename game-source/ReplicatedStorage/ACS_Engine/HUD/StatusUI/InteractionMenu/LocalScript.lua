for i, Guis in ipairs(script.Parent:GetChildren()) do

		if not Guis:IsA("LocalScript") then
			if Guis.Name ~= "CirculoDeFundo" and Guis:FindFirstChild("Botao") and Guis:FindFirstChild("CirculoSelecao") then
				
		Guis.Botao.MouseEnter:Connect(function()
			Guis.CirculoSelecao.Visible = true
		end)	
				
		Guis.Botao.MouseLeave:Connect(function()
			Guis.CirculoSelecao.Visible = false
		end)
		
			end
		end



end