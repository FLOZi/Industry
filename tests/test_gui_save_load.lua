-- texlua tests/test_gui_save_load.lua
-- The save panel's widget: the engine command it sends. The engine's syntax is
-- /save <filename> -y (flag after the name; before it "-y" becomes the filename).
local failed = 0
local function check(cond, msg) if not cond then failed = failed + 1; print("FAIL " .. msg) end end

local existing, sent, luamsgs = {}, {}, {}
local restarted
local model = {}
local doc = { Show = function() end, Close = function() end }
local ctx = {
	OpenDataModel = function(_, _, t) model = t; return t end,
	LoadDocument = function() return doc end,
	RemoveDataModel = function() end,
	IsMouseInteracting = function() return false end,
}
local env = setmetatable({
	widget = {},
	widgetHandler = { RegisterGlobal = function() end, DeregisterGlobal = function() end },
	RmlUi = { LoadFontFace = function() end, GetContext = function() return ctx end },
	VFS = {
		RAW = 1,
		DirList = function(_, pattern)
			local ext, list = pattern:sub(2), {}
			for _, f in ipairs(existing) do
				if f:sub(-#ext) == ext then list[#list + 1] = "Saves/" .. f end
			end
			return list
		end,
	},
	Spring = {
		SendCommands = function(c) sent[#sent + 1] = c end,
		SendLuaRulesMsg = function(m) luamsgs[#luamsgs + 1] = m end,
		GetViewGeometry = function() return 1920, 1080 end,
		Echo = function() end,
		Restart = function(a, b) restarted = { a, b } end,
		GetMyPlayerID = function() return 3 end,
		GetPlayerInfo = function(id) if id == 3 then return playerName end end,
	},
}, { __index = _G })
playerName = "[SPR] Fl;o{Z}i"
local path = "LuaUI/Widgets/gui_save_load.lua"
local chunk
if setfenv then chunk = setfenv(assert(loadfile(path)), env) else chunk = assert(loadfile(path, "t", env)) end
chunk()
local widget = env.widget
widget:Initialize()

-- no save of that name: plain save, no flag
widget.Save()
check(sent[1] == "save quicksave", "new save sends 'save quicksave', got " .. tostring(sent[1]))
check(luamsgs[1] == "indsave quicksave", "in-game save asked for")

-- an engine save exists: Save only asks; confirming sends the flag AFTER the name
existing = { "quicksave.ssf" }
sent = {}
widget.Save()
check(#sent == 0, "existing save is not sent before confirmation")
check(model.confirm ~= "", "overwrite prompt shown")
widget.ConfirmOverwrite()
check(sent[1] == "save quicksave -y", "overwrite sends 'save quicksave -y', got " .. tostring(sent[1]))

-- cancelling sends nothing
sent = {}
widget.Save(); widget.CancelOverwrite()
check(#sent == 0, "cancel sends nothing")

-- loading an engine save: Spring.Restart ignores its first argument and an empty script means the
-- menu, so the script itself must carry the save (doc/StartScriptFormat.txt: [GAME] { SaveFile=...; })
widget.LoadEngineSave("quicksave")
check(restarted ~= nil, "engine load calls Spring.Restart")
check(restarted and restarted[2] == "[GAME]\n{\n\tSaveFile=Saves/quicksave.ssf;\n\tMyPlayerName=[SPR] FloZi;\n}\n",
	"start script is a [GAME] section with SaveFile and our name, got " .. tostring(restarted and restarted[2]))
restarted = nil
playerName = nil -- no name known: the script is as before
widget.LoadEngineSave("quicksave")
check(restarted and restarted[2] == "[GAME]\n{\n\tSaveFile=Saves/quicksave.ssf;\n}\n", "without a name, none is given")
restarted = nil
widget.LoadEngineSave("bad name; x")
check(restarted == nil, "invalid names never reach the engine")

print(failed == 0 and "gui_save_load: ok" or (failed .. " failed"))
