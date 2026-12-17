-- Tests for core/aerialrec.lua and Loco's `airrecover` mode (aerial recovery plan task 2). KH2's Aerial Recovery: a jump
-- press 16+ GFR into an airborne blow flips Sora upright (A212, slot 162): a fresh 100 cm arc, 10 cm/GFR along the stick,
-- NO_HIT GFR 0..16, 30 GFR then Fall. Blow = Loco.hit react 4 at rest, so the blow's GFR is 2 x the steps taken.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")
local Pack = require("kh2sora.core.loco_pack")
local AerialRec = require("kh2sora.core.aerialrec")

Loco.Combo.set_data(require("fixtures.combat_ref"))
Loco.set_root(require("fixtures.root_ref"))

local DEF = 32767
local RIGHT = Stick.read(1, 0) -- dir +pi/2: with cam yaw 0 the world +x
local FWD = Stick.read(0, 1) -- world +z
local PRESS = { jump_pressed = true, jump_down = true, aerialrec = true }

-- the flat-floor toy mover of tests/test_hurt.lua, with an optional ceiling for the feet height
local function mover(B, req, ceil)
	local m = req.move
	local y0 = B.y
	local y, gnd = y0, false
	if req.air then
		y = y0 + m.y
		if ceil and y > ceil then y = ceil end
		if y <= 0 then y, gnd = 0, true end
	else
		y, gnd = 0, true
	end
	B.x, B.z, B.y = B.x + m.x, B.z + m.z, y
	return { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
end

local function merge(a, b)
	local t = {}
	for k, v in pairs(a or {}) do t[k] = v end
	for k, v in pairs(b or {}) do t[k] = v end
	return t
end

local function go(s, B, w, n, input, ceil)
	local req
	for _ = 1, n do
		req = Loco.step(s, input or {}, w)
		w = mover(B, req, ceil)
	end
	return w, req
end

local function hit(s, react, dir)
	return Loco.hit(s, { react = react, ks1 = DEF, ks2 = DEF, dir = dir or { x = 0, z = 1 }, low = false })
end

-- a blow at rest, then n steps with no press (blow GFR 2n)
local function blow(n, dir, input)
	local s, B, w = Loco.new(0), { x = 0, y = 0, z = 0 }, { on_ground = true, got_dz = 0, req_dz = 0 }
	hit(s, 4, dir)
	w = go(s, B, w, n, input)
	return s, B, w
end

-- a recovery started at blow GFR 16 (8th step); returns after the start step
local function recovered(extra, dir)
	local s, B, w = blow(7, dir)
	w = go(s, B, w, 1, merge(PRESS, extra))
	return s, B, w
end

-- ---------------------------------------------------------------- pure rules
check.run("aerialrec_gate_pure: off / mode / early / ok", function()
	check.eq(AerialRec.gate("blow", 16, true), true)
	check.eq(select(2, AerialRec.gate("blow", 16, true)), nil)
	check.eq(AerialRec.gate("blow", 30, true), true)
	check.eq(select(2, AerialRec.gate("blow", 15, true)), "early")
	check.eq(select(2, AerialRec.gate("blow", 14, true)), "early")
	check.eq(select(2, AerialRec.gate("blowland", 20, true)), "mode")
	check.eq(select(2, AerialRec.gate("airflinch", 20, true)), "mode")
	check.eq(select(2, AerialRec.gate("flinch", 20, true)), "mode")
	check.eq(select(2, AerialRec.gate("blow", 20, false)), "off")
	check.eq(select(2, AerialRec.gate("blow", 20, nil)), "off")
	check.eq(AerialRec.gate("blow", 20, false), false)
end)

check.run("aerialrec_no_hit_left_pure: max(0, 16 - gfr): the end is out (EXE)", function()
	check.eq(AerialRec.no_hit_left(0), 16)
	check.eq(AerialRec.no_hit_left(15), 1)
	check.eq(AerialRec.no_hit_left(16), 0)
	check.eq(AerialRec.no_hit_left(30), 0)
end)

-- ---------------------------------------------------------------- the trigger
check.run("gate_14_16: GFR 14 refused (lost, no buffer), GFR 16 recovers", function()
	local s, B, w = blow(6)
	check.eq(s.gfr, 12)
	w = go(s, B, w, 1, PRESS)
	check.eq(s.gfr, 14)
	check.eq(s.mode, "blow")
	check.eq(s.ev.airrec_refused, "early")
	check.eq(s.ev.airrec_start, nil)
	go(s, B, w, 1, { jump_down = true, aerialrec = true })
	check.eq(s.mode, "blow", "the early press is lost")
	check.eq(s.gfr, 16)
	local s2 = recovered()
	check.eq(s2.mode, "airrecover")
	check.eq(s2.gfr, 0)
	check.eq(s2.ev.airrec_start, 16)
	check.eq(s2.ev.airrec_refused, nil)
	check.eq(s2.ev.jump_start, nil, "not a jump")
end)

check.run("refusals: blowland / airflinch = mode, off at 16, ground flinch no event", function()
	-- blowland before its free GFR 40: refused "mode"; from 40 the normal jump (as on main), no refusal event
	local s, B, w = blow(1)
	local n = 0
	while s.mode ~= "blowland" and n < 100 do w = go(s, B, w, 1); n = n + 1 end
	check.eq(s.mode, "blowland")
	w = go(s, B, w, 1, PRESS)
	check.eq(s.mode, "blowland")
	check.eq(s.ev.airrec_refused, "mode")
	while s.gfr < 38 do w = go(s, B, w, 1) end
	check.eq(s.mode, "blowland")
	go(s, B, w, 1, PRESS)
	check.eq(s.mode, "jump")
	check.eq(s.ev.jump_start, true)
	check.eq(s.ev.airrec_refused, nil)
	-- airflinch (react 3 in the air)
	local s2, B2, w2 = blow(4)
	check.eq(hit(s2, 3), "airflinch")
	w2 = go(s2, B2, w2, 9)
	check.eq(s2.mode, "airflinch")
	go(s2, B2, w2, 1, PRESS)
	check.eq(s2.mode, "airflinch")
	check.eq(s2.ev.airrec_refused, "mode")
	-- feature / ability off at GFR 16
	local s3, B3, w3 = blow(7)
	go(s3, B3, w3, 1, { jump_pressed = true, jump_down = true, aerialrec = false })
	check.eq(s3.mode, "blow")
	check.eq(s3.ev.airrec_refused, "off")
	-- a ground flinch: not a recovery press at all
	local s4, B4, w4 = Loco.new(0), { x = 0, y = 0, z = 0 }, { on_ground = true, got_dz = 0, req_dz = 0 }
	hit(s4, 3)
	go(s4, B4, w4, 1, PRESS)
	check.eq(s4.mode, "flinch")
	check.eq(s4.ev.airrec_refused, nil)
end)

check.run("land_step_press: a press on the step whose world reports the landing = blowland (refused)", function()
	local s, B, w = blow(1)
	local n = 0
	while not w.on_ground and n < 100 do w = go(s, B, w, 1); n = n + 1 end
	check.eq(s.mode, "blow", "landing not collided yet")
	check.eq(s.gfr >= 16, true)
	go(s, B, w, 1, PRESS)
	check.eq(s.mode, "blowland")
	check.eq(s.ev.landed, true)
	check.eq(s.ev.airrec_refused, "mode")
end)

-- ---------------------------------------------------------------- the move
check.run("arc_100: a fresh 100 cm arc from the press height; vel.y follows Loco.arc_at", function()
	local s, B, w = blow(7)
	local y0 = B.y
	check.eq(y0 > 50, true)
	local req
	w, req = go(s, B, w, 1, PRESS)
	check.eq(s.mode, "airrecover")
	check.eq(req.anim, "airrecover")
	check.eq(req.air, true)
	local peak = B.y
	local n = 0
	while s.mode ~= "land" and n < 100 do
		local air0 = s.air
		w = go(s, B, w, 1)
		if s.mode == "airrecover" then
			local d = Loco.arc_at(s.arc, s.air) - Loco.arc_at(s.arc, air0)
			if math.abs(d) > 1e-9 then
				check.eq(s.vel.y > 0, d > 0, "vel.y direction at gfr " .. s.gfr)
			end
		end
		peak = math.max(peak, B.y)
		n = n + 1
	end
	check.near(peak - y0, 100, 0.5, "peak over the press height")
	check.eq(s.mode, "land")
end)

check.run("horizontal_stick: 10 cm/GFR along the stick, facing snaps; no stick = 0, facing kept", function()
	local s, B, w = blow(7)
	local x0 = B.x
	w = go(s, B, w, 1, merge(PRESS, { stick = RIGHT, cam_yaw = 0 }))
	check.eq(s.mode, "airrecover")
	check.near(s.vel.x, 10, 1e-6)
	check.near(s.vel.z, 0, 1e-6)
	check.near(s.yaw, math.pi / 2, 1e-9)
	check.near(s.want_yaw, math.pi / 2, 1e-9)
	check.near(B.x - x0, 20, 1e-6, "the start step moves the full 10 cm/GFR (no brake)")
	go(s, B, w, 1, { stick = RIGHT, cam_yaw = 0 })
	check.near(s.vel.x, 9.5, 1e-6, "intent zeroed: air brake x0.95")
	-- no stick: no horizontal speed, the blow's facing kept
	local s2 = recovered(nil, { x = -1, z = 0 })
	check.near(s2.yaw, -math.pi / 2, 1e-9)
	check.eq(s2.vel.x, 0)
	check.eq(s2.vel.z, 0)
	check.near(s2.want_yaw, -math.pi / 2, 1e-9)
end)

check.run("intent_zero_until_24: the stick does not steer before GFR 24, air control from 24", function()
	local s, B, w = recovered({ stick = RIGHT, cam_yaw = 0 })
	local seen24 = false
	for _ = 1, 20 do
		w = go(s, B, w, 1, { stick = FWD, cam_yaw = 0 })
		if s.mode ~= "airrecover" then break end
		if s.gfr < 24 then
			check.near(s.vel.z, 0, 1e-9, "gfr " .. s.gfr) -- (10 x cos(pi/2) rounding only)
			check.near(s.yaw, math.pi / 2, 1e-9, "no turn gfr " .. s.gfr)
		else
			check.eq(s.vel.z > 0.1, true, "steers at gfr " .. s.gfr)
			seen24 = true
			break
		end
	end
	check.eq(seen24, true)
end)

-- ---------------------------------------------------------------- invulnerability
check.run("iframes_both_clocks: NO_HIT 0..16 (hits refused), the first hit seen at its end lands", function()
	for _, c in ipairs({ { false, { 0, 2, 4, 6, 8, 10, 12, 14 }, 16 }, { true, { 0, 3, 5, 7, 9, 11, 13, 15 }, 17 } }) do
		local kq = c[1]
		local s, B, w = blow(0)
		while s.gfr < 14 do w = go(s, B, w, 1, { kh2clock = kq }) end
		w = go(s, B, w, 1, merge(PRESS, { kh2clock = kq }))
		check.eq(s.mode, "airrecover", "clock " .. tostring(kq))
		check.eq(s.iframes, 16)
		local refused, landed = {}, nil
		for _ = 1, 30 do
			local g = s.gfr
			w = go(s, B, w, 1, { kh2clock = kq,
				hit = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false } })
			if s.hit_result == false then
				refused[#refused + 1] = g
			else
				check.eq(s.hit_result, "airflinch")
				landed = g
				break
			end
		end
		check.eq(#refused, #c[2], "refused count, clock " .. tostring(kq))
		for i, g in ipairs(c[2]) do check.eq(refused[i], g, "refused #" .. i) end
		check.eq(landed, c[3], "first hit that lands, clock " .. tostring(kq))
		check.eq(s.mode, "airflinch")
		check.eq(s.iframes, 0)
	end
end)

check.run("fall_at_30: A212 plays 30 GFR, then Fall, then the normal Land", function()
	for _, c in ipairs({ { false, 28 }, { true, 29 } }) do
		local kq = c[1]
		local s, B, w = recovered({ kh2clock = kq })
		local last
		for _ = 1, 40 do
			last = s.gfr
			w = go(s, B, w, 1, { kh2clock = kq })
			if s.mode ~= "airrecover" then break end
		end
		check.eq(last, c[2], "last airrecover gfr, clock " .. tostring(kq))
		check.eq(s.mode, "fall")
		check.eq(s.iframes, 0)
		local n = 0
		while s.mode == "fall" and n < 200 do w = go(s, B, w, 1, { kh2clock = kq }); n = n + 1 end
		check.eq(s.mode, "land")
	end
end)

check.run("blow_restarts: a blow after GFR 16 restarts the blow; 16 GFR later it recovers again", function()
	local s, B, w = recovered()
	w = go(s, B, w, 9)
	check.eq(s.gfr, 18)
	check.eq(s.mode, "airrecover")
	check.eq(hit(s, 4, { x = 1, z = 0 }), "blow")
	check.eq(s.mode, "blow")
	check.eq(s.gfr, 0)
	check.eq(s.blow_air, true)
	w = go(s, B, w, 7, { jump_pressed = true, jump_down = true, aerialrec = true }) -- 2..14: all early
	check.eq(s.mode, "blow")
	check.eq(s.ev.airrec_refused, "early")
	go(s, B, w, 1, PRESS)
	check.eq(s.mode, "airrecover")
	check.eq(s.ev.airrec_start, 16)
end)

-- ---------------------------------------------------------------- commands
check.run("commands: no jump, no roll / guard; attack from GFR 24 and in the Fall after", function()
	-- jump presses every step: nothing until Fall (no air jump, no second recovery: no_second)
	local s, B, w = recovered()
	local mseq = s.mseq
	for _ = 1, 14 do
		w = go(s, B, w, 1, PRESS)
		check.eq(s.mode, "airrecover", "gfr " .. s.gfr)
		check.eq(s.ev.jump_start, nil)
		check.eq(s.ev.airrec_start, nil)
	end
	check.eq(s.mseq, mseq, "one motion instance")
	-- roll / guard presses
	local s2, B2, w2 = recovered()
	for _ = 1, 5 do
		w2 = go(s2, B2, w2, 1, { roll_pressed = true, roll_level = 1, guard_on = true, stick = FWD, cam_yaw = 0 })
		check.eq(s2.mode, "airrecover")
		check.eq(s2.ev.roll_start, nil)
	end
	w2 = go(s2, B2, w2, 1, { roll_pressed = true, roll_level = 1, guard_on = true })
	check.eq(s2.mode, "airrecover")
	check.eq(s2.ev.guard_start, nil)
	-- attack: refused at 22, an air combo at 24
	local s3, B3, w3 = recovered()
	w3 = go(s3, B3, w3, 10)
	check.eq(s3.gfr, 20)
	w3 = go(s3, B3, w3, 1, { attack_pressed = true })
	check.eq(s3.gfr, 22)
	check.eq(s3.mode, "airrecover")
	go(s3, B3, w3, 1, { attack_pressed = true })
	check.eq(s3.mode, "airattack")
	check.eq(s3.ev.swing_start, true)
	-- attack in the Fall after
	local s4, B4, w4 = recovered()
	while s4.mode == "airrecover" do w4 = go(s4, B4, w4, 1) end
	check.eq(s4.mode, "fall")
	go(s4, B4, w4, 1, { attack_pressed = true })
	check.eq(s4.mode, "airattack")
end)

check.run("no_second: a jump press at GFR >= 16 of the recovery stays airrecover", function()
	local s, B, w = recovered()
	w = go(s, B, w, 8)
	check.eq(s.gfr, 16)
	go(s, B, w, 1, PRESS)
	check.eq(s.mode, "airrecover")
	check.eq(s.gfr, 18)
	check.eq(s.ev.airrec_start, nil)
	check.eq(s.ev.airrec_refused, nil)
end)

-- ---------------------------------------------------------------- Review Focus 3-5
check.run("ceiling: the arc restarts at h 0, A212 plays on to 30, then Fall", function()
	local s, B, w = blow(7)
	local ceil = B.y + 48 -- the move made at GFR 4 is stopped: got / asked < CeilingStop, reported on the GFR 6 step
	w = go(s, B, w, 1, PRESS, ceil)
	check.eq(s.mode, "airrecover")
	local ceil_gfr, last
	for _ = 1, 30 do
		last = s.gfr
		w = go(s, B, w, 1, nil, ceil)
		if s.ev.ceiling and not ceil_gfr then
			ceil_gfr = s.gfr
			check.eq(s.mode, "airrecover")
			check.eq(s.arc.h, 0)
		end
		if s.mode ~= "airrecover" then break end
	end
	-- the jump's window hopMin < air < apex: the GFR 6 report (air 6) is not taken, the next stop at GFR 8 is
	check.eq(ceil_gfr, 8)
	check.eq(last, 28)
	check.eq(s.mode, "fall")
end)

check.run("early_land: a floor found under him before GFR 16 = Land at once, iframes zeroed", function()
	local s, B, w = recovered()
	w = go(s, B, w, 1)
	check.eq(s.gfr, 2)
	check.eq(s.iframes > 0, true)
	-- a scripted world: the move found a floor right under him with no vertical gain (a ledge / a crawl space). The flat
	-- toy floor cannot land a 100 cm arc before its apex (GFR 22), a real map can.
	local req = Loco.step(s, {}, { on_ground = true, got_dz = 0, req_dz = 10 })
	check.eq(s.mode, "land")
	check.eq(s.ev.landed, true)
	check.eq(s.iframes, 0)
	check.eq(req.air, false)
	check.eq(hit(s, 3), "flinch", "Land has no NO_HIT")
end)

check.run("toggle_mid: feature / ability off from GFR 4 on: the running A212 plays out, iframes unchanged", function()
	local function run(off_from)
		local s, B, w = recovered()
		local rows = {}
		for i = 1, 20 do
			local on = not (off_from and s.gfr + 2 >= off_from)
			w = go(s, B, w, 1, { jump_pressed = true, jump_down = true, aerialrec = on })
			rows[i] = { mode = s.mode, gfr = s.gfr, iframes = s.iframes, y = B.y }
		end
		return rows
	end
	local a, b = run(nil), run(4)
	local fell = false
	for i = 1, #a do
		for _, k in ipairs({ "mode", "gfr", "iframes", "y" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		if a[i].mode == "fall" then fell = true end
	end
	check.eq(fell, true, "reached Fall")
end)

check.run("feature_off_parity: aerialrec false / nil with jump presses = the run with no presses", function()
	local function run(input)
		local s, B, w = Loco.new(0), { x = 0, y = 0, z = 0 }, { on_ground = true, got_dz = 0, req_dz = 0 }
		hit(s, 4, { x = 0.6, z = 0.8 })
		local rows = {}
		for i = 1, 80 do
			if s.mode == "blowland" and s.gfr >= 38 then break end
			w = go(s, B, w, 1, input)
			rows[i] = { pack = Pack.pack(s), x = B.x, y = B.y, z = B.z, mode = s.mode }
		end
		return rows
	end
	local base = run({})
	local off = run({ jump_pressed = true, jump_down = true, aerialrec = false })
	local main = run({ jump_pressed = true, jump_down = true })
	check.eq(#off, #base)
	check.eq(#main, #base)
	local landed = false
	for i = 1, #base do
		for _, other in ipairs({ off, main }) do
			for k, v in pairs(base[i].pack) do
				check.eq(other[i].pack[k], v, k .. " step " .. i)
			end
			check.eq(other[i].y, base[i].y)
		end
		if base[i].mode == "blowland" then landed = true end
	end
	check.eq(landed, true, "the run reached the blow landing")
end)

-- loco.lua includes core/aerialrec.lua on clients too: it must be sent (a missing AddCSLuaFile broke MP clients before)
check.run("aerialrec_sent_to_clients", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	check.eq(init:find('\n%s*AddCSLuaFile%("kh2sora/core/aerialrec%.lua"%)') ~= nil, true, "AddCSLuaFile aerialrec.lua")
	local g = assert(io.open("addon/kh2sora/lua/kh2sora/core/loco.lua", "rb"))
	local loco = g:read("*a")
	g:close()
	check.eq(loco:find('include("kh2sora/core/aerialrec.lua")', 1, true) ~= nil, true, "loco includes it")
end)

-- Task 3: the parry bubble (GUESS: no attack collision in GMod; a melee source within aerialRecParryR of the bubble)
local DMG = require("kh2sora.core.guard").DMG
local AIRREC = { mode = "airrecover", gfr = 5 }

check.run("parry_window_edges", function()
	check.eq(AerialRec.parry_window("airrecover", 0), true)
	check.eq(AerialRec.parry_window("airrecover", 15), true)
	check.eq(AerialRec.parry_window("airrecover", 16), false, "the end is out")
	check.eq(AerialRec.parry_window("blow", 5), false)
	check.eq(AerialRec.parry_window("fall", 5), false)
end)

check.run("parry_melee_near", function()
	check.eq((AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true, dist = 50 })), "repel")
	check.eq((AerialRec.parry(AIRREC, { type = DMG.SLASH, has_source = true, dist = 50 })), "repel")
	local r, why = AerialRec.parry(AIRREC, { type = DMG.BULLET, has_source = true, dist = 50 })
	check.eq(r, nil)
	check.eq(why, "notmelee")
	r, why = AerialRec.parry(AIRREC, { type = DMG.CLUB + DMG.BLAST, has_source = true, combo = false, dist = 50 })
	check.eq(r, nil)
	check.eq(why, "unblockable")
	check.eq((AerialRec.parry(AIRREC, { type = 0, has_source = true, combo = true, dist = 50 })), "repel")
	r, why = AerialRec.parry({ mode = "airrecover", gfr = 17 }, { type = DMG.CLUB, has_source = true, dist = 50 })
	check.eq(why, "nowindow")
end)

check.run("parry_far", function()
	local r, why = AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true, dist = 81 })
	check.eq(r, nil)
	check.eq(why, "far")
	r, why = AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true })
	check.eq(r, nil)
	check.eq(why, "far")
	check.eq((AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true, dist = 80 })), "repel")
end)

check.run("parry_nosource", function()
	local r, why = AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = false, dist = 10 })
	check.eq(r, nil)
	check.eq(why, "nosource")
end)

check.run("parry_all_round", function()
	-- no facing input: the same answer whatever side the attacker is on
	local a = AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true, dist = 60, dx = 1, dy = 0 })
	local b = AerialRec.parry(AIRREC, { type = DMG.CLUB, has_source = true, dist = 60, dx = -1, dy = 0 })
	check.eq(a, "repel")
	check.eq(b, "repel")
end)

check.run("parry_of_the_drive_in", function() -- formroot: the same attack row 124, its own sphere, no window
	local hit = { type = 128, has_source = true, dist = 120 }
	check.eq(AerialRec.parry({ mode = "drive", gfr = 30, r = 150 }, hit), "repel")
	check.eq(AerialRec.parry({ mode = "entry", gfr = 2, r = 80 }, hit), nil)
	check.eq(AerialRec.parry({ mode = "drive", gfr = 30 }, hit), nil)
end)
