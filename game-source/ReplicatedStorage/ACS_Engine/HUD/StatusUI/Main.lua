repeat
	wait()
until game.Players.LocalPlayer.Character

local Engine = game.ReplicatedStorage:WaitForChild("ACS_Engine")
local ACS_WS = workspace:WaitForChild("ACS_WorkSpace")
local Evt = Engine:WaitForChild("Events")
local ServerConfig = require(Engine.GameRules:WaitForChild("Config"))
local TS = game:GetService('TweenService')
local UserInputService = game:GetService("UserInputService")
local Camera = workspace.CurrentCamera
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local Char = player.Character
local Human = Char.Humanoid
local interactionmouse = script.Parent.InteractionMouse
local TextoOmbro = script.Parent.OmbroTexto

local RS = game:GetService("ReplicatedStorage")

local Target = nil
local TratarAtivo = false 
local TratarCheck = false

local InteragirAtivo = false 
local InteragirCheck = false

local EquipeAtivo = false 

local Arrastando = false

local Yeet = false
local GUI = script.Parent 
local Sis = nil -- Medic_Sys removed

local MobileUI = GUI:WaitForChild("MobileUI")
local mouse = player:GetMouse()
mouse.TargetFilter = workspace.CurrentCamera
local IgnoreList = {Camera,Char}

local ACS_Storage = workspace:WaitForChild("ACS_WorkSpace")
function ResetGui()
	TratarAtivo = false 
	TratarCheck = false

	InteragirAtivo = false 
	InteragirCheck = false

	EquipeAtivo = false

	--Arrastando = false

	GUI.InteractionMenu.Tratar.SeTratar.Visible 	= false
	GUI.InteractionMenu.Tratar.OutroTratar.Visible 	= false

	GUI.InteractionMenu.Interagir.Liberar.Visible 	= false
	GUI.InteractionMenu.Interagir.SeRender.Visible 	= false
	GUI.InteractionMenu.Interagir.Revistar.Visible 	= false

	GUI.InteractionMenu.Equipes.Sair.Visible 		= false
	GUI.InteractionMenu.Equipes.Vermelho.Visible 	= false
	GUI.InteractionMenu.Equipes.Verde.Visible 		= false
	GUI.InteractionMenu.Equipes.Azul.Visible 		= false
	GUI.InteractionMenu.Equipes.Amarelo.Visible 	= false
end

local function InteractionMenuButton()
	Yeet = not Yeet
	if Yeet then
		-- Medic_Sys removed
		if UserInputService.MouseIconEnabled == false then
			interactionmouse.Icon.Visible = true
		end
		GUI.InteractionMenu.FLM.Modal = true
		script.Parent.InteractionMenu.Visible = true
		script.Parent.InteractionMenu.Tratar.Visible = false
	else
		interactionmouse.Icon.Visible = false
		GUI.InteractionMenu.FLM.Modal = false
		script.Parent.InteractionMenu.Visible = false

		ResetGui()

		-- Sis removed (Medic_Sys)
		Char.ACS_Client.Variaveis.PlayerSelecionado.Value = nil
	end
end

local mobileAlt = MobileUI:FindFirstChild("ALT")
if mobileAlt then
	mobileAlt.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			InteractionMenuButton()
		end
	end)
end
-- Medic button removed

-- Menu de interacao: LeftAlt (teclado) ou Y (gamepad) via ContextActionService.
-- Y nao esta em nenhum bind do ACS no gamepad; LeftAlt tambem nao (o ACS usa G, B, R, T, H, J, V, M, X, C, N, Z, Ctrl, R2, L2, ButtonB).
local ContextActionService = game:GetService("ContextActionService")
local function handleInteractionMenu(_, inputState)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	InteractionMenuButton()
	return Enum.ContextActionResult.Sink
end
ContextActionService:BindAction("EB_InteractionMenu", handleInteractionMenu, false, ServerConfig.InteractionMenuKey, Enum.KeyCode.ButtonY)

