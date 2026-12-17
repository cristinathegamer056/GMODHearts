-- Tests for core/loco.lua's mode `cast` (magic task 7): the Magic command in the Loco step, the cast frame, the air cast's hop
-- and hold, the cuts, the turns, Blizzard's recoil; core/loco_pack.lua / animpick.lua with it. Data: tests/fixtures
-- (combat_ref + magic_ref). One Loco step = 2 GFR.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Pack = require("kh2sora.core.loco_pack")
local AnimPick = require("kh2sora.core.animpick")
local Stick = require("kh2sora.core.stick")
local Params = require("kh2sora.core.params")
local ref = require("fixtures.combat_ref")
local magic = require("fixtures.magic_ref")

local motion = {}
for k, v in pairs(ref.motion) do motion[k] = v end
for k, v in pairs(magic.combat) do motion[k] = v end
motion.a160 = { frames = 12, free_from = 4 } -- DATA slot 810 (gen/combat.lua, master task 2)
motion.item = { frames = 50, free_from = 36 } -- DATA slot 38, as the real gen/combat.lua has it
Loco.Combo.set_data({ ptya = ref.ptya, motion = motion })
Loco.set_root(require("fixtures.root_ref"))
Loco.Magic.set_data(magic)

local LIST = { "fire", "blizzard", "thunder", "cure" }
local FIRE, BLIZ, THUN, CURE = 1, 2, 3, 4
local GROUND = { on_ground = true, got_dz = 0, req_dz = 0 }

-- input with the feature on; o = fields on top, m = input.magic fields on top
local function I(o, m)
	local i = { magic = { on = true, level = 1, spells = LIST, charging = false, mp = 100 } }
	for k, v in pairs(o or {}) do i[k] = v end
	for k, v in pairs(m or {}) do i.magic[k] = v end
	return i
end

local function cast(slot, o, m)
	local s = Loco.new(0)
	Loco.step(s, I(), GROUND)
	local i = I(o, m)
	i.cast_slot = slot
	return s, Loco.step(s, i, GROUND)
end

-- a body in the air over a floor at 0 (nil = none): -> step(input) -> request
local function sky(s, y, floor)
	local B = { y = y, x = 0, z = 0 }
	local w = { on_ground = false, got_dz = 0, req_dz = 0 }
	return function(i)
		local req = Loco.step(s, i or I(), w)
		local y0 = B.y
		B.y = y0 + req.move.y
		B.x, B.z = B.x + req.move.x, B.z + req.move.z
		local gnd = not req.air and w.on_ground
		if floor and B.y <= floor then B.y, gnd = floor, true end
		w = { on_ground = gnd, got_dz = B.y - y0, req_dz = req.air and req.move.y or 0 }
		return req
	end, B
end

local function falling(y)
	local s = Loco.new(0)
	s.mode, s.gfr, s.y, s.air = "fall", 20, y, 20
	s.arc = { h = 0, apex = 0, base = y + 0.5 * Params.gravity.value * 400 }
	return s
end

check.run("loco_cast_ground", function()
	local s, req = cast(FIRE, { stick = Stick.read(0, 1) })
	check.eq(s.mode, "cast"); check.eq(s.atk, "m056"); check.eq(s.gfr, 0); check.eq(req.anim, "m056")
	check.eq(s.ev.cast_start.spell, "fire"); check.eq(s.ev.cast_start.motion, "m056")
	check.eq(s.ev.cast_start.fin, false); check.eq(s.ev.cast_start.air, false); check.eq(s.ev.cast_start.voice, 7)
	check.eq(s.ev.swing_start, nil, "not a swing"); check.eq(s.swing, 1); check.eq(s.d74, 1)
	local shots, at = 0, nil
	for _ = 1, 39 do
		req = Loco.step(s, I({ stick = Stick.read(0, 1) }), GROUND)
		check.eq(s.mode, "cast", "GFR " .. s.gfr)
		check.eq(req.move.x == 0 and req.move.z == 0 and req.air == false, true, "Sora stands, GFR " .. s.gfr)
		if s.ev.cast_shot then
			shots, at = shots + 1, s.gfr
			check.eq(s.ev.cast_shot.spell, "fire"); check.eq(s.ev.cast_shot.lv, 1); check.eq(s.ev.cast_shot.fin, false)
			check.eq(s.ev.cast_shot.motion, "m056"); check.eq(s.ev.cast_shot.air, false)
		end
	end
	check.eq(shots, 1, "one shot"); check.eq(at, 22); check.eq(s.gfr, 78)
	Loco.step(s, I(), GROUND)
	check.eq(s.mode, "idle"); check.eq(s.ev.cast_end, "end"); check.eq(s.atk, nil); check.eq(s.cmd_lock, 6, "trigger 16: 8, this step counted")
end)

