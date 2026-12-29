function gadget:GetInfo()
	return {
		name = "Carried things",
		desc = "Draws what folk carry, on a piece of their model",
		author = "FLOZi",
		date = "29 December 2026",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true
	}
end

if (gadgetHandler:IsSyncedCode()) then
	return false
end
--UNSYNCED

--------------------------------------------------------------------------------
-- There are no units or features for these, and nothing of them in the models of folk: they are shapes
-- in LuaRules/Configs/carried_models.lua, all on one picture. LuaRules/Configs/carried.lua says which are drawn
-- for what, and at which piece. Tools can be shown in the same way.
--   FolkCarry  unitID, name, amount   from Worker.ShowLoad: name is in carried.lua, or nil for empty hands
-- They are lit by the sun as units are, more or less, but they cast no shadows and none fall on them.
--------------------------------------------------------------------------------

local THINGS = VFS.Include("LuaRules/Configs/carried.lua")
local MODELS = VFS.Include("LuaRules/Configs/carried_models.lua")
local TEXTURE = "unittextures/carried.png"

local carrying = {} -- carrying[unitID] = { piece = number, shapes = { names in MODELS } }
local lists = {} -- lists[model] = display list, made when first needed
local shader -- false if it can't be had: then they are drawn unlit
local sunLoc, viewLoc, ambientLoc, diffuseLoc

local function Corners(model)
	for i = 1, #model, 8 do
		gl.Normal(model[i + 3], model[i + 4], model[i + 5])
		gl.TexCoord(model[i + 6], model[i + 7])
		gl.Vertex(model[i], model[i + 1], model[i + 2])
	end
end

local function List(name)
	if not lists[name] then
		lists[name] = gl.CreateList(gl.BeginEnd, GL.TRIANGLES, Corners, MODELS[name])
	end
	return lists[name]
end

-- The names of the shapes to draw for this many of something
local function Shapes(thing, amount)
	local names = {}
	for _, name in ipairs(thing.models) do names[#names + 1] = name end
	if thing.each then
		for i = 1, amount do
			local name = thing.each .. "_" .. i
			if not MODELS[name] then break end -- (as many as there is room for)
			names[#names + 1] = name
		end
	end
	return names
end

local function FolkCarry(_, unitID, name, amount)
	local thing = name and THINGS[name]
	if not thing or not Spring.ValidUnitID(unitID) then
		carrying[unitID] = nil
		return
	end
	local piece = Spring.GetUnitPieceMap(unitID)[thing.at]
	carrying[unitID] = piece and { piece = piece, shapes = Shapes(thing, amount or 1) }
end

local function MakeShader()
	if not gl.CreateShader then return false end
	local made = gl.CreateShader({
		vertex = [[
			#version 120
			uniform mat4 view;
			uniform vec3 sun; // where it is, in the world
			varying float lit;
			void main() {
				vec3 toSun = normalize(mat3(view) * sun);
				lit = max(dot(normalize(gl_NormalMatrix * gl_Normal), toSun), 0.0);
				gl_TexCoord[0] = gl_MultiTexCoord0;
				gl_Position = gl_ModelViewProjectionMatrix * gl_Vertex;
			}
		]],
		fragment = [[
			#version 120
			uniform sampler2D picture;
			uniform vec3 ambient;
			uniform vec3 diffuse;
			varying float lit;
			void main() {
				vec3 colour = texture2D(picture, gl_TexCoord[0].st).rgb;
				gl_FragColor = vec4(colour * min(ambient + diffuse * lit, vec3(1.3)), 1.0);
			}
		]],
		uniformInt = { picture = 0 },
	})
	if not made then
		Spring.Echo("[carried] no shader, so what folk carry is not lit: " .. tostring(gl.GetShaderLog()))
		return false
	end
	sunLoc, viewLoc = gl.GetUniformLocation(made, "sun"), gl.GetUniformLocation(made, "view")
	ambientLoc, diffuseLoc = gl.GetUniformLocation(made, "ambient"), gl.GetUniformLocation(made, "diffuse")
	return made
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("FolkCarry", FolkCarry)
	shader = MakeShader()
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("FolkCarry")
	for _, list in pairs(lists) do gl.DeleteList(list) end
	if shader then gl.DeleteShader(shader) end
	gl.DeleteTexture(TEXTURE)
end

function gadget:UnitDestroyed(unitID)
	carrying[unitID] = nil
end

local function Begin()
	gl.DepthTest(GL.LEQUAL)
	gl.DepthMask(true)
	gl.Culling(GL.BACK)
	gl.Blending(false)
	gl.Color(1, 1, 1, 1)
	gl.Texture(0, TEXTURE)
	if shader then
		gl.UseShader(shader)
		gl.UniformMatrix(viewLoc, "view")
		gl.Uniform(sunLoc, gl.GetSun("pos"))
		gl.Uniform(ambientLoc, gl.GetSun("ambient", "unit"))
		gl.Uniform(diffuseLoc, gl.GetSun("diffuse", "unit"))
	end
end

local function End()
	if shader then gl.UseShader(0) end
	gl.Texture(0, false)
	gl.Blending(true)
	gl.Culling(false)
	gl.DepthMask(false)
	gl.DepthTest(false)
end

function gadget:DrawWorld()
	local drawing = false
	for unitID, load in pairs(carrying) do
		if Spring.IsUnitInView(unitID) and not Spring.IsUnitIcon(unitID) then
			if not drawing then
				drawing = true
				Begin()
			end
			gl.PushMatrix()
			gl.UnitMultMatrix(unitID)
			gl.UnitPieceMultMatrix(unitID, load.piece)
			for _, name in ipairs(load.shapes) do gl.CallList(List(name)) end
			gl.PopMatrix()
		end
	end
	if drawing then End() end
end
