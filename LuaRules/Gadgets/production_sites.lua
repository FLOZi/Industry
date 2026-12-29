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
--   * The parts are in the ANCHOR's build menu, but the YARD builds them, and the engine places
--     them as it does any building (its ghost and grid). An anchor has a yardmap, and a building
--     with a yardmap and build options is a factory to the engine, which queues what it is asked
--     for with no say in where: so the anchor has no build options. Instead the yard has the
--     parts as options (hidden from its own menu), and choosing one from the anchor's menu
--     (gui_site_parts.lua) selects the nearest yard, starts the engine's placement for it, and
--     tells us which anchor it was chosen from:
--         indanchor <anchor's unit ID>     (0 when done)
--     The yard's build order then reaches cmd_deliver.lua, which makes the site through
--     SitePart.Begin, which checks the rules and refuses (the order is dropped) if it may not go
--     there. A part is its anchor's by that choice: there is no guessing which of two nearby
--     mills it joins.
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

-- The anchor the player chose the part from (gui_site_parts.lua tells us before the yard's
-- build order, as the order itself says only which yard), if it is one the part belongs to
local chosenOid
local function ChosenAnchor(partof)
	local anchor = chosenOid and State.Get(chosenOid)
	if anchor and anchor.defName == partof and anchor.finished and anchor.unitID then return anchor end
end

function gadget:RecvLuaMsg(msg, playerID)
	local unitID = msg:match("^indanchor (%d+)$")
	if not unitID then return false end
	local _, _, spectator = Spring.GetPlayerInfo(playerID, false)
	if spectator then return true end
	local anchor = State.GetByUnit(tonumber(unitID))
	chosenOid = anchor and anchor.oid or nil -- 0, or not a unit of ours: none
	return true
end

-- Places a part. `anchorOid` is the building it was chosen from; without one it goes to the
-- nearest anchor of the right kind. Returns nil (and says why) if it may not go there.
SitePart.Begin = function(cls, defName, x, y, z, facing, noBuild, anchorOid)
	if not x then return nil end
	defName = UnitDefs[defName] and UnitDefs[defName].name or defName -- (a unitdef ID, from the build order)
	local rules = RulesOf(defName)
	local anchor = anchorOid and State.Get(anchorOid) or ChosenAnchor(rules.partof) or NearestAnchor(rules.partof, x, z)
	if not anchor or anchor.defName ~= rules.partof or not anchor.unitID then
		return Refuse("there is no " .. tostring(rules.anchorName) .. " for it to belong to")
	end
	local result = SiteRules.Try(rules, { anchor.xyz[1], anchor.xyz[3] }, x, z, SQUARE)
	if not result.ok then return Refuse(result.reason) end
	local part = Building.Begin(cls, defName, x, y, z, facing, noBuild)
	if part then part.anchorOid = anchor.oid end
	return part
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

else
-- UNSYNCED
end