-- D4 (kh2clock): GFR 0, 3, 5 ..: the cast frame is crossed between two steps, still once
check.run("loco_cast_shot_odd_clock", function()
	local s = cast(BLIZ, { kh2clock = true })
	local n = 0
	for _ = 1, 30 do
		Loco.step(s, I({ kh2clock = true }), GROUND)
		if s.ev.cast_shot then n = n + 1; check.eq(s.gfr, 17) end
	end
	check.eq(n, 1)
end)

check.run("loco_cast_air", function()
	local s = falling(500)
	s.vel.x = 6
	local step, B = sky(s, 500)
	step(I({ cast_slot = FIRE }))
	check.eq(s.mode, "cast"); check.eq(s.atk, "m058"); check.eq(s.ev.cast_start.air, true)
	local want = { [0] = 13.7, 25.2, 33.2, 37.7, 39.5, 40 } -- the KH2 arc of 40 cm, per 2 GFR
	check.near(B.y - 500, want[0], 0.15, "GFR 0")
	check.near(s.vel.x, 6 * 0.95, 1e-9, "the brake runs from the first step")
	local hold_y, shot
	for g = 2, 82, 2 do
		local req = step()
		check.eq(s.gfr, g); check.eq(s.mode, "cast"); check.eq(req.air, true)
		if want[g / 2] then check.near(B.y - 500, want[g / 2], 0.15, "GFR " .. g) end
		if g >= 16 and g < 74 then
			hold_y = hold_y or B.y
			check.eq(B.y, hold_y, "held at GFR " .. g); check.eq(s.ev.hold, true)
		elseif g >= 74 then
			local t = g - 74 + 2
			check.near(hold_y - B.y, 0.5 * Params.gravity.value * t * t, 1e-6, "a fall from rest after the hold, GFR " .. g)
		end
		if s.ev.cast_shot then shot = (shot or 0) + 1; check.eq(g, 28); check.eq(s.ev.cast_shot.air, true, "his state at the cast frame") end
	end
	check.eq(shot, 1)
	step()
	check.eq(s.mode, "fall"); check.eq(s.ev.cast_end, "end"); check.eq(s.cmd_lock, 18, "trigger 16: 20, this step counted")
	step(I({ cast_slot = FIRE }))
	check.eq(s.mode, "fall"); check.eq(s.ev.cast_refused, "lock")
end)

