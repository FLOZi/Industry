if addon.InGetInfo then
	return {
		name    = "Main",
		desc    = "The title picture, with a brass loading bar below its ribbon. Stands in for the engine's own LuaIntro/Addons/main.lua",
		author  = "Claude, for Industry",
		date    = "2026-12-30",
		license = "GPL v2 or later",
		layer   = 0,
		depend  = {"LoadProgress"},
		enabled = true,
	}
end

-- The picture is made by Tools/art/title/title.py (title_loading). Everything is placed in its units, 1920 x 1080 from the
-- bottom left, so that the bar stays under the ribbon whatever the shape of the window
local PICTURE = ":lc:LuaIntro/Images/title.jpg"
local FONT, SPARE_FONT = "LuaIntro/Fonts/texgyreschola-bold.otf", "FreeSansBold.otf"
local WIDTH, HEIGHT = 1920, 1080
local MARGIN = 90          -- how much of each side may be lost, in a window that is squarer than the picture, before it is shrunk to fit
local BAR = {x = 480, y = 58, w = 960, h = 34}

local NIGHT   = {0.020, 0.031, 0.051, 1}
local TROUGH  = {0.075, 0.110, 0.169, 1}
local GOLD    = {0.878, 0.635, 0.227, 1}
local RIVET   = {0.659, 0.416, 0.110, 1}
local LIGHT   = {0.914, 0.706, 0.353, 1}
local DARK    = {0.576, 0.329, 0.102, 1}
local CREAM   = {0.957, 0.910, 0.800, 1}
local MESSAGE = {0.788, 0.718, 0.549, 1}

local message = ""

function addon.LoadProgress(text, replaceLastLine)
	message = text or ""
end

local function LoadFont(name)
	local ok, font = pcall(gl.LoadFont, name, 48, 6, 6)
	return ok and font or nil
end
local font = LoadFont(FONT) or LoadFont(SPARE_FONT)

local function Rect(x, y, w, h, colour)
	gl.Color(colour)
	gl.Rect(x, y, x + w, y + h)
end

local function Print(text, x, y, size, colour)
	font:SetTextColor(colour)
	font:SetOutlineColor(NIGHT)
	font:Print(text, x, y, size, "oc")
end

-- How big a unit of the picture is, and where its bottom left corner goes, in pixels
local function Place(vsx, vsy)
	local scale = math.min(vsy / HEIGHT, vsx / (WIDTH - 2 * MARGIN))
	return scale, (vsx - WIDTH * scale) / 2, (vsy - HEIGHT * scale) / 2
end

local function DrawPicture(left, bottom, right, top)
	-- what lies beyond the picture is its own edge, drawn out
	gl.Color(1, 1, 1, 1)
	if not gl.Texture(PICTURE) then return end
	local u, v = 1 / WIDTH, 1 / HEIGHT
	gl.TexRect(0, 0, WIDTH, HEIGHT)
	if left < 0 then
		gl.TexRect(left, 0, 0, HEIGHT, u, 1, u, 0)
		gl.TexRect(WIDTH, 0, right, HEIGHT, 1 - u, 1, 1 - u, 0)
	end
	if bottom < 0 then
		gl.TexRect(0, bottom, WIDTH, 0, 0, 1 - v, 1, 1 - v)
		gl.TexRect(0, HEIGHT, WIDTH, top, 0, v, 1, v)
	end
	gl.Texture(false)
end

local function DrawBar(progress)
	local x, y, w, h = BAR.x, BAR.y, BAR.w, BAR.h
	Rect(x - 6, y - 6, w + 12, h + 12, NIGHT)
	Rect(x - 3, y - 3, w + 6, h + 6, GOLD)
	Rect(x, y, w, h, TROUGH)
	local done = w * math.max(0, math.min(1, progress))
	if done > 0 then
		gl.BeginEnd(GL.QUADS, function()
			gl.Color(DARK)
			gl.Vertex(x, y)
			gl.Vertex(x + done, y)
			gl.Color(LIGHT)
			gl.Vertex(x + done, y + h)
			gl.Vertex(x, y + h)
		end)
	end
	for _, cx in ipairs{x - 20, x + w + 20} do                           -- a rivet at each end
		gl.Color(RIVET)
		gl.BeginEnd(GL.TRIANGLE_FAN, function()
			for i = 0, 15 do gl.Vertex(cx + 5 * math.cos(i * math.pi / 8), y + h / 2 + 5 * math.sin(i * math.pi / 8)) end
		end)
	end
	if font then
		-- until this map has been loaded once, there is no telling how long it takes
		Print(progress >= 0 and ("%.0f%%"):format(progress * 100) or "Loading...", x + w / 2, y + 9, 24, CREAM)
		Print(message, x + w / 2, y - 32, 21, MESSAGE)
	end
	gl.Color(1, 1, 1, 1)
end

function addon.DrawLoadScreen()
	local vsx, vsy = gl.GetViewSizes()
	local scale, ox, oy = Place(vsx, vsy)
	gl.PushMatrix()
	gl.Scale(1 / vsx, 1 / vsy, 1)                                         -- the engine's units are the whole window, 0 to 1
	gl.Translate(ox, oy, 0)
	gl.Scale(scale, scale, 1)
	DrawPicture(-ox / scale, -oy / scale, (vsx - ox) / scale, (vsy - oy) / scale)
	DrawBar(SG.GetLoadProgress())
	gl.PopMatrix()
end

function addon.Shutdown()
	gl.DeleteTexture(PICTURE)
	if font then gl.DeleteFont(font) end
end
