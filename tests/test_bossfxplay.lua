-- core/bossfxplay.lua (plan 5 Task 5): a boss's effect records on one client: when they start, what steers and ends them,
-- which recorded frame shows and where. Made-up element rows in the shape of gen/boss_<name>.lua fx.el.
local check = require("lib.check")
local P = require("kh2sora.core.bossfxplay")
local N = require("kh2sora.core.bossfxnet")
local FX = require("kh2sora.core.fxplay")
local FxBind = require("kh2sora.core.fxbind")
local K = require("kh2sora.core.units").KHCM_PER_UNIT
local OP = N.OP

local EL = {
	[1] = { loop = true, total = 40, tail = 20, bound = true, bone = 120, flags = 0x281, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 1 },
	[2] = { loop = false, total = 120, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 },
	[14] = { loop = true, total = 120, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 }, -- no tail
	[19] = { loop = true, total = 10, tail = 10, bound = true, bone = 96, flags = 0x10AA1, off = { 5, -2.73, 0 }, scale = { 0, 0, 0 }, delay = 1 },
	[36] = { loop = false, total = 60, bound = true, bone = 120, flags = 0x285, off = { 20, 0, 0 }, scale = { 1, 1, 1 }, delay = 1 },
	[37] = { loop = true, total = 180, tail = 40, bound = false, bone = 0, flags = 0, off = { 0, 100, 30 }, scale = { 0.5, 0.5, 0.5 }, delay = 0 },
	[71] = { loop = false, total = 120, bound = true, bone = 0x4000, flags = 3, off = { 0, -50, 100 }, scale = { 1, 1, 1 }, delay = 1 },
}
local function rec(op, handle, t, f)
	local r = { op = OP[op], handle = handle, t = t }
	for k, v in pairs(f or {}) do r[k] = v end
	return r
end
local function run(q, t, freeze) -- as the glue
	for _, r in ipairs(P.due(q, t)) do P.step(q, r, EL, freeze) end
	P.sweep(q, t, freeze)
end
local function begin(op, id, t, f)
	local q = P.new()
	f = f or {}
	f.id = id
	P.push(q, rec(op, 7, t or 50, f))
	run(q, t or 50)
	return q, P.map(q, 7)
end
-- a recorded vertex v (as the pack holds it) through the place P gives and core/fxplay.lua
local function vertex(inst, ring, v)
	local pos, basis, scale = P.place(inst, ring)
	local buf = {}
	FX.build_batch(buf, { verts = { v[1], v[2], v[3], 0, 0, 0, 0, 1, 1, 1, 1 } }, pos, 0, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, false, 1, scale, basis)
	return buf[1], buf[2], buf[3]
end
local function at(inst, ring, v, x, y, z, msg)
	local a, b, c = vertex(inst, ring, v)
	check.near(a, x, 1e-6, msg .. " x"); check.near(b, y, 1e-6, msg .. " y"); check.near(c, z, 1e-6, msg .. " z")
end
local RING = { x = 1000, y = 2000, z = 10 }