-- The end of range 3 (EXE @ EXE..EXE): the arc starts anew at the held height with the vertical speed
-- he has (0): y = held - G t^2 / 2 capped at FallMax, through the cast's end and the change to the fall motion. He never drops
-- at FallMax at once (decided, 2026-12-15: "drops heavy like an anchor").
local HOLD_END = { [FIRE] = 74, [BLIZ] = 66, [THUN] = 58, [CURE] = 58 }
local CAST_LEN = { [FIRE] = 84, [BLIZ] = 76, [THUN] = 72, [CURE] = 72 }
local FROM = {
	rising = function(y) -- GFR 8 of a jump's arc
		local s = falling(y)
		s.mode, s.gfr, s.air, s.arc = "jump", 8, 8, { h = 150, apex = Loco.apex_gfr(150), base = 0 }
		s.arc.base = y - Loco.arc_at(s.arc, 8)
		return s
	end,
	top = function(y) local s = falling(y); s.air, s.arc = 0, { h = 0, apex = 0, base = y }; return s end,
	falling = function(y) -- at FallMax
		local s = falling(y)
		s.air = 60; s.arc = { h = 0, apex = 0, base = y + 0.5 * Params.gravity.value * 3600 }
		return s
	end,
}
-- the 40 GFR after the hold from height `held`: every step's height; -> the modes seen
local function after_hold(s, B, step, slot, why)
	while s.gfr < HOLD_END[slot] - 2 do step() end
	check.eq(s.ev.hold, true, why .. " held to the last step")
	local held, y, ended = B.y, B.y, false
	for t = 2, 40, 2 do
		step()
		y = math.max(held - 0.5 * Params.gravity.value * t * t, y - 2 * Params.fallMax.value)
		check.near(B.y, y, 1e-6, why .. " " .. t .. " GFR after the hold")
		check.eq(s.ev.hold, nil)
		check.eq(s.mode, HOLD_END[slot] - 2 + t < CAST_LEN[slot] and "cast" or "fall", why .. " mode, t " .. t)
		ended = ended or s.mode == "fall"
	end
	check.eq(ended, true, why .. " reached the fall motion")
	return held
end
check.run("cast_air_fall_from_rest", function()
	for slot = FIRE, CURE do
		for name, start in pairs(FROM) do
			local why = LIST[slot] .. " " .. name
			local s = start(3000)
			local step, B = sky(s, 3000)
			step(I({ cast_slot = slot }))
			check.eq(s.mode, "cast", why)
			while s.gfr < 14 do step() end
			local hop = B.y
			step(); check.eq(s.ev.hold, true, why .. " held from GFR 16")
			check.eq(B.y, hop, why .. " the height of GFR 14: " .. B.y)
			check.near(B.y - 3000, 39.18, 0.01, why .. " the 40 cm hop, whatever he did before")
			after_hold(s, B, step, slot, why)
		end
	end
end)
-- the next cast, as soon as the command lock lets it: again hop, hold, a fall from rest (no speed or clock carried over)
check.run("cast_air_chain_falls", function()
	local s = FROM.top(6000)
	local step, B = sky(s, 6000)
	local last
	for n, slot in ipairs({ THUN, CURE, FIRE, BLIZ }) do
		local i = 0
		repeat step(I({ cast_slot = slot })); i = i + 1 until s.ev.cast_start or i > 40
		check.eq(s.ev.cast_start ~= nil, true, "cast " .. n)
		local y0 = B.y
		if last then check.eq(y0 > last - 340, true, "cast " .. n .. " starts " .. (last - y0) .. " cm below the last hold") end
		last = after_hold(s, B, step, slot, "cast " .. n)
		check.eq(last > y0 + 20, true, "the hop of cast " .. n)
	end
end)
-- cut inside the hold (the feature goes off): a fall from rest too
check.run("cast_air_cut_in_hold", function()
	local s = FROM.top(3000)
	local step, B = sky(s, 3000)
	step(I({ cast_slot = FIRE }))
	while s.gfr < 40 do step() end
	local y = B.y
	step({})
	check.eq(s.mode, "fall"); check.near(y - B.y, 0.5 * Params.gravity.value * 4, 1e-6)
end)

check.run("cast_air_land_cut", function()
	local s = falling(3)
	local step = sky(s, 3, 0)
	step(I({ cast_slot = FIRE }))
	-- the floor rises under him (a platform): the touchdown before the cast frame 28
	local n = 0
	while s.gfr < 20 do step(); if s.ev.cast_shot then n = n + 1 end end
	Loco.step(s, I(), { on_ground = true, got_dz = 0, req_dz = 0 })
	check.eq(s.mode, "land"); check.eq(s.ev.cast_end, "land"); check.eq(n, 0); check.eq(s.ev.cast_shot, nil)
	for _ = 1, 20 do Loco.step(s, I(), GROUND); check.eq(s.ev.cast_shot, nil) end
end)

