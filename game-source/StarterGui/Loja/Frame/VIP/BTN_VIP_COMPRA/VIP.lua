local mks = game:GetService("MarketplaceService")
local id = 1836212393
local btn = script.Parent
local plr = game.Players.LocalPlayer

if mks:UserOwnsGamePassAsync(plr.UserId, id) then
	btn.Interactable = false
	btn.Text = "Comprado"
	btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
end

btn.MouseButton1Click:Connect(function()
	mks:PromptGamePassPurchase(game.Players.LocalPlayer, id)
end)