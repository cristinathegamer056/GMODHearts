-- core/bossclock.lua: a boss's drawn clock and places (D-BOSS-25): the ring the server keeps on his entity, the client's own
-- short history made from it, and how far behind he is drawn. Pure; the glue is tested in test_cl_boss.lua / test_sv_boss.lua.
local check = require("lib.check")
local BC = require("kh2sora.core.bossclock")
local T = 0.015 -- a 66 tick server

-- a server that sends a frame each 1/60 s: x = 10 u a frame, with a warp at frame `cut`; -> what a snapshot holds
local function server(cut)
	local s, slots = BC.sender(), {}
	return function(k) -- KH2 frame k (1..)
		local n, i = BC.put(s, 100 + k / 60)
		slots[i] = { x = k * 10 + (cut and k >= cut and 500 or 0), y = 0, z = 0, a = BC.pack(k * 2, k == cut, k == cut) }
		local copy = {}
		for j, v in pairs(slots) do copy[j] = v end
		return { n = n, t0 = s.t0, slots = copy }
	end
end
local function take(h, snap)
	return BC.take(h, snap.n, snap.t0, function(i) local v = snap.slots[i]; return v.x, v.y, v.z, v.a end)
end

check.run("wire: the facing within 0.01 deg, the two marks", function()
	for _, y in ipairs({ 0, 90, -90, 179.99, -180, 359.999, 725.3 }) do
		for _, m in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
			local v = BC.pack(y, m[1], m[2])
			check.eq(v == math.floor(v) and v >= 0 and v < 2 ^ 31, true, "a 32 bit whole number")
			local yaw, cp, cy = BC.unpack(v)
			check.eq(math.abs((yaw - y + 180) % 360 - 180) < 0.01, true, y .. " -> " .. yaw)
			check.eq(cp, m[1]); check.eq(cy, m[2])
		end
	end
end)

