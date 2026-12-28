function widget:GetInfo()
	return {
		name    = "Industry save and load",
		desc    = "RmlUi panel: save the game, and load a save by restarting the engine on it",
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
--     anywhere, but loading means starting the engine on it (Spring.Restart), which is slower.
-- Not yet tried in the engine. Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"
local DIR, EXT, ENGINE_EXT = "Saves/", ".isave", ".ssf"
local CHUNK = 6000 -- hex digits to a message

local context, document, handle
local shown = { saves = "", engineSaves = "", open = false, message = "", name = "quicksave" }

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

-- (called from the document as widget:Save())
function widget.Save()
	local name = shown.name
	if handle and handle.name then name = handle.name end -- what is in the text box now
	name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
	if not ValidName(name) then
		Say("Names can use letters, digits, - and _")
		return
	end
	Spring.SendLuaRulesMsg("indsave " .. name) -- the in-game save: the text arrives in IndustrySaveFile
	Spring.SendCommands("save -y " .. name) -- the engine's, loadable from any session
end

-- (called from the document as widget:ToggleList())
function widget.ToggleList()
	if not handle then return end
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
	handle.name = name; shown.name = name
	handle.open = false; shown.open = false
end

-- (called from the document as widget:LoadEngineSave('name')): restarts the engine on the file
function widget.LoadEngineSave(a, b)
	local name = type(a) == "string" and a or b
	if not ValidName(name) then return end
	local path = DIR .. name .. ENGINE_EXT
	-- the new engine may not start in the folder this one did, so give it the whole path if we can
	if VFS.GetFileAbsolutePath then
		local ok, absolute = pcall(VFS.GetFileAbsolutePath, path, VFS.RAW)
		if ok and type(absolute) == "string" and absolute ~= "" then path = absolute end
	end
	Spring.Echo("[industry] restarting the engine on " .. path)
	Say("Restarting on '" .. name .. "'...")
	local ok, err = pcall(Spring.Restart, path, "")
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
