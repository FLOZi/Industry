-- Folk: how they walk, and what they wear.
-- The walk is in LuaRules/Configs/folk_walk.lua: poses, one after another. How long each takes depends on
-- how fast the unit is really going, so that a foot on the ground stays where it is, and the
-- hungry (who are slower) take slower steps. The clothes are in LuaRules/Configs/folk_looks.lua.
-- What they carry is not in the model: LuaRules/Gadgets/gfx_carried.lua draws it, and Carry sets their arms.
-- Pieces lhand, rhand, lshoulder, rshoulder, carry (at the chest) and back are empty: places to
-- draw goods and tools at.

local walk = GG.Folk.walk[unitDef.name] or GG.Folk.walk.folk_male
local pieces = Spring.GetUnitPieceMap(unitID)
local pelvis = piece("pelvis")

local SIG_WALK = 1
local FPS = 30
local FRAME_MS = 1000 / FPS
local USUAL_SPEED = unitDef.speed / FPS -- elmos a frame
local PUSHED, STILL = 0.1, 0.03 -- elmos a frame: moved by others at least this fast they take steps, until under this
local WATCH_FRAMES = 6
local SLOWEST = 0.2 -- elmos a frame: jostled or held up by less than this, they mark time
local SETTLE_TURN, SETTLE_MOVE = math.rad(200), 4 -- per second: coming to a stand

local poses = {} -- the walk's, with piece numbers and radians
for i, pose in ipairs(walk.poses) do
	local turns = {}
	for axis, list in pairs({ [x_axis] = pose.x, [y_axis] = pose.y }) do
		for name, degrees in pairs(list) do
			turns[#turns + 1] = { piece = pieces[name], axis = axis, angle = math.rad(degrees) }
		end
	end
	poses[i] = { drop = pose.drop, turns = turns }
end
local STEP = walk.cycle / #poses -- elmos from one pose to the next

local walking = false
local pushed -- how fast someone else is moving them, or nil
local fromX, fromZ -- where they were when last looked at; nil just after a stop (see WatchForPushes)
local at = unitID % #poses + 1 -- the pose they are in, or stopped in (so that a crowd is not in step)
local angles = {} -- angles[piece] = where it was last sent
local dropped = 0
local held = {} -- held[piece] = the angle of an arm that is holding something, whatever the walk says

local function Take(pose, seconds)
	for _, t in ipairs(pose.turns) do
		local angle = held[t.piece] or t.angle
		local change = math.abs(angle - (angles[t.piece] or 0))
		if change > 0 then Turn(t.piece, t.axis, angle, change / seconds) end
		angles[t.piece] = angle
	end
	local change = math.abs(pose.drop - dropped)
	if change > 0 then Move(pelvis, y_axis, pose.drop, change / seconds) end
	dropped = pose.drop
end

local function Walk()
	SetSignalMask(SIG_WALK)
	local speed = USUAL_SPEED -- (they have hardly begun to move)
	local owed = 0 -- a pose takes whole frames; what is left over goes on the next
	while true do
		at = at % #poses + 1
		local due = STEP / math.max(speed, SLOWEST) + owed
		local frames = math.max(math.floor(due + 0.5), 1)
		owed = math.max(due - frames, -1)
		Take(poses[at], frames / FPS)
		Sleep(frames * FRAME_MS)
		speed = pushed or select(4, Spring.GetUnitVelocity(unitID)) or USUAL_SPEED
	end
end

local function Stand()
	for p, angle in pairs(angles) do
		local rest = held[p] or 0
		if angle ~= rest then
			-- (the hips, torso, head and skirt turn about y, everything else about x)
			for _, t in ipairs(poses[1].turns) do
				if t.piece == p then Turn(p, t.axis, rest, SETTLE_TURN) end
			end
			angles[p] = rest
		end
	end
	Move(pelvis, y_axis, 0, SETTLE_MOVE)
	dropped = 0
end

function script.StartMoving()
	pushed = nil
	if walking then return end
	walking = true
	Signal(SIG_WALK)
	StartThread(Walk)
end

function script.StopMoving()
	pushed = nil
	fromX = nil -- or the end of this walk would be taken for a push
	walking = false
	Signal(SIG_WALK)
	Stand()
end

-- The engine says StartMoving when a unit sets off by itself, but not when others push it (to get by, or
-- because they were made in the same place), and it would slide about standing up. So we look.
local function WatchForPushes()
	while true do
		local x, _, z = Spring.GetUnitPosition(unitID)
		local speed = fromX and math.sqrt((x - fromX) ^ 2 + (z - fromZ) ^ 2) / WATCH_FRAMES or 0
		fromX, fromZ = x, z
		if pushed and speed < STILL then
			script.StopMoving()
		elseif pushed or (not walking and speed > PUSHED) then
			script.StartMoving()
			pushed = speed
		end
		Sleep(WATCH_FRAMES * FRAME_MS)
	end
end

-- Holds the arms for carrying something: pose is one of `hold` in folk_walk.lua, or nil for empty hands
function Carry(pose)
	held = {}
	for name, degrees in pairs(pose and walk.hold[pose] or {}) do
		held[pieces[name]] = math.rad(degrees)
	end
	for _, name in ipairs({ "luparm", "lloarm", "ruparm", "rloarm" }) do
		local p = pieces[name]
		if held[p] or not walking then -- (or the next step of the walk will see to it)
			Turn(p, x_axis, held[p] or 0, SETTLE_TURN)
			angles[p] = held[p] or 0
		end
	end
end

-- Shows the pieces that go with this look, and hides the rest
function Dress(look)
	local worn = GG.Folk.looks.Worn(unitDef.name, look)
	for name, number in pairs(pieces) do
		if name:find("_", 1, true) then -- (the joints have none in their names)
			if worn[name] then Show(number) else Hide(number) end
		end
	end
end

function script.Create()
	Dress() -- until someone says otherwise: see Worker.Dress in manager_workers.lua
	Spring.SetUnitNanoPieces(unitID, {pelvis})
	WatchForPushes()
end

function script.StartBuilding(heading, pitch)
	SetUnitValue(COB.INBUILDSTANCE, true)
end

function script.StopBuilding()
	SetUnitValue(COB.INBUILDSTANCE, false)
end

function script.Killed(recentDamage, maxHealth)
	return 1
end
