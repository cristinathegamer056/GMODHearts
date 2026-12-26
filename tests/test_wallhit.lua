-- Tests for core/wallhit.lua and Loco's wall modes (FX plan task 6): a Keyblade swing that touches the world (BG Hit) plays
-- KH2's wall spark + clank and rebounds Sora (EXE: A320 on the ground, A350 in the air, push 50).
-- Made-up atkp rows (flags bit 0 = BG Hit); the real rows are DATA 00battle atkp (126 / 128 / 131 have it).
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local WallHit = require("kh2sora.core.wallhit")
local Pack = require("kh2sora.core.loco_pack")
local Params = require("kh2sora.core.params")

Loco.Combo.set_data(require("fixtures.combat_ref")) -- "fall" is a free motion: the lock counts down instead of clearing
local ATKP = { [126] = { flags = 1 }, [127] = { flags = 0 }, [128] = { flags = 1 }, [129] = { flags = 32 },
	[131] = { flags = 1 }, [147] = { flags = 0 } }
local WIN = { start = 10, stop = 20 }
local GROUND = { on_ground = true, got_dz = 0, req_dz = 0 }
local AIR = { on_ground = false, got_dz = 0, req_dz = 0 }

check.run("wallhit_bg_rows_only", function()
	for _, id in ipairs({ 126, 128, 131 }) do
		check.eq(WallHit.check(ATKP[id], 12, WIN, false), true, "atkp " .. id)
	end
	for _, id in ipairs({ 127, 129, 147 }) do
		check.eq(WallHit.check(ATKP[id], 12, WIN, false), false, "atkp " .. id)
	end
	check.eq(WallHit.check(nil, 12, WIN, false), false, "no row")
	check.eq(WallHit.check(ATKP[126], 12, nil, false), false, "no window")
end)

check.run("wallhit_window_edges", function()
	check.eq(WallHit.check(ATKP[126], 9, WIN, false), false, "before")
	check.eq(WallHit.check(ATKP[126], 10, WIN, false), true, "first GFR")
	check.eq(WallHit.check(ATKP[126], 19, WIN, false), true, "last GFR (the end is out, as Blade.window)")
	check.eq(WallHit.check(ATKP[126], 20, WIN, false), false, "after")
	check.eq(WallHit.check(ATKP[126], 20, { start = 10, stop = 20, over = 21 }, false), true, "an open window: the motion's last GFR")
end)

check.run("wallhit_once_per_attack", function()
	check.eq(WallHit.check(ATKP[126], 12, WIN, false), true)
	check.eq(WallHit.check(ATKP[126], 12, WIN, true), false, "done: not again")
	-- the caller's latch: one swing, many frames
	local done, n = false, 0
	for g = 10, 20 do
		if WallHit.check(ATKP[126], g, WIN, done) then
			n = n + 1
			done = true
		end
	end
	check.eq(n, 1)
end)

local function swing(mode, atk, gfr)
	local s = Loco.new(0)
	s.mode, s.atk, s.gfr = mode, atk, gfr
	s.d74 = 2
	return s
end

