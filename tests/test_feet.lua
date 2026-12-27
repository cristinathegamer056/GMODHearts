-- core/feet.lua: down onto the ground, and KH2's rule for the feet (decided, 2026-12-26: "if one part of sora's leg is on a stair, his knee is raised a bit as well")
local check = require("lib.check")
local Feet = require("kh2sora.core.feet")
local HALF = 16 -- u: Garry's Mod's box round him

-- grounds: f(x, y) -> height, the height of the normal
local function flat() return 0, 1 end
local function slope(deg) local t = math.tan(math.rad(deg)) return function(x) return x * t, math.cos(math.rad(deg)) end end
local function stairs(rise, run, n) return function(x) return rise * math.max(0, math.min(n or 1e9, math.floor(x / run))), 1 end end
local function box(f, x, y) -- where the box carries him
	local h = -1e9
	for i = -8, 8 do for k = -8, 8 do h = math.max(h, (f(x + i * HALF / 8, y + k * HALF / 8))) end end
	return h
end
local asked = 0
local function line(f, x, y, top, bottom) asked = asked + 1 local h, nz = f(x, y) if h > top or h < bottom then return nil end return h, nz end

local function walk(f, from, speed, frames, dir)
	local st, out, x = Feet.new(), {}, from
	for i = 1, frames do
		x = x + speed * (dir or 1)
		local base = box(f, x, 0)
		out[i] = { x = x, base = base, low = Feet.down(st, x, 0, base, line, f, 1 / 60, true) }
		out[i].z = base - out[i].low
	end
	return out
end

check.run("flat ground: nothing moves, and hardly anything is asked", function()
	asked = 0
	for _, r in ipairs(walk(flat, 0, 2, 120)) do check.eq(r.low, 0) end
	check.eq(asked <= 3 * 120, true, "lines a picture: " .. asked / 120)
	local st = Feet.new(); for _ = 1, 20 do Feet.down(st, 5, 5, 0, line, flat, 1 / 60, true) end; asked = 0
	for _ = 1, 60 do Feet.down(st, 5, 5, 0, line, flat, 1 / 60, true) end; check.eq(asked <= 12, true, "standing still: " .. asked .. " in a second")
end)

check.run("a slope: he stands on the ground under his middle, at any speed; the box alone held him up to 9 u over it", function()
	for _, deg in ipairs({ 10, 21.8, 30, 40 }) do for _, v in ipairs({ 0, 0.8, 3.15 }) do for _, dir in ipairs({ 1, -1 }) do
		local r = walk(slope(deg), 0, v, 60, dir)
		check.near(r[60].z, (slope(deg)(r[60].x)), 0.02, deg .. " degrees at " .. v); check.eq(r[60].low > 2, true)
	end end end
end)

check.run("stairs: he goes up and down them as on a ramp, without a jump", function()
	for _, s in ipairs({ { 8, 12 }, { 8, 16 }, { 6, 10 }, { 12, 12 }, { 16, 24 }, { 4, 12 } }) do for _, v in ipairs({ 0.4, 0.8, 3.15 }) do for _, dir in ipairs({ 1, -1 }) do
		local f = stairs(s[1], s[2])
		local r = walk(f, dir > 0 and 0 or 600, v, v < 1 and 300 or 150, dir)
		local jump, was, most = 0, 0, 0
		for i = 30, #r do
			jump, was = math.max(jump, math.abs(r[i].z - r[i - 1].z)), math.max(was, math.abs(r[i].base - r[i - 1].base))
			most = math.max(most, math.abs(r[i].z - r[i].x * s[1] / s[2] + s[1] / 2)) -- against the ramp through the middles of the treads
		end
		local name = table.concat(s, " on ") .. " at " .. v .. (dir > 0 and " up" or " down")
		if os.getenv('SHOW') then print(('%-22s step %.2f (box %.1f, ramp %.2f) off %.1f'):format(name, jump, was, v * s[1] / s[2], most)) end
		check.eq(jump < 1 + s[1] * 0.05 + v * s[1] / s[2] * 1.2, true, name .. ": biggest step in a picture " .. jump .. " u (the box: " .. was .. ")")
		check.eq(most < s[1] * 0.75 + v * 2, true, name .. ": off the ramp by " .. most)
	end end end
end)

