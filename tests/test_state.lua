-- Run from the repo root:  texlua tests/test_state.lua   (or any Lua 5.1+)
-- Synced Lua has no rawget/rawset: hide them so the module cannot depend on them
rawget, rawset = nil, nil
local State = dofile("LuaRules/Includes/state.lua")

local passed, failed = 0, 0
local function test(name, fn)
	State.Reset()
	State.classes = {}
	State.migrations = {}
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function fails(fn, pattern)
	local ok, err = pcall(fn)
	if ok then error("expected an error", 2) end
	if pattern and not tostring(err):find(pattern) then error("error '" .. tostring(err) .. "' lacks '" .. pattern .. "'", 2) end
end

local function classes()
	local Obj = State.NewClass("Object")
	Obj.hp = 10
	function Obj.Init(self) self.inv = {} end
	function Obj.Hit(self, n) self.hp = self.hp - n end
	local Worker = State.NewClass("Worker", Obj)
	function Worker.Init(self) self.skills = {} end
	return Obj, Worker
end

test("oids allocate in order and are never reused", function()
	local Obj = classes()
	local a, b = State.Create(Obj), State.Create(Obj)
	eq(a.oid, 1); eq(b.oid, 2)
	State.Remove(a.oid)
	eq(State.Create(Obj).oid, 3)
	eq(State.Get(1), nil)
end)

test("Init chain runs root first, per-instance tables not shared", function()
	local _, Worker = classes()
	local a, b = State.Create(Worker), State.Create(Worker)
	truthy(a.inv and a.skills, "both Inits ran")
	truthy(a.inv ~= b.inv, "inv shared")
	eq(a.type, "Worker")
	eq(a.hp, 10)
	a:Hit(3); eq(a.hp, 7); eq(b.hp, 10)
end)

test("a class without its own Init inherits the parent's, which runs once", function()
	local runs = 0
	local Base = State.NewClass("Base")
	function Base.Init(self) runs = runs + 1; self.list = {} end
	local Mid = State.NewClass("Mid", Base)           -- no Init of its own
	local Leaf = State.NewClass("Leaf", Mid)
	function Leaf.Init(self) self.extra = true end
	local o = State.Create(Leaf)
	eq(runs, 1, "Base.Init ran once")
	truthy(o.list and o.extra, "both Inits took effect")
	State.Create(Mid)
	eq(runs, 2)
end)

test("bind / unbind / unit ID reuse", function()
	local Obj = classes()
	local a, b = State.Create(Obj), State.Create(Obj)
	State.Bind(a, 100)
	eq(State.GetByUnit(100), a); eq(State.UnitOf(a.oid), 100)
	State.Bind(b, 100) -- engine reused the ID, stale claim dropped
	eq(State.GetByUnit(100), b); eq(State.UnitOf(a.oid), nil)
	State.Remove(b.oid)
	eq(State.GetByUnit(100), nil)
end)