check.run("loco_wall_mode", function()
	-- ground: A320 ("wall"), the push (power 50 x 0.1 cm/GFR decaying 0.9: about 41 cm) along -facing, then idle
	local s = swing("attack", "a300", 12)
	s.yaw, s.want_yaw = math.pi / 2, math.pi / 2 -- facing +x
	check.eq(WallHit.start(Loco, s, true), true)
	check.eq(s.mode, "wall")
	check.eq(s.atk, nil, "the swing is over")
	check.eq(s.d74, 1, "EXE d74 - 1")
	check.eq(s.connected, true, "EXE +0x120 bit 25")
	local req = Loco.step(s, {}, GROUND)
	check.eq(s.ev.swing_end, true, "the swing's end is seen by the step after the rebound")
	check.eq(req.anim, "wall")
	check.eq(s.gfr, 0, "the first step shows GFR 0")
	check.eq(req.air, false)
	local x, z = req.move.x, req.move.z
	local frames = 1
	while s.mode == "wall" and frames < 60 do
		req = Loco.step(s, {}, GROUND)
		x, z = x + req.move.x, z + req.move.z
		frames = frames + 1
	end
	check.eq(s.mode, "idle", "ends to idle")
	check.near(x, -Params.pushFactor.value * Params.wallPush.value * (1 - 0.9 ^ 16) / 0.1, 1.0, "pushed back along -facing")
	check.near(z, 0, 1e-6)
	check.eq(x < -35 and x > -45, true, "about 41 cm")
	-- the stick leaves it only from the free frame (40)
	local t = swing("attack", "a300", 12)
	WallHit.start(Loco, t, true)
	local stick = require("kh2sora.core.stick").read(0, 1)
	Loco.step(t, { stick = stick }, GROUND)
	Loco.step(t, { stick = stick }, GROUND)
	check.eq(t.mode, "wall", "GFR 2: no command yet")
	while t.gfr < 38 do Loco.step(t, {}, GROUND) end
	Loco.step(t, { stick = stick }, GROUND)
	check.eq(t.mode ~= "wall", true, "GFR 40: the stick leaves")

	-- air: A350 ("airwall"), the hop back (h 50, 2.4 cm/GFR along -facing), 40 GFR, then Fall
	local a = swing("airattack", "a330", 12)
	a.yaw, a.want_yaw, a.y = math.pi / 2, math.pi / 2, 100
	a.arc = { h = 60, apex = 10, base = 40 }
	a.air = 14
	check.eq(WallHit.start(Loco, a, true), true)
	check.eq(a.mode, "airwall")
	check.eq(a.d74, 1)
	req = Loco.step(a, {}, AIR)
	check.eq(req.anim, "airwall")
	check.eq(req.air, true)
	check.near(a.vel.x, -50 * Params.hitBackToJump.value * 0.95, 1e-6, "hop back 2.4 cm/GFR, braked once")
	check.near(a.vel.z, 0, 1e-6)
	local g = 0
	while a.mode == "airwall" and g < 80 do
		Loco.step(a, {}, AIR)
		g = g + 1
	end
	check.eq(a.mode, "fall", "next motion Fall")
	check.eq(a.gfr, 0)
	check.eq(g, Params.airWallFrames.value / Params.physStep.value, "A350 length")
	check.eq(a.cmd_lock, 18, "A350's frame trigger: the attack command refused for 20 GFR (2 of them counted in that step)")
	-- not in a swing: nothing
	local i = Loco.new(0)
	check.eq(WallHit.start(Loco, i, true), false)
	check.eq(i.mode, "idle")
end)

check.run("loco_wall_allow_combo_from_16", function()
	-- A320's ALLOW_COMBO (range 11) from GFR 16 (gen/combat.lua combo_from 16, DATA): a swing press is taken from there,
	-- before the free frame 40 (jump / roll / stick still wait for it); the rebound set `connected`, so the combo goes on
	local data = require("fixtures.combat_ref")
	data.motion = data.motion or {}
	data.motion.wall = { combo_from = 16, frames = 60, free_from = 40 }
	Loco.Combo.set_data(data)
	local press = { attack_pressed = true, combo_ctx = {} }
	local s = swing("attack", "a300", 12)
	WallHit.start(Loco, s, true)
	while s.gfr < 12 do Loco.step(s, {}, GROUND) end
	Loco.step(s, press, GROUND) -- GFR 14
	check.eq(s.gfr, 14)
	check.eq(s.mode, "wall", "GFR 14: refused")
	Loco.step(s, press, GROUND) -- GFR 16
	check.eq(s.mode, "attack", "GFR 16: the swing press is taken")
	check.eq(s.swing > 0, true)
	-- jump still refused until 40
	local j = swing("attack", "a300", 12)
	WallHit.start(Loco, j, true)
	while j.gfr < 20 do Loco.step(j, {}, GROUND) end
	Loco.step(j, { jump_pressed = true, jump_down = true }, GROUND)
	check.eq(j.mode, "wall", "jump refused at 22")
	-- the air wall has no combo range
	local a = swing("airattack", "a330", 12)
	a.arc = { h = 60, apex = 10, base = 40 }
	WallHit.start(Loco, a, true)
	Loco.step(a, {}, AIR)
	Loco.step(a, press, AIR)
	check.eq(a.mode, "airwall")
end)

