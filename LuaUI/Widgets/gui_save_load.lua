function widget:GetInfo()
	return {
		name    = "Industry save and load",
		desc    = "RmlUi panel: named saves, in-game and engine, with overwrite check",
		author  = "FLOZi",
		date    = "27 December 2026",
		license = "GNU GPL, v2 or later",
		layer   = 8,
		enabled = true,
	}
end

-- Named saves of two kinds, both written by the Save button under the same name:
--   * Saves/<name>.isave: our own plain text (see game_saveload.lua). Save asks the game for its
--     state ("indsave <name>") and writes what it sends back; Load sends the file to the game in
--     chunks and the game puts itself back as it was. Instant, but only inside a game that is
--     already running the same map and game version: for testing.
--   * Saves/<name>.ssf: the engine's own /save. It carries the map and setup, so it loads from
--     anywhere, but loading means Spring.Restart with a start script holding SaveFile=, which is slower.
-- The engine-save Load is not yet confirmed in the engine. Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"
local DIR, EXT, ENGINE_EXT = "Saves/", ".isave", ".ssf"
local CHUNK = 6000 -- hex digits to a message

local context, document, handle
-- The name is typed into a field we draw and edit ourselves (an RmlUi <input> let the keys through
-- to the engine's hotkeys): while "editing", this widget takes every key, and the characters
-- arrive in widget:TextInput.
local MAX_NAME = 32
local name = "quicksave"
local shown = { saves = "", engineSaves = "", open = false, message = "", display = "", editing = false, confirm = "" }

local function Say(text)
	if not handle then return end
	handle.message = text; shown.message = text
end

local function ValidName(name)
	return type(name) == "string" and name:match("^[%w_%-]+$") ~= nil
end

-- The names of the saves of one kind (extension, with the dot) in the Saves folder, newest first
local function ListSaves(ext)
	local files = {}
	local ok, list = pcall(VFS.DirList, DIR, "*" .. ext, VFS.RAW)
	if not ok or not list then return files end
	for _, path in ipairs(list) do
		local name = path:match("([^/\\]+)%" .. ext .. "$")
		if ValidName(name) then files[#files + 1] = name end
	end
	local function Time(name)
		return (VFS.GetFileModTime and VFS.GetFileModTime(DIR .. name .. ext, VFS.RAW)) or 0
	end
	table.sort(files, function(a, b)
		local ta, tb = Time(a), Time(b)
		if ta ~= tb then return ta > tb end
		return a < b
	end)
	return files
end

local function Rows(names, method)
	local rows = {}
	for _, name in ipairs(names) do
		rows[#rows + 1] = string.format('<div class="save" onclick="widget:%s(\'%s\')">%s</div>', method, name, name)
	end
	return #rows > 0 and table.concat(rows) or '<div class="none">None yet</div>'
end

local function Refresh()
	if not handle then return end
	local quick = Rows(ListSaves(EXT), "LoadSave")
	local engine = Rows(ListSaves(ENGINE_EXT), "LoadEngineSave")
	if quick ~= shown.saves then handle.saves = quick; shown.saves = quick end
	if engine ~= shown.engineSaves then handle.engineSaves = engine; shown.engineSaves = engine end
end

-- From the game (via game_saveload.lua), the text of the save asked for
local function IndustrySaveFile(name, text)
	local file, err = io.open(DIR .. name .. EXT, "wb")
	if not file then
		Say("Could not write '" .. name .. "': " .. tostring(err))
		return
	end
	file:write(text)
	file:close()
	Say("Saved '" .. name .. "'")
	Refresh()
end

local function IndustryLoadResult(ok, message)
	Say(message or (ok and "Loaded" or "Could not load"))
end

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

-- (called from the document as widget:Edit(): the name field was clicked)
function widget.Edit()
	if handle and shown.confirm ~= "" then handle.confirm = ""; shown.confirm = "" end
	SetEditing(true)
end
function widget.StopEditing() SetEditing(false) end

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
		if char:match("[%w_%-]") and #name < MAX_NAME then name = name .. char end
	end
	ShowName()
	return true
end

-- A click anywhere but the field ends editing (the panel's own buttons and field are handled
-- by the document, which runs first; this catches the rest of the screen)
function widget:MousePress()
	if shown.editing and not (context and context:IsMouseInteracting()) then SetEditing(false) end
	return false
end

-- Does a save of this name exist, of either kind?
local function Exists(saveName)
	for _, ext in ipairs({ EXT, ENGINE_EXT }) do
		for _, existing in ipairs(ListSaves(ext)) do
			if existing == saveName then return true end
		end
	end
	return false
end

local function Ask(text)
	handle.confirm = text; shown.confirm = text
end

local function DoSave(overwrite)
	Spring.SendLuaRulesMsg("indsave " .. name) -- the in-game save: the text arrives in IndustrySaveFile
	-- the engine will not replace a save of the same name unless told to: the syntax is
	-- /save <filename> -y, with the flag AFTER the name (before it, "-y" is taken as the filename)
	Spring.SendCommands("save " .. name .. (overwrite and " -y" or "")) -- loadable from any session
end

-- (called from the document as widget:Save())
function widget.Save()
	widget.StopEditing()
	if not ValidName(name) then
		Say("Names can use letters, digits, - and _")
		return
	end
	if Exists(name) then
		Ask("Overwrite '" .. name .. "'?")
		return
	end
	DoSave(false)
end

-- (called from the document as widget:ConfirmOverwrite() / widget:CancelOverwrite())
function widget.ConfirmOverwrite()
	if shown.confirm == "" then return end
	Ask("")
	if ValidName(name) then DoSave(true) end
end

function widget.CancelOverwrite()
	Ask("")
	Say("Not saved")
end

-- (called from the document as widget:ToggleList())
function widget.ToggleList()
	if not handle then return end
	widget.StopEditing()
	local open = not shown.open
	if open then Refresh() end
	handle.open = open; shown.open = open
end

-- (called from the document as widget:LoadSave('name'))
function widget.LoadSave(a, b)
	local name = type(a) == "string" and a or b
	if not ValidName(name) then return end
	local file, err = io.open(DIR .. name .. EXT, "rb")
	if not file then
		Say("Could not read '" .. name .. "': " .. tostring(err))
		return
	end
	local text = file:read("*all")
	file:close()
	local hex = text:gsub(".", function(c) return string.format("%02x", c:byte()) end)
	local n = math.max(math.ceil(#hex / CHUNK), 1)
	for i = 1, n do
		Spring.SendLuaRulesMsg(string.format("indload %s %d %d %s", name, i, n, hex:sub((i - 1) * CHUNK + 1, i * CHUNK)))
	end
	Say("Loading '" .. name .. "'...")
	SetName(name)
	handle.open = false; shown.open = false
end

-- The start script that loads an engine save. Spring.Restart ignores its first argument (the engine
-- source: "same as Reload now, cl-args are always ignored") and with an empty script it drops back to
-- the menu, which is what the old Spring.Restart(path, "") did. A script with SaveFile makes the
-- engine continue that save (doc/StartScriptFormat.txt: "SaveFile=save.ssf;  // if set this game is
-- a continuation of a saved game", in the [GAME] section, which the script must have). The file is
-- found as "Saves/<name>.ssf" through the data directories, so no absolute path is needed.
-- It also names the local player (MyPlayerName): the save carries its own players, and the engine
-- finds which of them is us by name. Without one the engine uses its default name, matches nobody,
-- and we come back as a spectator: no control of the team, every unit flashing on the minimap.
local function MyName()
	local name = Spring.GetPlayerInfo and Spring.GetMyPlayerID and Spring.GetPlayerInfo(Spring.GetMyPlayerID(), false)
	if type(name) ~= "string" then return nil end
	name = name:gsub("[;{}%c]", "") -- (those would end the line or the section in the script)
	return name ~= "" and name or nil
end

local function EngineSaveScript(name)
	local me = MyName()
	return "[GAME]\n{\n\tSaveFile=" .. DIR .. name .. ENGINE_EXT .. ";\n"
		.. (me and ("\tMyPlayerName=" .. me .. ";\n") or "") .. "}\n"
end
widget.EngineSaveScript = EngineSaveScript

-- (called from the document as widget:LoadEngineSave('name')): restarts the engine on the save
function widget.LoadEngineSave(a, b)
	local name = type(a) == "string" and a or b
	if not ValidName(name) then return end
	Spring.Echo("[industry] restarting the engine on " .. DIR .. name .. ENGINE_EXT)
	Say("Restarting on '" .. name .. "'...")
	local ok, err = pcall(Spring.Restart, "", EngineSaveScript(name))
	if not ok then
		Say("Could not restart: " .. tostring(err))
	end
end

function widget:Initialize()
	if not RmlUi then return end
	pcall(RmlUi.LoadFontFace, FONT, true)
	context = RmlUi.GetContext and RmlUi.GetContext("industry") or nil
	context = context or RmlUi.CreateContext("industry")
	if not context then
		Spring.Echo("[industry] save panel: could not create an RmlUi context")
		return
	end
	local _, vsy = Spring.GetViewGeometry()
	pcall(function() context.dp_ratio = math.max(vsy / 1080, 0.75) end)
	handle = context:OpenDataModel("industry_saves", shown)
	if not handle then
		Spring.Echo("[industry] save panel: could not open the data model")
		return
	end
	document = context:LoadDocument("LuaUI/Widgets/gui_save_load.rml", widget)
	if not document then
		Spring.Echo("[industry] save panel: could not load the document")
		return
	end
	document:Show()
	ShowName()
	widgetHandler:RegisterGlobal("IndustrySaveFileUI", IndustrySaveFile)
	widgetHandler:RegisterGlobal("IndustryLoadResultUI", IndustryLoadResult)
	Refresh()
	Spring.Echo("[industry] save panel: ready")
end

function widget:Shutdown()
	if widgetHandler.DeregisterGlobal then
		widgetHandler:DeregisterGlobal("IndustrySaveFileUI")
		widgetHandler:DeregisterGlobal("IndustryLoadResultUI")
	end
	if context and handle then context:RemoveDataModel("industry_saves") end
	if document then document:Close() end
	document, handle = nil, nil
end
