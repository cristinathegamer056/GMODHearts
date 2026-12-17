-- Tests for core/hitmap.lua: GMod damage -> KH2 hit (the whole mapping is GUESS, our notes).
local check = require("lib.check")
local HitMap = require("kh2sora.core.hitmap")
local D = HitMap.DMG

check.run("test_map_damage_ignored", function()
	check.eq(HitMap.from_damage(D.FALL, 20, 0, false), nil)
	check.eq(HitMap.from_damage(D.DROWN, 5, 0, false), nil)
	check.eq(HitMap.from_damage(D.FALL + D.BLAST, 5, 0, true), nil) -- a fall bit anywhere in the mask
	check.eq(HitMap.from_damage(D.GENERIC, 10, 0, false), nil)      -- no attacker (trigger_hurt, console)
	check.eq(HitMap.from_damage(D.CRUSH, 10, 0, false), nil)        -- world crush (a door)
	for _, n in ipairs({ "BURN", "SLOWBURN", "POISON", "NERVEGAS", "RADIATION", "ACID", "PARALYZE", "DROWNRECOVER",
		"DISSOLVE" }) do
		check.eq(HitMap.from_damage(D[n], 1, 0, true), nil, n .. " with an attacker")
	end
	check.eq(HitMap.from_damage(D.CRUSH, 10, 0, true).react, 3) -- a real attacker's crush still flinches
end)

check.run("test_map_blast_blow", function()
	local h = HitMap.from_damage(D.BLAST, 40, 0, true)
	check.eq(h.react, 4); check.eq(h.ks1, 32767); check.eq(h.ks2, 32767)
	local f = HitMap.from_damage(D.CLUB, 5, 20000, true) -- a big force alone is a blow
	check.eq(f.react, 4)
	check.eq(HitMap.from_damage(D.BLAST, 40, 0, false).react, 4) -- an explosion needs no attacker entity
end)

check.run("test_map_bullet_rule_a: a light bullet pushes only at half power (react 0x0C), a heavy one flinches", function()
	-- our rule A (s5): auto-fire must not stun-lock Sora; light bullets = push only (class 1: the mode stays)
	local heavy = 25 -- Params.hitBulletHeavy
	local h = HitMap.from_damage(D.BULLET, 5, 100, true) -- an SMG round
	check.eq(h.react, 0x0C); check.eq(h.ks1, 32767); check.eq(h.ks2, 32767)
	check.eq(HitMap.from_damage(D.BULLET, heavy - 1, 100, true).react, 0x0C)
	check.eq(HitMap.from_damage(D.BUCKSHOT, 8, 100, true).react, 0x0C, "one shotgun pellet")
	check.eq(HitMap.from_damage(D.BULLET + D.BUCKSHOT, 8, 100, true).react, 0x0C)
	check.eq(HitMap.from_damage(D.BULLET, heavy, 100, true).react, 3, "a .357 round flinches")
	check.eq(HitMap.from_damage(D.BULLET, 4, 20000, true).react, 4, "huge force is still a blow")
	check.eq(HitMap.from_damage(D.BULLET, 4, 0, false).react, 0x0C, "no attacker entity: still a bullet")
end)

check.run("test_map_bullet_flinch", function()
	local h = HitMap.from_damage(D.SLASH, 5, 100, true)
	check.eq(h.react, 3); check.eq(h.ks1, 32767); check.eq(h.ks2, 32767)
	check.eq(HitMap.from_damage(D.CLUB, 10, 19999, true).react, 3)
	check.eq(HitMap.from_damage(D.GENERIC, 10, 0, true).react, 3) -- generic WITH an attacker is a flinch
end)

