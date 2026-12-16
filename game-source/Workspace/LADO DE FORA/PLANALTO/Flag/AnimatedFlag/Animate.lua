sp=script.Parent
flag=sp.Flag

waittime=.05

-- Esconde todas as mesh parts uma vez: estado inicial conhecido.
for _,meshpart in pairs(flag:GetChildren()) do
	if meshpart:IsA("MeshPart") then
		meshpart.Transparency=1
	end
end

-- Reexibe uma por vez: so a anterior e reescondida, em vez de reescrever as 16 a cada passo.
local visivel=nil
local function mostrar(nome)
	if visivel then
		visivel.Transparency=1
	end
	visivel=flag[nome]
	visivel.Transparency=0
end

while true do
	task.wait(waittime)
	mostrar("2")
	task.wait(waittime)
	mostrar("3")
	task.wait(waittime)
	mostrar("4")
	task.wait(waittime)
	mostrar("5")
	task.wait(waittime)
	mostrar("6")
	task.wait(waittime)
	mostrar("7")
	task.wait(waittime)
	mostrar("8")
	task.wait(waittime)
	mostrar("9")
	task.wait(waittime)
	mostrar("10")
	task.wait(waittime)
	mostrar("11")
	task.wait(waittime)
	mostrar("12")
	task.wait(waittime)
	mostrar("13")
	task.wait(waittime)
	mostrar("14")
	task.wait(waittime)
	mostrar("15")
	task.wait(waittime)
	mostrar("16")
	task.wait(waittime)
	mostrar("1")
end