test("ForEach ascending, tickers dedupe and survive removal during iteration", function()
	local Obj = classes()
	local o = {}
	for i = 1, 4 do o[i] = State.Create(Obj) end
	local seen = {}
	State.ForEach(function(x) seen[#seen + 1] = x.oid end)
	eq(table.concat(seen, ","), "1,2,3,4")
	State.AddTicker(1); State.AddTicker(1); State.AddTicker(3)
	local n = 0
	State.ForEachTicker(function(x) n = n + 1; State.Remove(3) end)
	truthy(n >= 1)
	eq(State.Get(3), nil)
	local cnt = 0
	State.ForEachTicker(function() cnt = cnt + 1 end)
	eq(cnt, 1, "removed object's ticker is gone")
end)

test("serialise is deterministic and round-trips", function()
	local Obj, Worker = classes()
	local w = State.Create(Worker)
	w.name = "Ezekiel"; w.pos = 0.1 + 0.2; w.inv.bricks = 5; w.skills[1] = "mason"
	State.Bind(w, 42)
	State.AddTicker(w.oid)
	local s1 = State.Serialize()
	eq(s1, State.Serialize(), "stable")
	truthy(not s1:find("unitID"), "transient field leaked")
	local ok, err = State.Deserialize(s1)
	truthy(ok, err)
	local w2 = State.Get(w.oid)
	truthy(w2 ~= w, "new object")
	eq(w2.name, "Ezekiel"); eq(w2.pos, 0.1 + 0.2, "float exact"); eq(w2.inv.bricks, 5)
	eq(w2.unitID, nil); eq(State.GetByUnit(42), nil)
	w2:Hit(4); eq(w2.hp, 6, "methods restored")
	eq(State.Create(Obj).oid, 2, "oid counter continues")
end)

test("round-trip text equality", function()
	local _, Worker = classes()
	local w = State.Create(Worker); w.inv.x = 1
	local s = State.Serialize()
	State.Deserialize(s)
	eq(State.Serialize(), s)
end)

test("skips _ keys", function()
	local Obj = classes()
	local a = State.Create(Obj); a._cache = {1, 2}; a.keep = 1
	local s = State.Serialize()
	truthy(not s:find("_cache")); truthy(s:find("keep"))
end)

test("refuses functions, shared tables, cycles, bad keys, nan", function()
	local Obj = classes()
	local a = State.Create(Obj)
	a.f = function() end; fails(State.Serialize, "f"); a.f = nil
	local shared = {}; a.p = shared; a.q = shared; fails(State.Serialize); a.p, a.q = nil, nil
	a.loop = {}; a.loop.me = a.loop; fails(State.Serialize); a.loop = nil
	a.inv[true] = 1; fails(State.Serialize); a.inv[true] = nil
	a.n = 0/0; fails(State.Serialize); a.n = nil
	a.inf = math.huge; fails(State.Serialize); a.inf = nil
	truthy(State.Serialize())
end)

test("deserialise is sandboxed and atomic", function()
	local Obj = classes()
	local a = State.Create(Obj); a.keep = "me"
	local before = State.Serialize()
	local bad = {
		"os.exit(1)", "return os.exit(1)", "return {version=1, x=print('hi')}",
		"return (function() while true do end end)()", "return nil", "garbage(((", "",
	}
	for _, b in ipairs(bad) do
		local ok, err = State.Deserialize(b)
		eq(ok, nil, "accepted " .. b); truthy(err)
		eq(State.Serialize(), before, "live state changed by " .. b)
	end
end)

test("validation: version, class, oid, nextOid, tickers, currentTown", function()
	local Obj = classes()
	State.Create(Obj)
	local good = State.Serialize()
	local function mutate(from, to) local s, n = good:gsub(from, to, 1); assert(n == 1, "mutation pattern missed: " .. from); return s end
	eq((State.Deserialize(mutate('%["version"%] = 1', '["version"] = 99'))), nil)
	eq((State.Deserialize(mutate('"type"%] = "Object"', '"type"] = "Nope"'))), nil)
	eq((State.Deserialize(mutate('%["nextOid"%] = 2', '["nextOid"] = 1'))), nil)
	eq((State.Deserialize(mutate('%["currentTown"%] = 1', '["currentTown"] = 7'))), nil)
	eq(State.Serialize(), good)
	truthy(State.Deserialize(good))
end)

test("migrations upgrade old saves", function()
	local Obj = classes()
	State.Create(Obj)
	local s = State.Serialize():gsub('%["version"%] = 1', '["version"] = 0', 1)
	eq((State.Deserialize(s)), nil, "no migration yet")
	local ran = false
	State.migrations[0] = function(c) ran = true; c.version = 1; return c end
	truthy(State.Deserialize(s)); truthy(ran)
end)

test("OnRestore called", function()
	local Obj = classes()
	local hit = 0
	function Obj.OnRestore(self) hit = hit + 1 end
	State.Create(Obj); State.Create(Obj)
	State.Deserialize(State.Serialize())
	eq(hit, 2)
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
