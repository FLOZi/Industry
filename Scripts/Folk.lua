-- Folk: how they walk, and what they wear.
-- The walk is in LuaRules/Configs/folk_walk.lua: poses, one after another. How long each takes depends on
-- how fast the unit is really going, so that a foot on the ground stays where it is, and the
-- hungry (who are slower) take slower steps. The clothes are in LuaRules/Configs/folk_looks.lua.
-- What they carry is not in the model: LuaRules/Gadgets/gfx_carried.lua draws it, and Carry sets their arms,
-- or has them work with a tool.
-- Pieces lhand, rhand, lshoulder, rshoulder, carry (at the chest) and back are empty: places to
-- draw goods and tools at.

local walk = GG.Folk.walk[unitDef.name] or GG.Folk.walk.folk_male
local pieces = Spring.GetUnitPieceMap(unitID)
local pelvis = piece("pelvis")

local SIG_WALK, SIG_WORK = 1, 2
local FPS = 30
local FRAME_MS = 1000 / FPS
-- elmos a frame on bare ground (the unit's top speed is for the fastest road: roadgrades.lua)
local USUAL_SPEED = unitDef.speed / FPS * (tonumber((unitDef.customParams or {}).groundspeedmod) or 1)
local PUSHED, STILL = 0.1, 0.03 -- elmos a frame: moved by others at least this fast they take steps, until under this
local WATCH_FRAMES = 6
local SLOWEST = 0.2 -- elmos a frame: jostled or held up by less than this, they mark time
local SETTLE_TURN, SETTLE_MOVE = math.rad(200), 4 -- per second: coming to a stand

-- A piece and an axis it turns about, as one number
local function Key(p, axis) return p * 4 + axis end
local function TurnTo(key, angle, speed) Turn(math.floor(key / 4), key % 4, angle, speed) end

local inWalk = {} -- inWalk[key] = the walk turns it
local poses = {} -- the walk's, with keys and radians
for i, pose in ipairs(walk.poses) do
	local turns = {}
	for axis, list in pairs({ [x_axis] = pose.x, [y_axis] = pose.y }) do
		for name, degrees in pairs(list) do
			local key = Key(pieces[name], axis)
			inWalk[key] = true
			turns[#turns + 1] = { key = key, angle = math.rad(degrees) }
		end
	end
	poses[i] = { drop = pose.drop, turns = turns }
end
local STEP = walk.cycle / #poses -- elmos from one pose to the next

local walking = false
local pushed -- how fast someone else is moving them, or nil
local fromX, fromZ -- where they were when last looked at; nil just after a stop (see WatchForPushes)
local at = unitID % #poses + 1 -- the pose they are in, or stopped in (so that a crowd is not in step)
local angles = {} -- angles[key] = where it was last sent
local dropped = 0
local held = {} -- held[key] = where it is kept, whatever the walk says: arms with a load, a body at work

local function Take(pose, seconds)
	for _, t in ipairs(pose.turns) do
		local angle = held[t.key] or t.angle
		local change = math.abs(angle - (angles[t.key] or 0))
		if change > 0 then TurnTo(t.key, angle, change / seconds) end
		angles[t.key] = angle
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
	for key, angle in pairs(angles) do
		local rest = held[key] or 0
		if angle ~= rest then
			TurnTo(key, rest, SETTLE_TURN)
			angles[key] = rest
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
		if Spring.GetUnitTransporter(unitID) then -- at a station in a building: going there and back is no walk
			if walking then script.StopMoving() end
			speed, fromX = 0, nil
		end
		if pushed and speed < STILL then
			script.StopMoving()
		elseif pushed or (not walking and speed > PUSHED) then
			script.StartMoving()
			pushed = speed
		end
		Sleep(WATCH_FRAMES * FRAME_MS)
	end
end

-- Every angle a pose of `work` names, as fn(key, radians)
local function Each(pose, fn)
	for axis, list in pairs({ [x_axis] = pose.x, [y_axis] = pose.y }) do
		for name, degrees in pairs(list) do fn(Key(pieces[name], axis), math.rad(degrees)) end
	end
end

-- Moves on to a pose of `work` or `push`, in this many frames, and stays in it
local function Bend(pose, frames)
	Each(pose, function(key, angle)
		local change = math.abs(angle - (angles[key] or 0))
		if change > 0 then TurnTo(key, angle, change * FPS / frames) end
		angles[key], held[key] = angle, angle
	end)
	local change = math.abs((pose.drop or dropped) - dropped)
	if change > 0 then
		Move(pelvis, y_axis, pose.drop, change * FPS / frames)
		dropped = pose.drop
	end
end
local function Swing(pose, frames)
	Bend(pose, frames)
	Sleep(frames * FRAME_MS)
end

-- Work with a `cycle` is done in step with others, or with something that moves in the building (the two
-- sawyers and their saw): everyone goes by the game's frame, and the poses take `cycle` frames in all
local function WorkInStep(work)
	SetSignalMask(SIG_WORK)
	while true do
		local into, i = Spring.GetGameFrame() % work.cycle, 1
		while into >= work[i].frames do
			into = into - work[i].frames
			i = i + 1
		end
		Swing(work[i], work[i].frames - into)
	end
end

-- Walking bent to something heavy that moves (the windmill's tail). They are attached to it, so the legs go by how
-- far they are really taken: looked at in the last frame of each pose. If it stands still, so do they
local function Push(push)
	SetSignalMask(SIG_WORK)
	local step = push.cycle / #push
	local i, owed = 1, 0
	Sleep(2 * FRAME_MS) -- (the engine puts them in their place first)
	while true do
		local x, _, z = Spring.GetUnitPosition(unitID)
		Sleep(FRAME_MS)
		local nx, _, nz = Spring.GetUnitPosition(unitID)
		local speed = math.sqrt((nx - x) ^ 2 + (nz - z) ^ 2)
		if speed > STILL then
			i = i % #push + 1
			local due = step / speed + owed -- whole frames, as in Walk
			local frames = math.max(math.floor(due + 0.5), 2)
			owed = math.max(due - frames, -1)
			Bend(push[i], frames)
			Sleep((frames - 1) * FRAME_MS)
		end
	end
end

-- Goes through the poses for as long as the work lasts. They may be walking all the while
local function Work(work)
	SetSignalMask(SIG_WORK)
	Sleep((10 + unitID % 12) * FRAME_MS) -- to take up the first pose, and not all in step
	local i = 1
	while true do
		i = i % #work + 1
		Swing(work[i], work[i].frames)
	end
end

-- For what is in their hands: pose is one of `hold` in folk_walk.lua, or of `work` or `push` there, or nil for nothing.
-- still: they have the tool, but are not at work with it yet
function Carry(pose, still)
	Signal(SIG_WORK)
	local before = held
	held = {}
	local push = pose and walk.push[pose]
	local work = push or pose and walk.work[pose]
	if work then
		Each(work[1], function(key, angle) held[key] = angle end)
	else
		for name, degrees in pairs(pose and walk.hold[pose] or {}) do
			held[Key(pieces[name], x_axis)] = math.rad(degrees)
		end
	end
	for key, angle in pairs(held) do
		TurnTo(key, angle, SETTLE_TURN)
		angles[key] = angle
	end
	for key in pairs(before) do
		if not held[key] and not (walking and inWalk[key]) then -- (or the next step of the walk will see to it)
			TurnTo(key, 0, SETTLE_TURN)
			angles[key] = 0
		end
	end
	if dropped ~= 0 and not push and not walking then
		Move(pelvis, y_axis, 0, SETTLE_MOVE)
		dropped = 0
	end
	if work and not still then StartThread(push and Push or work.cycle and WorkInStep or Work, work) end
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
