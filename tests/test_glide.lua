-- Tests for core/glide.lua: KH2's Glide numbers (fmab rows 1..4), its start / end rules, speed, sink and bank side (final task 4).
local check = require("lib.check")
local Glide = require("kh2sora.core.glide")
local M = require("kh2sora.core.movemath")

check.run("glide_speed_curve", function()
	check.near(Glide.speed(0, 1), 1.44, 1e-9, "LV1: 0.09 x 16")
	local v = 0
	for _ = 1, 60 do v = Glide.speed(v, 1) end
	check.near(v, 16, 0.1)
	for _ = 1, 400 do v = Glide.speed(v, 4) end
	check.near(v, 32, 0.01)
	check.near(Glide.speed(40, 1), 1.44 + 40 * 0.91, 1e-9, "faster than the glide: it eases down, no cut")
end)

check.run("glide_sink", function()
	local h = 200
	for _ = 1, 400 do
		h = h - 2 * Glide.sink(h, 2)
		check.eq(h >= 30 - 0.01, true, "LV2 never under FallHeight")
	end
	check.near(h, 30, 0.5)
	h = 200
	local n = 0
	while not Glide.ends(true, h) and n < 1000 do h = h - 2 * Glide.sink(h, 1) n = n + 1 end
	check.eq(Glide.ends(true, h), "floor", "LV1 comes down to the floor")
	check.eq(Glide.sink(1000, 1), 3); check.eq(Glide.sink(1000, 4), 1); check.eq(Glide.sink(nil, 1), 0, "no floor found = height 0 (KH2)")
	check.eq(Glide.sink(20, 2), 0, "below FallHeight: held, not lifted (both ports; GUESS)")
end)

check.run("glide_start_rules", function()
	local function why(mode, gfr, level, floor, form)
		local ok, w = Glide.can_start(mode, gfr, form or 0, level, floor)
		return ok and "ok" or w
	end
	check.eq(why("fall", 0, 1, 50), "low"); check.eq(why("fall", 0, 1, 60), "low", "more than 60"); check.eq(why("fall", 0, 1, 61), "ok")
	check.eq(why("fall", 0, 0, 500), "level"); check.eq(why("fall", 0, 1, nil), "low", "no floor found = height 0 (KH2)")
	-- range 0 / 1 / 2 on the frame (EXE): A003 from 8, E003 from 24, A160 from 4, A212 / E212 from 24
	for _, t in ipairs({ { "jump", 0, 8 }, { "jump", 5, 24 }, { "adodge", 0, 4 }, { "airrecover", 0, 24 }, { "airrecover", 5, 24 } }) do
		check.eq(why(t[1], t[3] - 0.5, 4, 500, t[2]), "mode", t[1] .. " form " .. t[2] .. " before " .. t[3])
		check.eq(why(t[1], t[3], 4, 500, t[2]), "ok", t[1] .. " form " .. t[2] .. " from " .. t[3])
	end
	for _, m in ipairs({ "airattack", "blow", "airflinch", "idle", "land", "glide", "hover" }) do check.eq(why(m, 0, 4, 500), "mode", m) end
end)

check.run("glide_ends", function()
	check.eq(Glide.ends(false, 500), "release"); check.eq(Glide.ends(true, 9.9), "floor"); check.eq(Glide.ends(true, 10), nil)
	check.eq(Glide.ends(true, nil), "floor", "no floor found = height 0 (KH2)")
end)

-- EXE: motion 206 (slot 826, our glide_l) when sin(want - yaw) > 0, else 207: named by the slot, glide_l LIFTS his left side
check.run("glide_bank_sides", function()
	check.eq(Glide.bank(0, 0.5, true), "l"); check.eq(Glide.bank(0, -0.5, true), "r")
	check.eq(Glide.bank(0, 0.1, true), nil, "inside acos 0.98"); check.eq(Glide.bank(0, 0.5, false), nil)
	check.eq(Glide.bank(3.0, -3.0, true), "l", "over the +-pi seam")
	-- as the player sees it: a turn to GMod's left (+45 deg of yaw) lowers his left side = glide_r
	check.eq(Glide.bank(M.cam_yaw(0), M.cam_yaw(45), true), "r")
end)