check.run("ring: every frame once, in order, with its own time, however many a snapshot brings", function()
	local h, send = BC.history(), server()
	local got = 0
	for _, upto in ipairs({ 1, 2, 5, 5, 9, 20 }) do
		local snap
		for k = got + 1, upto do snap = send(k) end
		if snap then check.eq(take(h, snap), upto - got) else check.eq(upto, got) end
		got = upto
	end
	check.eq(#h, 20)
	for k, e in ipairs(h) do check.near(e.t, 100 + k / 60, 1e-9); check.eq(e.x, k * 10); check.near(e.yaw, k * 2, 0.01) end
end)

check.run("a lost snapshot loses nothing; more than the ring holds = he starts again there, not drawn across", function()
	local h, send = BC.history(), server()
	local snap
	for k = 1, 4 do snap = send(k) end
	take(h, snap)
	for k = 5, 4 + BC.KEEP do snap = send(k) end
	take(h, snap)
	check.eq(#h, 4 + BC.KEEP)
	for k = 5 + BC.KEEP, 5 + 2 * BC.KEEP + 4 do snap = send(k) end -- out of sight for a while
	take(h, snap)
	check.eq(#h, BC.KEEP, "only what is known without a gap")
	local x = BC.at(h, 0)
	check.eq(x, h[1].x)
end)

check.run("place: straight between two frames, never past the newest, held up to a warp and there at once", function()
	local h, send = BC.history(), server(10)
	local snap
	for k = 1, 12 do snap = send(k) end
	take(h, snap)
	local function at(k) return BC.at(h, 100 + k / 60) end
	check.near(at(4.5), 45, 1e-6)
	check.near(at(9), 90, 1e-6); check.near(at(9.99), 90, 1e-6, "not on the way"); check.near(at(10), 600, 1e-6)
	check.near(at(50), 620, 1e-6)
	local _, _, _, y = at(9.5)
	check.near(y, 18, 0.01, "the facing the same")
	check.eq(BC.cut(h, 100 + 9.9 / 60), 0); check.near(BC.cut(h, 100 + 10.5 / 60), 100 + 10 / 60, 1e-9)
end)

check.run("the facing goes the short way round", function()
	local h = BC.history()
	BC.add(h, 1, 0, 0, 0, 170, false, false)
	BC.add(h, 2, 0, 0, 0, -170, false, false)
	local _, _, _, y = BC.at(h, 1.5)
	check.near(math.abs((y + 180) % 360 - 180), 180, 1e-6)
end)

check.run("a time of the network (32 bit) falls on its own frame; one far from any frame stays", function()
	local h = BC.history()
	for k = 0, 5 do BC.add(h, 40000 + k / 60, k, 0, 0, 0, false, false) end
	check.eq(BC.snap(h, 40000 + 3 / 60 - 0.0018), h[4].t); check.eq(BC.snap(h, 40000 + 3 / 60 + 0.0018), h[4].t)
	check.eq(BC.snap(h, 40000 + 2.5 / 60), 40000 + 2.5 / 60)
end)

check.run("the server's time base moves only when his frames do not follow on it (a hitch), the frames before keep theirs", function()
	local s = BC.sender()
	BC.put(s, 10)
	local t0 = s.t0
	for k = 1, 50 do BC.put(s, 10 + k / 60 + 1e-7) end
	check.eq(s.t0, t0, "no traffic for rounding")
	BC.put(s, 12)
	check.eq(s.t0 ~= t0, true); check.near(s.t0 + s.n / 60, 12, 1e-9)
	-- (the finish scene's own clock starts a hair before his newest frame: the later one counts)
	local h = BC.history()
	BC.add(h, 5, 1, 0, 0, 0, false, false); BC.add(h, 5.016, 2, 0, 0, 0, false, false); BC.add(h, 5.010, 3, 0, 0, 0, false, false)
	check.eq(#h, 2); check.eq(h[2].x, 3)
end)

check.run("how far behind: the host one tick; a client two snapshots, so a lost one is covered", function()
	check.near(BC.base(T, 30, true), T, 1e-9)
	check.near(BC.base(T, 66, false), 2 * T, 1e-9)
	check.near(BC.base(T, 30, false), 2 * 3 * T, 1e-9, "33 ms = the third tick")
	check.near(BC.base(1 / 22, 66, false), 2 / 22, 1e-9)
	check.near(BC.base(T, 0, false), 2 * 3 * T, 1e-9, "GMod's default 30")
end)

check.run("the snapshot rate: cl_updaterate, 30 when unset, capped by the server", function()
	local cap = { GetFloat = function() return 20 end }
	check.eq(BC.rate(66, nil), 66); check.eq(BC.rate(0, nil), 30); check.eq(BC.rate(66, cap), 20); check.eq(BC.rate(10, cap), 10)
	-- (review I1) the server never sends less often than sv_minupdaterate, whatever a client asks for
	local min = { GetFloat = function() return 15 end }
	check.eq(BC.rate(1, cap, min), 15); check.eq(BC.rate(10, nil, min), 15); check.eq(BC.rate(18, cap, min), 18)
end)

check.run("review I1: the delay worked out from a client's settings has an end", function()
	for _, r in ipairs({ 1, 10 }) do for _, tick in ipairs({ T, 1 / 33, 1 / 22 }) do check.eq(BC.base(tick, r, false) <= BC.MAX, true, r .. " at " .. tick) end end
end)

local function run(o) -- a client's frames against snapshots; -> drawn steps in frames of KH2, the clock
	local c, h, send = BC.clock(), BC.history(), server()
	local k, snap, lastarr, out = 0, nil, nil, {}
	local pend = {}
	for tick = 1, 400 do
		local now = 100 + tick * o.tick
		while 100 + (k + 1) / 60 <= now + 1 / 60 - 1e-9 do k = k + 1; snap = send(k) end
		if tick % (o.every or 1) == 0 and not (o.lost and o.lost[tick]) then pend[#pend + 1] = { at = now + (o.jitter and o.jitter(tick) or 0), s = snap } end
		for f = 0, o.fpt - 1 do
			local t = now + f * o.tick / o.fpt + 1e-6
			while pend[1] and pend[1].at <= t do take(h, table.remove(pend, 1).s) end
			if #h > 0 then
				local r = BC.step(c, t, h[#h].t, o.base, o.learn)
				out[#out + 1] = { t = t, r = r, x = (BC.at(h, r)), hold = r > h[#h].t + 1e-6 }
			end
		end
	end
	return out, c
end
local function worst(out, from)
	local lo, hi, held = 1e9, 0, 0
	for i = from, #out do
		local v = (out[i].x - out[i - 1].x) / 10 / ((out[i].t - out[i - 1].t) * 60) -- 1 = KH2's speed
		lo, hi = math.min(lo, v), math.max(hi, v)
		if out[i].hold then held = held + 1 end
	end
	return lo, hi, held
end

check.run("host: KH2's own speed in every drawn frame, one tick behind", function()
	local out, c = run({ tick = T, fpt = 2, base = BC.base(T, 30, true) })
	local lo, hi, held = worst(out, 20)
	check.eq(lo > 0.999 and hi < 1.001, true, lo .. " " .. hi); check.eq(held, 0); check.near(c.delay, T, 1e-9)
end)

check.run("one lost snapshot, at every tick rate: he neither stops nor jumps", function()
	for _, tr in ipairs({ 66, 33, 22 }) do
		local tick = 1 / tr
		local out = run({ tick = tick, fpt = 4, base = BC.base(tick, 66, false), lost = { [200] = true } })
		local lo, hi, held = worst(out, 100)
		check.eq(lo > 0.999 and hi < 1.001, true, tr .. ": " .. lo .. " " .. hi); check.eq(held, 0)
	end
end)

check.run("a server that sends less often than the client asked for: learned from the frames that come, a lost one covered then too", function()
	local lost = { [300] = true, [340] = true }
	local out, c = run({ tick = T, fpt = 4, base = BC.base(T, 66, false), learn = T, every = 2, lost = lost })
	check.near(c.delay, 4 * T, 1e-6)
	local lo, hi, held = worst(out, 4 * 250)
	check.eq(lo > 0.999 and hi < 1.001, true, lo .. " " .. hi); check.eq(held, 0)
end)

check.run("review I2: a slow PC does not take its own frames for the way between two snapshots", function()
	for _, fps in ipairs({ 20, 24, 30, 45, 60, 144 }) do
		local c, h, send, k, snap = BC.clock(), BC.history(), server(), 0, nil
		for i = 1, fps * 6 do
			local t = 100 + i / fps
			local tick = math.floor((t - 100) / T + 1e-6) * T + 100
			while 100 + (k + 1) / 60 <= tick + 1 / 60 - 1e-9 do k = k + 1; snap = send(k); take(h, snap) end
			if #h > 0 then BC.step(c, t, h[#h].t, BC.base(T, 66, false), T) end
			if i > fps then check.near(c.delay, 2 * T, 1e-9, fps .. " fps") end
		end
	end
end)

check.run("a bad line (again and again late by up to 40 ms): the delay grows to it, slowly, and comes back; never a step back", function()
	local out, c = run({ tick = T, fpt = 2, base = 2 * T, learn = T, jitter = function(i) return i < 150 and (i * 7 % 5) * 0.010 or 0 end })
	for i = 2, #out do check.eq(out[i].x >= out[i - 1].x - 1e-9, true, "back at " .. i) end
	local _, hi, held = worst(out, 100)
	check.eq(held, 0, "learned"); check.eq(hi < 1.25, true, "at most a fifth faster: " .. hi)
	check.near(c.delay, 2 * T, 1e-9, "within seconds")
end)

local function stall(o) -- 0.2 s in which nothing comes (o.drawn: but frames are drawn), then all is well -> the delay after s seconds
	local c, h, send, k, snap = BC.clock(), BC.history(), server(), 0, nil
	local at = {}
	for i = 1, 900 do
		local t = 100 + i / 144
		local still = o.at(t)
		if not still or o.drawn then
			if not still then
				while 100 + (k + 1) / 60 <= math.floor((t - 100) / T + 1e-6) * T + 100 + 1 / 60 - 1e-9 do k = k + 1; snap = send(k); take(h, snap) end
			end
			if #h > 0 then
				BC.step(c, t, h[#h].t, o.base, o.learn)
				at[#at + 1] = { t = t, d = c.delay }
			end
		end
	end
	return at
end
check.run("review I3: the host after Esc, alt-tab or a hitch: one tick behind in the very next frame, however often", function()
	for _, drawn in ipairs({ true, false }) do
		local at = stall({ base = T, drawn = drawn, at = function(t) return (t - 100) % 0.7 > 0.5 and t < 104 end })
		for _, a in ipairs(at) do check.near(a.d, T, 1e-9, "at " .. a.t) end
	end
end)
check.run("the host comes back at once from any delay he ever had, not a fifth at a time", function()
	local c = BC.clock()
	BC.step(c, 100, 100, T); c.delay = 0.12 -- (as after another base: a slower tick, a client's clock)
	check.near(100.01 - BC.step(c, 100.01, 100.01, T), T, 1e-9); check.near(c.delay, T, 1e-9)
	local r = BC.clock()
	BC.step(r, 100, 100, 2 * T, T); r.delay = 0.12
	BC.step(r, 100.01, 100.01, 2 * T, T); check.near(r.delay, 0.118, 1e-9, "another client: slowly, he would jump")
end)

check.run("review I3: another client: one stall is no bad line; the second within seconds is, and it is forgotten soon", function()
	local at = stall({ base = 2 * T, learn = T, drawn = true, at = function(t) return t > 101 and t < 101.2 end })
	for _, a in ipairs(at) do check.near(a.d, 2 * T, 1e-9, "at " .. a.t) end
	at = stall({ base = 2 * T, learn = T, drawn = true, at = function(t) return t > 101 and t < 101.1 or t > 102 and t < 102.1 end })
	local top, back = 0, nil
	for _, a in ipairs(at) do
		top = math.max(top, a.d)
		if a.t > 102.2 and not back and math.abs(a.d - 2 * T) < 1e-9 and top > 0.05 then back = a.t end
	end
	check.eq(top > 0.08, true, "waited for: " .. top); check.eq(back ~= nil and back < 105.5, true, "back at " .. tostring(back))
end)

check.run("clock: a hair back = he waits, a clock set back or a long gap = start again; the delay has an end", function()
	local c = BC.clock()
	local r = BC.step(c, 10, 9.99, T)
	check.eq(BC.step(c, 9.99, 9.99, T), r)
	check.near(BC.step(c, 3, 2.99, T), 3 - T, 1e-9)
	for i = 1, 400 do BC.step(c, 3 + i / 60, 3 + math.floor(i / 13) * 13 / 60 - 0.02, 2 * T, T) end
	check.eq(c.delay <= BC.MAX + 1e-9, true); check.eq(c.delay > 0.1, true)
	for i = 1, 400 do BC.step(c, 20 + i / 60, 3, T) end
	check.near(c.delay, T, 1e-9, "one that sends nothing (paused, out of sight) is no bad line")
end)

check.run("a boss's weapon (D-BOSS-55): it stands with its player, or flies with a pitch; the boss's own numbers are as before", function()
	check.eq(BC.pack(90, true, false), 16384 + 65536)
	for _, p in ipairs({ 0, -45, 89.9, 180 / 7 }) do
		local v = BC.pack(270, true, false, true, p)
		check.eq(v < 2 ^ 31, true, "a NetworkVar Int"); local y, w, s, with, q = BC.unpack(v)
		check.eq(y, 270); check.eq(w, true); check.eq(s, false); check.eq(with, true); check.near(q, p, 0.05)
	end
	local h = BC.history()
	BC.add(h, 1, 0, 0, 0, 0, true, true, true, 0); BC.add(h, 1.1, 10, 0, 0, 0, true, true, false, 10); BC.add(h, 1.2, 20, 0, 0, 0, false, false, false, 30)
	local x, _, _, _, e = BC.at(h, 1.09); check.eq(x, 0); check.eq(e.with, true, "with him until it goes")
	local p; x, _, _, _, e, p = BC.at(h, 1.15); check.near(x, 15, 1e-6); check.eq(e.with, nil); check.near(p, 20, 1e-6)
end)

-- an ordinary enemy far away is sent less often (sv_mob.lua, D-MOB-41 on): step = KH2 frames between two sent places
local function relay(steps, frames, warp, lost)
	local s, h, ring, sent = BC.sender(), BC.history(), {}, 0
	for f = 1, frames do
		s.step = steps(f)
		local t = 50 + f / 60
		if BC.due(s, warp == f) then
			local n, i = BC.put(s, t)
			ring[i] = { f, 0, 0, BC.pack(0, warp == f, false) }
			sent = sent + 1
			if not (lost and lost(f)) then
				local last = h[#h] and h[#h].t or 0
				BC.take(h, n, s.t0, function(k) return unpack(ring[k]) end, s.step, s.first)
				check.eq(h[#h].t >= last, true, "never backwards")
			end
		end
	end
	return h, sent, s
end
check.run("step: every 2nd or 4th frame is sent, and each place has its own frame's time", function()
	for _, k in ipairs({ 1, 2, 4 }) do
		local h, sent = relay(function() return k end, 64)
		check.eq(sent, math.ceil(64 / k), "step " .. k)
		for _, e in ipairs(h) do check.near(e.t, 50 + e.x / 60, 1e-6) end
		check.near((BC.at(h, 50 + 32.5 / 60)), 32.5, 1e-4, "a straight line between")
	end
end)
check.run("step: a change of it, and snapshots that got lost on the way", function()
	local h = relay(function(f) return f < 20 and 1 or f < 45 and 4 or 2 end, 80, nil, function(f) return f % 9 < 4 end)
	for _, e in ipairs(h) do check.near(e.t, 50 + e.x / 60, 1e-6, "place " .. e.x) end
	check.eq(h[#h].x >= 76, true)
end)
check.run("step: a warp is sent at once, whatever the step", function()
	local h = relay(function() return 4 end, 40, 22)
	local at
	for _, e in ipairs(h) do if e.cp then at = e.x end end
	check.eq(at, 22)
end)
check.run("step: a boss has none: each frame, the numbers as ever; how much later a stepped one is drawn", function()
	local s = BC.sender()
	for i = 1, 40 do check.eq(BC.due(s, i == 7), true); local n, slot = BC.put(s, 9 + i / 60); check.eq(n, i); check.eq(slot, i % BC.KEEP) end
	check.near(s.t0, 9, 1e-9)
	check.eq(BC.lag(nil), 0); check.eq(BC.lag(0), 0); check.eq(BC.lag(1), 0); check.near(BC.lag(4), 3 / 60, 1e-9)
end)
check.run("the history is cleared a few frames at once, and nobody notices: every answer is that of one cleared each frame", function()
	local h, one, longest = BC.history(), {}, 0
	math.randomseed(5)
	for k = 1, 400 do
		local t = k / 60
		local e = { t, k, 2 * k, 3 * k, (7 * k) % 360, k % 31 == 0, k % 47 == 0 }
		BC.add(h, unpack(e))
		one[#one + 1] = { t = t, x = k, y = 2 * k, z = 3 * k, yaw = (7 * k) % 360, cp = e[6], cy = e[7] }
		while one[1].t < t - BC.HOLD do table.remove(one, 1) end
		longest = math.max(longest, #h)
		for _ = 1, 5 do
			local at = t + 0.05 - math.random() * 2 -- (also longer ago than it is kept)
			local a, b = { BC.at(h, at) }, { BC.at(one, at) }
			check.eq(BC.cut(h, at), BC.cut(one, at), "cut " .. at); check.eq(BC.snap(h, at), BC.snap(one, at), "snap " .. at)
			for i = 1, 4 do check.eq(a[i], b[i], "at " .. at) end
			check.eq(a[5].t, b[5].t)
		end
	end
	check.eq(longest <= BC.HOLD * 60 + 2 + BC.TRIM, true, "it grows no further")
end)
