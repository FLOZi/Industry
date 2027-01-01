function widget:GetInfo()
	return {
		name    = "Industry town name",
		desc    = "RmlUi: the town's name between the goods bar and the census, and a prompt to name it at the start of a new game",
		author  = "Industry",
		date    = "28 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 7,
		enabled = true,
	}
end

-- ui_town_name.lua (a gadget) says what the town is called and whether the player has chosen
-- that name yet (SetTownNameUIEvent). The name is always shown, in the middle between the goods and the census. In a
-- new game it has not been chosen, and a box opens with the made-up name filled in, for the
-- player to keep, change by typing, or replace with another made-up one. Begin sends the name.
-- Shares the "industry" RmlUi context with the other panels.
--
-- The text field is our own, as in gui_save_load.lua: an RmlUi <input> lets keys through to the
-- engine's hotkeys. While editing, this widget takes every key.

local FONT = "fonts/FreeSansBold.otf"
local MAX_NAME = 20 -- what fits on a mile marker; the gadget checks as well

local context, document, handle
local shown = { title = "", dialog = false, display = "", editing = false }
local name = "" -- what is in the box
local current -- what the town is called now
local prompted = false -- the box has been opened: once only

local function ShowName()
	if not handle then return end
	local text = name .. (shown.editing and "|" or "")
	if text ~= shown.display then handle.display = text; shown.display = text end
end

local function SetName(text)
	name = text
	ShowName()
end

local function SetEditing(on)
	if not handle or shown.editing == on then return end
	handle.editing = on; shown.editing = on
	if Spring.SDLStartTextInput then pcall(on and Spring.SDLStartTextInput or Spring.SDLStopTextInput) end
	ShowName()
end

local function SetDialog(open)
	if not handle or shown.dialog == open then return end
	handle.dialog = open; shown.dialog = open
	if not open then SetEditing(false) end
end

-- Called by the gadget (through Script.LuaUI) when the name or whether it is chosen changes
local function SetTownNameUI(townName, named)
	if not handle then return end
	if townName ~= shown.title then handle.title = townName; shown.title = townName end
	if not named and not prompted then
		prompted = true
		SetDialog(true)
		SetName(townName)
	elseif not named and shown.dialog and townName ~= current then
		SetName(townName) -- another made-up name was asked for
	elseif named then
		SetDialog(false)
	end
	current = townName
end

-- (called from the document)
function widget.Edit() SetEditing(true) end
function widget.Another() Spring.SendLuaRulesMsg("indtown reroll") end
function widget.Begin()
	if name:match("^%s*$") then return end
	Spring.SendLuaRulesMsg("indtown done " .. name)
	SetDialog(false)
end

-- While editing, every key is ours, so none reaches the engine's hotkeys
function widget:KeyPress(key)
	if not shown.editing then return false end
	if key == 8 then -- backspace
		SetName(name:sub(1, -2))
	elseif key == 13 or key == 271 or key == 27 then -- return, keypad enter, escape
		SetEditing(false)
	end
	return true
end

function widget:KeyRelease()
	return shown.editing
end

function widget:TextInput(utf8)
	if not shown.editing then return false end
	for char in tostring(utf8):gmatch(".") do
		if char:match("[%w ]") and #name < MAX_NAME then name = name .. char end
	end
	ShowName()
	return true
end

-- A click anywhere but the field ends editing
function widget:MousePress()
	if shown.editing and not (context and context:IsMouseInteracting()) then SetEditing(false) end
	return false
end

function widget:Initialize()
	if not RmlUi then return end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] town name: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_town", shown)
	if not handle then
		Spring.Echo("[industry] town name: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_town_name.rml", widget)
	if not document then
		Spring.Echo("[industry] town name: could not load the document")
		return
	end
	document:Show()
	widgetHandler:RegisterGlobal("SetTownNameUIEvent", SetTownNameUI)
	Spring.Echo("[industry] town name: ready")
end

function widget:Shutdown()
	if widgetHandler.DeregisterGlobal then widgetHandler:DeregisterGlobal("SetTownNameUIEvent") end
	if shown.editing and Spring.SDLStopTextInput then pcall(Spring.SDLStopTextInput) end
	if context and handle then context:RemoveDataModel("industry_town") end
	if document then document:Close() end
	document, handle = nil, nil
end