check.run("glide_level", function()
	local own, base = { 1, 1, 2, 2, 3, 3, 4 }, { 0, 0, 1, 1, 2, 2, 3 }
	for lv = 1, 7 do
		check.eq(Glide.level(5, { [5] = lv }, true), own[lv]); check.eq(Glide.level(0, { [5] = lv }, true), base[lv])
		check.eq(Glide.level(5, { [5] = lv }, false), 0)
	end
	check.eq(Glide.level(1, { [5] = 7 }, true), 0, "Valor does not glide"); check.eq(Glide.level(4, { [5] = 7 }, true), 0)
end)

-- ---------------------------------------------------------------- Loco's modes glide / hover (final task 4)
local Loco = require("kh2sora.core.loco")
local Combo = require("kh2sora.core.combo")
local Stick = require("kh2sora.core.stick")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
Combo.set_data(require("fixtures.combat_ref"))
local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = 8 * g end
Loco.set_root(root)
local FWD, SIDE = Stick.read(0, 1), Stick.read(1, 0)

-- Sora in the air at height y over a floor at 0 (D.floor moves it; D.blind = the floor is not found), levels lv (Final's LV)
local function air(form, lv, y)
	local D = { s = Loco.new(0), y = 0, floor = 0, blind = false, w = nil, x = 0, z = 0 }
	D.s.form = form
	D.base = { drive_on = true, glide_on = true, guard_on = true, roll_level = 3, form_lv = { [1] = 1, [2] = 1, [4] = 1, [5] = lv } }
	function D.step(t)
		local inp = {}
		for k, v in pairs(D.base) do inp[k] = v end
		for k, v in pairs(t or {}) do inp[k] = v end
		if D.w then D.w.floor_dist = not D.blind and D.y - D.floor or nil end
		if inp.attack_pressed then inp.combo_ctx = { targets = {} } end
		local req = Loco.step(D.s, inp, D.w)
		local y0, gnd = D.y, false
		D.x, D.z = D.x + req.move.x, D.z + req.move.z
		if req.air then
			D.y = y0 + req.move.y
			if D.y <= D.floor then D.y, gnd = D.floor, true end
		else
			gnd = y0 - D.floor < 1
		end
		D.w = { on_ground = gnd, got_dz = D.y - y0, req_dz = req.air and req.move.y or 0 }
		return req
	end
	-- up there in Fall
	if y then
		D.s.mode, D.s.y, D.y = "fall", y, y
		D.s.arc = { h = 0, apex = 0, base = y }
		D.w = { on_ground = false, got_dz = 0, req_dz = 0 }
	end
	return D
end
local PRESS, HOLD = { roll_pressed = true, roll_down = true, stick = FWD }, { roll_down = true, stick = FWD }
local function speed(s) return math.sqrt(s.vel.x ^ 2 + s.vel.z ^ 2) end

check.run("loco_glide_starts_and_ends", function()
	local D = air(5, 1, 300)
	local req = D.step(PRESS)
	check.eq(D.s.mode, "glide"); check.eq(req.anim, "glide"); check.eq(req.air, true); check.eq(D.s.ev.glide_start, 1)
	check.eq(D.s.ev.guard_start, nil); check.eq(D.s.ev.roll_refused, nil)
	check.near(speed(D.s), 0.09 * 16, 1e-9); check.near(D.s.vel.y, -3, 1e-9, "LV1 at 300 cm: 4.5 capped at FallMax 3")
	for _ = 1, 60 do D.step(HOLD) end
	check.near(speed(D.s), 16, 0.1); check.eq(D.s.mode, "glide")
	local v = speed(D.s)
	D.step({ stick = FWD })
	check.eq(D.s.mode, "fall"); check.eq(D.s.ev.glide_end, "release"); check.eq(speed(D.s) > 0.9 * v, true, "the speed stays")
	check.eq(D.s.vel.y <= 0, true)
end)

check.run("loco_glide_needs_a_fresh_press", function()
	-- Square held from the ground: no glide; a press at the top: glide
	local D = air(5, 7)
	D.step({})
	D.step({ jump_pressed = true, jump_down = true, roll_down = true })
	for _ = 1, 20 do D.step({ jump_down = true, roll_down = true }); check.eq(D.s.mode == "glide" or D.s.mode == "hover", false) end
	D.step({ jump_down = true, roll_down = true, roll_pressed = true })
	check.eq(D.s.mode, "hover", "also while rising, no stick = hover"); check.eq(D.s.ev.glide_start, 4)
end)

check.run("loco_glide_refused", function()
	local D = air(5, 7, 59)
	D.step(PRESS)
	check.eq(D.s.mode, "fall", "floor too near")
	D = air(0, 1, 500); D.step(PRESS); check.eq(D.s.mode, "fall", "base Sora with Final LV1 has none")
	D = air(0, 3, 500); D.step(PRESS); check.eq(D.s.ev.glide_start, 1, "base = Final's level less one")
	for _, f in ipairs({ 1, 2, 4 }) do D = air(f, 7, 500); D.step(PRESS); check.eq(D.s.mode, "fall", "not form " .. f) end
end)

check.run("loco_glide_hover", function()
	local D = air(5, 3, 400)
	D.s.vel.z = 10
	local req = D.step({ roll_pressed = true, roll_down = true })
	check.eq(D.s.mode, "hover"); check.eq(req.anim, "hover"); check.near(speed(D.s), 9, 1e-9)
	D.step({ roll_down = true }); check.near(speed(D.s), 8.1, 1e-9)
	D.step(HOLD); check.eq(D.s.mode, "glide", "a stick makes it a glide")
	D.step({ roll_down = true }); check.eq(D.s.mode, "glide", "and it stays one without the stick")
end)

check.run("loco_glide_turns_slowly_and_leans", function()
	local D = air(5, 5, 400)
	D.step(PRESS)
	local y0 = D.s.yaw
	local req = D.step({ roll_down = true, stick = SIDE })
	check.near(math.abs(D.s.yaw - y0), 0.10472, 1e-4); check.eq(req.anim, "glide_" .. D.s.bank)
	local want = D.s.want_yaw > D.s.yaw and "l" or "r"
	check.eq(D.s.bank, want)
	for _ = 1, 40 do req = D.step({ roll_down = true, stick = SIDE }) end
	check.eq(D.s.bank, nil, "turned: straight again"); check.eq(req.anim, "glide")
end)

check.run("loco_glide_floor", function()
	-- LV2: sinks toward 30 cm and stays; a step up under him to 5 cm ends it; LV1 comes down to the 10 cm end
	local D = air(5, 3, 200)
	D.step(PRESS)
	for _ = 1, 400 do D.step(HOLD) end
	check.eq(D.s.mode, "glide"); check.near(D.y, 30, 0.6)
	D.floor = 25
	D.step(HOLD)
	check.eq(D.s.mode, "fall"); check.eq(D.s.ev.glide_end, "floor")
	D = air(5, 1, 200)
	D.step(PRESS)
	local why
	for _ = 1, 400 do D.step(HOLD); if D.s.ev.glide_end then why = D.s.ev.glide_end break end end
	check.eq(why, "floor")
	for _ = 1, 10 do D.step(HOLD) end
	check.eq(D.s.mode == "run" or D.s.mode == "land", true, "Square still held: no roll, no Guard: " .. D.s.mode)
end)

check.run("loco_glide_no_floor_found", function()
	local D = air(5, 7, 5000)
	D.blind = true
	D.step(PRESS)
	check.eq(D.s.mode, "fall", "none below = height 0: no start")
	D.blind = false
	D.step(PRESS); check.eq(D.s.mode, "glide"); check.near(D.s.vel.y, -1, 1e-9, "50 m up: LV4's cap")
	D.blind = true
	D.step(HOLD); check.eq(D.s.mode, "fall"); check.eq(D.s.ev.glide_end, "floor")
end)

check.run("loco_glide_switched_off_or_reverted", function()
	local D = air(5, 5, 400)
	D.step(PRESS); for _ = 1, 10 do D.step(HOLD) end
	D.base.glide_on = false
	D.step(HOLD); check.eq(D.s.mode, "fall"); check.eq(D.s.ev.glide_end, "off")
	D = air(5, 5, 400)
	D.step(PRESS)
	D.base.drive = { seq = 1, form = 0 }
	D.step(HOLD); check.eq(D.s.form, 0); check.eq(D.s.mode, "glide", "a Revert: base Sora glides on at his own level"); check.eq(D.s.glv, 2)
	D = air(5, 1, 400)
	D.step(PRESS)
	D.base.drive = { seq = 1, form = 0 }
	D.step(HOLD); check.eq(D.s.mode, "fall", "which is none at LV1"); check.eq(D.s.ev.glide_end, "off")
end)

check.run("loco_glide_cut", function()
	local D = air(0, 7, 400)
	D.step(PRESS)
	D.step({ roll_down = true, stick = FWD, attack_pressed = true })
	check.eq(D.s.mode, "airattack"); check.eq(D.s.ev.glide_end, "cmd"); check.eq(D.s.bank, nil)
	D = air(0, 7, 400)
	D.s.adodge_ok, D.base.adodge_on, D.base.form_lv[4] = true, true, 7
	D.step(PRESS)
	D.step({ roll_down = true, stick = FWD, jump_pressed = true })
	check.eq(D.s.mode, "adodge"); check.eq(D.s.ev.glide_end, "cmd")
	D = air(5, 7, 400)
	D.step(PRESS)
	D.step({ roll_down = true, stick = FWD, jump_pressed = true })
	check.eq(D.s.mode, "glide", "no Aerial Dodge in Final: the glide goes on")
	D.step({ roll_down = true, hit = { react = 3, ks1 = 100, ks2 = 0, dir = { x = 0, z = -1 } } })
	check.eq(D.s.mode, "airflinch"); check.eq(D.s.ev.glide_end, "hit")
end)

check.run("loco_glide_off_is_main", function()
	local function run(on)
		local D = air(0, 7, 900)
		D.base.glide_on = on
		local out = {}
		for i = 1, 120 do
			D.step({ roll_pressed = i % 11 == 3, roll_down = i % 11 > 2, stick = i % 40 < 20 and FWD or nil, attack_pressed = i % 37 == 9 })
			local t = {}
			for k, v in pairs(Pack.pack(D.s)) do t[#t + 1] = k .. "=" .. tostring(v) end
			table.sort(t)
			out[i] = table.concat(t, " ")
		end
		return out
	end
	local a, b = run(nil), run(false)
	for i = 1, 120 do check.eq(a[i], b[i]); check.eq(a[i]:find("gbank_l=true", 1, true), nil) end
end)

check.run("loco_glide_packs", function()
	for _, b in ipairs({ "l", "r", false }) do
		local s = Loco.new(0)
		s.mode, s.bank = "glide", b or nil
		local u = Pack.unpack(Pack.pack(s))
		check.eq(u.mode, "glide"); check.eq(u.bank, b or nil)
	end
	check.eq(Pack.mode_name(26), "glide"); check.eq(Pack.mode_name(27), "hover"); check.eq(Pack.mode_name(25), "qrun_end"); check.eq(Pack.mode_name(23), "cast")
end)

check.run("glide_motions", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "fall", 10, 0)
	local r = AnimPick.track(tr, "glide", 0, 0, "glide")
	check.eq(r.seq, "glide_b16"); check.eq(r.frame, 0)
	r = AnimPick.track(tr, "glide", 20, 0.5, "glide_l"); check.eq(r.base, "glide_l"); check.eq(r.blend_gfr, 16); check.eq(r.frame, 0, "the lean starts now")
	r = AnimPick.track(tr, "glide", 30, 0.5, "glide_l"); check.near(r.frame, 10, 1e-9)
	r = AnimPick.track(tr, "glide", 90.5, 0, "glide_l"); check.near(r.frame, 10, 1e-9, "loops over 60")
	r = AnimPick.track(tr, "hover", 99, 0); check.eq(r.seq, "hover_b16"); check.eq(r.frame, 99)
	r = AnimPick.track(tr, "fall", 0, 0); check.eq(r.seq, "fall_b16")
	check.eq(AnimPick.alias("glide_l", function(n) return n == "fall" end), "fall", "a model from before the Glide")
end)

check.run("loco_glide_waits_for_the_free_range", function()
	for _, t in ipairs({ { 5, 24 }, { 0, 8 } }) do
		local first
		for press = 2, 20 do
			local D = air(t[1], 7)
			D.base.no_floor = nil
			D.step({}); D.step({ jump_pressed = true, jump_down = true })
			for _ = 2, press do D.step({ jump_down = true }) end
			D.floor = -500 -- far enough below
			D.step({ jump_down = true, roll_pressed = true, roll_down = true })
			if D.s.mode == "hover" then first = press break end
		end
		check.eq(first ~= nil and 2 * first >= t[2] - 2 and 2 * first <= t[2] + 4, true, "form " .. t[1] .. " first start on step " .. tostring(first))
	end
	local D = air(0, 7, 500)
	D.s.mode, D.s.gfr = "airrecover", 10
	D.step(PRESS); check.eq(D.s.mode, "airrecover", "A212 before GFR 24")
	D.s.gfr = 22
	D.step(PRESS); check.eq(D.s.mode, "glide", "from 24")
end)
