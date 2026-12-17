--[[
	UITheme v2 - fonte unica de tokens do sistema de UI do Exercito Brasileiro.

	Contrato de compatibilidade (v1 -> v2):
	  - Nenhum campo da v1 foi removido ou renomeado; os valores da v1 sao os mesmos.
	  - Apenas campos novos foram adicionados.
	  - Consumidores antigos (ex.: StarterPlayerScripts.UIController) continuam funcionando.
	  - Novos consumidores devem ler SEMPRE daqui - nunca hardcodar cor/fonte/raio.

	Organizacao:
	  Colors       - paleta semantica
	  Fonts        - atalhos de fonte da v1 (mantidos)
	  Typography   - familias, papeis e escala de texto
	  Radius       - raios
	  Stroke       - espessuras de borda
	  Spacing      - grade de espacamento (4/8/12/16/24/32)
	  Sizes        - tamanhos de componentes
	  States       - estados de interacao
	  Motion       - duracoes e easing
	  Opacity      - transparencias
	  DisplayOrder - escala de camadas
	  Breakpoints  - larguras de referencia

	Convencao: as tabelas aninhadas sao somente leitura por contrato (o freeze e
	raso por compatibilidade). Mutar UITheme em runtime e proibido.
]]

local Theme = {
	Version = "2.0.0",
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

		-- v2 (aditivos; nao substituem os da v1)
		SurfaceSunken = Color3.fromRGB(17, 23, 19),
		Overlay = Color3.fromRGB(4, 7, 5),
		TextOnAccent = Color3.fromRGB(10, 16, 11),
		Disabled = Color3.fromRGB(96, 108, 99),
		Focus = Color3.fromRGB(112, 207, 130),
		Info = Color3.fromRGB(88, 148, 196),
	},
	Fonts = {
		Regular = Enum.Font.Gotham,
		Medium = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
		Heavy = Enum.Font.GothamBlack,
	},
	Typography = {
		Family = {
			Display = Enum.Font.Michroma,
			Body = Enum.Font.Gotham,
			BodyMedium = Enum.Font.GothamMedium,
			BodyBold = Enum.Font.GothamBold,
		},
		Sizes = {
			Caption = 12,
			Body = 14,
			BodyStrong = 16,
			Subtitle = 18,
			Title = 24,
			Display = 32,
		},
		MinReadable = 10,
		MinInteractive = 14,
	},
	Radius = {
		Panel = 8,
		Control = 8,
		Small = 6,

		-- v2
		Chip = 4,
		Modal = 12,
		Pill = 999,
	},
	Stroke = {
		Thickness = 1,
		Emphasis = 2,
	},
	Spacing = {
		TouchTarget = 44,
		ScreenMargin = 12,

		-- v2: grade de 4 px, ritmo de 8
		XXS = 2,
		XS = 4,
		S = 8,
		M = 12,
		L = 16,
		XL = 24,
		XXL = 32,
		Padding = {
			Panel = 16,
			PanelMobile = 12,
			List = 8,
		},
	},
	Breakpoints = {
		SmallWidth = 900,
		ShortHeight = 500,

		-- v2
		MediumWidth = 1280,
		LargeWidth = 1920,
	},

	-- v2: tamanhos de componentes (Offset; o conteiner e que usa Scale)
	Sizes = {
		Button = {
			Height = 44,
			HeightLarge = 48,
			MinWidth = 88,
			Icon = 44,
		},
		Input = {
			Height = 44,
		},
		Panel = {
			MaxWidth = 720,
			MaxHeight = 520,
		},
		Tooltip = {
			MaxWidth = 280,
		},
		Toast = {
			Width = 320,
			MinHeight = 56,
		},
		Header = 48,
		Icon = {
			Small = 16,
			Medium = 20,
			Large = 24,
		},
	},

	-- v2: estados de interacao (todo controle deve implementar)
	States = {
		Hover = { Lighten = 0.08 },
		Pressed = { Darken = 0.12, Scale = 0.97 },
		Focus = { StrokeWidth = 2 },
		Disabled = { Transparency = 0.5 },
	},

	-- v2: movimento (respeitar GuiService.ReducedMotionEnabled)
	Motion = {
		Fast = 0.12,
		Base = 0.18,
		Slow = 0.28,
		Easing = Enum.EasingStyle.Quad,
		EasingDirection = Enum.EasingDirection.Out,
	},

	-- v2: transparencias
	Opacity = {
		Overlay = 0.5,
		Disabled = 0.5,
		HudIdle = 0.9,
	},

	-- v2: escala de camadas (substitui DisplayOrders ad hoc na Rodada 3)
	DisplayOrder = {
		World = 0,
		Overlay = 5,
		HUD = 10,
		Panel = 20,
		Modal = 30,
		Popup = 40,
		Toast = 50,
		System = 100,
		Cursor = 9999,
	},
}

return table.freeze(Theme)