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

-- Save writes Saves/<name>.ssf with the engine's own /save (see game_saveload.lua for what is
-- in it). Loading is done by starting the engine on that file, which is what works, so Load
-- calls Spring.Restart with the file as the command line. Not yet tried in the engine.
-- Shares the "industry" RmlUi context with the other panels.

local FONT = "fonts/FreeSansBold.otf"
local QUICK = "quicksave" -- the one the Save button overwrites

local context, document, handle
local shown = { saves = "", open = false, message = "" }

local function Say(text)
	if not handle then return end
	handle.message = text; shown.message = text
end

-- The names of the saves in the Saves folder, newest first
local function ListSaves()
	local files = {}
	local ok, list = pcall(VFS.DirList, "Saves/", "*.ssf", VFS.RAW)
	if not ok or not list then return files end
	for _, path in ipairs(list) do
		local name = path:match("([^/\\]+)%.ssf$")
		-- only plain names can go safely into the document's onclick
		if name and name:match("^[%w_%-]+$") then files[#files + 1] = name end
	end
	table.sort(files, function(a, b)
		local ta = (VFS.GetFileModTime and VFS.GetFileModTime("Saves/" .. a .. ".ssf", VFS.RAW)) or 0
		local tb = (VFS.GetFileModTime and VFS.GetFileModTime("Saves/" .. b .. ".ssf", VFS.RAW)) or 0
		if ta ~= tb then return ta > tb end
		return a < b
	end)
	return files
end

local function Refresh()
	if not handle then return end
	local rows = {}
	for _, name in ipairs(ListSaves()) do
		rows[#rows + 1] = string.format('<div class="save" onclick="widget:LoadSave(\'%s\')">%s</div>', name, name)
	end
	local markup = #rows > 0 and table.concat(rows) or '<div class="none">No saves yet</div>'
	if markup ~= shown.saves then handle.saves = markup; shown.saves = markup end
end

-- (called from the document as widget:Save())
function widget.Save()
	Spring.SendCommands("save -y " .. QUICK)
	Say("Saved '" .. QUICK .. "'")
	Refresh()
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
	if type(name) ~= "string" or not name:match("^[%w_%-]+$") then return end
	Say("Loading '" .. name .. "'...")
	Spring.Echo("[industry] loading save '" .. name .. "' by restarting the engine on it")
	local ok, err = pcall(Spring.Restart, "Saves/" .. name .. ".ssf", "")
	if not ok then
		Say("Could not load: " .. tostring(err))
		Spring.Echo("[industry] Spring.Restart failed: " .. tostring(err))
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
	Refresh()
	Spring.Echo("[industry] save panel: ready")
end

function widget:Shutdown()
	if context and handle then context:RemoveDataModel("industry_saves") end
	if document then document:Close() end
	document, handle = nil, nil
end