check.run("the flat into a ramp and back (the town's stairs carry him on one): no drop of 1.4 u in one picture (live, 2026-12-26)", function()
	local t = math.tan(math.rad(21.8))
	local function ramp(x) if x < 0 then return 0, 1 elseif x < 157 then return x * t, math.cos(math.rad(21.8)) end return 157 * t, 1 end
	for _, v in ipairs({ 0.8, 1.6, 4 }) do for _, dir in ipairs({ 1, -1 }) do
		local r, most = walk(ramp, dir == 1 and -60 or 217, v, math.floor(277 / v), dir), 0
		for i = 20, #r do most = math.max(most, math.abs(r[i].z - r[i - 1].z)) end
		check.eq(most < v * t + 0.35, true, ("%.1f u a picture, way %d: %.2f, the ramp's own %.2f"):format(v, dir, most, v * t))
	end end
end)

check.run("the edge of a platform, a kerb, a hole: he never sinks into what carries his middle", function()
	local edge = function(x) return x < 0 and 0 or -20, 1 end
	for x = -40, -1 do local st = Feet.new(); for _ = 1, 30 do check.near(Feet.down(st, x, 0, box(edge, x, 0), line, edge, 1 / 60, true), 0, 1e-6, "at " .. x) end end
	local st = Feet.new(); check.eq(Feet.down(st, 5, 0, 0, line, function() return -100, 1 end, 1 / 60, true), 0, "nothing under his middle: as the box has him")
	local kerb = stairs(6, 200, 1)
	st = Feet.new(); for _ = 1, 60 do Feet.down(st, 190, 0, 6, line, kerb, 1 / 60, true) end
	local low = Feet.down(st, 190, 0, 6, line, kerb, 1 / 60, true); check.eq(low > 2 and low <= 6, true, "beside the kerb he comes down: " .. low)
end)

