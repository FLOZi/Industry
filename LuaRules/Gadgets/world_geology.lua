function gadget:GetInfo()
	return {
		name = "Geology",
		desc = "What is in the ground: clay, coal and stone, and the overlay that shows where",
		author = "FLOZi",
		date = "31 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

--------------------------------------------------------------------------------
-- The deposits of the map that is played: from its file in LuaRules/Configs/geology/ (see the README there), or made
-- up for a map that has none, which has to wait for the game to start: until then nobody knows where the town will be.
-- They are not saved, but where the town began is (game_saveload.lua), so that they are the same after a load. They go
-- by the ground as the map has it, and not as it is now, so that digging changes nothing.
--
--   GG.Geology.Richness(kind, x, z)     0: there is none here
--
-- Only this gadget knows where that comes from, so it could as well be a picture or the engine's metal map one day.
--
-- The overlay is seen while something is being placed whose unitdef has customParams.geology = "clay" (or another
-- kind), and when it is asked for with /luarules ind_ground (dev_commands.lua). With customParams.geologyreach = n as
-- well, a ring n squares round it, and whether there is any of it in there.
--
-- Synced to unsynced:
--   GeologyClear
--   GeologyDeposit   kind, richness, "x z x z ..."
--   GeologyShow      1 or 0: all of them, or only when placing
--   GeologyDraw      kind, richness: the player is about to click round a new one
-- and back:
--   geologyplease                          send them all
--   indgeology <kind> <richness> x z ...   a new one
--------------------------------------------------------------------------------

local Geology = VFS.Include("LuaRules/Includes/geology.lua", nil, VFS.ZIP)

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

local deposits = {}
local hasFile = false
local shown = false

local function MapKey()
	return (tostring(Game.mapName or ""):lower():gsub("[^%w]", ""))
end

local function Seed(text)
	local seed = 0
	for i = 1, #text do seed = (seed * 31 + text:byte(i)) % 6075 end
	return seed
end

local ready = false
local town -- { x, z }: where it began, if they are made up

local function MakeUp(x, z)
	town = { x, z }
	deposits = Geology.Generate({ seed = Seed(MapKey()), sizeX = Game.mapSizeX, sizeZ = Game.mapSizeZ,
		height = Spring.GetGroundOrigHeight, startX = x, startZ = z })
	ready = true
	Spring.Echo("[geology] " .. #deposits .. " deposits made up for " .. MapKey() .. ", with the town at " .. x .. ", " .. z)
end

local function Load()
	local path = "LuaRules/Configs/geology/" .. MapKey() .. ".lua"
	hasFile = VFS.FileExists(path, VFS.ZIP)
	if not hasFile then return end
	local problems
	deposits, problems = Geology.Read(VFS.Include(path, nil, VFS.ZIP))
	ready = true
	for _, problem in ipairs(problems) do Spring.Echo("[geology] " .. path .. ", " .. problem .. ". It is left out") end
	Spring.Echo("[geology] " .. #deposits .. " deposits from " .. path)
end

local function Send()
	SendToUnsynced("GeologyClear")
	for _, deposit in ipairs(deposits) do
		local corners = {}
		for i, c in ipairs(deposit.outline) do corners[i] = c.x .. " " .. c.z end
		SendToUnsynced("GeologyDeposit", deposit.kind, deposit.richness, table.concat(corners, " "))
	end
	SendToUnsynced("GeologyShow", shown and 1 or 0)
end

GG.Geology = {
	Richness = function(kind, x, z) return Geology.Richness(deposits, kind, x, z) end,
	Deposits = function() return deposits end,

	-- For a saved game: where the town began, as text
	Serialize = function() return town and town[1] .. " " .. town[2] or "" end,
	Load = function(text)
		local x, z = (text or ""):match("^(%S+) (%S+)$")
		if x and not hasFile then
			MakeUp(tonumber(x), tonumber(z))
			Send()
		end
	end,

	-- /luarules ind_ground ...   Reply(text) tells the player
	Command = function(words, Reply)
		local what = words[1]
		if not what then
			shown = not shown
			Reply(#deposits .. " deposits, " .. (hasFile and "from the map's file" or "made up, as the map has no file") .. (shown and ": shown" or ": hidden"))
		elseif what == "draw" and Geology.IsKind(words[2]) then
			shown = true
			SendToUnsynced("GeologyDraw", words[2], tonumber(words[3]) or 1)
			Reply("click round the " .. words[2] .. ", and right click to end")
		elseif what == "undo" then
			local last = table.remove(deposits)
			Reply(last and "took away the last: " .. last.kind or "there are none")
		elseif what == "clear" then
			deposits = {}
			shown = true
			Reply("all taken away. (/luarules reload brings them back)")
		elseif what == "list" then
			for _, line in ipairs(Geology.Write(deposits)) do Reply(line) end
			Reply("that is for LuaRules/Configs/geology/" .. MapKey() .. ".lua")
		else
			return Reply("usage: ind_ground [draw <" .. table.concat(Geology.KINDS, "|") .. "> [richness] | undo | clear | list]")
		end
		Send()
	end,
}

function gadget:RecvLuaMsg(msg, playerID)
	if msg == "geologyplease" then
		Send()
		return true
	end
	local kind, richness, corners = msg:match("^indgeology (%l+) (%S+) (.+)$")
	if not kind then return false end
	if not Spring.IsCheatingEnabled() then return true end
	local entry = { kind = kind, richness = tonumber(richness) }
	for n in corners:gmatch("%S+") do entry[#entry + 1] = tonumber(n) end
	local new, problems = Geology.Read({ entry })
	if new[1] then deposits[#deposits + 1] = new[1] end
	Spring.SendMessageToPlayer(playerID, "[geology] " .. (new[1] and kind .. " added" or "not added: " .. problems[1]))
	Send()
	return true
end

function gadget:Initialize()
	Load()
end

function gadget:GameFrame()
	if ready then return end
	local x, _, z = Spring.GetTeamStartPosition(0)
	MakeUp(x, z)
	Send()
end


else
--UNSYNCED

local GroundLine = VFS.Include("LuaRules/Includes/groundline.lua", nil, VFS.ZIP)
local FieldShape = VFS.Include("LuaRules/Includes/fieldshape.lua", nil, VFS.ZIP)

-- As a geological map has it: a colour for each, and lines that run different ways, so that two can be told apart
-- where they overlap
local LOOKS = {
	clay  = { colour = { 0.95, 0.45, 0.2, 0.75 }, angle = math.rad(45) },
	coal  = { colour = { 0.05, 0.05, 0.08, 0.8 }, angle = math.rad(-45) },
	stone = { colour = { 0.9, 0.85, 0.6, 0.75 }, angle = 0 },
}
local APART = 48 -- between lines, for a richness of 1. Closer together where it is richer
local ROUND = 8

local deposits = {} -- { kind, richness, outline, lines, list }
local showAll = false
local drawing -- { kind, richness, outline }: being clicked round
local asked = false

-- The kind that is wanted for what is being placed
local kindFor, reachOf = {}, {}
for id, ud in pairs(UnitDefs) do
	local cp = ud.customParams or {}
	kindFor[id] = cp.geology
	reachOf[id] = cp.geologyreach and tonumber(cp.geologyreach) * 16 or nil
end
local SPARE = 128 -- elmos: that much of a deposit has to be within the reach, for there to be room to work it

-- (their lines follow the ground, which can be dug: they are drawn afresh each time that they are to be seen)
local function DropLists()
	for _, deposit in ipairs(deposits) do
		if deposit.list then gl.DeleteList(deposit.list) end
		deposit.list = nil
	end
end

local function OnClear()
	DropLists()
	deposits = {}
end

local function OnDeposit(_, kind, richness, corners)
	local outline = {}
	for x, z in corners:gmatch("(%S+) (%S+)") do outline[#outline + 1] = { x = tonumber(x), z = tonumber(z) } end
	deposits[#deposits + 1] = { kind = kind, richness = richness, outline = outline,
		lines = Geology.Hatch(outline, LOOKS[kind].angle, APART / richness) }
end

local function OnShow(_, on)
	showAll = on == 1
end

local function OnDraw(_, kind, richness)
	drawing = { kind = kind, richness = richness, outline = {} }
end

local function DrawDeposit(deposit)
	local colour = LOOKS[deposit.kind].colour
	GroundLine.Outline(deposit.outline, colour, 3)
	for _, l in ipairs(deposit.lines) do
		GroundLine.Edge({ x = l[1], z = l[2] }, { x = l[3], z = l[4] }, colour, 1.5)
	end
end

local function PointedAt()
	local mx, my = Spring.GetMouseState()
	local what, pos = Spring.TraceScreenRay(mx, my, true)
	if what ~= "ground" then return nil end
	return { x = math.floor(pos[1] / ROUND + 0.5) * ROUND, z = math.floor(pos[3] / ROUND + 0.5) * ROUND }
end

-- What is being placed: the kind of ground it wants, and how far from it that may be
local function Placing()
	local _, cmdID = Spring.GetActiveCommand()
	if cmdID and cmdID < 0 then return kindFor[-cmdID], reachOf[-cmdID] end
end

local function InReach(kind, x, z, reach)
	for _, deposit in ipairs(deposits) do
		if deposit.kind == kind and (FieldShape.Contains(deposit.outline, x, z)
			or FieldShape.DistanceTo(deposit.outline, x, z) <= reach - SPARE) then return true end
	end
	return false
end

local GOOD, BAD = { 0.5, 1, 0.5 }, { 1, 0.4, 0.35 }

local seen = false
function gadget:DrawWorld()
	local wanted, reach = Placing()
	if not (wanted or showAll or drawing) then
		seen = false
		return
	end
	if not seen then DropLists() end
	seen = true
	gl.DepthTest(true)
	local at = reach and PointedAt()
	if at then
		local colour = InReach(wanted, at.x, at.z, reach) and GOOD or BAD
		gl.Color(colour[1], colour[2], colour[3], 0.7)
		gl.LineWidth(2)
		gl.DrawGroundCircle(at.x, 0, at.z, reach, 64)
	end
	for _, deposit in ipairs(deposits) do
		if showAll or deposit.kind == wanted then
			deposit.list = deposit.list or gl.CreateList(DrawDeposit, deposit) 
			gl.CallList(deposit.list)
		end
	end
	if drawing then
		local colour, points = LOOKS[drawing.kind].colour, {}
		for i, c in ipairs(drawing.outline) do points[i] = c end
		points[#points + 1] = PointedAt()
		GroundLine.Outline(points, colour, 3)
	end
	gl.LineWidth(1)
	gl.Color(1, 1, 1, 1)
	gl.DepthTest(false)
end

function gadget:DrawScreen()
	local kind, reach = Placing()
	local at = reach and PointedAt()
	if not at then return end
	local good = InReach(kind, at.x, at.z, reach)
	local colour = good and GOOD or BAD
	local mx, my = Spring.GetMouseState()
	gl.Color(colour[1], colour[2], colour[3], 1)
	gl.Text(good and "There is " .. kind .. " in reach" or "No " .. kind .. " in reach of here", mx + 24, my - 24, 14, "o")
	gl.Color(1, 1, 1, 1)
end

function gadget:MousePress(mx, my, button)
	if not drawing then return false end
	if button == 1 then
		drawing.outline[#drawing.outline + 1] = PointedAt()
		return true
	elseif button == 3 then
		local corners = {}
		for i, c in ipairs(drawing.outline) do corners[i] = c.x .. " " .. c.z end
		if #corners > 0 then
			Spring.SendLuaRulesMsg("indgeology " .. drawing.kind .. " " .. drawing.richness .. " " .. table.concat(corners, " "))
		end
		drawing = nil
		return true
	end
	return false
end

-- Has to be here, though it does nothing: see gui_fields.lua
function gadget:MouseRelease(mx, my, button)
end

function gadget:Update()
	if not asked then -- (what is sent as the game starts can come before there is anyone to hear it)
		asked = true
		Spring.SendLuaRulesMsg("geologyplease")
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("GeologyClear", OnClear)
	gadgetHandler:AddSyncAction("GeologyDeposit", OnDeposit)
	gadgetHandler:AddSyncAction("GeologyShow", OnShow)
	gadgetHandler:AddSyncAction("GeologyDraw", OnDraw)
end

function gadget:Shutdown()
	OnClear()
	for _, name in ipairs({ "GeologyClear", "GeologyDeposit", "GeologyShow", "GeologyDraw" }) do
		gadgetHandler:RemoveSyncAction(name)
	end
end

end
