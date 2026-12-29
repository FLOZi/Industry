-- Smoke from a chimney: one puff at a time (Scripts/Bakehouse.lua). The engine's own smoke drifts
-- with the wind, further the older it is, so it agrees with the way the windmill faces.
return {
	["chimney_smoke"] = {
		puff = {
			class = "CSmokeProjectile",
			count = 1,
			air = true,
			ground = true,
			water = true,
			properties = {
				ageSpeed = "0.0055 r0.002", -- of its life a frame: 4 to 6 seconds
				color = "0.34 r0.14", -- grey: 0 is black, 1 white
				size = 1.5,
				startSize = 3, -- half of its width: the flue is 6 wide
				sizeExpansion = "0.05 r0.03", -- a frame
				pos = "-0.8 r1.6, 0, -0.8 r1.6",
				speed = "-0.03 r0.06, 0.42 r0.18, -0.03 r0.06",
			},
		},
	},
}
