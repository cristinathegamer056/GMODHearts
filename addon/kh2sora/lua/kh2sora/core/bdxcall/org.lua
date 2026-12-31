-- Engine calls that only the scripts of Data Saix, Xaldin, Xigbar and Larxene name and that fit nowhere else: the mission's gauge, a kind of object that stands still, larxene_dead,
-- and those that do nothing here. The rest of theirs: core/bdxcall/obj.lua, world.lua, battle.lua. Read from the Steam PC exe (set tables EXE set 0, EXE set 1,
-- EXE set 4, EXE set 6, EXE set 10); each call's own function is its tag. Pure.
-- Under LuaJIT, require("kh2sora.core.bdxcall.org") registers into require("kh2sora.core.bdxcall"). Under GMod: include(this).install(BdxCall), after the other groups.
-- The gauge: def.tables.gauge = { max, value = what the mission starts it with, halve = false: a mission without the rule at 4,9 } | nil: the fight has none, and the calls do nothing.
--   fight.gauge = { value, max, halve }: the fight's own, made at the first call that asks for it (Org.gauge)
-- Events of the boss object: { "gauge", value, max } when it has changed  { "obj_control", kind, on }
-- ctx.same_part(o) -> { objects } | nil: the living objects of o's kind (KH2: the same word at objentry +0x4C), o itself may be among them. Whoever has more than one body sets it
local BdxVM, BdxMath, BossObj
if include then
	BdxVM, BdxMath, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bdxcall/math.lua"), include("kh2sora/core/bossobj.lua")
else
	BdxVM, BdxMath, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall.math"), require("kh2sora.core.bossobj")
end
local f2b, b2f, peek = BdxVM.f2b, BdxVM.b2f, BdxVM.peek

local M = {}

M.HALF_FROM, M.HALF = -5, 0.5 -- EXE
M.HALF_STEP = 2 -- frames of 60 a second (EXE)

-- the fight's gauge, number 0: the only one a mission of ours has | nil
function M.gauge(fight, n)
	if not fight or (n or 0) ~= 0 then return nil end
	local g, t = fight.gauge, fight.tables and fight.tables.gauge
	if not g and t then
		g = { value = t.value or 0, max = t.max, halve = t.halve ~= false }
		fight.gauge = g
	end
	return g
end
local function set(ctx, g, v) -- EXE: from 0 to its most
	if not (v > 0) then v = 0 elseif v >= g.max then v = g.max end
	if v == g.value then return end
	g.value = v
	if ctx.boss then BossObj.event(ctx.boss, { "gauge", v, g.max }) end
end
local function step_of(fight) return math.min(fight.frametime or 1, BdxMath.MAX_FT) end

local function nothing() end
local function zero() return { 0 } end

local DEFS = { -- { set, id, "EXE re:0x..", function(vm, a, ctx, th) .. end } (as core/bdxcall/seph.lua's)
	-- mission_set_gauge(v, n) (EXE)
	{ 4, 8, "EXE", function(vm, a, ctx)
		local g = M.gauge(ctx.fight, a[2])
		if g then set(ctx, g, b2f(a[1])) end
	end },
	-- mission_add_gauge(v, n) (EXE). The PC game runs his script 60 times a second and not 30: while a step is less than 2 it halves what is added in this mission ("EH15_MS104"),
	-- but not a cost of more than 5
	{ 4, 9, "EXE", function(vm, a, ctx)
		local g = M.gauge(ctx.fight, a[2])
		if not g then return end
		local v = b2f(a[1])
		if g.halve and step_of(ctx.fight) < M.HALF_STEP and v >= M.HALF_FROM then v = v * M.HALF end
		set(ctx, g, g.value + v)
	end },
	{ 4, 12, "EXE", function(vm, a, ctx) -- mission_get_gauge_ratio(n) -> float value / max, 0 to 1 (EXE)
		local g = M.gauge(ctx.fight, a[1])
		return { f2b(g and g.value / g.max or 0) }
	end },
	-- func_obj_control_off / _on(kind) (EXE): a bit for each kind of object (PUBLIC, OpenKH's objentry types: 0 player, 1 friend); one whose bit is on does nothing of its own
	-- (EXE). fight.control_off[kind] = true
	{ 1, 42, "EXE", function(vm, a, ctx)
		local f, k = ctx.fight, a[1]
		f.control_off = f.control_off or {}
		if f.control_off[k] then return end
		f.control_off[k] = true
		if ctx.boss then BossObj.event(ctx.boss, { "obj_control", k, false }) end
	end },
	{ 1, 43, "EXE", function(vm, a, ctx)
		local f, k = ctx.fight, a[1]
		if not (f.control_off and f.control_off[k]) then return end
		f.control_off[k] = nil
		if ctx.boss then BossObj.event(ctx.boss, { "obj_control", k, true }) end
	end },
	-- larxene_dead(obj): every other object with her part word is hidden: the class method +0x80, obj_hide's own (EXE; hers EXE)
	{ 6, 69, "EXE", function(vm, a, ctx)
		local o = a[1] ~= 0 and ctx.world and ctx.world.obj and ctx.world.obj(peek(vm, a[1] + 4)) or nil
		for _, q in ipairs(o and ctx.same_part and ctx.same_part(o) or {}) do if q ~= o then q.hidden = true end end
	end },
	------------------------------------------------------------------ nothing to do
	{ 0, 8, "EXE", nothing }, -- vector_dump(v, name), stputs(text), obj_dump(obj): for its makers; in the game that is sold each is a bare return
	{ 0, 26, "EXE", nothing },
	{ 1, 122, "EXE", nothing },
	{ 10, 56, "EXE", nothing }, -- friend_invalidate_warp_point(v, r): of the places Donald and Goofy come back at, those farther than r from v (EXE). They are not here
	-- In acts that nobody starts (DATA B_EX160_LV99). message_open(id, x) -> a message, message_close(m), message_is_end(m): no message window here, so it has ended at once
	{ 1, 32, "GUESS", zero },
	{ 1, 33, "GUESS", nothing },
	{ 1, 48, "GUESS", function() return { 1 } end },
	{ 1, 145, "GUESS", zero }, -- obj_touch_zone(obj): obj+0xCF4 (EXE); obj_unit_group(obj): its spawn group (EXE)
	{ 1, 170, "GUESS", zero },
	{ 4, 0, "GUESS", nothing }, -- event_control_off(x) / event_control_on(): the exe has no function for them
	{ 4, 1, "GUESS", nothing },
}
M.DEFS = DEFS

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register("org", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
