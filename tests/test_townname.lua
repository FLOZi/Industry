-- The town's name: made up, shown, chosen by the player, kept in a save.
-- From the repo root:  texlua tests/test_townname.lua
local H = dofile("tests/harness.lua")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

local function started(steps)
	local w = H.New({ start = "yard" })
	w.Start()
	w.Step(steps or 100)
	return w, w.G.GG.State
end
local function send(w, msg)
	for _, g in ipairs(w.gadgets) do
		if g.gadget.RecvLuaMsg and g.gadget:RecvLuaMsg(msg, 0) then return true end
	end
	return false
end
-- the last thing the UI was told: name, named
local function told(w)
	local last
	for _, m in ipairs(w.unsynced) do if m[1] == "SetTownNameEvent" then last = m end end
	return last and last[2], last and last[3]
end
local function markerText(w, State)
	local text
	State.ForEach(function(o) if o.type == "milestone" then text = w.units[o.unitID].rulesParams.milestone end end)
	return text
end

test("a new game: the made-up name goes to the UI, not yet chosen", function()
	local w = started()
	local name, named = told(w)
	truthy(name and name ~= "", "told the name")
	eq(name, w.G.GG.Milestones.Place())
	eq(named, false)
end)

test("another made-up name: different, on the marker, the neighbours left alone", function()
	local w, State = started()
	local before = w.G.GG.Milestones.Place()
	local neighbours
	State.ForEach(function(o) if o.type == "milestone" then neighbours = o.left[1].name .. o.right[2].name end end)
	for _ = 1, 5 do
		local was = w.G.GG.Milestones.Place()
		truthy(send(w, "indtown reroll"))
		local name, named = told(w)
		truthy(name ~= was, "a different one")
		eq(name, w.G.GG.Milestones.Place()); eq(named, false)
		truthy(markerText(w, State):find("^" .. name .. "|"), "written on the marker")
	end
	State.ForEach(function(o) if o.type == "milestone" then eq(o.left[1].name .. o.right[2].name, neighbours) end end)
end)

test("choosing a name: tidied up, kept, on the marker, and asked for no more", function()
	local w, State = started()
	truthy(send(w, "indtown done   Wake   field!! "))
	local name, named = told(w)
	eq(name, "Wake field"); eq(named, true)
	eq(w.G.GG.Milestones.Place(), "Wake field")
	eq(State.Town().name, "Wake field")
	truthy(markerText(w, State):find("^Wake field|"))
	send(w, "indtown reroll")
	eq(w.G.GG.Milestones.Place(), "Wake field", "no more made-up names once it is chosen")
end)

test("nothing usable, or too long: refused or cut short", function()
	local w = started()
	local before = w.G.GG.Milestones.Place()
	send(w, "indtown done !!! ---")
	eq(w.G.GG.Milestones.Place(), before)
	eq(select(2, told(w)), false, "still to be chosen")
	send(w, "indtown done " .. string.rep("abcde ", 10))
	eq(#w.G.GG.Milestones.Place() <= 20, true)
end)

test("chosen before there is a marker: written on it when it stands", function()
	local w = H.New({ start = "yard" })
	w.Start()
	truthy(send(w, "indtown done Pudsey"))
	w.Step(200)
	eq(w.G.GG.Milestones.Place(), "Pudsey")
	eq(told(w), "Pudsey")
end)

test("a saved game keeps the name and the UI is not asked again", function()
	local w, State = started()
	send(w, "indtown done Batley")
	local text = w.G.GG.SaveLoad.Capture()
	send(w, "indtown done Morley")
	truthy(w.G.GG.SaveLoad.Restore(text))
	w.Step(400)
	local name, named = told(w)
	eq(name, "Batley"); eq(named, true)
	eq(w.G.GG.Milestones.Place(), "Batley")
end)

test("a save from before there were names to choose does not ask", function()
	local w, State = started()
	State.Town().named = nil -- as an old save has it
	w.Step(400)
	eq(select(2, told(w)), true)
end)

print(("townname: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
