-- Engine calls that only Data Xigbar's script names (four members plan, G2 the rooms, G3 the scope and Warp Snipe). Pure, server only.
-- Under LuaJIT, require("kh2sora.core.bdxcall.xigbar") registers into require("kh2sora.core.bdxcall"). Under GMod: include(this).install(BdxCall), after the other groups.
-- fight.bg = { [n] = true }: the pieces of his map that his script shows (DATA B_EX140_LV99.bdx L11878, L17220, L18043: 2 and 8 = the plain floor and round it, 3 to 7 the changed rooms)
-- Events of the boss object: { "bg", n, on } each call; { "shape", n } the floor has another shape now, n = ours (core/xigbar_link.lua SHAPE)
-- This file is lane S's (G3). What the two calls of the rooms say is finished: the interface, head of core/boss_xigbar.lua
local BdxVM, BdxMath, BossObj, Link, Snipe
if include then
	BdxVM, BdxMath, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bdxcall/math.lua"), include("kh2sora/core/bossobj.lua")
	Link, Snipe = include("kh2sora/core/xigbar_link.lua"), include("kh2sora/core/xigbar_snipe.lua")
else
	BdxVM, BdxMath, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall.math"), require("kh2sora.core.bossobj")
	Link, Snipe = require("kh2sora.core.xigbar_link"), require("kh2sora.core.xigbar_snipe")
end

local M = {}
local OBJ = BdxVM.SCRATCH + 16 * BdxMath.SLOT.obj -- the shared vector that the object calls answer with

local function vec(vm, x, y, z)
	for i, v in ipairs({ x, y, z, 1 }) do BdxVM.poke(vm, OBJ + 4 * i - 4, BdxVM.f2b(v)) end
	return { OBJ }
end
local function float(vm, a) return BdxVM.b2f(BdxVM.peek(vm, a)) end
local function handle(vm, a) return a ~= 0 and BdxVM.peek(vm, a + 4) or 0 end -- an object's record -> its handle
local function attack(ctx, h) return ctx.fight.attacks[h] end
local function whole(x) return x < 0 and math.ceil(x) or math.floor(x) end
local function bg(on)
	return function(_, a, ctx)
		local all = ctx.fight.whole or ctx.fight
		all.bg = all.bg or {}
		all.bg[a[1]] = on or nil
		BossObj.event(ctx.boss, { "bg", a[1], on })
		local n = on and Link.show(Link.state(all), a[1])
		if n then BossObj.event(ctx.boss, { "shape", n }) end
	end
end

local DEFS = { -- { set, id, tag, function(vm, a, ctx, th) .. end }
	-- G2, the rooms
	{ 1, 36, "GUESS", bg(false) }, -- bg_hide(n)
	{ 1, 37, "GUESS", bg(true) }, -- bg_show(n)
	-- G3, the scope: its camera, its picture (core/xigbar_snipe.lua)
	{ 1, 281, "EXE", function(_, a, ctx, th) Snipe.begin(ctx, th, BdxVM.b2f(a[2])) end }, -- camera_begin_scope(obj, height): EXE
	{ 1, 283, "EXE", function(_, _, ctx) Snipe.finish(ctx) end }, -- camera_end_scope()
	{ 1, 312, "EXE", function(_, a, ctx) local s = Snipe.set(ctx); if s then s.zoom = BdxVM.b2f(a[1]) end end }, -- camera_set_scope_zoom(k)
	{ 1, 313, "EXE", function(_, a, ctx) local s = Snipe.set(ctx); if s then s.closeup = BdxVM.b2f(a[1]) end end }, -- camera_set_scope_closeup_distance(cm)
	{ 1, 314, "EXE", function(vm, a, ctx) -- camera_set_scope_target_pos(v): EXE
		local s = Snipe.set(ctx)
		if s then s.at.x, s.at.y, s.at.z = float(vm, a[1]), float(vm, a[1] + 4), float(vm, a[1] + 8) end
	end },
	{ 1, 305, "EXE", function(vm, _, ctx) local e = Snipe.camera(ctx); return vec(vm, e[1], e[2], e[3]) end }, -- camera_eye()
	{ 1, 306, "EXE", function(vm, _, ctx) local _, l = Snipe.camera(ctx); return vec(vm, l[1], l[2], l[3]) end }, -- camera_at()
	{ 1, 316, "EXE", function(vm, a, ctx) -- camera_get_projection_pos(v): where v lies in the picture, its middle 0, 0
		local e, l = Snipe.camera(ctx)
		local x, y = Link.picture(e[1], e[2], e[3], l[1], l[2], l[3], float(vm, a[1]), float(vm, a[1] + 4), float(vm, a[1] + 8))
		return vec(vm, x, y, 0) -- (z: a depth that his script does not read)
	end },
	{ 1, 285, "EXE", function(_, a, ctx, th) return { Snipe.show(ctx, th, a[2]) } end }, -- obj_show_picture(obj, n) -> picture: EXE
	{ 1, 290, "EXE", function(_, a, ctx) Snipe.change(ctx, a[1], a[2]) end }, -- picture_change(p, n)
	{ 1, 315, "EXE", function(_, a, ctx) -- picture_set_pos(p, x, y): whole dots (EXE)
		local p = Link.state(ctx.fight).pics[a[1]]
		if p then p.x, p.y = whole(BdxVM.b2f(a[2])), whole(BdxVM.b2f(a[3])) end
	end },
	-- G3, Break and Warp Snipe: a command on a shot (core/bossrun.lua offer_ball)
	{ 2, 51, "EXE", function(_, a, ctx) -- attack_set_rc(atk, record, cmd, r, h): EXE (+0x114, +0x11C, +0x120, +0x124; +0x118 = the attack's own)
		local k = attack(ctx, a[1])
		if k then k.rc = { cmd = a[3], r = BdxVM.b2f(a[4]), h = BdxVM.b2f(a[5]), recv = a[2] } end
	end },
	{ 2, 52, "EXE", function(_, a, ctx) local k = attack(ctx, a[1]); return { k and k.rc and k.rc.recv or 0 } end }, -- attack_rc_receiver(atk) -> that record
	{ 7, 34, "EXE", function(vm, a, ctx) -- attack_set_rc_owner(atk, obj): +0x118
		local k = attack(ctx, a[1])
		if k and k.rc then k.rc.owner = handle(vm, a[2]) end
	end },
	{ 1, 166, "EXE", function(vm, a) return { a[1] ~= 0 and BdxVM.peek(vm, a[1] + 8) or 0 } end }, -- target_attack(t): the attack a target record stands for
}
M.DEFS = DEFS

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register("xigbar", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
