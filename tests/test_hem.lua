-- core/hem.lua: the hem of Roxas' jacket on Sora's body (it stands out as he stands, goes through him in Final Form and in the roll)
local check = require("lib.check")
local Hem = require("kh2sora.core.hem")
local function near(a, b, e, l) check.eq(math.abs(a - b) <= (e or 1e-6), true, (l or "") .. " " .. a .. " ~ " .. b) end
local function mat(p, ax, deg) -- 3 x 4, rows; a turn about x / y / z
	local a, c, s = nil, math.cos(math.rad(deg or 0)), math.sin(math.rad(deg or 0))
	if ax == "x" then a = { 1, 0, 0, 0, c, -s, 0, s, c } elseif ax == "y" then a = { c, 0, s, 0, 1, 0, -s, 0, c } else a = { c, -s, 0, s, c, 0, 0, 0, 1 } end
	return { a[1], a[2], a[3], p[1], a[4], a[5], a[6], p[2], a[7], a[8], a[9], p[3] }
end
local function tip(m, l) return m[4] + m[3] * l, m[8] + m[7] * l, m[12] + m[11] * l end
-- a body that stands: the back joint's axes are side, up, ahead = x, y, z (core/hem.lua says so of b065); chest 5 up; the hips' as DATA has them
local function body(bend)
	local b = Hem.body()
	b.back, b.chest = mat({ 0, 0, 0 }), mat({ 0, 5, 0 }, "x", bend or 0)
	b.hips = { 0, 0, 1, 0, 0, -1, 0, -5.55, 1, 0, 0, -0.3 } -- (DATA: x ahead, y down, z to his side)
	b.hipR, b.kneeR, b.hipL, b.kneeL = mat({ 3, -5.7, 0 }), mat({ 3, -11.7, 0 }), mat({ -3, -5.7, 0 }), mat({ -3, -11.7, 0 })
	return b
end
local EYE = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }

check.run("the turn: what follows the back instead of the chest", function()
	local d = Hem.turn({}, body(0), EYE, 1); for i = 1, 9 do near(d[i], EYE[i]) end
	local b = body(20); d = Hem.turn({}, b, EYE, 1) -- the chest 20 degrees on: the hem goes 20 back
	near(d[5], math.cos(math.rad(20))); near(d[6], math.sin(math.rad(20)), 1e-6, "back")
	d = Hem.turn({}, b, EYE, 0.5); near(d[6], math.sin(math.rad(10)), 1e-6, "half of it"); d = Hem.turn({}, b, EYE, 0); near(d[6], 0)
	local q = mat({ 0, 0, 0 }, "x", 20); d = Hem.turn({}, b, { q[1], q[2], q[3], q[5], q[6], q[7], q[9], q[10], q[11] }, 1); near(d[6], 0, 1e-6, "his own body bends so too: nothing to turn")
end)

