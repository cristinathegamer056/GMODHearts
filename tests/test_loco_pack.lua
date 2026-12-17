-- Tests for core/loco_pack.lua: Loco's state as a flat set of numbers / bools (the player's NetworkVars), so the move
-- glue can rebuild the state every tick (prediction-safe). A run that packs and unpacks the state between every step
-- must give the same result as a run that never does.
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Pack = require("kh2sora.core.loco_pack")

local function f32(x) -- what a GMod Float NetworkVar keeps (C float)
	if x == 0 or x ~= x then return x end
	local m, e = math.frexp(x)
	m = math.floor(m * 2 ^ 24 + 0.5) / 2 ^ 24
	return math.ldexp(m, e)
end

-- A small world: flat floor at 0, a ceiling 230 cm up for the body's top (body 150 cm).
local function mover(B, req, ceil)
	local m = req.move
	local y0 = B.y
	local y, gnd = y0, false
	if req.air then
		y = y0 + m.y
		if ceil and y + 150 > ceil then y = ceil - 150 end
		if y <= 0 then y, gnd = 0, true end
	else
		y, gnd = 0, true
	end
	B.x, B.z, B.y = B.x + m.x, B.z + m.z, y
	return { on_ground = gnd, got_dz = y - y0, req_dz = req.air and m.y or 0 }
end

-- pads: { sx, sy, down, pressed } per step
local function script()
	local p = {}
	for i = 1, 140 do
		local e = { sx = 0, sy = 0, down = false, pressed = false }
		if i <= 20 then e.sy = 1 end
		if i > 20 and i <= 30 then e.sx, e.sy = 1, 0.5 end
		if i == 32 then e.pressed, e.down = true, true end
		if i > 32 and i < 60 then e.down = true end
		if i >= 40 and i < 70 then e.sx = -1 end
		if i == 90 then e.pressed, e.down = true, true end -- a tap
		if i > 100 and i < 130 then e.sy = -1 end
		p[i] = e
	end
	return p
end

local function run(packed, round, ceil)
	local s = Loco.new(0.3)
	local B = { x = 0, y = 0, z = 0 }
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	local rows = {}
	for i, e in ipairs(script()) do
		if packed then
			local flat = Pack.pack(s)
			if round then
				for k, v in pairs(flat) do
					if type(v) == "number" then flat[k] = f32(v) end
				end
			end
			s = Pack.unpack(flat)
		end
		local req = Loco.step(s, { stick = Stick.read(e.sx, e.sy), jump_down = e.down, jump_pressed = e.pressed,
			cam_yaw = 0 }, w)
		w = mover(B, req, ceil)
		rows[i] = { x = B.x, y = B.y, z = B.z, mode = s.mode, gfr = s.gfr, yaw = s.yaw }
	end
	return rows
end

check.run("pack / unpack between every step = the same run, exactly", function()
	for _, ceil in ipairs({ false, 230 }) do
		local a, b = run(false, false, ceil), run(true, false, ceil)
		for i = 1, #a do
			check.eq(b[i].mode, a[i].mode, "mode step " .. i)
			check.eq(b[i].gfr, a[i].gfr, "gfr step " .. i)
			check.eq(b[i].x, a[i].x, "x step " .. i)
			check.eq(b[i].y, a[i].y, "y step " .. i)
			check.eq(b[i].z, a[i].z, "z step " .. i)
			check.eq(b[i].yaw, a[i].yaw, "yaw step " .. i)
		end
	end
end)

check.run("rounded to C floats (NetworkVars): same modes, positions within 0.01 cm", function()
	local a, b = run(false, false, 230), run(true, true, 230)
	for i = 1, #a do
		check.eq(b[i].mode, a[i].mode, "mode step " .. i)
		check.near(b[i].y, a[i].y, 0.01, "y step " .. i)
		check.near(b[i].x, a[i].x, 0.01, "x step " .. i)
	end
end)

