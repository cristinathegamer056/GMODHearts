-- Effects: the same picture with fewer vertices handed to the engine. Pure, no GMod globals (cl_fx.lua Pub.draw is the glue).
-- Under GMod: include("kh2sora/core/fxlean.lua"); LuaJIT: require("kh2sora.core.fxlean").
-- Why: 15000 to 38000 corners a frame in the Roxas fight, each handed over with five calls into the engine (200 ns in the game; working one out
-- takes 50). 82 to 97 of 100 belong to two triangles with a common edge (one quad, 4 corners instead of 6), a third to a half of them lie outside
-- the view, and his sky (bex390.37), half of all, is mostly the same in every frame.
--   Lean.view(eye, forward, right, up, screen, w) -> V | nil   the sides of the view, as the engine itself has it now: screen(x, y, z) -> where a point
--       is on it, in pixels, w = its width (cl_fx.lua: Vector:ToScreen). Rather too wide than too narrow; nil = not a view from that eye straight
--       ahead (nothing is left out then). V is used again by the next call. V.h, V.v = the view itself,
--       tan of half its angle across and up
--   Lean.pick(buf, n, V, idx) -> prims, per   buf = n vertices of core/fxplay.lua's build_* (9 numbers each), three a triangle. idx gets the offset of
--       every corner to hand over, per = 4 (quads; a lone triangle has its last corner twice) or 3 (triangles, where that is less), the
--       order of the triangles kept. A quad is cut along the edge its two triangles share (Source cuts 0 1 2, 0 2 3), so every number in the
--       picture stays. All the corners outside one side of V: left out
--   Lean.quads(buf, n, V, idx) -> prims   the same for vertices that are quads already (a ribbon's)
--   Lean.steady(frames, f, i, b) -> bool   batch i of recorded frame f (0-based) is the same for a while
--   Lean.store() -> S ; Lean.keep(S, b, mat, pos, yaw, scale, alpha, basis, frame, now) -> e | nil   a steady batch as it is drawn now: e.mesh = draw
--       that; e.want = make it (glue: set e.mesh and take e.want away); neither = draw it as any other. Compared: the batch's
--       places, colours, scales (q) and flags, the material, the place, turn, scale and fade it is drawn with
--   Lean.fail(S, e, free)   the mesh made for e could not be filled
--   Lean.sweep(S, now, free) ; Lean.clear(S, free)   free(mesh) for what was not drawn for KEEP s ; for all
local byte, abs = string.byte, math.abs

local Lean = { chunk = debug.getinfo(1, "f").func } -- (core/fxjit.lua)
-- all ours
Lean.MIN = 60       -- vertices: a smaller batch is not worth a mesh of its own
Lean.AHEAD = 8      -- recorded frames a steady one stays the same (KH2 steps every second one)
Lean.WAIT = 4       -- frames it is drawn in the same place before the mesh is made
Lean.KEEP = 3       -- s
Lean.MAX = 120000   -- vertices kept in all (about 4 MB; his sky three times over: 16000)
Lean.WIDER = 1.03   -- the view's sides are set this much farther out

local V = {}
local function plane(k, e, x, y, z)
	V[k], V[k + 1], V[k + 2], V[k + 3] = x, y, z, x * e.x + y * e.y + z * e.z
end
local FAR = 100 -- u: the points asked for lie that far ahead
function Lean.view(eye, f, r, u, screen, w)
	local cx, cy, X, Y, Z = nil, nil, eye.x + f.x * FAR, eye.y + f.y * FAR, eye.z + f.z * FAR
	cx, cy = screen(X, Y, Z)
	local ax, ay = screen(X + r.x * FAR, Y + r.y * FAR, Z + r.z * FAR)
	local bx, by = screen(X + u.x * FAR, Y + u.y * FAR, Z + u.z * FAR)
	if not (cx and ax and bx) or w < 1 then return nil end
	local sx, sy = ax - cx, cy - by -- pixels for as far to the side as ahead
	-- the eye is in the middle of the picture, not rolled, not mirrored, and a pixel is as wide as high
	if not (sx > w * 0.05 and sx < w * 20 and abs(sx - sy) < sx * 0.02 and abs(cx - w / 2) < w * 0.01 and abs(ay - cy) < sx * 0.01 and abs(bx - cx) < sx * 0.01) then return nil end
	local h, v = cx / sx * Lean.WIDER, cy / sy * Lean.WIDER
	if not (v > 0) then return nil end
	V.h, V.v = cx / sx, cy / sy
	plane(1, eye, f.x, f.y, f.z)
	plane(5, eye, f.x * h + r.x, f.y * h + r.y, f.z * h + r.z)
	plane(9, eye, f.x * h - r.x, f.y * h - r.y, f.z * h - r.z)
	plane(13, eye, f.x * v + u.x, f.y * v + u.y, f.z * v + u.z)
	plane(17, eye, f.x * v - u.x, f.y * v - u.y, f.z * v - u.z)
	return V
end

local function same(t, a, b)
	return t[a + 1] == t[b + 1] and t[a + 2] == t[b + 2] and t[a + 3] == t[b + 3] and t[a + 4] == t[b + 4] and t[a + 5] == t[b + 5]
		and t[a + 6] == t[b + 6] and t[a + 7] == t[b + 7] and t[a + 8] == t[b + 8] and t[a + 9] == t[b + 9]
end
-- the four corners of the triangles at a and b, the shared ones first and third | nil
local function join(t, a, b)
	if same(t, b, a + 18) and same(t, b + 9, a + 9) then return a + 9, a, a + 18, b + 18 end -- (nearly all: 0 1 2, 2 1 3)
	for i = 0, 18, 9 do
		for j = 0, 18, 9 do
			local p, q, x, y = a + (i + 9) % 27, a + (i + 18) % 27, b + (j + 9) % 27, b + (j + 18) % 27
			if same(t, p, x) and same(t, q, y) or same(t, p, y) and same(t, q, x) then return p, a + i, q, b + j end
		end
	end
end
local function outside(t, w, a, b, c, d)
	local ax, ay, az, bx, by, bz = t[a + 1], t[a + 2], t[a + 3], t[b + 1], t[b + 2], t[b + 3]
	local cx, cy, cz, dx, dy, dz = t[c + 1], t[c + 2], t[c + 3], t[d + 1], t[d + 2], t[d + 3]
	for k = 1, 17, 4 do
		local x, y, z, o = w[k], w[k + 1], w[k + 2], w[k + 3]
		if x * ax + y * ay + z * az < o and x * bx + y * by + z * bz < o and x * cx + y * cy + z * cz < o and x * dx + y * dy + z * dz < o then return true end
	end
	return false
end
local two = {}
function Lean.pick(buf, n, w, idx)
	local a, last, k, lone = 0, (n - n % 3) * 9, 0, 0
	while a < last do
		local p, q, r, s
		if a + 27 < last then p, q, r, s = join(buf, a, a + 27) end
		local step = 54
		if not p then p, q, r, s, step = a, a + 9, a + 18, a + 18, 27 end
		if not (w and outside(buf, w, p, q, r, s)) then
			idx[k + 1], idx[k + 2], idx[k + 3], idx[k + 4] = p, q, r, s
			k = k + 4
			if step == 27 then lone = lone + 1 end
		end
		a = a + step
	end
	local prims = k / 4
	if lone <= 2 * (prims - lone) then return prims, 4 end
	for i = 1, k do two[i] = idx[i] end
	local o = 0
	for i = 0, k - 4, 4 do
		local p, q, r, s = two[i + 1], two[i + 2], two[i + 3], two[i + 4]
		idx[o + 1], idx[o + 2], idx[o + 3] = p, q, r
		o = o + 3
		if r ~= s then
			idx[o + 1], idx[o + 2], idx[o + 3] = p, r, s
			o = o + 3
		end
	end
	return o / 3, 3
end

function Lean.quads(buf, n, w, idx)
	local k = 0
	for a = 0, (n - n % 4) * 9 - 36, 36 do
		if not outside(buf, w, a, a + 9, a + 18, a + 27) then
			idx[k + 1], idx[k + 2], idx[k + 3], idx[k + 4] = a, a + 9, a + 18, a + 27
			k = k + 4
		end
	end
	return k / 4
end

-- ---- what stays the same ----
local function steps(b) return b.tk == nil or b.tk == 0 end
function Lean.steady(frames, f, i, b)
	if b.a or b.f or b.push or math.floor((b.flags or 0) / 8) % 2 == 1 then return false end -- left behind, a depth of its own or pushed along the view, or turned to the camera
	if not b.p or b.n < Lean.MIN or not steps(b) then return false end -- (gen/fx.lua's plain batches have verts, and no p or n)
	local g = frames[f + 1 + Lean.AHEAD] or frames[f + 1 - Lean.AHEAD]
	local c = g and g.batches[i]
	return c ~= nil and c.p == b.p and c.c == b.c -- (equal strings are one string in Lua: no work)
end

local function still(b) -- no corner is moved along the camera's axes
	if (b.flags or 0) % 2 == 0 then return true end
	for i = 0, b.n - 1 do
		local p, q, r, s = byte(b.p, i * 10 + 7, i * 10 + 10)
		if p + q + r + s ~= 0 then return false end
	end
	return true
end

function Lean.store() return { list = {}, v = 0 } end
local SPARE = 3 -- places at once that are watched for one batch without a mesh

local function axes(e, m)
	local X, Y, Z = m.x, m.y, m.z
	return e.turned and e[1] == X.x and e[2] == X.y and e[3] == X.z and e[4] == Y.x and e[5] == Y.y and e[6] == Y.z and e[7] == Z.x and e[8] == Z.y and e[9] == Z.z
end
local function match(e, b, mat, pos, yaw, scale, alpha, basis)
	local q = b.q
	if e.q1 ~= q[1] or e.q2 ~= q[2] or e.q3 ~= q[3] or e.flags ~= b.flags then return false end
	if e.c ~= b.c or e.mat ~= mat or e.x ~= pos.x or e.y ~= pos.y or e.z ~= pos.z or e.scale ~= scale or e.alpha ~= alpha then return false end
	if not basis then return not e.turned and e.yaw == yaw end
	return axes(e, basis)
end
function Lean.keep(S, b, mat, pos, yaw, scale, alpha, basis, frame, now)
	local l = S.list[b.p]
	if not l then
		l = {}
		S.list[b.p] = l
	end
	local old, idle = nil, 0
	for i = 1, #l do
		local e = l[i]
		if match(e, b, mat, pos, yaw, scale, alpha, basis) then
			if e.frame ~= frame then e.frame, e.seen = frame, e.seen + 1 end
			e.at = now or 0
			if not e.mesh and not e.want and not e.no and e.seen > Lean.WAIT then
				if not still(b) then e.no = true
				elseif S.v + b.n <= Lean.MAX then
					e.want, e.n = true, b.n
					S.v = S.v + b.n
				end
			end
			return e
		end
		if not e.mesh and not e.want then
			idle = idle + 1
			if e.frame ~= frame and (not old or e.frame < old.frame) then old = e end
		end
	end
	if idle < SPARE and not old then
		old = {}
		l[#l + 1] = old
	end
	if not old then return nil end
	old.c, old.mat, old.x, old.y, old.z, old.yaw, old.scale, old.alpha = b.c, mat, pos.x, pos.y, pos.z, yaw, scale, alpha
	old.q1, old.q2, old.q3, old.flags = b.q[1], b.q[2], b.q[3], b.flags
	old.turned = basis ~= nil
	if basis then
		local X, Y, Z = basis.x, basis.y, basis.z
		old[1], old[2], old[3], old[4], old[5], old[6], old[7], old[8], old[9] = X.x, X.y, X.z, Y.x, Y.y, Y.z, Z.x, Z.y, Z.z
	end
	old.frame, old.seen, old.no, old.at = frame, 1, nil, now or 0
	return old
end

local function drop(S, e, free)
	if e.mesh then free(e.mesh) end
	if e.mesh or e.want then S.v = S.v - e.n end
	e.mesh, e.want = nil, nil
end
function Lean.fail(S, e, free) drop(S, e, free) e.no = true end -- its filling failed: gone, and not tried again
function Lean.sweep(S, now, free)
	for p, l in pairs(S.list) do
		for i = #l, 1, -1 do
			if now - l[i].at > Lean.KEEP or now < l[i].at - 1 then
				drop(S, l[i], free)
				table.remove(l, i)
			end
		end
		if not l[1] then S.list[p] = nil end
	end
end
function Lean.clear(S, free)
	for _, l in pairs(S.list) do for _, e in ipairs(l) do drop(S, e, free) end end
	S.list, S.v = {}, 0
end

return Lean
