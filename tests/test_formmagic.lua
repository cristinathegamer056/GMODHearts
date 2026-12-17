-- Spells in the Drive Forms (formmagic): core/magic.lua with a form. Data: tests/lib/formmagic_fix.lua (made up).
local check = require("lib.check")
local Magic = require("kh2sora.core.magic")
local Combo = require("kh2sora.core.combo")
local F = require("lib.formmagic_fix")
local cref = require("fixtures.combat_ref")

local W, M, N = 2, 4, 5 -- Wisdom, Master, Final
local function combat(f)
	local t = {}
	for n, m in pairs(F.forms[f].motions) do t[n] = { frames = m.len } end
	t.m056.combo_from = 40
	for _, n in ipairs({ "idle", "walk", "run", "fall", "land" }) do t[n] = cref.motion[n] end
	return t
end
local function run(name, fn)
	check.run(name, function()
		local motion = {}
		for k, v in pairs(cref.motion) do motion[k] = v end
		for k, v in pairs(F.combat) do motion[k] = v end
		Combo.set_data({ ptya = cref.ptya, motion = motion })
		for _, f in ipairs({ W, M, N }) do Combo.set_data({ ptya = cref.ptya, motion = combat(f) }, f) end
		Magic.set_data(F)
		local ok, err = pcall(fn)
		for _, f in ipairs({ W, M, N }) do Combo.set_data(nil, f) end
		Combo.set_data(nil)
		Magic.set_data(nil)
		if not ok then error(err, 0) end
	end)
end

run("who_casts", function()
	for f, want in pairs({ [0] = true, [1] = false, [W] = true, [3] = false, [M] = true, [N] = true, [6] = false }) do
		check.eq(Magic.casts(f, true), want, "form " .. f)
		check.eq(Magic.casts(f, false), f == 0, "switch off, form " .. f)
		local why = Magic.refuse({ on = true, form = f, formmagic = true, spell = "fire" })
		check.eq(why, not want and "form" or nil, "refuse " .. f)
		check.eq(Magic.refuse({ on = true, form = f, spell = "fire" }), f ~= 0 and "form" or nil, "as before")
	end
	Magic.set_data(require("fixtures.magic_ref")) -- a build without the forms' part
	check.eq(Magic.casts(W, true), false)
	check.eq(Magic.refuse({ on = true, form = W, formmagic = true, spell = "fire" }), "form")
end)

run("index_and_row", function()
	check.eq(Magic.index(1, false, W), 10); check.eq(Magic.index(3, true, W), 15)
	check.eq(Magic.index(2, true, M), 22, "Master: the finisher is the normal row"); check.eq(Magic.index(2, true, N), 33)
	check.eq(Magic.index(2, true), 3); check.eq(Magic.index(2, true, 0), 3)
	check.eq(Magic.row("fire", 1, false, M), F.forms[M].magi[20]); check.eq(Magic.row("fire", 1, false), F.magi[0])
	check.eq(Magic.row("fire", 1, false, 1), nil, "Valor has none")
end)