check.run("mode ids: 0 = none, 1..6 the Loco modes, round trip", function()
	check.eq(Pack.mode_id("idle"), 1)
	check.eq(Pack.mode_id("land"), 6)
	for id = 1, 6 do
		check.eq(Pack.mode_id(Pack.mode_name(id)), id)
	end
	check.eq(Pack.mode_name(0), nil)
	check.eq(Pack.mode_id("nope"), 0)
end)

check.run("FIELDS covers every packed key with a NetworkVar type", function()
	local flat = Pack.pack(Loco.new())
	local seen = {}
	for _, f in ipairs(Pack.FIELDS) do
		check.eq(f[2] == "Float" or f[2] == "Int" or f[2] == "Bool", true, f[1])
		check.eq(flat[f[1]] ~= nil, true, "packed " .. f[1])
		seen[f[1]] = true
	end
	for k in pairs(flat) do
		check.eq(seen[k], true, "field listed: " .. k)
	end
end)

check.run("unpack of a fresh pack is a usable state (no ev carried)", function()
	local s = Pack.unpack(Pack.pack(Loco.new(1.0)))
	check.eq(s.mode, "idle")
	check.near(s.yaw, 1.0, 1e-12)
	local req = Loco.step(s, { stick = Stick.read(0, 1) }, { on_ground = true, got_dz = 0, req_dz = 0 })
	check.eq(req.anim, "run")
end)

-- The glue keeps state.yaw in the Yaw NetworkVar as GMod degrees (a C float): yaw -> gmod_yaw -> f32 -> cam_yaw.
local M = require("kh2sora.core.movemath")
local function via_netvar(yaw)
	return M.cam_yaw(f32(M.gmod_yaw(yaw)))
end
local function adiff(a, b)
	local d = (a - b) % (2 * math.pi)
	if d > math.pi then d = d - 2 * math.pi end
	return math.abs(d)
end

check.run("yaw through the Yaw NetworkVar (GMod degrees, C float): same angle within 1e-5 rad, also near +-pi", function()
	local PI = math.pi
	for _, y in ipairs({ 0, 1e-7, -1e-7, 0.3, -2.9, PI / 2, -PI / 2, PI, -PI, PI - 1e-6, -PI + 1e-6, PI - 1e-3,
		-PI + 1e-3, 3.1415, -3.1415 }) do
		local r = via_netvar(y)
		check.near(adiff(r, y), 0, 1e-5, "yaw " .. y)
		check.eq(r > -PI - 1e-12 and r <= PI + 1e-12, true, "range " .. y)
		-- a second trip does not drift
		check.near(adiff(via_netvar(r), r), 0, 1e-6, "again " .. y)
	end
end)

check.run("turning through +-pi with the yaw rounded every step: reaches the target, no flip-flop", function()
	local turn = 0.261799 * 2 -- TurnSpeed x one 2-GFR step
	for _, c in ipairs({ { 2.9, -2.9 }, { -2.9, 2.9 }, { math.pi - 0.1, -math.pi + 0.05 } }) do
		local face, want = c[1], c[2]
		for _ = 1, 40 do
			face = via_netvar(Loco.step_turn(face, want, turn))
		end
		check.near(adiff(face, want), 0, 1e-5, "to " .. want)
	end
end)

