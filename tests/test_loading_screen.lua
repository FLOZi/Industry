-- The loading screen (LuaIntro/Addons/main.lua): where the picture and its bar land in windows of different shapes.
-- From the repo root:  texlua tests/test_loading_screen.lua
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function near(a, b, by, msg) if math.abs(a - b) > by then error((msg or "") .. " expected about " .. b .. " got " .. a, 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end

-- Draws one frame in a window of w x h, and gives back all that was drawn, in pixels from the bottom left
local function Draw(w, h, progress, noFont)
	local seen, stack = {rects = {}, pictures = {}, texts = {}}, {}
	local m = {w, h, 0, 0}
	local function At(x, y) return x * m[1] + m[3], y * m[2] + m[4] end
	local font = {SetTextColor = function() end, SetOutlineColor = function() end,
		Print = function(_, text, x, y) local X, Y = At(x, y); seen.texts[#seen.texts + 1] = {text = text, x = X, y = Y} end}
	local gl = setmetatable({
		LoadFont = function() if noFont then error("no such font") end return font end,
		GetViewSizes = function() return w, h end,
		PushMatrix = function() stack[#stack + 1] = {unpack and unpack(m) or table.unpack(m)} end,
		PopMatrix = function() m = table.remove(stack) end,
		Scale = function(x, y) m[1], m[2] = m[1] * x, m[2] * y end,
		Translate = function(x, y) m[3], m[4] = At(x, y) end,
		Texture = function(name) return name and true end,
		TexRect = function(a, b, c, d) local x, y = At(a, b); local X, Y = At(c, d); seen.pictures[#seen.pictures + 1] = {x, y, X, Y} end,
		Rect = function(a, b, c, d) local x, y = At(a, b); local X, Y = At(c, d); seen.rects[#seen.rects + 1] = {x, y, X, Y} end,
		BeginEnd = function(_, fn) fn() end,
	}, {__index = function() return function() end end})
	local addon = {}
	local env = setmetatable({addon = addon, gl = gl, GL = {}, SG = {GetLoadProgress = function() return progress end}}, {__index = _G})
	assert(loadfile("LuaIntro/Addons/main.lua", "t", env))()
	addon.LoadProgress("Loading Map Tiles")
	addon.DrawLoadScreen()
	truthy(#stack == 0, "the matrices are put back")
	addon.Shutdown()
	return seen
end

for _, size in ipairs{{1920, 1080}, {1680, 979}, {1280, 800}, {1024, 768}, {2560, 1080}, {3440, 1440}, {800, 1000}} do
	local w, h = size[1], size[2]
	test(w .. " x " .. h, function()
		local seen = Draw(w, h, .17)
		local l, b, r, t = w, h, 0, 0
		for _, p in ipairs(seen.pictures) do l, b, r, t = math.min(l, p[1]), math.min(b, p[2]), math.max(r, p[3]), math.max(t, p[4]) end
		truthy(l <= .01 and b <= .01 and r >= w - .01 and t >= h - .01, "the window is covered")
		local p = seen.pictures[1]
		near((p[3] - p[1]) / (p[4] - p[2]), 16 / 9, .001, "the picture keeps its shape")
		truthy(p[1] + 95 * (p[3] - p[1]) / 1920 >= 0, "the ends of the ribbon are not cut off")
		truthy(p[2] >= -.01 and p[4] <= h + .01, "nor its top and bottom")
		for _, q in ipairs(seen.rects) do
			truthy(q[1] >= 0 and q[3] <= w, "the bar is in the window")
			near((q[1] + q[3]) / 2, w / 2, .01, "and in the middle")
			truthy((q[4] - p[2]) / (p[4] - p[2]) < 1 - 957 / 1080, "and below the ribbon")
		end
		truthy(seen.texts[1].text == "17%" and seen.texts[2].text == "Loading Map Tiles", "the words")
	end)
end
test("a map not loaded before has no percentage", function() truthy(Draw(1920, 1080, -1).texts[1].text == "Loading...") end)
test("no font: still a picture and a bar", function() local s = Draw(1920, 1080, .5, true); truthy(#s.rects == 3 and #s.pictures == 1 and #s.texts == 0) end)
print(("loading screen: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
