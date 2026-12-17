-- shadowlag work: a move faster than the engine's physics shadow. The shadow follows Sora at a limited speed; after the physics step the
-- engine puts his origin where the shadow is, some way back on the way he came. Over 4 u the Move hook took that for a teleport: the
-- server started again from there (limit_mp 2026-12-15, g3.log n=12901: 15.1 u), so the move ended short and the player's client was
-- corrected. The real Move hook, Tick hook and after-physics input here; the shadow and the line are made up. A fast roll is the move.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local SP = require("kh2sora.core.shadowpull")
local fixture = require("fixtures.combat_ref")
local V = Stub.V
local FAST = 34 -- KH cm a GFR: 18 u in its longest command, as Sonic Rave's start in that log
local FOLLOW = 18.2 -- u a tick the shadow gets behind him (that log: one command a tick left no gap, two left 15.1 u)
local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = FAST * g end

local function world(server, on)
	return Stub.new({ server = server, cv = { kh2sora_debug_move = server and 1 or 0, kh2sora_feature_actorpush = 1, kh2sora_feature_pushpost = 1,
		kh2sora_feature_shadowlag = on and 1 or 0 },
		gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion }, ["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = root } })
end
local function cmd(n) -- the user's command n: he rolls forward at 40
	return { x = 0, y = 1, yaw = 0, down = n == 40 and { [IN_SPEED] = true } or {} }
end
-- -> his place after each command. sched[t] = how many commands arrive in server tick t (nil: one each). o = { on, think(t, p), things }
local function server(sched, total, o)
	o = o or {}
	local W = world(true, o.on)
	W.things = o.things
	local p = W.player({ id = 1, pos = V(0, 0, 0) })
	p.SetPos = function(s, v) s.pos = v end
	local shadow = p.pos
	p.GetPhysicsObject = function() return { valid = true, GetPos = function() return shadow end, SetPos = function(_, v) shadow = v end,
		GetVelocity = function() return V(0, 0, 0) end } end
	if o.ground then p.GetGroundEntity = function() return o.ground end end
	local at, n, t = {}, 0, 0
	while n < total do
		t = t + 1
		W.tickn = W.tickn + 1
		W.hooks["Tick/kh2sora_move_post"]()
		if o.tick then local q = p.pos o.tick(t, p, at, n) if p.pos ~= q then shadow = p.pos end end -- (a SetPos takes the shadow along)
		for _ = 1, math.min(sched and sched[t] or 1, total - n) do
			n = n + 1
			W.move(p, cmd(n))
			at[n] = p.pos
			W.hooks["PlayerPostThink/kh2sora_prephys"](p)
		end
		if o.think then o.think(t, p, at, n) end
		-- the engine: the shadow goes to him as far as it can, then his origin is the shadow's place (a SetPos takes it along)
		local d = p.pos - shadow
		local l = d:Length()
		if o.think and o.moved then shadow = p.pos
		elseif l > FOLLOW then shadow = shadow + d * (FOLLOW / l) else shadow = p.pos end
		if o.push then shadow = o.push(t, shadow) or shadow end
		p.pos = shadow
		W.sents.kh2sora_postphys.AcceptInput(nil, "kh2sora_postphys")
		shadow = p.pos
	end
	return at, W, p
end
local function client(total)
	local W = world(false, false)
	local p = W.player({ id = 1, pos = V(0, 0, 0) })
	local at = {}
	for n = 1, total do W.tickn = W.tickn + 1 W.move(p, cmd(n)) at[n] = p.pos end
	return at
end
local N = 90
local truth = client(N)
local function worst(at)
	local w, n = 0, 0
	for i = 1, N do local e = (at[i] - truth[i]):Length() if e > 1 then n = n + 1 end w = math.max(w, e) end
	return w, n
end
local TWO = {} for t = 1, 200 do TWO[t] = t % 3 == 0 and 0 or t % 3 == 1 and 2 or 1 end -- 0, 2, 1, 0, 2, 1: the line of that log
check.run("the move of the test is fast", function()
	local m = 0
	for i = 2, N do m = math.max(m, (truth[i] - truth[i - 1]):Length()) end
	check.near(m, 18.07, 0.2, "u a command")
	check.eq((truth[N] - truth[1]):Length() > 500, true)
end)
check.run("one command a tick: the shadow keeps up, nothing to put back", function()
	for _, on in ipairs({ false, true }) do
		local at, W = server(nil, N, { on = on })
		check.eq(worst(at) < 0.1, true); check.eq(W.count("MOVE extern d="), 0); check.eq(W.count("put back"), 0)
	end
end)
check.run("two commands in a tick: off = teleports and a short move, on = the client's own places", function()
	local at, W = server(TWO, N, {})
	local w = worst(at)
	check.eq(w > 12, true, "before: off by " .. w); check.eq(W.count("MOVE extern d=") >= 3, true)
	at, W = server(TWO, N, { on = true })
	w = worst(at)
	check.eq(w < 0.1, true, "after: off by " .. w)
	check.eq(W.count("MOVE extern d="), 0); check.eq(W.count("put back .* why=lag") >= 3, true)
end)
check.run("100 ms and loss: commands come late, up to 8 in a tick", function()
	local seed = 7
	local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
	local off, most = 0, 0
	for run = 1, 20 do
		local due, sched, last = {}, {}, 0
		for n = 1, N do -- command n is sent at tick n; a lost packet's commands come with the next one; 7 ticks one way, jitter 2
			local a = n
			while rnd() < 0.15 do a = a + 1 end
			last = math.max(last, a + 7 + math.floor(rnd() * 3))
			due[n] = last
		end
		for t = 1, last + 5 do sched[t] = 0 end
		for n = 1, N do sched[due[n]] = sched[due[n]] + 1 most = math.max(most, sched[due[n]]) end
		off = math.max(off, (worst(server(sched, N, {}))))
		local at, W = server(sched, N, { on = true })
		local w = worst(at)
		check.eq(w < 0.1, true, "run " .. run .. " off by " .. w); check.eq(W.count("MOVE extern d="), 0, "run " .. run)
	end
	check.eq(most >= 4, true, "most in a tick " .. most); check.eq(off > 20, true, "before: " .. off)
	local burst = {} for t = 1, 300 do burst[t] = t % 8 == 0 and 8 or 0 end
	local at = server(burst, N, { on = true })
	check.eq(worst(at) < 0.1, true, "8 in a tick: off by " .. worst(at))
end)
-- somebody else moves him: told from the shadow by WHEN (before his command's end / after it), by what is at his place, by where
local function jump(o, name, taken)
	check.run(name, function()
		o.on = true
		local at, W = server(o.sched, N, o)
		check.eq(W.count("MOVE extern d=") > 0, taken, "taken"); check.eq(W.count("put back .* why=lag") > 0, not taken, "put back")
	end)
end
local function back15(when) return function(_, p, at, n) if n == when then
	local a, b = at[n], at[n - 1] local d = a - b p.pos = p.pos - d * (15 / d:Length()) end end end
jump({ tick = back15(60) }, "a teleport 15 u back along his own way by a command, a timer, a Tick / Think hook: taken", true)
jump({ think = back15(60), moved = true }, "the same from an entity's Think after his command: looks like the shadow, put back (known gap)", false)
jump({ think = function(_, p, _, n) if n == 60 then p.pos = p.pos + V(0, 15, 0) end end, moved = true }, "15 u to the side from a Think: taken", true)
jump({ think = function(_, p, at, n) if n == 60 then p.pos = at[n] + (at[n] - at[n - 1]) end end, moved = true }, "ahead: taken", true)
jump({ think = function(_, p, at, n) if n == 60 then p.pos = at[50] end end, moved = true }, "back to where he was 10 ticks ago: taken", true)
jump({ think = function(_, p, _, n) if n == 60 then p.pos = p.pos + V(0, 0, 20) end end, moved = true }, "20 u up (a lift): taken", true)
local function thing(mt, v, lo, hi, group) return { valid = true, GetMoveType = function() return mt end, IsSolid = function() return true end, GetCollisionGroup = function() return group or 0 end,
	GetParent = function() return NULL end, GetVelocity = function() return V(v, 0, 0) end, WorldSpaceAABB = function() return lo, hi end,
	IsNPC = function() return false end, IsNextBot = function() return false end, IsPlayer = function() return false end } end
local far, farhi = V(9000, 0, 0), V(9040, 40, 40)
jump({ sched = TWO, things = { thing(6, 200, far, farhi) } }, "a thrown crate at his place pushed him back: taken, as before", true)
jump({ sched = TWO, things = { thing(7, 100, far, farhi) } }, "a moving door / train: taken", true)
jump({ sched = TWO, things = { thing(6, 0, V(-9000, -90, 0), V(9000, 90, 40)) } }, "a prop he is inside: taken", true)
jump({ sched = TWO, things = { thing(6, 0, far, farhi) } }, "a crate at rest beside his way: still the shadow", false)
jump({ sched = TWO, things = { thing(6, 200, far, farhi, 1) } }, "debris flying by: still the shadow", false)
jump({ sched = TWO, ground = thing(7, 0, far, farhi) }, "on a platform: taken", true)
jump({ sched = TWO, ground = thing(6, 0, far, farhi) }, "on a frozen prop: still the shadow", false)
jump({ sched = TWO, ground = thing(6, 60, far, farhi) }, "on a prop that moves: taken", true)
check.run("after a teleport his way starts anew: the places before it are gone", function()
	local n0
	local _, W, p = server(nil, 62, { on = true, tick = function(_, q, _, n) if n == 60 then n0 = #q.kh2soraWay q.pos = q.pos + V(0, 300, 0) end end })
	check.eq(W.count("MOVE extern d="), 1); check.eq(n0, SP.PTS); check.eq(#p.kh2soraWay, 2, "only the commands since")
	for _, q in ipairs(p.kh2soraWay) do check.eq(q.y > 250, true) end
end)
check.run("the bound: real lag every third tick goes on as long as it likes, a drag every tick is let go after LAG_RUN", function()
	local r, kept = {}, 0
	for t = 1, 1200 do
		if t % 3 == 1 then if SP.held(r, t * 0.015, SP.LAG_RUN) then kept = kept + 1 end else SP.kept(r) end
	end
	check.eq(kept, 400)
	local n = 0
	r = {}
	for t = 0, 399 do if SP.held(r, t * 0.015, SP.LAG_RUN) then n = n + 1 end end
	check.near(n, 2 / 0.015, 2)
end)
local function drag(every, ticks) -- the roll is too short for 2 s: the rule is asked by hand at the real after-physics input
	local W = world(true, true)
	local p = W.player({ id = 1, pos = V(0, 0, 0) })
	p.SetPos = function(s, v) s.pos = v end
	W.move(p, cmd(1))
	local put = 0
	for t = 1, ticks do
		W.tickn = W.tickn + 1
		local d = V(0, t * 18, 0)
		p.nv.DrawPos, p.pos = d, d
		KH2Sora.PushWay(p, d)
		W.hooks["PlayerPostThink/kh2sora_prephys"](p)
		if t > 3 and t % every == 0 then p.pos = d - V(0, 15, 0) end
		W.sents.kh2sora_postphys.AcceptInput(nil, "kh2sora_postphys")
		if t > 3 and t % every == 0 and p.pos == d then put = put + 1 end
	end
	return put
end
check.run("the bound in the hook: 6 s of lag every 3 ticks all put back, 6 s of lag every tick only for LAG_RUN", function()
	check.eq(drag(3, 399), 132)
	check.near(drag(1, 400), 2 / 0.015, 2)
end)

-- the rule alone
local function ctx(t)
	local c = { mine = true, pre = { x = 0, y = 0, z = 0 }, tc = 100, prop = function() return false end,
		pts = { { x = 0, y = -36, z = 0, tc = 98 }, { x = 0, y = -18, z = 0, tc = 100 }, { x = 0, y = 0, z = 0, tc = 100 } } }
	for k, v in pairs(t or {}) do c[k] = v end
	return c
end
local D = { x = 0, y = 0, z = 0 }
local function o(x, y, z) return { x = x, y = y, z = z or 0 } end
check.run("rule: on his way of the last ticks; an actor's touch, 4 u or less, height, no sample, the engine moves him: not this rule", function()
	check.eq(SP.lag(D, o(0, -15), ctx()), true); check.eq(SP.lag(D, o(1.5, -30), ctx()), true)
	check.eq(SP.lag(D, o(0, -15), ctx({ touch = 0.05 })), false, "actorPush's / pushpull's"); check.eq(SP.lag(D, o(0, -15), ctx({ touch = 0.2 })), true)
	check.eq(SP.lag(D, o(0, -3.9), ctx()), false); check.eq(SP.lag(D, o(0, -15, 10), ctx()), false); check.eq(SP.lag(D, o(0, 0, 15), ctx()), false)
	check.eq(SP.lag(D, o(0, -15), ctx({ mine = false })), false)
	check.eq(SP.lag(D, o(0, -15), ctx({ pre = { x = 0, y = -15, z = 0 } })), false); local c = ctx() c.pre = nil check.eq(SP.lag(D, o(0, -15), c), false)
	check.eq(SP.lag(D, o(0, -15), ctx({ tc = 110 })), false, "an old way")
end)
check.run("rule: down a ramp he is higher back there; a fall is not this rule (npchead)", function()
	local r = ctx({ pts = { { x = 0, y = -40, z = 20, tc = 99 }, { x = 0, y = 0, z = 0, tc = 100 } } })
	check.eq(SP.lag(D, o(0, -30, 15), r), true); check.eq(SP.lag(D, o(0, -30, 5), r), false)
	local f = ctx({ pts = { { x = 0, y = -5, z = 20, tc = 99 }, { x = 0, y = 0, z = 0, tc = 100 } } })
	check.eq(SP.lag(D, o(0, -2.5, 10), f), false)
end)
check.run("the way kept: the ticks needed, never more than LAG_PTS", function()
	local pts = {}
	for t = 1, 50 do SP.note(pts, t, 0, 0, t) end
	check.eq(#pts, SP.PTS); check.eq(pts[#pts].x, 50)
	for i = 1, 60 do SP.note(pts, 50 + i, 0, 0, 51) end
	check.eq(#pts, SP.LAG_PTS)
end)
check.run("measured (limit_mp 2026-12-15, g3.log, server tick 13556): Sonic Rave's start, 15.1 u", function()
	local pts = { { x = 204.203, y = -521.473, z = -148, tc = 13555 }, { x = 204.494, y = -503.391, z = -148, tc = 13556 } }
	local d = { x = 204.494, y = -503.391, z = -148 }
	check.eq(SP.lag(d, { x = 204.494, y = -518.473, z = -148 }, ctx({ pts = pts, pre = d, tc = 13556 })), true)
end)
check.run("measured (mp-wisdom-092819, g3.log): Quick Run's start, its step down; a place AHEAD of him (mp-final-093355) is no lag", function()
	local function way(...) local t = {} for i, p in ipairs({ ... }) do t[i] = { x = p[1], y = 0, z = p[2], tc = 100 + p[3] } end return ctx({ pts = t }) end
	check.eq(SP.lag(D, o(5.4, 0), way({ 14.3, 0, -3 }, { 12.0, 0, -2 }, { 0, 0, 0 })), true)
	check.eq(SP.lag(D, o(9.2, 0, 2.2), way({ 24.2, 1.4, -3 }, { 12.0, 1.4, -2 }, { 0, 0, 0 })), true)
	check.eq(SP.lag(D, o(-5.2, 0), way({ 11.4, 0, -2 }, { 5.7, 0, -1 }, { 0, 0, 0 })), false)
end)