check.run("loco_wall_feature_off", function()
	local s = swing("attack", "a300", 12)
	check.eq(WallHit.start(Loco, s, false), false)
	check.eq(s.mode, "attack")
	check.eq(s.d74, 2)
	local a = swing("airattack", "a330", 12)
	check.eq(WallHit.start(Loco, a, false), false)
	check.eq(a.mode, "airattack")
end)

check.run("loco_wall_pack", function()
	check.eq(Pack.mode_id("wall") > 0, true)
	check.eq(Pack.mode_id("airwall") > 0, true)
	check.eq(Pack.mode_id("guard"), 14, "old ids stay")
	check.eq(Pack.mode_id("reflect"), 15)
	local s = swing("attack", "a300", 12)
	WallHit.start(Loco, s, true)
	Loco.step(s, {}, GROUND)
	local u = Pack.unpack(Pack.pack(s))
	check.eq(u.mode, "wall")
	local a = swing("airattack", "a330", 12)
	a.arc = { h = 60, apex = 10, base = 40 }
	WallHit.start(Loco, a, true)
	Loco.step(a, {}, AIR)
	local v = Pack.unpack(Pack.pack(a))
	check.eq(v.mode, "airwall")
	check.eq(v.anim, "airwall", "the air wall's motion name survives the pack")
end)

check.run("loco_airwall_arc_starts_at_given_height", function()
	local s = swing("airattack", "a330", 12)
	s.y = -237.72
	check.eq(Loco.wall(s, -241.68), true)
	check.eq(s.arc.base, -241.68, "post-step height (s.y + this step's got_dz), not s.y")
	local s2 = swing("airattack", "a330", 12)
	s2.y = 5
	Loco.wall(s2)
	check.eq(s2.arc.base, 5, "no height given: s.y")
end)

