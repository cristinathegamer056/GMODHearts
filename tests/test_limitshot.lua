-- Tests for core/limitshot.lua (limit task 8). Plan Task 8's list.
local check = require("lib.check")
local L = require("kh2sora.core.limitshot")
local O = { x = 0, y = 0, z = 0 }
local function flat(y) return function() return y end end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) end
local function tgt(x, y, z, key) return { pos = { x = x, y = y, z = z }, r = 20, h = 80, key = key or 1 } end

check.run("throw_flies_on", function()
	local p = L.throw({ x = 0, y = 120, z = 0 }, 0, false, 7)
	for _ = 1, 44 do check.eq(L.step(p, { ground = flat(0), seq = 7, motion = "k421" }), true) end
	check.near(p.pos.z, 1320, 1e-6); check.near(p.pos.x, 0, 1e-9); check.eq(p.pos.y, 120)
	local ok, why = L.step(p, { ground = flat(0), seq = 8, motion = "k423" })
	check.eq(ok, false); check.eq(why, "caught"); check.near(p.pos.z, 1320, 1e-6, "ends where it is, no way back")
	ok, why = L.step(p, { ground = flat(0), seq = 7, motion = "k421" })
	check.eq(ok, false); check.eq(why, "caught", "ended stays ended")
end)
check.run("throw_next_raid_and_cut", function()
	local p = L.throw(O, 0, false, 7)
	L.step(p, { seq = 7, motion = "k421" })
	local _, why = L.step(p, { seq = 9, motion = "k421" }); check.eq(why, "caught")
	for _, m in ipairs({ "none", "k400" }) do
		p = L.throw(O, 0, true, 7)
		_, why = L.step(p, { seq = 8, motion = m }); check.eq(why, "cut")
	end
end)
check.run("throw_turns_then_straight", function() -- limi script L4459: in 3D, straight for good from 4 x its speed on
	local p = L.throw(O, 0, false, 1)
	local ctx = { seq = 1, motion = "k421", tgt = { x = 100, y = 250, z = 700 } }
	local near, dir, best = false, nil, 1e9
	local function unit(d) local l = math.sqrt(d.x ^ 2 + d.y ^ 2 + d.z ^ 2) return { x = d.x / l, y = d.y / l, z = d.z / l } end
	for _ = 1, 44 do
		local a, d = unit(p.dir), math.sqrt((p.mid.x - 100) ^ 2 + (p.mid.y - 250) ^ 2 + (p.mid.z - 700) ^ 2)
		local was = near
		best = math.min(best, d)
		if d < 120 then near = true end -- (the GFR that finds it near still turns)
		L.step(p, ctx)
		local b = unit(p.dir)
		check.eq(math.acos(math.min(1, a.x * b.x + a.y * b.y + a.z * b.z)) <= 0.087266 + 1e-6, true)
		if was then check.near(b.x, dir.x, 1e-9, "straight for good"); check.near(b.y, dir.y, 1e-9) end
		dir = b
	end
	check.eq(near, true); check.eq(best < 60, true, "up to a flying target: " .. best); check.eq(p.pos.z > 1000, true, "flew past")
end)
check.run("throw_lift_tilts", function() -- L4555: the way = 0.8 x the way + 0.2 x what he really moved, so a lift tilts it up
	local p = L.throw({ x = 0, y = 100, z = 0 }, 0, false, 1)
	L.step(p, { ground = flat(0), seq = 1, motion = "k421" })
	check.eq(p.mid.y, 120); check.near(p.dir.y / p.dir.z, 0.2 * 20 / (0.8 + 0.2 * 30), 1e-9)
	p = L.throw({ x = 0, y = 120, z = 0 }, 0, false, 1)
	L.step(p, { ground = flat(0), seq = 1, motion = "k421" }); check.eq(p.dir.y, 0)
end)
check.run("throw_ends_with_its_motion's length", function() -- a stalled or slow client never keeps it in the air
	local p, n, why = L.throw(O, 0, false, 1, 44), 0, nil
	while not why and n < 600 do n = n + 1; local ok, w = L.step(p, { seq = 1, motion = "k421" }); if not ok then why = w end end
	check.eq(n, 45); check.eq(why, "caught")
end)
check.run("throw_heights", function() -- L4495 / L3496: only lifted: the floor is searched from 100 above to 120 / 150 below
	for _, c in ipairs({ { false, 120 }, { true, 150 } }) do
		local p = L.throw({ x = 0, y = 90, z = 0 }, 0, c[1], 1)
		local up, down
		local function ground(y) return function(_, a, b) up, down = a, b return y end end
		local function at(y, g)
			p.mid.y, p.dir = y, { x = 0, y = 0, z = 1 }
			L.step(p, { ground = g, seq = 1, motion = "k422" })
			return p.mid.y
		end
		check.eq(at(90, ground(0)), c[2]); check.eq(up, 100); check.eq(down, c[2])
		check.eq(at(c[2], ground(50)), c[2] + 50, "a step")
		check.eq(at(400, ground(nil)), 400, "over a ledge it keeps its height")
		check.eq(at(400, ground(0)), 400, "a floor deeper than that never pulls it down")
	end
end)
check.run("judgment_wide_and_wobble", function() -- L3814 / L3851: 30 sin - 15 up and down, 20 GFR; the attack stays on the way itself (L1007)
	local function fly(j)
		local p, n, lo, hi, log = L.throw({ x = 0, y = 150, z = 0 }, 0, j, 1), 0, 1e9, -1e9, {}
		for i = 1, 40 do
			L.step(p, { ground = flat(0), seq = 1, motion = j and "k422" or "k421" })
			local w = p.pos.y - p.mid.y
			lo, hi, log[i] = math.min(lo, w), math.max(hi, w), w
			check.near(p.pos.x, 0, 1e-9)
			n = n + #L.hits(p, { tgt(205, 120, 600) })
		end
		return n, lo, hi, log, L.atkp(p)
	end
	local n, lo, hi, log, id = fly(true); check.eq(n, 1); check.near(lo, -45, 1e-9); check.near(hi, 15, 1e-9); check.eq(id, 1867)
	check.near(log[5], 15, 1e-9); check.near(log[25], 15, 1e-9, "period 20"); check.near(log[15], -45, 1e-9)
	n, lo, hi, log, id = fly(false); check.eq(n, 0); check.near(lo, 0, 1e-9); check.near(hi, 0, 1e-9); check.eq(id, 1866)
end)
check.run("throw_attitude", function() -- L4262 / L3263, EXE: the blade's up, its bank toward it and Judgment's wobble along it
	local p = L.throw({ x = 0, y = 150, z = 0 }, 0, true, 1)
	local ctx = { seq = 1, motion = "k422" }
	for _ = 1, 5 do L.step(p, ctx) end
	check.eq(p.up.y, 1); check.near(p.roll.y, 1, 1e-9, "no target: upright")
	p = L.throw({ x = 0, y = 150, z = 0 }, 0, true, 1)
	ctx.tgt = { key = 1, x = 400, y = 150, z = 400 }
	for _ = 1, 5 do L.step(p, ctx) end
	check.near(math.abs(p.up.x), math.sqrt(0.5), 1e-9, "a target at his side: level, across the way to it"); check.near(p.up.y, 0, 1e-9); check.near(p.up.x, -p.up.z, 1e-9)
	check.near(p.pos.x - p.mid.x, 15 * p.up.x, 1e-9, "the wobble"); check.near(p.pos.y, p.mid.y, 1e-9)
	check.eq(p.roll.y > 0.9, true, "banks slowly")
	for _ = 1, 35 do L.step(p, ctx) end
	check.near(p.roll.y, 0, 1e-6)
	p = L.throw({ x = 0, y = 150, z = 0 }, 0, true, 1); ctx.tgt = { key = 1, x = 0, y = 400, z = 400 }
	L.step(p, ctx); check.eq(p.up.y > 0.5, true, "a higher one: up")
end)
check.run("one_hit_per_target", function()
	local p, log = L.throw({ x = 0, y = 120, z = 0 }, 0, false, 1), {}
	for _ = 1, 44 do
		L.step(p, { ground = flat(0), seq = 1, motion = "k421" })
		for _, t in ipairs(L.hits(p, { tgt(0, 80, 300, "a"), tgt(50, 80, 330, "b"), tgt(0, 900, 300, "high") })) do log[#log + 1] = t.key end
	end
	table.sort(log); check.eq(table.concat(log, " "), "a b")
end)

check.run("ring_deterministic", function()
	for _, n in ipairs({ 10, 17, 25 }) do
		local a, b = L.ring(n, O, 0.5, L.seed(3, 99)), L.ring(n, O, 0.5, L.seed(3, 99))
		check.eq(#a, n)
		local locked = 0
		for i = 1, n do
			check.eq(a[i].life, b[i].life); check.eq(a[i].locked, b[i].locked); locked = locked + (a[i].locked and 1 or 0)
			check.near(a[i].dir.x, math.sin(0.5 + 2 * math.pi * (i - 1) / n), 1e-9)
			check.eq(a[i].life >= 150 and a[i].life <= 180, true)
		end
		check.eq(locked, 3, "three for the action target")
		check.eq(a[1].life ~= a[2].life, true)
	end
	check.eq(L.ring(2, O, 0, L.seed(1, 5))[1].life ~= L.ring(2, O, 0, L.seed(2, 5))[1].life, true)
end)
check.run("shot_waits_then_lives", function()
	for _, p in ipairs(L.ring(10, O, 0, 5)) do
		for _ = 1, 6 do
			L.step(p, { owner = true, body = O })
			check.eq(p.pos.x == 0 and p.pos.z == 0, true); check.eq(#L.hits(p, { tgt(0, 0, 0) }), 0)
		end
		L.step(p, { owner = true, body = O })
		check.near(math.sqrt(p.pos.x ^ 2 + p.pos.y ^ 2 + p.pos.z ^ 2), 16, 1e-6)
		local n, why = 7, nil
		while not why do
			local ok, w = L.step(p, { owner = true, body = O }); n = n + 1
			if not ok then why = w end
			check.eq(p.pos.x == p.pos.x and math.abs(p.pos.x) < 800 and p.pos.y > -500, true, "a finite path near him")
			if n > 400 then break end
		end
		check.eq(why, "life"); check.eq(n > 156 and n <= 188, true, "GFR " .. n)
	end
end)
local function cand(t, key) return { key = key or t.key, x = t.pos.x, y = t.pos.y, z = t.pos.z } end
local function list(ts) local o = {} for i, t in ipairs(ts) do o[i] = cand(t) end return o end
check.run("shot_homes_and_hits_once", function()
	local hit = 0
	for _, p in ipairs(L.ring(25, O, 0, 77)) do
		local t = { tgt(0, 100, 500, 1), tgt(0, 100, 520, 2) }
		local n, c = 0, list(t)
		for _ = 1, 200 do
			local d = p.dir
			if not L.step(p, { owner = true, tgt = c[1], cands = c, body = O }) then break end
			check.eq(math.acos(math.min(1, d.x * p.dir.x + d.y * p.dir.y + d.z * p.dir.z)) <= 0.087266 + 1e-6, true, "turn cap")
			n = n + #L.hits(p, t)
		end
		check.eq(n <= 1, true)
		hit = hit + n
	end
	check.eq(hit >= 22, true, "they find him: " .. hit)
end)
check.run("25 shots spread over a ring of enemies", function() -- L426..L521: three for the action target, the others one of the ten nearest
	local T, hits, total = {}, {}, 0
	for i = 1, 12 do local a = i * math.pi / 6; T[i] = tgt(500 * math.sin(a), 90, 500 * math.cos(a), i) end
	T[13] = tgt(0, 90, 1200, 13)
	local c = list(T)
	for seed = 1, 10 do
		local ring = L.ring(25, { x = 0, y = 90, z = 0 }, 0, L.seed(seed, 3))
		for _, p in ipairs(ring) do
			for g = 1, 7 do L.step(p, { owner = true, tgt = c[5], cands = c, body = O }) end
			check.eq(p.key ~= nil and p.key ~= 13, true, "within 1000")
			if p.locked then check.eq(p.key, 5) end
			for _ = 1, 200 do
				if not L.step(p, { owner = true, tgt = c[5], cands = c, body = O }) then break end
				for _, h in ipairs(L.hits(p, T)) do hits[h.key] = (hits[h.key] or 0) + 1; total = total + 1 end
			end
		end
	end
	local n = 0
	for i = 1, 12 do if (hits[i] or 0) >= 5 then n = n + 1 end end
	check.eq(n >= 10, true, "spread: " .. n); check.eq((hits[5] or 0) < total / 2, true); check.eq(total > 200, true, "total " .. total)
end)
check.run("shot_range_let_go_and_search", function()
	local function one(x, o)
		local p = L.ring(1, O, 0, 3)[1]
		p.age, p.locked = 6, false
		for k, v in pairs(o or {}) do p[k] = v end
		return p, { owner = true, body = O, cands = x }
	end
	local p, ctx = one({ { key = 1, x = 1001, y = 0, z = 0 } })
	L.step(p, ctx); check.eq(p.key, nil, "further than 1000")
	ctx.cands = { { key = 1, x = 1001, y = 0, z = 0 }, { key = 2, x = 500, y = 900, z = 0 } }
	L.step(p, ctx); check.eq(p.key, 2, "searching again while it has none; the distance is level (EXE)")
	ctx.cands = { { key = 2, x = p.pos.x + 40, y = p.pos.y, z = p.pos.z }, { key = 3, x = 700, y = 0, z = 0 } }
	L.step(p, ctx); check.eq(p.key, nil, "closer than 64: lets go")
	L.step(p, ctx); check.eq(p.key, 3, "never the same again")
	ctx.cands = {}; L.step(p, ctx); check.eq(p.key, nil, "gone")
	p, ctx = one({}); local q = one({})
	q.rng = p.rng
	ctx.body = { x = 5000, y = 85, z = 0 }
	local far = 0
	for _ = 1, 140 do L.step(p, ctx); L.step(q, { owner = true, body = O, cands = {} }); far = math.max(far, math.abs(q.pos.x)) end
	check.eq(p.pos.x > 900, true, "no target: about points round his body " .. p.pos.x); check.eq(far < 450, true, "stays round him " .. far)
end)
check.run("a wall ends a shot, not the thrown Keyblade", function()
	local ctx = { owner = true, seq = 1, motion = "k421", wall = function(_, b) return b.z > 100 end }
	local p, why = L.ring(1, O, 0, 3)[1], nil
	ctx.tgt, ctx.body = { key = 1, x = 0, y = 0, z = 900 }, O; ctx.cands = { ctx.tgt }
	for _ = 1, 40 do why = why or select(2, L.step(p, ctx)) end
	check.eq(why, "wall")
	p = L.throw(O, 0, false, 1)
	for _ = 1, 40 do check.eq(L.step(p, ctx), true) end
end)
check.run("owner_gone", function()
	local all = L.ring(3, O, 0, 3); all[4] = L.throw(O, 0, false, 1)
	for _, p in ipairs(all) do
		local ok, why = L.step(p, {})
		check.eq(ok, false); check.eq(why, "cut"); check.eq(#L.hits(p, { tgt(0, 0, 0) }), 0)
	end
end)
