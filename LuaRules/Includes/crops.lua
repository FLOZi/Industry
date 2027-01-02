--------------------------------------------------------------------------------
-- Standing corn, for LuaRules/Gadgets/gfx_fields.lua, which tells it what it is told itself. Unsynced.
--   local crops = Crops.New()          nil if it can't be drawn here (the log says why): the furrows alone then show how a field is
--   crops:Field(oid, state, growth, name, rows)   all about a field: replaces what there was. rows: for each furrow
--                                      { corners (8 numbers), part =, fromStart =, skipped = }, as FieldFurrows has them
--   crops:Worked(oid, row, unitID)     that row has changed; and who is at work on it, if anyone is: the edge goes with them from then on, as
--                                      it is told of their progress only now and then
--   crops:Growth(oid, growth)          0 to 100
--   crops:Gone(oid)
--   crops:Working()                    false if something went wrong, and it has been switched off
--   crops:Draw()                       in DrawWorldPreUnit
--   crops:Delete()                     in Shutdown
-- Each row is covered with patches of cards (cropmesh.lua), one instance each, with what part of it has been worked; the shader
-- (LuaRules/Shaders/crops.*) makes of them stubble, young corn in its lines, green ears or ripe ones, has them blow in the wind, and
-- has whoever walks there part them. It is the game's own, and has nothing to do with the engine's grass.
-- A new crop: a row of the picture (Tools/art/crops/paint.py), and a line in KINDS.
--------------------------------------------------------------------------------

local CropMesh = VFS.Include("LuaRules/Includes/cropmesh.lua", nil, VFS.ZIP)

local PICTURE = "unittextures/crops.png"
-- line: its row of cells in the picture; high: elmos it stands when ripe
local KINDS = {
	wheat = { line = 0, high = 11 },
	barley = { line = 1, high = 9 },
}
local FALLOW, SOWING, GROWING, HARVESTING = 0, 1, 2, 3 -- Field.state
local NOTHING, STUBBLE, CROP = 0, 1, 2
-- what is where they have worked, and where they have not
local LOOKS = {
	[FALLOW] = { STUBBLE, STUBBLE }, [SOWING] = { NOTHING, STUBBLE }, [GROWING] = { CROP, CROP }, [HARVESTING] = { STUBBLE, CROP },
}
local LONG = 16              -- elmos of row to a patch
local INSET = 2              -- elmos short of the ends of a row
local COLUMNS = 4            -- a slanting end is filled with narrower strips, this many to a row
local FLOATS = 8             -- to a patch
-- how far in front of them is the edge of what they have worked: where the scythe swings (and as much as the corn leans over its edge)
local REACH = { [SOWING] = 2, [HARVESTING] = 7 }
local ASIDE, BEHIND, AHEAD = 12, 10, 30 -- elmos: they are at work on a row if they are this near it, and the edge as it was last told
local GROW = 0.10            -- how much of its growth it can show in a second (it is told only at every twentieth)
local NEAR, FAR, LEAST = 900, 3000, 0.4 -- elmos from the camera at which it begins to be thinned out, and is thinnest, and to what
local PARTED, MOST_FOLK, FOLK_FAR = 6.5, 16, 1500 -- elmos round each of those walking in it; as many as the shader takes; not from further off

local Crops = {}
Crops.__index = Crops

-- Nothing that goes wrong here may stop the fields, or the rest of the gadgets
local function Safely(self, what, ...)
	if self.broken then return end
	local ok, problem = pcall(Crops[what], self, ...)
	if not ok then
		self.broken = true
		if what == "Draw" then Crops.After() end -- (it may have stopped half way)
		Spring.Echo("[fields] the standing corn is switched off: " .. what .. ": " .. tostring(problem))
	end
end

local function Say(text) Spring.Echo("[fields] no standing corn, only furrows: " .. text) end

