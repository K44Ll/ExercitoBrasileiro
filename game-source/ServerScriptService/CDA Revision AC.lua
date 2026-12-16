local rmt = game.ReplicatedStorage.Eventos.Ok

game.Players.PlayerAdded:Connect(function(plr)
	task.wait(5)
	if plr.Banned.Value then
		plr:Kick("Você foi banido por: "..script.Name)
		print(plr, " : Tentou entrar no servidor mesmo estando banido")
	end
end)

rmt.OnServerEvent:Connect(function(plr)
	plr.Banned.Value = true
	plr:Kick("Você foi banido por: "..script.Name)
	print(plr, " : Tentou usar fly e tomou ban")
end)
