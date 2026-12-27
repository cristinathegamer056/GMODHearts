-- Effects: many copies of one element at once (Sephiroth's meteors: 16 blasts and stones, 60,000 corners a frame) from meshes they share. Pure, no GMod
-- globals (cl_fx.lua drawOne is the glue). Under GMod: include("kh2sora/core/fxshare.lua"); LuaJIT: require("kh2sora.core.fxshare").
-- Why: every corner handed over costs 200 ns (core/fxlean.lua). A batch that is not turned to the camera is the same in every copy but for its place, turn and
-- size, so it is handed over once, in the element's own space, and each copy is drawn with a matrix. Only for the elements a boss's table names
-- (core/bossgen.lua SHARE): everybody else's effects go the way they did.
--   Share.fits(b, alpha) -> bool        batch b may be drawn so: no corner moves with the camera, no ribbon, nothing left behind, no depth of its own, not fading
--   Share.store() -> S ; Share.get(S, b, mat, now) -> e | nil     e.mesh = draw that; e.want = make it (glue: fill it with the batch built at the origin, yaw 0,
--       size 1; set e.mesh, take e.want away). Equal batches are one: KH2 steps every second recorded frame, and every copy plays the same recording. nil = no room
--   Share.fail(S, e, free) ; Share.sweep(S, now, free) ; Share.clear(S, free)      as core/fxlean.lua's
--   Share.matrix(A, A0, pos, scale, k, eye) -> 12 numbers, row by row    from the element's own space into the world. A = the copy's nine axis numbers
--       (core/fxplay.lua FX.axes), A0 = those of yaw 0 the mesh was built with. k = 1, or how much nearer to the eye all of it is laid
--   Share.near(pos, eye, fwd, cm) -> k     KH2 draws most parts 10 to 100 cm nearer in depth (FX.nearer, a corner at a time). Here the whole copy goes towards the
--       eye: on the screen every point stays where it is, only the depth differs a little from corner to corner. 1 = the eye is about inside it: left where it is
local Share = {}
-- all ours
Share.MAX = 400000 -- corners kept in all (about 19 MB)
Share.KEEP = 5     -- s
local KHCM = 2.54

function Share.fits(b, alpha)
	local fl = b.flags or 0
	return b.p ~= nil and fl % 2 == 0 and math.floor(fl / 8) % 2 == 0 and not b.a and not b.f and (alpha or 1) >= 1
end

function Share.store() return { list = {}, v = 0 } end
function Share.get(S, b, mat, now)
	local l = S.list[b.p]
	if not l then l = {}; S.list[b.p] = l end
	local q = b.q
	for i = 1, #l do
		local e = l[i]
		if e.c == b.c and e.mat == mat and e.q1 == q[1] and e.q3 == q[3] then
			e.at = now
			return not e.no and e or nil
		end
	end
	if S.v + b.n > Share.MAX then return nil end
	local e = { c = b.c, mat = mat, q1 = q[1], q3 = q[3], n = b.n, at = now, want = true }
	S.v = S.v + b.n
	l[#l + 1] = e
	return e
end

local function drop(S, e, free)
	if e.mesh then free(e.mesh) end
	if e.mesh or e.want then S.v = S.v - e.n end
	e.mesh, e.want = nil, nil
end
function Share.fail(S, e, free) drop(S, e, free) e.no = true end -- not tried again while it is asked for
function Share.sweep(S, now, free)
	for p, l in pairs(S.list) do
		for i = #l, 1, -1 do
			if now - l[i].at > Share.KEEP or now < l[i].at - 1 then
				drop(S, l[i], free)
				table.remove(l, i)
			end
		end
		if not l[1] then S.list[p] = nil end
	end
end
function Share.clear(S, free)
	for _, l in pairs(S.list) do for _, e in ipairs(l) do drop(S, e, free) end end
	S.list, S.v = {}, 0
end

function Share.near(pos, eye, fwd, cm)
	local d = (pos.x - eye.x) * fwd.x + (pos.y - eye.y) * fwd.y + (pos.z - eye.z) * fwd.z
	local by = cm / KHCM
	if d < 4 * math.abs(by) then return 1 end
	return (d + by) / d
end

function Share.matrix(A, A0, pos, scale, k, eye)
	local s = scale * k * KHCM * KHCM -- (A0's columns are 1 / 2.54 long: its inverse is itself on the side, times this)
	local px, py, pz = pos.x, pos.y, pos.z
	if k ~= 1 then px, py, pz = eye.x + (px - eye.x) * k, eye.y + (py - eye.y) * k, eye.z + (pz - eye.z) * k end
	local a, b, c, d, e, f, g, h, i = A[1], A[2], A[3], A[4], A[5], A[6], A[7], A[8], A[9]
	local r, t, u, v, w, x, y, z, o = A0[1], A0[2], A0[3], A0[4], A0[5], A0[6], A0[7], A0[8], A0[9]
	return (a * r + b * t + c * u) * s, (a * v + b * w + c * x) * s, (a * y + b * z + c * o) * s, px,
		(d * r + e * t + f * u) * s, (d * v + e * w + f * x) * s, (d * y + e * z + f * o) * s, py,
		(g * r + h * t + i * u) * s, (g * v + h * w + i * x) * s, (g * y + h * z + i * o) * s, pz
end

return Share
