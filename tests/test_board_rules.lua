-- core/board.lua's rules through core/loco.lua's real step: the ride, the air, the tricks, on and off, the rails . A flat floor, or
-- none past an edge; made-up rails.
local check = require("lib.check")
local Board = require("kh2sora.core.board")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local Params = require("kh2sora.core.params")
local function P(k) return Params[k].value end

-- one rider on a floor: S.edge = no floor past that z, o.wall = he cannot go past that z, o.rails (u, GMod axes as Board.near has them, here x = KH x, y = KH z), o.ceil = the roof, cm
local function rig(o)
	o = o or {}
	local S = { s = Loco.new(o.yaw or 0), p = { x = 0, y = 0, z = 0 }, seq = 0, w = { on_ground = true, got_dz = 0, req_dz = 0 }, n = 0 }
	S.s.gfr = 40
	function S.step(i)
		i = i or {}
		local inp = { stick = i.stick and { run = i.stick ~= "walk", walk = i.stick == "walk", dir = i.dir or 0 } or nil, cam_yaw = 0, jump_pressed = i.jump, jump_down = i.jump or i.hold, kh2clock = o.clock,
			roll_pressed = i.square, hit = i.hit, drive_on = true, drive = i.drive, item = i.item, block = i.block, attack_pressed = i.attack }
		if i.req then S.seq = S.seq + 1 end
		S.last = i.req and Board.REQ[i.req] or S.last
		if o.never == nil then inp.board = { on = o.off == nil and i.off == nil, q = { seq = S.seq, req = S.last or 0 }, attack = i.attack, square = i.square, grind = i.grind } end
		if o.pack then S.s = o.pack(S.s) end
		local w, s = S.w, S.s
		w.pos = S.p
		if o.rails then
			local U = 1 / 2.54
			w.rail = Board.near(o.rails, S.p.x * U, S.p.z * U, S.p.y * U, math.sin(s.yaw), math.cos(s.yaw))
			w.track = function(id, d)
				if not o.rails[id] or S.gone then return nil end
				local x, y, z, tx, ty, tz, len = Board.at(o.rails[id], d)
				return x * 2.54, z * 2.54, y * 2.54, tx, tz, ty, len
			end
		end
		local r = Loco.step(s, inp, w)
		S.r, S.ev, S.n = r, s.ev, S.n + 1
		local q = { x = S.p.x + r.move.x, y = S.p.y + r.move.y, z = S.p.z + r.move.z }
		if o.wall and q.z > o.wall then q.z = o.wall end
		if S.block then q.x, q.z = S.p.x, S.p.z end
		local floor = not (S.edge and q.z > S.edge) and 0 or -1e9
		local ground = q.y <= floor + 0.5
		if ground then q.y = floor end
		if o.ceil and q.y > o.ceil then q.y = o.ceil end
		local mx, mz = (q.x - S.p.x) / 2, (q.z - S.p.z) / 2
		S.w = { on_ground = ground, got_dz = q.y - S.p.y, req_dz = r.air and r.move.y or 0, mx = mx, mz = mz, moved = math.sqrt(mx * mx + mz * mz) }
		S.p = q
		return S.s
	end
	function S.on() S.step({ req = "on" }) check.eq(S.s.mode, "board_idle") return S end
	function S.till(m, i, most) for k = 1, most or 400 do if S.step(i).mode == m then return k end end error("never " .. m .. ", now " .. S.s.mode, 2) end
	function S.v() return math.sqrt(S.s.vel.x ^ 2 + S.s.vel.z ^ 2) end
	return S
end
local GO = { stick = true }
local function rolling(o) local S = rig(o).on() S.till("board_roll", GO) for _ = 1, 12 do S.step(GO) end return S end

