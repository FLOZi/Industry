function gadget:GetInfo()
	return {
		name = "Road tool (unsynced half)",
		desc = "Lay footpaths and roads with the mouse, and take them away: /luarules ind_road_tool footpath|road|remove|off. Shows the band before it is laid",
		author = "Industry",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- THE PLAYER ROAD TOOL, unsynced half (stub-tested only: nothing here counts as seen in the engine).
-- The pattern is gui_fields.lua's: an unsynced gadget that takes the mouse while its tool is on, draws a preview, and sends what
-- was decided to the synced side as a LuaRules message (not an order: a custom command with more than one parameter can be
-- dropped). The synced half, cmd_roads.lua, checks EVERYTHING again and lays the road; this half only asks and shows.
--
--   /luarules ind_road_tool footpath|road|remove|off      (no cheat needed: it only turns this tool on and off)
--   /luarules ind_road_list                                the roads laid, in the console
--
--   left click    adds a control point (lay tools), or takes away the road under the cursor, all of it (remove)
--   Backspace     takes the last point back
--   Enter or right click   lays the road (needs 2 points or more)
--   Escape        ends the tool (and throws the line away if it is not laid yet)
--   The tool stays on for the next road until `off`.
--
-- The preview is the band of the curve through the points so far and the cursor: the SAME curve (roadgeom.lua Sample) that is
-- painted and drawn once laid, as wide as the tier says (roadtiers.lua), with the verge of a road shown. Green if the synced side
-- says it could be laid, red if not (with the reason by the cursor and the squares in the way outlined), amber while it is
-- being asked. The question goes to the synced side (`indroad check`), because the building mask, the buildings and the ground
-- are known there; at most ten times a second, and only when the line changed.
--
-- Tells the road panel (a widget): Script.LuaUI.RoadToolModeUI(mode), every time a command or a button has been dealt with.
-- Told by cmd_roads.lua:
--   RoadCheck   playerID, token, ok (0 or 1), reason, squares, trees, bad ("x z x z ...": squares in the way)
--   RoadToolSet playerID, mode   ("footpath", "road", "remove" or "off": what a widget's button asks for by `indroad tool <mode>`)
-- (and gfx_roads.lua keeps GG.RoadView, the roads that are laid, for pointing at one to remove it.)
--------------------------------------------------------------------------------

local Tiers = VFS.Include("LuaRules/Includes/roadtiers.lua", nil, VFS.ZIP)
local Geom = VFS.Include("LuaRules/Includes/roadgeom.lua", nil, VFS.ZIP)
local LIMITS = Tiers.LIMITS

local CHECK_GAP = 0.1 -- seconds between questions to the synced side
local CURSOR_GRID = 8 -- elmos: the cursor is asked about on this grid, so that a still mouse asks nothing
local LIFT = 2        -- elmos above the ground
local SQUARE = 16

local GREEN = { 0.3, 1, 0.3 }
local RED   = { 1, 0.25, 0.2 }
local AMBER = { 1, 0.85, 0.3 }
local ORANGE = { 1, 0.55, 0.1 }
local WHITE = { 1, 1, 1 }
local VERGE_ALPHA, CORE_ALPHA, LINE_ALPHA = 0.22, 0.38, 0.9

local tool            -- nil, or { mode = "footpath" | "road" | "remove", points = { {x, z}, ... } }
local verdict         -- the last answer: { key =, ok =, reason =, squares =, trees =, bad = { {x, z}, ... } }
local asked = { key = nil, token = 0, at = -1 }
local started -- a timer, for the seconds between questions

local function Say(text)
	Spring.Echo("[industry] road tool: " .. text)
end

local function Round(v) return math.floor(v + 0.5) end

local HINT_LAY = "%s: click to add a point (%d so far)  |  Backspace: take the last back  |  Enter or right-click: lay it  |  Esc: start again  |  /luarules ind_road_tool off"
local HINT_REMOVE = "Removing: click a road to take all of it away  |  /luarules ind_road_tool off"

-- The ground under the cursor, in whole elmos, or nil
local function Cursor()
	local mx, my = Spring.GetMouseState()
	local what, pos = Spring.TraceScreenRay(mx, my, true)
	if what ~= "ground" or not pos then return nil end
	return Round(pos[1]), Round(pos[3])
end

local function Tier() return tool and Tiers.BY_NAME[tool.mode] end

-- The line to show: the points placed, and the cursor if it is far enough from the last one
local function Line()
	local line = {}
	for i, p in ipairs(tool.points) do line[i] = p end
	local x, z = Cursor()
	if x then
		x, z = Round(x / CURSOR_GRID) * CURSOR_GRID, Round(z / CURSOR_GRID) * CURSOR_GRID
		local last = line[#line]
		if not last or (last[1] - x) ^ 2 + (last[2] - z) ^ 2 >= LIMITS.minSpacing ^ 2 then line[#line + 1] = { x, z } end
	end
	return line
end

local function Key(line)
	local parts = { tool.mode }
	for _, p in ipairs(line) do parts[#parts + 1] = p[1] .. " " .. p[2] end
	return table.concat(parts, ",")
end

local function Text(line)
	local parts = {}
	for i, p in ipairs(line) do parts[i] = p[1] .. " " .. p[2] end
	return table.concat(parts, " ")
end

-- What can be said without asking: the curve, its length and its tightest bend. nil, reason if it is no road
local function Local(line, tier)
	if #line < LIMITS.minPoints then return nil, nil end
	if #line > LIMITS.maxPoints then return nil, string.format("%d points: the most is %d", #line, LIMITS.maxPoints) end
	local samples = Geom.Sample(line, LIMITS.sampleStep)
	if not samples then return nil, "no such curve" end
	local length = Geom.Length(samples)
	if length > LIMITS.maxLength then return samples, string.format("%.0f elmos long: the most is %d", length, LIMITS.maxLength), length end
	local radius = Geom.MinRadius(samples)
	if radius < tier.minRadius then return samples, string.format("that bend is too tight for a %s (radius %.0f, at least %d)", tier.name, radius, tier.minRadius), length end
	return samples, nil, length
end

-- Drawing --------------------------------------------------------------------------------------------------------------

local function Height(x, z) return math.max(Spring.GetGroundHeight(x, z), 0) + LIFT end

-- One piece of ribbon, across from `t0` to `t1` (0 left edge, 1 right edge), as quads that follow the ground
local function PieceQuads(piece, t0, t1)
	local c = piece.corners
	local n = math.max(math.ceil(piece.length / 16), 1)
	local function At(s, t)
		local lx, lz = c[1] + (c[3] - c[1]) * s, c[2] + (c[4] - c[2]) * s
		local rx, rz = c[7] + (c[5] - c[7]) * s, c[8] + (c[6] - c[8]) * s
		local x, z = lx + (rx - lx) * t, lz + (rz - lz) * t
		gl.Vertex(x, Height(x, z), z)
	end
	for i = 0, n - 1 do
		local s0, s1 = i / n, (i + 1) / n
		At(s0, t0); At(s1, t0); At(s1, t1); At(s0, t1)
	end
end

local function Band(samples, tier, colour)
	local half = tier.width / 2
	local pieces = Geom.Ribbon(Geom.Extend(samples, half), half) -- (with the end caps the painter's band has: see Geom.Extend)
	local verge = tier.verge and tier.verge / tier.width or nil
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	-- the core, and the verge on each side of it (one strip for a footpath: it has none)
	local columns = verge and { { 0, verge, VERGE_ALPHA }, { verge, 1 - verge, CORE_ALPHA }, { 1 - verge, 1, VERGE_ALPHA } } or { { 0, 1, CORE_ALPHA } }
	for _, col in ipairs(columns) do
		gl.Color(colour[1], colour[2], colour[3], col[3])
		gl.BeginEnd(GL.QUADS, function() for _, piece in ipairs(pieces) do PieceQuads(piece, col[1], col[2]) end end)
	end
	-- the edges, and the line between core and verge
	local edges = verge and { 0, verge, 1 - verge, 1 } or { 0, 1 }
	gl.LineWidth(2)
	gl.Color(colour[1], colour[2], colour[3], LINE_ALPHA)
	for _, t in ipairs(edges) do
		gl.BeginEnd(GL.LINE_STRIP, function()
			for i, piece in ipairs(pieces) do
				local c = piece.corners
				local function Vertex(lx, lz, rx, rz)
					local x, z = lx + (rx - lx) * t, lz + (rz - lz) * t
					gl.Vertex(x, Height(x, z), z)
				end
				Vertex(c[1], c[2], c[7], c[8])
				if i == #pieces then Vertex(c[3], c[4], c[5], c[6]) end
			end
		end)
	end
	gl.LineWidth(1)
end

local function Posts(points, colour)
	gl.Color(colour[1], colour[2], colour[3], 1)
	gl.LineWidth(3)
	gl.BeginEnd(GL.LINES, function()
		for _, p in ipairs(points) do
			local y = Height(p[1], p[2])
			gl.Vertex(p[1], y, p[2])
			gl.Vertex(p[1], y + 24, p[2])
		end
	end)
	gl.LineWidth(1)
end

local function Squares(list, colour)
	gl.Color(colour[1], colour[2], colour[3], 0.95)
	gl.LineWidth(2)
	for _, s in ipairs(list) do
		local x1, z1, x2, z2 = s[1] - SQUARE / 2, s[2] - SQUARE / 2, s[1] + SQUARE / 2, s[2] + SQUARE / 2
		gl.BeginEnd(GL.LINE_LOOP, function()
			gl.Vertex(x1, Height(x1, z1), z1); gl.Vertex(x2, Height(x2, z1), z1)
			gl.Vertex(x2, Height(x2, z2), z2); gl.Vertex(x1, Height(x1, z2), z2)
		end)
	end
	gl.LineWidth(1)
end

-- The road laid whose band the point is in (the nearest middle), from gfx_roads.lua's view of them: its id, samples, tier
local function RoadUnder(x, z)
	local view = type(GG) == "table" and GG.RoadView
	if not (view and view.roads) then return nil end
	local best, bestD
	for id, road in pairs(view.roads) do
		local d = math.huge
		for i = 2, #road.samples do
			local a, b = road.samples[i - 1], road.samples[i]
			local dx, dz = b[1] - a[1], b[2] - a[2]
			local len2 = dx * dx + dz * dz
			local t = len2 > 0 and math.max(0, math.min(1, ((x - a[1]) * dx + (z - a[2]) * dz) / len2)) or 0
			d = math.min(d, math.sqrt((x - a[1] - t * dx) ^ 2 + (z - a[2] - t * dz) ^ 2))
		end
		if d <= Tiers.BY_NAME[road.tier].width / 2 and (not best or d < bestD) then best, bestD = id, d end
	end
	return best and view.roads[best], best
end

local drawn = 0 -- (how many times the preview was drawn: the tests)
local function DrawPreview()
	local tier = Tier()
	gl.DepthTest(true)
	gl.DepthMask(false)
	gl.PolygonOffset(-2, -2)
	if tool.mode == "remove" then
		local x, z = Cursor()
		local road = x and RoadUnder(x, z)
		if road then Band(road.samples, Tiers.BY_NAME[road.tier], ORANGE) end
	else
		local line = Line()
		local samples, reason = Local(line, tier)
		if samples then
			-- red if it is no road; else what the synced side last said (of an earlier line, till the answer for this one comes: a line
			-- that grows does not flicker); amber while nothing has been said
			local colour = AMBER
			if reason then
				colour = RED
			elseif verdict then
				colour = verdict.ok and GREEN or RED
			end
			Band(samples, tier, colour)
			if verdict and verdict.key == Key(line) and not verdict.ok and not reason then Squares(verdict.bad or {}, RED) end
		end
		Posts(tool.points, WHITE)
	end
	gl.PolygonOffset(false)
	gl.DepthMask(true)
	gl.DepthTest(true)
	gl.Color(1, 1, 1, 1)
	drawn = drawn + 1
end

local reportedError
function gadget:DrawWorld()
	if not tool then return end
	local ok, err = pcall(DrawPreview)
	if not ok and not reportedError then
		reportedError = true
		Spring.Echo("[industry] road tool: cannot draw the preview: " .. tostring(err))
	end
end

function gadget:DrawScreen()
	if not tool then return end
	local vsx = Spring.GetViewGeometry()
	gl.Color(1, 1, 0.8, 1)
	if tool.mode == "remove" then
		gl.Text(HINT_REMOVE, vsx / 2, 70, 14, "oc")
	else
		gl.Text(string.format(HINT_LAY, Tiers.BY_NAME[tool.mode].label, #tool.points), vsx / 2, 70, 14, "oc")
		local line = Line()
		local _, reason, length = Local(line, Tier())
		local mx, my = Spring.GetMouseState()
		if reason then
			gl.Color(1, 0.4, 0.35, 1)
			gl.Text("Can't lay that: " .. reason, mx + 24, my - 24, 14, "o")
		elseif verdict and verdict.key == Key(line) and not verdict.ok then
			gl.Color(1, 0.4, 0.35, 1)
			gl.Text("Can't lay that here: " .. tostring(verdict.reason), mx + 24, my - 24, 14, "o")
		elseif #line >= 2 and length then
			gl.Color(0.5, 1, 0.5, 1)
			gl.Text(string.format("%.0f elmos%s", length, verdict and verdict.key == Key(line) and (verdict.trees or 0) > 0 and string.format(", %d trees in the way", verdict.trees) or ""), mx + 24, my - 24, 14, "o")
		end
	end
	gl.Color(1, 1, 1, 1)
end

-- Asking ---------------------------------------------------------------------------------------------------------------

function gadget:Update()
	if not tool or tool.mode == "remove" then return end
	local line = Line()
	if #line < LIMITS.minPoints then return end
	local tier = Tier()
	local _, reason = Local(line, tier)
	if reason then return end -- no need to ask: the preview is red already
	local key = Key(line)
	local now = Spring.DiffTimers(Spring.GetTimer(), started)
	if key ~= asked.key and now - asked.at >= CHECK_GAP then
		asked.token = asked.token + 1
		asked.key, asked.at = key, now
		Spring.SendLuaRulesMsg(string.format("indroad check %d %s %s", asked.token, tool.mode, Text(line)))
	end
end

local function OnCheck(_, playerID, token, ok, reason, squares, trees, bad)
	if playerID ~= Spring.GetMyPlayerID() or token ~= asked.token then return end
	local list = {}
	for x, z in (bad or ""):gmatch("(%-?%d+) (%-?%d+)") do list[#list + 1] = { tonumber(x), tonumber(z) } end
	verdict = { key = asked.key, ok = ok == 1, reason = reason, squares = squares, trees = trees, bad = list }
end

-- Input ----------------------------------------------------------------------------------------------------------------

local function Commit()
	if #tool.points < LIMITS.minPoints then
		Say("a road needs at least " .. LIMITS.minPoints .. " points: click to place them")
		return
	end
	Spring.SendLuaRulesMsg(string.format("indroad lay %s %s", tool.mode, Text(tool.points)))
	tool.points = {}
	verdict, asked.key = nil, nil
end

function gadget:MousePress(mx, my, button)
	if not tool then return false end
	local x, z = Cursor()
	if button == 1 then
		if not x then return true end
		if tool.mode == "remove" then
			Spring.SendLuaRulesMsg(string.format("indroad remove %d %d", x, z))
			return true
		end
		local last = tool.points[#tool.points]
		if #tool.points >= LIMITS.maxPoints then
			Say(string.format("that is %d points, the most for one road: press Enter to lay it, then go on from its end", LIMITS.maxPoints))
		elseif last and (last[1] - x) ^ 2 + (last[2] - z) ^ 2 < LIMITS.minSpacing ^ 2 then
			Say("that is too near the last point (at least " .. LIMITS.minSpacing .. " elmos)")
		else
			tool.points[#tool.points + 1] = { x, z }
		end
		return true
	elseif button == 3 and tool.mode ~= "remove" then
		Commit()
		return true
	end
	return false
end

-- Has to be here, though it does nothing: see gui_fields.lua
function gadget:MouseRelease(mx, my, button)
end

local BACKSPACE, RETURN, KP_ENTER, ESCAPE = 8, 13, 271, 27
-- Tells the road panel (gui_road_tool.lua, a widget) which mode the tool is in now: "footpath", "road", "remove" or "off"
local function Report()
	if Script.LuaUI("RoadToolModeUI") then Script.LuaUI.RoadToolModeUI(tool and tool.mode or "off") end
end

function gadget:KeyPress(key, mods, isRepeat)
	if tool and key == ESCAPE then -- Escape ends the tool, in any mode, and throws away a line that is not laid yet
		if not isRepeat then
			tool, verdict, asked.key = nil, nil, nil
			Say("off")
			Report()
		end
		return true
	end
	if not tool or tool.mode == "remove" then return false end
	if key == BACKSPACE and #tool.points > 0 then
		if not isRepeat then table.remove(tool.points) end
		return true
	elseif (key == RETURN or key == KP_ENTER) and #tool.points > 0 then
		if not isRepeat then Commit() end
		return true
	end
	return false
end

-- /luarules ind_road_tool footpath|road|remove|off
local function OnCommand(_, _, words)
	local what = words and words[1] or ""
	if what == "off" or what == "" and tool then
		if tool then Say("off") end
		tool, verdict, asked.key = nil, nil, nil
	elseif what == "remove" then
		tool, verdict, asked.key = { mode = "remove", points = {} }, nil, nil
		Say(HINT_REMOVE)
	elseif Tiers.BY_NAME[what] then
		tool, verdict, asked.key = { mode = what, points = {} }, nil, nil
		Say(string.format(HINT_LAY, Tiers.BY_NAME[what].label, 0))
	else
		Say("usage: /luarules ind_road_tool " .. table.concat(Tiers.NAMES, "|") .. "|remove|off")
	end
	Report()
	return true
end

-- The same, from the synced side (a widget's button sends "indroad tool <mode>"): RoadToolSet playerID, mode
local function OnToolSet(_, playerID, mode)
	if playerID == Spring.GetMyPlayerID() then OnCommand(nil, nil, { mode }) end
end

function gadget:Initialize()
	started = Spring.GetTimer()
	gadgetHandler:AddSyncAction("RoadCheck", OnCheck)
	gadgetHandler:AddSyncAction("RoadToolSet", OnToolSet)
	gadgetHandler:AddChatAction("ind_road_tool", OnCommand, "The player's road tool: footpath, road, remove or off")
	gadgetHandler:AddChatAction("ind_road_list", function() Spring.SendLuaRulesMsg("indroad list") return true end, "Lists the roads laid with the tool")
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("RoadCheck")
	gadgetHandler:RemoveSyncAction("RoadToolSet")
	gadgetHandler:RemoveChatAction("ind_road_tool")
	gadgetHandler:RemoveChatAction("ind_road_list")
end
