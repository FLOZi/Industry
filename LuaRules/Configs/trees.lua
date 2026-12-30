-- Made by Tools/art/trees/grow.py: change it there. For each kind of tree:
--   trunk   its radius at the ground, full grown
--   height  the same
--   aside   how far from the middle of a stump the next one comes up, in elmos
--   poles   the height of its poles when it is coppiced. None: it does not grow again from the stool
return {
	oak = { trunk = 4.3, height = 92, aside = 9.7, poles = 50 },
	birch = { trunk = 2.3, height = 88, aside = 6.3, poles = 48 },
	ash = { trunk = 3.5, height = 102, aside = 8.3, poles = 58 },
	alder = { trunk = 2.7, height = 74, aside = 7.0, poles = 44 },
	rowan = { trunk = 1.7, height = 52, aside = 5.3, poles = 36 },
	hazel = { trunk = 1.6, height = 40, aside = 5.1, poles = 40 },
	pine = { trunk = 3.4, height = 108, aside = 8.2 },
}