check.run("a start stamped t=50.0 fires when the drawn time reaches 50.0, not before", function()
	local q = P.new()
	P.push(q, rec("bind", 1, 50.0, { id = 1 }))
	check.eq(#P.due(q, 49.999), 0); check.eq(#q.recs, 1)
	local d = P.due(q, 50.0)
	check.eq(#d, 1); check.eq(d[1].handle, 1); check.eq(#P.due(q, 51), 0, "once")
end)

check.run("D-BOSS-651: the farewell's world is made anew: all from before it goes, what waits too; the cubes and what begins in it stay", function()
	local el = {}; for k, v in pairs(EL) do el[k] = v end
	el[P.ENDING] = { loop = false, total = 180, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 }
	local q = P.new()
	for _, r in ipairs({ rec("bind", 1, 50, { id = 1 }), rec("start_pos", 2, 59.9, { id = 2, x = 0, y = 0, z = 0 }), rec("start_pos", 65534, 59.95, { id = P.ENDING, x = 0, y = 0, z = 0 }), rec("start_pos", 3, 60, { id = 2, x = 0, y = 0, z = 0 }) }) do
		for _, d in ipairs({ r }) do P.step(q, d, el) end
	end
	P.push(q, rec("bind", 4, 59.99, { id = 1 })); P.push(q, rec("start_pos", 65533, 63, { id = P.ENDING, x = 0, y = 0, z = 0 }))
	local one = q.live[1]
	check.eq(P.anew(q, 60), 2); check.eq(one.over, true, "its glass goes too"); check.eq(P.map(q, 1), nil)
	check.eq(#q.live, 2); check.eq(q.live[1].handle, 65534); check.eq(q.live[2].handle, 3)
	check.eq(#q.recs, 1); check.eq(q.recs[1].handle, 65533)
	check.eq(P.anew(q, 60), 0, "again: nothing more")
end)

check.run("records come out in time order; the same time keeps the order they came in", function()
	local q = P.new()
	for _, r in ipairs({ { 3, 2 }, { 1, 1 }, { 2, 1 }, { 4, 3 } }) do P.push(q, rec("kill", r[1], r[2])) end
	local out = {}
	for _, r in ipairs(P.due(q, 2)) do out[#out + 1] = r.handle end
	check.eq(table.concat(out, ","), "1,2,3"); check.eq(#q.recs, 1)
end)

check.run("not a loop: over after its delay + total; loop_end does nothing to it", function()
	local q = begin("bind", 71)
	P.step(q, rec("loop_end", 7, 50.1), EL)
	run(q, 50 + 120 / 60); check.eq(#q.live, 1, "GFR 120 of 1 + 120")
	run(q, 50 + 121 / 60); check.eq(#q.live, 0); check.eq(P.map(q, 7), nil)
end)

check.run("a loop never ends by time; loop_end plays the recorded tail, then it is gone", function()
	local q, inst = begin("bind", 1)
	run(q, 1050); check.eq(P.map(q, 7), inst)
	P.push(q, rec("loop_end_kill", 7, 1050))
	run(q, 1050)
	local tail = { at = 60, frames = 80 }
	local which, f, a = P.picture(inst, 1050, nil, 80, tail)
	check.eq(which, "tail"); check.near(f, 60, 1e-6); check.eq(a, 1)
	which, f = P.picture(inst, 1050 + 10 / 60, nil, 80, tail)
	check.eq(which, "tail"); check.near(f, 70, 1e-6)
	run(q, 1050 + 19 / 60); check.eq(#q.live, 1)
	run(q, 1050 + 20 / 60); check.eq(#q.live, 0)
end)

check.run("a loop that is ended in the frame it starts in runs once from its begin: its own recording, its own length (D-BOSS-507)", function()
	local function at(t_end)
		local q = P.new(); q.born = { [1] = 27 }
		P.push(q, rec("bind", 7, 50, { id = 1 })); P.push(q, rec("loop_end", 7, t_end))
		run(q, t_end)
		return q, P.map(q, 7)
	end
	local q, inst = at(50)
	check.eq(inst.born, 27)
	local which, f, a = P.picture(inst, 50 + 25 / 60, nil, 80, { at = 0, frames = 27 })
	check.eq(which, "tail"); check.near(f, 25, 1e-6); check.eq(a, 1)
	run(q, 50 + 26 / 60); check.eq(#q.live, 1)
	run(q, 50 + 27 / 60); check.eq(#q.live, 0)
	q, inst = at(51); check.eq(inst.born, nil, "it has run a second")
	run(q, 51 + 20 / 60); check.eq(#q.live, 0)
end)

check.run("a loop without a recorded end fades over its tail; without a tail over its total", function()
	local q, inst = begin("bind", 1)
	P.step(q, rec("loop_end", 7, 51), EL)
	local which, _, a = P.picture(inst, 51 + 5 / 60, nil, 80, nil)
	check.eq(which, "main"); check.near(a, 0.75, 1e-6)
	q = begin("start", 14)
	P.step(q, rec("loop_end", 7, 51), EL)
	run(q, 51 + 119 / 60); check.eq(#q.live, 1)
	run(q, 51 + 120 / 60); check.eq(#q.live, 0)
end)

check.run("kill removes it at once; so does a fade of 0", function()
	for _, r in ipairs({ rec("kill", 7, 51), rec("fade", 7, 51, { n = 0, free = true }), rec("fade", 7, 51, { n = -3, free = false }) }) do
		local q = begin("bind", 1)
		local _, what = P.step(q, r, EL)
		check.eq(what, "kill"); check.eq(#q.live, 0); check.eq(P.map(q, 7), nil)
	end
end)

check.run("fade lowers alpha over n GFR from what it is, then it is gone, whatever `free` says", function()
	local q, inst = begin("bind", 1)
	P.step(q, rec("fade", 7, 51, { n = 20, free = false }), EL)
	local function alpha(t) local _, _, a = P.picture(inst, t, nil, 80) return a end
	check.near(alpha(51), 1, 1e-6); check.near(alpha(51 + 10 / 60), 0.5, 1e-6)
	P.step(q, rec("fade", 7, 51 + 10 / 60, { n = 10, free = true }), EL)
	check.near(alpha(51 + 15 / 60), 0.25, 1e-6, "a second fade from there")
	run(q, 51 + 19 / 60); check.eq(#q.live, 1)
	run(q, 51 + 20 / 60); check.eq(#q.live, 0)
end)

check.run("the delay comes before the first picture and is read from the row", function()
	local q, inst = begin("bind", 1)
	check.eq(P.picture(inst, 50, nil, 80), nil, "GFR 0")
	-- the recorder waits the delay out too: a bound element's recorded frame 0 is that empty GFR (DATA: all 109 of them)
	local which, f = P.picture(inst, 50 + 1 / 60, nil, 80)
	check.eq(which, "main"); check.near(f, 1, 1e-6)
	q, inst = begin("start", 2)
	which, f = P.picture(inst, 50, nil, 120)
	check.eq(which, "main"); check.eq(f, 0); check.eq(#q.live, 1)
	inst.row = { loop = false, total = 5, delay = 6 } -- another build's number
	check.eq(P.picture(inst, 50 + 5 / 60, nil, 80), nil)
	which, f = P.picture(inst, 50 + 6 / 60, nil, 80)
	check.eq(which, "main"); check.near(f, 6, 1e-6)
end)

check.run("a loop goes round in its second, steady round without a jump", function()
	local _, inst = begin("bind", 1) -- total 40, delay 1: g, n and the answer counted from the first picture
	local function f(g, n) local _, x = P.picture(inst, 50 + (g + 1) / 60, nil, n + 1) return x - 1 end
	check.near(f(79, 80), 79, 1e-6); check.near(f(80, 80), 40, 1e-6); check.near(f(125, 80), 45, 1e-6)
	check.near(f(99, 100), 99, 1e-6); check.near(f(100, 100), 60, 1e-6, "round 3 starts at 80: frame 99 is place 19, then 20")
	-- as the builder keeps it: 2 x total frames in all, the delay's empty one among them (review of 003171b8)
	inst.row = { loop = true, total = 120, delay = 1, bound = true, flags = 0x281 }
	local function rec_frame(age) local _, x = P.picture(inst, 50 + age / 60, nil, 240) return x end
	check.near(rec_frame(239), 239, 1e-6); check.near(rec_frame(240), 120, 1e-6); check.near(rec_frame(359), 239, 1e-6); check.near(rec_frame(360), 120, 1e-6)
	-- D-BOSS-520: its picture comes again after another time than its total
	local function turned(age, turn) local _, x = P.picture(inst, 50 + age / 60, nil, 240, nil, turn) return x end
	check.near(turned(239, 150), 239, 1e-6); check.near(turned(240, 150), 90, 1e-6); check.near(turned(389, 150), 239, 1e-6); check.near(turned(390, 150), 90, 1e-6)
	inst.row = EL[1]
	check.near(f(30, 25), 5, 1e-6, "a recording shorter than one round: all of it")
	check.near(f(50, 50), 10, 1e-6, "shorter than two: its last 40")
end)

check.run("a start on a handle that is still live drops the old instance first", function()
	local q, a = begin("bind", 1)
	local b, what, old = P.step(q, rec("bind", 7, 52, { id = 71 }), EL)
	check.eq(what, "start"); check.eq(#old, 1); check.eq(old[1], a); check.eq(a.over, true)
	check.eq(#q.live, 1); check.eq(P.map(q, 7), b)
	run(q, 52 + 121 / 60); check.eq(P.map(q, 7), nil)
end)

check.run("over the cap the oldest goes", function()
	local q = P.new(3)
	for h = 1, 5 do P.step(q, rec("bind", h, 50, { id = 1 }), EL) end
	check.eq(#q.live, 3); check.eq(P.map(q, 2), nil); check.eq(P.map(q, 3).handle, 3)
	check.eq(P.new().cap, 64)
	-- one long frame: the loop stays, the one-shots that were over by then make room
	q = P.new(3)
	P.step(q, rec("bind", 1, 50, { id = 1 }), EL)
	for h = 2, 9 do P.step(q, rec("bind", h, 50 + 3 * h, { id = 71 }), EL) end
	check.eq(P.map(q, 1) ~= nil, true); check.eq(P.map(q, 9) ~= nil, true)
end)

check.run("over the cap one already told to end goes before any that runs", function()
	for _, op in ipairs({ "loop_end", "fade" }) do
		local q = P.new(3)
		for h = 1, 3 do P.step(q, rec("bind", h, 50, { id = 1 }), EL) end
		P.step(q, rec(op, 2, 50, { n = 60, free = false }), EL)
		local _, _, old = P.step(q, rec("bind", 4, 50, { id = 1 }), EL)
		check.eq(#old, 1); check.eq(old[1].handle, 2, op); check.eq(old[1].why, "full"); check.eq(P.map(q, 1) ~= nil, true)
	end
end)

check.run("a handle this client does not have, an id its build does not have, se / voice: nothing happens", function()
	local q = begin("bind", 1)
	for _, op in ipairs({ "loop_end", "loop_end_kill", "kill", "fade", "unbind", "set_pos", "set_rot", "set_scale" }) do
		check.eq(P.step(q, rec(op, 99, 51, { n = 5, x = 0, y = 0, z = 0 }), EL), nil, op)
	end
	check.eq(P.step(q, rec("bind", 8, 51, { id = 200 }), EL), nil); check.eq(P.map(q, 8), nil)
	-- handle 0 is the 65,536th effect's, and what se / voice carry
	P.step(q, rec("bind", 0, 51, { id = 1 }), EL)
	check.eq(P.step(q, rec("se", 0, 51, { id = 393084, x = 0, y = 0, z = 0 }), EL), nil)
	check.eq(P.step(q, rec("voice", 0, 51, { cue = 9, prio = 5 }), EL), nil)
	check.eq(P.map(q, 0).id, 1)
	check.eq(#q.live, 2)
end)

check.run("drop_all empties it, the waiting records too", function()
	local q, inst = begin("bind", 1)
	P.push(q, rec("bind", 8, 60, { id = 1 }))
	check.eq(P.drop_all(q), 1); check.eq(inst.over, true); check.eq(#q.live, 0); check.eq(P.map(q, 7), nil); check.eq(#P.due(q, 100), 0)
end)

check.run("a client that drained late does not show what is over by then", function()
	local q = P.new()
	for h = 1, 20 do P.push(q, rec("bind", h, 50 + h / 10, { id = 71 })) end
	P.push(q, rec("bind", 30, 50, { id = 1 }))
	run(q, 100)
	check.eq(#q.live, 1, "only the loop"); check.eq(q.live[1].handle, 30)
end)

check.run("the finish scene's time: frozen to GFR 104 (not the death burst), then normal, a tenth from 126 on (all)", function()
	local q, a = begin("bind", 1)
	check.eq(q.scene, nil)
	local d = P.step(q, rec("death", 8, 51, { id = 1 }), EL)
	check.eq(d.type, 3); check.eq(a.type, 0); check.eq(q.scene, 51, "the death record starts it")
	local function age(inst, g) return P.age(inst, 51 + g / 60, q.scene) end
	check.near(P.age(a, 50.5, q.scene), 30, 1e-6, "before it: as ever")
	for _, c in ipairs({ { 0, 60, 0 }, { 50, 60, 50 }, { 104, 60, 104 }, { 120, 76, 120 }, { 126, 82, 126 }, { 226, 92, 136 }, { 386, 108, 152 }, { 576, 127, 171 } }) do
		check.near(age(a, c[1]), c[2], 1e-6, "his others at " .. c[1]); check.near(age(d, c[1]), c[3], 1e-6, "the burst at " .. c[1])
	end
	local late = P.step(q, rec("bind", 9, 51 + 50 / 60, { id = 1 }), EL)
	check.near(age(late, 126), 22, 1e-6, "started in the freeze"); check.near(age(late, 226), 32, 1e-6)
	P.step(q, rec("death", 10, 60, { id = 1 }), EL); check.eq(q.scene, 51, "one scene")
end)

check.run("a build without element 0: the death record still starts the scene's time", function()
	local q, a = begin("bind", 1)
	check.eq(P.step(q, rec("death", 8, 51, { id = 0 }), EL), nil); check.eq(q.scene, 51)
	check.near(P.age(a, 51 + 104 / 60, q.scene), 60, 1e-6)
end)

check.run("a new motion of its owner ends the tied ones (flags 0x20): 0x80 = loop_end_kill, 0x40 = a fade, neither / not tied: they stay", function()
	local el = { [1] = { loop = true, total = 40, tail = 20, bound = true, bone = 1, flags = 0xA1 },
		[2] = { total = 90, bound = true, bone = 1, flags = 0x65, fade = 10 }, [3] = { total = 90, bound = true, bone = 1, flags = 0x65 },
		[4] = { total = 90, bound = true, bone = 1, flags = 7 }, [5] = { total = 90, bound = true, bone = 1, flags = 0x21 },
		[6] = { total = 90, bound = false, bone = 1, flags = 0x60 } }
	local q = P.new()
	for i = 1, 6 do P.step(q, rec("motion", i, 50, { id = i }), el) end
	local out = {}
	for _, r in ipairs(P.motion_start(q, 50.5)) do
		check.eq(r.t, 50.5)
		out[#out + 1] = r.handle .. ":" .. N.NAME[r.op] .. ":" .. tostring(r.n)
	end
	check.eq(table.concat(out, " "), "1:loop_end_kill:nil 2:fade:10 3:fade:0")
	check.eq(#P.motion_start(q, 51), 0, "once (EXE empties the list)")
end)

check.run("the scene's time is BossFinish.scale's, summed", function()
	local F = require("kh2sora.core.bossfinish")
	local q, a = begin("bind", 1)
	local d = P.step(q, rec("death", 8, 50, { id = 1 }), EL)
	local sa, sd = 0, 0
	for g = 0, 599 do
		sa, sd = sa + F.scale(g), sd + (g < F.FREEZE_END and 1 or F.scale(g))
		check.near(P.age(a, 50 + (g + 1) / 60, q.scene), sa, 1e-6, "GFR " .. g); check.near(P.age(d, 50 + (g + 1) / 60, q.scene), sd, 1e-6, "burst " .. g)
	end
end)

check.run("in the scene a loop_end, a fade and a one-shot's length run on its time", function()
	local q = begin("bind", 1)
	P.step(q, rec("bind", 9, 50, { id = 71 }), EL)
	P.step(q, rec("fade", 7, 51, { n = 20, free = true }), EL)
	P.step(q, rec("death", 8, 51, { id = 1 }), EL)
	run(q, 51 + 104 / 60); check.eq(#q.live, 3, "the freeze ends none")
	run(q, 51 + 123 / 60); check.eq(P.map(q, 7) ~= nil, true, "19 of 20"); run(q, 51 + 124 / 60); check.eq(P.map(q, 7), nil)
	run(q, 51 + 385 / 60); check.eq(P.map(q, 9) ~= nil, true, "60 + 22 + 26 of 121")
	run(q, 51 + 515 / 60); check.eq(P.map(q, 9) ~= nil, true); run(q, 51 + 517 / 60); check.eq(P.map(q, 9), nil)
end)

check.run("a bound element stands on its bone, turned by it, and follows", function()
	local _, inst = begin("bind", 1)
	local b = { x = { x = 0, y = 0, z = 1 }, y = { x = 1, y = 0, z = 0 }, z = { x = 0, y = 1, z = 0 } }
	check.eq(P.place(inst, RING), nil, "nowhere yet")
	P.stand(inst, { x = 5, y = 6, z = 7 }, b)
	at(inst, nil, { K, 2 * K, 3 * K }, 7, 9, 8, "no ring needed")
	check.eq(P.wants_bone(inst, 60), true)
	check.eq(P.step(P.new(), rec("set_pos", 7, 51, { x = 0, y = 0, z = 0 }), EL), nil)
end)

check.run("set_pos / set_rot do nothing on one that follows; after unbind it stays and they do", function()
	local q, inst = begin("bind", 1)
	P.stand(inst, { x = 5, y = 6, z = 7 }, FxBind.root(90))
	check.eq(P.step(q, rec("set_pos", 7, 51, { x = 0, y = 0, z = 0 }), EL), nil)
	check.eq(P.step(q, rec("set_rot", 7, 51, { x = 0, y = 1, z = 0 }), EL), nil)
	P.step(q, rec("unbind", 7, 51), EL)
	check.eq(P.wants_bone(inst, 51), false)
	at(inst, RING, { 0, 0, K }, 5, 7, 7, "where it was")
	P.step(q, rec("set_pos", 7, 51, { x = K, y = 2 * K, z = 3 * K }), EL)
	at(inst, RING, { 0, 0, K }, 1003, 2000, 8, "moved, turned as it was")
end)

check.run("tied at its start only: it stays when the delay has run", function()
	local _, inst = begin("bind", 71)
	check.eq(P.wants_bone(inst, 50), true)
	P.stand(inst, { x = 0, y = 0, z = 0 }, FxBind.root(0))
	check.eq(P.wants_bone(inst, 50.001), true, "before its first picture")
	check.eq(P.wants_bone(inst, 50 + 1 / 60), false)
	-- as the pack holds it the offset is in the vertices: (0, -50, 100) cm = 50 up and, his own +z being his back
	-- (EXE: the third axis of his matrix is -1 x his facing), 100 behind
	at(inst, nil, { 0, 50, -100 }, -100 / K, 0, 50 / K, "yaw 0")
	check.near(inst.origin.x, -100 / K, 1e-9); check.near(inst.origin.z, 50 / K, 1e-9)
end)

check.run("a hitch loses nothing: first seen late it stands where he is then; out of sight it is lost, one that follows is not", function()
	local _, late = begin("bind", 71)
	check.eq(P.wants_bone(late, 51.5), true)
	P.stand(late, { x = 3, y = 0, z = 0 }, FxBind.root(0))
	check.eq(P.wants_bone(late, 51.5), false); check.eq(P.place(late, nil) ~= nil, true)
	local q, gone = begin("bind", 71)
	P.step(q, rec("bind", 8, 50, { id = 1 }), EL)
	local lost = P.unseen(q)
	check.eq(#lost, 1); check.eq(lost[1], gone); check.eq(P.wants_bone(gone, 50), false); check.eq(P.place(gone, RING), nil)
	check.eq(P.wants_bone(P.map(q, 8), 60), true); check.eq(#P.unseen(q), 0, "told once")
	q, late = begin("bind", 71)
	P.stand(late, { x = 0, y = 0, z = 0 }, FxBind.root(0)); check.eq(#P.unseen(q), 0, "it stood already")
end)

check.run("set_pos / set_rot on a start-only effect: the time decides, not whether this client had stood it yet", function()
	local out = {}
	for c = 1, 2 do
		local q, inst = begin("bind", 71)
		if c == 1 then P.stand(inst, { x = 0, y = 0, z = 0 }, FxBind.root(0)) end
		check.eq(P.step(q, rec("set_pos", 7, 50, { x = 9, y = 9, z = 9 }), EL), nil, "in its delay it still follows")
		P.step(q, rec("set_pos", 7, 50.5, { x = K, y = 0, z = 0 }), EL)
		P.step(q, rec("set_rot", 7, 50.5, { x = 0, y = 1, z = 0 }), EL)
		if P.wants_bone(inst, 50.5) then P.stand(inst, { x = 0, y = 0, z = 0 }, FxBind.root(0)) end
		out[c] = string.format("%.6f %.6f %.6f", vertex(inst, RING, { 1, 2, 3 }))
	end
	check.eq(out[1], out[2])
end)

check.run("unbind before it stood anywhere: it stands once, then stays", function()
	local q, inst = begin("bind", 1)
	P.step(q, rec("unbind", 7, 50), EL)
	check.eq(P.wants_bone(inst, 50), true)
	P.stand(inst, { x = 5, y = 0, z = 0 }, FxBind.root(0))
	check.eq(P.wants_bone(inst, 51), false); at(inst, nil, { 0, 0, K }, 6, 0, 0, "there")
end)

check.run("start and limit have no owner (EXE): a tied row stands in the room", function()
	for _, op in ipairs({ "start", "limit" }) do
		local _, inst = begin(op, 71)
		check.eq(P.wants_bone(inst, 50), false, op)
		at(inst, RING, { 0, 50, -100 }, 1000 + 100 / K, 2000, 10 + 50 / K, op)
	end
	for _, op in ipairs({ "bind", "motion", "death" }) do
		local _, inst = begin(op, 1)
		check.eq(P.wants_bone(inst, 50), true, op)
	end
end)

check.run("flags bit 2: the bone lays out the offset, the turn is the world's", function()
	local _, inst = begin("bind", 36)
	P.stand(inst, { x = 10, y = 0, z = 0 }, FxBind.root(90)) -- his +x (left) at yaw 90 = GMod -x
	at(inst, nil, { -20, 0, 0 }, 10 - 20 / K, 0, 0, "the effect's origin: 20 cm along the bone's x")
	at(inst, nil, { -20, 0, K }, 11 - 20 / K, 0, 0, "and its +z is the world's")
end)

check.run("an unbound one is a point of boss space: the ring's centre + (z, -x, -y)", function()
	local _, inst = begin("start_pos", 2, 50, { x = 10 * K, y = -3 * K, z = 20 * K })
	check.eq(P.place(inst, nil), nil, "no ring, no place")
	at(inst, RING, { 0, 0, 0 }, 1020, 1990, 13, "start_pos")
	at(inst, RING, { K, K, K }, 1021, 1991, 14, "its vertices")
	local q, plain = begin("start", 2)
	at(plain, RING, { 0, 0, 0 }, 1000, 2000, 10, "start: its own offset in the room")
	P.step(q, rec("set_pos", 7, 50, { x = K, y = 0, z = 0 }), EL)
	at(plain, RING, { 0, 0, 0 }, 1000, 1999, 10, "set_pos")
end)

check.run("a new place replaces the recorded offset, a new scale the recorded scale", function()
	local q, inst = begin("start", 37) -- off (0, 100, 30) scale 0.5: a point 1 K along the effect's z is at z 30 + K / 2
	at(inst, RING, { 0, -100, 30 }, 1000 + 30 / K, 2000, 10 - 100 / K, "as recorded")
	P.step(q, rec("set_pos", 7, 50, { x = 0, y = 0, z = 5 * K }), EL)
	at(inst, RING, { 0, -100, 30 + K / 2 }, 1005.5, 2000, 10, "the offset is gone")
	P.step(q, rec("set_scale", 7, 50, { x = 2, y = 2, z = 2 }), EL)
	at(inst, RING, { 0, -100, 30 + K / 2 }, 1007, 2000, 10, "scale 2 in place of 0.5")
	P.step(q, rec("set_scale", 7, 50, { x = 0.5, y = 0.5, z = 4 }), EL)
	at(inst, RING, { -K, -100, 30 + K / 2 }, 1009, 1999, 10, "stretched along its z only")
end)

check.run("set_rot turns its +z along the direction the script gave", function()
	for _, d in ipairs({ { 1, 0, 0 }, { 0, -1, 0 }, { 0.6, 0, -0.8 }, { 0.48, 0.6, 0.64 } }) do
		local x, y, z = d[1], d[2], d[3]
		for _, op in ipairs({ "start", "start_pos" }) do
			local id = op == "start" and 2 or 1 -- 1: a bound element's recording (x, -y, -z) on a start_pos
			local q, inst = begin(op, id, 50, { x = 0, y = 0, z = 0 })
			P.step(q, rec("set_rot", 7, 50, { x = math.atan2(-y, math.sqrt(x * x + z * z)), y = math.atan2(x, z), z = 0 }), EL)
			at(inst, RING, { 0, 0, id == 2 and K or -K }, 1000 + z, 2000 - x, 10 - y, op .. " " .. x .. "," .. y .. "," .. z)
		end
	end
end)

check.run("set_color stays on it, also on one that follows; one it no longer has: nothing", function()
	for _, how in ipairs({ "bind", "start" }) do
		local q, inst = begin(how, 1)
		check.eq(select(2, P.step(q, rec("set_color", 7, 50, { x = 1, y = 0.5, z = 0, w = 0.25 }), EL)), "set")
		check.eq(table.concat(inst.color, " "), "1 0.5 0 0.25")
		check.eq(P.step(q, rec("set_color", 99, 50, { x = 1, y = 1, z = 1, w = 1 }), EL), nil)
	end
end)

check.run("the ribbons' scale {0, 0, 0} is not multiplied in, nor is their offset one of place", function()
	local q, inst = begin("bind", 19)
	P.stand(inst, { x = 1, y = 2, z = 3 }, FxBind.root(0))
	at(inst, nil, { K, K, K }, 2, 3, 4, "as recorded")
	P.step(q, rec("set_scale", 7, 50, { x = 2, y = 2, z = 2 }), EL)
	at(inst, nil, { K, K, K }, 2, 3, 4, "set_scale does not size it either")
end)

-- a ribbon's row as gen/fxdrive.lua boss.<name>.ribbon has it (made-up numbers)
local BAND = { tex = "fx7", blend = 0, color = { 250, 240, 230 }, tail = { { 200, 0, 0 }, { 100, 0, 0 } }, samples = 4, segs = 8,
	a = { bone = 96, x = -K, y = 0, z = 0 }, b = { bone = 96, x = -5 * K, y = 2 * K, z = K } }

check.run("ribbon_look: nothing in the delay, its colour, then the tail's colours a KH2 step (2 GFR) each, then nothing; a fade", function()
	local q, inst = begin("bind", 19)
	local function look(t) local c, a = P.ribbon_look(inst, t, nil, BAND) return c and c[1], a end
	check.eq(look(50), nil); check.eq(look(50 + 1 / 60), 250); check.eq(look(90), 250)
	P.step(q, rec("loop_end_kill", 7, 90), EL)
	for i, want in ipairs({ 250, 200, 200, 100, 100 }) do check.eq(look(90 + (i - 1) / 60), want, "GFR " .. (i - 1)) end
	check.eq(look(90 + 5 / 60), nil)
	q, inst = begin("bind", 19)
	P.step(q, rec("fade", 7, 51, { n = 10, free = true }), EL)
	local _, a = look(51 + 5 / 60); check.near(a, 0.5, 1e-6)
end)

check.run("ribbon_look: a row with a look: colour and strength by its age; a tail's strength its own; the effect's fade on top", function()
	local band = { color = { 9, 9, 9 }, look = { { 1, 10, 20, 30, 510 }, { 11, 40, 50, 60, 102 }, { 21, 40, 50, 60, 0 } }, tail = { { 200, 0, 0, 51 } } }
	local q, inst = begin("bind", 19)
	local function look(g) local c, a = P.ribbon_look(inst, 50 + g / 60, nil, band) return c and c[1], c and c[3], a end
	local function is(g, c, b, a) local x, y, z = look(g) check.eq(x, c, "GFR " .. g); check.eq(y, b); check.near(z, a, 1e-6) end
	is(1, 10, 30, 2); is(10.9, 10, 30, 2); is(11, 40, 60, 0.4); is(21, 40, 60, 0); is(500, 40, 60, 0)
	local c1, c2 = P.ribbon_look(inst, 50 + 5 / 60, nil, band), P.ribbon_look(inst, 50 + 6 / 60, nil, band)
	check.eq(rawequal(c1, c2), true, "no new table for a frame")
	P.step(q, rec("fade", 7, 50 + 5 / 60, { n = 10, free = true }), EL); is(10, 10, 30, 1)
	q, inst = begin("bind", 19)
	P.step(q, rec("loop_end_kill", 7, 50 + 5 / 60), EL)
	is(5, 10, 30, 2); is(6, 200, 0, 0.2); is(7, 200, 0, 0.2); check.eq(look(8), nil)
end)

check.run("bind_other on an unknown one is drawn nowhere, its handle still steers", function()
	local q, inst = begin("bind_other", 71, 50, { ent = 0 })
	check.eq(inst.nobody, true); check.eq(P.wants_bone(inst, 50), false); check.eq(P.place(inst, RING), nil)
	local _, what = P.step(q, rec("kill", 7, 51), EL)
	check.eq(what, "kill")
	local _, known = begin("bind_other", 71, 50, { ent = 3 })
	check.eq(known.other, 3); check.eq(P.wants_bone(known, 50), true)
end)

check.run("4 clients taking the same messages in their own frames end with the same (handle, id) set", function()
	local msgs, seed = {}, 7
	local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
	local ids = { 1, 2, 14, 19, 71 }
	for i = 1, 400 do
		local t, op = 50 + i / 30, rnd(10)
		if op < 5 then msgs[i] = rec("bind", rnd(40), t, { id = ids[rnd(5) + 1] })
		elseif op < 7 then msgs[i] = rec("loop_end", rnd(40), t)
		elseif op < 8 then msgs[i] = rec("fade", rnd(40), t, { n = rnd(30), free = true })
		elseif op < 9 then msgs[i] = rec("kill", rnd(40), t)
		else msgs[i] = rec("unbind", rnd(40), t) end
	end
	local last = 50 + 400 / 30
	local sets = {}
	for c, hz in ipairs({ 20, 60, 144, 0.1 }) do
		local q, n = P.new(), 1
		local t = 50
		while t < last do
			t = math.min(last, t + 1 / hz)
			while msgs[n] and msgs[n].t <= t + 0.1 do P.push(q, msgs[n]) n = n + 1 end -- (the message is there before its time)
			run(q, t)
		end
		local s = {}
		for _, inst in ipairs(q.live) do s[#s + 1] = inst.handle .. ":" .. inst.id end
		table.sort(s)
		sets[c] = table.concat(s, " ")
	end
	check.eq(#sets[1] > 0, true)
	for c = 2, 4 do check.eq(sets[c], sets[1], "client " .. c) end
end)

-- D-BOSS-46: what a struck fighter shows
check.run("D-BOSS-83: he has beaten the last one: his effects go on at KH2's slow speed from the blow on", function()
	local q = P.new()
	P.push(q, rec("start", 1, 9.5, { id = 2 }))
	run(q, 9.6)
	P.slow(q, 10); P.slow(q, 10.5)
	local inst = q.live[1]
	check.near(P.age(inst, 10, q.scene), 30, 1e-6); check.near(P.age(inst, 10 + 8 / 60, q.scene), 38, 1e-6, "the first times are the true ones")
	check.near(P.age(inst, 10 + 108 / 60, q.scene), 48, 1e-6)
	P.push(q, rec("start", 2, 10 + 58 / 60, { id = 2 }))
	run(q, 11)
	check.near(P.age(q.live[2], 10 + 158 / 60, q.scene), 10, 1e-6, "one that begins in it")
	run(q, 14.2); check.eq(#q.live, 2, "120 GFR long: still there")
end)

check.run("a hit: free at the place it was given, turned as told, over after its own time; without a place not drawn", function()
	local q, i = begin("hit", 2, 50, { ent = 9, x = 10, y = 0, z = 40, yaw = 64 })
	check.eq(i.on, 9); check.eq(P.place(i, RING), nil, "nobody has said where he is")
	check.eq(P.wants_bone(i, 50, nil), false)
	P.hit_at(i, { x = 100, y = 200, z = 5 })
	at(i, nil, { 0, 0, 0 }, 110, 200, 45, "from his feet; needs no ring")
	at(i, nil, { 0, 0, K }, 110, 201, 45, "forward = yaw 90")
	check.eq((P.picture(i, 50.5, nil, 121)), "main"); run(q, 52.1); check.eq(#q.live, 0)
end)

-- Data Axel plan Task 15: the fire columns at the wall come for every fighter (Task 11); each viewer has the nearest three of a round drawn
local FEW = { [47] = 3 }
local COL = { [47] = { loop = false, total = 140, bound = false, bone = 0, flags = 0, off = { 0, -1, 0 }, scale = { 1, 1, 1 }, delay = 0 },
	[11] = { loop = true, total = 120, tail = 90, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 },
	[17] = { loop = false, total = 184, bound = true, bone = 0x4000, flags = 0x243, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 1 },
	[5] = { loop = false, total = 90, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 },
	[6] = { loop = false, total = 100, bound = true, bone = 0x4001, flags = 0x241, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 1 } }
local function column(q, h, t, deg) -- as his script does it: started, then put in its place
	P.step(q, rec("start", h, t, { id = 47 }), COL)
	P.step(q, rec("set_pos", h, t, { x = 670 * math.sin(math.rad(deg)), y = 0, z = 670 * math.cos(math.rad(deg)) }), COL)
end
local function shown(q, id) local t = {}; for _, i in ipairs(q.live) do if i.id == (id or 47) then t[#t + 1] = i.handle end end table.sort(t) return table.concat(t, " ") end

check.run("columns: of eight in one frame the nearest three to this viewer, each viewer his own; fewer than four: all", function()
	for me = 0, 7 do
		local q = P.new(64, FEW)
		for i = 0, 7 do column(q, i + 1, 50, i * 45) end
		P.few(q, 600 * math.sin(math.rad(me * 45 + 5)), 600 * math.cos(math.rad(me * 45 + 5)))
		local want = { (me - 1) % 8 + 1, me + 1, (me + 1) % 8 + 1 }; table.sort(want)
		check.eq(shown(q), table.concat(want, " "), "viewer " .. me)
		check.eq(#P.few(q, 0, 0), 0, "asked once")
	end
	local q = P.new(64, FEW)
	for i = 1, 3 do column(q, i, 50, i * 90) end
	P.few(q, 0, 0); check.eq(shown(q), "1 2 3")
	-- a record for one that is not drawn: nothing, no error
	q = P.new(64, FEW)
	for i = 0, 7 do column(q, i + 1, 50, i * 45) end
	P.few(q, 0, 600); check.eq(P.map(q, 5), nil); check.eq(P.step(q, rec("fade", 5, 51, { n = 5 }), COL), nil)
	-- nobody has the list (Roxas): nothing is asked, nothing goes
	q = P.new(64); for i = 0, 7 do column(q, i + 1, 50, i * 45) end
	check.eq(#P.few(q, 0, 0), 0); check.eq(#q.live, 8)
end)

check.run("columns: fighters whose rounds do not start together: the nearest three fighters' all the time; what has begun stays to its end", function()
	local q, n, mine, most = P.new(64, FEW), 0, 0, 0
	for g = 0, 600 do -- each fighter's own column every 30 GFR, 4 GFR after his neighbour's; the viewer stands at fighter 0, from GFR 300 on at 4
		local t = 50 + g / 60
		P.sweep(q, t)
		local before = shown(q)
		for i = 0, 7 do
			if (g - 4 * i) % 30 == 0 and g >= 4 * i then n = n + 1; column(q, n, t, i * 45); P.map(q, n).who = i end
		end
		local a = math.rad(g < 300 and 1 or 181)
		P.few(q, 600 * math.sin(a), 600 * math.cos(a))
		for h in before:gmatch("%d+") do check.eq(P.map(q, tonumber(h)) ~= nil, true, "begun: stays") end
		most = math.max(most, #q.live)
		if g > 60 and g % 30 == 29 then
			for _, inst in ipairs(q.live) do
				if t - inst.t0 < 29.5 / 60 then
					local d = (inst.who - (g < 300 and 0 or 4)) % 8; mine = mine + 1
					check.eq(d <= 1 or d == 7, true, "frame " .. g .. ": fighter " .. inst.who)
				end
			end
		end
	end
	check.eq(mine >= 3 * 17, true, mine); check.eq(most <= 20, true, most)
end)

check.run("over the cap: columns go first, then what hits show; the floor never, his own dive and storm only with nothing else left", function()
	local q = P.new(12, FEW, { [11] = true })
	P.step(q, rec("start", 1, 50, { id = 11 }), COL)
	for h = 2, 4 do P.step(q, rec("motion", h, 50, { id = 17 }), COL) end
	for h = 0, 2 do column(q, 10 + h, 50, h * 90) end
	P.few(q, 0, 0); check.eq(#q.live, 7)
	for h = 1, 20 do P.step(q, rec("hit", -h, 50 + h / 60, { id = 5, ent = 1, x = 0, y = 0, z = 0, yaw = 0 }), COL) end
	check.eq(#q.live, 12); check.eq(shown(q), ""); check.eq(shown(q, 11), "1"); check.eq(shown(q, 17), "2 3 4"); check.eq(shown(q, 5), "-20 -19 -18 -17 -16 -15 -14 -13", "the newest hits")
	-- eight new columns at a full list: the near ones come in, and are chosen before anything goes for them
	for i = 0, 7 do column(q, 30 + i, 50.5, i * 45) end
	P.few(q, 0, 600); check.eq(#q.live, 12); check.eq(shown(q, 11), "1"); check.eq(shown(q, 17), "2 3 4")
	-- nothing but the floor and his own: the oldest of his own, not the floor
	q = P.new(4, FEW, { [11] = true }); P.step(q, rec("start", 1, 50, { id = 11 }), COL)
	for h = 2, 9 do P.step(q, rec("motion", h, 50, { id = 17 }), COL) end
	check.eq(shown(q, 11), "1"); check.eq(shown(q, 17), "7 8 9")
end)

check.run("a struck fighter's body burns: one fire a fighter, a new hit starts it anew (EXE: the earlier one goes at once); left when he goes", function()
	local q = P.new(64, FEW)
	local function burn(ent, t) return select(3, P.step(q, { op = OP.bind_other, handle = -200 - ent, id = 6, ent = ent, t = t, burn = true }, COL)) end
	burn(1, 50); burn(2, 50)
	local old = burn(1, 50.5); check.eq(#old, 1); check.eq(old[1].why, "reused"); check.eq(#q.live, 2); check.eq(P.map(q, -201).t0, 50.5)
	P.step(q, rec("motion", 9, 50, { id = 17 }), COL)
	P.push(q, { op = OP.bind_other, handle = -203, id = 6, ent = 3, t = 51, burn = true }); P.push(q, rec("bind_other", 10, 51, { id = 6, ent = 3 }))
	local l = P.hits_left(q); check.eq(#l.live, 2); check.eq(#l.recs, 1); check.eq(l.recs[1].handle, -203); check.eq(#q.live, 1)
end)

check.run("a beaten enemy's shards and heart (its element 2) play to their end where they were, without it; a boss's element 2 and an enemy's others go with him", function()
	local el = { [2] = { bound = true, bone = 0x4000, flags = 1, delay = 1, total = 90, off = { 0, 0, 0 } }, [7] = { bound = true, bone = 0x4000, flags = 1, delay = 1, total = 90, off = { 0, 0, 0 } } }
	local function made()
		local q = P.new(64)
		P.step(q, rec("bind", 1, 50, { id = 2 }), el); P.step(q, rec("bind", 2, 50, { id = 7 }), el)
		P.stand(P.map(q, 1), { x = 5, y = 6, z = 7 }, FxBind.root(0))
		return q
	end
	check.eq(P.hits_left(made()), nil, "a boss")
	local l = P.hits_left(made(), true)
	check.eq(#l.live, 1); local i = l.live[1]; check.eq(i.id, 2); check.eq(P.wants_bone(i, 50.6), false, "nobody's bone is asked for")
	local p = P.place(i); check.near(p.x, 5, 1e-6); check.near(p.z, 7, 1e-6)
	P.sweep(l, 51.4); check.eq(#l.live, 1, "84 GFR old"); P.sweep(l, 51.6); check.eq(#l.live, 0, "96: over")
	local q = P.new(64); P.step(q, rec("bind", 1, 50, { id = 2 }), el)
	i = P.hits_left(q, true).live[1]; check.eq(P.wants_bone(i, 50.6), false); check.eq(P.place(i), nil, "never seen: nowhere")
end)

-- Opt-in: a build's lua/kh2sora/gen/boss_axel.lua (never git). His own script, all his starts and what his hits show (Task 14's elements)
local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL then print("SKIP his real script's effects: KH2SORA_AXEL_GEN is not set") return end
check.run("REAL: 1, 4 and 8 fighters, at the wall and all over: the cap never takes anything of his own but columns and hits; the floor burns on", function()
	local Sim, BossGen, BossHits, BossObj = require("lib.axel_sim"), require("kh2sora.core.bossgen"), require("kh2sora.core.bosshits"), require("kh2sora.core.bossobj")
	local def = assert(BossGen.def("axel", dofile(REAL)))
	local HIT, el = { [1] = 3, [2] = 5, [3] = 46 }, def.fx.el
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, r in ipairs({ 600, 400, false }) do
			local lost, most, cols, seen, far, hn = {}, 0, 0, 0, 0, 0
			for seed = 1, 3 do
				local function at(_, id) local a = 2 * math.pi * (id - 1) / n return r * math.sin(a), r * math.cos(a) end
				local s = Sim.new(def, { n = n, seed = seed, attack = r and function() return false end or nil, goal = r and at or nil, press = { [444] = true, [490] = true, [443] = true } })
				local q, hits, meet = P.new(P.CAP, BossGen.FEW.axel, { [11] = true, [12] = true }), {}, s.meet
				s.meet = function(self, h) hits[#hits + 1] = h return meet(self, h) end
				local function put(rec_) local _, _, old = P.step(q, rec_, el); for _, o in ipairs(old or {}) do if o.why == "full" then lost[o.id] = (lost[o.id] or 0) + 1 end end end
				for f = 1, 3000 do
					hits = {}
					if s:step() ~= "on" then break end
					local t = f / 60
					for _, e in ipairs(s.events) do
						local x = N.record(e, t, BossObj.FX0, function() return 0 end)
						if x then if x.op == OP.start and x.id == 47 then cols = cols + 1 end put(x) end
					end
					for _, h in ipairs(hits) do
						local e = (BossHits.row(def.tables.atkp, h.row, h.sub) or {}).effect or 0
						hn = hn + 1
						if e >= 2 and e <= 4 then put({ op = OP.bind_other, handle = -100000 - h.id, id = 6, ent = h.id, t = t, burn = true }) end
						if HIT[e] then put(rec("hit", -hn, t, { id = HIT[e], ent = h.id, x = 0, y = 0, z = 0, yaw = 0 })) end
					end
					for _, o in ipairs(P.few(q, s.who[1].x, s.who[1].z)) do if o.why == "full" then lost[o.id] = (lost[o.id] or 0) + 1 else far = far + 1 end end
					P.sweep(q, t)
					most = math.max(most, #q.live); seen = math.max(seen, #(shown(q):gsub("%d+", "x"):gsub(" ", "")))
				end
			end
			local l = {}
			for id, c in pairs(lost) do l[#l + 1] = id .. " x" .. c; check.eq(id == 47 or id == 3 or id == 5 or id == 46, true, n .. " fighters lost element " .. id) end
			print(("REAL %d fighters at %s: at most %d effects, %d columns; %d columns started, %d not drawn; dropped for room: %s"):format(n, tostring(r or "him"), most, seen, cols, far, table.concat(l, ", ")))
			check.eq(seen <= 24, true, "columns drawn at once: " .. seen) -- (five rounds live at once, and who was hit falls out of step)
			if n == 1 then check.eq(far, 0, "one fighter: all of his") end
		end
	end
end)
