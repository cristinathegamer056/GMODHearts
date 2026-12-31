-- core/gesture.lua: the list, who may, the frames of every kind of motion, the step round Loco.step, the packed number, the press. Glue: test_gesture_move.lua, test_gesture_anim.lua
local check = require("lib.check")
local Gesture = require("kh2sora.core.gesture")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local PH = require("kh2sora.core.presshold")
local gen = Gesture.check(require("lib.gesture_fix").gen())
local FREE = { on = true, build = true, sora = true, alive = true }
local function with(k, v) local s = {} for a, b in pairs(FREE) do s[a] = b end s[k] = v return s end

check.run("the twelve of the plan, in its order, each with a name and one of three groups", function()
	local ids, groups = {}, {}
	for i, r in ipairs(Gesture.LIST) do ids[i] = r.id groups[r.group] = true check.eq(type(r.name), "string") check.eq(Gesture.number(r.id), i) end
	check.eq(table.concat(ids, " "), "wave hi cheer victory relax arms think shrug look breath crouch sit")
	check.eq(groups["Greetings"] and groups["Feelings"] and groups["Sit and rest"], true)
	local n = 0 for _ in pairs(groups) do n = n + 1 end check.eq(n, 3)
	check.eq(Gesture.number("dance"), nil)
end)

check.run("who may: every rule by itself says no with its own word", function()
	check.eq(Gesture.can(FREE), true)
	for k, why in pairs({ on = "off", build = "nobuild", sora = "sora", alive = "dead" }) do
		local ok, w = Gesture.can(with(k, false)) check.eq(ok, false, k) check.eq(w, why)
	end
	for _, k in ipairs({ "seat", "held", "form", "duel", "fight", "board", "tram", "ladder", "water", "fly", "air", "hit", "move", "busy" }) do
		local ok, w = Gesture.can(with(k, true)) check.eq(ok, false, k) check.eq(w, k)
		check.eq(Gesture.can(with(k, false)), true, k)
	end
	check.eq(select(2, Gesture.can({})), "off")
end)

check.run("which frame plays: once through, two parts, held, a loop, in + loop + out", function()
	local function at(id, t, out) local g = Gesture.start(id, 100) if out then g = Gesture.leave(g, 100, gen) end local s, f, o = Gesture.at(g, 100 + t, gen) return s, f, o end
	local function is(id, t, seq, f, o, out) local a, b, c = at(id, t, out) check.eq(a, seq, id .. t) check.near(b, f, 1e-9, id .. t) check.eq(c, o, id .. t) end
	is("wave", 0, "gs_wave", 0, false) is("wave", 59.5, "gs_wave", 59.5, false) is("wave", 60, "gs_wave", 60, true) is("wave", -3, "gs_wave", 0, false)
	is("think", 29, "gs_think_in", 29, false) is("think", 30, "gs_think_loop", 0, false) is("think", 80, "gs_think_loop", 50, true)
	is("look", 41, "gs_look", 40, false) is("look", 9000, "gs_look", 40, false)
	is("cheer", 99, "gs_cheer", 99, false) is("cheer", 100, "gs_cheer", 40, false) is("cheer", 165, "gs_cheer", 45, false)
	is("crouch", 20, "gs_crouch_loop", 0, false) is("crouch", 20 + 3005, "gs_crouch_loop", 5, false)
	is("crouch", 3, "gs_crouch_out", 3, false, true) is("crouch", 24, "gs_crouch_out", 24, true, true)
	is("sit", 1e6, "gs_sit", 1e6 % 90, false)
	check.eq(Gesture.leave(Gesture.start("sit", 0), 5, gen), nil, "no way out: over at once")
	local s, f, o = Gesture.at(Gesture.start("hi", 0), 5, gen) check.eq(s, nil, "not in the build") check.eq(f, 0) check.eq(o, false)
	check.eq((Gesture.at(Gesture.start("hi", 0), 5, nil)), nil)
	check.eq(select(5, Gesture.at(Gesture.start("crouch", 0), 5, gen)), 8) check.eq(select(5, Gesture.at(Gesture.start("crouch", 0), 25, gen)), 0, "its parts fit each other")
	check.eq(Gesture.variant("gs_a", 0), "gs_a") check.eq(Gesture.variant("gs_a", 8), "gs_a_b8") check.eq(Gesture.variant("gs_a", 16), "gs_a_b16")
end)

check.run("he stands still in the last pose (the convert writes loop = len - 1): nothing trembles between two whole frames", function()
	local g = Gesture.check({ look = { parts = { { seq = "gs_look", len = 40, loop = 39 } }, blend_in = 8, blend_out = 16 }, think = { parts = { { seq = "a", len = 20, loop = false }, { seq = "b", len = 30, loop = 29 } }, blend_in = 8, blend_out = 16 } })
	for _, c in ipairs({ { "look", 0, 40 }, { "think", 20, 30 } }) do
		local last = 0
		for i = 0, 4000 do
			local s, f, o = Gesture.at(Gesture.start(c[1], 0), c[2] + i * 0.4, g) check.eq(o, false)
			check.eq(f >= last, true, c[1] .. i) last = f
		end
		check.eq(last, c[3])
	end
end)

