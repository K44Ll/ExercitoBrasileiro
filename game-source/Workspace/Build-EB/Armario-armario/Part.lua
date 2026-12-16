local part = script.Parent

---------------------------------------------------
-- BILLBOARD GUI
---------------------------------------------------

local UI = Instance.new("BillboardGui")

UI.Name = "ArmarioUI"

UI.Parent = part

UI.Size = UDim2.new(0, 220, 0, 70)

UI.StudsOffset = Vector3.new(0, 3, 0)

UI.AlwaysOnTop = true

UI.MaxDistance = 20

---------------------------------------------------
-- FRAME
---------------------------------------------------

local frame = Instance.new("Frame")

frame.Parent = UI

frame.Size = UDim2.new(1, 0, 1, 0)

frame.BackgroundColor3 = Color3.fromRGB(12, 17, 14)

frame.BackgroundTransparency = 0.15

frame.BorderSizePixel = 0

---------------------------------------------------
-- CORNER
---------------------------------------------------

local corner = Instance.new("UICorner")

corner.Parent = frame

corner.CornerRadius = UDim.new(0, 8)

---------------------------------------------------
-- STROKE
---------------------------------------------------

local stroke = Instance.new("UIStroke")

stroke.Parent = frame

stroke.Thickness = 2

stroke.Color = Color3.fromRGB(49, 70, 57)

stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

---------------------------------------------------
-- GRADIENT
---------------------------------------------------

local gradient = Instance.new("UIGradient")

gradient.Parent = frame

gradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(21, 29, 24)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 17, 14))
})

gradient.Rotation = 90
gradient.Enabled = false

---------------------------------------------------
-- TITLE
---------------------------------------------------

local text = Instance.new("TextLabel")

text.Parent = frame

text.BackgroundTransparency = 1

text.Size = UDim2.new(1, -20, 1, 0)

text.Position = UDim2.new(0, 10, 0, 0)

text.Font = Enum.Font.GothamBlack

text.TextScaled = true

text.TextColor3 = Color3.fromRGB(238, 244, 239)

text.RichText = true

text.Text = "<b>ARMÁRIO</b>"

---------------------------------------------------
-- SUBTEXT
---------------------------------------------------

local sub = Instance.new("TextLabel")

sub.Parent = frame

sub.BackgroundTransparency = 1

sub.Size = UDim2.new(1, -20, 0, 18)

sub.Position = UDim2.new(0, 10, 1, -22)

sub.Font = Enum.Font.Gotham

sub.TextScaled = true

sub.TextColor3 = Color3.fromRGB(157, 173, 162)

sub.Text = "Interaja para acessar"

---------------------------------------------------
-- CONTORNO FIXO PARA EVITAR ATUALIZACOES CONSTANTES NO SERVIDOR
stroke.Transparency = 0.15
