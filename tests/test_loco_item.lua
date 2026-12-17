-- Loco mode "item" = KH2's A110 (items plan task 3). Made-up floor, no game.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
local Params = require("kh2sora.core.params")

local FLOOR = { on_ground = true, got_dz = 0, req_dz = 0 }
local function input(o)
	local i = { stick = { mag = 0, dir = 0 }, cam_yaw = 0, guard_on = true }
	for k, v in pairs(o or {}) do i[k] = v end
	return i
end
local RUN = { mag = 1, dir = 0, run = true }
local function steps(s, n, o)
	for _ = 1, n do Loco.step(s, input(o), FLOOR) end
	return s
end

check.run("test_loco_item_start", function()
	local s = steps(Loco.new(0), 5, { stick = RUN })
	check.eq(s.mode, "run")
	local req = Loco.step(s, input({ stick = RUN, item = 3 }), FLOOR)
	check.eq(s.mode, "item"); check.eq(s.ev.item_start, 3); check.eq(s.ev.item_refused, nil)
	check.eq(req.move.x, 0, "he stops at once"); check.eq(req.move.z, 0); check.eq(s.vel.x, 0); check.eq(s.vel.z, 0)
end)
check.run("test_loco_item_new_instance", function() -- the sound and the pose start again
	local s = Loco.new(0); local seq = s.mseq
	Loco.step(s, input({ item = 1 }), FLOOR); check.eq(s.mseq, seq + 1); check.eq(s.gfr, 0)
end)
check.run("test_loco_item_ends", function()
	local s = Loco.new(0); Loco.step(s, input({ item = 1 }), FLOOR)
	local step = Params.physStep.value
	steps(s, 50 / step - 1); check.eq(s.mode, "item", "GFR 48"); steps(s, 1); check.eq(s.mode, "idle", "GFR 50")
end)
check.run("test_loco_item_free_range", function() -- DATA slot 38: range 2 from 36
	local s = Loco.new(0); Loco.step(s, input({ item = 1 }), FLOOR)
	steps(s, 17, { stick = RUN }); check.eq(s.gfr, 34); check.eq(s.mode, "item", "the stick does nothing before 36")
	check.eq(s.vel.z, 0)
	steps(s, 1, { stick = RUN }); check.eq(s.mode, "run", "36: it leaves")
	for _, o in ipairs({ { jump_pressed = true, jump_down = true }, { roll_pressed = true }, { item = 2 } }) do
		s = Loco.new(0); Loco.step(s, input({ item = 1 }), FLOOR)
		steps(s, 10); Loco.step(s, input(o), FLOOR); check.eq(s.mode, "item"); check.eq(s.ev.jump_start, nil); check.eq(s.ev.guard_start, nil)
		check.eq(s.ev.item_refused, o.item and "busy" or nil)
		steps(s, 7); Loco.step(s, input(o), FLOOR)
		check.eq(s.ev.jump_start or s.ev.guard_start or s.ev.item_start ~= nil, true, "free at 38")
	end
end)
check.run("test_loco_item_air", function()
	local s = Loco.new(0)
	Loco.step(s, input({ jump_pressed = true, jump_down = true }), FLOOR)
	for _ = 1, 6 do Loco.step(s, input({ jump_down = true }), { on_ground = false, got_dz = 5, req_dz = 5 }) end
	local m = s.mode
	Loco.step(s, input({ item = 1 }), { on_ground = false, got_dz = 5, req_dz = 5 })
	check.eq(s.ev.item_refused, "air"); check.eq(s.ev.item_start, nil); check.eq(s.mode == "item", false); check.eq(m, "jump")
	s = Loco.new(0) -- the floor went in this very step: walk-off first
	Loco.step(s, input({ item = 1 }), { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s.ev.item_refused, "air"); check.eq(s.mode, "fall")
end)
check.run("test_loco_item_jump_wins", function() -- one command a step
	local s = Loco.new(0); Loco.step(s, input({ item = 1, jump_pressed = true, jump_down = true }), FLOOR)
	check.eq(s.mode, "jump"); check.eq(s.ev.item_refused, "busy")
end)
check.run("test_loco_item_lock", function() -- trigger 16 DISABLE_COMMAND_TIME (+0xb94)
	local s = Loco.new(0); s.cmd_lock = 8
	Loco.step(s, input({ item = 1 }), FLOOR); check.eq(s.ev.item_refused, "busy")
end)
check.run("test_loco_item_hit", function()
	local s = Loco.new(0); Loco.step(s, input({ item = 1 }), FLOOR); steps(s, 5)
	Loco.step(s, input({ hit = { react = 3, ks1 = 32767, ks2 = 32767, dir = { x = 0, z = 1 }, low = false } }), FLOOR)
	check.eq(s.mode, "flinch")
	Loco.step(s, input({ item = 1 }), FLOOR); check.eq(s.ev.item_refused, "busy")
end)
check.run("test_loco_item_walkoff", function()
	local s = Loco.new(0); Loco.step(s, input({ item = 1 }), FLOOR); steps(s, 3)
	Loco.step(s, input(), { on_ground = false, got_dz = 0, req_dz = 0 }); check.eq(s.mode, "fall")
end)
check.run("test_loco_item_state", function() -- what sh_items.lua's gate reads before the step
	local s = Loco.new(0)
	local g, b = Loco.item_state(s); check.eq(g, true); check.eq(b, false)
	s.mode, s.gfr = "guard", 10; g, b = Loco.item_state(s); check.eq(g, true); check.eq(b, true)
	s.gfr = 52; g, b = Loco.item_state(s); check.eq(b, false, "the Guard's free frame")
	s.mode = "fall"; g = Loco.item_state(s); check.eq(g, false)
	s.mode = "blow"; g = Loco.item_state(s); check.eq(g, false)
	s.mode, s.cmd_lock = "idle", 4; g, b = Loco.item_state(s); check.eq(b, true)
end)
check.run("test_pack_item_mode", function()
	local s = Loco.new(0.5); Loco.step(s, input({ item = 2 }), FLOOR)
	local b = Pack.unpack(Pack.pack(s)); check.eq(b.mode, "item"); check.eq(b.gfr, s.gfr); check.eq(b.mseq, s.mseq)
	check.eq(Pack.mode_id("idle"), 1, "old ids kept"); check.eq(Pack.mode_id("entry"), 20)
end)
check.run("test_animpick_item", function()
	local r = AnimPick.pick({ mode = "item", gfr = 18, from = "run" })
	check.eq(r.seq, "item", "a cut"); check.near(r.frame, 18, 1e-6); check.near(r.cycle, 18 / 50, 1e-6)
	check.eq(AnimPick.pick({ mode = "item", gfr = 80, from = "item" }).cycle, 1, "the end holds")
	check.eq(AnimPick.pick({ mode = "idle", gfr = 0, from = "item" }).seq, "idle", "a cut")
	check.eq(AnimPick.pick({ mode = "run", gfr = 0, from = "item" }).seq, "run_b8")
end)
