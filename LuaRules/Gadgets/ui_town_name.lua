function gadget:GetInfo()
	return {
		name = "Town name",
		desc = "The town's name: the player is asked for it at the start of a new game, and the UI shows it",
		author = "Industry",
		date = "28 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
--SYNCED

--------------------------------------------------------------------------------
-- NOTE: named to load after settlement_milestones.lua, which makes up the name and puts it on
-- the mile markers (GG.Milestones).
--
-- The town starts with a made-up name (settlement_milestones.lua). In a new game the UI asks
-- the player to keep it, make up another or type their own. The name is kept in the town's
-- record (State.Town().name) with `named`: false until the player has said, so that the UI
-- asks once in a new game and never in a loaded one (nil, as in a save made before this).
--
-- Messages from the UI (SendLuaRulesMsg):
--   "indtown reroll"        a different made-up name
--   "indtown done <name>"   this is the name; the player has chosen
-- The UI hears the name and whether it has been chosen as SetTownNameEvent, when either changes
-- and every RESEND_FRAMES in any case, so that a UI loaded later catches up.
--------------------------------------------------------------------------------

local State = GG.State
local PREFIX = "indtown "
local CHECK_FRAMES = 30
local RESEND_FRAMES = 300
local MAX_LENGTH = 20 -- the letters on the mile markers are all there is room for

-- Letters, digits and single spaces only (that is what can be written on a mile marker).
-- Returns the name tidied up, or nil if there is nothing usable.
local function Clean(text)
	text = tostring(text or ""):gsub("[^%w ]", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	text = text:sub(1, MAX_LENGTH):gsub(" $", "")
	if text == "" then return nil end
	return text
end

local lastName, lastNamed

local function Current()
	local town = State.Town()
	return GG.Milestones and GG.Milestones.Place() or nil, town.named
end

local function Send(force)
	local name, named = Current()
	if not name then return end -- no marker yet to say
	if force or name ~= lastName or named ~= lastNamed then
		lastName, lastNamed = name, named
		SendToUnsynced("SetTownNameEvent", name, named ~= false)
	end
end

function gadget:GameStart()
	if not (GG.SaveLoad and GG.SaveLoad.loaded) then
		State.Town().named = false
	end
end

function gadget:GameFrame(n)
	if n % CHECK_FRAMES ~= 0 then return end
	local town = State.Town()
	local place = GG.Milestones and GG.Milestones.Place()
	if place then
		if town.named and town.name ~= place then
			-- chosen before there was a marker to write it on (or the markers were remade)
			GG.Milestones.SetPlace(town.name)
		elseif not town.named then
			town.name = place
		end
	end
	Send(n % RESEND_FRAMES == 0)
end

function gadget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, #PREFIX) ~= PREFIX then return end
	local town = State.Town()
	local command, rest = msg:sub(#PREFIX + 1):match("^(%a+) ?(.*)$")
	if command == "reroll" then
		if town.named == false and GG.Milestones then
			town.name = GG.Milestones.NewPlace()
			GG.Milestones.SetPlace(town.name)
		end
	elseif command == "done" then
		local name = Clean(rest)
		if name then
			town.name = name
			town.named = true
			if GG.Milestones then GG.Milestones.SetPlace(name) end
		end
	end
	Send()
	return true
end

GG.TownName = {
	Clean = Clean,
	Get = function() return State.Town().name end,
}

else
-- UNSYNCED

local function HandleSetTownNameEvent(cmd, name, named)
	if Script.LuaUI("SetTownNameUIEvent") then
		Script.LuaUI.SetTownNameUIEvent(name, named)
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("SetTownNameEvent", HandleSetTownNameEvent)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("SetTownNameEvent")
end

end
