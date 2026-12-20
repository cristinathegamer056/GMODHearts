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
--       never recycled by the shared spark slots and never take one), pool = any (that owner's another pool: his hit sparks) }
--       pos {x,y,z} in GMod units, yaw in GMod degrees (the glue's own world frame). False with no data, an unknown
--       element, or "kiseki" (the blade trail's look, drawn by the trail code, not a spark). With every slot busy the
--       OLDEST instance is recycled.
--   FX.clear(player, ownerPools) -> n   (review I3) ownerPools = true: drops every owner-pool instance (sparks stay); a
--       function(inst): only the owner-pool ones it says true for
--       ends (finalfx, optional) = function(elemName) -> seconds | nil: this one ends too, loop or not, in its own time (core/fxbind.lua)
--   FX.cut(player, owner, tag, now, fade, all, ends) -> n   (fxhook) ends the LOOP instances (E.loop; all = the others too) of that owner + tag: fade <= 0
--       removes them, else they fade out linearly over fade seconds from now (a fading one is not cut again)
--   FX.frames(player, now) -> { {elem, frame, u, pos, yaw, bound, frame_data, alpha, inst} }   the live instances in spawn order; frame is
--       0-based; an instance past its last frame is freed. frame_data = elem.frames[frame + 1] for FX.build.
--   FX.build(elemFrame, pos, yaw, right, up, bound, alpha, scale) -> { {tex, blend, flags, verts} } one entry per batch
--       (alpha 0..1, default 1: scales the vertex alpha; an additive batch (blend 0) also its colour, which is what adds)
--       (tex may be nil: the drawing side picks a plain material); verts are flat GMod world positions + the rest: x,y,z, u,v, r,g,b,a (stride
--       9). right / up = the view's unit vectors {x,y,z} (GMod); bound = the element's `bound` flag (not read: the bake has turned it).
--   FX.build_batch(buf, b, pos, yaw, right, up, bound, alpha, scale) -> n   one batch's n vertices into buf (the same stride 9 values from
--       buf[1]; what lies past 9 * n is left as it was), so a draw reuses one buffer and makes no garbage. b is plain (verts,
--       gen/fx.lua) or packed (n, p, c, q: core/fxpack.lua); both give the same numbers.
--       basis (optional, s9) = { x = {x,y,z}, y = .., z = .. }: where KH2's +x, +y, +z point in GMod (unit vectors), in place of
--       yaw: an element bound to a bone (core/fxbind.lua glue; the Keyblade's appearing)
--   FX.build_between(buf, b, pos, yaw, right, up, bound, alpha, u, scale, basis) -> n   (fxsmooth) as build_batch for a packed batch with a flow
--       (core/fxflow.lua: b.tp, b.tc, b.tk), at the fraction u (0..1) of its frame: what has a partner in KH2's next step is on
--       the way there. FX.frames' u = that fraction. At the moment KH2 shows a step this is build_batch's result.
-- Rate: KH2 steps particles at 30 Hz, phase counted per effect from its start (EXE, research B);
-- with every recorded frame duplicated, that is frameHz = 60 playback of the recording; the frame is floor(t * frameHz).
-- Vertex placement: an unbound element's vertex is already (-p.x, -p.y, p.z) from the bake, a bound one's (p.x, -p.y, -p.z)
-- (builder/gmod/fxdata.py, Dusklight core/kh2fx.cpp place()): both are final, +y up and +z forward, and drawn as they are. Until
-- s9 a bound one was turned a second time here: upside down and back to front (DATA: the packs' heights, the Keyblade's path).
-- GUESS: the offset's forward part was dropped by the bake (0 for 92% of the offset vertices). Dusklight applies
-- oz = -off.z (kh2fx.cpp:196); FX.build moves only along right / up (no third term).
local Params
local Units
if include then
	Params = include("kh2sora/core/params.lua")
	Units = include("kh2sora/core/units.lua")
else
	Params = require("kh2sora.core.params")
	Units = require("kh2sora.core.units")
end

local floor, sin, cos, rad = math.floor, math.sin, math.cos, math.rad

local FX = {}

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
		owner = owner, tag = extra and extra.tag, bone = extra and extra.bone, up = extra and extra.up, noturn = extra and extra.noturn, cap = cap, pool = pool }
	return true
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
		local alpha = 1
		if inst.fade0 then alpha = 1 - (now - inst.fade0) / inst.fadeLen end
		if alpha > 1 then alpha = 1 end
		if f < #inst.e.frames and alpha > 0 then
			kept = kept + 1
			live[kept] = inst
			local o = inst.row or { elem = inst.elem, inst = inst }
			inst.row = o
			o.frame, o.u, o.pos, o.yaw, o.alpha = f, t - f, inst.pos, inst.yaw, alpha
			o.bound, o.frame_data, o.scale = inst.e.bound and true or false, inst.e.frames[f + 1], inst.scale
			n = n + 1
			out[n] = o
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

function FX.build_batch(buf, b, pos, yaw, right, up, bound, alpha, scale, basis) -- scale: magic 2, nil = 1
	alpha = alpha or 1
	scale = scale or 1
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(yaw, basis)
	local bb = (b.flags or 0) % 2 == 1 -- billboard: ox, oy are live
	local ca = (alpha < 1 and (b.blend or 0) == 0) and alpha or 1 -- additive: the colour fades too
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
			cr, cg, cb = floor(cr * ca + 0.5), floor(cg * ca + 0.5), floor(cb * ca + 0.5)
			al = floor(al * alpha + 0.5)
		end
		buf[o + 1], buf[o + 2], buf[o + 3], buf[o + 4], buf[o + 5] = gx, gy, gz, tu, tv
		buf[o + 6], buf[o + 7], buf[o + 8], buf[o + 9] = cr, cg, cb, al
		o = o + 9
	end
	return n
end

-- (no branch per number: LuaJIT compiles one path for the loop; with the branches of build_batch twice over it took six times as long)
local PART = { {}, {}, {}, {} } -- triangle byte -> its class of place / offset / colour / uv
for k = 0, 255 do
	for g = 1, 4 do PART[g][k] = floor(k / 4 ^ (g - 1)) % 4 end
end
local WEIGHT = { [0] = 0, 0, 0, 0 }
function FX.build_between(buf, b, pos, yaw, right, up, bound, alpha, u, scale, basis) -- scale: magic 2 (Magnet), nil = 1
	alpha, scale = alpha or 1, scale or 1
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = axes9(yaw, basis)
	local bb = (b.flags or 0) % 2 == 1 and 1 / KHCM or 0
	local ca = (alpha < 1 and (b.blend or 0) == 0) and alpha or 1
	local px, py, pz = pos.x, pos.y, pos.z
	local rx, ry, rz, ux, uy, uz = right.x, right.y, right.z, up.x, up.y, up.z
	local ps, cs, pt, ct, tk = b.p, b.c, b.tp, b.tc, b.tk
	local qp, qo, qu = b.q[1] * scale, b.q[2] * bb * scale, b.q[3]
	local W, P1, P2, P3, P4 = WEIGHT, PART[1], PART[2], PART[3], PART[4]
	W[1], W[2], W[3] = u * 0.5, 0.5 + u * 0.5, u -- the halves of a step; a step of one frame (FxFlow.W)
	local keys = type(tk) == "string" and tk or nil
	local o = 0
	for t = 0, b.n / 3 - 1 do
		local key = keys and byte(keys, t + 1) or tk
		local wp, wo, wc, wu = W[P1[key]], W[P2[key]], W[P3[key]], W[P4[key]]
		for i = t * 3, t * 3 + 2 do
			local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10 = byte(ps, i * 10 + 1, i * 10 + 10)
			local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10 = byte(pt, i * 10 + 1, i * 10 + 10)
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
			b1, b2, b3, b4, b5, b6, b7, b8 = byte(ct, i * 8 + 1, i * 8 + 8)
			a2, b2, a4, b4 = (a2 + 128) % 256 - 128, (b2 + 128) % 256 - 128, (a4 + 128) % 256 - 128, (b4 + 128) % 256 - 128
			x, y = a1 + a2 * 256, a3 + a4 * 256
			buf[o + 4], buf[o + 5] = (x + (b1 + b2 * 256 - x) * wu) * qu, (y + (b3 + b4 * 256 - y) * wu) * qu
			buf[o + 6] = floor(floor(a5 + (b5 - a5) * wc + 0.5) * ca + 0.5)
			buf[o + 7] = floor(floor(a6 + (b6 - a6) * wc + 0.5) * ca + 0.5)
			buf[o + 8] = floor(floor(a7 + (b7 - a7) * wc + 0.5) * ca + 0.5)
			buf[o + 9] = floor(floor(a8 + (b8 - a8) * wc + 0.5) * alpha + 0.5)
			o = o + 9
		end
	end
	return b.n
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

return FX
