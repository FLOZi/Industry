-- How folk hold things. For each goods, or tool:
--   at      the piece of their model it is drawn at: rshoulder, lshoulder, rhand, lhand, carry or back
--   pose    how they hold their arms (`hold` in folk_walk.lua), or for a tool, how they use it (`work` or `push` there)
--   models  shapes from carried_models.lua (made by Tools/art/carried/build.py)
--   each    a shape for each one they have as well: loaf_1, loaf_2... up to however many there are
-- Goods without an entry can be carried, but are not seen.
return {
	stone = { at = "carry", pose = "arms", models = { "stone" } },
	bricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	formedbricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	driedbricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	clay = { at = "rshoulder", pose = "sack", models = { "sack" } }, -- (until there is a barrow)
	timber = { at = "rshoulder", pose = "shoulder", models = { "planks" } },
	logs = { at = "rshoulder", pose = "shoulder", models = { "log" } },
	firewood = { at = "rshoulder", pose = "shoulder", models = { "faggot" } },
	flour = { at = "rshoulder", pose = "sack", models = { "sack" } },
	wheat = { at = "carry", pose = "arms", models = { "sheaf" } },
	bread = { at = "carry", pose = "arms", models = { "basket" }, each = "loaf" },

	-- tools, and work that needs none: see Worker.Use in manager_workers.lua
	hammer = { at = "rhand", pose = "hammer", models = { "hammer" } }, -- building, and quarrying
	scythe = { at = "carry", pose = "scythe", models = { "scythe" } }, -- the harvest
	seedlip = { at = "carry", pose = "sow", models = { "seedlip" } }, -- sowing
	axe = { at = "carry", pose = "axe", models = { "axe" } }, -- felling
	planting = { at = "carry", pose = "plant", models = {} }, -- a young tree, by hand
	digging = { at = "carry", pose = "plant", models = {} }, -- (until there is a spade)
	-- at a station (production_stations.lua): what they work with is part of the building
	saw = { at = "carry", pose = "saw", models = {} }, -- on top of the baulk
	pit = { at = "carry", pose = "pit", models = {} }, -- and under it
	mould = { at = "carry", pose = "mould", models = {} }, -- bricks, at the bench
	lever = { at = "carry", pose = "lever", models = {} }, -- of the brick press
	push_west = { at = "carry", pose = "push_west", models = {} }, -- the windmill's tail, with the mill on their left, and the pug mill's beam
	push_east = { at = "carry", pose = "push_east", models = {} }, -- and on their right
}