check.run("on: asked once, standing, with no speed; the menu's off = off at once; who never asks has no board", function()
	local S = rig()
	S.step({ req = "on", stick = false }) check.eq(S.s.mode, "board_idle") check.eq(S.ev.board_on, true) check.eq(S.v(), 0)
	for _ = 1, 40 do S.step() end check.eq(S.s.mode, "board_idle") check.eq(S.ev.board_on, nil)
	S.step({ req = "off" }) check.eq(S.s.mode, "idle") check.eq(S.ev.board_off, "menu")
	S.step() check.eq(S.ev.board_off, nil)
	local T = rig({ never = true })
	T.step(GO) check.eq(T.s.mode, "run") check.eq(T.s.board, nil)
end)

check.run("on is refused in the air, in a form, in a motion that takes no command, and with the switch off", function()
	local S = rig() S.step({ jump = true }) for _ = 1, 4 do S.step({ hold = true }) end
	S.step({ req = "on" }) check.eq(S.ev.board_refused, "air") check.eq(Board.is(S.s.mode), false)
	S.till("idle") check.eq(S.ev.board_refused, nil, "the request is spent")
	S = rig() S.s.form = 1 S.step({ req = "on" }) check.eq(S.ev.board_refused, "form") check.eq(S.s.form, 1)
	S = rig() S.step({ hit = { react = 3, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } } }) check.eq(S.s.mode, "flinch")
	S.step({ req = "on" }) check.eq(S.ev.board_refused, "busy")
	S = rig({ off = true }) S.step({ req = "on" }) check.eq(S.ev.board_refused, "off") check.eq(S.s.mode, "idle")
end)

check.run("push: one whole motion at 16, then the roll at 20; walking counts as running", function()
	for _, stick in ipairs({ true, "walk" }) do
		local S, n = rig().on(), 0
		S.step({ stick = stick }) check.eq(S.s.mode, "board_push") check.eq(S.s.gfr, 0) check.near(S.v(), 0.6 * 16, 1e-6)
		for _ = 1, 12 do S.step({ stick = stick }) check.eq(S.s.mode, "board_push") end
		check.near(S.v(), 16, 0.01)
		repeat S.step({ stick = stick }) n = n + 1 until S.s.mode ~= "board_push" or n > 60
		check.eq(S.s.mode, "board_roll") check.near((13 + n) * 2, 50, 2.1)
		for _ = 1, 8 do S.step({ stick = stick }) end check.near(S.v(), 20, 0.02)
		check.eq(S.r.split, true) check.eq(S.r.air, false)
	end
end)

check.run("rolling out: 1.5 % a step, below 2 he stands; slower than 16 where the motion comes round he begins with a push again", function()
	local S = rolling()
	local v = S.v()
	S.step() check.near(S.v(), v * 0.985, 1e-6) check.eq(S.s.mode, "board_roll")
	S.step(GO) check.eq(S.s.mode, "board_roll", "at once again: no new push") check.near(S.v() > 19.8 and 20 or 0, 20, 0.1)
	for _ = 1, 60 do S.step() end
	S.step(GO) check.eq(S.s.mode, "board_push")
	local last
	repeat last = S.v() S.step() until S.s.mode == "board_idle" or S.n > 900
	check.eq(S.s.mode, "board_idle") check.eq(S.v(), 0) check.near(last, 2, 0.06)
end)

check.run("his way follows his nose; the nose: 15 degrees a GFR rolling, 12 pushing (his own turn and the board's, each 7.5 / 6)", function()
	local S = rolling()
	for i = 1, 3 do
		S.step({ stick = true, dir = math.pi / 2 })
		check.near(math.deg(S.s.yaw), math.min(90, 30 * i), 1e-3) check.near(math.atan2(S.s.vel.x, S.s.vel.z), S.s.yaw, 1e-6)
	end
	S = rig().on() S.step(GO) S.step({ stick = true, dir = math.pi / 2 }) check.near(math.deg(S.s.yaw), 24, 1e-3)
end)