check.run("test_hit_dir_blast_uses_explosion_not_thrower", function()
	local sora, thrower, boom = { x = 0, y = 0 }, { x = 100, y = 0 }, { x = 0, y = 50 }
	-- grenade: attacker = the thrower at +x, the explosion at +y: Sora goes away from the explosion (-y)
	local dx, dy = HitMap.hit_dir(true, sora, thrower, boom, 0, 0)
	check.eq(dx, 0); check.eq(dy, -50)
	-- no damage position: the horizontal force direction (already pointing away from the source)
	dx, dy = HitMap.hit_dir(true, sora, thrower, nil, -30, 40)
	check.eq(dx, -30); check.eq(dy, 40)
	-- neither: the attacker as the fallback
	dx, dy = HitMap.hit_dir(true, sora, thrower, nil, 0, 0)
	check.eq(dx, -100); check.eq(dy, 0)
	-- nothing at all
	check.eq(HitMap.hit_dir(true, sora, nil, nil, 0, 0), nil)
end)

check.run("test_hit_dir_other_damage_uses_attacker", function()
	local sora, att, pos = { x = 0, y = 0 }, { x = 100, y = 0 }, { x = 0, y = 50 }
	local dx, dy = HitMap.hit_dir(false, sora, att, pos, 0, 0)
	check.eq(dx, -100); check.eq(dy, 0) -- Sora - attacker (Ref 8.1), not the damage position
	dx, dy = HitMap.hit_dir(false, sora, nil, pos, 0, 0)
	check.eq(dx, 0); check.eq(dy, -50)
end)

check.run("test_map_trigger_hurt_dropped_any_damage_type", function()
	check.eq(HitMap.from_damage(D.BULLET, 10, 0, true, true), nil) -- a shock / laser trigger_hurt
	check.eq(HitMap.from_damage(D.BLAST, 10, 0, true, true), nil)
	check.eq(HitMap.from_damage(D.BULLET, 10, 0, true, false).react, 0x0C) -- same damage, no trigger: a light bullet
end)

-- cratefix: a prop Sora's own movement shoves (the crate the Keyblade lunge reaches) must not hurt him. KH2 has no
-- physics damage from a pushed prop. Args: prop v (3), prop pos (3), Sora pos (3), Sora vel x, y.
check.run("test_pushed_prop_is_not_an_attack", function()
	local P = HitMap.pushed_prop
	-- H4 log: crate at y -539.8 moving +y 472 u/s, Sora at y -576 moving +y 427 u/s into it
	check.eq(P(-10, 472, -54, 300, -539.8, -138, 300, -576, -147.7, 3.5, 427), true)
	-- a crate flying at him (-y), he stands still
	check.eq(P(0, -800, 0, 300, -500, -140, 300, -576, -148, 0, 0), false)
	-- rebounds off him while he stands still / walks away: must still hurt
	check.eq(P(0, 472, 0, 300, -540, -140, 300, -576, -148, 0, 0), false)
	check.eq(P(0, 472, 0, 300, -540, -140, 300, -576, -148, 0, -300), false)
	-- falling onto him with horizontal drift away, even while he lunges
	check.eq(P(0, 300, -600, 300, -560, -100, 300, -576, -148, 0, 427), false)
	-- almost directly above him
	check.eq(P(5, 5, 0, 300, -575, -100, 300, -576, -148, 0, 427), false)
	-- thresholds: prop speed away 49 / 51, Sora speed 99 / 101 (horizontal, 36 u apart)
	check.eq(P(0, 49, 0, 300, -540, -140, 300, -576, -148, 0, 427), false)
	check.eq(P(0, 51, 0, 300, -540, -140, 300, -576, -148, 0, 427), true)
	check.eq(P(0, 472, 0, 300, -540, -140, 300, -576, -148, 0, 99), false)
	check.eq(P(0, 472, 0, 300, -540, -140, 300, -576, -148, 0, 101), true)
	-- falling speed boundary
	check.eq(P(0, 472, -149, 300, -540, -140, 300, -576, -148, 0, 427), true)
	check.eq(P(0, 472, -151, 300, -540, -140, 300, -576, -148, 0, 427), false)
end)