local HIT = { react = 3, ks1 = 100, ks2 = 100, dir = { x = 0, z = -1 } }
check.run("cast_cut_before_frame / on_frame", function()
	local s = cast(FIRE)
	while s.gfr < 20 do Loco.step(s, I(), GROUND) end
	Loco.step(s, I({ hit = HIT }), GROUND) -- the step that would reach GFR 22
	check.eq(s.mode, "flinch"); check.eq(s.ev.cast_shot, nil); check.eq(s.ev.cast_end, "hit")
	for _ = 1, 40 do Loco.step(s, I(), GROUND); check.eq(s.ev.cast_shot, nil) end
	s = cast(FIRE)
	local n = 0
	while s.gfr < 22 do Loco.step(s, I(), GROUND); if s.ev.cast_shot then n = n + 1 end end
	check.eq(n, 1, "sent at 22")
	Loco.step(s, I({ hit = HIT }), GROUND)
	check.eq(s.ev.cast_end, "hit"); check.eq(s.ev.cast_shot, nil)
end)

local function swing(s, n)
	for _ = 1, n do
		local i = 0
		repeat
			Loco.step(s, I({ attack_pressed = true, connected = true, combo_ctx = { targets = {} } }), GROUND)
			i = i + 1
		until s.ev.swing_start or i > 60
		check.eq(s.ev.swing_start, true, "a swing")
	end
end

check.run("loco_cast_finisher", function()
	local s = Loco.new(0)
	swing(s, 2)
	local at
	for _ = 1, 60 do -- no connected swing needed: the Magic gate asks with hit = 1
		s.connected = false
		Loco.step(s, I({ cast_slot = FIRE }), GROUND)
		if s.ev.cast_start then at = s.ev.cast_start break end
		check.eq(s.ev.cast_refused, "gate", "the press is lost before the combo window")
	end
	check.eq(at.motion, "m057"); check.eq(at.fin, true); check.eq(at.voice, 11); check.eq(s.d74, 3)
	local lv
	while s.gfr < 40 do Loco.step(s, I(nil, { level = 2 }), GROUND); lv = s.ev.cast_shot or lv end
	check.eq(lv.fin, true); check.eq(lv.lv, 2)
end)

-- range 35 (EXE case 0x23): the combo window of the PLAYING motion, for any command; a swing needs the hit flag
check.run("loco_cast_window35", function()
	for _, slot in ipairs({ FIRE, THUN }) do
		local s = cast(FIRE)
		while s.gfr < 56 do Loco.step(s, I(), GROUND) end
		Loco.step(s, I({ cast_slot = slot }), GROUND)
		check.eq(s.ev.cast_refused, "gate", "GFR 58")
		Loco.step(s, I({ cast_slot = slot }), GROUND)
		check.eq(s.ev.cast_start ~= nil, true, "GFR 60"); check.eq(s.ev.cast_end, "chain"); check.eq(s.gfr, 0); check.eq(s.d74, 2)
	end
	for _, hit in ipairs({ false, true }) do
		local s = cast(FIRE)
		while s.gfr < 58 do Loco.step(s, I(), GROUND) end
		Loco.step(s, I({ attack_pressed = true, connected = hit, combo_ctx = { targets = {} } }), GROUND)
		check.eq(s.mode, hit and "attack" or "cast", "a swing after a spell, landed = " .. tostring(hit))
		check.eq(s.ev.cast_end, hit and "chain" or nil)
	end
end)

check.run("loco_cast_refused", function()
	for _, c in ipairs({ { "charge", nil, { charging = true } }, { "noslot", nil, { spells = {} } },
		{ "off", nil, { on = false } } }) do
		local s = cast(FIRE, c[2], c[3])
		check.eq(s.mode, "idle", c[1]); check.eq(s.ev.cast_refused, c[1]); check.eq(s.d74, 0)
	end
	local s = Loco.new(0)
	s.form = 1
	Loco.step(s, I({ cast_slot = FIRE, drive_on = true }), GROUND)
	check.eq(s.ev.cast_refused, "form"); check.eq(s.mode, "idle")
	s = Loco.new(0)
	Loco.step(s, I({ cast_slot = FIRE, hit = HIT }), GROUND)
	check.eq(s.ev.cast_refused, "busy"); check.eq(s.mode, "flinch")
	s = Loco.new(0)
	Loco.step(s, I({ cast_slot = FIRE, jump_pressed = true, jump_down = true }), GROUND)
	check.eq(s.mode, "jump"); check.eq(s.ev.cast_refused, "busy")
end)