GUI.InteractionMenu.Fechar.Activated:connect(function()
	Yeet = false
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false
	Arrastando = false

	ResetGui()
	Char.ACS_Client.Variaveis.PlayerSelecionado.Value = nil
	-- Sis removed (Medic_Sys)
end)

-- Navegacao por gamepad no menu de interacao: anel de foco, ordem visual e B para fechar
local UINavigation = require(RS:WaitForChild("UINavigation"))
UINavigation.attach(GUI.InteractionMenu, {
	onClose = function()
		Yeet = false
		interactionmouse.Icon.Visible = false
		GUI.InteractionMenu.FLM.Modal = false
		GUI.InteractionMenu.Visible = false
		Arrastando = false
		ResetGui()
		Char.ACS_Client.Variaveis.PlayerSelecionado.Value = nil
	end,
})

GUI.InteractionMenu.Equipes:WaitForChild('Amarelo').Activated:connect(function()
	local SquadName = "Delta"
	local SquadColor = Color3.fromRGB(245, 205, 48)
	Evt.Squad:FireServer(SquadName,SquadColor)
end)

GUI.InteractionMenu.Equipes:WaitForChild('Azul').Activated:connect(function()
	local SquadName = "Charlie"
	local SquadColor = Color3.fromRGB(0, 143, 156)
	Evt.Squad:FireServer(SquadName,SquadColor)
end)

GUI.InteractionMenu.Equipes:WaitForChild('Verde').Activated:connect(function()
	local SquadName = "Bravo"
	local SquadColor = Color3.fromRGB(75, 151, 75)
	Evt.Squad:FireServer(SquadName,SquadColor)
end)

GUI.InteractionMenu.Equipes:WaitForChild('Vermelho').Activated:connect(function()
	local SquadName = "Alpha"
	local SquadColor = Color3.fromRGB(255, 89, 89)
	Evt.Squad:FireServer(SquadName,SquadColor)
end)

GUI.InteractionMenu.Equipes:WaitForChild('Sair').Activated:connect(function()
	local SquadName = ""
	local SquadColor = Color3.fromRGB(255, 255, 255)
	Evt.Squad:FireServer(SquadName,SquadColor)
end)

GUI.InteractionMenu.Equipes:WaitForChild('Botao').Activated:connect(function()
	ResetGui()
	EquipeAtivo = not EquipeAtivo
	if EquipeAtivo then
		GUI.InteractionMenu.Equipes.Sair.Visible = true
		GUI.InteractionMenu.Equipes.Vermelho.Visible = true
		GUI.InteractionMenu.Equipes.Verde.Visible = true
		GUI.InteractionMenu.Equipes.Azul.Visible = true
		GUI.InteractionMenu.Equipes.Amarelo.Visible = true
		InteragirCheck = true
	else
		GUI.InteractionMenu.Equipes.Sair.Visible = false
		GUI.InteractionMenu.Equipes.Vermelho.Visible = false
		GUI.InteractionMenu.Equipes.Verde.Visible = false
		GUI.InteractionMenu.Equipes.Azul.Visible = false
		GUI.InteractionMenu.Equipes.Amarelo.Visible = false
		InteragirCheck = false
	end
end)

GUI.InteractionMenu.Arrastar:WaitForChild('Botao').Activated:connect(function()
	ResetGui()
	if Arrastando then
		Evt.Drag:FireServer(nil)
		Arrastando = false
	else
		Evt.Drag:FireServer(Target)
		Arrastando = true
	end
end)

GUI.InteractionMenu.Interagir:WaitForChild('SeRender').Activated:connect(function()
	Evt.Surrender:FireServer(nil)
	Yeet = false
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false
	Arrastando = false

	ResetGui()

end)

GUI.InteractionMenu.Interagir:WaitForChild('Liberar').Activated:connect(function()
	Evt.Surrender:FireServer(Target)
end)

GUI.InteractionMenu.Interagir:WaitForChild('Botao').Activated:connect(function()
	ResetGui()
	InteragirAtivo = not InteragirAtivo
	if InteragirAtivo then
		GUI.InteractionMenu.Interagir.SeRender.Visible = true
		InteragirCheck = true
	else
		GUI.InteractionMenu.Interagir.SeRender.Visible = false
		InteragirCheck = false
	end
end)

