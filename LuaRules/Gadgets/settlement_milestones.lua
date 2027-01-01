function gadget:GetInfo()
	return {
		name = "Settlement mile markers",
		desc = "Names the town and its neighbours, stands a mile marker where newcomers arrive, and draws the names on it",
		author = "Industry",
		date = "28 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER settlement_arrivals.lua, which says where newcomers come in.
--
-- The names of towns are put together from the two lists in customParams.names of the milestone
-- (Units/Milestones.lua), as those of folk are from theirs. They are made once, when a marker is
-- set up, and saved with it:
--
--   place           the town it stands in, which is ours: the same on every marker
--   left, right     the towns each way, nearest first: { name = "Oulford", quarters = 18 }
--                   (quarters of a mile: 18 is 4 1/2 miles)
--
-- Those are meant to become the places we trade with and can visit: see Docs/ROADMAP.md.
--
-- The painted placeholder names on the model are hidden (Scripts/Milestone.lua) and the unsynced
-- half draws the real ones in their place, letter by letter. It learns them from the unit rules
-- param "milestone", which any widget can read too:  place|left 1|quarters|left 2|quarters|right...
--------------------------------------------------------------------------------

local PARAM = "milestone"

if gadgetHandler:IsSyncedCode() then
--SYNCED

local State = GG.State
local Object = State.classes.object

local NEAR = { 6, 26 } -- quarters of a mile to the nearer town each way
local FAR = { 28, 68 } -- and to the further
local CHECK_FRAMES = 90
local SEARCH, SEARCH_STEP = 192, 16 -- elmos: how far from where it should stand it may be put
local BESIDE = 48 -- how far from the arrival point, on maps with no place listed for it

local Milestone = State.NewClass("milestone", Object)
Milestone.atArrivals = false -- is this the one we put where newcomers come in?

--------------------------------------------------------------------------------
-- Names

-- Do these two go together? Not "Denden", nor with a letter doubled where they meet
local function Fits(prefix, suffix)
	local p, s = prefix:lower(), suffix:lower()
	return p:sub(-1) ~= s:sub(1, 1) and p:sub(-#s) ~= s
end

-- A town that is not in `used` (a set of names), and adds it there
local function TownName(used)
	local lists = table.unserialize(UnitDefNames["milestone"].customParams.names)
	local name
	for _ = 1, 200 do
		local prefix = lists[1][math.random(1, #lists[1])]
		local suffix = lists[2][math.random(1, #lists[2])]
		name = prefix .. suffix
		if Fits(prefix, suffix) and not used[name] then break end
	end
	used[name] = true
	return name
end

-- Every name there is on a marker already, and the name of our own town (nil if it has none yet)
local function Known()
	local used, place = {}, nil
	State.ForEach(function(o)
		if o.type == "milestone" and o.place then
			place = o.place
			used[o.place] = true
			for _, side in ipairs({ o.left, o.right }) do
				for _, town in ipairs(side) do used[town.name] = true end
			end
		end
	end)
	return used, place
end

Milestone.Name = function(self)
	local used, place = Known()
	local function Side()
		return {
			{ name = TownName(used), quarters = math.random(NEAR[1], NEAR[2]) },
			{ name = TownName(used), quarters = math.random(FAR[1], FAR[2]) },
		}
	end
	place = place or TownName(used)
	self.left, self.right = Side(), Side()
	self.place = place
end

--------------------------------------------------------------------------------
-- Showing them

local FRACTIONS = { [0] = "", " 1/4", " 1/2", " 3/4" }
Milestone.InfoLines = function(self)
	local lines = { self.place }
	for _, side in ipairs({ self.left, self.right }) do
		for _, town in ipairs(side) do
			lines[#lines + 1] = string.format("%s: %d%s miles", town.name, math.floor(town.quarters / 4), FRACTIONS[town.quarters % 4])
		end
	end
	return lines
end

-- (set again after a load: SaveLoad.Resend in game_saveload.lua)
Milestone.Tooltip = function(self)
	return "Mile marker: " .. self.place
end

Milestone.Show = function(self)
	local text = { self.place }
	for _, side in ipairs({ self.left, self.right }) do
		for _, town in ipairs(side) do
			text[#text + 1] = town.name
			text[#text + 1] = string.format("%d", town.quarters)
		end
	end
	Spring.SetUnitRulesParam(self.unitID, PARAM, table.concat(text, "|"), { public = true })
	Spring.SetUnitTooltip(self.unitID, self:Tooltip())
	local env = Spring.UnitScript.GetScriptEnv(self.unitID)
	if env and env.HidePlaceholders then
		Spring.UnitScript.CallAsUnit(self.unitID, env.HidePlaceholders)
	end
	self:SendInfo()
end

Milestone.Begin = function(cls, ...)
	local obj = Object.Begin(cls, ...)
	if obj then
		obj:Name()
		obj:Show()
	end
	return obj
end

-- A loaded game has made its unit again
Milestone.OnLoad = function(self)
	self:Show()
end

--------------------------------------------------------------------------------
-- The one where newcomers come in. Its front faces south, towards the usual view, so it stands
-- on the north side of the road.

local function WhereToStand()
	local ax, az, marker = GG.Arrivals.Point()
	local x, z = ax, az - BESIDE
	if z < SEARCH_STEP then z = az + BESIDE end
	if marker then x, z = marker[1], marker[2] end
	-- the nearest place to that where it can go
	local defID = UnitDefNames["milestone"].id
	local best, bestD
	for dx = -SEARCH, SEARCH, SEARCH_STEP do
		for dz = -SEARCH, SEARCH, SEARCH_STEP do
			local d = dx * dx + dz * dz
			if d <= SEARCH * SEARCH and (not bestD or d < bestD) then
				local bx, _, bz = Spring.Pos2BuildPos(defID, x + dx, 0, z + dz, 0)
				if bx > 0 and bz > 0 and bx < Game.mapSizeX and bz < Game.mapSizeZ
					and Spring.TestBuildOrder(defID, bx, Spring.GetGroundHeight(bx, bz), bz, 0) ~= 0 then
					best, bestD = { bx, bz }, d
				end
			end
		end
	end
	if not best then
		local bx, _, bz = Spring.Pos2BuildPos(defID, x, 0, z, 0)
		best = { bx, bz }
	end
	return best[1], best[2]
end

local failed = false
local function StandMarker()
	local found = false
	State.ForEach(function(o) if o.type == "milestone" and o.atArrivals then found = true end end)
	if found or failed then return end
	local x, z = WhereToStand()
	local marker = Milestone:Begin("milestone", x, Spring.GetGroundHeight(x, z), z, 0, true)
	if marker then
		marker.atArrivals = true
	else
		failed = true -- (it has said so) don't try for ever
	end
end

-- Not at GameStart: this way a game that was saved before there were markers gets one as well
function gadget:GameFrame(n)
	if n % CHECK_FRAMES == 1 then StandMarker() end
end

GG.Milestones = {
	-- The name of our town, nil if there is no marker yet to say
	Place = function()
		local _, place = Known()
		return place
	end,
	TownName = TownName,
	-- Renames our town on every marker (and what is drawn on them). Does not check the name.
	SetPlace = function(name)
		State.ForEach(function(o)
			if o.type == "milestone" and o.place then
				o.place = name
				if o.unitID then o:Show() end
			end
		end)
	end,
	-- A new name for our town, one no marker has on it yet: returns it, not yet put on the markers
	NewPlace = function()
		return TownName((Known()))
	end,
}

else
--------------------------------------------------------------------------------
--UNSYNCED

-- Sizes in elmos, in the model's own space (x to its right, y up, z to its front)
local ARC_Y, ARC_R = 9.9, 2.36 -- the middle of the hood's curve, and the radius the road's name is on
local ARC_LONGEST = 2.75 -- radians that name may take up
local FACE_Z = -0.29 -- a hair in front of the hood's face
local SIDE_X, SIDE_BACK, SIDE_FRONT = 3.75, 0.1, 2.65 -- the sides meet at x 0, z SIDE_FRONT
local PROUD = 0.05 -- how far in front of the sides the letters are
local TEXTURE = "unittextures/milestone_letters.png"

local glyphs = VFS.Include("LuaRules/Configs/milestone_letters.lua")
local DEFID = UnitDefNames["milestone"].id
local markers = {} -- markers[unitID] = { text, list }

-- "4{2} MILES" as a list of glyph names; {1}, {2} and {3} are quarters. A space is false
local function Letters(text)
	local list = {}
	local i = 1
	while i <= #text do
		local quarter = text:match("^{(%d)}", i)
		if quarter then
			list[#list + 1] = "q" .. quarter
			i = i + 3
		else
			local c = text:sub(i, i)
			list[#list + 1] = glyphs[c] and c or false
			i = i + 1
		end
	end
	return list
end

local SPACE = 0.42 -- of the letters' height
local function Advance(name) return name and glyphs[name][5] or SPACE end

-- How wide the letters are, `height` high, narrowed by `narrow` and `gap` apart
local function Width(list, height, narrow, gap)
	local w = gap * (#list - 1)
	for _, name in ipairs(list) do w = w + Advance(name) * height * narrow end
	return w
end

-- `narrow`, or less if that is what it takes to be no wider than `longest`
local function Narrow(list, height, narrow, gap, longest)
	local gaps = gap * (#list - 1)
	local w = Width(list, height, narrow, gap) - gaps
	return math.min(narrow, narrow * math.max(longest - gaps, 0.1) / w)
end

-- One letter with its origin at a, b on a face and turned clockwise by `turn`.
-- emit(a, b, s, t) takes each corner: where on the face, and where on the picture
local function Letter(emit, name, a, b, height, narrow, turn)
	local g = glyphs[name]
	local c, s = math.cos(turn or 0), math.sin(turn or 0)
	local function Corner(x, y, u, v)
		x, y = x * height * narrow, y * height
		emit(a + x * c + y * s, b - x * s + y * c, u, v)
	end
	Corner(g[1], g[2], g[6], g[9])
	Corner(g[3], g[2], g[8], g[9])
	Corner(g[3], g[4], g[8], g[7])
	Corner(g[1], g[4], g[6], g[7])
end

local function Line(emit, text, middle, b, height, narrow, gap, longest)
	local list = Letters(text)
	narrow = Narrow(list, height, narrow, gap, longest)
	local a = middle - Width(list, height, narrow, gap) / 2
	for _, name in ipairs(list) do
		if name then Letter(emit, name, a, b, height, narrow) end
		a = a + Advance(name) * height * narrow + gap
	end
end

local function Arc(emit, text, height, narrow, gap)
	local list = Letters(text)
	narrow = Narrow(list, height, narrow, gap, ARC_LONGEST * ARC_R)
	local along = -Width(list, height, narrow, gap) / 2
	for _, name in ipairs(list) do
		local w = Advance(name) * height * narrow
		if name then
			local turn = (along + w / 2) / ARC_R
			local c, s = math.cos(turn), math.sin(turn)
			-- the middle of its foot is on the curve
			Letter(emit, name, ARC_R * s - w / 2 * c, ARC_Y + ARC_R * c + w / 2 * s, height, narrow, turn)
		end
		along = along + w + gap
	end
end

local function Miles(quarters)
	local whole, part = math.floor(quarters / 4), quarters % 4
	return whole .. (part > 0 and "{" .. part .. "}" or "") .. " MILES"
end

-- Everything written on a marker. vertex(x, y, z, s, t) takes the corners of the letters in turn
local function Write(text, vertex)
	local w = {}
	for part in text:gmatch("[^|]+") do w[#w + 1] = part:upper() end
	local place = w[1]
	local left = { { w[2], w[3] }, { w[4], w[5] } }
	local right = { { w[6], w[7] }, { w[8], w[9] } }

	-- the hood: the road is named after the further towns, at its two ends
	local function Face(a, b, s, t) vertex(a, b, FACE_Z, s, t) end
	Arc(Face, left[2][1] .. " & " .. right[2][1], 0.43, 0.80, 0.035)
	Line(Face, "ROAD", 0, 10.62, 0.46, 1.05, 0.05, 2.2)
	Letter(Face, "bar", -0.62, 10.37, 0.46, 1)
	Line(Face, place .. ".", 0, 8.78, 0.50, 1.0, 0.04, 4.7)

	-- the sides: a runs from left to right along each
	local width = math.sqrt(SIDE_X ^ 2 + (SIDE_FRONT - SIDE_BACK) ^ 2)
	local ux, uz = SIDE_X / width, (SIDE_FRONT - SIDE_BACK) / width
	local function Left(a, b, s, t) vertex(-SIDE_X + a * ux - PROUD * uz, b, SIDE_BACK + a * uz + PROUD * ux, s, t) end
	local function Right(a, b, s, t) vertex(a * ux + PROUD * uz, b, SIDE_FRONT - a * uz + PROUD * ux, s, t) end
	for _, side in ipairs({ { Left, left }, { Right, right } }) do
		local emit, towns = side[1], side[2]
		for i, town in ipairs(towns) do
			local b = 5.25 - (i - 1) * 2.35
			Line(emit, town[1], width / 2, b, 0.62, 0.95, 0.04, 4.0)
			Line(emit, Miles(tonumber(town[2])), width / 2, b - 0.86, 0.52, 0.92, 0.04, 3.5)
		end
		Letter(emit, "rule", width / 2 - 0.75, 3.93, 0.5, 1)
	end
end

local function Forget(unitID)
	local marker = markers[unitID]
	if marker and marker.list then gl.DeleteList(marker.list) end
	markers[unitID] = nil
end

function gadget:UnitCreated(unitID, unitDefID)
	if unitDefID == DEFID then markers[unitID] = {} end
end

function gadget:UnitDestroyed(unitID)
	Forget(unitID)
end

function gadget:Initialize()
	for _, unitID in ipairs(Spring.GetAllUnits()) do -- after /luarules reload
		self:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
	end
end

function gadget:Shutdown()
	for unitID in pairs(markers) do Forget(unitID) end
	gl.DeleteTexture(TEXTURE)
end

function gadget:DrawWorld()
	local drawing = false
	for unitID, marker in pairs(markers) do
		if Spring.IsUnitInView(unitID) and not Spring.IsUnitIcon(unitID) then
			local text = Spring.GetUnitRulesParam(unitID, PARAM)
			if text and text ~= marker.text then
				if marker.list then gl.DeleteList(marker.list) end
				marker.text = text
				marker.list = gl.CreateList(gl.BeginEnd, GL.QUADS, function()
					Write(text, function(x, y, z, s, t)
						gl.TexCoord(s, t)
						gl.Vertex(x, y, z)
					end)
				end)
			end
			if marker.list then
				if not drawing then
					drawing = true
					gl.DepthTest(true)
					gl.DepthMask(false)
					gl.PolygonOffset(-2, -2) -- so that they don't flicker from far off
					gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
					gl.Color(1, 1, 1, 1)
					gl.Texture(TEXTURE)
				end
				gl.PushMatrix()
				gl.UnitMultMatrix(unitID)
				gl.CallList(marker.list)
				gl.PopMatrix()
			end
		end
	end
	if drawing then
		gl.Texture(false)
		gl.PolygonOffset(false)
		gl.DepthTest(false)
	end
end

gadget.Write = Write -- for the test

end
