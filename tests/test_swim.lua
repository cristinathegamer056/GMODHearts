-- core/swim.lua and cl_swim.lua: our own swimming on a made-up skeleton with KH2's bone names (no KH2 numbers)
local check = require("lib.check")
local Swim = require("kh2sora.core.swim")
local deg = math.deg

-- a plain body, looking along +x, z up, his left +y; every bone's x axis to his left (KH2's hinge). name, parent, place
local BONES = { { "b000", nil, 0, 0, 40 }, { "b001", "b000", 0, 0, 40 }, { "b002", "b001", 0, 0, 40 }, { "b003", "b002", 0, 0, 34 }, { "b064", "b000", 0, 0, 40 }, { "b065", "b064", 0, 0, 40 },
	{ "b066", "b065", 0, 0, 42 }, { "b067", "b066", 0, 0, 44 }, { "b068", "b067", 0, 0, 52 }, { "b137", "b068", 0, 0, 52 }, { "b138", "b137", 0, 0, 55 }, { "b140", "b138", 0, 0, 55 }, { "b141", "b140", 0, 0, 61 },
	{ "face", "b140", 5, 0, 58 }, { "stray", nil, 9, 9, 9 } }
for _, s in ipairs({ { "b011", "b012", "b013", "b015", "b017", "b078", "b079", "b080", "b086", "finger", 1 }, { "b040", "b041", "b042", "b044", "b046", "b170", "b171", "b172", "b178", "finger2", -1 } }) do
	local y = s[11]
	for _, b in ipairs({ { s[1], "b003", 0, 3 * y, 34 }, { s[2], s[1], 1, 3 * y, 22 }, { s[3], s[2], 0, 3 * y, 6 }, { s[4], s[3], 0, 3 * y, 6 }, { s[5], s[4], 6, 3 * y, 3 },
		{ s[6], "b068", 0, 5 * y, 50 }, { s[7], s[6], -1, 6 * y, 41 }, { s[8], s[7], 0, 7 * y, 33 }, { s[9], s[8], 0, 7 * y, 31 }, { s[10], s[8], 1, 7 * y, 30 } }) do BONES[#BONES + 1] = b end
end
local at = {}
for i, b in ipairs(BONES) do at[b[1]] = i - 1 end
local function name(i) return BONES[i + 1][1] end
local function parent(i) local p = BONES[i + 1][2] return p and at[p] or -1 end
local function body(lean, ox, oy, oz, yaw) -- its matrices as some KH2 motion might leave them: leaning, moved, turned
	local B, c, s = {}, math.cos(lean or 0), math.sin(lean or 0)
	local cy, sy = math.cos(yaw or 0), math.sin(yaw or 0)
	local function put(x, y, z) x, z = x * c + (z - 40) * s, 40 + (z - 40) * c - x * s return x * cy - y * sy, x * sy + y * cy, z end
	for i, b in ipairs(BONES) do
		local o = (i - 1) * 12
		local x, y, z = put(b[3], b[4], b[5])
		local function col(k, vx, vy, vz) local px, py, pz = put(vx, vy, 40 + vz) B[o + k], B[o + 4 + k], B[o + 8 + k] = px, py, pz - 40 end
		col(1, 0, 1, 0); col(2, -1, 0, 0); col(3, 0, 0, 1)
		B[o + 4], B[o + 8], B[o + 12] = x + (ox or 0), y + (oy or 0), z + (oz or 0)
	end
	return B
end
local rig = Swim.rig(#BONES, name, parent)
local function pos(B, n) local o = at[n] * 12 return B[o + 4], B[o + 8], B[o + 12] end
local function dist(B, a, b) local x, y, z = pos(B, a) local u, v, w = pos(B, b) return math.sqrt((x - u) ^ 2 + (y - v) ^ 2 + (z - w) ^ 2) end
local function bend(B, a, j, e) -- deg at a joint: 180 = straight
	local ax, ay, az = pos(B, a) local jx, jy, jz = pos(B, j) local ex, ey, ez = pos(B, e)
	local ux, uy, uz, vx, vy, vz = ax - jx, ay - jy, az - jz, ex - jx, ey - jy, ez - jz
	return deg(math.acos(math.max(-1, math.min(1, (ux * vx + uy * vy + uz * vz) / math.sqrt((ux * ux + uy * uy + uz * uz) * (vx * vx + vy * vy + vz * vz))))))
end
local function swimmer(vh, vz, t) local st = Swim.new() for _ = 1, (t or 2) * 60 do Swim.step(st, 1 / 60, true, vh, vz or 0) end return st end
local CASES = { { "swims", 157, 0 }, { "treads water", 0, 0 }, { "dives", 100, -100 }, { "rises", 0, 130 }, { "fast", 400, 0 } }

check.run("only KH2's skeleton; nothing moves on land", function()
	check.eq(rig ~= nil, true); check.eq(Swim.rig(3, name, parent), nil)
	local st, B, C = Swim.new(), body(), body()
	check.eq(Swim.step(st, 0.016, false, 200, 0), false)
	Swim.pose(rig, st, B, 0, 0, 0, 0)
	for i = 1, #C do check.eq(B[i], C[i]) end
end)

check.run("no joint breaks, no bone is stretched, nothing jumps: swimming, treading, up, down, fast, over any KH2 pose", function()
	for _, k in ipairs(CASES) do
		for _, lean in ipairs({ 0, 1.4 }) do
			local st, last = swimmer(k[2], k[3]), nil
			for f = 1, 200 do
				Swim.step(st, 1 / 60, true, k[2], k[3])
				local B, A = body(lean, 100, -50, 20, 0.7), body(lean, 100, -50, 20, 0.7)
				Swim.pose(rig, st, B, 100, -50, 20, 0.7)
				for i = 1, #B do check.eq(B[i] == B[i] and math.abs(B[i]) < 1e4, true, "a number") end
				for i = 1, #BONES do local p = BONES[i][2] if p then check.near(dist(B, BONES[i][1], p), dist(A, BONES[i][1], p), 1e-6, BONES[i][1]) end end
				for _, j in ipairs({ { "b011", "b012", "b013" }, { "b040", "b041", "b042" }, { "b078", "b079", "b080" }, { "b170", "b171", "b172" } }) do
					local a = bend(B, j[1], j[2], j[3])
					check.eq(a > 35 and a < 172, true, ("%s, %s: %.0f deg"):format(k[1], j[2], a))
				end
				if last then for _, n in ipairs({ "b080", "b172", "b013", "b042", "b140", "b000" }) do
					local x, y, z = pos(B, n) local l = last[n]
					check.eq(math.sqrt((x - l[1]) ^ 2 + (y - l[2]) ^ 2 + (z - l[3]) ^ 2) < 5, true, k[1] .. ": " .. n .. " jumps")
				end end
				last = {} for _, n in ipairs({ "b080", "b172", "b013", "b042", "b140", "b000" }) do last[n] = { pos(B, n) } end
			end
		end
	end
end)

check.run("knees bend to the front, elbows to the back or outside; every bone keeps a square set of axes; hands and faces go with him", function()
	for _, k in ipairs(CASES) do
		local st = swimmer(k[2], k[3])
		for f = 1, 90 do
			Swim.step(st, 1 / 60, true, k[2], k[3])
			local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
			for i = 0, #BONES - 1 do
				local o = i * 12
				local a, b, c = { B[o + 1], B[o + 5], B[o + 9] }, { B[o + 2], B[o + 6], B[o + 10] }, { B[o + 3], B[o + 7], B[o + 11] }
				local function dot(p, q) return p[1] * q[1] + p[2] * q[2] + p[3] * q[3] end
				check.near(dot(a, a), 1, 1e-6); check.near(dot(b, b), 1, 1e-6); check.near(dot(a, b), 0, 1e-6)
				check.near(a[1] * (b[2] * c[3] - b[3] * c[2]) - a[2] * (b[1] * c[3] - b[3] * c[1]) + a[3] * (b[1] * c[2] - b[2] * c[1]), 1, 1e-6, "not mirrored")
			end
			-- the hinge: shin and forearm turn about the bone's own x axis only, a knee one way, an elbow the other
			for _, j in ipairs({ { "b011", "b012", "b013", 1 }, { "b040", "b041", "b042", 1 }, { "b078", "b079", "b080", -1 }, { "b170", "b171", "b172", -1 } }) do
				local ax, ay, az = pos(B, j[1]) local jx, jy, jz = pos(B, j[2]) local ex, ey, ez = pos(B, j[3])
				local ux, uy, uz, vx, vy, vz = jx - ax, jy - ay, jz - az, ex - jx, ey - jy, ez - jz
				local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
				local o = at[j[1]] * 12
				local l = math.sqrt(nx * nx + ny * ny + nz * nz)
				check.near((nx * B[o + 1] + ny * B[o + 5] + nz * B[o + 9]) / l, j[4], 0.02, k[1] .. " " .. j[2])
			end
			check.near(dist(B, "finger", "b080"), dist(body(), "finger", "b080"), 1e-6); check.near(dist(B, "face", "b140"), dist(body(), "face", "b140"), 1e-6)
			local x, y, z = pos(B, "stray"); check.eq(x == 9 and y == 9 and z == 9, true)
		end
	end
end)

check.run("the hinges hold half way between treading and the stroke too; in the fades to and from KH2's pose they still bend to their own side", function()
	local JOINTS = { { "b011", "b012", "b013", 1 }, { "b040", "b041", "b042", 1 }, { "b078", "b079", "b080", -1 }, { "b170", "b171", "b172", -1 } }
	local function hinge(B, j) -- 1 = the limb bends exactly about the bone's own x axis, to the right side
		local ax, ay, az = pos(B, j[1]) local jx, jy, jz = pos(B, j[2]) local ex, ey, ez = pos(B, j[3])
		local ux, uy, uz, vx, vy, vz = jx - ax, jy - ay, jz - az, ex - jx, ey - jy, ez - jz
		local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
		local o = at[j[1]] * 12
		return (nx * B[o + 1] + ny * B[o + 5] + nz * B[o + 9]) / math.sqrt(nx * nx + ny * ny + nz * nz) * j[4]
	end
	local st, low = swimmer(157), 1
	for s = 0, 10 do for f = 0, 19 do
		st.s, st.t, st.legs, st.arms = s / 10, f / 20, f * 0.37 % 1, f * 0.23 % 1
		st.w = 1
		local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
		for _, j in ipairs(JOINTS) do
			check.near(hinge(B, j), 1, 0.02, ("mix %g, %g: %s"):format(s / 10, f / 20, j[2]))
			local a = bend(B, j[1], j[2], j[3]) check.eq(a > 35 and a < 174, true, j[2] .. " " .. a)
		end
		for w = 1, 9 do
			st.w = w / 10
			B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
			for _, j in ipairs(JOINTS) do low = math.min(low, hinge(B, j)) check.eq(bend(B, j[1], j[2], j[3]) > 35, true) end
		end
	end end
	check.eq(low > 0, true, "the wrong way in a fade: " .. low)
end)

check.run("he leans as far into a bend at 300 pictures a second as at 60, though his turning comes in ticks (review)", function()
	local lean = {}
	for _, fps in ipairs({ 30, 60, 300 }) do
		local st = swimmer(157)
		for f = 1, 2 * fps do Swim.step(st, 1 / fps, true, 157, 0, math.rad(120) * math.floor(f / fps * 66 + 1e-6) / 66) end
		lean[#lean + 1] = st.bank
	end
	for _, b in ipairs(lean) do check.near(b, 120 * Swim.BANK_PER, 1.5) end
end)

check.run("a breaststroke: hands together in front, pulled back and round, heels up as the hands go forward, then the kick; a body on its front, upright on the spot", function()
	local st = swimmer(157)
	local wide, front, back, heel, kick = 0, -99, 99, 99, 0
	for f = 0, 99 do
		st.t = f / 100
		local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
		local hx, hy = pos(B, "b080") local rx, ry = pos(B, "b172") local fx, fy = pos(B, "b013") local gx, gy = pos(B, "b042")
		check.near(hx, rx, 4, "both sides nearly alike"); check.near(hy, -ry, 4); check.near(fx, gx, 4); check.near(fy, -gy, 4)
		wide, front, back = math.max(wide, hy), math.max(front, hx), math.min(back, hx)
		heel = math.min(heel, dist(B, "b011", "b013"))
		if f >= 60 and f <= 75 then kick = math.max(kick, fy) end
		if f == 90 then check.eq(hy < 6 and dist(B, "b011", "b013") > 26 and fy < 6, true, "the glide: all is long") end
		local tx, _, tz = pos(B, "b068") local px, _, pz = pos(B, "b000") check.eq(tx - px > math.abs(tz - pz) * 1.2, true, "on his front")
	end
	check.eq(wide > 11, true, "wide " .. wide); check.eq(front - back > 12, true); check.eq(heel < 20, true, "heels " .. heel); check.eq(kick > 11, true, "kick " .. kick)
	st = swimmer(0)
	local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
	local tx, _, tz = pos(B, "b068") local px, _, pz = pos(B, "b000") check.eq(tz - pz > 4 * math.abs(tx - px), true, "upright")
end)

-- the angular speed of a bone against the one it hangs on, from one picture to the next (deg/s, a vector)
local HANGS = { b067 = "b002", b140 = "b067", b011 = "b002", b012 = "b011", b015 = "b012", b078 = "b067", b079 = "b078", b080 = "b079", b040 = "b002", b041 = "b040", b170 = "b067", b171 = "b170" }
local function rel(B, a, b) -- b's axes in a's
	local p, q, r = at[a] * 12, at[b] * 12, {}
	for i = 1, 3 do for j = 1, 3 do r[(i - 1) * 3 + j] = B[p + i] * B[q + j] + B[p + 4 + i] * B[q + 4 + j] + B[p + 8 + i] * B[q + 8 + j] end end
	return r
end
local function spin(R, S, hz)
	local d = {}
	for i = 1, 3 do for j = 1, 3 do d[(i - 1) * 3 + j] = R[i] * S[j] + R[3 + i] * S[3 + j] + R[6 + i] * S[6 + j] end end
	local x, y, z = (d[8] - d[6]) / 2, (d[3] - d[7]) / 2, (d[4] - d[2]) / 2
	local n = math.sqrt(x * x + y * y + z * z)
	local k = n > 1e-15 and math.deg(math.atan2(n, (d[1] + d[5] + d[9] - 1) / 2)) / n * hz or 0
	return x * k, y * k, z * k
end
-- (decided, 2026-12-25: smoother)
check.run("it flows: no joint's speed jumps, over the stroke's seam, into it, out of it, up, down and round a bend", function()
	local HZ = 240
	local st, last, was, worst, seams = Swim.new(5), {}, {}, 0, 0
	local yaw, n0 = 0, 0
	for _, leg in ipairs({ { 2, 0, 0, 0 }, { 4, 157, 0, 0 }, { 1.5, 120, -100, 0 }, { 1.5, 120, 100, 0 }, { 1.5, 157, 0, 120 }, { 2, 320, 0, 0 }, { 1.5, 0, 0, 0 } }) do
		for _ = 1, leg[1] * HZ do
			yaw = yaw + math.rad(leg[4]) / HZ
			Swim.step(st, 1 / HZ, true, leg[2], leg[3], yaw)
			if st.n > n0 then n0, seams = st.n, seams + 1 end
			local B = body(1.4, 0, 0, 0, yaw) Swim.pose(rig, st, B, 0, 0, 0, yaw)
			for b, a in pairs(HANGS) do
				local R = rel(B, a, b)
				if last[b] then
					local x, y, z = spin(last[b], R, HZ)
					local w = was[b]
					if w and st.w > 0.999 then worst = math.max(worst, math.sqrt((x - w[1]) ^ 2 + (y - w[2]) ^ 2 + (z - w[3]) ^ 2)) end
					was[b] = { x, y, z }
				end
				last[b] = R
			end
		end
	end
	check.eq(seams >= 6, true, "strokes: " .. seams)
	check.eq(worst < 160, true, "greatest step of a joint's speed in 1/240 s: " .. worst .. " deg/s (the first version: about 430)")
end)

check.run("never quite still, no two strokes the same, nor two swimmers; the same one the same everywhere", function()
	local function strokes(seed)
		local st, long, wide, n, t, w = Swim.new(seed), {}, {}, 0, 0, 0
		for _ = 1, 60 do Swim.step(st, 1 / 60, true, 157, 0) end
		n = st.n
		while #long < 6 do
			Swim.step(st, 1 / 120, true, 157, 0) t = t + 1
			local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
			local _, y = pos(B, "b080") w = math.max(w, y)
			if st.n > n then n = st.n long[#long + 1], wide[#wide + 1] = t, w t, w = 0, 0 end
		end
		table.remove(long, 1); table.remove(wide, 1)
		return long, wide
	end
	local a, aw = strokes(1) local b = strokes(1) local c = strokes(2)
	local d, e, same = 0, 0, 0
	for i = 1, 5 do check.eq(a[i], b[i]) if a[i] == c[i] then same = same + 1 end for j = 1, i - 1 do d = math.max(d, math.abs(a[i] - a[j])) e = math.max(e, math.abs(aw[i] - aw[j])) end end
	check.eq(d >= 2 and d < 40, true, "their length: " .. d); check.eq(e > 0.05 and e < 3, true, "their width: " .. e); check.eq(same < 4, true)
	local st = swimmer(157, 4)
	local x, y, z
	for f = 0, 99 do
		st.t = f / 100
		local B = body() Swim.pose(rig, st, B, 0, 0, 0, 0)
		local u, v, w = pos(B, "b080") if x then check.eq(math.abs(u - x) + math.abs(v - y) + math.abs(w - z) > 0.01, true, "a hold at " .. f) end x, y, z = u, v, w
	end
end)

check.run("in and out are soft; the way up and down turns him, a bend leans him in; who only sinks treads; faster = quicker, and the glide goes first", function()
	local st = Swim.new()
	Swim.step(st, 1 / 60, true, 0, 0); check.eq(st.w < 0.1, true)
	local B, A = body(), body() Swim.pose(rig, st, B, 0, 0, 0, 0)
	for _, n in ipairs({ "b080", "b013", "b140" }) do local x, y, z = pos(B, n) local u, v, w = pos(A, n) check.eq(math.abs(x - u) + math.abs(y - v) + math.abs(z - w) < 1.5, true, n) end
	for _ = 1, 90 do Swim.step(st, 1 / 60, true, 0, -50) end check.near(st.w, 1, 0.01); check.near(st.s, 0, 0.01, "he sinks")
	local n = 0 repeat n = n + 1 Swim.step(st, 1 / 60, true, 100, 100) until st.s > 0.9 check.eq(n > 18 and n < 36, true, "0.3 to 0.6 s: " .. n)
	for _ = 1, 90 do Swim.step(st, 1 / 60, true, 100, 100) end check.near(st.s, 1, 0.01); check.near(st.tilt, 45, 1)
	for _ = 1, 90 do Swim.step(st, 1 / 60, true, 100, -100) end check.near(st.tilt, -45, 1)
	n = 0 repeat n = n + 1 until not Swim.step(st, 1 / 60, false, 200, 0) check.eq(n > 15 and n < 45, true, "out after " .. n)
	for _, way in ipairs({ 1, -1 }) do
		st = swimmer(157) st.t = 0.9
		local yaw = 0 for _ = 1, 90 do yaw = yaw + way * math.rad(120) / 60 Swim.step(st, 1 / 60, true, 157, 0, yaw) end
		B = body(0, 0, 0, 0, 0) Swim.pose(rig, st, B, 0, 0, 0, 0)
		local _, _, l = pos(B, "b011") local _, _, r = pos(B, "b040") check.eq((r - l) * way > 1, true, "into the bend: the inner side low")
	end
	local m1, g1 = Swim.times(60) local m2, g2 = Swim.times(157) local m3, g3 = Swim.times(320)
	check.eq(m1 > m2 and m2 > m3 and g1 > g2 and g2 > g3, true); check.eq(g3 / g1 < 0.4 * m3 / m1 + 0.2, true, "the glide goes first"); check.eq(m2 + g2 > 1.1 and m2 + g2 < 1.7, true, "a calm stroke: " .. m2 + g2)
	st = Swim.new() Swim.step(st, 5, true, 0, 0); check.eq(st.w <= 0.5, true, "a hitch is no jump")
end)

check.run("the glue: only who is drawn swimming, his Drive Form's body too, from the same state; off again on land; no Keyblade meanwhile", function()
	local hooks, now, sets = {}, 0, 0
	local env = setmetatable({}, { __index = _G })
	env.include = function() return Swim end
	local on = true
	env.CreateClientConVar = function() return { GetBool = function() return on end } end
	env.FrameTime, env.EyePos = function() return 1 / 60 end, function() return {} end
	env.hook = { Add = function(n, _, f) hooks[n] = f end }
	local function ent(bones)
		local e = { cb = nil, m = nil }
		e.GetModel = function() return "x" end
		e.GetBoneCount, e.GetBoneName, e.GetBoneParent = function() return #BONES end, function(_, i) return name(i) end, function(_, i) return parent(i) end
		e.AddCallback = function(_, n, f) check.eq(n, "BuildBonePositions"); check.eq(e.cb, nil, "once"); e.cb = f return 7 end
		e.RemoveCallback = function(_, n, id) check.eq(id, 7); e.cb = nil end
		e.GetPos = function() return { x = 0, y = 0, z = 0, DistToSqr = function() return e.far or 0 end } end
		e.GetRenderAngles = function() return { y = 0 } end
		e.GetBoneMatrix = function(_, i) return { Unpack = function() return unpack(e.B, i * 12 + 1, i * 12 + 12) end, SetUnpacked = function(m, ...) m.v = { ... } end } end
		e.SetBoneMatrix = function(_, i, m) sets = sets + 1 check.eq(#m.v, 16) for k = 1, 12 do e.B[i * 12 + k] = m.v[k] end end
		e.build = function() e.B = body() if e.cb then e.cb(e) end return e.B end
		return e
	end
	local p, form, dry = ent(), ent(), ent()
	local way, pick = "water", { swim = true }
	p.EntIndex = function() return 4 end
	p.GetVelocity = function() return { z = 0, Length2D = function() return 157 end } end
	p.IsDormant, dry.IsDormant = function() return false end, function() return false end
	env.player = { GetAll = function() return { p, dry } end }
	local K = { Log = function() end, DrawYaw = function() return 0 end, IsSora = function() return true end, EngineWay = function(q) return q == p and way or nil end, Anim = function(q) check.eq(q, p, "nobody else is asked"); return pick end }
	env.KH2Sora = K
	local f = assert(loadfile("addon/kh2sora/lua/kh2sora/cl_swim.lua")); setfenv(f, env); f()
	K.SwimBody(form, p)
	form.build(); check.eq(sets, 0)
	check.eq(K.Swimming(p), false)
	for _ = 1, 60 do hooks.Think() end
	check.eq(K.Swimming(p), true); check.eq(K.Swimming(dry), false); check.eq(dry.cb, nil)
	local a, b = p.build(), form.build()
	check.eq(sets > 60, true); for i = 1, #a do check.eq(a[i], b[i]) end
	check.eq(select(1, pos(a, "b140")) > 12, true, "he lies")
	sets = 0; p.far = 1e9; hooks.Think(); p.build(); check.eq(sets, 0, "too far to see"); p.far = 0
	-- a full network update: the player is made anew on this screen, his callback is gone
	hooks.EntityRemoved(p); check.eq(p.cb, nil, "never two of them"); for _ = 1, 60 do hooks.Think() end
	sets = 0; p.build(); check.eq(sets > 30, true, "he swims on after it")
	pick.swim = nil; hooks.Think(); check.eq(K.Swimming(p), false, "ashore: the Keyblade is back at once"); p.build(); check.eq(sets > 0, true, "the pose fades")
	way = nil; for _ = 1, 60 do hooks.Think() end
	sets = 0; p.build(); check.eq(sets, 0)
	way, pick.swim, on = "water", true, false; for _ = 1, 60 do hooks.Think() end p.build(); check.eq(sets, 0, "switched off")
end)