check.run("leaning: while his way is more than 4.5 degrees from the stick; each side its own motion", function()
	local S = rolling()
	S.step({ stick = true, dir = 0.05 }) check.eq(S.s.mode, "board_roll")
	S = rolling() S.step({ stick = true, dir = 0.5 }) check.eq(S.s.mode, "board_leanb")
	local seq = S.s.mseq S.step({ stick = true, dir = 1.2 }) check.eq(S.s.mode, "board_leanb") check.eq(S.s.mseq, seq, "goes on")
	S.step({ stick = true, dir = 1.2 }) S.step({ stick = true, dir = 1.2 }) check.eq(S.s.mode, "board_roll")
	S.step({ stick = true, dir = 0.3 }) check.eq(S.s.mode, "board_leana") S.step() check.eq(S.s.mode, "board_roll")
end)

check.run("jump: 385 cm whatever his High Jump, off the ground at once, 0.72 s up; a landing rolls on", function()
	local S = rolling()
	local top, up = 0, nil
	S.step({ jump = true, stick = true }) check.eq(S.s.mode, "board_jump") check.eq(S.p.y > 0, true) check.eq(S.r.air, true) check.eq(S.ev.launch, true)
	local n = 1
	repeat S.step({ hold = true, stick = true }) n = n + 1 if S.p.y > top then top, up = S.p.y, n end until S.s.mode == "board_land" or n > 200
	check.near(top, 385, 1) check.near(up * 2 / 60, 0.72, 0.05) check.eq(S.ev.landed, true) check.eq(S.s.gfr, 0)
	check.near(S.v() > 18 and 20 or 0, 20, 0.1)
	S.step(GO) S.step(GO) S.step(GO) check.eq(S.s.mode, "board_land") S.step(GO) check.eq(S.s.mode, "board_roll", "the stick from GFR 7")
	S = rolling() S.step({ jump = true, stick = true }) S.till("board_land", { stick = true, hold = true })
	S.step({ jump = true }) check.eq(S.s.mode, "board_jump", "at once again")
	S = rig().on() S.step({ jump = true, stick = true, dir = 1 }) check.near(S.v() > 15 and 1 or 0, 1, 0) check.near(math.atan2(S.s.vel.x, S.s.vel.z), 1, 1e-6)
end)

check.run("letting go cuts the jump short, as on foot", function()
	local S, F = rolling(), rig()
	local top = 0
	S.step({ jump = true }) S.step({ hold = true })
	repeat S.step() top = math.max(top, S.p.y) until S.s.mode == "board_land" or S.n > 900
	check.eq(top > 60 and top < 200, true, "top " .. top)
end)

check.run("a standing landing without the stick: the whole motion, then he stands", function()
	local S = rig().on()
	S.step({ jump = true }) S.till("board_fall") S.till("board_land")
	local n = 0
	repeat S.step() n = n + 1 until S.s.mode ~= "board_land" or n > 60
	check.eq(S.s.mode, "board_idle") check.near(n * 2, 48, 0.1)
end)

check.run("Heelflip: on the ground, the next command from GFR 25; he rolls on", function()
	local S = rolling()
	S.step({ attack = true, stick = true }) check.eq(S.s.mode, "board_flip") check.eq(S.ev.board_trick, "board_flip")
	S.step({ jump = true, stick = true }) check.eq(S.s.mode, "board_flip", "too early")
	S.step({ attack = true, stick = true }) check.eq(S.ev.board_trick, nil)
	S.step({ square = true, stick = true }) check.eq(S.s.mode, "board_flip")
	check.near(S.v(), 20, 0.1)
	local n = 3
	repeat S.step(GO) n = n + 1 until S.s.mode ~= "board_flip" or n > 60
	check.near(n * 2, 70, 0.1) check.eq(S.s.mode, "board_push", "the idle behind it: the stick pushes")
	S = rolling() S.step({ attack = true }) for _ = 1, 13 do S.step() end S.step({ jump = true }) check.eq(S.s.mode, "board_jump")
	S = rolling() S.step({ attack = true }) S.till("board_roll")
	S = rig().on() S.step({ attack = true }) check.eq(S.s.mode, "board_flip", "standing too") S.till("board_idle")
end)

