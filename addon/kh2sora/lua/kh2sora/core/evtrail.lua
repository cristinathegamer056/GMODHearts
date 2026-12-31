-- The trail in the last 0.4 s of a boss's start scene (D-BOSS-162, D-BOSS-478): the picture before stays on the screen, all but a round clear middle. Pure: no GMod globals (tests/test_evtrail.lua).
-- Drawn by cl_bosstrail.lua. The numbers are the build's (gen `start.trail`, builder/boss/evtrail.py): DATA, his mission's effect file `miss`, element 0, in all seven missions the same bytes.
-- A cone round the way the camera looks, in the camera's own axes: rings { r, ahead (cm), alpha }, sides corners each, clear at the inner one = the hole. steps[k + 1] = { push (cm), alpha } of KH2's
-- frame k. A corner shows the picture before at itself + push x (nx nz, ny nz, nz) of its normal (EXE).
--   T.good(trail) -> bool
--   T.step(start, g) -> k | nil     g = KH2's frames (1/60 s) since the fight's start; -2, -1 = it begins in a moment: the picture is kept already
--   T.alpha(corner, step, n) -> 0..1     (2 - a) a of both together (EXE, 2.0 = EXE); n = how many of KH2's frames the kept picture is old: each would have laid it on once more
--   T.light(a, n) -> 0.. of the picture before that a place with KH2's glow gets on top; a = its T.alpha. The glow (EXE) adds what is there, the picture before in it, once more at full
--                    strength: twice as much from frame to frame, so 2^n in all
--   T.mesh(out, trail, k, v, w, h, n) -> corners     out[i] = { x, y (pixels), u, v (0 .. 1), alpha }, three a triangle; v = tan of half the angle of view up; w, h = the screen
local T = {}
local floor, min, max, sqrt, cos, sin, pi = math.floor, math.min, math.max, math.sqrt, math.cos, math.sin, math.pi
T.BEFORE = 2 -- frames

local function num(x, lo, hi) return type(x) == "number" and x == x and x >= lo and x <= hi end
function T.good(t)
	if type(t) ~= "table" or type(t.rings) ~= "table" or type(t.steps) ~= "table" then return false end
	if not (num(t.sides, 3, 256) and num(t.across, -1, 1) and num(t.into, -1, 1)) or #t.rings < 2 or #t.rings > 64 or #t.steps < 1 or #t.steps > 600 then return false end
	for _, r in ipairs(t.rings) do if type(r) ~= "table" or not (num(r[1], 1e-3, 1e4) and num(r[2], 1e-3, 1e4) and num(r[3], 0, 1)) then return false end end
	for _, s in ipairs(t.steps) do if type(s) ~= "table" or not (num(s[1], -1e4, 1e4) and num(s[2], 0, 1)) then return false end end
	return true
end

function T.step(start, g)
	if not start.smear or not start.trail then return nil end
	local k = floor(g - start.smear + 1e-4)
	if k < -T.BEFORE or k >= #start.trail.steps then return nil end
	return k
end

function T.alpha(corner, step, n)
	local a = corner * step
	return ((2 - a) * a) ^ n
end

function T.light(a, n) return (2 ^ n - 1) * a end

local function put(out, n, x, y, u, v, a)
	local c = out[n]
	if not c then c = {} out[n] = c end
	c[1], c[2], c[3], c[4], c[5] = x, y, min(max(u, 0), 1), min(max(v, 0), 1), a
	return n
end
function T.mesh(out, trail, k, v, w, h, n)
	local step, half, corner, count = trail.steps[k + 1], h / 2, sqrt(w * w + h * h) / 2, 0
	local across, into = step[1] * trail.across * trail.into, step[1] * trail.into
	local function at(r, side)
		local c, s = cos(side * 2 * pi / trail.sides), sin(side * 2 * pi / trail.sides)
		local there, from = r[1] / r[2] / v * half, (r[1] + across) / max(r[2] + into, 1e-3) / v * half
		count = put(out, count + 1, w / 2 + c * there, half + s * there, 0.5 + c * from / w, 0.5 + s * from / h, T.alpha(r[3], step[2], n))
	end
	for i = 1, #trail.rings - 1 do
		local a, b = trail.rings[i], trail.rings[i + 1]
		if a[1] / a[2] / v * half < corner then -- (the inner ring lies past the screen's corners: all of it does)
			for s = 0, trail.sides - 1 do
				at(a, s) at(b, s) at(b, s + 1)
				at(a, s) at(b, s + 1) at(a, s + 1)
			end
		end
	end
	return count
end

return T