GUI.InteractionMenu.Tratar:WaitForChild('Botao').Activated:connect(function()
	ResetGui()
	TratarAtivo = not TratarAtivo
	if TratarAtivo then
		GUI.InteractionMenu.Tratar.SeTratar.Visible = true
		TratarCheck = true
	else
		GUI.InteractionMenu.Tratar.SeTratar.Visible = false
		TratarCheck = false
	end
end)

GUI.InteractionMenu.Tratar:WaitForChild('SeTratar').Activated:connect(function()
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false

	ResetGui()
	Char.ACS_Client.Variaveis.PlayerSelecionado.Value = nil
	Human:UnequipTools()
	-- Sis removed (Medic_Sys)
end)

GUI.InteractionMenu.Tratar:WaitForChild('OutroTratar').Activated:connect(function()
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false

	ResetGui()

	Char.ACS_Client.Variaveis.PlayerSelecionado.Value = Target
	Human:UnequipTools()
	-- Sis removed (Medic_Sys)
end)

GUI.InteractionMenu.Ombro:WaitForChild('Botao').Activated:connect(function()
	ResetGui()

	--Evt.Ombro:FireServer(Target)
	Yeet = false
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false
end)



GUI.InteractionMenu.Rappel:WaitForChild('Botao').Activated:Connect(function()
	if not Evt:FindFirstChild("Rappel") then
		warn("ACS: remote Rappel ausente; botão de rappel desativado.")
		return
	end
	ResetGui()
	Yeet = false
	interactionmouse.Icon.Visible = false
	GUI.InteractionMenu.FLM.Modal = false
	script.Parent.InteractionMenu.Visible = false

	if Char.ACS_Client.Stances.Rappeling.Value == false then
		local Raio = Ray.new(Camera.CFrame.Position, Camera.CFrame.LookVector * 12)
		local Hit, Pos = workspace:FindPartOnRayWithIgnoreList(Raio, IgnoreList, false, true)

		if player.Character ~= nil and Char.Humanoid.Health > 0 then
			Evt.Rappel.PlaceEvent:FireServer(Pos,Hit)
			Char.ACS_Client.Stances.Rappeling.Value = true
			GUI.InteractionMenu.Rappel.Botao.Text = "Cut Rappel"
		end
	else
		if player.Character ~= nil and Char.Humanoid.Health > 0 then
			Evt.Rappel.CutEvent:FireServer()
			Char.ACS_Client.Stances.Rappeling.Value = false
			GUI.InteractionMenu.Rappel.Botao.Text = "Attach Rappel"
		end
	end
end)


local function Human(Part)
	if not Part or not Part.Parent then return false, nil end
	local Hum = Part.Parent:FindFirstChildOfClass("Humanoid") or (Part.Parent.Parent and Part.Parent.Parent:FindFirstChildOfClass("Humanoid"))
	return Hum ~= nil, Hum
end

local hasRappel = Evt:FindFirstChild("Rappel") ~= nil