run("motion_data", function()
	check.eq(Magic.cast_frame("m056", W), 6); check.eq(Magic.cast_frame("m056"), 22)
	check.eq(#Magic.cast_frames("m060", N), 5); check.eq(Magic.cast_frame("m060", N), 10); check.eq(#Magic.cast_frames("m060"), 1)
	check.eq(Magic.window("m059", 25, W), true); check.eq(Magic.window("m059", 25, M), false); check.eq(Magic.window("m059", 25), false)
	check.eq(Magic.over("m056", 50, M), true); check.eq(Magic.over("m056", 50), false)
	local r, l = Magic.tips("m059", N)
	check.eq(r[4][1], -70); check.eq(l[4][1], 70)
	check.eq(Magic.tips("m059"), nil)
	check.eq(Magic.castable("blizzard", N), true); check.eq(Magic.castable("blizzard", 1), false)
end)

run("gate_in_a_form", function()
	local function at(form, gfr, motion, d)
		local cs = { d74 = d or 1, d75 = 0 }
		local ok, fin = Magic.gate(cs, { motion = motion, gfr = gfr, form = form, own = true, limits = { comboGround = 3, comboAir = 3, finisherCount = 1 } })
		return ok, fin, cs.d74
	end
	check.eq(at(M, 39, "m056"), false); check.eq(at(M, 40, "m056"), true, "range 11 of the form's own clip")
	check.eq(at(W, 25, "m059"), true, "range 35")
	local _, fin, n = at(M, 45, "m056", 2)
	check.eq(fin, true); check.eq(n, 3)
end)

-- ---------------------------------------------------------------- core/spells.lua
local Spells = require("kh2sora.core.spells")
local O = { x = 0, y = 0, z = 0 }
local function flat() return 0 end
local function go(o, ctx)
	local all = {}
	for _ = 1, 400 do
		for _, v in ipairs(Spells.step(o, 1, ctx or { owner_pos = O })) do all[#all + 1] = v end
		if o.done then break end
	end
	return all
end

run("fire_final", function()
	local v = Spells.step(Spells.spawn("fire", 1, false, { pos = O, form = N }), 1, { owner_pos = O })
	check.eq(#v, 2); check.eq(v[1].r, 100); check.eq(v[2].r, 70); check.eq(v[2].h, 20); check.near(v[2].c.y, 216.26, 1e-9)
	check.eq(v[1].key, v[2].key, "one attack, two rings"); check.eq(v[1].tier, 30)
	v = Spells.step(Spells.spawn("fire", 1, true, { pos = O, form = N }), 1, { owner_pos = O })
	check.eq(v[1].r, 450); check.eq(v[1].h, 50); check.eq(v[1].tier, 31)
	check.eq(#Spells.step(Spells.spawn("fire", 1, true, { pos = O, form = W }), 1, { owner_pos = O }), 1)
end)

run("blizzard_shards", function()
	local function n(form, fin, shot)
		return Spells.spawn("blizzard", 1, fin, { pos = O, pos2 = { x = 9, y = 0, z = 0 }, yaw = 0, form = form, shot = shot }).parts
	end
	check.eq(#n(W, false), 1); check.eq(#n(W, true), 5); check.eq(#n(M, false), 7); check.eq(#n(M, true), 7)
	check.eq(#n(N, false), 2); check.eq(n(N, false)[2].pos.x, 9, "the left Keyblade's")
	for shot, want in ipairs({ "0", "9", "0", "9", "0 9" }) do
		local t = {}
		for i, p in ipairs(n(N, true, shot)) do t[i] = string.format("%d", p.pos.x) end
		check.eq(table.concat(t, " "), want, "shot " .. shot)
	end
	check.eq(n(W, false)[1].pierce, true); check.eq(n(W, true)[1].pierce, false); check.eq(n(M, false)[1].pierce, false); check.eq(n(N, false)[1].pierce, true)
	-- Master's slanted ones rise with the speed as it is
	local o = Spells.spawn("blizzard", 1, false, { pos = O, yaw = 0, form = M })
	Spells.step(o, 3, {})
	check.near(o.parts[1].pos.z, 20, 1e-9); check.near(o.parts[2].pos.y, 19.2, 1e-9); check.near(o.parts[2].pos.z, 20, 1e-9)
end)

run("blizzard_homing", function()
	local o = Spells.spawn("blizzard", 1, true, { pos = O, yaw = 0, form = W })
	local t = { x = 1000, y = 0, z = 1000 } -- 45 deg to +x
	Spells.step(o, 2, { target = t })
	check.near(o.parts[1].yaw, 0.05, 1e-6, "turn 0.1 x 0.5 a GFR"); check.near(o.parts[4].yaw, 70 * math.pi / 180 - 0.2, 2e-2, "x 2, the other way")
	local p = Spells.spawn("blizzard", 1, true, { pos = O, yaw = 0, form = W })
	Spells.step(p, 5, {}); check.near(p.parts[1].yaw, 0, 1e-9, "no target: straight")
end)

run("shards_end_alone", function()
	local o = Spells.spawn("blizzard", 1, false, { pos = O, yaw = 0, form = M })
	local v = Spells.step(o, 1, {})
	check.eq(#v, 7); check.eq(v[3].part, 3)
	Spells.hit_taken(o, v[3])
	check.eq(o.parts[3].why, "hit"); check.eq(o.done, false); check.eq(o.dirty, true)
	check.eq(Spells.part_over(o, v[3]), true); check.eq(Spells.part_over(o, v[2]), false)
	check.eq(#Spells.step(o, 1, {}), 6)
	local w = Spells.spawn("blizzard", 1, false, { pos = O, pos2 = O, yaw = 0, form = N })
	v = Spells.step(w, 1, {})
	Spells.hit_taken(w, v[1]); check.eq(w.parts[1].done, nil, "Final's go through")
	Spells.reflected(w, v[1]); check.eq(w.parts[1].why, "reflect")
	Spells.step(w, 1, { wall = function() return true end })
	check.eq(w.done, true); check.eq(w.why ~= "done", true)
	local e = Spells.spawn("blizzard", 1, false, { pos = O, pos2 = O, yaw = 0, form = N })
	go(e, {}); check.eq(e.why, "done"); check.eq(e.gfr, 20); check.eq(e.dirty, nil)
end)

run("thunder_bolts", function()
	local function pts(form, fin, tgt, rnd) return Spells.thunder_points(O, 0, tgt, 1, fin, form, flat, rnd) end
	local T = { x = 0, y = 50, z = 1000 }
	check.eq(#pts(W, false, T), 1)
	local w = pts(W, true, T)
	check.eq(#w, 4); check.eq(w[4].delay, 24)
	for i = 2, 4 do check.near(math.sqrt(w[i].pos.x ^ 2 + (w[i].pos.z - 1000) ^ 2), 120, 1e-6) end
	check.eq(w[1].air, false); check.eq(w[1].pos.y, 0, "50 cm over the floor is nearer than 100")
	local m = pts(M, true, T)
	check.eq(#m, 4); check.near(m[2].pos.z, 470, 1e-9); check.near(m[3].pos.z, 780, 1e-9); check.eq(m[4].delay, 48); check.eq(m[1].pos.z, 0)
	m = pts(M, false, nil)
	check.near(math.sqrt(m[4].pos.x ^ 2 + m[4].pos.z ^ 2), 800, 1e-6); check.near(m[4].pos.x, m[4].pos.z, 1e-6)
	local k = 0
	local function rnd() k = (k * 7 + 3) % 11 return k / 11 end
	local f = pts(N, true, T, rnd)
	check.eq(#f, 8); check.eq(#pts(N, false, T, rnd), 3); check.eq(f[8].delay, 56)
	for i = 2, 8 do
		local d = math.sqrt(f[i].pos.x ^ 2 + (f[i].pos.z - 1000) ^ 2)
		check.eq(d >= 80 - 1e-6 and d <= 200 + 1e-6, true, "0.4 .. 1 x 2.5 x 80")
	end
	local o = Spells.spawn("thunder", 1, true, { pos = w[1].pos, yaw = 0, form = W, points = w })
	local v = go(o, {})
	check.eq(o.gfr, 24 + 16); check.eq(#v, 4 * 10 * 2)
	check.eq(v[1].g, 6); check.eq(v[1].tier, 11)
end)

run("bolts_have_their_own_timers", function()
	local pts = Spells.thunder_points(O, 0, { x = 0, y = 0, z = 0 }, 1, false, M, flat)
	local o = Spells.spawn("thunder", 1, false, { pos = O, yaw = 0, form = M, points = pts })
	o.group = "1:1"
	local st, n = {}, 0
	for _, v in ipairs(go(o, {})) do if Spells.take(o, "npc", st, v, v.g, false) then n = n + 1 end end
	check.eq(n, 4, "each bolt hits once")
	local p = Spells.spawn("thunder", 1, false, { pos = O, yaw = 0, form = M, points = pts })
	p.group, st, n = "1:2", {}, 0
	for _, v in ipairs(go(p, {})) do if Spells.take(p, "ply", st, v, v.g, true) then n = n + 1 end end
	check.eq(n, 2, "a player: 30 GFR between two attacks")
end)

run("magnet_second_attack", function()
	local o = Spells.spawn("magnet", 1, false, { pos = O, form = W })
	local n, first = { [658] = 0, [976] = 0 }, nil
	for _, v in ipairs(go(o, {})) do
		n[v.atkp] = n[v.atkp] + 1
		if v.atkp == 976 then first = first or v.g check.eq(v.r, 50) check.eq(v.part, 2) end
	end
	check.eq(n[658], 56); check.eq(n[976], 40); check.eq(first, 16)
end)

run("cure_and_tips", function()
	check.eq(Spells.heal(1, 10, M) ~= Spells.heal(1, 10), true)
	local r, l = Spells.blizzard_tips(O, 0, "m059", 4, N)
	check.near(r.x, 70, 1e-9); check.near(l.x, -70, 1e-9); check.eq(r.y, 120)
	r, l = Spells.blizzard_tips(O, 0, "m059", 6, W); check.eq(r.y, 90); check.eq(l, nil)
end)

run("form_pack", function()
	local pts = Spells.thunder_points({ x = 100, y = 0, z = 0 }, 0, nil, 1, true, N, flat, function() return 0.5 end)
	local o = Spells.spawn("thunder", 1, true, { pos = pts[1].pos, yaw = 1, form = N, points = pts, target = 12 })
	o.serial = 4
	local s = Spells.pack(o, 12.5)
	check.eq(#s < 400, true, #s)
	local u = Spells.unpack(s)
	check.eq(u.form, 5); check.eq(u.target, 12); check.eq(#u.points, 8); check.eq(u.points[3].delay, 16); check.eq(u.points[2].air, false)
	local b = Spells.spawn("blizzard", 1, true, { pos = O, pos2 = { x = 1, y = 2, z = 3 }, yaw = 0, form = N, shot = 5 })
	b.serial = 5
	local v = Spells.step(b, 3, {})
	Spells.reflected(b, v[4])
	u = Spells.unpack(Spells.pack(b, 1))
	check.eq(u.shot, 5); check.eq(u.pos2.y, 2); check.eq(u.stops[2], 1); check.eq(u.stops[1], nil)
	check.eq(#Spells.spawn(u.kind, u.lv, u.fin, u).parts, 2, "a client makes the same object")
	local r = Spells.spawn("reflect", 1, false, { pos = O, form = M }); r.serial = 6
	u = Spells.unpack(Spells.pack(r, 1)); check.eq(u.form, 4); check.eq(u.count, 0)
	local plain = Spells.spawn("fire", 1, false, { pos = O }); plain.serial = 7
	check.eq(Spells.unpack(Spells.pack(plain, 1)).form, nil); check.eq(Spells.pack(plain, 1):find("f%d"), nil)
	check.eq(Spells.unpack(Spells.pack(plain, 1) .. " zz"), nil)
end)

-- ---------------------------------------------------------------- core/loco.lua
local Loco = require("kh2sora.core.loco")
local Forms = require("kh2sora.core.forms")
local function track(z, n)
	local r = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, n do r.x[i], r.y[i], r.z[i], r.yaw[i] = 0, 0, z * i, 0 end
	return r
end
local function loco(name, fn)
	run(name, function()
		Loco.Magic.set_data(F)
		local root = {}
		for n in pairs(F.forms[M].motions) do root[n] = track(5, 50) end
		Loco.set_root({}, nil)
		Loco.set_root(root, M)
		local ok, err = pcall(fn)
		Loco.set_root(nil, M); Loco.set_root(nil)
		if not ok then error(err, 0) end
	end)
end
local LIST = { "fire", "blizzard", "thunder", "cure" }
local function inp(t)
	local i = { drive_on = true, formroot = false, magic = { on = true, two = true, forms = true, level = 1, spells = LIST }, stick = { x = 0, y = 0 } }
	for k, v in pairs(t or {}) do i[k] = v end
	return i
end
local function start(form, spell, air, t)
	local s = Loco.new(0)
	Loco.step(s, inp(), { on_ground = true, got_dz = 0, req_dz = 0 })
	s.form = form
	if air then s.mode, s.y = "fall", 500 Loco.step(s, inp(), { on_ground = false, got_dz = 0, req_dz = 0 }) end
	local i = inp(t); i.cast_slot = spell
	local r = Loco.step(s, i, { on_ground = not air, got_dz = 0, req_dz = 0 })
	return s, r
end

loco("loco_refused", function()
	local s = start(1, 1); check.eq(s.ev.cast_refused, "form", "Valor")
	s = start(M, 1, false, { magic = { on = true, two = true, level = 1, spells = LIST } })
	check.eq(s.ev.cast_refused, "form", "switch 0"); check.eq(s.mode ~= "cast", true)
end)

local W0 = { on_ground = true, got_dz = 0, req_dz = 0 }
loco("loco_ground", function()
	local s = start(M, 1)
	check.eq(s.ev.cast_refused, nil); check.eq(s.mode, "cast"); check.eq(s.atk, "m056")
	local z, shots = 0, {}
	for _ = 1, 60 do
		local r = Loco.step(s, inp(), W0)
		if s.mode == "cast" then z = z + r.move.z end
		if s.ev.cast_shot then shots[#shots + 1] = s.ev.cast_shot end
	end
	check.eq(#shots, 1); check.eq(shots[1].form, M); check.eq(shots[1].f, 8); check.eq(shots[1].shot, 1)
	check.eq(z > 200, true, "the root carries him, formroot 0: " .. z); check.eq(s.mode, "idle")
end)

loco("loco_five_shots", function()
	local s = start(N, 2)
	s.atk, s.gfr = "m060", 0
	local n = {}
	for _ = 1, 34 do
		Loco.step(s, inp(), W0)
		local c = s.ev.cast_shot
		if c then n[#n + 1] = c.shot .. "@" .. c.f end
	end
	check.eq(table.concat(n, " "), "1@10 2@20 3@30 4@40 5@50")
end)

loco("loco_revert_ends_it", function()
	local s = start(N, 1)
	for _ = 1, 5 do Loco.step(s, inp(), W0) end
	Loco.step(s, inp({ drive = { seq = 9, form = 0 } }), W0)
	check.eq(s.ev.cast_end, "revert"); check.eq(s.mode, "idle"); check.eq(s.form, 0)
	local a = start(N, 1, true)
	Loco.step(a, inp({ drive = { seq = 9, form = 0 } }), { on_ground = false, got_dz = 0, req_dz = 0 })
	check.eq(a.ev.cast_end, "revert"); check.eq(a.mode, "fall")
	local b = start(N, 1)
	Loco.step(b, inp({ drive_on = false }), W0)
	check.eq(b.ev.cast_end, "revert", "Drive switched off"); check.eq(b.mode, "idle")
	local c = start(N, 1)
	Loco.step(c, inp({ magic = { on = true, level = 1, spells = LIST } }), W0)
	check.eq(c.ev.cast_end, "off", "the spells of the forms switched off")
end)
