local Theme = {
	Colors = {
		Background = Color3.fromRGB(12, 17, 14),
		Surface = Color3.fromRGB(21, 29, 24),
		SurfaceRaised = Color3.fromRGB(29, 40, 33),
		Accent = Color3.fromRGB(84, 169, 101),
		AccentStrong = Color3.fromRGB(112, 207, 130),
		AccentDim = Color3.fromRGB(45, 105, 60),
		Text = Color3.fromRGB(238, 244, 239),
		TextMuted = Color3.fromRGB(157, 173, 162),
		Border = Color3.fromRGB(49, 70, 57),
		Danger = Color3.fromRGB(198, 69, 69),
		Warning = Color3.fromRGB(211, 169, 75),
		Success = Color3.fromRGB(70, 181, 104),
	},
	Fonts = {
		Regular = Enum.Font.Gotham,
		Medium = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
		Heavy = Enum.Font.GothamBlack,
	},
	Radius = {
		Panel = 8,
		Control = 8,
		Small = 6,
	},
	Spacing = {
		TouchTarget = 44,
		ScreenMargin = 12,
	},
	Breakpoints = {
		SmallWidth = 900,
		ShortHeight = 500,
	},
}

return table.freeze(Theme)
