-- Engine calls that only the scripts of Heartless and Nobodies name; each call's own function is its tag. Pure. Under LuaJIT, require("kh2sora.core.bdxcall.mob") registers into
-- require("kh2sora.core.bdxcall"). Under GMod: include(this).install(BdxCall), after the other groups.
-- Events of its object for the glue (core/mobrun.lua): { "prize", row }  { "shout", act, spread }
--   { "freeze", on, id = the player }         every enemy but this one stands still (the Samurai's duel with that player; EXE), and goes on again. Once each. Whoever takes
--       this enemy away meanwhile ends it himself: its script does not come to its word then
--   { "carry", on, bone, id = the player }    he hangs on this enemy's bone (the Dancer's grab), and no more
--   { "star", frames, id = the player }       nothing can hurt him for so long; an enemy's own: o.star_until, by its clock (BossObj o.clock)
--   { "cmd_over", slot, cmd, handle, count }  a command put into a player's menu, aimed at that object; slot 0 = the reaction command (KH2's 1), 1 to 4 the menu's rows (KH2's 3 to 6:
--       EXE), 5 = Attack's own row (KH2's 0: EXE), with its count. KH2's 2 (Limit's row, command 0x51) and any other: nothing
--       ctx.cmd(slot, cmd, count, handle, th) if there is one: slot as the script said it, handle = the object its hook runs on, else the player (core/bossrun.lua cmd_over, cmd_boss)
--   and core/bdxcall/battle.lua's { "pattack", .. }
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
	return ctx.boss.handle == h and ctx.boss or ctx.world and ctx.world.obj and ctx.world.obj(h) or BdxMath.far(ctx, h)
end
local function obj(vm, ctx, a) return a ~= 0 and by_handle(ctx, peek(vm, a + 4)) or nil end

local kind = BdxMath.kind
-- objentry +0x4C by the kind's sheet: DATA 00objentry M_EX520 (56), M_EX780 (81). The scripts of the others do not ask
local PART = { [56] = 1006, [81] = 1039 }

-- the numbers a kind moves by (obj+0x128): walk, run, .. the turn at +12 (rad a GFR), the fall's cap at +16. DATA the class's own (EXE); its script writes the turn there
local SPEC = BdxVM.SCRATCH + 0x378000

-- the death effects that live now, over all enemies (EXE): four, the next one lets the oldest fade
local DEAD, DEAD_FADE = 4, 4 -- how many; frames (EXE)
local dead, nextDead = {}, 1

