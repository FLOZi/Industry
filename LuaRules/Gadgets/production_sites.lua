function gadget:GetInfo()
	return {
		name = "Composite sites",
		desc = "Parts that belong to an anchor building, chosen from its build menu and placed by rule",
		author = "Industry",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load AFTER production.lua, whose Building classes it builds on.
--
-- A composite site is an anchor building with parts that belong to it: a mill and its chimney,
-- say. The anchor is an ordinary building with a unitdef flag, and the parts are real units
-- built by folk, as any building is. What is different:
--
--   * The parts are in the ANCHOR's build menu, not the yard's. They are not the engine's build
--     options: an anchor has a yardmap, and a building with a yardmap and build options is a
--     factory to the engine, which queues what it is asked for with no say in where. So the menu
--     (gui_build_menu.lua) lists the parts of the selected anchor itself, gui_site_parts.lua
--     draws the preview and takes the click, and the click arrives here as
--         indpart <anchor's unit ID> <part's unitdef ID> <x> <z> <facing>
--     The site is placed (Place) and given to the nearest yard to build, which allocates
--     builders in the usual way. A part is always its anchor's: there is no guessing which of
--     two nearby mills it joins.
--   * The part's rules are data in its customParams (partof, within: see siterules.lua), and one
--     function, SiteRules.Try, checks them, here when the site is placed.
--   * If the anchor is lost the parts stay where they are but stop working (SitePart.Working).
--     (A "demolish site" is for later.)
--
-- Parts that are placed any other way (the dev spawn commands, a test) belong to the nearest
-- anchor of the right kind, if there is one in range; with none they are refused.
--------------------------------------------------------------------------------

local State = GG.State
local Building = State.classes.building
local SiteRules = VFS.Include("LuaRules/Includes/siterules.lua", nil, VFS.ZIP)
local SQUARE = 16

local SitePart = State.NewClass("sitepart", Building)
SitePart.maxWorkers = 0
SitePart.luaPlaced = true -- solid: the engine's builder must not build it as well

local lastRefusal
local function Refuse(reason)
	lastRefusal = reason
	Spring.Echo("[sites] can't place that here: " .. reason)
	return nil
end

-- The rules for a part: its customParams, ready for SiteRules
local function RulesOf(defName)
	local cp = UnitDefNames[defName].customParams
	local rules = { partof = cp.partof, within = tonumber(cp.within) }
	local anchorDef = rules.partof and UnitDefNames[rules.partof]
	rules.anchorName = anchorDef and ((anchorDef.tooltip and anchorDef.tooltip ~= "") and anchorDef.tooltip or anchorDef.name)
	return rules
end

-- The nearest finished anchor of the kind a part belongs to
local function NearestAnchor(partof, x, z)
	local best, bestD
	State.ForEach(function(o)
		if o.defName == partof and o.finished and o.unitID then
			local d = (o.xyz[1] - x) ^ 2 + (o.xyz[3] - z) ^ 2
			if not bestD or d < bestD then best, bestD = o, d end
		end
	end)
	return best
end

-- Places a part. `anchorOid` is the building it was chosen from; without one it goes to the
-- nearest anchor of the right kind. Returns nil (and says why) if it may not go there.
SitePart.Begin = function(cls, defName, x, y, z, facing, noBuild, anchorOid)
	if not x then return nil end
	defName = UnitDefs[defName] and UnitDefs[defName].name or defName -- (a unitdef ID, from the build order)
	local rules = RulesOf(defName)
	local anchor = anchorOid and State.Get(anchorOid) or NearestAnchor(rules.partof, x, z)
	if not anchor or anchor.defName ~= rules.partof or not anchor.unitID then
		return Refuse("there is no " .. tostring(rules.anchorName) .. " for it to belong to")
	end
	local result = SiteRules.Try(rules, { anchor.xyz[1], anchor.xyz[3] }, x, z, SQUARE)
	if not result.ok then return Refuse(result.reason) end
	local part = Building.Begin(cls, defName, x, y, z, facing, noBuild)
	if part then part.anchorOid = anchor.oid end
	return part
end

-- The finished yard nearest to a place
local function NearestYard(x, z)
	local best, bestD
	State.ForEach(function(o)
		if o.type == "yard" and o.finished and o.unitID then
			local d = (o.xyz[1] - x) ^ 2 + (o.xyz[3] - z) ^ 2
			if not bestD or d < bestD then best, bestD = o, d end
		end
	end)
	return best
end

-- The player has chosen `defID` (a part of the anchor) and a place for it. Places the site and
-- gives it to the nearest yard. Returns the part, or nil and why not.
local function Place(anchorUnitID, defID, x, z, facing)
	local anchor = State.GetByUnit(anchorUnitID)
	local ud = UnitDefs[defID]
	if not (anchor and ud and anchor.finished and ud.customParams.partof == anchor.defName) then
		return nil, "that is not one of its parts"
	end
	local y = Spring.GetGroundHeight(x, z)
	if Spring.Pos2BuildPos then x, y, z = Spring.Pos2BuildPos(defID, x, y, z, facing) end -- snapped as the preview is
	if Spring.TestBuildOrder(defID, x, y, z, facing) == 0 then
		return nil, "the ground is blocked"
	end
	local yard = NearestYard(x, z)
	if not yard then return nil, "there is no builder's yard to build it" end
	lastRefusal = nil
	local part = SitePart:Begin(defID, x, y, z, facing, false, anchor.oid)
	if not part then return nil, lastRefusal or "it can't go there" end
	part:SetYard(yard.oid)
	yard:AddSite(part.oid)
	return part
end

-- From gui_site_parts.lua
function gadget:RecvLuaMsg(msg, playerID)
	local anchorID, defID, x, z, facing = msg:match("^indpart (%d+) (%d+) ([%-%d%.]+) ([%-%d%.]+) (%d)$")
	if not anchorID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	local part, why = Place(tonumber(anchorID), tonumber(defID), tonumber(x), tonumber(z), tonumber(facing))
	if not part and Spring.SendMessageToPlayer then
		Spring.SendMessageToPlayer(playerID, "Can't place that: " .. why)
	end
	return true
end

-- The building this is a part of, while there is one
SitePart.Anchor = function(self)
	local anchor = self.anchorOid and State.Get(self.anchorOid)
	return anchor and anchor.unitID and anchor or nil
end

-- A part works while its anchor stands
SitePart.Working = function(self)
	return self.finished and self:Anchor() ~= nil
end

SitePart.InfoLines = function(self)
	local lines = Building.InfoLines(self)
	if self.finished and not self:Anchor() then
		lines[#lines + 1] = "idle: its " .. tostring(RulesOf(self.defName).anchorName) .. " is gone"
	end
	return lines
end

GG.SiteRules = SiteRules
GG.Sites = { Place = Place }

else
-- UNSYNCED
end
