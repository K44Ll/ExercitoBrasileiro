local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Fallback (QA-43): se o require falhar (thread sandboxed em harness/plugin) ou o
-- módulo estiver ausente, a Billboard ainda é criada com o tema padrão em vez de
-- derrubar o script inteiro. Valores iguais aos de ReplicatedStorage.UITheme.
local FALLBACK_THEME = {
	Colors = {
		Background = Color3.fromRGB(12, 17, 14),
		Surface = Color3.fromRGB(21, 29, 24),
		Border = Color3.fromRGB(49, 70, 57),
		Text = Color3.fromRGB(238, 244, 239),
		TextMuted = Color3.fromRGB(157, 173, 162),
	},
}

local UITheme = FALLBACK_THEME
local themeModule = ReplicatedStorage:FindFirstChild("UITheme")
if themeModule then
	local ok, loaded = pcall(require, themeModule)
	if ok and type(loaded) == "table" and type(loaded.Colors) == "table" then
		UITheme = loaded
	else
		warn("[Armario] UITheme indisponível; usando tema de fallback:", loaded)
	end
else
	warn("[Armario] UITheme ausente em ReplicatedStorage; usando tema de fallback.")
end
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

frame.BackgroundColor3 = UITheme.Colors.Background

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

stroke.Thickness = 1

stroke.Color = UITheme.Colors.Border

stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

---------------------------------------------------
-- GRADIENT
---------------------------------------------------

local gradient = Instance.new("UIGradient")

gradient.Parent = frame

gradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, UITheme.Colors.Surface),
	ColorSequenceKeypoint.new(1, UITheme.Colors.Background)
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

text.TextScaled = false
text.TextSize = 20

text.TextColor3 = UITheme.Colors.Text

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

sub.TextScaled = false
sub.TextSize = 12

sub.TextColor3 = UITheme.Colors.TextMuted

sub.Text = "Interaja para acessar"

---------------------------------------------------
-- CONTORNO FIXO PARA EVITAR ATUALIZACOES CONSTANTES NO SERVIDOR
stroke.Transparency = 0.15