check.run("360 Spin and Air Walk: a new arc of 10 / 5 cm from here; Method Grab: the motion alone", function()
	for _, t in ipairs({ { "attack", "board_spin", 10, 50 }, { "jump", "board_walk", 5, 48 } }) do
		local S = rolling()
		S.step({ jump = true, stick = true }) for _ = 1, 12 do S.step({ stick = true, hold = true }) end
		local y, top = S.p.y, 0
		S.step({ [t[1]] = true, stick = true }) check.eq(S.s.mode, t[2]) check.eq(S.ev.board_trick, t[2]) check.near(S.s.arc.h, t[3], 0) check.near(S.s.arc.base, y, 1e-6)
		S.step({ [t[1]] = true, stick = true }) check.near(S.s.arc.base, y, 1e-6, "not again before GFR 25")
		for _ = 1, 8 do top = math.max(top, S.p.y) S.step(GO) end check.near(top, y + t[3], 1.5)
	end
	local S = rig().on() S.step({ jump = true }) for _ = 1, 12 do S.step({ hold = true }) end
	local arc = S.s.arc.base
	S.step({ square = true, hold = true }) check.eq(S.s.mode, "board_grab") check.eq(S.s.arc.base, arc) check.near(S.s.arc.h, 385, 0)
	local top = 0
	repeat S.step({ hold = true }) top = math.max(top, S.p.y) until S.s.mode ~= "board_grab" or S.n > 300
	check.eq(S.s.mode, "board_land", "it holds to the floor") check.near(top, 385, 1.5)
end)

check.run("a long fall: the trick's motion ends, he falls on; the next trick from 25", function()
	local S = rolling() S.edge = S.p.z
	S.till("board_fall", GO) check.eq(S.ev.walkoff, true)
	S.step({ attack = true }) check.eq(S.s.mode, "board_spin") check.eq(S.till("board_fall") >= 24, true)
	S.step({ jump = true }) check.eq(S.s.mode, "board_walk") for _ = 1, 13 do S.step() end S.step({ attack = true }) check.eq(S.s.mode, "board_spin")
end)

check.run("over an edge: the ordinary walk-off, 8 at most, and the stick makes him faster again", function()
	local S = rolling() S.edge = S.p.z
	S.till("board_fall", { }) check.eq(S.v() <= 8, true)
	for _ = 1, 40 do S.step(GO) end check.eq(S.v() > 18, true)
end)

check.run("a wall: he stands still in front of it, the push repeats; without the stick he stands at once", function()
	local S = rig({ wall = 0 }).on()
	for _ = 1, 80 do S.step(GO) check.eq(S.s.mode, "board_push") end check.eq(S.s.gfr > 100, true)
	S.step() check.eq(S.s.mode, "board_idle") check.eq(S.v(), 0)
end)

check.run("under a roof he falls; the ceiling's rule is that on foot", function()
	local S = rolling({ ceil = 100 })
	S.step({ jump = true }) S.till("board_fall", { hold = true }) check.eq(S.ev.ceiling, true) check.eq(S.p.y <= 100, true) S.till("board_land")
end)

check.run("Square on the ground gets off, in the air it does not; no roll, no Guard, no swing comes of a press", function()
	local S = rolling()
	S.step({ square = true, stick = true }) check.eq(S.ev.board_off, "button") check.eq(S.s.mode, "run") check.eq(S.ev.roll_start, nil) check.eq(S.ev.guard_start, nil)
	S = rig().on() S.step({ square = true }) check.eq(S.s.mode, "idle") check.eq(S.ev.board_off, "button")
	S = rig().on() S.step({ jump = true }) S.step({ square = true, hold = true }) check.eq(S.s.mode, "board_grab")
	S.step({ req = "off" }) check.eq(S.s.mode, "fall") check.eq(S.ev.board_off, "menu") check.eq(S.s.adodge_ok, false)
end)

