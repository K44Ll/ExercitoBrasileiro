local players = game:GetService("Players")
local plr = players.LocalPlayer
local playergui = plr:WaitForChild("PlayerGui")
local radioGUI = playergui:WaitForChild("RadioGUI")
local guiRadio = radioGUI:WaitForChild("GUI_RADIO")

local gamepass = plr:WaitForChild("Radio", 5) or plr:FindFirstChild("Radio")
local OnMobile = plr:WaitForChild("PlayerScripts"):WaitForChild("Data"):WaitForChild("OnMobile", 5)
local isMobile = OnMobile and OnMobile.Value or false

if _G.RadioIcon then
	pcall(function() _G.RadioIcon:destroy() end)
	_G.RadioIcon = nil
end

if isMobile then
	-- Mantém a proporção exata original de 320x480 centralizada no mobile para não cortar os botões do rádio
	guiRadio.Size = UDim2.new(0, 320, 0, 480)
	guiRadio.Position = UDim2.new(0.5, 0, 0.5, 0)
	guiRadio.AnchorPoint = Vector2.new(0.5, 0.5)
end

local function updateVisibility()
	local hasPass = gamepass and gamepass.Value or false
	if isMobile then
		script.Parent.Visible = false -- Esconde o botão físico original
		if hasPass then
			if not _G.RadioIcon then
				local Icon = require(game.Workspace.TopbarPlus.Icon)
				local topbarIcon = Icon.new()
					:setLabel("📻 Rádio")
					:setOrder(3)
				_G.RadioIcon = topbarIcon
				
				topbarIcon.selected:Connect(function()
					guiRadio.Visible = true
				end)
				topbarIcon.deselected:Connect(function()
					guiRadio.Visible = false
				end)
				
				-- Fecha o ícone se o rádio for fechado por outro meio
				guiRadio:GetPropertyChangedSignal("Visible"):Connect(function()
					if not guiRadio.Visible and topbarIcon.isSelected then
						topbarIcon:deselect()
					end
				end)
			end
			_G.RadioIcon:setEnabled(true)
		else
			if _G.RadioIcon then
				_G.RadioIcon:setEnabled(false)
			end
		end
	else
		script.Parent.Visible = hasPass
	end
end

if gamepass then
	gamepass.Changed:Connect(updateVisibility)
end

updateVisibility()

script.Parent.MouseButton1Click:Connect(function()
	guiRadio.Visible = not guiRadio.Visible
end)
