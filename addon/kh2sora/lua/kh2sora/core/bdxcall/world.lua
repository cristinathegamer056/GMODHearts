-- Engine calls of the groups bghit / bg / effect / screen / camera / light / status / area / event / tutorial / command /
-- player / magic / thread: the boss's room (here: the ring, core/ring.lua), effects and screen requests for the
-- clients, threads. Read from the Steam PC exe (set tables EXE set 0, EXE set 1, EXE
-- set 2, EXE set 6); each call's own function is its tag. Meanings and units:
-- our notes section 5. Pure.
-- Under LuaJIT, require("kh2sora.core.bdxcall.world") registers into require("kh2sora.core.bdxcall").
-- Under GMod: include(this).install(BdxCall).
--
-- ctx.world (boss space: KH2 cm, y down; Ring.world builds it): line(a, b) -> hit, pos, normal (no line: nothing is
-- ever hit); form(handle) -> KH2 form id of that player (core/forms.lua Forms.ID; nil = 0).
-- Requests for the clients go to the boss's event list (BossObj.event; the glue drains it with BossObj.drain and
-- sends M.line(e) for each):
--   { "fx_set_pos" | "fx_set_scale", h, x, y, z }  { "fx_set_rot", h, rx, ry, rz }  { "fx_loop_end", h }
--   { "fx_loop_end_kill", h }  { "fx_kill", h }  { "fx_fade", h, frames, free }  (the start events: core/bdxcall/obj.lua)
--   (all of them, and the starts, also have .handle and .id = the element: core/bossfx.lua)
--   { "light", r, g, b, frames, n = }  { "light", "fade", frames, n = }  the map's colour, 128 = as it is; n = which light (1, 2, ..)
--   { "camera_watch", handle }  { "camera_reset" }  (whose screen: core/bossrun.lua holds .watch, cam_resets)
--   { "camera_warp", player's handle }  the camera is at its new place in this frame, without its smoothing
--   { "camera_shake", frames, period, period2, size, size2, step, step2, player's handle }
--   { "fx_set_color", h, r, g, b, a }  (1 = as it is)
--   { "screen", "whiteout" | "whitein", frames }  { "camera_cancel", flag }  { "cmd_top", id1, id2, id3, id4, handle }
local BdxVM, BdxMath, BossObj, BossFight, BossFx, Ring
if include then
	BdxVM = include("kh2sora/core/bdxvm.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	BossObj = include("kh2sora/core/bossobj.lua")
	BossFx = include("kh2sora/core/bossfx.lua")
	BossFight = include("kh2sora/core/bossfight.lua")
	Ring = include("kh2sora/core/ring.lua")
else
	BdxVM = require("kh2sora.core.bdxvm")
	BdxMath = require("kh2sora.core.bdxcall.math")
	BossObj = require("kh2sora.core.bossobj")
	BossFx = require("kh2sora.core.bossfx")
	BossFight = require("kh2sora.core.bossfight")
	Ring = require("kh2sora.core.ring")
end
local bit = bit or require("bit")
local band = bit.band
local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke

local M = {}

local PI = 3.1415927410125732 -- EXE
local QUARTER = 0.7853981852531433 -- pi / 4 (EXE)
local LIGHT0 = BdxVM.SCRATCH + 0x600000 -- the lights we hand out (KH2: a pointer to one of 0x28 bytes)
local FACE = BdxVM.SCRATCH + 0x360000 + 0x40 -- where bg_get_normal answers (EXE)
local FACES = 256 -- (ours) how many faces a script's lines have met are kept
local TH0 = BdxVM.SCRATCH + 0x500000 -- thread handles we hand out (KH2: a pointer to the thread record)
-- the world id trap_area_world answers: 0x12 = The World That Never Was, where eh21 (Roxas' stained glass platform)
-- is (PUBLIC: OpenKH's world list). Data Roxas: DATA ard/us/eh21.ard program 0x63 (b_80) spawns him in eh21 too (the
-- only area file that spawns B_EX390, objentry 0x951; D-BOSS-11). The script only compares it with 10
M.WORLD = 0x12

local function slot(k) return BdxVM.SCRATCH + 16 * BdxMath.SLOT[k] end
local function rd(vm, a) return b2f(peek(vm, a)) end
local function getv(vm, a) return rd(vm, a), rd(vm, a + 4), rd(vm, a + 8), rd(vm, a + 12) end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w))
end
local function clean(vm, a) -- KH2 zeroes a NaN part of an input vector in place
	local x, y, z, w = getv(vm, a)
	if x ~= x then poke(vm, a, 0); x = 0 end
	if y ~= y then poke(vm, a + 4, 0); y = 0 end
	if z ~= z then poke(vm, a + 8, 0); z = 0 end
	if w ~= w then poke(vm, a + 12, 0); w = 0 end
	return x, y, z, w
end
local function b(v) return v and 1 or 0 end
local function ev(ctx, e) if ctx and ctx.boss then BossObj.event(ctx.boss, e) end end
local function line(ctx, ax, ay, az, bx, by, bz)
	local w = ctx and ctx.world
	if not (w and w.line) then return false end
	return w.line({ x = ax, y = ay, z = az }, { x = bx, y = by, z = bz })
end
-- a line straight down asks for the floor: Ring.world floor also finds the one a start is buried in (ours: a map's floor may
-- rise inside the ring, KH2's arena is flat; D-BOSS-12)
local function down(ctx, ax, ay, az, bx, by, bz)
	local w = ctx and ctx.world
	if not (w and w.floor) or ax ~= bx or az ~= bz or by <= ay then return line(ctx, ax, ay, az, bx, by, bz) end
	return w.floor({ x = ax, y = ay, z = az }, { x = bx, y = by, z = bz })
end
-- KH2 has one screen: ours, the player the calling hook or thread is about, else the one the boss holds, else the one he aims at -> handle
local function screen_of(ctx, th)
	local fight = ctx and ctx.fight
	if not (fight and fight.f) then return 0 end
	local h = th and th.hook_on
	if h and BossFight.id_of(fight, h) then return h end
	local id = not (th and th.fighter) and ctx.holding and ctx.holding() or nil
	return id and BossFight.handle(fight, id) or BossFight.player(fight, ctx, th)
end
-- 32-bit unsigned product (the random-pos generator), exact in doubles through 16-bit halves
local function mul32(a, k)
	local lo, hi = k % 65536, math.floor(k / 65536)
	return (a * lo + ((a * hi) % 65536) * 65536) % 4294967296
end

------------------------------------------------------------------ effects
-- an effect handle -> its record on the boss (core/bossfx.lua); KH2: the effect object (the render part at +0x30 is
-- non-zero while it plays)
local function fx(ctx, h)
	local o = ctx and ctx.boss
	local r = o and o.fx and o.fx[h]
	if r then return o, r end
	for _, q in pairs(ctx and ctx.fight and ctx.fight.ally_objs or {}) do -- one of his weapons' (his script started it)
		r = q.fx and q.fx[h]
		if r then return q, r end
	end
end

------------------------------------------------------------------ the background
-- bghit records live in the script's memory: +0 the cross position (16 bytes), +0x14 the face (-1 = no hit), +0x18 a
-- moving collision's pointer (0 here). The face's normal and kind are kept beside it (vm.bdx_hits[rec]).
local function hits(vm)
	vm.bdx_hits = vm.bdx_hits or {}
	return vm.bdx_hits
end

-- bg_get_random_pos (EXE): its own generator (seed EXE, stored
-- 1; seed x 69069 for the radius, seed x 0x1C587629 after; counter EXE, 0..7) picks a radius in [rmin, rmax]
-- and a base angle; then up to 8 spokes (k pi / 4 past the base) per radius: a floor under the spot (a line from 200
-- cm above to 1200 cm below, EXE) and a clear line from the centre to 20 cm past the spot
-- (EXE), 100 cm above its floor (EXE) -> that floor spot. After 8 spokes the radius shrinks by 100 cm;
-- below rmin: the centre's own floor (a line 200 cm above to 1200 below, EXE), else the centre.
-- Ours: one seed and counter per fight (in the vm; KH2: one for the game, as D-BOSS-1).
local function random_pos(vm, ctx, cx, cy, cz, rmin, rmax)
	local st = vm.bdx_bgrand
	if not st then st = { seed = 1, n = 0 }; vm.bdx_bgrand = st end
	local s1 = mul32(st.seed, 69069)
	st.seed = mul32(st.seed, 0x1C587629)
	local r = b2f(f2b(s1)) * 2 ^ -32 * (rmax - rmin) + rmin
	local c = st.n
	local scr = bit.bor(band(bit.rshift(c, 2), 1), c * 2)
	local base = scr * QUARTER + b2f(f2b(st.seed)) * 2 ^ -32 * QUARTER
	st.n = (c + 1) % 8
	local k = 0
	while rmin <= r do
		k = k + 1
		local ang = BdxMath.wrap(k * QUARTER + base)
		local sx, sz = math.sin(ang), math.cos(ang)
		local px, py, pz = cx + sx * r, cy, cz + sz * r
		-- EXE: 200 cm above to 1200 cm below
		local hit, g = line(ctx, px, py - 200, pz, px, py + 1200, pz)
		if hit then
			-- EXE: 20 cm past the spot
			local qx, qz = cx + sx * (r + 20), cz + sz * (r + 20)
			-- EXE: 100 cm above its floor
			local out = ctx.walls and qx * qx + qz * qz > ctx.walls * ctx.walls -- (a circle in place of KH2's room: its walls stand there. def.walls, core/bossrun.lua)
			if not out and not line(ctx, cx, cy, cz, qx, g.y - 100, qz) then return g.x, g.y, g.z end
		end
		-- EXE: the radius shrinks by 100 cm
		if k > 7 then r, k = r - 100, 0 end
	end
	-- EXE: the centre's own floor
	local hit, g = line(ctx, cx, cy - 200, cz, cx, cy + 1200, cz)
	if hit then return g.x, g.y, g.z end
	return cx, cy, cz
end

-- threads: KH2's thread list (EXE adds, EXE ends every thread whose tag & t == t); ours: VM
-- contexts (BdxVM.spawn), run by step_all from the next frame on (GUESS: KH2 may run a new thread in the same pass)
local function tag_of(vm, kind, entry) -- a serial per start, as BdxVM.spawn's own tags: step_all keys stay apart
	vm.bdx_thtag = (vm.bdx_thtag or 0) + 1
	return kind .. entry .. "#" .. vm.bdx_thtag
end
-- a thread of the one that leads his weapons (core/bossally.lua) is one of theirs too
-- ctx.started: a thread for "the player" runs for every fighter, and what a fighter's thread starts is his (core/bossparty.lua); arg = its record
local function kin(ctx, th, new, entry, arg)
	if ctx and ctx.started then ctx.started(new, entry, arg, th) end
	local fight = ctx and ctx.fight
	if fight and fight.ally_entry and (entry == fight.ally_entry or th and th.ally) then new.ally = true end
	return new
end
local function new_handle(vm, th)
	vm.bdx_thn = (vm.bdx_thn or 0) + 1
	local h = TH0 + 16 * vm.bdx_thn
	th.kh2_handle = h
	return h
end

local DEFS = {
	------------------------------------------------------------------ bghit (set 6)
	-- bghit_check_line(rec, a, b, mask): a background line test a -> b into rec (EXE). Mask bit 16 (Roxas
	-- always passes 0x10004) takes another query (EXE, not read); GUESS: both masks = the world line
	{ 6, 51, "EXE", function(vm, a, ctx)
		local ax, ay, az = clean(vm, a[2])
		local bx, by, bz = clean(vm, a[3])
		poke(vm, a[1] + 0x14, -1)
		poke(vm, a[1] + 0x18, 0); poke(vm, a[1] + 0x1C, 0)
		local hit, p, n = down(ctx, ax, ay, az, bx, by, bz)
		-- Xigbar's room has a lid (core/ring.lua lid, D-BOSS-549), where its walls' line is not there a circle with one (def.walls, def.lid)
		if ctx and ctx.lid and ctx.world and band(a[4] or 0, 65536) == 0 then
			local from, to = { x = ax, y = ay, z = az }, { x = bx, y = by, z = bz }
			local q, m
			if ctx.world.lid then q, m = ctx.world.lid(from, to) end
			if not q and ctx.walls then q, m = Ring.box(ctx.walls, ctx.lid, from, to) end
			local function far(v) return (v.x - ax) ^ 2 + (v.y - ay) ^ 2 + (v.z - az) ^ 2 end
			if q and not (hit and far(p) <= far(q)) then hit, p, n = true, q, m end
		end
		if not hit then hits(vm)[a[1]] = nil; return { 0 } end
		setv(vm, a[1], p.x, p.y, p.z, 1)
		poke(vm, a[1] + 0x14, 0) -- our one face
		hits(vm)[a[1]] = { n = n or { x = 0, y = -1, z = 0 } }
		return { 1 }
	end },
	{ 6, 52, "EXE", function(vm, a) -- bghit_get_normal(rec): the face's normal -> EXE (EXE)
		local r = hits(vm)[a[1]]
		local n = r and r.n or { x = 0, y = 0, z = 0 }
		setv(vm, slot("strike"), n.x, n.y, n.z, 0) -- w: KH2 leaves its stack's, not read
		return { slot("strike") }
	end },
	{ 6, 53, "EXE", function(vm, a) -- bghit_is_hit(rec): rec+0x14 is not -1
		return { b(peek(vm, a[1] + 0x14) ~= -1) }
	end },
	{ 6, 54, "EXE", function(vm, a) -- bghit_get_cross_pos(rec): rec's first 16 bytes -> EXE
		local x, y, z, w = getv(vm, a[1])
		setv(vm, slot("strike"), x, y, z, w)
		return { slot("strike") }
	end },
	-- bghit_get_kind(rec): the face's attribute & 0xF from the map's collision (EXE). GUESS: no KH2
	-- collision here; every face we hit is kind 1 (Roxas checks "a floor below, kind 1"), no hit 0
	{ 6, 55, "GUESS", function(vm, a)
		return { b(peek(vm, a[1] + 0x14) ~= -1) }
	end },
	------------------------------------------------------------------ bg (set 1)
	-- bg_ground_pos(p, out, height): a line from p down by height (y down: to p.y + height; mask 4; EXE);
	-- hit -> out = the floor point, else out = p; answers hit
	{ 1, 141, "EXE", function(vm, a, ctx)
		local h = b2f(a[3])
		local bx, by, bz, bw = clean(vm, a[2])
		local x, y, z, w = clean(vm, a[1])
		local hit, p = down(ctx, x, y, z, x, y + h, z)
		if hit then setv(vm, a[2], p.x, p.y, p.z, 1) else setv(vm, a[2], x, y, z, w) end
		return { b(hit) }
	end },
	-- bg_cross_pos(a, b, out, mask) -> the face the line a -> b meets, -1 = none; out = where, only when it meets one (EXE, as bghit_check_line).
	-- bg_get_normal(face) -> its normal. Ours: a map has no faces with numbers, so each line met gets the next one
	{ 1, 135, "EXE", function(vm, a, ctx)
		clean(vm, a[3])
		local bx, by, bz = clean(vm, a[2])
		local ax, ay, az = clean(vm, a[1])
		local hit, p, n = down(ctx, ax, ay, az, bx, by, bz)
		if not hit then return { -1 } end
		setv(vm, a[3], p.x, p.y, p.z, 1)
		vm.bdx_faces = vm.bdx_faces or {}
		vm.bdx_face_n = ((vm.bdx_face_n or -1) + 1) % FACES
		vm.bdx_faces[vm.bdx_face_n] = n or { x = 0, y = -1, z = 0 }
		return { vm.bdx_face_n }
	end },
	{ 1, 137, "EXE", function(vm, a)
		local n = vm.bdx_faces and vm.bdx_faces[a[1]] or { x = 0, y = 0, z = 0 }
		setv(vm, FACE, n.x, n.y, n.z, 0) -- (w: not read by a script of ours)
		return { FACE }
	end },
	{ 1, 247, "EXE", function(vm, a, ctx) -- bg_get_random_pos(center, rmin, rmax) -> EXE (above)
		local x, y, z = clean(vm, a[1])
		local rx, ry, rz = random_pos(vm, ctx, x, y, z, b2f(a[2]), b2f(a[3]))
		setv(vm, slot("obj"), rx, ry, rz, 1)
		return { slot("obj") }
	end },
	------------------------------------------------------------------ effects (set 0)
	{ 0, 38, "EXE", function(vm, a, ctx) -- effect_set_pos(fx, v): its position (EXE)
		local x, y, z = clean(vm, a[2])
		local o, r = fx(ctx, a[1])
		if not r then return end
		BossFx.set_pos(r, x, y, z)
		BossObj.event(o, { "fx_set_pos", a[1], x, y, z, handle = a[1], id = r.id })
	end },
	{ 0, 39, "EXE", function(vm, a, ctx) -- effect_set_scale(fx, v) (EXE)
		local x, y, z = clean(vm, a[2])
		local o, r = fx(ctx, a[1])
		if r then BossObj.event(o, { "fx_set_scale", a[1], x, y, z, handle = a[1], id = r.id }) end
	end },
	-- effect_set_dir(fx, v): angles (atan2(-y, |(x, 0, z)|), atan2(x, z), 0) (EXE) -> its rotation (EXE)
	{ 0, 41, "EXE", function(vm, a, ctx)
		local x, y, z = clean(vm, a[2])
		local o, r = fx(ctx, a[1])
		if r then BossObj.event(o, { "fx_set_rot", a[1], math.atan2(-y, math.sqrt(x * x + z * z)), math.atan2(x, z), 0,
			handle = a[1], id = r.id }) end
	end },
	-- effect_loop_end(fx): its loop plays out (EXE); loop_end_kill also frees it after (flag 1, EXE). How
	-- long it still plays is the element's own tail (core/bossfx.lua)
	{ 0, 44, "EXE", function(vm, a, ctx)
		local o, r = fx(ctx, a[1])
		if not r then return end
		BossFx.loop_end(r, false)
		BossObj.event(o, { "fx_loop_end", a[1], handle = a[1], id = r.id })
	end },
	{ 0, 85, "EXE", function(vm, a, ctx)
		local o, r = fx(ctx, a[1])
		if not r then return end
		BossFx.loop_end(r, true)
		BossObj.event(o, { "fx_loop_end_kill", a[1], handle = a[1], id = r.id })
	end },
	-- effect_is_active(fx): its render part exists (EXE). fx 0: ours 0 (KH2 has no guard there; its scripts ask
	-- only about real effects)
	{ 0, 50, "EXE", function(vm, a, ctx)
		local _, r = fx(ctx, a[1])
		return { b(BossFx.active(r)) }
	end },
	-- effect_is_alive(fx): bit 16 of its +0xC is off (EXE). KH2 sets that bit in the moment it takes the render part away (EXE), so
	-- it is effect_is_active's answer
	{ 0, 49, "EXE", function(vm, a, ctx)
		local _, r = fx(ctx, a[1])
		return { b(BossFx.active(r)) }
	end },
	-- effect_set_color(fx, v): the colour its render part is multiplied with (EXE: part +0x30; its w is the alpha a fade goes on, EXE)
	{ 0, 67, "EXE", function(vm, a, ctx)
		local x, y, z, w = clean(vm, a[2])
		local o, r = fx(ctx, a[1])
		if not r then return end
		r.color = { x, y, z, w }
		BossObj.event(o, { "fx_set_color", a[1], x, y, z, w, handle = a[1], id = r.id })
	end },
	{ 0, 51, "EXE", function(vm, a, ctx) -- effect_kill(fx): gone at once (EXE)
		local o, r = fx(ctx, a[1])
		if not r then return end
		BossFx.kill(o, a[1])
		BossObj.event(o, { "fx_kill", a[1], handle = a[1], id = r.id })
	end },
	-- effect_fadeout(fx, frames, free): alpha down over frames (EXE; free != 0: EXE), gone at alpha 0
	-- either way (EXE); frames <= 0: at once
	{ 0, 52, "EXE", function(vm, a, ctx)
		local o, r = fx(ctx, a[1])
		if not r then return end
		local n = b2f(a[2])
		BossFx.fade(r, n, a[3] ~= 0)
		BossObj.event(o, { "fx_fade", a[1], n, b(a[3] ~= 0), handle = a[1], id = r.id })
	end },
	{ 0, 53, "EXE", function(vm, a, ctx) -- effect_pos(fx): its position, w 1 -> EXE
		local o, r = fx(ctx, a[1])
		local x, y, z = 0, 0, 0
		if r then x, y, z = BossFx.pos(o, r) end
		setv(vm, slot("fxpos"), x, y, z, 1)
		return { slot("fxpos") }
	end },
	------------------------------------------------------------------ screen (set 0)
	-- func_screen_whiteout / whitein(frames): the screen fader (EXE) to white / back from white (EXE /
	-- EXE) over n x 2 frames, n = int(frames / 2) (EXE = 1.0 x EXE = 2.0; EXE).
	-- n = 0: KH2's own pair (2.0, 1.0) = full on the first frame / gone after its two full ones (EXE): told as 0
	-- frames, core/bosscmd.lua hold_white
	{ 0, 31, "EXE", function(vm, a, ctx)
		local n = b2f(a[1]) / 2
		n = n >= 0 and math.floor(n) or math.ceil(n)
		ev(ctx, { "screen", "whiteout", math.max(0, n * 2) })
	end },
	{ 0, 32, "EXE", function(vm, a, ctx)
		local n = b2f(a[1]) / 2
		n = n >= 0 and math.floor(n) or math.ceil(n)
		ev(ctx, { "screen", "whitein", math.max(0, n * 2) })
	end },
	------------------------------------------------------------------ camera (set 1)
	-- camera_cancel(flag): ends the running event (EXE), only while one runs (EXE). No KH2 event runs
	-- here; GUESS: the glue drops a boss camera started by obj_camera_start (if that counts as one)
	{ 1, 223, "EXE", function(vm, a, ctx)
		ev(ctx, { "camera_cancel", b(a[1] ~= 0) })
	end },
	-- camera_watch(obj): the player's camera goes to mode 3 and looks at obj (EXE; core/lockcam.lua LockCam.params, watch) until that is gone or he
	-- moves by himself again (EXE). camera_reset(): the camera behind Sora, as R3 (EXE). KH2 has one player: ours, the one he holds
	{ 1, 207, "EXE", function(vm, a, ctx) ev(ctx, { "camera_watch", peek(vm, a[1] + 4) }) end },
	{ 1, 295, "EXE", function(vm, a, ctx) ev(ctx, { "camera_reset" }) end },
	{ 1, 193, "EXE", function(vm, a, ctx, th) ev(ctx, { "camera_warp", screen_of(ctx, th) }) end }, -- camera_warp() (EXE: its +0x40 = 1)
	-- camera_shake(frames, period, period2, size, size2, step, step2) (EXE keeps them, EXE works them off): two swings, each with its period; each frame
	-- a size grows by its step
	{ 6, 0, "EXE", function(vm, a, ctx, th)
		local e = { "camera_shake" }
		for i = 1, 7 do e[i + 1] = b2f(a[i]) end
		e[9] = screen_of(ctx, th)
		ev(ctx, e)
	end },
	------------------------------------------------------------------ the map's light (set 1; EXE, the frame EXE)
	-- light_create(kind) -> light (kind 0 only: the map's colour). Shown only with flag 1; the colour comes in over `frames` (EXE: from 0 to
	-- the whole of it, EXE) and goes from where it is (EXE); at 0 the light is gone
	{ 1, 181, "EXE", function(vm, a, ctx)
		vm.bdx_lights = vm.bdx_lights or { n = 0 }
		local l = vm.bdx_lights
		l.n = l.n + 1
		local h = LIGHT0 + 16 * l.n
		l[h] = { n = l.n, on = false }
		return { h }
	end },
	{ 1, 182, "EXE", function(vm, a) -- light_set_flag(light, n)
		local l = vm.bdx_lights and vm.bdx_lights[a[1]]
		if l and a[2] == 1 then l.on = true end
	end },
	{ 1, 183, "EXE", function(vm, a, ctx) -- light_set_color(light, r, g, b, frames)
		local l = vm.bdx_lights and vm.bdx_lights[a[1]]
		if l and l.on then ev(ctx, { "light", a[2], a[3], a[4], b2f(a[5]), n = l.n }) end
	end },
	{ 1, 184, "EXE", function(vm, a, ctx) -- light_fadeout(light, frames)
		local l = vm.bdx_lights and vm.bdx_lights[a[1]]
		if not l then return end
		vm.bdx_lights[a[1]] = nil
		if l.on then ev(ctx, { "light", "fade", b2f(a[2]), n = l.n }) end
	end },
	------------------------------------------------------------------ status (set 1)
	-- the game's status word (EXE): no_leave = bit 2 (set by the area's spawn data: EXE command
	-- 0x14, EXE area flag 0x20), force_leave = bit 7 (no setter found). Roxas: force_leave -> act
	-- "leave"; no_leave -> never leave for distance; else leave when far from his target.
	-- GUESS: eh21's status bits from its area data were not read; ours: no_leave in a fight (spec: Roxas stays in the ring) and
	-- force_leave once every fighter is out (spec rule 5: all out = Roxas leaves with his leave act)
	{ 1, 171, "GUESS", function(vm, a, ctx)
		return { b(ctx and ctx.fight and ctx.fight.f ~= nil) }
	end },
	{ 1, 206, "GUESS", function(vm, a, ctx)
		local fight = ctx and ctx.fight
		return { b(fight and fight.f and BossFight.state(fight) == "lost") }
	end },
	------------------------------------------------------------------ area / event / tutorial (set 1)
	{ 1, 23, "EXE", function() return { M.WORLD } end }, -- area_world(): the world id byte (EXE)
	{ 1, 34, "EXE", function(vm, a, ctx) return { b(ctx and ctx.event and ctx.event()) } end }, -- event_is_exec(): an event runs (EXE): KH2's start scene (core/bossrun.lua ctx.event)
	{ 1, 301, "EXE", function() return { 0 } end }, -- tutorial_is_open(): byte EXE; none here
	------------------------------------------------------------------ command (set 1)
	-- command_override_top(id1, id2, id3, id4, obj): the player's command menu (player+0xDD0, EXE) gets these
	-- four ids in its four slots, aimed at obj, priority 100 (a slot whose entry is above 100 keeps it; nothing while the
	-- player's flag 25 is set). Ours: an event, and ctx.cmd_top(ids, handle) (core/bossrun.lua -> core/bosscmd.lua: which
	-- fighter sees it is the glue's, spec rule 8). GUESS: how long an override lasts (EXE not read; Roxas calls it
	-- every frame: core/bosscmd.lua STALE)
	-- Fix round 1 (Task 5): the obj argument is the AIM (EXE: its record's +4 handle -> EXE target), and
	-- the rows go to THE player (EXE + 0xDD0: KH2 has one). Roxas calls it from a hook on the captured player
	-- (DATA L31533, aim = himself). Ours: the fighter the calling hook runs on (obj_hook: th.hook_on), GUESS-light for
	-- more than one player; core/bossrun.lua cmd_top
	{ 1, 237, "EXE", function(vm, a, ctx, th)
		local h = peek(vm, a[5] + 4)
		ev(ctx, { "cmd_top", a[1], a[2], a[3], a[4], h })
		if ctx and ctx.cmd_top then ctx.cmd_top({ a[1], a[2], a[3], a[4] }, th and th.hook_on) end
	end },
	------------------------------------------------------------------ player (set 6)
	-- player_get_form(): the player's word +0xDE0 (EXE). Ours: the fighter of rule 7 (sysobj_player);
	-- GUESS: KH2's numbers are taken as core/forms.lua Forms.ID (0 base .. 6 anti; only 0 and 3 are compared by Roxas)
	{ 6, 2, "GUESS", function(vm, a, ctx, th)
		local fight = ctx and ctx.fight
		local h = fight and fight.f and BossFight.player(fight, ctx, th) or 0
		local w = ctx and ctx.world
		if h == 0 or not (w and w.form) then return { 0 } end
		return { w.form(h) or 0 }
	end },
	------------------------------------------------------------------ magic / thread
	-- magic_start_thread(entry, arg): a thread with one argument (EXE), wrapped in a magic
	-- record (EXE, not read) -> handle
	{ 2, 20, "EXE", function(vm, a, ctx, by)
		local th = BdxVM.spawn(vm, a[1], { a[2] }, tag_of(vm, "magic", a[1]))
		if not th then return { 0 } end -- over the VM's context cap (ours; it logged)
		kin(ctx, by, th, a[1], a[2])
		return { new_handle(vm, th) }
	end },
	-- thread_start(tag, entry, x, arg) -> handle: tag != 0 first ends every thread whose tag & t == t; the new thread
	-- has that tag, starts at entry, gets arg as its argument when arg != 0 (EXE); x != 0 is kept at thread+0x40
	-- (its use not read)
	{ 0, 9, "EXE", function(vm, a, ctx, by)
		local t = a[1]
		if t ~= 0 then
			for _, th in ipairs(vm.threads) do
				if th.kh2_tag and band(th.kh2_tag, t) == t and th.pc then BdxVM.kill(vm, th) end
			end
		end
		local th = BdxVM.spawn(vm, a[2], a[4] ~= 0 and { a[4] } or {}, tag_of(vm, "thread", a[2]))
		if not th then return { 0 } end -- over the VM's context cap (ours; it logged)
		kin(ctx, by, th, a[2], a[4])
		th.kh2_tag, th.kh2_x = t, a[3]
		return { new_handle(vm, th) }
	end },
}

local GROUP = {
	["6,51"] = "bghit", ["6,52"] = "bghit", ["6,53"] = "bghit", ["6,54"] = "bghit", ["6,55"] = "bghit",
	["1,141"] = "bg", ["1,247"] = "bg", ["1,135"] = "bg", ["1,137"] = "bg", ["1,193"] = "camera", ["6,0"] = "camera",
	["0,31"] = "screen", ["0,32"] = "screen", ["1,223"] = "camera", ["1,207"] = "camera", ["1,295"] = "camera",
	["1,181"] = "light", ["1,182"] = "light", ["1,183"] = "light", ["1,184"] = "light", ["1,171"] = "status", ["1,206"] = "status",
	["1,23"] = "area", ["1,34"] = "event", ["1,301"] = "tutorial", ["1,237"] = "command", ["6,2"] = "player",
	["2,20"] = "magic", ["0,9"] = "thread",
}
M.DEFS = DEFS

-- one event -> its line for the clients: "BOSS fx <handle hex> <what> <args>" for an effect (what = start | pos |
-- bind | bind_other | unbind | limit | motion | death | set_pos | ... | kill | fade), else "BOSS <kind> <args>"
local function word(v)
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 2 ^ 31 then return ("%d"):format(v) end
		return ("%.4f"):format(v)
	end
	return tostring(v)
end
function M.line(e)
	local kind = e[1]
	local out = {}
	if kind:sub(1, 2) == "fx" then
		local h, first = e.handle, 2
		if not h or e[2] == h then h, first = e[2], 3 end -- (an effect call names it first; a start has its id there)
		local what = kind:sub(4)
		if what == "" then what = "start" end
		out[1] = ("BOSS fx %x %s"):format(h, what)
		for i = first, #e do out[#out + 1] = word(e[i]) end
	else
		out[1] = "BOSS " .. kind
		for i = 2, #e do out[#out + 1] = word(e[i]) end
	end
	return table.concat(out, " ")
end

function M.install(BdxCall)
	for _, d in ipairs(DEFS) do BdxCall.register(GROUP[d[1] .. "," .. d[2]] or "effect", d[1], d[2], d[4], d[3]) end
end

if not include then M.install(require("kh2sora.core.bdxcall")) end

return M