-- master review I4: in a form the rebound reads the form's own blades and atkp rows, each hand with its own windows
check.run("wallhit_first_hands", function()
	local wins = {
		base = { a300 = { start = 15, stop = 23, atkp = 126 }, a330 = { start = 12, stop = 23, atkp = 131 } },
		valor_r = { a300 = { start = 32, stop = 40, atkp = 178 }, a330 = { start = 5, stop = 15, atkp = 228 } },
		valor_l = { a300 = { start = 7, stop = 20, atkp = 177 }, a330 = { start = 21, stop = 30, atkp = 227 } },
		master_r = { a330 = { start = 24, stop = 42, atkp = 1060 } },
	}
	local function window(name, g, key)
		local w = (wins[key or "base"] or {})[name]
		return w and g >= w.start and g <= w.stop and w or nil
	end
	local ROWS = { base = { [126] = { flags = 1 }, [131] = { flags = 1 } },
		valor = { [177] = { flags = 32 }, [178] = { flags = 33 }, [227] = { flags = 33 }, [228] = { flags = 1 } },
		master = { [1060] = { flags = 32 } } }
	local function run(name, keys, rows, f0, f1)
		local got = {}
		WallHit.each(name, f0, f1, keys, rows, window, function(g, win, key)
			got[#got + 1] = g .. ":" .. win.atkp .. ":" .. tostring(key)
		end)
		return table.concat(got, " ")
	end
	check.eq(run("a300", WallHit.BASE, ROWS.base, 21, 24), "22:126:nil", "base: no key; 23, the end, is out")
	check.eq(run("a300", { "valor_r", "valor_l" }, ROWS.valor, 0, 31), "", "Valor A300: not at the base window, not the left blade")
	check.eq(run("a300", { "valor_r", "valor_l" }, ROWS.valor, 38, 44), "39:178:valor_r")
	check.eq(run("a330", { "valor_r", "valor_l" }, ROWS.valor, 13, 22), "14:228:valor_r 21:227:valor_l 22:227:valor_l", "each hand")
	check.eq(run("a330", { "master_r", "master_l" }, ROWS.master, 0, 60), "", "Master: no BG Hit row at all")
	check.eq(run("a300", {}, nil, 0, 60), "", "a form without data: no rebound, never the base blade")
	-- the first touch stops
	local n = 0
	check.eq(WallHit.each("a300", 14, 23, WallHit.BASE, ROWS.base, window, function() n = n + 1 return true end), true)
	check.eq(n, 1)
end)

-- repel work: a block's rebound comes through the hit queue and is the wall's rebound (EXE), at once in this step
check.run("rebound by a block", function()
	local Hurt = require("kh2sora.core.hurt")
	local function go(mode, set)
		local s = Loco.new(0)
		s.mode, s.atk, s.gfr, s.d74, s.swing = mode, mode == "airattack" and "a330" or "a300", 20, 2, 3
		if mode == "airattack" then s.arc = { h = 100, apex = 0, base = 0 } end
		for k, v in pairs(set or {}) do s[k] = v end
		local seq = s.mseq
		Loco.step(s, { hit = { react = Hurt.REBOUND, ks1 = 0, ks2 = 0, dir = { x = 1, z = 0 }, low = false } },
			{ on_ground = mode ~= "airattack", got_dz = 0, req_dz = 0 })
		return s, s.mseq ~= seq
	end
	local s, new = go("attack")
	check.eq(s.hit_result, "rebound"); check.eq(s.mode, "wall"); check.eq(new, true); check.eq(s.d74, 1); check.eq(s.connected, true)
	check.eq(s.ev.swing_end, true); check.eq(s.gfr <= 2 and s.gfr >= 0, true, "its first frame " .. s.gfr)
	check.near(s.pdir.z, -1, 1e-9, "back along his own facing, not along the hit"); check.eq(s.pdir.x == 0, true)
	s = go("airattack"); check.eq(s.mode, "airwall"); check.eq(s.vel.z < 0, true)
	s = go("attack", { guard_inv = 40, iframes = 5 }); check.eq(s.mode, "wall", "his own invulnerable frames do not stop it")
	for _, m in ipairs({ "limit", "airlimit", "cast" }) do -- no blade of a swing: nothing (Loco.wall)
		local l = Loco.new(0); l.mode, l.atk, l.gfr = m, "k404", 10
		check.eq(Loco.hit(l, { react = Hurt.REBOUND, ks1 = 0, ks2 = 0, dir = { x = 1, z = 0 } }), false, m); check.eq(l.mode, m)
	end
	s = go("idle", { atk = false }); check.eq(s.mode, "idle", "no swing any more: nothing"); check.eq(s.hit_result, false)
end)

check.run("a face that KH2 itself marks for attacks (Twilight Town): it counts as it is, whatever way it looks and however low", function()
	local function tr(nz, z, solid) return { Hit = true, StartSolid = solid == true, HitNormal = { x = 0, y = 0, z = nz }, HitPos = { x = 0, y = 0, z = z } } end
	for _, t in ipairs({ tr(0, 40), tr(0, 5), tr(1, 0), tr(-1, 90) }) do
		check.eq(WallHit.is_wall(t, 0, 18, true, true), true)
		check.eq(WallHit.is_wall(t, 0, 18, false, true), true)
	end
	check.eq(WallHit.is_wall(tr(1, 0), 0, 18, false), false, "a map's own floor does not")
	check.eq(WallHit.is_wall(tr(0, 40, true), 0, 18, true, true), false, "started in something")
	check.eq(WallHit.is_wall({ Hit = false }, 0, 18, true, true), false)
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/sh_move.lua", "rb")) local s = f:read("*a") f:close()
	check.eq(s:find('WallHit.is_wall(tr, pos.z, ply:GetStepSize(), s.mode ~= "airattack", mark ~= nil)', 1, true) ~= nil, true, "the Move hook hands the mark on")
end)
