-- How folk hold things. For each goods, or tool:
--   at      the piece of their model it is drawn at: rshoulder, lshoulder, rhand, lhand, carry or back
--   pose    how they hold their arms: see `hold` in folk_walk.lua
--   models  shapes from carried_models.lua (made by Tools/art/carried/build.py)
--   each    a shape for each one they have as well: loaf_1, loaf_2... up to however many there are
-- Goods without an entry can be carried, but are not seen.
return {
	bricks = { at = "rshoulder", pose = "hod", models = { "hod" } },
	timber = { at = "rshoulder", pose = "shoulder", models = { "planks" } },
	logs = { at = "rshoulder", pose = "shoulder", models = { "log" } },
	flour = { at = "rshoulder", pose = "sack", models = { "sack" } },
	wheat = { at = "carry", pose = "arms", models = { "sheaf" } },
	bread = { at = "carry", pose = "arms", models = { "basket" }, each = "loaf" },
}
