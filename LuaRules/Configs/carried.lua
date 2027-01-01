-- How folk hold things. For each goods, or tool:
--   at      the piece of their model it is drawn at: rshoulder, lshoulder, rhand, lhand, carry or back
--   pose    how they hold their arms (`hold` in folk_walk.lua), or for a tool, how they use it (`work` or `push` there)
--   models  shapes from carried_models.lua (made by Tools/art/carried/build.py)
--   cart    they push it: one of carts.lua, drawn on the ground before them with its wheel turning, and models are what is in it
--   beside  one that stands on its legs beside them while they work
--   each    a shape for each one they have as well: loaf_1, loaf_2... up to however many there are
-- Goods without an entry can be carried, but are not seen.
return {
	stone = { at = "carry", pose = "arms", models = { "stone" } },
	bricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	formedbricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	driedbricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	clay = { at = "ground", cart = "barrow", pose = "barrow", models = { "clayheap" } },
	timber = { at = "rshoulder", pose = "shoulder", models = { "planks" } },
	logs = { at = "rshoulder", pose = "shoulder", models = { "log" } },
	firewood = { at = "rshoulder", pose = "shoulder", models = { "faggot" } },
	flour = { at = "rshoulder", pose = "sack", models = { "sack" } },
	wheat = { at = "carry", pose = "arms", models = { "sheaf" } },
	bread = { at = "carry", pose = "arms", models = { "basket" }, each = "loaf" },

	-- tools, and work that needs none: see Worker.Use in manager_workers.lua
	hammer = { at = "rhand", pose = "hammer", models = { "hammer" } }, -- building
	scythe = { at = "carry", pose = "scythe", models = { "scythe" } }, -- the harvest
	seedlip = { at = "carry", pose = "sow", models = { "seedlip" } }, -- sowing
	axe = { at = "carry", pose = "axe", models = { "axe" } }, -- felling
	planting = { at = "carry", pose = "plant", models = {} }, -- a young tree, by hand
	digging = { at = "carry", pose = "dig", models = { "spade" }, beside = "barrow" }, -- clay
	barrow = { at = "ground", cart = "barrow", pose = "barrow", models = { "barrowspade" } }, -- on the way to dig it
	picking = { at = "carry", pose = "pick", models = { "pick" }, beside = "barrow" }, -- stone
	barrowpick = { at = "ground", cart = "barrow", pose = "barrow", models = { "barrowpick" } }, -- on the way to it
	barrow_stone = { at = "ground", cart = "barrow", pose = "barrow", models = { "barrowstone" } }, -- and on the way back (Worker.barrow)
	-- the yard porter's: he has it there and back, whatever the goods (Worker.cart). loads: for each goods, the shapes for each
	-- one there is, cart_bricks_1, cart_bricks_2... Any others are in it, but are not seen
	handcart = { at = "ground", cart = "handcart", pose = "cart", models = {}, loads = { stone = "cart_stone", bricks = "cart_bricks", timber = "cart_timber" } },
	-- at a station (production_stations.lua): what they work with is part of the building
	saw = { at = "carry", pose = "saw", models = {} }, -- on top of the baulk
	pit = { at = "carry", pose = "pit", models = {} }, -- and under it
	mould = { at = "carry", pose = "mould", models = {} }, -- bricks, at the bench
	lever = { at = "carry", pose = "lever", models = {} }, -- of the brick press
	push_west = { at = "carry", pose = "push_west", models = {} }, -- the windmill's tail, with the mill on their left, and the pug mill's beam
	push_east = { at = "carry", pose = "push_east", models = {} }, -- and on their right
}
