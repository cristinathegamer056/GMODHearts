-- A boss's Keyblade ribbon (plan 5 Task 5, D-BOSS-29): KH2's pppRyjDrawShipolyBone between two points of his live bones, as
-- Sora's (core/trail.lua does the ring, the spline and the fade by place). Pure: no GMod globals. cl_bossfx.lua is the glue.
-- Under GMod: include("kh2sora/core/bossribbon.lua"); LuaJIT: require("kh2sora.core.bossribbon").
--   row = gen/fxdrive.lua boss.<name>.ribbon[id] = { tex, blend, color = {r, g, b}, tail = { {r, g, b} .. }, samples, segs,
--       a = { bone, x, y, z }, b = { bone, x, y, z } }   a / b = the inner / outer point in that bone's own axes, KH cm
--       on = { {first, last}, .. }: the ages (GFR) it is there at, when its effect is longer than it; nil = as long as the effect. It starts from
--       nothing in each: several ribbons one after the other in one element (DATA M_EX910 11 / 12, the Samurai's ten cuts: five each) have a ring
--       each (EXE). look = { {GFR, r, g, b, a}, .. } and a tail's {r, g, b, a}: core/bossfxplay.lua ribbon_look
--   BossRibbon.point(p, pos, basis) -> {x, y, z}   a / b in the world; pos, basis = the bone as drawn (cl_fx.lua bone_basis)
--   BossRibbon.new(row) -> rb
--   BossRibbon.step(rb, age, a, b, cut)   every drawn frame. age = the effect's age in GFR (core/bossfxplay.lua age: the
--       finish scene's freeze stops the ring, its slow part slows it); another `cut` than last time = he was moved or
--       turned at once: it starts again from here (ours: KH2 would draw the jump)
--   BossRibbon.quads(rb, color, alpha) -> verts (the ribbon's own table, filled again by its next call), stride 9, 4 per quad, as core/fxpick.lua trail_quads; {} = nothing yet
--       alpha may be over 1 (KH2's 128 = 1, 255 = 1.99): it is cut at each corner, after the ribbon's own fade
-- EXE (row flag 0x10000): point = bone matrix x (k x L, 0, 0, 1), k = the PAX row's +0x44 / +0x48, L =
--   the bone's length (.mdlx joint +0x1C), + (row +0x4C set) the bone's turn x the row's off (a) / rot (b). The builder has
--   summed them up into a / b. The bone's own axes are not turned over (EXE negates the model's y and z, not the
--   bone's); DATA B_EX390: element 19's points lie 3.7 cm to -y, the side of the light Keyblade's teeth
-- EXE: v is 0xFF0 at the first point (inner), 0x10 at the second (tip); u 0x10 .. 0xFF0 from the new end.
local Trail, Units
if include then
	Trail = include("kh2sora/core/trail.lua")
	Units = include("kh2sora/core/units.lua")
else
	Trail = require("kh2sora.core.trail")
	Units = require("kh2sora.core.units")
end
local floor, min = math.floor, math.min
local KHCM = Units.KHCM_PER_UNIT
local U0, U1 = 16 / 4096, 4080 / 4096 -- 4.12 fixed 0x10 / 0xFF0
local ALWAYS = { { 0, -1 } } -- (open) the effect's own life is the window

local BossRibbon = {}

function BossRibbon.point(p, pos, b)
	local x, y, z = p.x / KHCM, p.y / KHCM, p.z / KHCM
	local X, Y, Z = b.x, b.y, b.z
	return { x = pos.x + X.x * x + Y.x * y + Z.x * z, y = pos.y + X.y * x + Y.y * y + Z.y * z, z = pos.z + X.z * x + Y.z * y + Z.z * z }
end

-- (Trail wants a place and an axis: the first point, and the way to the second one per KH cm of a 1 cm long blade)
function BossRibbon.new(row)
	local on = row.on and {} or nil -- (the row's last age is still there; Trail's stop is out)
	for i, w in ipairs(row.on or {}) do on[i] = { w[1], w[2] + 1 } end
	return { trail = Trail.new({ inner = 0, outer = 1, samples = row.samples }), segs = row.segs, on = on }
end

function BossRibbon.step(rb, age, a, b, cut)
	age = math.max(age, rb.age or 0) -- (a hair back, as at the scene's start, would start Trail again)
	rb.age = age
	Trail.update(rb.trail, cut, rb.on and age or 0, a, { x = (b.x - a.x) * KHCM, y = (b.y - a.y) * KHCM, z = (b.z - a.z) * KHCM }, age / 60, rb.on or ALWAYS)
end

function BossRibbon.quads(rb, color, alpha)
	rb.v, rb.strip = rb.v or {}, rb.strip or {}
	local v, n = rb.v, 0
	local strip = Trail.strip(rb.trail, rb.segs, rb.strip)
	local r, g, b = color[1], color[2], color[3]
	local function put(p, u, tv, a)
		v[n + 1], v[n + 2], v[n + 3], v[n + 4], v[n + 5], v[n + 6], v[n + 7], v[n + 8], v[n + 9] = p.x, p.y, p.z, u, tv, r, g, b, a
		n = n + 9
	end
	for i = 1, #strip - 1 do
		local p, q = strip[i], strip[i + 1]
		local up, uq = U0 + p.u * (U1 - U0), U0 + q.u * (U1 - U0)
		local ap, aq = min(255, floor(p.alpha * alpha * 255 + 0.5)), min(255, floor(q.alpha * alpha * 255 + 0.5))
		put(p.inner, up, U1, ap)
		put(p.outer, up, U0, ap)
		put(q.outer, uq, U0, aq)
		put(q.inner, uq, U1, aq)
	end
	for i = #v, n + 1, -1 do v[i] = nil end
	return v
end

return BossRibbon