check.run("a broken row is no row", function()
	local t = Gesture.check({ wave = { parts = {} }, hi = 3, sit = { parts = { { seq = "a", len = 0, loop = 0 } } }, look = { parts = { { seq = "a", len = 5, loop = true } } }, dance = gen.wave, cheer = gen.cheer })
	local n = 0 for k in pairs(t) do n = n + 1 check.eq(k, "cheer") end check.eq(n, 1)
	check.eq(next(Gesture.check(nil)), nil)
end)

local NEUTRAL = { mag = 0, dir = 0 }
local W = { on_ground = true, got_dz = 0, req_dz = 0 }
local function step(s, o, w) local i = { stick = NEUTRAL, cam_yaw = 0, kh2clock = true, gesture = { gen = gen } } for k, v in pairs(o or {}) do i[k] = v end return Loco.step(s, i, w or W) end
local function begin(id) local s = Loco.new(0) for _ = 1, 5 do step(s) end step(s, { gesture = { ask = Gesture.number(id), gen = gen } }) check.eq(s.gest, Gesture.number(id), id) check.eq(s.ev.gesture_on, id) check.eq(s.gfr, 0) return s end

check.run("he plays it to its end and stands; a loop goes on; the clock is the motion's", function()
	local s = begin("wave")
	local seq0, n = s.mseq, 0
	while s.gest do n = n + 1 step(s) check.eq(s.mode, "idle") check.eq(s.vel.x, 0) assert(n < 100) if s.gest then check.eq(s.gfr, 2 * n + 1) check.eq(s.mseq, seq0) end end
	check.eq(n, 30) check.eq(s.ev.gesture_off, "end") check.eq(s.gfr, 0, "the standing begins") check.eq(s.mseq, seq0 + 1)
	s = begin("sit") for _ = 1, 20000 do step(s) end check.eq(s.gest ~= nil, true) check.eq(s.gfr, 40001)
end)

local flat, ahead = {}, {}
for g = 0, 52 do flat[g], ahead[g] = 0, g * 8 end
Loco.set_root({ roll = { z = ahead, x = flat, y = flat } }) -- (the roll needs a root track: made up)
check.run("each thing he does ends it in the same step, and that thing happens as if he had stood", function()
	for _, c in ipairs({ { "run", { stick = require("kh2sora.core.stick").read(0, 1) }, "run" }, { "jump", { jump_pressed = true, jump_down = true }, "jump" }, { "roll", { roll_pressed = true, roll_level = 1, stick = require("kh2sora.core.stick").read(0, 1) }, "roll" },
		{ "guard", { roll_pressed = true, guard_on = true }, "guard" }, { "hit", { hit = { react = 3, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } } }, "flinch" }, { "push", { hit = { react = 1, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } } }, nil },
		{ "item", { item = 1 }, "item" }, { "attack without a swing", { attack_pressed = true }, "idle" } }) do
		for _, id in ipairs({ "wave", "sit" }) do
			local s, plain = begin(id), Loco.new(0)
			for _ = 1, 10 do step(s) step(plain, { gesture = false }) end
			step(s, c[2]) local o = { gesture = false } for k, v in pairs(c[2]) do o[k] = v end step(plain, o)
			check.eq(s.gest, nil, c[1]) check.eq(s.gest_out, nil) check.eq(s.mode, plain.mode, c[1]) if c[3] then check.eq(s.mode, c[3], c[1]) end
			check.eq(s.vel.x, plain.vel.x) check.eq(s.vel.z, plain.vel.z) check.eq(s.takeoff, plain.takeoff)
			check.eq(s.ev.gesture_off, c[2].hit and "hit" or "input", c[1])
		end
	end
	local s = begin("sit") step(s, nil, { on_ground = false, got_dz = 0, req_dz = 0 }) check.eq(s.gest, nil) check.eq(s.mode, "fall", "the floor is gone")
	s = begin("sit") step(s, { gesture = { why = "duel", gen = gen } }) check.eq(s.gest, nil) check.eq(s.ev.gesture_off, "duel")
	s = begin("sit") step(s, { gesture = { ask = Gesture.CUT, gen = gen } }) check.eq(s.gest, nil) check.eq(s.ev.gesture_off, "attack")
end)

check.run("the same again ends it: a crouch by getting up, the others at once; another one takes over", function()
	for _, ask in ipairs({ Gesture.STOP, Gesture.number("crouch") }) do
		local s = begin("crouch") for _ = 1, 40 do step(s) end
		step(s, { gesture = { ask = ask, gen = gen } }) check.eq(s.gest_out, true) check.eq(s.ev.gesture_out, "crouch") check.eq(s.gfr, 0)
		local n = 0 while s.gest do step(s) n = n + 1 assert(n < 50) end check.eq(n, 12) check.eq(s.ev.gesture_off, "end")
	end
	for _, ask in ipairs({ Gesture.STOP, Gesture.number("sit") }) do local s = begin("sit") step(s, { gesture = { ask = ask, gen = gen } }) check.eq(s.gest, nil) check.eq(s.ev.gesture_on, nil) check.eq(s.ev.gesture_off, "again") end
	local s = begin("sit") step(s, { gesture = { ask = 1, gen = gen } }) check.eq(s.gest, 1) check.eq(s.gfr, 0)
	s = Loco.new(0) step(s, { gesture = { ask = Gesture.STOP, gen = gen } }) check.eq(s.gest, nil) check.eq(s.ev.gesture_refused, nil)
end)