check.run("loco_cast_off", function()
	local s = Loco.new(0)
	Loco.step(s, { cast_slot = FIRE }, GROUND)
	check.eq(s.mode, "idle"); check.eq(next(s.ev), nil, "no input.magic: main's step")
	s = cast(FIRE)
	Loco.step(s, {}, GROUND)
	check.eq(s.mode, "idle"); check.eq(s.ev.cast_end, "off")
	s = falling(500)
	local step = sky(s, 500)
	step(I({ cast_slot = FIRE }))
	step({})
	check.eq(s.mode, "fall"); check.eq(s.ev.cast_end, "off")
	-- a drive-in taken by the server on the same command cuts it too
	s = cast(FIRE)
	Loco.step(s, I({ drive_on = true, drive = { seq = 1, form = 1 } }), GROUND)
	check.eq(s.mode, "drive"); check.eq(s.ev.cast_end, "form")
end)

check.run("cast_no_other_command", function()
	local s = cast(FIRE)
	for _ = 1, 20 do
		Loco.step(s, I({ jump_pressed = true, jump_down = true, roll_pressed = true, roll_level = 1, guard_on = true,
			attack_pressed = true, combo_ctx = { targets = {} } }), GROUND)
		check.eq(s.mode, "cast")
	end
	check.eq(Loco.wall(s), false, "no wall rebound in a cast")
	-- the floor goes: an ordinary walk-off (no range 29 in the cast motions)
	Loco.step(s, I(), { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(s.mode, "fall"); check.eq(s.ev.cast_end, "fall")
end)

local function recoil(fin, air)
	local s, step
	if air then
		s = falling(500)
		step = sky(s, 500)
	else
		s = Loco.new(0)
		if fin then swing(s, 2) end
		step = function(i) return Loco.step(s, i, GROUND) end
	end
	s.yaw, s.want_yaw = 0.5, 0.5
	repeat step(I({ cast_slot = BLIZ })) until s.ev.cast_start
	s.vel.x, s.vel.z = 0, 0
	local x, z, first, edge = 0, 0, nil, nil
	while s.mode == "cast" do
		local req = step(I())
		if req.move.x ~= 0 or req.move.z ~= 0 then
			first = first or s.gfr
			edge = edge or req.edge
		end
		x, z = x + req.move.x, z + req.move.z
	end
	return x, z, first, edge, s
end

check.run("bliz_hitback", function()
	local x, z, first, edge = recoil(false)
	check.near(math.sqrt(x * x + z * z), 40.7, 0.1); check.eq(first, 16)
	check.near(math.atan2(-x, -z), 0.5, 1e-6, "along -facing"); check.eq(edge, Params.edgeProbe.value, "the ledge probe")
	x, z, first = recoil(true)
	check.near(math.sqrt(x * x + z * z), 90.2, 0.1); check.eq(first, 40)
	x, z, first = recoil(false, true)
	check.near(math.sqrt(x * x + z * z), 40.7, 0.1, "in the air"); check.eq(first, 36)
end)

check.run("turn_target_window", function()
	local aim = { dx = 300, dz = 0, dist = 300, dy = 0, radius = 35 } -- at +90 deg
	local s = cast(THUN, { combo_ctx = { targets = {}, aim = aim } })
	local rate = math.rad(15 * Params.turnStepMul.value)
	check.near(s.yaw, math.min(math.pi / 2, 2 * rate), 1e-9, "GFR 0, 1")
	while s.gfr < 14 do Loco.step(s, I({ combo_ctx = { targets = {}, aim = aim } }), GROUND) end
	check.near(s.yaw, math.min(math.pi / 2, 16 * rate), 1e-9, "GFR 0..15")
	local y = s.yaw
	aim.dx = -300
	Loco.step(s, I({ combo_ctx = { targets = {}, aim = aim } }), GROUND)
	check.near(s.yaw, y, 1e-9, "closed from 16")
end)

-- review I3: Cure's target is Sora himself, so its range 22 turns nothing; the air Cure's range 28 turns to the lock object (as KH2)
check.run("cure_no_turn", function()
	local aim = { dx = 300, dz = 0, dist = 300, dy = 0, radius = 35 }
	local s = cast(CURE, { combo_ctx = { targets = {}, aim = aim } })
	check.eq(s.atk, "m065")
	while s.mode == "cast" do
		check.eq(s.yaw, 0, "GFR " .. s.gfr)
		Loco.step(s, I({ combo_ctx = { targets = {}, aim = aim } }), GROUND)
	end
end)

-- review M3: DATA frame trigger 21 at GFR 0 (TURN_TO_LOCK, 1 degree) on m062 / m065; only with a lock, as a swing's
check.run("cast_snap", function()
	local aim = { dx = 300, dz = 0, dist = 300, dy = 0, radius = 35 }
	local s = cast(CURE, { combo_ctx = { targets = { {} }, lock = 1, aim = aim } })
	check.near(s.yaw, math.rad(1), 1e-9)
	s = cast(CURE, { combo_ctx = { targets = {}, aim = aim } })
	check.eq(s.yaw, 0, "no lock")
end)

-- review I2: no data, no cast; a cast whose data goes away ends
check.run("cast_never_hangs", function()
	local m = {}
	for k, v in pairs(motion) do m[k] = v end
	m.m056 = nil
	Loco.Combo.set_data({ ptya = ref.ptya, motion = m })
	local s = cast(FIRE)
	local why, mode = s.ev.cast_refused, s.mode
	s = cast(BLIZ)
	m.m059 = nil
	local n = 0
	while s.mode == "cast" and n < 100 do Loco.step(s, I(), GROUND) n = n + 1 end
	local s2 = cast(THUN)
	Loco.Magic.set_data(nil)
	m.m062 = nil
	Loco.step(s2, I(), GROUND)
	Loco.Combo.set_data({ ptya = ref.ptya, motion = motion })
	Loco.Magic.set_data(magic)
	check.eq(why, "nodata"); check.eq(mode, "idle")
	check.eq(n, 36, "ends at its length (72 GFR)"); check.eq(s2.mode, "idle", "both rows gone: over at once")
end)

check.run("cast pack round trip", function()
	check.eq(Pack.mode_name(Pack.mode_id("cast")), "cast")
	check.eq(Pack.mode_id("entry"), 20, "the old ids stay")
	local function go(packed, slot)
		local s = Loco.new(0.3)
		local out = {}
		local B = { on_ground = true, got_dz = 0, req_dz = 0 }
		local y = 0
		for i = 1, 90 do
			if packed then s = Pack.unpack(Pack.pack(s)) end
			local req = Loco.step(s, I({ cast_slot = (i == 2 or i == 60) and slot or nil, jump_pressed = i == 45, jump_down = i >= 45,
				stick = Stick.read(0, i < 10 and 1 or 0) }), B)
			local y0 = y
			y = y + req.move.y
			local gnd = not req.air
			if y <= 0 then y, gnd = 0, true end
			B = { on_ground = gnd, got_dz = y - y0, req_dz = req.air and req.move.y or 0 }
			out[i] = s.mode .. " " .. tostring(s.atk) .. " " .. s.gfr .. " " .. y .. " " .. req.move.x .. " " .. req.move.z .. " "
				.. (s.ev.cast_shot and "shot" or "") .. tostring(s.ev.cast_end)
		end
		return table.concat(out, "\n")
	end
	for slot = 1, 4 do
		local a = go(false, slot)
		check.eq(go(true, slot), a, "slot " .. slot)
		check.eq(select(2, a:gsub("shot", "")), 2, "two shots, slot " .. slot)
	end
end)

check.run("cast animpick", function()
	AnimPick.set_attack(motion)
	local r = AnimPick.pick({ mode = "cast", anim = "m056", gfr = 40, frac = 0.5 })
	check.eq(r.base, "m056"); check.eq(r.seq, "m056", "a cut in"); check.near(r.frame, 40.5, 1e-9); check.near(r.cycle, 40.5 / 80, 1e-9)
	check.eq(AnimPick.length("m063"), 94)
	check.eq(AnimPick.pick({ mode = "cast", anim = "m056", gfr = 90 }).cycle, 1, "the end holds")
	check.eq(AnimPick.pick({ mode = "cast", anim = nil, gfr = 4 }).base, "idle", "no data")
	local f = AnimPick.fade("m056", "idle")
	check.eq(f, 0, "a cut to idle at the end")
end)

-- the air motions without gen/magic.lua (a client that has no build): the same answer as the data's
check.run("cast_is_air", function()
	for _, r in pairs(magic.spells) do
		check.eq(Loco.Magic.is_air(string.format("m%03d", r.air)), true)
		check.eq(Loco.Magic.is_air(string.format("m%03d", r.ground)), false)
		if r.finish then check.eq(Loco.Magic.is_air(string.format("m%03d", r.finish)), false) end
	end
	check.eq(Loco.Magic.is_air(nil), false); check.eq(Loco.Magic.is_air("a331"), false)
	check.eq(Loco.Magic.motion("m057").fin, true); check.eq(Loco.Magic.motion("m057").spell, "fire")
	check.eq(Loco.Magic.motion("a300"), nil)
end)

-- the merge with Master: the Aerial Dodge (A160) frees the command from GFR 4, a spell then keeps its used-up dodge
check.run("loco_cast_out_of_aerial_dodge", function()
	for _, at in ipairs({ 2, 4 }) do
		local s = falling(500)
		s.adodge_ok = true
		local step = sky(s, 500)
		local D = { adodge_on = true, form_lv = { [4] = 7 } }
		local function J(o) for k, v in pairs(D) do o[k] = v end return I(o) end
		step(J({ jump_pressed = true, jump_down = true }))
		check.eq(s.mode, "adodge"); check.eq(s.adodge_ok, false)
		while s.gfr < at - 2 do step(J({})) end
		step(J({ cast_slot = FIRE }))
		if at == 2 then
			check.eq(s.mode, "adodge"); check.eq(s.ev.cast_refused, "busy")
		else
			for _ = 1, 2 do if s.mode == "adodge" then step(J({ cast_slot = FIRE })) end end
			check.eq(s.mode, "cast"); check.eq(s.atk, "m058"); check.eq(s.adodge_ok, false)
			step(J({ jump_pressed = true, jump_down = true })); check.eq(s.mode, "cast", "no jump out of it")
		end
	end
end)

-- items x magic (merge): the two command kinds together
check.run("cast_and_item", function()
	local s = Loco.new(0); Loco.step(s, I({ item = 1 }), GROUND); check.eq(s.mode, "item")
	while s.gfr < 30 do Loco.step(s, I(), GROUND) end
	local i = I(); i.cast_slot = FIRE; Loco.step(s, i, GROUND); check.eq(s.mode, "item", "A110 before GFR 36 takes no spell")
	while s.gfr < 38 do Loco.step(s, I(), GROUND) end
	i = I(); i.cast_slot = FIRE; Loco.step(s, i, GROUND); check.eq(s.mode, "cast", "from 36 it does")
	Loco.step(s, I({ item = 2 }), GROUND); check.eq(s.mode, "cast"); check.eq(s.ev.item_refused, "busy", "no item in a cast")
	s = Loco.new(0); Loco.step(s, I(), GROUND); i = I({ item = 1 }); i.cast_slot = FIRE; Loco.step(s, i, GROUND)
	check.eq(s.mode, "cast", "both in one step: the spell"); check.eq(s.ev.item_refused, "busy", "the item is kept")
end)
