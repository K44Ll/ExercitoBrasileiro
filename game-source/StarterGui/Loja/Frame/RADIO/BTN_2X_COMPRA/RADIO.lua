local mks = game:GetService("MarketplaceService")
local id = 1840927349
local btn = script.Parent
local plr = game.Players.LocalPlayer

local function marcarComprado()
	btn.Interactable = false
	btn.Text = "Comprado"
	btn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
end

local function checarPosse()
	local ok, possui = pcall(function()
		return mks:UserOwnsGamePassAsync(plr.UserId, id)
	end)
	if ok and possui then
		marcarComprado()
	end
end

checarPosse()

btn.MouseButton1Click:Connect(function()
	local ok, err = pcall(function()
		mks:PromptGamePassPurchase(plr, id)
	end)
	if not ok then
		warn("[Loja] Falha ao abrir a compra da gamepass", id, err)
	end
end)

-- Reage à compra concluída; o benefício em si é reaplicado pelo servidor
mks.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if player ~= plr or gamePassId ~= id then return end
	if wasPurchased then
		checarPosse()
		local StarterGui = game:GetService("StarterGui")
		pcall(function()
			StarterGui:SetCore("SendNotification", {
				Title = "Compra concluída",
				Text = "O benefício é aplicado ao renascer ou reentrar no servidor."
			})
		end)
	end
end)