check.run("a hit throws him off, a mere push does not; invulnerable frames count; nothing is refused silently", function()
	local HIT = { react = 3, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } }
	local S = rolling() S.step({ hit = HIT }) check.eq(S.ev.board_off, "hit") check.eq(S.s.mode, "flinch") check.eq(S.s.hit_result, "flinch")
	S = rolling() S.step({ jump = true }) S.step({ hold = true }) S.step({ hit = HIT }) check.eq(S.s.mode, "airflinch") check.eq(S.ev.board_off, "hit")
	S = rolling() S.step({ hit = { react = 4, ks1 = 50, ks2 = 50, dir = { x = 0, z = 1 } } }) check.eq(S.ev.board_off, "hit") check.eq(S.s.mode, "blow")
	S = rolling() S.s.guard_inv = 20 S.step({ hit = HIT }) check.eq(S.s.mode, "board_roll") check.eq(S.s.hit_result, false)
	S = rolling() S.step({ hit = { react = 1, ks1 = 50, ks2 = 0, dir = { x = 1, z = 0 } } }) check.eq(S.s.mode, "board_roll") check.eq(S.s.hit_result, "push") check.eq(S.p.x > 1, true)
	S = rolling() S.step({ drive = { seq = 7, form = 1 } }) check.eq(S.ev.drive_refused, "busy") check.eq(S.s.drive_done, 7) check.eq(S.s.mode, "board_roll")
	S.step({ drive = { seq = 8, form = 17 } }) check.eq(S.ev.limit_refused ~= nil, true)
	S.step({ item = 3 }) check.eq(S.ev.item_refused, "busy")
	S.step({ block = { seq = 3, dir = { x = 0, y = 1 } } }) check.eq(S.s.block_done, 3) check.eq(S.s.mode, "board_roll")
	S.step({ off = true }) check.eq(S.ev.board_off, "off") check.eq(Board.is(S.s.mode), false)
end)

check.run("what others ask of his state: in the air by its motions, busy, no Drive", function()
	local S = rolling()
	check.eq(Loco.in_air(S.s) and true or false, false)
	local g, busy = Loco.item_state(S.s) check.eq(g, true) check.eq(busy, true)
	local d = Loco.drive_state(S.s) check.eq(d.free, false) check.eq(d.cmd, false) check.eq(d.grounded, true)
	S.step({ jump = true }) check.eq(Loco.in_air(S.s), true) check.eq((Loco.item_state(S.s)), false) check.eq(Loco.drive_state(S.s).grounded, false)
end)

