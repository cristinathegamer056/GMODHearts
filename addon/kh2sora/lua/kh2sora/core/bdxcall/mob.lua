-- Engine calls that only the scripts of Heartless and Nobodies name; each call's own function is its tag. Pure. Under LuaJIT, require("kh2sora.core.bdxcall.mob") registers into
-- require("kh2sora.core.bdxcall"). Under GMod: include(this).install(BdxCall), after the other groups.
-- Events of its object for the glue (core/mobrun.lua): { "prize", row }  { "shout", act, spread }
-- Under Sephiroth's group (core/bdxcall/seph.lua) 1,309 is there already and stays his. 1,119 is put over core/bdxcall/obj.lua's: a world without steps (a boss's) answers 0 as before
local BdxVM, BdxMath, BossObj, BossFight, BossFx
if include then
	BdxVM, BdxMath = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bdxcall/math.lua")
	BossObj, BossFight, BossFx = include("kh2sora/core/bossobj.lua"), include("kh2sora/core/bossfight.lua"), include("kh2sora/core/bossfx.lua")
else
	BdxVM, BdxMath = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall.math")
	BossObj, BossFight, BossFx = require("kh2sora.core.bossobj"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossfx")
end
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local M = {}

local function rd(vm, a) local v = b2f(peek(vm, a)); if v ~= v then poke(vm, a, 0); return 0 end return v end -- (KH2 zeroes a NaN part in place)
local function by_handle(ctx, h)
	if h == 0 then return nil end
	return ctx.boss.handle == h and ctx.boss or ctx.world and ctx.world.obj and ctx.world.obj(h) or nil
end
local function obj(vm, ctx, a) return a ~= 0 and by_handle(ctx, peek(vm, a + 4)) or nil end

-- the death effects that live now, over all enemies (EXE): four, the next one lets the oldest fade
local DEAD, DEAD_FADE = 4, 4 -- how many; frames (EXE)
local dead, nextDead = {}, 1

local DEFS = { -- { set, id, "EXE re:0x..", function(vm, a, ctx, th) .. end } (as core/bdxcall/seph.lua's)
	-- progress_check_flag(n) (EXE, a bit of the save): has the story come so far. Ours: nothing has, but what its caller says (sv_mob.lua opt.story:
	-- the enemies of Twilight Town are of the days as Roxas). The Dusk picks what it leaves by it
	{ 0, 15, "EXE", function(vm, a, ctx)
		local s = ctx.world and ctx.world.story
		return { s and s[a[1]] and 1 or 0 }
	end },
	{ 0, 79, "EXE", function(vm, a, ctx) -- effect_add_dead_block(fx)
		local o = ctx.boss
		local r = o.fx and o.fx[a[1]]
		if not r then return end
		local q = dead[nextDead]
		if q and q.o.fx[q.h] == q.r then
			BossFx.fade(q.r, DEAD_FADE, true)
			BossObj.event(q.o, { "fx_fade", q.h, DEAD_FADE, 1, handle = q.h, id = q.r.id })
		end
		dead[nextDead] = { o = o, h = a[1], r = r }
		nextDead = nextDead % DEAD + 1
	end },
	-- sysobj_moveto(h, pos, speed) (EXE): the wish of this frame (obj+0x10 / +0x1C, as set_movement's) toward that place, heights left out -> how far it is
	{ 1, 2, "EXE", function(vm, a, ctx)
		local o = by_handle(ctx, a[1])
		if not o then return { f2b(0) } end
		local x, z = rd(vm, a[2]) - o.pos.x, rd(vm, a[2] + 8) - o.pos.z
		local l, speed = math.sqrt(x * x + z * z), b2f(a[3])
		o.movement = speed ~= 0 and { x = l > 0 and x / l or 0, y = 0, z = l > 0 and z / l or 0, speed = speed } or nil
		return { f2b(l) }
	end },
	{ 1, 68, "EXE", function(vm, a, ctx) -- obj_motion_get_loop_top(obj, slot): GFR; slot < 0 = the one that plays (EXE)
		local o, n = obj(vm, ctx, a[1]), a[2]
		if not o then return { f2b(0) } end
		if n < 0 or n >= 2147483648 or n == o.motion.slot then return { f2b(o.motion.loop_top) } end
		local _, top = BossObj.motion_len(o, n)
		return { f2b(top or 0) }
	end },
	{ 1, 90, "EXE", function(vm, a, ctx) -- obj_act_shout(obj, act, spread) (EXE): the others of its kind start that act: core/mobtalk.lua
		local o = obj(vm, ctx, a[1])
		if o then BossObj.event(o, { "shout", BdxMath.cstr(vm, a[2]), b2f(a[3]) }) end
	end },
	{ 1, 92, "EXE", function(vm, a, ctx) -- obj_scatter_prize(obj, row) (EXE): what lies in that row of 00battle przt
		local o = obj(vm, ctx, a[1])
		if o then BossObj.event(o, { "prize", a[2] }) end
	end },
	-- obj_shadow_move_start / _end(obj): bit 0x40 at obj+0x8C8. Who reads it was not found; ours: o.sunk, for whoever draws the shadow under it
	{ 1, 104, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.sunk = true end end },
	{ 1, 105, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.sunk = false end end },
	{ 1, 119, "EXE", function(vm, a, ctx) -- obj_check_step(obj, v, up, down) (EXE): v.w cm along v
		local o, step = obj(vm, ctx, a[1]), ctx.world and ctx.world.step
		if not (o and step) then return { 0 } end
		return { (step(o, { rd(vm, a[2]), rd(vm, a[2] + 4), rd(vm, a[2] + 8) }, rd(vm, a[2] + 12), b2f(a[3]), b2f(a[4]))) }
	end },
	{ 1, 127, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then BossObj.act_clear(o) end end },
	{ 1, 309, "EXE", function(vm, a, ctx) return { ctx.fight and BossFight.id_of(ctx.fight, a[1]) and 1 or 0 } end }, -- sysobj_is_player(h): obj+0x6C8 bit 7
	{ 2, 88, "EXE", function(vm, a, ctx, th) -- enemy_get_attacker(obj): who hit it last (obj+0xD38) while he is there, else the player: ours the nearest; nobody 0
		local f = ctx.fight
		local id = f and f.last_hitter
		if id and BossFight.alive(f, id) then return { BossFight.handle(f, id) } end
		return { f and BossFight.player(f, ctx, th) or 0 }
	end },
}
M.DEFS = DEFS

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do
		if not (d[1] == 1 and d[2] == 309 and BdxCall.get(1, 309)) then BdxCall.register("mob", d[1], d[2], d[4], d[3]) end
	end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