-- hem bone 2 = the front, 1 = the back (Hem.BONES): sticks of the test body, z down; x, y so that OUT (the bone's own axes) shows ahead / back
local function stick(i, p, deg) -- deg = how far it already leans outwards
	local a = ({ { 0.9258, -0.3782 }, { -0.9998, -0.0215 } })[i == 2 and 1 or 2]
	local f = i == 2 and 1 or -1 -- the world's outwards: +z / -z
	local c, s = math.cos(math.rad(deg or 0)), math.sin(math.rad(deg or 0))
	local z, o = { 0, -c, f * s }, { 0, s, f * c }
	local q = { z[2] * o[3] - z[3] * o[2], z[3] * o[1] - z[1] * o[3], z[1] * o[2] - z[2] * o[1] } -- z x o
	local x, y = {}, {}
	for k = 1, 3 do x[k], y[k] = a[1] * o[k] - a[2] * q[k], a[2] * o[k] + a[1] * q[k] end -- (o = a1 x + a2 y)
	return { x[1], y[1], z[1], p[1], x[2], y[2], z[2], p[2], x[3], y[3], z[3], p[3] }
end
local function turned(a, b) return math.deg(math.acos(math.max(-1, math.min(1, a[3] * b[3] + a[7] * b[7] + a[11] * b[11])))) end
local function rested(b, m, len, i) -- after a while in the same place
	local st, o = Hem.state(), {}
	for f = 0, 60 do Hem.tick(st, f / 60); Hem.clear(o, b, m, len, i, st) end
	return o, st
end

check.run("kept out of him: the stick swings outwards, keeps its place and length; outside: untouched", function()
	local b = body(0)
	for _, v in ipairs({ { 2, 1 }, { 1, -1 } }) do
		local m = stick(v[1], { 0, 4, 2.5 * v[2] }); local o = rested(b, m, 5, v[1]); local x, y, z = tip(o, 5)
		check.eq(z * v[2] > 3.2, true, "out: " .. z); near(o[4], 0); near(o[8], 4); near(o[12], 2.5 * v[2]); near(Hem.size(o), 1, 1e-3)
		x, y, z = tip(o, 3); check.eq(z * v[2] > 2.7, true, "its middle: " .. z)
		m = stick(v[1], { 0, 4, 9 * v[2] }); o = rested(b, m, 5, v[1]); for i = 1, 12 do near(o[i], m[i]) end
	end
end)

check.run("no corner jumps from one picture to the next (review: 20 degrees and more in 211 of 315 moves)", function()
	-- a thigh goes up through the hem and down again, fast and slowly; the trunk bends to and fro
	for _, frames in ipairs({ 12, 40, 150 }) do
		local b, st, o, was, was2, wasL = body(0), Hem.state(), {}, nil, nil, nil
		local flick, most = 0, 0
		for f = -20, frames * 3 do
			local k = math.max(f, 0) / frames
			local a = math.rad(55 - 55 * math.cos(k * 2 * math.pi)) -- 0 .. 110 degrees up
			for _, l in ipairs({ { "kneeR", 3 }, { "kneeL", -3 } }) do b[l[1]][8], b[l[1]][12] = -5.7 - 6 * math.cos(a), 6 * math.sin(a) end
			Hem.tick(st, f / 60)
			local m = stick(2, { 0.5, 4, 3 }, 6 * math.sin(k * 9)); Hem.clear(o, b, m, 6.4, 2, st)
			if was then
				local d = turned(was, o); most = math.max(most, d)
				if wasL and d > 3 and wasL > 3 then local two = turned(was2, o); flick = math.max(flick, math.min(d, wasL) - two) end
				wasL = d
			end
			was2, was = was, { unpack(o) }
		end
		check.eq(most < 17, true, frames .. " pictures: " .. most .. " degrees in one"); check.eq(flick < 6, true, "to and fro: " .. flick)
	end
end)

check.run("thrown up fast, sinking slowly, the same at any frame rate; asked twice in a picture it counts once", function()
	local b, free, m = body(0), body(0), stick(2, { 0, 4, 2.5 })
	for k in pairs(Hem.JOINTS) do free[k][8] = free[k][8] - 100 end
	local function run(fps)
		local st, o, up, down = Hem.state(), {}, nil, nil
		for f = 0, fps do Hem.tick(st, f / fps); Hem.clear(o, b, m, 5, 2, st) if f == math.floor(fps / 30) then up = st.lift[2] end end
		local full = st.lift[2]
		for f = fps + 1, fps + fps / 30 do Hem.tick(st, f / fps); Hem.clear(o, free, m, 5, 2, st) end
		return up, full, full - st.lift[2]
	end
	local u1, f1, d1 = run(60); local u2, f2, d2 = run(240)
	near(f1, f2, 1e-6); check.eq(f1 > math.rad(8), true, "lifted"); near(d1, d2, 1e-6, "sinks alike"); near(d1, math.rad(8), 1e-6, "240 degrees a second"); check.eq(u1 <= math.rad(37) and u2 <= math.rad(37), true)
	local st, o = Hem.state(), {}; Hem.tick(st, 1); Hem.clear(o, free, m, 5, 2, st); Hem.tick(st, 1 + 1 / 60); Hem.clear(o, b, m, 5, 2, st)
	local l = st.lift[2]; Hem.tick(st, 1 + 1 / 60); Hem.clear(o, b, m, 5, 2, st); near(st.lift[2], l, 1e-9, "the same picture again")
	Hem.tick(st, 1.2); near(st.was[2], l, 1e-9, "a picture that hung (184 ms): goes on from there")
	Hem.tick(st, 5); near(st.was[2], 0, 1e-9, "not drawn for a while: from the start")
end)

check.run("walking (a bit of the black shirt popped through at the bottom of the back): the edge between two corners lies outside the shirt", function()
	-- his outline at the hem's height is 10.8 cm deep (DATA). The hem has two corners at the back, 10 cm apart, the shirt one in the middle between them: the straight
	-- edge has to pass behind that. 13.0 cm were too few by up to 4 mm (measured over KH2's walk on Sora's body); the first BAND of depth counts only in part
	local CM = 1 / 2.54
	for _, deep in ipairs({ 0, 0.3, 0.6, 1, 2 }) do -- so far in front of the shirt's back the corner would hang by itself
		local b = body(0)
		local m = stick(1, { 0, 1, -(10.8 - deep) * CM }); local o = rested(b, m, 5.371, 1)
		local _, y, z = tip(o, 5.371)
		check.eq(-z / CM > 13.4, true, ("%.1f cm in: its tip %.2f cm behind the middle"):format(deep, -z / CM))
	end
end)

check.run("his hips are wide, not deep (until 2026-12-26 the oval lay across him: x of that joint points ahead)", function()
	local CM, b = 1 / 2.54, body(0)
	for _, k in ipairs({ "back", "hipR", "kneeR", "hipL", "kneeL", "belly" }) do b[k] = { unpack(b[k]) }; b[k][8] = b[k][8] - 100 end -- (the hips alone)
	-- a stick straight down whose tip stands so far from their middle, at the height of the shirt's edge
	local function inside(i, x, z) local m = { 0, 0, 0, x * CM, 0, 0, -1, -5.55 + 5.4, 0, 0, 0, -0.3 + z * CM }; m[1], m[10] = 1, 1; return Hem.lift(b, m, 5.4, i) > 0 end
	check.eq(inside(4, 16, 0), true, "16 cm to his side: in his shirt"); check.eq(inside(4, 19.5, 0), false); check.eq(inside(1, 0, -12), true, "12 cm behind"); check.eq(inside(1, 0, -14.5), false, "14.5 cm behind: outside, nothing to lift")
end)

check.run("a front corner in the guard rises as fast as one without a limit (review, 2026-12-26: it came late out of his thigh), in the run slowly", function()
	local b = body(0)
	local function step(most)
		local st, o = Hem.state(), {}
		Hem.tick(st, 0); Hem.clear(o, b, stick(2, { 0, 1, 7 }), 6.4, 2, st, most); Hem.tick(st, 1 / 60); Hem.clear(o, b, stick(2, { 0, 4, 1 }), 6.4, 2, st, most)
		return math.deg(st.lift[2])
	end
	near(step(Hem.most("guard", 2)), step(nil), 1e-9); near(step(nil), 12, 1e-6, "720 degrees a second"); near(step(Hem.most("run", 2)), 4, 1e-6, "240")
end)

check.run("the cloth between two corners: no black shirt through the white at his back in the battle stance", function()
	local CM = 1 / 2.54
	local b = body(0); b.belly = mat({ 0, 1.9, 0 })
	-- two neighbours at his left back, both sticks just outside the waist's ring, their straight middle inside of it
	local all = {}; for i = 1, 9 do all[i] = stick(1, { 0, 1.9 + 3.3, -60 }) end -- (the others: far away)
	local a8, a9 = math.rad(20), math.rad(75) -- round him from his side to his back
	local function at(i, a) local r = 9.6 * CM; local m = { 0, 0, 0, -math.cos(a) * r * 1.02, 0, 0, -1, 1.9 + 3.3, 0, 0, 0, -math.sin(a) * r * 0.9 }
		local o = ({ [8] = { -0.4163, 0.9092 }, [9] = { -0.8630, 0.5052 } })[i]; local ox, oz = -math.cos(a), -math.sin(a) -- its way out
		-- z down, x and y so that OUT comes to lie on (ox, 0, oz)
		local qx, qz = oz, -ox; m[1], m[9], m[2], m[10] = o[1] * ox - o[2] * qx, o[1] * oz - o[2] * qz, o[2] * ox + o[1] * qx, o[2] * oz + o[1] * qz; return m end
	all[8], all[9] = at(8, a8), at(9, a9)
	for k in pairs(Hem.JOINTS) do if k ~= "belly" then b[k] = { unpack(b[k]) }; b[k][8] = b[k][8] - 100 end end -- (the waist alone)
	local alone8, alone9 = Hem.lift(b, all[8], 5.913, 8), Hem.lift(b, all[9], 5.476, 9); near(alone8, 0, 1e-9, "each by itself is outside"); near(alone9, 0, 1e-9)
	local u8, u9 = Hem.lift(b, all[8], 5.913, 8, all), Hem.lift(b, all[9], 5.476, 9, all); check.eq(u8 > math.rad(1) and u9 > math.rad(1), true, "both go out a little: " .. math.deg(u8) .. ", " .. math.deg(u9)); check.eq(u8 < math.rad(30) and u9 < math.rad(30), true)
	near(Hem.lift(b, all[4], 5.913, 4, all), 0, 1e-9, "the others stay")
end)

check.run("left alone (the hover): untouched, and what lift there was sinks away softly", function()
	local b, m = body(0), stick(1, { 0, 4, -2.5 })
	local o, st = rested(b, m, 5, 1); local up = st.lift[1]; check.eq(up > math.rad(8), true, "lifted before")
	local last = { unpack(o) }
	for f = 1, 60 do Hem.tick(st, 1 + f / 60); Hem.clear(o, b, m, 5, 1, st, 0); check.eq(turned(last, o) < 4.1, true, "picture " .. f); last = { unpack(o) } end
	for i = 1, 12 do near(o[i], m[i], 1e-9, "as it hangs") end
	st = Hem.state(); Hem.tick(st, 0); Hem.clear(o, b, m, 5, 1, st, 0); for i = 1, 12 do near(o[i], m[i], 1e-9, "from the start") end
end)

check.run("his front corners in his own run and jump (review, 2026-12-26: a stiff flap once a stride)", function()
	for _, n in ipairs({ "run", "nrun", "brun", "run_b8", "board_leana" }) do
		for _, i in ipairs({ 2, 3, 6, 7 }) do near(Hem.most(n, i), math.rad(12), 1e-9, n) end
		for _, i in ipairs({ 1, 4, 5, 8, 9 }) do check.eq(Hem.most(n, i), nil, n .. ": his back as far as it takes") end
	end
	for _, n in ipairs({ "jump", "hjump", "jump_b4" }) do check.eq(Hem.most(n, 2), 0, n); check.eq(Hem.most(n, 1), n == "hjump" and 0 or nil, n) end
	for _, n in ipairs({ "walk", "bwalk", "idle", "guard", "a300", "fall" }) do near(Hem.most(n, 2), math.rad(55), 1e-9, n .. ": not higher than before"); check.eq(Hem.most(n, 1), nil, n) end
	for i = 1, 9 do check.eq(Hem.most("hover_b16", i), 0) end
	-- the thigh up through the hem once every 40 pictures
	local b, st, o, was, top, step = body(0), Hem.state(), {}, nil, 0, 0
	Hem.tick(st, -1); Hem.clear(o, b, stick(2, { 0, 1, 7 }), 6.4, 2, st, Hem.most("run", 2)) -- (seen before)
	for f = -60, 160 do
		local a = math.rad(55 - 55 * math.cos(math.max(f, 0) / 40 * 2 * math.pi))
		for _, l in ipairs({ "kneeR", "kneeL" }) do b[l][8], b[l][12] = -5.7 - 6 * math.cos(a), 6 * math.sin(a) end
		Hem.tick(st, f / 60); Hem.clear(o, b, stick(2, { 0.5, 4, 5 }), 6.4, 2, st, Hem.most("run", 2)); top = math.max(top, st.lift[2])
		if was and f > 0 then step = math.max(step, turned(was, o)) end
		was = { unpack(o) }
	end
	check.eq(math.deg(top) > 8 and math.deg(top) < 12.01, true, "lifted a little: " .. math.deg(top)); check.eq(step < 4.1, true, "and softly: " .. step .. " degrees in a picture")
end)

check.run("not drawn for more than half a second: as he is there now, at once", function()
	local b, m = body(0), stick(2, { 0, 4, 1 }); local full = Hem.lift(b, m, 5, 2); check.eq(full > math.rad(24), true)
	local st, o = Hem.state(), {}
	Hem.tick(st, 3); Hem.clear(o, b, m, 5, 2, st); near(st.lift[2], full, 1e-9, "the first picture"); Hem.tick(st, 3); Hem.clear(o, b, m, 5, 2, st); near(st.lift[2], full, 1e-9, "asked again")
	local free = body(0); for k in pairs(Hem.JOINTS) do free[k][8] = free[k][8] - 100 end
	Hem.tick(st, 3.05); Hem.clear(o, free, m, 5, 2, st); check.eq(st.lift[2] > 0 and st.lift[2] < full, true, "0.05 s: softly on")
	Hem.tick(st, 4); Hem.clear(o, free, m, 5, 2, st); near(st.lift[2], 0, 1e-9, "0.8 s: down at once")
	Hem.tick(st, 5); Hem.clear(o, b, m, 5, 2, st, math.rad(12)); near(st.lift[2], math.rad(12), 1e-9, "never past the most")
end)

check.run("a hem bone of a move he lacks: rest against the back, a little of the swing", function()
	local b, rest = body(30), mat({ 0, -1, 3.5 }, "x", 80) -- its z (the stick) down and a little ahead, in the chest's frame
	local st = Hem.state(); Hem.tick(st, 0); local T, T2 = Hem.lean({}, b, st), Hem.turn({}, b, Hem.IDLE, 1); for i = 1, 9 do near(T[i], T2[i], 1e-3, "the turn") end
	local r = Hem.mul({}, b.chest, rest); local m = Hem.loose({}, T, b, rest, r)
	near(m[4], r[4]); near(m[8], r[8]); near(m[12], r[12], 1e-6, "it hangs where it hung")
	near(m[1] * m[1] + m[5] * m[5] + m[9] * m[9], 1, 1e-3, "still a turn"); near(m[1] * m[3] + m[5] * m[7] + m[9] * m[11], 0, 1e-3)
	local alias = { unpack(r) }; Hem.loose(alias, T, b, rest, alias); for i = 1, 12 do near(alias[i], m[i], 1e-9, "in place") end
	-- the swing: 28 degrees of the physics become a third
	local swung = Hem.mul({}, b.chest, Hem.mul({}, rest, mat({ 0, 0, 0 }, "x", 28)))
	local deg = turned(Hem.loose({}, T, b, rest, swung), m); check.eq(deg > 6 and deg < 13, true, deg .. " degrees")
end)

check.run("the back whirls: the hem follows at 12 degrees a picture at most and catches up", function()
	local b, st, T, was = body(0), Hem.state(), {}, nil
	for f = 0, 12 do
		b.back = mat({ 0, 0, 0 }, "y", f < 4 and 0 or 60); Hem.tick(st, f / 60); Hem.lean(T, b, st)
		if was then
			local c = 0; for i = 1, 9 do c = c + T[i] * was[i] end -- the trace of the turn between them
			local d = math.deg(math.acos(math.min((c - 1) / 2, 1))); check.eq(d < 12.1, true, "picture " .. f .. ": " .. d)
		end
		was = { unpack(T) }
	end
	local full = Hem.turn({}, b, Hem.IDLE, 1); for i = 1, 9 do near(T[i], full[i], 2e-3, "there") end
end)

check.run("a player made small or big (SetModelScale): the bones carry his size", function()
	near(Hem.size(mat({ 9, 9, 9 }, "x", 33)), 1)
	local m = Hem.times({}, mat({ 1, 2, 3 }, "y", 40), 2); near(Hem.size(m), 2); near(m[8], 4, 1e-6, "his place too")
	near(Hem.size(Hem.times({}, m, 1 / Hem.size(m))), 1)
end)

check.run("bent far forward the hem goes along with the low back, turned and moved (user: black shirt through the white jacket when he jumps)", function()
	local function bent(deg) local b = body(deg); return b, Hem.bent(b) end
	local _, w = bent(0); check.eq(w, 0, "upright: KH2's as it is"); _, w = bent(15); check.eq(w, 0); _, w = bent(55); check.eq(w, 1, "Sora's jump"); _, w = bent(35); near(w, 0.5, 1e-6, "half way")
	local was = 0
	for d = 0, 90 do local _, v = bent(d); check.eq(v >= was and v - was < 0.06, true, "no step at " .. d); was = v end
	for _, move in ipairs({ "jump", "hjump" }) do
		for i = 1, #Hem.BONES do
			local q, b = Hem.hangs(move)[Hem.part(i)], body(70); local m = mat({ 1, 2, 3 }, "y", 25)
			-- his body bent as his own is there: the hem stays where KH2 has it, to the hair
			b.chest = Hem.mul({}, b.back, q); near(Hem.size(b.chest), 1, 1e-3, "a turn, no more")
			local o = Hem.carry({}, b, q, 1, m); for k = 1, 12 do near(o[k], m[k], 5e-3, "bone " .. i) end
			-- Sora's chest further forward: it hangs on the back as if the chest had not gone
			local home = Hem.mul({}, b.chest, mat({ 0, -3, -2 }, "x", 10))
			b.chest = Hem.mul({}, mat({ 0, 4, 6 }, "x", 50), b.chest); local now = Hem.mul({}, b.chest, mat({ 0, -3, -2 }, "x", 10))
			o = Hem.carry({}, b, q, 1, now); for k = 1, 12 do near(o[k], home[k], 2e-2, "back " .. i) end
			o = Hem.carry({}, b, q, 0, now); for k = 1, 12 do near(o[k], now[k], 1e-6, "none of it") end
			o = Hem.carry({}, b, q, 0.5, now); near(o[4], (now[4] + home[4]) / 2, 2e-2); near(o[8], (now[8] + home[8]) / 2, 2e-2); near(Hem.size(o), 1, 1e-3, "half way is a turn too")
			o = Hem.carry(now, b, q, 1, now); for k = 1, 12 do near(o[k], home[k], 2e-2, "into itself") end
		end
	end
	for i = 1, #Hem.BONES do check.eq(Hem.part(i), (i == 2 or i == 3 or i == 6 or i == 7) and 2 or 1, "his front corners have their own place") end
	for _, n in ipairs({ "jump", "jump_b8", "land", "fall" }) do check.eq(Hem.hangs(n) == Hem.hangs("jump") and Hem.hangs(n)[3], 0, n .. ": as far as he bends") end
	for _, n in ipairs({ "hjump", "hjump_b4" }) do check.eq(Hem.hangs(n)[3], 1, n .. ": all the way, he only bends 25 degrees after the flip and his back lay bare") end
	for _, n in ipairs({ "glide", "glide_l", "glide_r_b16" }) do check.eq(Hem.hangs(n)[3], 1, n); check.eq(Hem.most(n, 1), 0, n .. ": fitted, no lift") end
	for _, n in ipairs({ "jump", "fall", "hjump" }) do check.eq(Hem.hangs(n, true), false, n .. " in a Drive Form: not his") end
	check.eq(Hem.hangs("glide", true) == Hem.hangs("glide"), true, "Final glides as he does")
	for _, n in ipairs({ "idle", "run", "a300", "hover", "jump_x", "board_jump" }) do check.eq(Hem.hangs(n), false, n) end
	check.eq(Hem.hangs(nil), false)
end)

check.run("which moves of his own are turned: those in which he stands or steps", function()
	for _, n in ipairs({ "idle", "bidle", "bwalk", "a010_24", "a010_27", "idle_b8" }) do check.eq(#Hem.own(n), 9, n) end
	for _, n in ipairs({ "run", "fall", "a300", "hover_b16", "roll" }) do check.eq(Hem.own(n), nil, n) end
end)

check.run("the black shirt's front edge hangs on the hips like its sides and back (user: the trousers go through the bottom of the shirt)", function()
	local b = body(0); b.low = mat({ 1, 2, 3 }, "z", 25)
	for _, f in ipairs(Hem.FRONT) do
		local home = Hem.mul({}, b.low, f[2])
		for _, bend in ipairs({ 0, 30, -40 }) do -- however the belly bends: without a swing it stays where the low joint has it
			b.belly = mat({ 1, 5, 2 }, "x", bend)
			local o = Hem.front({}, b, f, Hem.mul({}, b.belly, f[3])); for i = 1, 12 do near(o[i], home[i], 2e-3, f[1] .. " " .. bend) end
		end
		local function swung(sign) -- 28 degrees of the physics towards or away from him, about the axis across the stick and "ahead"
			local a = f[4]; local l = math.sqrt(a[1] * a[1] + a[2] * a[2]); local s, c = math.sin(math.rad(28)) * sign, math.cos(math.rad(28))
			local ax, ay = a[1] / l, a[2] / l
			local now = Hem.mul({}, b.belly, f[3]); local z = { now[1] * ax * s + now[2] * ay * s + now[3] * c, now[5] * ax * s + now[6] * ay * s + now[7] * c, now[9] * ax * s + now[10] * ay * s + now[11] * c }
			now[3], now[7], now[11] = z[1], z[2], z[3]
			local o = Hem.front({}, b, f, now)
			near(o[4], home[4], 1e-6); near(Hem.size(o), 1, 1e-3, "still a turn"); near(o[1] * o[3] + o[5] * o[7] + o[9] * o[11], 0, 1e-3)
			local w = {}; for i = 0, 2 do w[i] = home[i * 4 + 1] * a[1] + home[i * 4 + 2] * a[2] + home[i * 4 + 3] * a[3] end
			return (o[3] - home[3]) * w[0] + (o[7] - home[7]) * w[1] + (o[11] - home[11]) * w[2]
		end
		check.eq(swung(1) > 0.05, true, f[1] .. " swings out"); check.eq(swung(-1) > -0.02, true, f[1] .. " never in: " .. swung(-1))
	end
end)

check.run("the Nobody sign lies on the shirt, whole (user: it goes through his body when he is standing)", function()
	-- its place on the chest as he stands (DATA, his idle's first frame): 5 mm of a lower tip are in the shirt there
	local IDLE = { 0.001, -0.999, 0.05, 0, 0.182, -0.049, -0.982, -0.762, 0.983, 0.01, 0.182, 2.768 }
	local function lean(m, deg) -- towards him (-) or away from him about the chest's side axis
		local t = mat({ 0, 0, 0 }, "x", -deg); local o = Hem.mul({}, t, { m[1], m[2], m[3], 0, m[5], m[6], m[7], 0, m[9], m[10], m[11], 0 }); o[4], o[8], o[12] = m[4], m[8], m[12]; return o
	end
	local function tipz(m) return -0.033 * m[9] + 0.974 * m[10] + 2.769 * m[11] + m[12], -0.033 * m[5] + 0.974 * m[6] + 2.769 * m[7] + m[8] end
	local eye = mat({ 0, 0, 0 })
	local o = Hem.sign({}, eye, IDLE); local z, y = tipz(o); check.eq(z > 3.405, true, "the tip is out: " .. z .. " at " .. y); near(o[4], 0); near(o[8], -0.762); near(o[12], 2.768); near(Hem.size(o), 1, 5e-3)
	local out = lean(IDLE, 20); o = Hem.sign({}, eye, out); for i = 1, 12 do near(o[i], out[i], 1e-9, "outside: KH2's") end
	local aside = { unpack(IDLE) }; aside[4], aside[12] = 4, 1; o = Hem.sign({}, eye, aside); for i = 1, 12 do near(o[i], aside[i], 1e-9, "round his side there is no shirt to lie on") end
	-- neighbouring pictures: it swings through him and back; never faster than twice its own way, never to and fro
	local was, most = nil, 0
	for f = 0, 240 do
		o = Hem.sign({}, eye, lean(IDLE, 12 * math.sin(f / 20)))
		z = tipz(o); check.eq(z > 3.36, true, "picture " .. f .. ": " .. z)
		if was then most = math.max(most, math.deg(math.acos(math.min(1, was[3] * o[3] + was[7] * o[7] + was[11] * o[11])))) end
		was = o
	end
	check.eq(most < 1.3, true, most .. " degrees in a picture (its own swing: 0.6)")
	-- any chest, any place
	local c = Hem.mul({}, mat({ 5, 6, 7 }, "x", 40), mat({ 1, 1, 1 }, "z", 70)); local a, b = Hem.sign({}, c, Hem.mul({}, c, IDLE)), Hem.mul({}, c, Hem.sign({}, eye, IDLE)); for i = 1, 12 do near(a[i], b[i], 1e-6, "with the chest") end
end)

check.run("no garbage", function()
	local ALL9 = {}; for i = 1, 9 do ALL9[i] = stick(1, { 0, 4, -3 }) end
	local b, rest, o, d, st, T = body(10), mat({ 0, -1, 3 }, "x", 80), {}, {}, Hem.state(), {}
	local r = Hem.mul({}, b.chest, rest)
	local function work(n)
		for f = 1, n do
			b.back = f % 2 == 0 and b.hipR or b.hipL -- (a turn past the limit, too)
			Hem.tick(st, f / 60); Hem.lean(T, b, st); Hem.loose(o, T, b, rest, r); Hem.clear(o, b, o, 6, 2, st, nil, ALL9); Hem.turn(d, b, EYE, 0.5); Hem.carry(d, b, Hem.hangs("hjump")[1], 0.2 + 0.6 * Hem.bent(b), r); Hem.hangs("jump_b8"); Hem.front(d, b, Hem.FRONT[1], r); Hem.sign(d, b.chest, r)
		end
	end
	work(5000) -- (LuaJIT's own traces are made)
	collectgarbage(); collectgarbage("stop"); local was = collectgarbage("count")
	work(5000)
	local kb = collectgarbage("count") - was; collectgarbage("restart"); check.eq(kb < 64, true, kb .. " KB (one table a call would be over 400)")
end)