-- a rail of 30 m along his way, 1 m beside him and 0.5 m up, and one across far away (u, GMod's axes)
local U = 1 / 2.54
local RAILS = { [301] = { { 100 * U, 500 * U, 50 * U }, { 100 * U, 2000 * U, 50 * U }, { 100 * U, 3500 * U, 50 * U } }, [302] = { { 5000 * U, 0, 0 }, { 6000 * U, 0, 0 } } }

check.run("rails: the place at s, the nearest one, the side he looks to, the length left", function()
	local x, y, z, tx, ty, tz, len = Board.at(RAILS[301], 1600)
	check.near(x, 100 * U, 1e-6) check.near(y, 2100 * U, 1e-6) check.near(z, 50 * U, 1e-6) check.near(tx, 0, 1e-9) check.near(ty, 1, 1e-9) check.near(tz, 0, 1e-9) check.near(len, 3000, 1e-6)
	check.near(select(2, Board.at(RAILS[301], -5)), 500 * U, 1e-6) check.near(select(2, Board.at(RAILS[301], 1e6)), 3500 * U, 1e-6)
	local n = Board.near(RAILS, 0, 1000 * U, 0, 0, 1)
	check.eq(n.id, 301) check.near(n.s, 500, 1e-6) check.eq(n.dir, 1) check.near(n.x, 100 * U, 1e-6) check.eq(n.left > 2500, true)
	check.eq(Board.near(RAILS, 0, 1000 * U, 0, 0, -1).dir, -1)
	check.eq(Board.near(RAILS, 0, 600 * U, 0, 0, -1), nil, "too near its end") check.eq(Board.near(RAILS, 450 * U, 1000 * U, 0, 0, 1), nil, "too far") check.eq(Board.near({}, 0, 0, 0, 0, 1), nil)
	check.eq(Board.check({}), true) check.eq(Board.check({ rails = { RAILS[301] }, rail_at = { { { 0, 0, 0, 45, 1, 2, 3 } } }, boards = { { 1, 2, 3, 90, "sora" } } }), true)
	check.eq(Board.check({ rails = { { { 1, 2, 3 } } } }), false) check.eq(Board.check({ rails = { { { 1, 2, 3 }, { 1, 2, 3 } } } }), false) check.eq(Board.check({ boards = { { 1, 2, 3, 90, "no" } } }), false)
	for _, at in ipairs({ false, {}, { {} }, { { { 0, 0, 0, 45, 1, 2 } } }, { { { 0, 0, 0, 45, 1, 0, 3 } } } }) do check.eq(Board.check({ rails = { RAILS[301] }, rail_at = at or nil }), false, "its boxes") end
	check.eq(Board.check({ rails = 5 }), false) check.eq(Board.check({ boards = { { 0 / 0, 2, 3, 90, "sora" } } }), false)
end)

local function grinding(i)
	local S = rolling({ rails = RAILS }) while S.p.z < 900 do S.step(GO) end
	check.eq(S.w.on_ground, true)
	S.step({ grind = true, stick = true }) check.eq(S.s.mode, "board_grind") check.eq(S.ev.board_rail, 301)
	for _ = 1, 7 do S.step(i or {}) end check.eq(S.s.mode, "board_grind") check.near(S.p.x, 100, 1e-3) check.near(S.p.y, 50, 1e-3)
	return S
end
check.run("Grind: onto the rail in 10 GFR, along it at 24, off by himself 2 m before its end", function()
	local S = grinding()
	local z = S.p.z S.step(GO) check.near(S.p.z - z, 48, 1e-3) check.near(S.v(), 24, 1e-6) check.near(S.s.yaw, 0, 1e-6)
	S.till("board_jump") check.eq(S.ev.board_rail_end, "end") check.near(S.p.z, 3300, 100) check.near(S.s.arc.h, 385, 0) check.eq(S.s.held, false)
	local top = 0 repeat S.step() top = math.max(top, S.p.y) until S.s.mode == "board_land" or S.n > 900 check.near(top, 435, 2)
	S = rolling({ rails = {} }) S.step({ grind = true, stick = true }) check.eq(S.s.mode, "board_roll", "no rail: nothing")
end)
check.run("on the rail: Pop-Jump 200, Handstand until the next command, 360 Spin leaves it with 10; blocked or gone = he falls", function()
	local S = grinding() S.step({ jump = true }) check.eq(S.s.mode, "board_jump") check.near(S.s.arc.h, 200, 0) check.near(S.v() > 20 and 1 or 0, 1, 0)
	S = grinding() S.step({ square = true }) check.eq(S.s.mode, "board_stand") local z = S.p.z for _ = 1, 20 do S.step() end check.eq(S.s.mode, "board_stand") check.near(S.p.z - z, 960, 0.01)
	S.step({ attack = true }) check.eq(S.s.mode, "board_spin") check.near(S.s.arc.h, 10, 0) check.eq(S.ev.board_rail_end, "cmd")
	S = grinding() S.block = true S.step() S.step() check.eq(S.s.mode, "board_fall") check.eq(S.ev.board_rail_end, "blocked")
	S = grinding() S.gone = true S.step() check.eq(S.s.mode, "board_fall")
	S = grinding() S.step({ req = "off" }) check.eq(S.s.mode, "fall")
	S = grinding() S.step({ hit = { react = 3, ks1 = 50, ks2 = 0, dir = { x = 0, z = 1 } } }) check.eq(S.s.mode, "airflinch")
end)

check.run("everything he carries goes through the wire: with every step packed the ride is the same", function()
	local ffi = require("ffi") local box = ffi.new("float[1]")
	local function f32(v) if type(v) == "table" then local t = {} for k, x in pairs(v) do t[k] = f32(x) end return t end if type(v) == "number" then box[0] = v return tonumber(box[0]) end return v end
	local function wire(s)
		local b = s.board
		local t = Pack.unpack(Pack.pack(s))
		if b then local A, B, C = Board.pack(b) t.board = Board.unpack(f32(A), f32(B), f32(C)) end
		return t
	end
	local seed = 5 local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
	local A, B = rig({ rails = RAILS, clock = true }), rig({ rails = RAILS, clock = true, pack = wire })
	local seen = {}
	for k = 1, 9000 do
		local i = { req = (k % 100 == 1 or rnd(200) == 0) and "on" or nil, stick = k % 900 < 600 and (k % 900 >= 300 or rnd(4) > 0), dir = 2.5 * math.sin(math.floor(k / 60) * 1.3), jump = k % 900 < 300 and rnd(25) == 0, hold = rnd(3) > 0, attack = k % 900 < 300 and rnd(30) == 0, square = rnd(160) == 0, grind = k % 900 < 300 and rnd(6) == 0 }
		if A.p.z > 3000 or math.abs(A.p.x) > 400 then for _, S in ipairs({ A, B }) do S.p.x, S.p.z = 0, 1000 end end
		A.step(i) B.step(i) seen[A.s.mode] = (seen[A.s.mode] or 0) + 1
		check.eq(B.s.mode, A.s.mode, "step " .. k) check.eq(B.s.gfr, A.s.gfr, "step " .. k) check.near(B.p.x, A.p.x, 0.02, "x at " .. k) check.near(B.p.y, A.p.y, 0.02, "y at " .. k) check.near(B.p.z, A.p.z, 0.02, "z at " .. k)
	end
	for _, m in ipairs(Board.MODES) do check.eq(seen[m] ~= nil, true, m .. " never came") end
end)

check.run("on out of a swing's or a spell's free frames: that has ended, as when he walks out of it; a SPIN swing's turn is given back", function()
	local ref, magic, motion = require("fixtures.combat_ref"), require("fixtures.magic_ref"), {}
	for _, l in ipairs({ ref.motion, magic.combat }) do for k, v in pairs(l) do motion[k] = v end end
	Loco.Combo.set_data({ ptya = ref.ptya, motion = motion }) Loco.Magic.set_data(magic) -- (the last test here: the ones above ride without)
	for _, c in ipairs({ { "attack", "a300", 24, "swing_end", true }, { "cast", "m059", 40, "cast_end", "end" } }) do
		local S = rig() S.s.mode, S.s.atk, S.s.gfr, S.s.spin_yaw, S.s.mseq = c[1], c[2], c[3], 0.5, 7
		S.step({ req = "on" }) check.eq(S.s.mode, "board_idle", c[1]) check.eq(S.s.atk, nil) check.eq(S.ev[c[4]], c[5]) check.eq(S.ev.board_on, true)
		check.near(S.s.yaw, 0.5, 1e-9) check.eq(S.s.want_yaw, S.s.yaw) check.eq(S.s.spin_yaw, 0) check.eq(S.s.mseq, 8, "one motion's start") check.eq(S.s.gfr, 0)
		S.step({ req = "off" }) check.eq(S.s.atk, nil) check.eq(S.ev[c[4]], nil, "told once")
	end
end)