-- Hurt modes (phase 2 task 4): a run that packs / unpacks between every step = the same run, through hits.
check.run("hurt modes: pack / unpack between every step = the same run (flinch, blow, air flinch, push)", function()
	local DEF = 32767
	local hits = {
		[3] = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = true },
		[40] = { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = 1, z = 0 }, low = false },
		[110] = { react = 4, ks1 = 15, ks2 = 60, dir = { x = 0, z = 1 }, low = false },
		[50] = { react = 3, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = -1 }, low = false }, -- in the blow: air flinch
		[90] = { react = 1, ks1 = 100, ks2 = DEF, dir = { x = -1, z = 0 }, low = false },
	}
	local function go(packed)
		local s = Loco.new(0.3)
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		local rows = {}
		for i = 1, 160 do
			if packed then s = Pack.unpack(Pack.pack(s)) end
			if hits[i] then Loco.hit(s, hits[i]) end
			local req = Loco.step(s, { stick = Stick.read(0, i > 70 and 1 or 0), cam_yaw = 0 }, w)
			w = mover(B, req)
			rows[i] = { x = B.x, y = B.y, z = B.z, mode = s.mode, gfr = s.gfr, yaw = s.yaw, anim = req.anim }
		end
		return rows
	end
	local a, b = go(false), go(true)
	local seen = {}
	for i = 1, #a do
		for _, k in ipairs({ "mode", "gfr", "x", "y", "z", "yaw", "anim" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		seen[a[i].mode] = true
	end
	for _, m in ipairs({ "flinch", "blow", "airflinch", "blowland" }) do
		check.eq(seen[m], true, "run covers " .. m)
	end
end)

check.run("mode ids 8..11 are the hurt modes", function()
	check.eq(Pack.mode_id("flinch"), 8)
	check.eq(Pack.mode_id("blowland"), 11)
	for id = 1, 11 do
		check.eq(Pack.mode_id(Pack.mode_name(id)), id)
	end
end)

-- phase 3 task 4: the attack fields (atk as a motion id, d74 / d75, cmd_lock, connected, swing) and the attack modes
check.run("test_pack_roundtrip_attack", function()
	local Combo = require("kh2sora.core.combo")
	Combo.set_data(require("fixtures.combat_ref"))
	Loco.set_root(require("fixtures.root_ref"))
	local function go(packed)
		local s = Loco.new(0)
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		local rows = {}
		for i = 1, 140 do
			if packed then
				local flat = Pack.pack(s)
				for _, f in ipairs(Pack.FIELDS) do
					check.eq(flat[f[1]] ~= nil, true, "packed " .. f[1])
				end
				for k, v in pairs(flat) do
					if type(v) == "number" then flat[k] = f32(v) end
				end
				s = Pack.unpack(flat)
			end
			local inp = { connected = true, stick = Stick.read(0, i > 100 and 1 or 0) }
			if i == 1 or i == 13 or i == 36 or i == 90 then inp.attack_pressed = true end
			if i == 80 then inp.jump_pressed, inp.jump_down = true, true end
			if i == 86 or i == 97 then inp.attack_pressed = true end
			local req = Loco.step(s, inp, w)
			w = mover(B, req)
			rows[i] = { mode = s.mode, atk = s.atk, d74 = s.d74, d75 = s.d75, lock = s.cmd_lock, swing = s.swing,
				x = B.x, y = B.y, z = B.z }
		end
		return rows
	end
	local a, b = go(false), go(true)
	local seen = {}
	for i = 1, #a do
		seen[a[i].mode] = true
		for _, k in ipairs({ "mode", "atk", "d74", "d75", "lock", "swing" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		check.near(b[i].z, a[i].z, 0.01, "z step " .. i)
		check.near(b[i].y, a[i].y, 0.01, "y step " .. i)
	end
	check.eq(seen.attack, true, "the run had ground swings")
	check.eq(seen.airattack, true, "and air swings")
	check.eq(Pack.mode_id(Pack.mode_name(Pack.mode_id("airattack"))), Pack.mode_id("airattack"))
	check.eq(Pack.mode_id("idle"), 1, "old ids kept")
	check.eq(Pack.mode_id("blowland"), 11, "old ids kept")
end)

-- weapons task 4: gun_face (the gun facing) rides in the pack; with an aim the packed run = the plain run
check.run("test_pack_gun_face", function()
	check.eq(Pack.pack(Loco.new(0.5)).gun_face, 0.5)
	check.eq(Pack.unpack(Pack.pack(Loco.new(0.5))).gun_face, 0.5)
	local typ = nil
	for _, f in ipairs(Pack.FIELDS) do if f[1] == "gun_face" then typ = f[2] end end
	check.eq(typ, "Float")
	local function go(packed)
		local s = Loco.new(0.3)
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		local rows = {}
		for i, e in ipairs(script()) do
			if packed then s = Pack.unpack(Pack.pack(s)) end
			local req = Loco.step(s, { stick = Stick.read(e.sx, e.sy), jump_down = e.down, jump_pressed = e.pressed,
				cam_yaw = 0, aim_yaw = (i < 70) and 1.2 or -2.5 }, w)
			w = mover(B, req)
			rows[i] = { mode = s.mode, yaw = s.yaw, gface = s.gun_face, x = B.x, z = B.z }
		end
		return rows
	end
	local a, b = go(false), go(true)
	local differs = false
	for i = 1, #a do
		for _, k in ipairs({ "mode", "yaw", "gface", "x", "z" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		if a[i].gface ~= a[i].yaw then differs = true end
	end
	check.eq(differs, true, "the run aimed away from the legs")
end)

-- aerial recovery task 2: airrecover appended as 18, the old ids unchanged
check.run("mode_ids_appended: ids 1..17 unchanged, airrecover = 18", function()
	local old = { "idle", "walk", "run", "jump", "fall", "land", "roll", "flinch", "airflinch", "blow", "blowland", "attack",
		"airattack", "guard", "reflect", "wall", "airwall" }
	for i, m in ipairs(old) do
		check.eq(Pack.mode_id(m), i, m)
	end
	check.eq(Pack.mode_id("airrecover"), 18)
	check.eq(Pack.mode_name(18), "airrecover")
end)

-- Review Focus 2: a remote client rebuilds the state from the NetworkVars mid-recovery and runs on identically
check.run("airrecover pack round trip: unpacked at gfr 6 (and every step) = the plain run", function()
	local DEF = 32767
	local function go(mode)
		local s = Loco.new(0.3)
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		Loco.hit(s, { react = 4, ks1 = DEF, ks2 = DEF, dir = { x = 0, z = 1 }, low = false })
		local rows = {}
		for i = 1, 70 do
			if mode == "every" or (mode == "at6" and s.mode == "airrecover" and s.gfr == 6) then
				local flat = Pack.pack(s)
				if mode == "at6" then
					check.eq(flat.mode, 18)
					check.eq(flat.iframes, 10)
				end
				s = Pack.unpack(flat)
			end
			local inp = { aerialrec = true, stick = Stick.read(i >= 8 and 1 or 0, 0), cam_yaw = 0 }
			if i == 8 then inp.jump_pressed, inp.jump_down = true, true end
			local req = Loco.step(s, inp, w)
			w = mover(B, req)
			rows[i] = { mode = s.mode, gfr = s.gfr, x = B.x, y = B.y, z = B.z, yaw = s.yaw, iframes = s.iframes,
				mseq = s.mseq, anim = req.anim }
		end
		return rows
	end
	local a = go(nil)
	local seen = false
	for _, m in ipairs({ "at6", "every" }) do
		local b = go(m)
		for i = 1, #a do
			for _, k in ipairs({ "mode", "gfr", "x", "y", "z", "yaw", "iframes", "mseq", "anim" }) do
				check.eq(b[i][k], a[i][k], m .. " " .. k .. " step " .. i)
			end
		end
	end
	for i = 1, #a do if a[i].mode == "airrecover" then seen = true end end
	check.eq(seen, true, "the run recovered")
	check.eq(a[8].mode, "airrecover")
end)

-- aircombo1 task 2, Review Focus 4: a long chain (Air Combo Plus 3 + Finishing Plus 3: air max 6, finishers 4) packed /
-- unpacked mid-swing at d74 6; both copies then take the same presses and stay equal (Int netvars)
check.run("pack_long_chain", function()
	local Combo = require("kh2sora.core.combo")
	local Abil = require("kh2sora.core.abil")
	Combo.set_data(require("fixtures.combat_ref"))
	Loco.set_root(require("fixtures.root_ref"))
	local lim = Abil.limits({ aircomboplus = 3, finishingplus = 3 })
	local function new_air()
		local s = Loco.new(0)
		s.mode, s.y = "fall", 5000
		return s, { x = 0, y = 5000, z = 0 }, { on_ground = false, got_dz = 0, req_dz = 0 }
	end
	local function inp()
		-- a press every step: the gate takes it at each window's first frame and loses the rest (no buffer)
		return { connected = true, attack_pressed = true, aircombo = true, limits = lim, stick = Stick.read(0, 0), cam_yaw = 0 }
	end
	local s, B, w = new_air()
	local names = {}
	local guard = 0
	repeat
		local req = Loco.step(s, inp(), w)
		w = mover(B, req)
		if s.ev.swing_start then names[#names + 1] = s.atk end
		guard = guard + 1
	until (s.d74 == 6 and s.gfr >= 10) or guard > 400
	check.eq(s.d74, 6, "reached d74 6")
	check.eq(table.concat(names, " "), "a330 a331 a330 a331 a330 a332")
	check.eq(s.mode, "airattack")
	local t = Pack.unpack(Pack.pack(s))
	local B2, w2 = { x = B.x, y = B.y, z = B.z }, { on_ground = w.on_ground, got_dz = w.got_dz, req_dz = w.req_dz }
	local maxd74 = 0
	for i = 1, 120 do
		local ra = Loco.step(s, inp(), w)
		w = mover(B, ra)
		local rb = Loco.step(t, inp(), w2)
		w2 = mover(B2, rb)
		local pa, pb = Pack.pack(s), Pack.pack(t)
		for k, v in pairs(pa) do
			check.eq(pb[k], v, k .. " step " .. i)
		end
		check.eq(B2.y, B.y, "y step " .. i); check.eq(B2.z, B.z, "z step " .. i)
		if s.d74 > maxd74 then maxd74 = s.d74 end
	end
	check.eq(maxd74 >= 8, true, "the chain went on to d74 " .. maxd74)
end)

-- ---------------------------------------------------------------- drive task 6: form / drive_done / hjump / drive_to
check.run("drive_mode_ids_appended", function()
	check.eq(Pack.mode_id("airrecover"), 18, "old ids unchanged")
	check.eq(Pack.mode_id("drive"), 19); check.eq(Pack.mode_id("entry"), 20)
	check.eq(Pack.mode_name(19), "drive"); check.eq(Pack.mode_name(20), "entry")
	local types = {}
	for _, f in ipairs(Pack.FIELDS) do types[f[1]] = f[2] end
	check.eq(types.form, "Int"); check.eq(types.drive_done, "Int"); check.eq(types.hjump, "Bool")
	check.eq(types.drive_to, "Float")
end)

-- Review Focus 5 + R5: a Drive / High Jump / Revert script, packed and unpacked (C floats) before every step = the plain run
check.run("drive_pack_roundtrip", function()
	local Combo = require("kh2sora.core.combo")
	Combo.set_data(require("fixtures.combat_ref").valor, 1)
	local function go(packed)
		local s = Loco.new(0)
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		local rows = {}
		for i = 1, 160 do
			if packed then
				local flat = Pack.pack(s)
				for k, v in pairs(flat) do
					if type(v) == "number" then flat[k] = f32(v) end
				end
				s = Pack.unpack(flat)
			end
			local inp = { drive_on = true, form_lv = { [1] = 7 }, cam_yaw = 0, stick = Stick.read(0, i > 40 and i < 60 and 1 or 0) }
			inp.drive = { seq = 1, form = 1 }
			if i >= 10 then inp.drive = { seq = 2, form = 0 } end -- a Revert during the drive-in: refused
			if i >= 120 then inp.drive = { seq = 3, form = 0 } end -- the Revert in the form
			if i == 70 or i == 130 then inp.jump_pressed, inp.jump_down = true, true end
			if i > 70 and i < 100 then inp.jump_down = true end
			local req = Loco.step(s, inp, w)
			w = mover(B, req)
			rows[i] = { mode = s.mode, gfr = s.gfr, form = s.form, done = s.drive_done, hj = s.hjump, anim = req.anim,
				x = B.x, y = B.y, z = B.z, iframes = s.iframes }
		end
		return rows
	end
	local a, b = go(false), go(true)
	local seen = {}
	for i = 1, #a do
		for _, k in ipairs({ "mode", "gfr", "form", "done", "hj", "anim", "iframes" }) do
			check.eq(b[i][k], a[i][k], k .. " step " .. i)
		end
		check.near(b[i].y, a[i].y, 0.01, "y step " .. i)
		check.near(b[i].z, a[i].z, 0.01, "z step " .. i)
		seen[a[i].anim] = true
	end
	check.eq(seen.drivein and seen.entry and seen.hjump and true, true, "drive-in, entry and a High Jump ran")
	check.eq(a[100].form, 1); check.eq(a[160].form, 0)
	check.eq(a[135].anim == "hjump" or a[135].anim == "fall" or a[135].anim == "land", true, "base lv 7 = High Jump LV4")
end)

-- feature off: the packed run of the main script is unchanged by the new fields (form 0, drive_done 0, hjump false)
check.run("drive_feature_off_script", function()
	local s = Loco.new(0.3)
	for _, e in ipairs(script()) do
		local f = Pack.pack(s)
		check.eq(f.form, 0); check.eq(f.drive_done, 0); check.eq(f.hjump, false); check.eq(f.drive_to, 0)
		s = Pack.unpack(f)
		Loco.step(s, { stick = Stick.read(e.sx, e.sy), jump_down = e.down, jump_pressed = e.pressed, cam_yaw = 0 },
			{ on_ground = true, got_dz = 0, req_dz = 0 })
		check.eq(s.mode == "drive" or s.mode == "entry", false)
	end
end)

-- master task 4: mode adodge appended, adodge_ok packed: an Aerial Dodge run packed before every step = the plain run
check.run("adodge_pack_roundtrip", function()
	check.eq(Pack.mode_id("entry"), 20, "old ids unchanged")
	check.eq(Pack.mode_name(Pack.mode_id("adodge")), "adodge")
	local types = {}
	for _, f in ipairs(Pack.FIELDS) do types[f[1]] = f[2] end
	check.eq(types.adodge_ok, "Bool")
	local function go(packed)
		local s = Loco.new(0)
		s.form = 4
		local B = { x = 0, y = 0, z = 0 }
		local w = { on_ground = true, got_dz = 0, req_dz = 0 }
		local rows, seen = {}, {}
		for i = 1, 70 do
			if packed then
				local flat = Pack.pack(s)
				for k, v in pairs(flat) do
					if type(v) == "number" then flat[k] = f32(v) end
				end
				s = Pack.unpack(flat)
			end
			local req = Loco.step(s, { drive_on = true, adodge_on = true, form_lv = { [4] = 5 }, cam_yaw = 0,
				stick = Stick.read(0, 1), jump_pressed = i == 2 or i == 12 or i == 16, jump_down = i < 6 }, w)
			w = mover(B, req)
			rows[i] = { mode = s.mode, gfr = s.gfr, ok = s.adodge_ok, anim = req.anim, z = B.z, y = B.y, ref = s.ev.adodge_refused }
			seen[s.mode] = true
		end
		return rows, seen
	end
	local a, seen = go(false)
	local b = go(true)
	check.eq(seen.adodge, true); check.eq(a[16].ref, "used")
	for i = 1, #a do
		for _, k in ipairs({ "mode", "gfr", "ok", "anim", "ref" }) do check.eq(b[i][k], a[i][k], k .. " step " .. i) end
		check.near(b[i].y, a[i].y, 0.01, "y step " .. i); check.near(b[i].z, a[i].z, 0.01, "z step " .. i)
	end
end)

-- limit task 7: modes limit / airlimit appended (the ids before them unchanged)
check.run("limit_modes_appended", function()
	check.eq(Pack.mode_id("cast"), 23); check.eq(Pack.mode_id("hover"), 27); check.eq(Pack.mode_id("limit"), 28); check.eq(Pack.mode_id("airlimit"), 29)
	check.eq(Pack.mode_name(Pack.mode_id("airlimit")), "airlimit")
end)
