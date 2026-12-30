-- Smoke from the hearth of a home: one thin puff at a time (Scripts/Cottage.lua). Much less than from the bakehouse's
-- oven (chimney_smoke.lua), as there will be streets of these. Pale, as wood smoke is: that of coal should be darker.
return {
	["hearth_smoke"] = {
		puff = {
			class = "CSmokeProjectile",
			count = 1,
			air = true,
			ground = true,
			water = true,
			properties = {
				ageSpeed = "0.0075 r0.0025", -- of its life a frame: 3 to 4 and a half seconds
				color = "0.5 r0.12", -- grey: 0 is black, 1 white
				size = 0.6,
				startSize = 1.1, -- half of its width: a pot is 2 wide
				sizeExpansion = "0.022 r0.012", -- a frame
				pos = "-0.3 r0.6, 0, -0.3 r0.6",
				speed = "-0.02 r0.04, 0.26 r0.12, -0.02 r0.04",
			},
		},
	},
}