-- command_override's slot -> core/bosscmd.lua's
M.CMD_SLOT = { [0] = 5, [1] = 0, [3] = 1, [4] = 2, [5] = 3, [6] = 4 }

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
		if o and ctx.shout then ctx.shout(o, BdxMath.cstr(vm, a[2]), b2f(a[3])) -- (the bodies of one fight hear it themselves: core/bosskin.lua)
		elseif o then BossObj.event(o, { "shout", BdxMath.cstr(vm, a[2]), b2f(a[3]) }) end
	end },
	{ 1, 92, "EXE", function(vm, a, ctx) -- obj_scatter_prize(obj, row) (EXE): what lies in that row of 00battle przt
		local o = obj(vm, ctx, a[1])
		if o then BossObj.event(o, { "prize", a[2] }) end
	end },
	-- obj_shadow_move_start / _end(obj): bit 0x40 at obj+0x8C8. Who reads it was not found; ours: o.sunk, for whoever draws the shadow under it
	{ 1, 104, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.sunk = true end end },
	{ 1, 105, "EXE", function(vm, a, ctx) local o = obj(vm, ctx, a[1]); if o then o.sunk = false end end },
	{ 0, 60, "EXE", function() end }, -- assert(v): the game's own test build stops there; nothing in the one sold
	-- area_area(): the area's number (EXE). They ask for one place of the story alone (Hollow Bastion's 8, the fight of the 1000): ours is none
	{ 1, 24, "EXE", function() return { 0 } end },
	{ 1, 59, "EXE", function(vm, a, ctx) -- obj_is_fly(obj): the action's flag bit 1, or the motion's range 24
		local o = obj(vm, ctx, a[1])
		return { o and (o.flying or o.motion.on[24]) and 1 or 0 }
	end },
	{ 1, 91, "EXE", function(vm, a, ctx) -- obj_star(obj, frames) (EXE, obj+0xD70): nothing hurts it so long; 0 ends it
		local o, n = obj(vm, ctx, a[1]), b2f(a[2])
		if not o then return end
		local id = ctx.fight and BossFight.id_of(ctx.fight, o.handle)
		if id then BossObj.event(ctx.boss, { "star", n, id = id })
		else o.star_until = n > 0 and (o.clock or 0) + n or nil end
	end },
	{ 1, 97, "EXE", function(vm, a, ctx) -- obj_spec(obj) -> the address of its numbers (SPEC): what the script has written as the turn counts when its slice is over
		local o = obj(vm, ctx, a[1])
		if not o then return { SPEC + 0x4000 } end
		vm.bdx_spec = vm.bdx_spec or { n = 0 }
		local at = vm.bdx_spec[o]
		if not at then
			at = SPEC + 0x20 * vm.bdx_spec.n
			vm.bdx_spec.n, vm.bdx_spec[o] = vm.bdx_spec.n + 1, at
			for i, v in ipairs({ 2, 8, 160 }) do poke(vm, at + 4 * i - 4, f2b(v)) end
			poke(vm, at + 16, f2b(16))
			vm.after = vm.after or {}
			vm.after[#vm.after + 1] = function(v)
				local w = peek(v, at + 12)
				if w ~= o.spec_turn then o.spec_turn, o.turn_speed = w, b2f(w) end
			end
		end
		o.spec_turn = f2b(o.turn_speed)
		poke(vm, at + 12, o.spec_turn)
		return { at }
	end },
	{ 1, 99, "EXE", function(vm, a, ctx) -- obj_float_height(obj): how far it is over the floor, below 0 (y goes down); no floor: 0
		local o, w = obj(vm, ctx, a[1]), ctx.world
		local g = o and w and w.ground and w.ground(o.pos.x, o.pos.y, o.pos.z)
		return { f2b(g and -math.max(0, g - o.pos.y) or 0) }
	end },
	{ 1, 124, "EXE", function(vm, a, ctx) -- obj_is_entry_fly(obj): a kind that flies for good (EXE, objentry +0x48 bit 3)
		local k = obj(vm, ctx, a[1]) == ctx.boss and kind(ctx)
		return { k and k.fly and 1 or 0 }
	end },
	{ 1, 129, "EXE", function(vm, a, ctx) -- obj_blow(obj, v) (EXE): off along v at v.w, up at v.y; no motion of its own
		local o = obj(vm, ctx, a[1])
		if not o then return end
		local x, y, z, w = rd(vm, a[2]), rd(vm, a[2] + 4), rd(vm, a[2] + 8), rd(vm, a[2] + 12)
		local l = math.sqrt(x * x + z * z)
		if l > 0 then x, z = x / l, z / l end
		BossObj.blow(o, x, z, y, w)
	end },
	{ 1, 130, "EXE", function(vm, a) -- obj_cmp(a, b): 0 = the same one
		return { a[1] ~= 0 and a[2] ~= 0 and peek(vm, a[1] + 4) - peek(vm, a[2] + 4) or 0 }
	end },
	{ 1, 165, "EXE", function(vm, a, ctx, th) -- command_override(slot, cmd, target, count) (EXE): one row of the player's menu
		local s = M.CMD_SLOT[a[1]]
		if not s then return end
		local h = a[3] ~= 0 and peek(vm, a[3] + 4) or 0
		BossObj.event(ctx.boss, { "cmd_over", s, a[2], h, a[4] })
		if ctx.cmd then ctx.cmd(a[1], a[2], a[4], th and th.hook_on or ctx.fight and BossFight.player(ctx.fight, ctx, th), th) end
	end },
	{ 1, 167, "EXE", function(vm, a, ctx, th) -- obj_act_start_pri(obj, name) (EXE): only over an act that is worth no more
		local o = obj(vm, ctx, a[1])
		if not o or th and th.no_act then return end
		local name = BdxMath.cstr(vm, a[2])
		local row = o.acts[name]
		if not row or o.act_lock or (o.act_prio or 0) > row.prio then return end
		if ctx.act_start then ctx.act_start(o, name, th) else BossObj.act_start(o, name) end
	end },
	{ 1, 213, "EXE", function(vm, a, ctx) -- obj_part(obj) (EXE): objentry +0x4C
		local mine = obj(vm, ctx, a[1]) == ctx.boss and kind(ctx)
		return { mine and PART[mine.sheet] or 0 }
	end },
	{ 6, 24, "EXE", function(vm, a, ctx) -- obj_get_bg_press(obj): obj+0xA78, how far the map has pushed it back in its last move (no height)
		local o = obj(vm, ctx, a[1])
		local m, w = o and o.moved or { 0, 0, 0 }, o and o.wish_move or { 0, 0, 0 }
		local at = BdxVM.SCRATCH + 16 * BdxMath.SLOT.strike
		local on = o and not o.attach and not o.warp_now
		for i, v in ipairs({ on and m[1] - w[1] or 0, 0, on and m[3] - w[3] or 0, 1 }) do poke(vm, at + 4 * i - 4, f2b(v)) end
		return { at }
	end },
	-- obj_rc_stop_all(obj, a, b, other): every object but these two stands still; the duel's hook says it every frame, the glue hears it once. obj_stop_end_all(a) (EXE)
	{ 6, 46, "EXE", function(vm, a, ctx)
		if ctx.frozen then return end
		ctx.frozen = true
		local f = ctx.fight
		local function id(p) return p ~= 0 and f and BossFight.id_of(f, peek(vm, p + 4)) or nil end
		BossObj.event(ctx.boss, { "freeze", true, id = id(a[1]) or id(a[4]) })
	end },
	{ 6, 47, "EXE", function(vm, a, ctx)
		if ctx.frozen then ctx.frozen = nil; BossObj.event(ctx.boss, { "freeze", false }) end
	end },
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