check.run("no start in the air, on the move, hurt, against a rule, or without the motion", function()
	local up = require("kh2sora.core.stick").read(0, 1)
	local s = Loco.new(0) step(s) step(s, { stick = up, gesture = { ask = 1, gen = gen } }) check.eq(s.gest, nil) check.eq(s.mode, "run") check.eq(s.ev.gesture_refused, "busy")
	step(s, { gesture = { ask = 1, gen = gen } }) check.eq(s.gest, 1, "he let go of the stick")
	s = Loco.new(0) step(s, { jump_pressed = true, jump_down = true }) step(s, { gesture = { ask = 1, gen = gen } }) check.eq(s.gest, nil) check.eq(s.ev.gesture_refused, "air")
	s = Loco.new(0) step(s, { hit = { react = 3, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } } }) step(s, { gesture = { ask = 1, gen = gen } }) check.eq(s.ev.gesture_refused, "hit") check.eq(s.mode, "flinch")
	s = Loco.new(0) step(s, { gesture = { ask = 1, why = "fight", gen = gen } }) check.eq(s.ev.gesture_refused, "fight") check.eq(s.gest, nil)
	step(s, { gesture = { ask = 2, gen = gen } }) check.eq(s.ev.gesture_refused, "nobuild") step(s, { gesture = { ask = 1 } }) check.eq(s.ev.gesture_refused, "nobuild")
end)

check.run("networked: a gesture lives through pack and unpack in every step; nobody else's number is one", function()
	local a, b = begin("crouch"), begin("crouch")
	for i = 1, 80 do
		local o = i == 50 and { gesture = { ask = Gesture.STOP, gen = gen } } or nil
		a = Pack.unpack(Pack.pack(a)) step(a, o) step(b, o)
		check.eq(a.gest, b.gest) check.eq(a.gest_out, b.gest_out) check.eq(a.gfr, b.gfr) check.eq(a.mseq, b.mseq)
	end
	for n = 1, 12 do for _, out in ipairs({ false, true }) do local v = Gesture.pack(n, out) check.eq(v < 0, true) local m, o = Gesture.unpack(v) check.eq(m, n) check.eq(o or false, out) end end
	for _, v in ipairs({ 0, 151, -13, -16, -29, -999 }) do check.eq(Gesture.unpack(v), nil) end
	local f = Pack.pack(begin("sit")) f.mode = Pack.mode_id("run") check.eq(Pack.unpack(f).gest, nil)
end)

check.run("the press: thirteen numbers through the command's impulse and back, none the engine's, a spell's or an item's", function()
	local Items, Magic, seen = require("kh2sora.core.items"), require("kh2sora.core.magic"), {}
	for n = 1, 13 do
		local v = Gesture.press(n)
		for p = 0, 1 do
			local i = PH.impulse(v, p) check.eq(i > 203 and i <= 255 and i ~= 251, true) check.eq(seen[i] == nil or seen[i] == n, true) seen[i] = n
			check.eq(Gesture.of_press((PH.from_impulse(i))), n)
		end
		check.eq(Items.slot_of(v), nil) check.eq(Magic.latch(v, true), 0)
		local mem = select(2, PH.press(0, v, 1)) check.eq(mem < 1024, true)
	end
	check.eq(Gesture.press("stop"), Gesture.press(13)) check.eq(Gesture.press(99), 0)
	for v = 231, 238 do check.eq(Gesture.of_press(v), nil) end for v = 241, 250 do check.eq(Gesture.of_press(v), nil) end check.eq(Gesture.of_press(0), nil)
end)

check.run("what stops one: every press by itself, a spell and a reaction too; a block or a Drive only when it is a new one", function()
	local s = { block_done = 3, drive_done = 4 }
	check.eq(Gesture.stops(s, { stick = NEUTRAL, block = { seq = 3 }, drive = { seq = 4 } }), false)
	for _, k in ipairs({ "jump_pressed", "attack_pressed", "roll_pressed", "react_pressed", "leap", "board", "hit" }) do check.eq(Gesture.stops(s, { [k] = k == "hit" and {} or true }), true, k) end
	check.eq(Gesture.stops(s, { cast_slot = 1 }), true) check.eq(Gesture.stops(s, { item = 1 }), true)
	check.eq(Gesture.stops(s, { block = { seq = 5 } }), true) check.eq(Gesture.stops(s, { drive = { seq = 5 } }), true)
	local g = begin("sit") step(g, { cast_slot = 1 }) check.eq(g.gest, nil, "a spell") check.eq(g.ev.gesture_off, "input")
end)
