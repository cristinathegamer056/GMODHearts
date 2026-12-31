-- Spark playback (FX plan task 3): plays the baked effect recordings (gen/fx.lua) in time. Pure, no GMod globals.
-- Under GMod: local FX = include("kh2sora/core/fxplay.lua").
-- Data = gen/fx.lua: { frameHz = 60, elements = { name = E } }, E = { bound = true|nil, frames = { { batches = { { tex, blend,
-- flags, verts = { x,y,z, ox,oy, u,v, r,g,b,a, ... } } } } } }; x,y,z KH2 cm in the KH frame of core/movemath.lua (the
-- Sora frame of blade.lua), ox / oy the camera-space offset of a billboard in KH2 cm (batch flags bit 0).
--   FX.new(data, opts) -> player    data = the gen/fx.lua table or nil (no data: nothing plays); opts.slots (default
--       Params.fxSlots)
--   FX.spawn(player, elemName, pos, yaw, now, follow, extra) -> bool  (follow = any key, optional: FX.move moves it)
--       extra (fxhook, optional) = { e = E (an element given directly: a Drive form pack element, core/fxpack.lua; no data
--       lookup), owner = any, tag = any (FX.cut's keys), bone = any (the glue's bone to place it at), cap = n (review I1:
--       the instance goes in its OWNER's own pool of n: a full pool recycles that owner's oldest; owner-pool instances are
--       never recycled by the shared spark slots and never take one), pool = any (that owner's another pool: his hit sparks), by = any (whose it is, when it has no owner: nothing here asks for it) }
--       pos {x,y,z} in GMod units, yaw in GMod degrees (the glue's own world frame). False with no data, an unknown
--       element, or "kiseki" (the blade trail's look, drawn by the trail code, not a spark). With every slot busy the
--       OLDEST instance is recycled.
--   FX.clear(player, ownerPools) -> n   (review I3) ownerPools = true: drops every owner-pool instance (sparks stay); a
--       function(inst): only the owner-pool ones it says true for
--       ends (finalfx, optional) = function(elemName) -> seconds | nil: this one ends too, loop or not, in its own time (core/fxbind.lua)
--       extra.turn = n: it never ends by itself; past its last frame it goes round in the last n (core/fxbind.lua turn). extra.mix = m: its last m
--       frames run into those before the place it goes back to: two rows of FX.frames for the one instance meanwhile; extra.last = l: only its first l frames count
--   FX.drop(player, gone) -> n   takes away at once every instance gone(inst) says true for
--   FX.cut(player, owner, tag, now, fade, all, ends) -> n   (fxhook) ends the LOOP instances (E.loop; all = the others too) of that owner + tag: fade <= 0
--       removes them, else they fade out linearly over fade seconds from now (a fading one is not cut again)
--   FX.hold(player, who, dt) -> n   the instances who(inst) says true for do not age in these dt seconds (a scene on slowed time, D-BOSS-74)
--   FX.frames(player, now) -> { {elem, frame, u, pos, yaw, bound, frame_data, alpha, inst} }   the live instances in spawn order; frame is
--       0-based; an instance past its last frame is freed. frame_data = elem.frames[frame + 1] for FX.build.
--   FX.build(elemFrame, pos, yaw, right, up, bound, alpha, scale) -> { {tex, blend, flags, verts} } one entry per batch
--       (alpha 0..1, default 1: scales the vertex alpha, which every blend goes by: added light is colour x alpha)
--       (tex may be nil: the drawing side picks a plain material); verts are flat GMod world positions + the rest: x,y,z, u,v, r,g,b,a (stride
--       9). right / up = the view's unit vectors {x,y,z} (GMod); bound = the element's `bound` flag (not read: the bake has turned it).
--   FX.build_batch(buf, b, pos, yaw, right, up, bound, alpha, scale) -> n   one batch's n vertices into buf (the same stride 9 values from
--       buf[1]; what lies past 9 * n is left as it was), so a draw reuses one buffer and makes no garbage. b is plain (verts,
--       gen/fx.lua) or packed (n, p, c, q: core/fxpack.lua); both give the same numbers.
--       basis (optional, s9) = { x = {x,y,z}, y = .., z = .. }: where KH2's +x, +y, +z point in GMod (unit vectors), in place of
--       yaw: an element bound to a bone (core/fxbind.lua glue; the Keyblade's appearing)
--   FX.build_between(buf, b, pos, yaw, right, up, bound, alpha, u, scale, basis) -> n   (fxsmooth) as build_batch for a packed batch with a flow
--       (core/fxflow.lua: b.tk, b.n1p ..), at the fraction u (0..1) of its frame: what has a partner in KH2's next step is on
--       the way there. FX.frames' u = that fraction. At the moment KH2 shows a step this is build_batch's result.
-- Rate: KH2 steps particles at 30 Hz, phase counted per effect from its start (EXE, research B);
-- with every recorded frame duplicated, that is frameHz = 60 playback of the recording; the frame is floor(t * frameHz).
-- Vertex placement: an unbound element's vertex is already (-p.x, -p.y, p.z) from the bake, a bound one's (p.x, -p.y, -p.z)
-- (builder/gmod/fxdata.py, Dusklight core/kh2fx.cpp place()): both are final, +y up and +z forward, and drawn as they are. Until
-- s9 a bound one was turned a second time here: upside down and back to front (DATA: the packs' heights, the Keyblade's path).
-- The offset's forward part: upright parts (a disc on the floor lives from it; turned() below, D-BOSS-85) and plain billboards with a depth of their own
-- (deepen(), D-BOSS-87). Dusklight applies oz = -off.z (kh2fx.cpp:196).
local Params
local Units
if include then
	Params = include("kh2sora/core/params.lua")
	Units = include("kh2sora/core/units.lua")
else
	Params = require("kh2sora.core.params")
	Units = require("kh2sora.core.units")
end

local floor, sin, cos, rad, sqrt, max, min, abs = math.floor, math.sin, math.cos, math.rad, math.sqrt, math.max, math.min, math.abs
local char, concat = string.char, table.concat

local FX = { chunk = debug.getinfo(1, "f").func } -- (core/fxjit.lua: all the functions of this file)

function FX.new(data, opts)
	return {
		data = data,
		slots = (opts and opts.slots) or Params.fxSlots.value,
		live = {}, -- spawn order, oldest first
	}
end

function FX.spawn(p, name, pos, yaw, now, follow, extra)
	if not p then return false end
	local e = extra and extra.e
	if not e then
		local d = p.data
		if not d or not d.elements or name == "kiseki" then return false end
		e = d.elements[name]
	end
	if not e or not e.frames or #e.frames == 0 then return false end
	local cap = extra and extra.cap
	local owner, pool = extra and extra.owner, extra and extra.pool
	local limit = cap or p.slots
	if limit < 1 then return false end -- no slot to play in (a 0 would spin the recycle loop below forever)
	local live = p.live
	-- the pool this instance goes in: its owner's own (cap) or the shared spark slots
	local function same(inst)
		if cap then return inst.cap ~= nil and inst.owner == owner and inst.pool == pool end
		return inst.cap == nil
	end
	local n, first = 0, nil
	for i, inst in ipairs(live) do
		if same(inst) then
			n = n + 1
			first = first or i
		end
	end
	while n >= limit do
		table.remove(live, first)
		n = n - 1
		first = nil
		for i, inst in ipairs(live) do
			if same(inst) then first = i break end
		end
	end
	live[#live + 1] = { elem = name, e = e, pos = pos, yaw = yaw, t0 = now, follow = follow,
		owner = owner, tag = extra and extra.tag, bone = extra and extra.bone, up = extra and extra.up, noturn = extra and extra.noturn, cap = cap, pool = pool, turn = extra and extra.turn, mix = extra and extra.mix, last = extra and extra.last, by = extra and extra.by }
	return true
end

function FX.hold(p, who, dt)
	local n = 0
	for _, inst in ipairs(p and p.live or {}) do
		if who(inst) then
			inst.t0, inst.fade0, n = inst.t0 + dt, inst.fade0 and inst.fade0 + dt, n + 1
		end
	end
	return n
end

function FX.clear(p, ownerPools)
	if not p then return 0 end
	local n, keep = 0, {}
	for _, inst in ipairs(p.live) do
		if ownerPools and inst.cap ~= nil and (ownerPools == true or ownerPools(inst)) then n = n + 1 else keep[#keep + 1] = inst end
	end
	p.live = keep
	return n
end

function FX.drop(p, gone)
	local live, kept = p and p.live or {}, 0
	local n = #live
	for i = 1, n do
		local inst = live[i]
		if not gone(inst) then
			kept = kept + 1
			live[kept] = inst
		end
	end
	for i = n, kept + 1, -1 do live[i] = nil end
	return n - kept
end

function FX.cut(p, owner, tag, now, fade, all, ends)
	if not p or owner == nil then return 0 end
	local n, keep = 0, {}
	for _, inst in ipairs(p.live) do
		local hit = inst.owner == owner and inst.tag == tag and (inst.e.loop or all or ends and ends(inst.elem) ~= nil) and not inst.fade0
		local len = hit and (ends and ends(inst.elem) or (inst.e.loop or all) and fade) or 0
		if hit then n = n + 1 end
		if len > 0 then
			inst.fade0, inst.fadeLen = now, len
		end
		if not hit or len > 0 then keep[#keep + 1] = inst end
	end
	p.live = keep
	return n
end

-- FX.move(p, follow, pos, yaw) -> n   moves every live instance spawned with that follow key; returns how many. One spawned with
-- extra.up (items: KH2's bind 0x4009) goes that far above pos: FX.raise(pos, up) -> pos
-- extra.noturn (core/fxbind.lua "pos"): it keeps the yaw it started with
function FX.raise(pos, up) return up and { x = pos.x, y = pos.y, z = pos.z + up } or pos end
function FX.move(p, follow, pos, yaw)
	local n = 0
	if not p or follow == nil then return 0 end
	for _, inst in ipairs(p.live) do
		if inst.follow == follow then
			inst.pos, inst.yaw = FX.raise(pos, inst.up), inst.noturn and inst.yaw or yaw
			n = n + 1
		end
	end
	return n
end

function FX.frames(p, now)
	if not p then return {} end
	local hz = (p.data and p.data.frameHz) or 60
	local out, n, live, kept = p.out or {}, 0, p.live, 0 -- fxsmooth: the list and its rows are used again (valid until the next call)
	p.out = out
	for _, inst in ipairs(p.live) do
		local t = (now - inst.t0) * hz
		local f = floor(t)
		if f < 0 then t, f = 0, 0 end
		local all, round, over = #inst.e.frames, nil, 0
		if inst.turn then
			all = min(inst.last or all, all)
			round = min(inst.turn, all)
			if f >= all then
				local to = all - round + (f - all) % round
				t, f = t - f + to, to
			end
			if inst.mix and f >= all - inst.mix and f - round >= 0 then over = (t - (all - inst.mix)) / inst.mix end
		end
		local alpha = 1
		if inst.fade0 then alpha = 1 - (now - inst.fade0) / inst.fadeLen end
		if alpha > 1 then alpha = 1 end
		if f < #inst.e.frames and alpha > 0 and not inst.bad then -- (bad: its drawing failed, cl_fx.lua Pub.draw)
			kept = kept + 1
			live[kept] = inst
			local o = inst.row or { elem = inst.elem, inst = inst }
			inst.row = o
			o.frame, o.u, o.pos, o.yaw, o.alpha = f, t - f, inst.pos, inst.yaw, alpha
			o.t, o.hz = now, hz
			o.bound, o.frame_data, o.scale = inst.e.bound and true or false, inst.e.frames[f + 1], inst.scale
			n = n + 1
			out[n] = o
			if over > 0 then
				local o2 = inst.row2 or { elem = inst.elem, inst = inst }
				inst.row2 = o2
				o.alpha = alpha * (1 - over)
				o2.frame, o2.u, o2.pos, o2.yaw, o2.alpha, o2.t, o2.hz = f - round, t - f, o.pos, o.yaw, alpha * over, now, hz
				o2.bound, o2.frame_data, o2.scale = o.bound, inst.e.frames[f - round + 1], o.scale
				n = n + 1
				out[n] = o2
			end
		end
	end
	for i = #live, kept + 1, -1 do live[i] = nil end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end

local STRIDE = 11
local byte = string.byte
local KHCM = Units.KHCM_PER_UNIT -- Units.khcm_to_u written out below (no call, no table per vertex)

-- THE rule where a baked vertex goes (one place: every draw function takes it from here, once a batch): GMod offset from pos =
-- (xx * x + xz * z, yx * x + yz * z, zy * y). KH world rotation (core/blade.lua to_world), then KH -> GMod axes and units (core/movemath.lua
-- to_gmod; KH yaw = -rad(GMod yaw)). The same for a bound element: the bake has turned it.
local function axes(yaw)
	local a = -rad(yaw)
	local s, c = sin(a) / KHCM, cos(a) / KHCM
	return s, c, c, -s, 1 / KHCM -- xx, xz, yx, yz, zy (+x = his left: the minus of Blade's to_world is in here)
end
-- the whole 3 x 3: by a basis, else by the yaw
local function axes9(yaw, basis)
	if basis then
		local X, Y, Z, k = basis.x, basis.y, basis.z, 1 / KHCM
		return X.x * k, Y.x * k, Z.x * k, X.y * k, Y.y * k, Z.y * k, X.z * k, Y.z * k, Z.z * k
	end
	local xx, xz, yx, yz, zy = axes(yaw)
	return xx, 0, xz, yx, 0, yz, 0, zy, 0
end

function FX.axes(t, yaw, basis) -- into t (core/fxshare.lua; { axes9(..) } would be 24 KB of garbage a call: measured)
	t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8], t[9] = axes9(yaw, basis)
	return t
end
function FX.build_batch(buf, b, pos, yaw, right, up, bound, alpha, scale, basis) -- scale: magic 2, nil = 1
	alpha = alpha or 1
	scale = scale or 1
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(yaw, basis)
	local bb = (b.flags or 0) % 2 == 1 -- billboard: ox, oy are live
	local px, py, pz = pos.x, pos.y, pos.z
	local rx, ry, rz, ux, uy, uz = right.x, right.y, right.z, up.x, up.y, up.z
	local src, ps, cs, n, qp, qo, qu = b.verts, b.p, b.c, b.n, nil, nil, nil
	if src then n = floor((#src + STRIDE - 1) / STRIDE) else qp, qo, qu = b.q[1], b.q[2], b.q[3] end
	local o = 0
	for i = 0, n - 1 do
		local x, y, z, ox, oy, tu, tv, cr, cg, cb, al
		if src then
			local k = i * STRIDE
			x, y, z, ox, oy, tu, tv = src[k + 1], src[k + 2], src[k + 3], src[k + 4], src[k + 5], src[k + 6], src[k + 7]
			cr, cg, cb, al = src[k + 8], src[k + 9], src[k + 10], src[k + 11]
		else
			local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10 = byte(ps, i * 10 + 1, i * 10 + 10)
			x, y, z, ox, oy = a1 + a2 * 256, a3 + a4 * 256, a5 + a6 * 256, a7 + a8 * 256, a9 + a10 * 256
			if x >= 32768 then x = x - 65536 end
			if y >= 32768 then y = y - 65536 end
			if z >= 32768 then z = z - 65536 end
			if ox >= 32768 then ox = ox - 65536 end
			if oy >= 32768 then oy = oy - 65536 end
			x, y, z, ox, oy = x * qp, y * qp, z * qp, ox * qo, oy * qo
			a1, a2, a3, a4, cr, cg, cb, al = byte(cs, i * 8 + 1, i * 8 + 8)
			tu, tv = a1 + a2 * 256, a3 + a4 * 256
			if tu >= 32768 then tu = tu - 65536 end
			if tv >= 32768 then tv = tv - 65536 end
			tu, tv = tu * qu, tv * qu
		end
		if scale ~= 1 then x, y, z, ox, oy = x * scale, y * scale, z * scale, ox * scale, oy * scale end
		local gx, gy, gz = xx * x + xy * y + xz * z + px, yx * x + yy * y + yz * z + py, zx * x + zy * y + zz * z + pz
		if bb then
			-- ox = camera right, oy = camera up: the bake keeps off.x and -off.y (recording y DOWN; builder/gmod/fxdata.py).
			-- DATA fxrec for the numbers; their use as moves along the view right / up = GUESS (Dusklight kh2fx.cpp:193-197
			-- does the same; Dusklight is not a KH2 source).
			ox, oy = ox / KHCM, oy / KHCM
			gx = gx + rx * ox + ux * oy
			gy = gy + ry * ox + uy * oy
			gz = gz + rz * ox + uz * oy
		end
		if alpha < 1 then
			al = floor(al * alpha + 0.5)
		end
		buf[o + 1], buf[o + 2], buf[o + 3], buf[o + 4], buf[o + 5] = gx, gy, gz, tu, tv
		buf[o + 6], buf[o + 7], buf[o + 8], buf[o + 9] = cr, cg, cb, al
		o = o + 9
	end
	return n
end

-- (ONE loop over the corners, not one of three rounds in one over the triangles: LuaJIT gives such a short inner loop up now and then, and then the outer
-- one with it: 40 ns a corner became 370, for good, until core/fxjit.lua came. Nor written out three times: too long for it, lost at once. Measured under the
-- game's own lua_shared.dll with the recorded fight; tests/test_fxplay.lua looks after it)
-- (no branch per number: LuaJIT compiles one path for the loop; with the branches of build_batch twice over it took six times as long)
local PART = { {}, {}, {}, {} } -- triangle byte -> its class of place / offset / colour / uv
for k = 0, 255 do
	for g = 1, 4 do PART[g][k] = floor(k / 4 ^ (g - 1)) % 4 end
end
local WEIGHT = { [0] = 0, 0, 0, 0 }
local TP, TC, TI = { [0] = "", "", "", "" }, { [0] = "", "", "", "" }, { [0] = 0, 0, 0, 0 }
function FX.build_between(buf, b, pos, yaw, right, up, bound, alpha, u, scale, basis) -- scale: magic 2 (Magnet), nil = 1
	alpha, scale = alpha or 1, scale or 1
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(yaw, basis)
	local bb = (b.flags or 0) % 2 == 1 and 1 / KHCM or 0
	local px, py, pz = pos.x, pos.y, pos.z
	local rx, ry, rz, ux, uy, uz = right.x, right.y, right.z, up.x, up.y, up.z
	local ps, cs, tk = b.p, b.c, b.tk
	local qp, qo, qu = b.q[1] * scale, b.q[2] * bb * scale, b.q[3]
	local W, P1, P2, P3, P4 = WEIGHT, PART[1], PART[2], PART[3], PART[4]
	W[1], W[2], W[3] = u * 0.5, 0.5 + u * 0.5, u -- the halves of a step; a step of one frame (FxFlow.W)
	-- by class: the strings its values run to, and which triangle in them
	TP[0], TP[1], TP[2], TP[3] = ps, b.n2p or ps, b.n1p or ps, b.n1p or ps
	TC[0], TC[1], TC[2], TC[3] = cs, b.n2c or cs, b.n1c or cs, b.n1c or cs
	local j1, j2 = b.j1 or 0, b.j2 or 0
	local s1, s2 = type(j1) == "string" and j1 or nil, type(j2) == "string" and j2 or nil
	local keys = type(tk) == "string" and tk or nil
	local o = 0
	local wp, wo, wc, pp, po, pc, ip, io, ic, du, dv
	for i = 0, b.n - 1 do
		if i % 3 == 0 then -- the next triangle
			local t = i / 3
			local wu
			local key = keys and byte(keys, t + 1) or tk
			local c1, c2, c3, c4 = P1[key], P2[key], P3[key], P4[key]
			wp, wo, wc, wu = W[c1], W[c2], W[c3], W[c4]
			local n1, n2
			if s1 then n1, n2 = byte(s1, t * 2 + 1, t * 2 + 2) n1 = n1 + n2 * 256 else n1 = t + j1 end
			TI[0], TI[2], TI[3] = t * 3, n1 * 3, n1 * 3
			if s2 then n1, n2 = byte(s2, t * 2 + 1, t * 2 + 2) n1 = n1 + n2 * 256 else n1 = t + j2 end
			TI[1] = n1 * 3
			pp, po, pc = TP[c1], TP[c2], TC[c3]
			ip, io, ic = (TI[c1] - t * 3) * 10, (TI[c2] - t * 3) * 10 + 6, (TI[c3] - t * 3) * 8 + 4
			du, dv = 0, 0
			if c4 ~= 0 then -- the texture repeats: the short way of the first corner's step (core/fxflow.lua may)
				local k = TI[c4] * 8
				local a1, a2, a3, a4 = byte(TC[c4], k + 1, k + 4)
				local b1, b2, b3, b4 = byte(cs, t * 24 + 1, t * 24 + 4)
				a2, b2, a4, b4 = (a2 + 128) % 256 - 128, (b2 + 128) % 256 - 128, (a4 + 128) % 256 - 128, (b4 + 128) % 256 - 128
				du, dv = (a1 + a2 * 256 - b1 - b2 * 256) * qu, (a3 + a4 * 256 - b3 - b4 * 256) * qu
				du, dv = floor((du - floor(du + 0.5)) / qu + 0.5) * wu, floor((dv - floor(dv + 0.5)) / qu + 0.5) * wu
			end
		end
		local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10 = byte(ps, i * 10 + 1, i * 10 + 10)
		local b1, b2, b3, b4, b5, b6 = byte(pp, ip + i * 10 + 1, ip + i * 10 + 6)
		local b7, b8, b9, b10 = byte(po, io + i * 10 + 1, io + i * 10 + 4)
		-- i16: the high byte's upper half is negative
		a2, b2, a4, b4 = (a2 + 128) % 256 - 128, (b2 + 128) % 256 - 128, (a4 + 128) % 256 - 128, (b4 + 128) % 256 - 128
		a6, b6, a8, b8 = (a6 + 128) % 256 - 128, (b6 + 128) % 256 - 128, (a8 + 128) % 256 - 128, (b8 + 128) % 256 - 128
		a10, b10 = (a10 + 128) % 256 - 128, (b10 + 128) % 256 - 128
		local x, y, z, ox, oy = a1 + a2 * 256, a3 + a4 * 256, a5 + a6 * 256, a7 + a8 * 256, a9 + a10 * 256
		x, y, z = (x + (b1 + b2 * 256 - x) * wp) * qp, (y + (b3 + b4 * 256 - y) * wp) * qp, (z + (b5 + b6 * 256 - z) * wp) * qp
		ox, oy = (ox + (b7 + b8 * 256 - ox) * wo) * qo, (oy + (b9 + b10 * 256 - oy) * wo) * qo
		buf[o + 1] = xx * x + xy * y + xz * z + px + rx * ox + ux * oy
		buf[o + 2] = yx * x + yy * y + yz * z + py + ry * ox + uy * oy
		buf[o + 3] = zx * x + zy * y + zz * z + pz + rz * ox + uz * oy
		a1, a2, a3, a4, a5, a6, a7, a8 = byte(cs, i * 8 + 1, i * 8 + 8)
		b5, b6, b7, b8 = byte(pc, ic + i * 8 + 1, ic + i * 8 + 4)
		a2, a4 = (a2 + 128) % 256 - 128, (a4 + 128) % 256 - 128
		buf[o + 4], buf[o + 5] = (a1 + a2 * 256 + du) * qu, (a3 + a4 * 256 + dv) * qu
		buf[o + 6] = floor(a5 + (b5 - a5) * wc + 0.5)
		buf[o + 7] = floor(a6 + (b6 - a6) * wc + 0.5)
		buf[o + 8] = floor(a7 + (b7 - a7) * wc + 0.5)
		buf[o + 9] = floor(floor(a8 + (b8 - a8) * wc + 0.5) * alpha + 0.5)
		o = o + 9
	end
	return b.n
end

-- `half` colours (KH2's own, 128 = full) as the look before D-FX-19 had them: 255 = full, more is cut. Only for the comparison (kh2sora_test_fxlook 0)
FX.GAIN = 1.992188 -- EXE (builder/gmod/fxdata.py COLOR_SCALE)
function FX.cut_full(buf, n)
	for o = 0, (n - 1) * 9, 9 do
		for i = o + 6, o + 8 do buf[i] = math.min(255, floor(buf[i] * FX.GAIN + 0.5)) end
	end
end

-- keeps the triangles of buf[1 .. n corners] that turn their front to the eye (batch flag 32, builder/gmod/fxdata.py FRONT: a solid draw, whose
-- back the PC port culls: Curaga's petals are two faces of two colours, back to back) -> the corners left
function FX.front(buf, n, eye)
	local ex, ey, ez, o = eye.x, eye.y, eye.z, 0
	for t = 0, floor(n / 3) - 1 do
		local k = t * 27
		local ax, ay, az = buf[k + 1], buf[k + 2], buf[k + 3]
		local bx, by, bz = buf[k + 10] - ax, buf[k + 11] - ay, buf[k + 12] - az
		local cx, cy, cz = buf[k + 19] - ax, buf[k + 20] - ay, buf[k + 21] - az
		if (by * cz - bz * cy) * (ex - ax) + (bz * cx - bx * cz) * (ey - ay) + (bx * cy - by * cx) * (ez - az) < 0 then
			if o ~= k then
				for i = 1, 27 do buf[o + i] = buf[k + i] end
			end
			o = o + 27
		end
	end
	return o / 9
end

-- FX.nearer(buf, n, eye, fwd, cm)   (kbhit) the batch counts cm further from the eye in depth (- = nearer) and the picture stays: KH2 takes a
-- vertex's x, y and w from the draw's matrix and only z from one shifted along the view (commands 124 / 125, a fountain's own key; EXE: its
-- vertex shader), so that a glow in the middle of a body is not cut by it. Here each corner goes along its way to the eye, which is the same.
-- KH2 stops at the near plane, we at FX.NEAREST in front of the eye
FX.NEAREST = 8 -- units
-- FX.toward(v, yaw, basis, fwd) -> cm   for FX.nearer, of a shift v = { x, y, z } along the owner's axes (a few parts have that)
function FX.toward(v, yaw, basis, fwd)
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(yaw, basis)
	local x, y, z = v[1], v[2], v[3]
	return ((xx * x + xy * y + xz * z) * fwd.x + (yx * x + yy * y + yz * z) * fwd.y + (zx * x + zy * y + zz * z) * fwd.z) * KHCM
end
function FX.nearer(buf, n, eye, fwd, cm)
	local ex, ey, ez, fx, fy, fz, by, near = eye.x, eye.y, eye.z, fwd.x, fwd.y, fwd.z, cm / KHCM, FX.NEAREST
	for o = 0, (n - 1) * 9, 9 do
		local x, y, z = buf[o + 1] - ex, buf[o + 2] - ey, buf[o + 3] - ez
		local d = x * fx + y * fy + z * fz
		if d > near then
			local k = max(d + by, near) / d
			buf[o + 1], buf[o + 2], buf[o + 3] = ex + x * k, ey + y * k, ez + z * k
		end
	end
end

function FX.build(frame, pos, yaw, right, up, bound, alpha, scale)
	local out = {}
	for bi, b in ipairs(frame.batches) do
		local v = {}
		FX.build_batch(v, b, pos, yaw, right, up, bound, alpha, scale)
		out[bi] = { tex = b.tex, blend = b.blend, flags = b.flags, verts = v }
	end
	return out
end

-- ---- parts that stay where their owner was, and ribbons (D-FX-18) ----
-- FX.trace(f): f = a row of FX.frames as it is about to be drawn (f.pos final): notes where the instance stands now. Needed for an element with E.aged
local TRACE, SPACING = 432, 1 / 100 -- notes kept, any two next but one at least so far apart (s): the oldest age a pack can hold (255 / 2 frames) fits at any frame rate
function FX.trace(f)
	local inst, t = f.inst, f.t
	local h = inst.trace
	if not h or t < h.T[(h.n - 1) % TRACE] then -- (the time went back: another life)
		h = { n = 0, T = {}, X = {}, Y = {}, Z = {}, M = {} }
		inst.trace = h
	end
	local n = h.n
	if n > 0 and (t == h.T[(n - 1) % TRACE] or n > 1 and t - h.T[(n - 2) % TRACE] < SPACING) then n = n - 1 end
	local m, xx, xy, xz, yx, yy, yz, zx, zy, zz = h.last, axes9(f.yaw or 0, inst.basis)
	if not m or m[1] ~= xx or m[2] ~= xy or m[3] ~= xz or m[4] ~= yx or m[5] ~= yy or m[6] ~= yz or m[7] ~= zx or m[8] ~= zy or m[9] ~= zz then
		m = { xx, xy, xz, yx, yy, yz, zx, zy, zz }
		h.last = m
	end
	local i, p = n % TRACE, f.pos
	h.T[i], h.X[i], h.Y[i], h.Z[i], h.M[i], h.n = t, p.x, p.y, p.z, m, n + 1
end

-- where it stood at the time t -> x, y, z, its axes at the note before[, those of the note after, how far on the way to it (0 .. 1)]
local function stood(h, t)
	local T, n = h.T, h.n
	local lo, hi = max(0, n - TRACE), n - 1
	if t >= T[hi % TRACE] then local i = hi % TRACE return h.X[i], h.Y[i], h.Z[i], h.M[i] end
	if t <= T[lo % TRACE] then local i = lo % TRACE return h.X[i], h.Y[i], h.Z[i], h.M[i] end
	while hi - lo > 1 do
		local mid = floor((lo + hi) / 2)
		if T[mid % TRACE] <= t then lo = mid else hi = mid end
	end
	local i, j = lo % TRACE, hi % TRACE
	local k = (t - T[i]) / (T[j] - T[i])
	return h.X[i] + (h.X[j] - h.X[i]) * k, h.Y[i] + (h.Y[j] - h.Y[i]) * k, h.Z[i] + (h.Z[j] - h.Z[i]) * k, h.M[i], h.M[j], k
end

-- buf = the batch as it hangs on its owner now: every point with an age goes to where he was at its birth (KH2 multiplies it by the matrix of
-- that frame: DATA the recorder's owner runs, fxsolve.py age). An age is told at the start of this recorded frame
local GONE, DX, DY, DZ, OLD, round = {}, {}, {}, {}, {}, 0
local function left_behind(buf, b, f, scale)
	local h = f.inst and f.inst.trace
	if not h then return end
	round = round + 1
	local as, ps, q = b.a, b.p, b.q[1] * scale
	local t, step, px, py, pz, now = f.t - f.u / f.hz, 1 / ((b.per or 4) * f.hz), f.pos.x, f.pos.y, f.pos.z, h.last
	local o = 0
	for i = 1, b.n do
		local a = byte(as, i)
		if a > 0 then
			if GONE[a] ~= round then
				local x, y, z, m = stood(h, t - a * step)
				GONE[a], DX[a], DY[a], DZ[a], OLD[a] = round, x - px, y - py, z - pz, m ~= now and m or false
			end
			local m, x, y, z = OLD[a], DX[a], DY[a], DZ[a]
			if m then
				local a1, a2, a3, a4, a5, a6 = byte(ps, i * 10 - 9, i * 10 - 4)
				a2, a4, a6 = (a2 + 128) % 256 - 128, (a4 + 128) % 256 - 128, (a6 + 128) % 256 - 128
				local vx, vy, vz = (a1 + a2 * 256) * q, (a3 + a4 * 256) * q, (a5 + a6 * 256) * q
				x = x + (m[1] - now[1]) * vx + (m[2] - now[2]) * vy + (m[3] - now[3]) * vz
				y = y + (m[4] - now[4]) * vx + (m[5] - now[5]) * vy + (m[6] - now[6]) * vz
				z = z + (m[7] - now[7]) * vx + (m[8] - now[8]) * vy + (m[9] - now[9]) * vz
			end
			buf[o + 1], buf[o + 2], buf[o + 3] = buf[o + 1] + x, buf[o + 2] + y, buf[o + 3] + z
		end
		o = o + 9
	end
end

-- which quads of a ribbon begin a segment: 1 byte a quad, 0 = another one across the same segment, 1 = the next segment, 2 = another ribbon
local function segments(b)
	local p, a, out = b.p, b.a, {}
	local function same(i, j) -- vertices i, j (0-based): one point of one line
		for k = 1, 6 do if byte(p, i * 10 + k) ~= byte(p, j * 10 + k) then return false end end
		return not a or byte(a, i + 1) == byte(a, j + 1)
	end
	for q = 0, b.n / 6 - 1 do
		local v = q * 6
		out[q + 1] = char(q == 0 and 2 or same(v, v - 6) and same(v + 1, v - 5) and 0 or same(v, v - 5) and 1 or 2)
	end
	return concat(out)
end

-- A ribbon: its corners go to both sides of its way ON THE SCREEN (EXE; fxsolve.py W = R J: the way (right, down) turned to
-- (-down, right)). The way at a line = from it to the next one, at the last line the one before; as long as it lies across the view.
-- built: buf has every point in the world already, on the owner of now (a smooth one); else all of it is written here, each line worked out once
local LX, LY, LZ, NX, NY, NZ, WR, WU, LINK = {}, {}, {}, {}, {}, {}, {}, {}, {}
-- KH2 keeps 30 places of a ribbon a second, each where its owner stood and turned in that very frame, and lays a natural cubic curve through them (EXE;
-- builder/gmod/ppp.py _ribbon_step, spline, at). The pack's lines lie on the curve of an owner who stands still. So the places are taken out of them, go each to where
-- he was, and the lines onto the new curve: D-BOSS-500. (Line by line, each with the owner of its own time, a fast turning one, as Xaldin's lances, made a comb of it.)
local NOTE = 8 -- a place every 2 frames, in quarter frames as the ages
local QX, QY, QZ = {}, {}, {} -- a line's point on the owner, before his axes (u)
local AL, AN, FQX, FQY, FQZ = {}, {}, {}, {}, {} -- the ages of a segment's two lines; the first line's QX .. of a strip
local S, L, AGE, PLACES, BENDS, W = { {}, {}, {} }, { {}, {}, {} }, {}, { {}, {}, {} }, { {}, {}, {} }, {}
-- the m lines of one strip: S = where they are on the owner of now, L = on his axes, AGE. xx .. zz, px .. = the owner of now, h = his notes (FX.trace)
local function rounded(m, h, t, step, xx, xy, xz, yx, yy, yz, zx, zy, zz, px, py, pz)
	local a0, a1 = AGE[1], AGE[m]
	local n = floor((a1 - a0) / NOTE + 0.5) + 1
	local lone = n < 3 -- (KH2 draws none of these; ours: each line for itself)
	if lone then n = m end
	local even, per = true, m > 1 and (a1 - a0) / (m - 1) or 0
	for l = 2, m - 1 do if abs(AGE[l] - a0 - (l - 1) * per) > 0.51 then even = false break end end
	if even then for l = 2, m - 1 do AGE[l] = a0 + (l - 1) * per end end -- (KH2 lays them evenly; the pack has them to a quarter)
	local X, Y, Z, LX1, LY1, LZ1 = S[1], S[2], S[3], L[1], L[2], L[3]
	local PX, PY, PZ, i = PLACES[1], PLACES[2], PLACES[3], 1
	for k = 1, n do
		local a, u, j = 0, 0, k
		if lone then a, i = AGE[k], k
		else
			a = min(a0 + (k - 1) * NOTE, a1)
			while i < m - 1 and AGE[i + 1] <= a do i = i + 1 end
			local span = AGE[i + 1] - AGE[i]
			u, j = span > 0 and (a - AGE[i]) / span or 0, i + 1
		end
		local wx, wy, wz = X[i] + (X[j] - X[i]) * u, Y[i] + (Y[j] - Y[i]) * u, Z[i] + (Z[j] - Z[i]) * u
		if a > 0 then
			local x, y, z = LX1[i] + (LX1[j] - LX1[i]) * u, LY1[i] + (LY1[j] - LY1[i]) * u, LZ1[i] + (LZ1[j] - LZ1[i]) * u
			local ox, oy, oz, M, N, g = stood(h, t - a * step)
			if not N or N == M then N, g = M, 0 end
			wx = wx + ox - px + (M[1] + (N[1] - M[1]) * g - xx) * x + (M[2] + (N[2] - M[2]) * g - xy) * y + (M[3] + (N[3] - M[3]) * g - xz) * z
			wy = wy + oy - py + (M[4] + (N[4] - M[4]) * g - yx) * x + (M[5] + (N[5] - M[5]) * g - yy) * y + (M[6] + (N[6] - M[6]) * g - yz) * z
			wz = wz + oz - pz + (M[7] + (N[7] - M[7]) * g - zx) * x + (M[8] + (N[8] - M[8]) * g - zy) * y + (M[9] + (N[9] - M[9]) * g - zz) * z
		end
		PX[k], PY[k], PZ[k] = wx, wy, wz
	end
	for d = 1, 3 do
		local x, PLACE, BEND = S[d], PLACES[d], BENDS[d]
		if lone then
			for l = 1, m do x[l] = PLACE[l] end
		else
			BEND[1], BEND[n], W[2] = 0, 0, 4
			BEND[2] = PLACE[3] - 2 * PLACE[2] + PLACE[1]
			for k = 3, n - 1 do
				local c = 1 / W[k - 1]
				BEND[k], W[k] = PLACE[k + 1] - 2 * PLACE[k] + PLACE[k - 1] - BEND[k - 1] * c, 4 - c
			end
			for k = n - 1, 2, -1 do BEND[k] = (BEND[k] - BEND[k + 1]) / W[k] end
			for l = 1, m do
				local at = min((AGE[l] - a0) / NOTE, n - 1)
				local k = min(floor(at), n - 2)
				local u, a, b = at - k, BEND[k + 1], BEND[k + 2]
				x[l] = (((b - a) * u + a * 3) * u + PLACE[k + 2] - PLACE[k + 1] - a * 2 - b) * u + PLACE[k + 1]
			end
		end
	end
end
-- every strip of the ribbon just laid out (LX .. LINK, 1 .. n) rounded, and its width across its new way (k: build_ribbon's)
local function round_strips(n, k, rx, ry, rz, ux, uy, uz, ...)
	local X, Y, Z, QA, QB, QC = S[1], S[2], S[3], L[1], L[2], L[3]
	local from = 1
	while from <= n do
		local to = from
		while LINK[to + 1] do to = to + 1 end
		X[1], Y[1], Z[1], AGE[1] = LX[from], LY[from], LZ[from], AL[from]
		QA[1], QB[1], QC[1] = FQX[from], FQY[from], FQZ[from]
		for i = from, to do
			local l = i - from + 2
			X[l], Y[l], Z[l], AGE[l] = NX[i], NY[i], NZ[i], AN[i]
			QA[l], QB[l], QC[l] = QX[i], QY[i], QZ[i]
		end
		rounded(to - from + 2, ...)
		for i = from, to do
			local l = i - from + 1
			LX[i], LY[i], LZ[i], NX[i], NY[i], NZ[i] = X[l], Y[l], Z[l], X[l + 1], Y[l + 1], Z[l + 1]
			local x, y, z = LX[i] - NX[i], LY[i] - NY[i], LZ[i] - NZ[i]
			local l2 = sqrt(x * x + y * y + z * z)
			if l2 > 1e-6 then WR[i], WU[i] = (x * ux + y * uy + z * uz) * k / l2, -(x * rx + y * ry + z * rz) * k / l2
			elseif i > from then WR[i], WU[i] = WR[i - 1], WU[i - 1]
			else WR[i], WU[i] = 0, 0 end
		end
		from = to + 1
	end
end
local function build_ribbon(buf, b, f, R, U, scale, basis, built)
	local seg = b.seg
	if not seg then
		seg = segments(b)
		b.seg = seg
	end
	local rx, ry, rz, ux, uy, uz = R.x, R.y, R.z, U.x, U.y, U.z
	local ps, cs, as, quads = b.p, b.c, b.a, b.n / 6
	local n, k, q0, qu = 0, b.q[2] * scale / KHCM, b.q[1] * scale, b.q[3]
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(f.yaw, basis)
	local px, py, pz = f.pos.x, f.pos.y, f.pos.z
	local h = as and f.inst and f.inst.trace -- (parts of it stay where their owner was)
	local function line(v) -- vertex v's point in the world, on the owner of now, and on his axes
		if built and not h then return buf[v * 9 + 1], buf[v * 9 + 2], buf[v * 9 + 3] end
		local a1, a2, a3, a4, a5, a6 = byte(ps, v * 10 + 1, v * 10 + 6)
		local x, y, z = (a1 + ((a2 + 128) % 256 - 128) * 256) * q0, (a3 + ((a4 + 128) % 256 - 128) * 256) * q0, (a5 + ((a6 + 128) % 256 - 128) * 256) * q0
		if built then return buf[v * 9 + 1], buf[v * 9 + 2], buf[v * 9 + 3], x, y, z end
		return xx * x + xy * y + xz * z + px, yx * x + yy * y + yz * z + py, zx * x + zy * y + zz * z + pz, x, y, z
	end
	for q = 0, quads - 1 do
		local s = byte(seg, q + 1)
		if s > 0 then
			n = n + 1
			if s == 1 then LX[n], LY[n], LZ[n] = NX[n - 1], NY[n - 1], NZ[n - 1] else LX[n], LY[n], LZ[n], FQX[n], FQY[n], FQZ[n] = line(q * 6) end
			NX[n], NY[n], NZ[n], QX[n], QY[n], QZ[n] = line(q * 6 + 1)
			local x, y, z = LX[n] - NX[n], LY[n] - NY[n], LZ[n] - NZ[n]
			local l = sqrt(x * x + y * y + z * z)
			if l > 1e-6 then
				WR[n], WU[n] = (x * ux + y * uy + z * uz) * k / l, -(x * rx + y * ry + z * rz) * k / l
			elseif s == 1 then WR[n], WU[n] = WR[n - 1], WU[n - 1]
			else WR[n], WU[n] = 0, 0 end
			LINK[n] = s == 1
			if h then AL[n], AN[n] = byte(as, q * 6 + 1), byte(as, q * 6 + 2) end
		end
	end
	LINK[n + 1] = false
	if h then round_strips(n, k, rx, ry, rz, ux, uy, uz, h, f.t - f.u / f.hz, 1 / (4 * f.hz), xx, xy, xz, yx, yy, yz, zx, zy, zz, px, py, pz) end
	local white = f.alpha or 1
	local i = 0
	local x0, y0, z0, x1, y1, z1, X0, Y0, Z0, X1, Y1, Z1
	for q = 0, quads - 1 do
		if byte(seg, q + 1) > 0 then
			i = i + 1
			local j = LINK[i + 1] and i + 1 or i
			local r, u = WR[i], WU[i]
			x0, y0, z0 = rx * r + ux * u, ry * r + uy * u, rz * r + uz * u
			r, u = WR[j], WU[j]
			x1, y1, z1 = rx * r + ux * u, ry * r + uy * u, rz * r + uz * u
			X0, Y0, Z0, X1, Y1, Z1 = LX[i], LY[i], LZ[i], NX[i], NY[i], NZ[i]
		end
		for v = 0, 5 do
			local at = q * 6 + v
			local lo, hi = byte(ps, at * 10 + 7, at * 10 + 8)
			local w, o = lo + ((hi + 128) % 256 - 128) * 256, at * 9
			if v == 1 or v > 3 then
				buf[o + 1], buf[o + 2], buf[o + 3] = X1 + x1 * w, Y1 + y1 * w, Z1 + z1 * w
			else
				buf[o + 1], buf[o + 2], buf[o + 3] = X0 + x0 * w, Y0 + y0 * w, Z0 + z0 * w
			end
			if not built then
				local a1, a2, a3, a4, cr, cg, cb, al = byte(cs, at * 8 + 1, at * 8 + 8)
				buf[o + 4], buf[o + 5] = (a1 + ((a2 + 128) % 256 - 128) * 256) * qu, (a3 + ((a4 + 128) % 256 - 128) * 256) * qu
				if white < 1 then
					al = floor(al * white + 0.5)
				end
				buf[o + 6], buf[o + 7], buf[o + 8], buf[o + 9] = cr, cg, cb, al
			end
		end
	end
	return b.n
end

-- ---- upright parts, and flat ones on uneven ground (D-BOSS-85) ----
-- An UPRIGHT batch (flag 4) of an element with e.up turns to the camera about its owner's up W: ox goes to the right, oy FORWARD, both square to W
-- (KH2's effect camera block +0x180, DATA fxsolve.py: a move along W cannot be told from the point's own; which way the other two look on an
-- owner that lies on its side = GUESS, square to W and as near to the camera's as can be). ground: that way up instead of the world's
local function turned(e, f, basis, right, up, ground)
	if not e.up.x then e.up = { x = e.up[1], y = e.up[2], z = e.up[3] } end -- (gen/fx.lua has it as a list, the packs as x y z)
	local a, xx, xy, xz, yx, yy, yz, zx, zy, zz = e.up, axes9(f.yaw or 0, basis)
	local wx, wy, wz = xx * a.x + xy * a.y + xz * a.z, yx * a.x + yy * a.y + yz * a.z, zx * a.x + zy * a.y + zz * a.z
	local l = sqrt(wx * wx + wy * wy + wz * wz)
	if l == 0 then return right, up end
	wx, wy, wz = wx / l, wy / l, wz / l
	if ground and wz > 0.99 then wx, wy, wz = ground.x, ground.y, ground.z end
	local fx, fy, fz = up.y * right.z - up.z * right.y, up.z * right.x - up.x * right.z, up.x * right.y - up.y * right.x -- the camera's forward
	local rx, ry, rz = fy * wz - fz * wy, fz * wx - fx * wz, fx * wy - fy * wx
	l = sqrt(rx * rx + ry * ry + rz * rz)
	if l < 1e-4 then -- it looks along W: its own right is square to it
		local d = right.x * wx + right.y * wy + right.z * wz
		rx, ry, rz = right.x - wx * d, right.y - wy * d, right.z - wz * d
		l = sqrt(rx * rx + ry * ry + rz * rz)
	end
	rx, ry, rz = rx / l, ry / l, rz / l
	return { x = rx, y = ry, z = rz }, { x = wy * rz - wz * ry, y = wz * rx - wx * rz, z = wx * ry - wy * rx }
end

-- KH2's floors are flat; GMod's are not, and a light 1 cm over a flat floor is half inside a slope (ours).
-- FX.ground(pos, probe, rim) -> { x, y, z = the ground's up under an effect, lift } | nil (it hangs in the air, or too steep). probe(x, y, z) -> the floor's
-- height at x, y near z | nil. Five looks: the middle and RIM u to each side; lift = how far the ground stands out of that plane, at most
-- FX.LIFT (more is a step or a wall: the light ends there)
-- rim (u; nil or up to RIM: as said) = the picture goes that far (his burning floor: 7 m): the plane (least squares) through SPOKES x CIRCLES places all over
-- it, as far as they are the same floor (WIDE: what a boss's ring takes, core/ring.lua FLAT)
local RIM, NEAR, WIDE = 48, 4, Units.khcm_to_u(40)
local SPOKES, CIRCLES = 16, 5
FX.LIFT = 4
local function wide(x, y, z, c, probe, rim)
	local at, n = { { 0, 0, c - z } }, 1
	local X, Y, Z, XX, XY, YY, XZ, YZ = 0, 0, c - z, 0, 0, 0, 0, 0
	for i = 0, SPOKES * CIRCLES - 1 do
		local a, r = i % SPOKES * 2 * math.pi / SPOKES, (floor(i / SPOKES) + 1) / CIRCLES * rim
		local px, py = cos(a) * r, sin(a) * r
		local h = probe(x + px, y + py, z)
		h = h and h - z
		if h and abs(h) <= WIDE then
			n = n + 1
			at[n] = { px, py, h }
			X, Y, Z, XX, XY, YY, XZ, YZ = X + px, Y + py, Z + h, XX + px * px, XY + px * py, YY + py * py, XZ + px * h, YZ + py * h
		end
	end
	XX, XY, YY, XZ, YZ = XX - X * X / n, XY - X * Y / n, YY - Y * Y / n, XZ - X * Z / n, YZ - Y * Z / n
	local d, sx, sy, lift = XX * YY - XY * XY, 0, 0, 0
	if d > 1e-3 * rim ^ 4 then sx, sy = (XZ * YY - YZ * XY) / d, (YZ * XX - XZ * XY) / d end -- (else they lie in one line: level)
	for i = 1, n do lift = max(lift, at[i][3] - sx * at[i][1] - sy * at[i][2]) end
	local l = sqrt(sx * sx + sy * sy + 1)
	return { x = -sx / l, y = -sy / l, z = 1 / l, lift = min(lift, FX.LIFT) }
end
function FX.ground(pos, probe, rim)
	local x, y, z = pos.x, pos.y, pos.z
	local c = probe(x, y, z)
	if not c or abs(c - z) > NEAR then return nil end
	if rim and rim > RIM then return wide(x, y, z, c, probe, rim) end
	local a1, a2, b1, b2 = probe(x + RIM, y, z), probe(x - RIM, y, z), probe(x, y + RIM, z), probe(x, y - RIM, z)
	local function lean(p, m)
		local i, j = p and (p - c) / RIM, m and (c - m) / RIM
		if not (i and j) then return i or j or 0 end
		if abs(i - j) < 0.35 then return (i + j) / 2 end
		if i * j <= 0 then return 0 end -- a kerb or a wall on one side
		return abs(i) < abs(j) and i or j
	end
	local sx, sy = lean(a1, a2), lean(b1, b2)
	local l = sqrt(sx * sx + sy * sy + 1)
	if l > 1.45 then return nil end
	local lift = max(0, c - z, a1 and a1 - z - sx * RIM or 0, a2 and a2 - z + sx * RIM or 0, b1 and b1 - z - sy * RIM or 0, b2 and b2 - z + sy * RIM or 0)
	return { x = -sx / l, y = -sy / l, z = 1 / l, lift = min(lift, FX.LIFT) }
end

-- a picture of the world's own axes that lies on its owner's floor (a landing ring, a magic circle): no higher than 12 cm, no thicker than 2. Looked at once
-- lie (the element's e.lie): also one that is marked as a sprite but has no offset in it (his packs do that with the later frames of a flat one, D-BOSS-181).
-- b.reach = how far it goes from the middle, u
function FX.flat(b, lie)
	if b.lies == nil then
		b.lies = false
		local sprite = (b.flags or 0) % 2 == 1
		if sprite and not lie or b.a then return false end
		local lo, hi, far, n, q = 1e9, -1e9, 0, b.p and b.n or #b.verts / STRIDE, b.p and b.q[1]
		for i = 0, n - 1 do
			local x, y, z
			if q then
				local x1, x2, l, h, z1, z2, a1, a2, a3, a4 = byte(b.p, i * 10 + 1, i * 10 + 10)
				if sprite and a1 + a2 + a3 + a4 > 0 then return false end
				x, y, z = (x1 + ((x2 + 128) % 256 - 128) * 256) * q, (l + ((h + 128) % 256 - 128) * 256) * q, (z1 + ((z2 + 128) % 256 - 128) * 256) * q
			else
				local v, k = b.verts, i * STRIDE
				if sprite and (v[k + 4] ~= 0 or v[k + 5] ~= 0) then return false end
				x, y, z = v[k + 1], v[k + 2], v[k + 3]
			end
			lo, hi, far = min(lo, y), max(hi, y), max(far, x * x + z * z)
			if lo < -1 or hi > 12 or hi - lo > 2 then return false end
		end
		b.lies, b.reach = n > 0, sqrt(far) / KHCM
	end
	return b.lies
end
-- does a batch of this element want to know the ground under it?
function FX.grounded(e, b) return e.up ~= nil and floor((b.flags or 0) / 4) % 2 == 1 or FX.flat(b, e.lie) end

-- FX.mask(batches, i) -> "depth" | "nothing" | nil   (only for an element with e.lie) KH2's mask over the part of the burning disc that the fire has not
-- reached: an opaque ring without a picture that writes depth (DATA the recorded state of bex110.11: dest ZERO, depth write 1) a little over the disc, which
-- is drawn after it and so is hidden there. Its colour is never seen (FOOTAGE ax_ps4 29.5 to 29.8 s: the glass goes on there); a pack has it as two draws, black
-- over it and its colour added: the first is to write depth only, the second is nothing.
-- For packs of an older build: a newer one has it as one draw of blend 4 (gmod/fxpush.py Mask), which cl_fx.lua knows without this look at it.
function FX.mask(bs, i)
	local b, c = bs[i], bs[i + 1]
	if b.masks == nil then
		b.masks = false
		if not b.tex and b.blend == 1 and b.p and c and not c.tex and c.blend == 0 and c.p == b.p then
			local black = true
			for k = 0, b.n - 1 do
				local r, g, l, a = byte(b.c, k * 8 + 5, k * 8 + 8)
				if r + g + l > 0 or a < 255 then black = false break end
			end
			if black then b.masks, c.masks = "depth", "nothing" end
		end
	end
	return b.masks or nil
end

-- FX.lay(f, b, basis) -> pos, basis   where a batch is drawn: a flat one goes along with the ground (f.inst.ground), any other stays
function FX.lay(f, b, basis)
	local g = f.inst and f.inst.ground
	if not g then return f.pos, basis end
	if not FX.grounded(f.inst.e, b) then return f.pos, basis end
	local pos = g.lift > 0 and { x = f.pos.x, y = f.pos.y, z = f.pos.z + g.lift } or f.pos
	if (b.flags or 0) % 2 == 1 and not b.lies or g.z == 1 then return pos, basis end
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(f.yaw or 0, basis)
	if xy * xy + yy * yy > zy * zy * 0.02 then return f.pos, basis end -- its owner lies on the side
	local kx, ky, K = -g.x / g.z, -g.y / g.z, KHCM
	return pos, { x = { x = xx * K, y = yx * K, z = (zx + kx * xx + ky * yx) * K }, y = { x = xy * K, y = yy * K, z = zy * K },
		z = { x = xz * K, y = yz * K, z = (zz + kx * xz + ky * yz) * K } }
end

-- a billboard's own size along the view (b.f, D-BOSS-87): the Drive's ball is one, not a disc: half of it stands before him, and the floor cuts it in a curve
-- between: it runs to the next step with the offsets (class 2 of build_between, which has just set WEIGHT, TI's rule)
local function deepen(buf, b, right, up, scale, between)
	local s, k = b.f, b.q[2] * scale / KHCM
	local fx, fy, fz = (up.y * right.z - up.z * right.y) * k, (up.z * right.x - up.x * right.z) * k, (up.x * right.y - up.y * right.x) * k
	local keys = between and type(b.tk) == "string" and b.tk or nil
	for i = 0, b.n - 1 do
		local l, h = byte(s, i * 2 + 1, i * 2 + 2)
		local z, o = l + ((h + 128) % 256 - 128) * 256, i * 9
		if between then
			local t = floor(i / 3)
			local c = PART[2][keys and byte(keys, t + 1) or b.tk]
			local to, j = b.n1f, b.j1
			if c == 1 then to, j = b.n2f, b.j2 end
			if c > 0 and to then
				j = type(j) == "string" and byte(j, t * 2 + 1) + byte(j, t * 2 + 2) * 256 or t + (j or 0)
				l, h = byte(to, (j * 3 + i % 3) * 2 + 1, (j * 3 + i % 3) * 2 + 2)
				z = z + (l + ((h + 128) % 256 - 128) * 256 - z) * WEIGHT[c]
			end
		end
		buf[o + 1], buf[o + 2], buf[o + 3] = buf[o + 1] + fx * z, buf[o + 2] + fy * z, buf[o + 3] + fz * z
	end
end

-- FX.draw_batch(buf, b, f, right, up, smooth) -> n   one batch of a row f of FX.frames as whoever looks sees it: build_between when smooth and it has a
-- flow, else build_batch; then what stays behind, and a ribbon's width
local FLAT = { x = 0, y = 0, z = 0 }
local function draw_batch(buf, b, f, right, up, smooth)
	local scale, own, e, n = f.scale or 1, f.inst and f.inst.basis, f.inst and f.inst.e, nil
	local pos, basis = FX.lay(f, b, own)
	if e and e.up and floor((b.flags or 0) / 4) % 2 == 1 then right, up = turned(e, f, own, right, up, f.inst.ground) end
	local ribbon = b.p and floor((b.flags or 0) / 8) % 2 == 1 and b.n % 6 == 0
	if ribbon and not (smooth and b.tk) then return build_ribbon(buf, b, f, right, up, scale, basis) end
	local R, U = ribbon and FLAT or right, ribbon and FLAT or up
	if smooth and b.tk then
		n = FX.build_between(buf, b, pos, f.yaw, R, U, f.bound, f.alpha, f.u, scale, basis)
	else
		n = FX.build_batch(buf, b, pos, f.yaw, R, U, f.bound, f.alpha, scale, basis)
	end
	if b.f and not ribbon then deepen(buf, b, right, up, scale, smooth and b.tk) end
	if b.a and not ribbon then left_behind(buf, b, f, scale) end
	if ribbon then build_ribbon(buf, b, f, right, up, scale, basis, true) end
	return n
end
-- f.inst.color = { r, g, b, a }: what a boss's script multiplies all of it with (effect_set_color, EXE) | nil
function FX.draw_batch(buf, b, f, right, up, smooth)
	local n, c = draw_batch(buf, b, f, right, up, smooth), f.inst and f.inst.color
	if c then
		for o = 0, (n - 1) * 9, 9 do
			for k = 1, 4 do buf[o + 5 + k] = max(0, min(255, floor(buf[o + 5 + k] * c[k] + 0.5))) end
		end
	end
	return n
end

return FX
