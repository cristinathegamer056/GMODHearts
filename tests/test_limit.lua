-- Tests for core/limit.lua and Loco's modes limit / airlimit (limit task 7). Plan Task 7's list.
local check = require("lib.check")
local Limit = require("kh2sora.core.limit")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local MP = require("kh2sora.core.mp")
local ref = require("fixtures.limit_ref")
local M = ref.combat.motion

local function setup()
	Loco.Combo.set_data(ref.combat, 3)
	Loco.set_root({ roll = ref.root.roll, a300 = ref.root.roll }) -- base Sora's: other tracks
	Loco.set_root(ref.root, 3)
end

-- a driver: Loco in Limit Form on a flat floor (air steps fall onto y = 0)
local function sim(t)
	setup()
	local d = { s = Loco.new(0), seq = 0, q = { seq = 0, form = 0 }, w = { on_ground = true, got_dz = 0, req_dz = 0 }, y = 0, log = {}, steps = {},
		x = 0, z = 0, on = true }
	d.s.form = 3
	function d.step(inp)
		local i = { drive_on = d.on, drive = d.q, form_lv = { [3] = 1 }, form_limits = {}, guard_on = true, roll_level = 0, form_roll_level = 1,
			stick = { mag = 0, dir = 0, run = false } }
		for k, v in pairs(inp or {}) do i[k] = v end
		local r = Loco.step(d.s, i, d.w)
		local dy = r.move.y
		d.x, d.z = d.x + r.move.x, d.z + r.move.z
		if r.air then
			local ny = math.max(0, d.y + dy)
			d.w = { on_ground = ny <= 0.001, got_dz = ny - d.y, req_dz = dy }
			d.y = ny
		else
			d.w = { on_ground = not (t and t.nofloor), got_dz = 0, req_dz = 0 }
		end
		local e = d.s.ev
		if e.limit_step then d.steps[#d.steps + 1] = e.limit_step end
		for k, v in pairs(e) do d.log[k] = d.log[k] or {} d.log[k][#d.log[k] + 1] = v end
		return r
	end
	function d.req(form) d.seq = d.seq + 1 d.q = { seq = d.seq, form = form } end
	function d.start(key) d.req(16 + Limit.id_of(key)) d.step() end
	-- steps until cond(s) (or n steps)
	function d.to(cond, n, inp)
		for _ = 1, n or 200 do
			if cond(d.s) then return true end
			d.step(inp)
		end
		return cond(d.s)
	end
	function d.at(atk, gfr, n) return d.to(function(s) return s.atk == atk and s.gfr >= gfr end, n) end
	function d.press() return d.step({ react_pressed = true }) end
	function d.ended(n) return d.to(function(s) return not Limit.MODES[s.mode] end, n) end
	return d
end
local function list(t) return table.concat(t, " ") end

check.run("rave_chain", function()
	local d = sim()
	d.start("sonic_rave")
	check.eq(d.s.mode, "limit"); check.eq(d.s.atk, "k400"); check.eq(d.s.d75, 5); check.eq(d.log.limit_start[1], "sonic_rave")
	for i = 1, 5 do
		check.eq(d.at("k401", 20), true, "rave " .. i)
		check.eq(Limit.offer(d.s, M.k401), 699)
		d.press()
		check.eq(d.s.d75, 5 - i)
	end
	d.at("k401", 20)
	check.eq(Limit.offer(d.s, M.k401), 700, "Finish after five")
	d.press()
	check.eq(d.s.atk, "k402")
	d.ended()
	check.eq(list(d.steps), "k400 k401 k401 k401 k401 k401 k401 k402")
	check.eq(d.log.limit_end[1], "done"); check.eq(#d.log.limit_end, 1); check.eq(d.s.mode, "idle"); check.eq(d.s.d74, 0); check.eq(d.s.d75, 0)
	check.eq(d.s.cmd_lock > 0, true, "frame trigger 16")
end)

check.run("raid_chain", function()
	local d = sim()
	d.start("strike_raid")
	for i = 1, 3 do
		d.at("k423", 10)
		check.eq(Limit.offer(d.s, M.k423), 705, "raid " .. i)
		d.press()
	end
	d.at("k423", 10)
	check.eq(Limit.offer(d.s, M.k423), 706)
	d.press()
	check.eq(d.s.d74, 2)
	d.at("k423", 10)
	check.eq(Limit.offer(d.s, M.k423), nil, "nothing after Judgment")
	d.press()
	check.eq(d.s.atk, "k423"); check.eq(#d.log.limit_lost, 1)
	d.ended()
	check.eq(list(d.steps), "k420 k421 k423 k421 k423 k421 k423 k421 k423 k422 k423")
	check.eq(list(d.log.limit_throw), "raid raid raid raid judgment")
end)

check.run("arcanum_chain", function()
	local d = sim()
	d.start("ars_arcanum")
	for _, w in ipairs({ { "k410", 121 }, { "k411", 22 }, { "k412", 26 }, { "k413", 26 }, { "k414", 26 }, { "k415", 32 } }) do
		check.eq(d.at(w[1], w[2]), true, w[1])
		d.press()
	end
	check.eq(d.s.atk, "k416"); d.ended()
	check.eq(list(d.steps), "k410 k411 k412 k413 k414 k415 k416")
	check.eq(list(d.log.limit_press), "702 702 702 702 702 703")
end)

check.run("ragnarok_auto", function()
	for _, c in ipairs({ { 50, "k436", 10, 5 }, { 75, "k436", 17, 10 }, { 85, "k437", 25, 20 }, { 92, "k436", 10, 5 } }) do
		local d = sim()
		d.start("ragnarok")
		check.eq(d.at("k435", c[1]), true, "reaches k435")
		check.eq(list(d.steps), "k430 k431 k432 k433 k434 k435", "no press needed")
		check.eq(d.s.mode, "airlimit"); check.eq(d.y > 30, true, "in the air " .. d.y)
		local y, z = d.y, d.z
		d.step()
		check.near(d.y, y, 1e-9, "range 3 holds the height")
		d.press()
		check.eq(d.s.atk, c[2]); check.eq(d.s.d75, c[3])
		check.near(d.s.push.total > 0 and (z - d.z) or 0, c[4] * 1.9, 1e-6, "hitback v + 0.9 v")
		d.to(function(s) return s.gfr >= 4 end, 5)
		check.eq(d.log.limit_ring[1], c[3], "the shots at GFR 2"); check.eq(#d.log.limit_ring, 1)
		d.ended()
		check.eq(#d.log.limit_end, 1)
	end
end)

check.run("ragnarok_keeps_on_touchdown", function()
	local d = sim()
	d.start("ragnarok")
	d.at("k431", 2)
	check.eq(d.s.mode, "airlimit")
	d.y, d.w = 0, { on_ground = true, got_dz = -d.y, req_dz = -5 } -- a step: the floor comes up
	local seq = d.s.mseq
	d.step()
	check.eq(d.s.mode, "limit"); check.eq(d.s.atk, "k431"); check.eq(d.s.mseq, seq, "the same motion instance")
	d.at("k432", 2)
	check.eq(d.s.mode, "airlimit", "the next step takes off again")
	d.at("k435", 104); d.y, d.w = 0, { on_ground = true, got_dz = -d.y, req_dz = -30 }
	d.step()
	check.eq(d.s.mode, "land", "no range 49: he lands"); check.eq(d.log.limit_end[1], "land")
end)

check.run("window_edges", function()
	local s = { mode = "limit", atk = "k401", d74 = 0, d75 = 2 }
	for _, c in ipairs({ { 15, nil }, { 16, 699 }, { 45, 699 }, { 46, nil } }) do
		s.gfr = c[1]; check.eq(Limit.offer(s, M.k401), c[2], "k401 " .. c[1])
	end
	s = { mode = "airlimit", atk = "k435", d74 = 0, d75 = 0 }
	for _, c in ipairs({ { 41, nil }, { 42, 684 }, { 71, 684 }, { 72, 685 }, { 81, 685 }, { 82, 686 }, { 91, 686 }, { 92, 684 }, { 99, 684 }, { 100, nil } }) do
		s.gfr = c[1]; check.eq(Limit.offer(s, M.k435), c[2], "k435 " .. c[1])
	end
	s.mode = "attack"; s.gfr = 50
	check.eq(Limit.offer(s, M.k435), nil, "only in a Limit")
end)

check.run("double_press", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 20)
	d.press(); d.press()
	check.eq(d.s.d75, 4, "the second lands before the new window: lost"); check.eq(d.s.atk, "k401")
	local a = sim()
	a.start("strike_raid"); a.at("k423", 10)
	a.press()
	check.eq(a.s.atk, "k421"); a.press()
	check.eq(a.s.d75, 2)
end)

check.run("no_press_ends", function()
	local d = sim()
	d.start("sonic_rave"); d.ended()
	check.eq(list(d.steps), "k400 k401"); check.eq(d.log.limit_end[1], "done")
	d.start("strike_raid"); d.ended()
	check.eq(list(d.steps), "k400 k401 k420 k421 k423")
end)

check.run("rave_turns_him_round", function() -- limi script L2681 / L2742: every Rave and the Finish want the yaw behind him (EXE)
	local stick = { react_pressed = true, cam_yaw = 1, stick = { mag = 1, dir = 0.5, run = true } }
	for _, c in ipairs({ { 5, "k401" }, { 0, "k402" } }) do
		local d = sim()
		d.start("sonic_rave"); d.at("k401", 20)
		d.s.d75, d.s.spin_yaw = c[1], 0
		d.s.yaw, d.s.want_yaw = 0.3, 0.3
		d.step(stick)
		check.eq(d.s.atk, c[2]); check.near(math.abs(Loco.wrap(d.s.want_yaw - 0.3)), math.pi, 1e-9, "the stick says nothing")
		check.eq(math.abs(Loco.wrap(d.s.yaw - 0.3)) < math.pi - 0.1, true, "he turns, no snap")
		for _ = 1, 25 do d.step() end
		check.near(math.abs(Loco.wrap(d.s.want_yaw - 0.3)), math.pi, 1.2)
	end
	local d = sim() -- range 28 (K401 GFR 0..6) turns him to the target all the same
	d.start("sonic_rave"); d.at("k401", 20); d.s.yaw, d.s.want_yaw = 0, 0
	local ctx = { combo_ctx = { aim = { dx = 300, dz = 0, dist = 300 } }, react_pressed = true }
	d.step(ctx); ctx.react_pressed = nil
	for _ = 1, 8 do d.step(ctx) end
	check.near(Loco.wrap(d.s.yaw + (d.s.spin_yaw or 0)), math.pi / 2, 0.35)
end)

check.run("nohit_iframes", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 2)
	check.eq(d.s.iframes, 12 - d.s.gfr)
	check.eq(Loco.hit(d.s, { react = 3, ks1 = 200, ks2 = 0, dir = { x = 0, z = 1 } }), false, "NO_HIT")
	d.at("k401", 12)
	check.eq(d.s.iframes, 0, "a <= gfr < b")
	check.eq(Limit.nohit_left(M.k401, 11), 1); check.eq(Limit.nohit_left(M.k401, 12), 0)
	check.eq(Limit.nohit_left(M.k421, 51), 1, "to the motion's end"); check.eq(Limit.nohit_left(M.k435, 30), 0)
end)

check.run("limit_cut_hit", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 30)
	d.step({ hit = { react = 3, ks1 = 200, ks2 = 0, dir = { x = 0, z = 1 } } })
	check.eq(d.s.mode, "flinch"); check.eq(d.log.limit_end[1], "hit"); check.eq(d.s.atk, nil); check.eq(d.s.d75, 0)
end)

check.run("limit_cut_revert", function()
	local d = sim()
	d.start("strike_raid"); d.at("k421", 20)
	d.req(0); d.step()
	check.eq(d.s.form, 0); check.eq(d.s.mode, "idle"); check.eq(d.log.limit_end[1], "revert"); check.eq(#d.log.limit_end, 1)
	local a = sim()
	a.start("ragnarok"); a.at("k435", 40); a.req(0); a.step()
	check.eq(a.s.mode, "fall", "in the air"); check.eq(a.s.iframes, 0)
end)

check.run("limit_cut_off", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 4)
	d.on = false; d.step()
	check.eq(d.s.form, 0); check.eq(d.s.mode, "idle"); check.eq(d.log.limit_end[1], "off"); check.eq(d.s.iframes, 0)
end)

-- nomotion: the server's list decides in both realms
check.run("limit_refused_when_the_server_lacks_the_motion", function()
	local d = sim()
	local l = Loco.motion_list(3)
	Loco.set_server_motions(function() return (l:gsub(",k400,", ",")) end)
	d.start("sonic_rave"); check.eq(d.log.limit_refused[1], "nodata"); check.eq(d.s.mode, "idle")
	d = sim(); Loco.set_server_motions(function() return l end)
	d.start("sonic_rave"); check.eq(d.log.limit_refused, nil); check.eq(d.s.mode, "limit")
	Loco.set_server_motions(nil)
end)

check.run("limit_refused", function()
	local d = sim()
	d.s.mode, d.s.arc, d.y, d.s.y = "fall", { h = 0, apex = 0, base = 500 }, 500, 500
	d.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	d.start("sonic_rave")
	check.eq(d.log.limit_refused[1], "air"); check.eq(d.s.mode, "fall"); check.eq(d.s.drive_done, 1)
	d = sim(); d.s.mode = "guard"; d.start("sonic_rave")
	check.eq(d.log.limit_refused[1], "busy")
	d = sim(); d.s.form = 0; d.start("sonic_rave")
	check.eq(d.log.limit_refused[1], "form")
	d = sim(); d.start("sonic_rave"); d.start("ragnarok")
	check.eq(d.log.limit_refused[1], "busy", "one at a time"); check.eq(d.s.atk, "k400")
	d = sim(); Loco.Combo.set_data(nil, 3); d.start("sonic_rave")
	check.eq(d.log.limit_refused[1], "nodata"); setup()
	d = sim(); d.req(17); d.q.off = true; d.step()
	check.eq(d.log.limit_refused[1], "off")
end)

check.run("no_other_command", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 20)
	for _, i in ipairs({ { attack_pressed = true, combo_ctx = {} }, { jump_pressed = true, jump_down = true }, { roll_pressed = true },
		{ roll_pressed = true, stick = { mag = 1, dir = 0, run = true } }, { attack_pressed = true, attack_sub = 1, kh2clock = true } }) do
		d.step(i)
		check.eq(d.s.mode, "limit"); check.eq(d.s.atk, "k401")
	end
	check.eq(Loco.wall(d.s, 0), false, "no rebound")
	check.eq(Loco.drive_state(d.s).cmd, false, "a Revert at the empty gauge waits")
end)

check.run("decide_order", function()
	local m = MP.new(100)
	local free = { grounded = true, free = true }
	local function why(c)
		local d = { on = true, form = 3, data = true, st = free }
		for k, v in pairs(c) do d[k] = v end
		local ok, w = Limit.decide(m, c.idx or 1, d, MP)
		return ok == true and "ok" or w
	end
	check.eq(why({}), "ok")
	check.eq(why({ queued = true, on = false }), "queue"); check.eq(why({ on = false, form = 0 }), "off"); check.eq(why({ idx = 9 }), "off")
	check.eq(why({ form = 1, data = false }), "noform"); check.eq(why({ data = false, running = true }), "nodata")
	check.eq(why({ running = true, st = { grounded = false } }), "limit")
	check.eq(why({ st = { grounded = false, free = false } }), "air"); check.eq(why({ st = { grounded = true, free = false } }), "busy")
	MP.set(m, 0); check.eq(why({}), "ok", "MP 0, not charging: usable")
	MP.spend(m, 60); check.eq(MP.charging(m), true); check.eq(why({}), "charge")
end)

check.run("state_in_counters", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 20); d.press(); d.press(); d.at("k401", 20)
	local u = Pack.unpack(Pack.pack(d.s))
	check.eq(u.mode, "limit"); check.eq(u.atk, "k401"); check.eq(u.d75, 4); check.eq(Limit.offer(u, M.k401), 699)
	d.s.mode = "airlimit"; d.s.atk = "k437"
	u = Pack.unpack(Pack.pack(d.s))
	check.eq(u.mode, "airlimit"); check.eq(u.atk, "k437")
end)

check.run("packed_every_step", function() -- prediction: the state rebuilt from the NetworkVars each step gives the same chain
	local a, b = sim(), sim()
	for _, d in ipairs({ a, b }) do d.start("ragnarok") end
	for i = 1, 160 do
		b.s = Pack.unpack(Pack.pack(b.s))
		local inp = { react_pressed = i == 60, stick = { mag = 1, dir = 0.3, run = true }, combo_ctx = { aim = { dx = 50, dz = 200, dy = 10, dist = 206, radius = 20 }, lock = 1 } }
		a.step(inp); b.step(inp)
		check.eq(a.s.mode, b.s.mode, "step " .. i); check.eq(a.s.atk, b.s.atk); check.eq(a.s.gfr, b.s.gfr)
		check.near(a.x, b.x, 1e-9); check.near(a.y, b.y, 1e-9); check.near(a.s.yaw, b.s.yaw, 1e-9)
	end
end)

check.run("react_routing", function()
	check.eq(Limit.takes_react("limit"), true); check.eq(Limit.takes_react("airlimit"), true)
	for _, m in ipairs({ "attack", "airattack", "idle", "guard", "drive" }) do check.eq(Limit.takes_react(m), false, m) end
	check.eq(Limit.takes_react(nil), false)
	check.eq(Limit.cmd_of("k401"), 1); check.eq(Limit.cmd_of("k437"), 4); check.eq(Limit.cmd_of("a300"), nil)
end)

check.run("form_root", function()
	local d = sim()
	d.start("sonic_rave"); d.at("k401", 0)
	d.to(function(s) return s.atk ~= "k401" end)
	check.near(d.z, 540, 12, "k401's own dash")
	-- the form's a300 moves by its own table (96 cm), base Sora's by the base one (the made-up 520)
	local function swing(form)
		local s = sim()
		s.s.form = form
		Loco.Combo.set_data(ref.combat)
		s.step({ attack_pressed = true, combo_ctx = { targets = {} } })
		check.eq(s.s.atk, "a300")
		s.to(function(x) return x.mode ~= "attack" end)
		Loco.Combo.set_data(nil)
		return s.z
	end
	check.near(swing(3), 96, 1e-6); check.eq(swing(0) > 400, true)
end)

check.run("limit_run_jump", function()
	local d = sim()
	local st = { stick = { mag = 1, dir = 0, run = true } }
	d.step(st); local z = d.z; d.step(st)
	check.near(d.z - z, 16, 1e-6, "run 8 cm/GFR")
	local top = 0
	d = sim(); d.step({ jump_pressed = true, jump_down = true })
	check.eq(d.s.jump_seq, "jump")
	for _ = 1, 60 do d.step({ jump_down = true }); top = math.max(top, d.y) end
	check.near(top, 285, 1.5, "prty JumpHeight")
end)

check.run("limit_roll_levels", function()
	for lv, f in pairs({ 10, 16, 24, 32 }) do
		local d = sim()
		d.step({ roll_pressed = true, form_roll_level = lv, roll_level = 0, stick = { mag = 1, dir = 0, run = true } })
		check.eq(d.s.mode, "roll"); check.eq(d.s.iframes, f - 2, "level " .. lv)
	end
	local d = sim()
	d.step({ roll_pressed = true, form_roll_level = false, roll_level = 4, stick = { mag = 1, dir = 0, run = true } })
	check.eq(d.s.mode ~= "roll", true, "never Sora's own level in the form")
	d = sim(); d.s.form = 0
	d.step({ roll_pressed = true, form_roll_level = 1, roll_level = 4, stick = { mag = 1, dir = 0, run = true } })
	check.eq(d.s.iframes, 30, "base keeps kh2sora_roll_level")
end)

check.run("limit_guard", function()
	local d = sim()
	d.step({ roll_pressed = true })
	check.eq(d.s.mode, "guard")
	d.to(function(s) return s.gfr >= 34 end, 30); d.step({ roll_pressed = true }); check.eq(d.s.gfr, 0, "a new Guard from 35 on")
	d.to(function(s) return s.gfr >= 36 end, 30, { stick = { mag = 1, dir = 0, run = true } })
	check.eq(d.s.mode, "run", "the stick leaves it from 35")
	local b = sim(); b.s.form = 0
	b.step({ roll_pressed = true }); b.to(function(s) return s.gfr >= 40 end, 30); b.step({ roll_pressed = true })
	check.eq(b.s.gfr > 40, true, "base: not before 52")
end)

check.run("limit_cues", function() -- what a client sees start on a drawn motion (cl_limit.lua)
	local st = {}
	local function cue(m, seq, f) return Limit.cue(st, m, seq, f, ref.combat.motion[m]) end
	check.eq(cue("k421", 5, 7.9), nil); local k, late = cue("k421", 5, 9.5); check.eq(k, "raid"); check.near(late, 1.5, 1e-9)
	check.eq(cue("k421", 5, 12), nil, "once"); check.eq(cue("k423", 6, 3), nil)
	check.eq(cue("k421", 7, 8), "raid", "the next throw"); check.eq(cue("k422", 8, 27), "judgment")
	check.eq(cue("k435", 9, 28.2), "charge"); check.eq(cue("k437", 10, 2), "ring"); check.eq(cue("k437", 10, 1), nil, "a correction back")
	check.eq(cue("k437", 10, 5), nil)
	check.eq(cue("k422", 11, 80), nil, "seen first long after it left his hand: not from here")
	check.eq(cue("a300", 12, 10), nil)
end)

check.run("ragnarok_falls_from_rest", function() -- EXE: the end of range 3 starts a new fall, also when he is thrown out of it
	local d = sim(); d.start("ragnarok"); d.at("k435", 90)
	d.y = d.y + 3000; d.s.y = d.y -- (room to fall)
	d.at("k435", 100); d.step(); local y = d.y; d.step()
	check.eq(y - d.y > 0 and y - d.y < 12, true, "the first falling step is small: " .. (y - d.y))
	local prev, more = y - d.y, true
	for _ = 1, 3 do y = d.y; d.step(); more = more and y - d.y > prev; prev = y - d.y end
	check.eq(more, true, "and it speeds up")
end)

-- L1 in Limit Form (D-LIM-23): KH2's fixed table, slots Circle, Triangle, Square, Cross
check.run("limit_shortcut_rows", function()
	local by = {}
	for slot, name in ipairs({ "triangle", "square", "cross", "circle" }) do by[name] = Limit.CMDS[Limit.short_row(slot)].key end
	check.eq(by.circle, "sonic_rave") check.eq(by.triangle, "ars_arcanum") check.eq(by.square, "strike_raid") check.eq(by.cross, "ragnarok")
	local out = {}
	local r = Limit.short_rows({ { id = "sonic_rave", mp = 60, grey = false }, { id = "ars_arcanum", mp = 75, grey = false, below = true },
		{ id = "strike_raid", mp = 65, grey = true, why = "air" }, { id = "ragnarok", mp = 80, grey = false }, { id = "revert", grey = false } }, out)
	check.eq(r, out, "the caller's table") check.eq(#r, 4, "Revert is no shortcut")
	check.eq(r[1].name, Limit.CMDS[1].label) check.eq(r[1].slot, 4, "Circle first") check.eq(r[2].slot, 1) check.eq(r[3].slot, 2) check.eq(r[4].slot, 3)
	check.eq(r[1].state, 0) check.eq(r[2].state, 2, "below the cost: orange") check.eq(r[3].state, 5, "grey") check.eq(r[3].why, "air") check.eq(r[4].cost, 80)
	for i = 1, 4 do check.eq(Limit.short_row(r[i].slot), i, "a button and its row agree") end
	local a = r[1]
	Limit.short_rows({}, out)
	check.eq(out[1], a, "reused") check.eq(out[1].state, 5, "Drive off: grey, never white") check.eq(out[1].name ~= nil, true)
end)
