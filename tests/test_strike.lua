-- Tests for core/strike.lua (phase 3 task 9): the pure parts of the server hit glue (sv_combat.lua / sv_react.lua).
local check = require("lib.check")
local Strike = require("kh2sora.core.strike")
local React = require("kh2sora.core.react")

check.run("test_step_range: same swing -> (gfr before, gfr after]; a new swing -> from GFR 0; no swing -> nil", function()
	local name, f0, f1, started = Strike.step_range({ atk = "a300", swing = 3, gfr = 14 }, { atk = "a300", swing = 3, gfr = 16 })
	check.eq(name, "a300")
	check.eq(f0, 14)
	check.eq(f1, 16)
	check.eq(started, false)
	name, f0, f1, started = Strike.step_range({ atk = nil, swing = 2, gfr = 30 }, { atk = "a300", swing = 3, gfr = 0 })
	check.eq(name, "a300")
	check.eq(f0, -1, "a new swing covers its GFR 0")
	check.eq(f1, 0)
	check.eq(started, true)
	-- a chained swing (same motion name never repeats in KH2, but the swing counter decides)
	name, f0, f1, started = Strike.step_range({ atk = "a301", swing = 4, gfr = 40 }, { atk = "a301", swing = 5, gfr = 0 })
	check.eq(f0, -1)
	check.eq(started, true)
	check.eq(Strike.step_range({ atk = "a300", swing = 3, gfr = 46 }, { atk = nil, swing = 3, gfr = 0 }), nil, "swing ended")
end)

check.run("test_strike_damage: Def 0 for others (GUESS), Sora's Def 2 for a Sora target; x hp scale", function()
	check.eq((Strike.damage({ power = 100, stat = 1 }, false, 5)), 7, "wisdom task 8: CriticalAdjust 1 = Magic 6 + 1")
	check.eq((Strike.damage({ power = 100, stat = 0 }, false, 5)), 5)
	local kh2, gm = Strike.damage({ power = 100 }, false, 5)
	check.eq(kh2, 5, "A300 power 100, Str 5 - Def 0")
	check.eq(gm, 25)
	kh2, gm = Strike.damage({ power = 33 }, false, 5)
	check.eq(kh2, 2, "A302 second window")
	check.eq(gm, 10)
	kh2, gm = Strike.damage({ power = 100 }, true, 5)
	check.eq(kh2, 3, "Str 5 - Sora's Def 2")
	check.eq(gm, 15)
	check.eq((Strike.damage({ power = 100 }, false, 5, 7)), 9, "Fenrir's Attack 7 (keyblades task 6)")
	kh2, gm = Strike.damage({ power = 0 }, false, 5)
	check.eq(kh2, 0)
	check.eq(gm, 0)
end)

check.run("test_enclose: one sphere around every blade sphere", function()
	local c, r = Strike.enclose({ { c = { x = 0, y = 0, z = 0 }, r = 1 }, { c = { x = 10, y = 0, z = 0 }, r = 2 } })
	check.near(c.x, 5, 1e-9)
	check.near(r, 7, 1e-9)
	check.eq(Strike.enclose({}), nil)
end)

local function total(d)
	local h, v, n = 0, 0, 0
	for _ = 1, 1000 do
		for _, m in ipairs(Strike.drive_take(d, 1 / 66)) do
			h, v, n = h + m.h, v + m.v, n + 1
		end
		if d.done then break end
	end
	return h, v, n
end