check.run("the edge of a crate higher than a step: he is not on the ground before he falls (live: down 21 u, up again, then the fall); one of a step's height: down onto it", function()
	local function crate(h) return function(x) return x < 0 and h or 0, 1 end end
	for _, h in ipairs({ 20, 23.7, 36 }) do for _, r in ipairs(walk(crate(h), -40, 0.8, 68)) do if r.base > 0 then check.near(r.low, 0, 0.5, h .. " u at " .. r.x) end end end
	local r = walk(crate(12), -40, 0.8, 68); check.eq(r[#r].base, 12); check.eq(r[#r].low > 10, true)
end)

check.run("put somewhere else: nothing of the old place is left in the first picture", function()
	local st = Feet.new(); for _ = 1, 30 do Feet.down(st, 0, 0, 0, line, flat, 1 / 30, true) end
	local s = slope(23); local z = box(function(x, y) return s(x, y) - 60, 1 end, 0, 0)
	for _ = 1, 3 do local low = Feet.down(st, 1, 0, z, line, function(x, y) local h, nz = s(x, y) return h - 60, nz end, 1 / 30, true); check.eq(low < 8, true, "low " .. low) end
end)

check.run("in the air he is where he is: it fades within a tenth of a second or two, and comes back so", function()
	local st, f = Feet.new(), slope(30)
	local low for _ = 1, 30 do low = Feet.down(st, 0, 0, box(f, 0, 0), line, f, 1 / 60, true) end
	local was, n = low, 0
	repeat n = n + 1 low = Feet.down(st, 0, 0, 20 + n * 4, line, f, 1 / 60, false) check.eq(was - low < 2.2, true, "softly"); was = low until low == 0 or n > 60
	check.eq(n > 3 and n <= 12, true, n .. " pictures")
	asked = 0; Feet.down(st, 0, 0, 90, line, f, 1 / 60, false); check.eq(asked, 0, "nothing asked in the air")
end)

-- a leg: hip, knee, ankle; the hip's bone, one that hangs on it; the shin with one; the foot with toes
local NAMES = { "b000", "b011", "b023", "b012", "b024", "b013", "b014" }
local PAR = { -1, 0, 1, 1, 3, 3, 5 }
local function body(kx, kz, ax, az)
	local function at(x, z) return { 1, 0, 0, x, 0, 1, 0, 0, 0, 0, 1, z } end
	return { [0] = at(0, 36), at(0, 34), at(1, 28), at(kx, kz), at(kx, kz - 4), at(ax, az), at(ax + 4, az - 5) }
end
local rig = Feet.rig(#NAMES, function(i) return NAMES[i + 1] end, function(i) return PAR[i + 1] end)
local function dist(a, b) return math.sqrt((a[4] - b[4]) ^ 2 + (a[8] - b[8]) ^ 2 + (a[12] - b[12]) ^ 2) end

check.run("the leg: the ankle goes where it is told, thigh and shin keep their length, the knee bends forwards, the foot keeps its angle", function()
	check.eq(#rig.legs, 1); local leg = rig.legs[1]
	local B, A = body(1.5, 22, 0, 6), body(1.5, 22, 0, 6)
	local thigh, shin, toes = dist(A[1], A[3]), dist(A[3], A[5]), dist(A[5], A[6])
	Feet.lift(B, leg, 5)
	check.near(B[5][12], 11, 1e-6, "5 up"); check.near(B[5][4], 0, 1e-6); check.near(dist(B[1], B[3]), thigh, 1e-6); check.near(dist(B[3], B[5]), shin, 1e-6)
	check.eq(B[3][4] > A[3][4] + 2, true, "the knee forwards: " .. B[3][4]); check.near(dist(B[5], B[6]), toes, 1e-9)
	for i = 1, 12 do if i % 4 ~= 0 then check.near(B[5][i], A[5][i], 1e-9, "the foot's angle") end end
	check.near(dist(B[1], B[2]), dist(A[1], A[2]), 1e-6, "what hangs on the thigh"); check.near(dist(B[3], B[4]), dist(A[3], A[4]), 1e-6)
	for i = 1, 12 do check.eq(B[0][i], A[0][i]) end
	for _, b in ipairs({ 1, 3 }) do local m = B[b] check.near(m[1] * m[1] + m[5] * m[5] + m[9] * m[9], 1, 1e-6, "still a turn"); check.near(m[1] * m[3] + m[5] * m[7] + m[9] * m[11], 0, 1e-6) end
	B = body(1.5, 22, 0, 6); Feet.lift(B, leg, 200); for b = 0, 6 do for i = 1, 12 do check.eq(B[b][i] == B[b][i], true, "too far: no broken number") end end
	B = body(0, 20, 0, 6); Feet.lift(B, leg, 4); for i = 1, 12 do check.eq(B[3][i] == B[3][i], true, "a straight leg") end
end)

check.run("KH2's rule: raised onto higher ground only, by the sole's height; never pulled down", function()
	local sole = Feet.SOLE / 2.54
	check.eq(Feet.raise(10, 10 - sole - 0.1, sole, 17), 0, "the ground lies under his sole"); check.near(Feet.raise(10, 10 - sole + 3, sole, 17), 3, 1e-9)
	check.eq(Feet.raise(10, nil, sole, 17), 0); check.eq(Feet.raise(10, 10 + 17 + sole + 0.1, sole, 17), 0, "higher than the line begins: a table, not a step")
end)

check.run("the softness: at once as KH2, or over about three pictures; a slope is no step", function()
	local st = Feet.new()
	for _ = 1, 10 do Feet.soft(st, 1, 0, 1 / 60, true) end
	check.eq(Feet.soft(st, 1, 8, 1 / 60, false), 8, "KH2: at once")
	st = Feet.new(); for _ = 1, 10 do Feet.soft(st, 1, 0, 1 / 60, true) end
	local a = Feet.soft(st, 1, 8, 1 / 60, true); local b = Feet.soft(st, 1, 8, 1 / 60, true); local c = Feet.soft(st, 1, 8, 1 / 60, true)
	check.eq(a > 1 and a < 6, true, a); check.eq(b > a and c > b and c > 5, true); for _ = 1, 8 do c = Feet.soft(st, 1, 8, 1 / 60, true) end; check.near(c, 8, 0.3)
	local s2, d = Feet.new(), nil; for _ = 1, 10 do Feet.soft(s2, 1, 0, 1 / 30, true) end; Feet.soft(s2, 1, 8, 1 / 30, true); d = Feet.soft(s2, 1, 8, 1 / 30, true)
	local s3, e = Feet.new(), nil; for _ = 1, 10 do Feet.soft(s3, 1, 0, 1 / 120, true) end; for _ = 1, 8 do e = Feet.soft(s3, 1, 8, 1 / 120, true) end; check.near(d, e, 1e-6, "the same at any frame rate")
end)

check.run("Anti Form's hands are legs too, with a flat palm; a skeleton that is not his: none", function()
	local n = { "b078", "b079", "b080", "b170", "b171", "b172" }
	local r = Feet.rig(6, function(i) return n[i + 1] end, function(i) return ({ -1, 0, 1, -1, 3, 4 })[i + 1] end)
	check.eq(#r.legs, 0); check.eq(#r.hands, 2); check.near(r.hands[1].sole, 4 / 2.54, 1e-9)
	check.eq(Feet.rig(2, function() return "x" end, function() return -1 end), nil)
end)

check.run("the shoe on a slope: turned about the ankle, nothing stretched; eased, never more than 35 degrees", function()
	local B = { [0] = { 1, 0, 0, 5, 0, 1, 0, 6, 0, 0, 1, 9 }, { 1, 0, 0, 8, 0, 1, 0, 10, 0, 0, 1, 6 }, { 1, 0, 0, 5, 0, 1, 0, 6, 0, 0, 1, 3 } } -- ankle, toes (5 ahead, 3 under), heel
	local leg = { ankle = 0, toes = 1, low = { 0, 1, 2 } }
	Feet.tilt(B, leg, 0.5)
	local d = { B[1][4] - 5, B[1][8] - 6, B[1][12] - 9 }; check.near(math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2), math.sqrt(34), 1e-9); check.near(B[0][4], 5, 1e-9); check.near(B[0][12], 9, 1e-9)
	local a = math.atan(0.5); check.near(d[3], -3 * math.cos(a) + 5 * math.sin(a), 1e-9, "the toes are higher"); check.near(B[2][4] + B[2][8], 11 + 6 * math.sin(a) * (0.6 + 0.8), 1e-9, "the sole goes ahead under the ankle")
	local st, t = Feet.new(), 0; for _ = 1, 120 do t = Feet.lean(st, 1, 9, 1 / 60) end; check.near(math.deg(math.atan(t)), 35, 0.01); for _ = 1, 120 do t = Feet.lean(st, 1, 0, 1 / 60) end; check.eq(t, 0)
	B[1][4], B[1][8] = 5.2, 6.1; local was = B[1][12]; Feet.tilt(B, leg, 0.5); check.eq(B[1][12], was, "on the tip of his shoe: left alone")
end)

check.run("any ground: none, too steep, holes, walls, on and off the ground, at any place: never an error, never under what is there (review: a railing, an invisible floor)", function()
	math.randomseed(7)
	local cell = {}
	local function f(x, y) -- patches of 9 u: nothing, too steep, a slope, a step
		local k = math.floor(x / 9) * 1000 + math.floor(y / 9)
		local c = cell[k]
		if not c then local r = math.random(); c = { r < 0.35 and -1e9 or math.random(-60, 14), r > 0.8 and 0.4 or r > 0.6 and 0.9 or 1 } cell[k] = c end
		return c[1], c[2]
	end
	for _ = 1, 300 do
		cell = {}
		local st, x, y, z = Feet.new(), math.random(-40, 40), math.random(-40, 40), math.random(-20, 20)
		for i = 1, 90 do
			local r = math.random()
			if r < 0.3 then x, y = x + math.random(-6, 6), y + math.random(-6, 6) elseif r < 0.4 then z = z + math.random(-18, 18) elseif r < 0.43 then x = x + 500 end
			local low = Feet.down(st, x, y, z, line, f, math.random() < 0.1 and 0.1 or 1 / 60, math.random() > 0.08)
			if not (low == low and low >= 0 and low <= 85) then check.eq(low, "0 .. 85", "round " .. i) end
		end
	end
end)

check.run("no garbage", function()
	local st, f, B = Feet.new(), stairs(8, 12), body(1.5, 22, 0, 6)
	local function work(n) for i = 1, n do Feet.down(st, i * 0.8 % 300, 0, box and 8 or 0, line, f, 1 / 60, true); Feet.soft(st, 1, i % 9, 1 / 60, true); B[5][12] = 6; Feet.lift(B, rig.legs[1], 2) end end
	work(3000); collectgarbage(); collectgarbage("stop"); local was = collectgarbage("count"); work(3000); local kb = collectgarbage("count") - was; collectgarbage("restart"); check.eq(kb < 64, true, kb .. " KB")
end)
