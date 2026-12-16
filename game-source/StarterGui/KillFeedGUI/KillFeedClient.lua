local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local KillFeedEvent = ReplicatedStorage:WaitForChild("Eventos"):WaitForChild("KillFeedEvent")

local listFrame = script.Parent:WaitForChild("ListFrame")

KillFeedEvent.OnClientEvent:Connect(function(richTextMsg)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 34)
	lbl.BackgroundTransparency = 0.12
	lbl.BackgroundColor3 = Color3.fromRGB(21, 29, 24)
	lbl.RichText = true
	lbl.Text = richTextMsg
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 14
	lbl.TextColor3 = Color3.fromRGB(238, 244, 239)
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.TextXAlignment = Enum.TextXAlignment.Right
	
	-- Padding
	local padding = Instance.new("UIPadding")
	padding.PaddingRight = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 10)
	padding.Parent = lbl
	
	-- Corner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = lbl
	
	lbl.Parent = listFrame
	
	-- Fade out and destroy after 6 seconds
	task.delay(6, function()
		if not lbl.Parent then return end
		local tween = TweenService:Create(lbl, TweenInfo.new(1), {TextTransparency = 1, BackgroundTransparency = 1})
		tween:Play()
		tween.Completed:Connect(function()
			lbl:Destroy()
		end)
	end)
end)
