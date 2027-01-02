# Tests

Plain Lua, no dependencies. Run from the repository root with any Lua 5.1+ interpreter
(`lua`, `luajit`, or `texlua` from a TeX install):

    texlua tests/test_state.lua      # the state module on its own (LuaRules/Includes/state.lua)
    texlua tests/test_gameplay.lua   # the real gadgets, against a stub engine
    texlua tests/test_start.lua      # the starting town: homes, folk, jobs, the field
    texlua tests/test_arrivals.lua   # newcomers: what draws them, where they come in, settling
    texlua tests/test_townname.lua   # the town name: made up, chosen, kept in a save
    texlua tests/test_labour.lua     # work allocation: priorities and "fill now"
    texlua tests/test_sites.lua      # composite sites: parts from an anchor, placed by rule
    texlua tests/test_stray_decals.lua  # the ground decals that an engine save brings back, cleared
    texlua tests/test_woodland.lua   # coppices: felling, planting, regrowth, the saw pit, and loading
    texlua tests/test_stations.lua   # folk seen at work in a building: the sawyers, and their saw
    texlua tests/test_tailpole.lua   # the windmill pushed round into the wind, with the real scripts of the mill and the folk
    texlua tests/test_fuel.lua       # fires at home and in the bakehouse, and what the cold does
    texlua tests/test_scripts_synced.lua  # unit scripts call only what the engine gives to synced Lua
    texlua tests/test_bricks.lua     # quarries, clay pits and the ground they are dug in, the press, drying yard and clamp
    texlua tests/test_gui_site_parts.lua  # placing a site's parts from its anchor: the widget's preview
    texlua tests/test_geology.lua    # what is in the ground, made up or from a map's file, and its overlay
    texlua tests/test_porter.lua     # the yard's porter, who keeps it in bricks and timber
    texlua tests/test_cart.lua       # the yard's hand cart, which its porter takes on each errand
    texlua tests/test_saveload.lua   # saving, and making the world again from a save
    texlua tests/test_utilities.lua  # the shared helpers (include must be idempotent)
    texlua tests/test_fields.lua     # gates, posts and field forming, against the stub engine
    texlua tests/test_unitdefs.lua   # the real unitdefs, run through the class system
    texlua tests/test_goods.lua      # the goods definitions
    texlua tests/test_building_mask.lua # who may build on which ground
    texlua tests/test_gate_script.lua # the gate opening and shutting
    texlua tests/test_folk.lua       # what folk wear, and their walk
    texlua tests/test_gfx_carried.lua # what folk are seen to carry
    texlua tests/test_gui_info_panel.lua # the info panel's buttons, and stock in it and the hover tooltip
    texlua tests/test_gui_fields.lua # the field post preview
    texlua tests/test_gfx_fields.lua # the furrow decals
    texlua tests/test_gfx_yard.lua   # the ground under the yard
    texlua tests/test_gfx_sites.lua  # building sites: the outline, pegs and flag, and the ground plate from the first delivery
    texlua tests/test_milestones.lua   # mile markers and the names of towns
    texlua tests/test_fieldshape.lua # field outlines and furrows
    texlua tests/test_roadpaint.lua  # the road speed spike: typemap painting, restore, save
    texlua tests/test_gui_road_tool.lua # the road tool's panel: buttons, the mode it shows, the rml is well formed
    texlua tests/test_roadtool.lua   # the player's road tool: tiers, the curve, the synced gadget's refusals and save, the tool and the drawing

`harness.lua` is a stub of the engine, just enough to load the real gadgets and run them
for thousands of frames: unit IDs are handed out and reused after death, callins fire in
engine order, custom commands go through AllowCommand / CommandFallback. It has no
pathfinding or physics. A pass here means the game logic is consistent; it does not mean
the game works in Recoil: several things have only been found out by trying them (see
`Docs/ROADMAP.md` for what is confirmed). The RmlUi widgets in `LuaUI/` are mostly not
covered: a few tests run one against a stand-in for RmlUi, which shows what it hands to the
document, not how that looks.

## Numbers

The engine's Lua stores numbers as 32-bit floats, and `texlua` as 64-bit. Whole numbers above
16,777,216 (2^24) are not exact in the engine: `256 * 65536 + 1 == 256 * 65536`. Packing two
numbers into one key is the usual way to get there, and these tests can't see it unless they
are run with the engine's own Lua (`rts/lib/lua` in the Recoil source, which can be built
alone with a few stub headers).