game:GetService("RunService").RenderStepped:Connect(function()




	if mouse.Target then
		if (player.Character:FindFirstChild("HumanoidRootPart")) and (player.Character.HumanoidRootPart.Position - mouse.Target.Position).magnitude <= 100 then
			if game.Players:FindFirstChild(mouse.Target.Parent.Name) or game.Players:FindFirstChild(mouse.Target.Parent.Parent.Name) then
				local playera = game.Players:FindFirstChild(mouse.Target.Parent.Name)
				if playera == nil then
					playera = game.Players:FindFirstChild(mouse.Target.Parent.Parent.Name)
				end
				if playera.Team == player.Team then
					interactionmouse.Fundo.Visible = true
					interactionmouse.Fundo.Username.Text = playera.Name
				else
					interactionmouse.Fundo.Visible = false
				end
			else
				interactionmouse.Fundo.Visible = false
			end
		else
			interactionmouse.Fundo.Visible = false
		end
	else
		interactionmouse.Fundo.Visible = false
	end

	if Yeet then

		local Raio = Ray.new(Camera.CFrame.Position, Camera.CFrame.LookVector * 6)
		local Hit, Pos = workspace:FindPartOnRayWithIgnoreList(Raio, IgnoreList, false, true)

		if not Arrastando then
			GUI.InteractionMenu.Arrastar.Botao.Text = "Drag"
		else
			GUI.InteractionMenu.Arrastar.Botao.Text = "Release"
		end

		if Hit then
			local FoundHuman,VitimaHuman = Human(Hit)
			if FoundHuman == true and VitimaHuman.Health > 0 and game.Players:GetPlayerFromCharacter(VitimaHuman.Parent) then
				GUI.InteractionMenu.Ombro.Visible = false -- QA-03: acao removida (Evt.Ombro comentado)
				Target = game.Players:GetPlayerFromCharacter(VitimaHuman.Parent)
				if TratarCheck then
					GUI.InteractionMenu.Tratar.OutroTratar.Visible = true
					GUI.InteractionMenu.Tratar.OutroTratar.TextLabel.Text = VitimaHuman.Parent.Name
				end
				if InteragirCheck and VitimaHuman.Parent.ACS_Client:GetAttribute("Surrender") then
					GUI.InteractionMenu.Interagir.Liberar.Visible = true
					GUI.InteractionMenu.Interagir.Revistar.Visible = true
				end
				if VitimaHuman.Parent.ACS_Client:GetAttribute("Collapsed") or VitimaHuman.Parent.ACS_Client.Stances.Algemado.Value == true and not Arrastando then
					GUI.InteractionMenu.Arrastar.Visible = true
				end
			else
				GUI.InteractionMenu.Tratar.OutroTratar.Visible = false
				GUI.InteractionMenu.Ombro.Visible = false
				GUI.InteractionMenu.Interagir.Liberar.Visible = false
				GUI.InteractionMenu.Interagir.Revistar.Visible = false
				if not Arrastando then
					GUI.InteractionMenu.Arrastar.Visible = false
				end
				Target = nil
			end
		else
			GUI.InteractionMenu.Tratar.OutroTratar.Visible = false
			GUI.InteractionMenu.Ombro.Visible = false
			GUI.InteractionMenu.Interagir.Liberar.Visible = false
			GUI.InteractionMenu.Interagir.Revistar.Visible = false
			if not Arrastando then
				GUI.InteractionMenu.Arrastar.Visible = false
			end
			Target = nil
		end
	end

	if Yeet and hasRappel and (Char.ACS_Client.Stances.Can_Rappel.Value == true or Char.ACS_Client.Stances.Rappeling.Value == true) then

		if Char.ACS_Client.Stances.Rappeling.Value == true then
			GUI.InteractionMenu.Rappel.Visible = true
		else
			local Raio = Ray.new(Camera.CFrame.Position, Camera.CFrame.LookVector * 12)
			local Hit, Pos = workspace:FindPartOnRayWithIgnoreList(Raio, IgnoreList, false, true)

			if Hit then
				GUI.InteractionMenu.Rappel.Visible = true
			else
				GUI.InteractionMenu.Rappel.Visible = false	
			end
		end
	else
		GUI.InteractionMenu.Rappel.Visible = false	
	end

end)

local function onMouseMove()
	local positionX = mouse.X
	local positionY = mouse.Y
	interactionmouse.Position =UDim2.new(0,positionX,0,positionY)
end
mouse.Move:Connect(onMouseMove)

--[[Evt.Ombro.OnClientEvent:Connect(function(Nome)
	TextoOmbro.Text = Nome .." tapped your shoulder!"
	TextoOmbro.TextTransparency = 0
	TextoOmbro.TextStrokeTransparency = 0
	TS:Create(TextoOmbro, TweenInfo.new(5), {TextTransparency = 1,TextStrokeTransparency = 1} ):Play()
end)]]