local function New()
	if not (gl and gl.GetVBO and gl.GetVAO and gl.CreateShader) then
		Say("the engine or the graphics card can't")
		return nil
	end
	local LuaShader = gl.LuaShader or VFS.Include("modules/graphics/LuaShader.lua")
	local defs = LuaShader.GetEngineUniformBufferDefs()
	local function Source(path)
		-- (a function, as the definitions would be searched for % if they were a string; and not LuaShader.CheckShaderUpdates, which wants
		-- a string.lines that only some games have)
		return (VFS.LoadFile(path, VFS.ZIP):gsub("//__ENGINEUNIFORMBUFFERDEFS__", function() return defs end))
	end
	local shader = LuaShader({
		vertex = Source("LuaRules/Shaders/crops.vert.glsl"), fragment = Source("LuaRules/Shaders/crops.frag.glsl"),
		uniformInt = { picture = 0, heightTex = 1, shadowTex = 2 },
	}, "Standing corn")
	if shader:Initialize() ~= true then
		Say("its shader did not compile")
		return nil
	end
	local vertices, indices, standing = CropMesh.Make()
	local vbo, ibo = gl.GetVBO(GL.ARRAY_BUFFER, false), gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false)
	if not vbo or not ibo then
		Say("no room for its shapes")
		return nil
	end
	vbo:Define(#vertices / CropMesh.FLOATS, { { id = 0, name = "foot", size = 4 }, { id = 1, name = "tip", size = 3 }, { id = 2, name = "card", size = 2 } })
	vbo:Upload(vertices)
	ibo:Define(#indices)
	ibo:Upload(indices)
	return setmetatable({ shader = shader, vbo = vbo, ibo = ibo, indices = #indices, standing = standing, fields = {} }, Crops)
end

local Guard = {}
Guard.__index = Guard
for _, what in ipairs({ "Field", "Worked", "Growth", "Gone", "Draw", "Delete" }) do
	Guard[what] = function(self, ...) Safely(self.crops, what, ...) end
end
function Guard:Working() return not self.crops.broken end

function Crops.New()
	local ok, crops = pcall(New)
	if not ok then
		Say(tostring(crops))
		return nil
	end
	return crops and setmetatable({ crops = crops }, Guard)
end

-- PATCHES

-- A row as the patches are laid on it: where it starts, which way it goes and how long it is down the middle
local function Line(c)
	local ax, az, bx, bz = (c[1] + c[7]) / 2, (c[2] + c[8]) / 2, (c[3] + c[5]) / 2, (c[4] + c[6]) / 2
	local long = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	if long < 1 then return nil end
	return { x = ax, z = az, dx = (bx - ax) / long, dz = (bz - az) / long, long = long }
end

-- The patches of a row, as { middle along it, middle across it, how wide, how long }
function Crops.Lay(c)
	local line = Line(c)
	if not line then return {}, nil end
	local function At(i) -- a corner: how far along, and across
		local x, z = c[i] - line.x, c[i + 1] - line.z
		return x * line.dx + z * line.dz, x * line.dz - z * line.dx
	end
	local l1, a1 = At(1); local l2, a2 = At(3); local r2, b2 = At(5); local r1, b1 = At(7)
	local left, right = (a1 + a2) / 2, (b1 + b2) / 2
	local patches = {}
	local function Fill(from, to, across, width)
		local long = to - from
		if long < 2 then return end
		local n = math.max(math.floor(long / LONG + 0.5), 1)
		for i = 1, n do patches[#patches + 1] = { from + long * (i - 0.5) / n, across, width, long / n } end
	end
	local from, to = math.max(l1, r1) + INSET, math.min(l2, r2) - INSET -- it is square between these
	local wide = math.abs(right - left)
	if to - from < 2 then -- all slant
		from, to = (from + to) / 2, (from + to) / 2
	else
		Fill(from, to, (left + right) / 2, wide)
	end
	for i = 1, COLUMNS do -- and what is over, if an end slants
		local t = (i - 0.5) / COLUMNS
		local across, first, last = left + (right - left) * t, l1 + (r1 - l1) * t + INSET, l2 + (r2 - l2) * t - INSET
		if math.abs(l1 - r1) > 2 then Fill(first, math.min(from, last), across, wide / COLUMNS) end
		if math.abs(l2 - r2) > 2 then Fill(math.max(to, first), last, across, wide / COLUMNS) end
	end
	return patches, line
end

local function Clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Which part of each of its patches has been worked, and whether it was sown at all
local function Work(field, number)
	local row = field.rows[number]
	local laid = field.laid[number]
	if not laid or not laid.line then return end
	local edge = math.max(row.part * laid.line.long, row.edge or 0)
	local from, to = 0, edge
	if not row.fromStart then from, to = laid.line.long - edge, laid.line.long end
	local data = field.data
	for i, p in ipairs(laid.patches) do
		local at = (laid.first + i - 1) * FLOATS
		data[at + 5] = row.skipped and -p[3] or p[3]
		if edge <= 0 then
			data[at + 7], data[at + 8] = -1, -1
		else
			-- (a patch from one end of the row is worked to its very edge, as the crop stops short of the fence)
			local a, b = (from - p[1]) / p[4], (to - p[1]) / p[4]
			if from <= 0 then a = -1 end
			if to >= laid.line.long then b = 1 end
			data[at + 7], data[at + 8] = Clamp(a, -1, 1), Clamp(b, -1, 1)
		end
	end
	field.worked[number] = true
end

-- Brings the edge of what has been worked up to whoever is at work on a row
local function Follow(field)
	local reach = REACH[field.state]
	if not reach then return end
	for number, unitID in pairs(field.at) do
		local row, line = field.rows[number], field.laid[number].line
		local x, _, z = Spring.GetUnitViewPosition(unitID)
		if not x or not line or row.part >= 1 or row.skipped then
			field.at[number] = nil
		else
			local along = (x - line.x) * line.dx + (z - line.z) * line.dz
			local aside = math.abs((x - line.x) * line.dz - (z - line.z) * line.dx)
			if not row.fromStart then along = line.long - along end
			local told = row.part * line.long
			if aside < ASIDE and along > told - BEHIND and along < told + AHEAD and along + reach > (row.edge or 0) + 0.25 then
				row.edge = math.min(along + reach, line.long) -- (never back again: what is cut is cut)
				Work(field, number)
			end
		end
	end
end

function Crops:Field(oid, state, growth, name, rows)
	local before = self.fields[oid]
	self:Gone(oid)
	local kind = KINDS[name] or KINDS.wheat
	local field = { state = state, growth = growth / 100, shown = growth / 100, kind = kind, rows = rows, laid = {}, data = {}, count = 0, worked = {}, at = {}, changed = true }
	if before and state == GROWING and before.state == GROWING then field.shown = before.shown end
	if state == HARVESTING then field.growth, field.shown = 1, before and before.state == GROWING and before.shown or 1 end
	local x1, z1, x2, z2 = math.huge, math.huge, -math.huge, -math.huge
	for number, row in ipairs(rows) do
		local patches, line = Crops.Lay(row.corners)
		field.laid[number] = { patches = patches, line = line, first = field.count }
		for _, p in ipairs(patches) do
			local x = line.x + line.dx * p[1] + line.dz * p[2]
			local z = line.z + line.dz * p[1] - line.dx * p[2]
			local at = field.count * FLOATS
			local data = field.data
			data[at + 1], data[at + 2], data[at + 3], data[at + 4] = x, z, line.dx, line.dz
			data[at + 5], data[at + 6], data[at + 7], data[at + 8] = p[3], p[4], -1, -1
			field.count = field.count + 1
			x1, z1, x2, z2 = math.min(x1, x), math.min(z1, z), math.max(x2, x), math.max(z2, z)
		end
		Work(field, number)
	end
	if field.count == 0 then return end
	field.box = { x1 - 12, z1 - 12, x2 + 12, z2 + 12 }
	field.x, field.z = (x1 + x2) / 2, (z1 + z2) / 2
	field.radius = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) / 2 + 40
	field.vbo = gl.GetVBO(GL.ARRAY_BUFFER, true)
	field.vao = gl.GetVAO()
	if not field.vbo or not field.vao then return end
	field.vbo:Define(field.count, { { id = 3, name = "patchAt", size = 4 }, { id = 4, name = "patchIs", size = 4 } })
	field.vao:AttachVertexBuffer(self.vbo)
	field.vao:AttachInstanceBuffer(field.vbo)
	field.vao:AttachIndexBuffer(self.ibo)
	self.fields[oid] = field
end

function Crops:Worked(oid, number, unitID)
	local field = self.fields[oid]
	if field and field.rows[number] then
		field.at[number] = unitID and unitID >= 0 and unitID or nil
		Work(field, number)
	end
end

function Crops:Growth(oid, growth)
	local field = self.fields[oid]
	if field then field.growth = growth / 100 end
end

function Crops:Gone(oid)
	local field = self.fields[oid]
	if not field then return end
	field.vao:Delete()
	field.vbo:Delete()
	self.fields[oid] = nil
end

-- DRAWING

-- Puts the graphics back as they were
function Crops.After()
	gl.UseShader(0)
	for i = 0, 2 do gl.Texture(i, false) end
	gl.Culling(false)
	gl.Blending(true)
	gl.DepthMask(false)
	gl.DepthTest(false)
end

local folk = {}
local function Folk(field, near)
	for i = 1, MOST_FOLK * 3 do folk[i] = 0 end
	if not near then return folk end
	local box, n = field.box, 0
	for _, unitID in ipairs(Spring.GetUnitsInRectangle(box[1], box[2], box[3], box[4])) do
		local def = UnitDefs[Spring.GetUnitDefID(unitID) or -1]
		if def and def.canMove then
			local x, _, z = Spring.GetUnitViewPosition(unitID)
			if x then
				folk[n * 3 + 1], folk[n * 3 + 2], folk[n * 3 + 3] = x, z, PARTED
				n = n + 1
				if n == MOST_FOLK then break end
			end
		end
	end
	return folk
end

function Crops:Draw()
	local now = Spring.GetGameSeconds()
	local gone = Clamp(now - (self.at or now), 0, 1)
	self.at = now
	local drawing = false
	local shader = self.shader
	local cx, cy, cz = Spring.GetCameraPosition()
	for _, field in pairs(self.fields) do
		if field.shown > field.growth then field.shown = field.growth end
		field.shown = math.min(field.growth, field.shown + GROW * gone)
		Follow(field)
		local y = Spring.GetGroundHeight(field.x, field.z)
		if Spring.IsSphereInView(field.x, y, field.z, field.radius) then
			if not drawing then
				drawing = true
				gl.DepthTest(GL.LEQUAL)
				gl.DepthMask(true)
				gl.Culling(false)
				gl.Blending(false)
				gl.Texture(0, PICTURE)
				gl.Texture(1, "$heightmap")
				local shadows = Spring.HaveShadows()
				gl.Texture(2, shadows and "$shadow" or false)
				shader:Activate()
				shader:SetUniform("shadows", shadows and 1 or 0)
			end
			if field.changed then
				field.vbo:Upload(field.data)
				field.changed, field.worked = false, {}
			end
			for number in pairs(field.worked) do -- (only the rows that have changed)
				local laid = field.laid[number]
				if #laid.patches > 0 then field.vbo:Upload(field.data, nil, laid.first, laid.first * FLOATS + 1, (laid.first + #laid.patches) * FLOATS) end
				field.worked[number] = nil
			end
			local far = math.max(math.sqrt((cx - field.x) ^ 2 + (cy - y) ^ 2 + (cz - field.z) ^ 2) - field.radius, 0)
			local looks = LOOKS[field.state] or LOOKS[FALLOW]
			shader:SetUniform("crop", field.kind.line, field.kind.high, field.shown, 1)
			shader:SetUniform("looks", looks[1], looks[2])
			shader:SetUniformFloatArray("folk", Folk(field, far < FOLK_FAR))
			local part = 1 - (1 - LEAST) * Clamp((far - NEAR) / (FAR - NEAR), 0, 1)
			local cards = math.floor(self.standing / 12 * part + 0.5) * 12 -- (12 to a card)
			field.vao:DrawElements(GL.TRIANGLES, cards, 0, field.count, 0, 0)
			if looks[1] == CROP or looks[2] == CROP then
				field.vao:DrawElements(GL.TRIANGLES, self.indices - self.standing, self.standing, field.count, 0, 0)
			end
		end
	end
	if drawing then
		shader.active = false
		Crops.After()
	end
end

function Crops:Delete()
	for oid in pairs(self.fields) do self:Gone(oid) end
	self.vbo:Delete()
	self.ibo:Delete()
	self.shader:Delete()
	gl.DeleteTexture(PICTURE)
end

return Crops
