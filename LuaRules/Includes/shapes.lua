--------------------------------------------------------------------------------
-- Draws small things that are neither units nor features: shapes made of triangles, from a config that a
-- script in Tools/art makes (carried_models.lua, site_marks.lua), all on one picture. Unsynced.
--   local drawer = Shapes.New(models, texture, what, moves)   what: for messages in the infolog
--       moves (or nil): for shapes that bend, GLSL with any uniforms it wants and a function
--       void Move(inout vec4 place, inout vec3 normal), given each corner as it is in the model
--   drawer:Begin()       then, in the matrix of wherever each one is,
--   drawer:Set(uniform, ...)   for moves: does nothing if its shader can't be had, and they are drawn still
--   drawer:Draw(name)    a shape in models
--   drawer:End()         puts the state back
--   drawer:Delete()      in Shutdown
-- They are lit by the sun as units are, more or less, but they cast no shadows and none fall on them.
--------------------------------------------------------------------------------

local Shapes = {}

local Drawer = {}
Drawer.__index = Drawer

local function Corners(model)
	for i = 1, #model, 8 do
		gl.Normal(model[i + 3], model[i + 4], model[i + 5])
		gl.TexCoord(model[i + 6], model[i + 7])
		gl.Vertex(model[i], model[i + 1], model[i + 2])
	end
end

local function MakeShader(self, moves)
	if not gl.CreateShader then return false end
	local made = gl.CreateShader({
		vertex = [[
			#version 120
			uniform mat4 view;
			uniform vec3 sun; // where it is, in the world
			varying float lit;
		]] .. (moves or "") .. [[
			void main() {
				vec4 place = gl_Vertex;
				vec3 normal = gl_Normal;
				]] .. (moves and "Move(place, normal);" or "") .. [[

				vec3 toSun = normalize(mat3(view) * sun);
				lit = max(dot(normalize(gl_NormalMatrix * normal), toSun), 0.0);
				gl_TexCoord[0] = gl_MultiTexCoord0;
				gl_Position = gl_ModelViewProjectionMatrix * place;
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
		Spring.Echo("[" .. self.what .. "] no shader, so it " .. (moves and "does not move: " or "is not lit: ") .. tostring(gl.GetShaderLog()))
		return false
	end
	self.sunLoc, self.viewLoc = gl.GetUniformLocation(made, "sun"), gl.GetUniformLocation(made, "view")
	self.ambientLoc, self.diffuseLoc = gl.GetUniformLocation(made, "ambient"), gl.GetUniformLocation(made, "diffuse")
	return made
end

function Shapes.New(models, texture, what, moves)
	local self = setmetatable({ models = models, texture = texture, what = what }, Drawer)
	self.lists = {} -- lists[name] = display list, made when first needed
	self.shader = moves and MakeShader(self, moves)
	self.moving = self.shader and true or false
	-- false if it can't be had: then they are drawn unlit
	self.shader = self.shader or MakeShader(self)
	return self
end

function Drawer:Begin()
	gl.DepthTest(GL.LEQUAL)
	gl.DepthMask(true)
	gl.Culling(GL.BACK)
	gl.Blending(false)
	gl.Color(1, 1, 1, 1)
	gl.Texture(0, self.texture)
	if self.shader then
		gl.UseShader(self.shader)
		gl.UniformMatrix(self.viewLoc, "view")
		gl.Uniform(self.sunLoc, gl.GetSun("pos"))
		gl.Uniform(self.ambientLoc, gl.GetSun("ambient", "unit"))
		gl.Uniform(self.diffuseLoc, gl.GetSun("diffuse", "unit"))
	end
end

function Drawer:Set(uniform, ...)
	if self.moving then gl.Uniform(gl.GetUniformLocation(self.shader, uniform), ...) end
end

function Drawer:Draw(name)
	if not self.lists[name] then
		self.lists[name] = gl.CreateList(gl.BeginEnd, GL.TRIANGLES, Corners, self.models[name])
	end
	gl.CallList(self.lists[name])
end

function Drawer:End()
	if self.shader then gl.UseShader(0) end
	gl.Texture(0, false)
	gl.Blending(true)
	gl.Culling(false)
	gl.DepthMask(false)
	gl.DepthTest(false)
end

function Drawer:Delete()
	for _, list in pairs(self.lists) do gl.DeleteList(list) end
	if self.shader then gl.DeleteShader(self.shader) end
	gl.DeleteTexture(self.texture)
end

return Shapes