check.run("test_drive_push: the push path plays one 2-GFR step per 1/30 s, whole length, then done", function()
	local plan = { kind = "push", power = 125 }
	local path = React.push_path(125)
	local want = 0
	for _, x in ipairs(path) do want = want + x end
	local d = Strike.drive_new(plan)
	check.eq(d.kind, "push")
	local h, v, n = total(d)
	check.near(h, want, 1e-9, "whole push")
	check.eq(v, 0)
	check.eq(n, #path)
	check.eq(d.done, true)
	-- pacing: 1 s of ticks = 30 steps at most
	local d2 = Strike.drive_new({ kind = "blow", up = 15, out = 10 })
	local steps = 0
	for _ = 1, 66 do steps = steps + #Strike.drive_take(d2, 1 / 66) end
	check.eq(steps, math.min(30, #React.blow_path(15, 10)))
end)

check.run("test_drive_blow: blow path h / v; nil plan -> no drive", function()
	local path = React.blow_path(15, 10)
	local d = Strike.drive_new({ kind = "blow", up = 15, out = 10 })
	local h, v, n = total(d)
	local wh, wv = 0, 0
	for _, p in ipairs(path) do wh, wv = wh + p[1], wv + p[2] end
	check.near(h, wh, 1e-9)
	check.near(v, wv, 1e-9)
	check.eq(n, #path)
	check.eq(Strike.drive_new(nil), nil)
end)

check.run("test_first_speed: cm per GFR of the path's first step (props, the death force)", function()
	local p = React.push_path(125)
	local h, v = Strike.first_speed({ kind = "push", power = 125 })
	check.near(h, p[1] / 2, 1e-9)
	check.eq(v, 0)
	local b = React.blow_path(15, 10)
	h, v = Strike.first_speed({ kind = "blow", up = 15, out = 10 })
	check.near(h, b[1][1] / 2, 1e-9)
	check.near(v, b[1][2] / 2, 1e-9)
	h, v = Strike.first_speed(nil)
	check.eq(h, 0)
	check.eq(v, 0)
end)

check.run("test_strike_damage_attack", function()
	check.eq(Strike.damage({ power = 100 }, false, 5, 6), 8, "Strength 2 + 6")
	check.eq(Strike.damage({ power = 100 }, true, 5, 6), 6, "Sora's Def 2")
	check.eq(Strike.damage({ power = 100 }, false, 5), 5)
end)

check.run("strike_catch_drive", function()
	-- master review I2: a catch has no path: one mark per 2-GFR step until the attack lets go (sv_react.lua)
	local d = Strike.drive_new({ kind = "catch", lo = 150, hi = 250, swirl = 30 }, 0.5)
	check.eq(d.kind, "catch"); check.eq(d.hold, 200); check.eq(d.swirl, 30); check.eq(d.done, false)
	check.eq(#Strike.drive_take(d, 1 / 60), 0); check.eq(#Strike.drive_take(d, 1 / 60), 1)
	check.eq(#Strike.drive_take(d, 0.5), 15); check.eq(d.done, false, "never done by itself")
	local h, v = Strike.first_speed({ kind = "catch", lo = 1, hi = 2, swirl = 3 })
	check.eq(h, 0); check.eq(v, 0)
end)

-- final task 6: the frames of a motion that is no swing
check.run("motion_range", function()
	local function run(m, b, a, len, loop)
		local m2, st, out = Strike.motion_range(m, b, a, len, loop)
		local t = {}
		for _, r in ipairs(out) do t[#t + 1] = r[1] .. ".." .. r[2] .. "+" .. r[3] end
		return m2, st, table.concat(t, " ")
	end
	local m, st, r = run(nil, { mseq = 1, gfr = 9 }, { motion = "jump", mseq = 2, gfr = 0 }, 48, 24)
	check.eq(st, true); check.eq(r, "-1..0+0")
	m, st, r = run(m, { mseq = 2, gfr = 4 }, { motion = "jump", mseq = 2, gfr = 6 }, 48, 24)
	check.eq(st, false); check.eq(r, "4..6+0")
	m, st, r = run(m, { mseq = 2, gfr = 46 }, { motion = "jump", mseq = 2, gfr = 49 }, 48, 24)
	check.eq(r, "46..47+0 23..25+24", "frame 48 = frame 24 again")
	m, st, r = run(m, { mseq = 2, gfr = 80 }, { motion = "jump", mseq = 2, gfr = 82 }, 48, 24)
	check.eq(r, "32..34+48")
	-- a lean inside the glide: the motion from its frame 0, but the same attack (EXE: the row and the group stay), so its
	-- clock goes on (+20)
	m = run(nil, { mseq = 4, gfr = 9 }, { motion = "glide", mseq = 5, gfr = 0 }, 60, 0)
	m.key = "m1"
	m, st, r = run(m, { mseq = 5, gfr = 20 }, { motion = "glide_l", mseq = 5, gfr = 22 }, 60, 0)
	check.eq(st, false); check.eq(r, "-1..2+20"); check.eq(m.key, "m1", "the same book")
	m, st, r = run(m, { mseq = 5, gfr = 78 }, { motion = "glide_l", mseq = 5, gfr = 81 }, 60, 0)
	check.eq(r, "58..59+20 -1..1+80")
	m, st, r = run(m, { mseq = 5, gfr = 81 }, { motion = "glide_r", mseq = 5, gfr = 83 }, 60, 0)
	check.eq(st, false); check.eq(r, "-1..2+81")
	m, st = run(m, { mseq = 5, gfr = 90 }, { motion = "glide", mseq = 6, gfr = 0 }, 60, 0)
	check.eq(st, true, "a new glide (from the hover too) is a new attack")
	m, st = run(m, { mseq = 6, gfr = 9 }, { motion = "fall", mseq = 6, gfr = 11 }, 36, 20)
	check.eq(st, true, "another motion")
	-- once through: nothing after the end
	m = run(nil, { mseq = 6, gfr = 9 }, { motion = "land", mseq = 7, gfr = 0 }, 32, nil)
	m, st, r = run(m, { mseq = 7, gfr = 30 }, { motion = "land", mseq = 7, gfr = 36 }, 32, nil)
	check.eq(r, "30..32+0")
end)

check.run("strike_pierces_guard", function()
	-- DATA 00battle atkp Type: 197 / 198 (Valor a304), 200 (a332), 876 (a314), 1897 (a318), 1100 / 1101 (Master a333) = 1
	check.eq(Strike.pierces({ power = 150, type = 1 }), true); check.eq(Strike.pierces({ power = 100, type = 0 }), nil)
	check.eq(Strike.pierces({ power = 100 }), nil, "a row without a type"); check.eq(Strike.pierces(nil), nil)
end)

check.run("magic_stat: a row with stat 1 uses Magic, anything else Strength as before (magic task 5)", function()
	check.eq((Strike.damage({ power = 250, stat = 1 }, false, 5)), 18, "Blizzard 250 x 7")
	check.eq((Strike.damage({ power = 50, stat = 1 }, false, 5)), 4, "Fire 50 x 7")
	check.eq((Strike.damage({ power = 250, stat = 1 }, false, 5, 6)), 30, "Blizzard 250 x 12: the held Keyblade's Magic")
	check.eq((Strike.damage({ power = 250, stat = 0 }, false, 5)), 13, "Strength 5")
	check.eq((Strike.damage({ power = 250 }, false, 5)), 13)
	check.eq((Strike.damage({ power = 250, stat = 1 }, true, 5)), 13, "a Sora target: Def 2")
end)

check.run("strike_element_boost_first", function() -- magic 2: EXE
	local Strike = require("kh2sora.core.strike")
	local sup = { lim = { comboUp = 10, comboGround = 3, airComboUp = 0, comboAir = 0 }, d74 = 1, elem = function(k) return k + 3 end }
	local k, _, i = Strike.damage({ power = 200, boost = 1 }, false, 1, nil, sup)
	check.eq(i.base, 13); check.eq(k, 15, "13 + ceil(1.3), not 11 + 3")
end)

check.run("damage_attack_then_sup", function() -- 4th the Keyblades' Attack (master3 work / kb), 5th the support table
	local Damage, Strike = require("kh2sora.core.damage"), require("kh2sora.core.strike")
	local real, seen = Damage.sora_str, nil
	Damage.sora_str = function(a) seen = a; return real() end
	local _, _, info = Strike.damage({ power = 100 }, false, 1, 8)
	check.eq(seen, 8); check.eq(info, nil)
	_, _, info = Strike.damage({ power = 100 }, false, 1, nil, { d74 = 0, lim = {} })
	Damage.sora_str = real
	check.eq(seen, nil); check.eq(type(info), "table")
end)

-- bossboost work: the attacker's steps after the base damage, shared by every victim (EXE): the element Boost
-- (ceil(pct x d / 100)), then Combo Boost / Air Combo Boost (d + ceil(n x pct x d / 100)). The order changes the rounding
check.run("test_boosts: element Boost first, then Combo Boost; either alone; none", function()
	local Abil = require("kh2sora.core.abil")
	local fire = function(k) return math.floor((k * 120 + 99) / 100) end
	local sup = { lim = Abil.limits({ comboboost = 1 }), d74 = 3 }
	local k, info = Strike.boosts(11, 1, sup, fire)
	check.eq(k, 19, "ceil(13.2) = 14, then 14 + ceil(4.2) = 19 (the other order: 18)")
	check.eq(info.base, 14); check.eq(info.pct, 30)
	check.eq((Strike.boosts(11, 1, sup, nil)), 15, "Combo Boost alone")
	k, info = Strike.boosts(11, 1, nil, fire)
	check.eq(k, 14, "element Boost alone (support feature 0: no sup)"); check.eq(info, nil)
	check.eq((Strike.boosts(11, 2, sup, nil)), 11, "a ground Boost on an air finisher: nothing")
	check.eq((Strike.boosts(11, nil, nil, nil)), 11)
	check.eq((Strike.boosts(0, 1, sup, fire)), 0, "a hit the resistance took to 0 stays 0")
	-- Strike.damage still runs the same steps
	local sup2 = { lim = Abil.limits({ comboboost = 1 }), d74 = 3, elem = fire }
	local kd, _, i2 = Strike.damage({ power = 200, boost = 1 }, false, 1, nil, sup2)
	check.eq(kd, (Strike.boosts(10, 1, sup2, fire))); check.eq(i2.base, 12); check.eq(i2.pct, 30)
end)
