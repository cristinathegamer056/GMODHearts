-- Tests for core/damage.lua (phase 3 task 6). Formula EXE (read in Ghidra, task 6 step 0).
local check = require("lib.check")
local Damage = require("kh2sora.core.damage")

check.run("test_damage_base: Sora Str 5 vs Def 0: A300 100 -> 5, A301 65 -> 4, A302b 33 -> 2, A303 150 -> 8, A304 200 -> 10", function()
	check.eq(Damage.sora_str(), 5, "soraStr + keyAttack")
	for _, c in ipairs({ { 100, 5 }, { 65, 4 }, { 33, 2 }, { 150, 8 }, { 200, 10 } }) do
		check.eq(Damage.kh2(c[1], 5, 0), c[2], "power " .. c[1])
	end
	check.eq(Damage.kh2(100, 5, 2), 3, "Str 5 vs Sora's Def 2")
end)

check.run("test_damage_floor: Str 2 vs Def 5 -> 1 (stat floor, GUESS 1); power 0 -> 0", function()
	check.eq(Damage.kh2(100, 2, 5), 1, "negative stat")
	check.eq(Damage.kh2(1, 5, 0), 1, "ceil")
	check.eq(Damage.kh2(0, 5, 0), 0, "power 0 deals nothing")
end)

check.run("test_damage_per_blade: Power 25 / 100 / 150 x the Kingdom Key, Fenrir, Sweet Memories (research R2)", function()
	for _, b in ipairs({ { 3, 2, 5, 8 }, { 7, 3, 9, 14 }, { 0, 1, 2, 3 } }) do
		for i, p in ipairs({ 25, 100, 150 }) do
			check.eq(Damage.kh2(p, Damage.sora_str(b[1]), 0), b[i + 1], "Attack " .. b[1] .. " power " .. p)
		end
	end
	check.eq(Damage.kh2(100, Damage.sora_str(0), 2), 1, "Sweet Memories against a Sora (Def 2): floor 1")
	check.eq(Damage.sora_str(), Damage.sora_str(3), "no argument = the Kingdom Key")
end)

check.run("test_to_gmod: 5 x scale 5 = 25", function()
	check.eq(Damage.to_gmod(5, 5), 25)
	check.eq(Damage.to_gmod(0, 5), 0)
	check.eq(Damage.to_gmod(1, 0.2), 1, "a hit never rounds to nothing")
end)

-- EXE (guesses-ghidra 2): the Strength is Sora's, the main Keyblade's + the form slot's Attack
check.run("test_damage_two_blades", function()
	check.eq(Damage.sora_str(6), 8, "Kingdom Key 3 + Star Seeker 3")
	check.eq(Damage.sora_str(), 5, "nil = the main Keyblade alone")
	check.eq(Damage.kh2(100, Damage.sora_str(6), 0), 8)
end)

check.run("sora_mag: Magic 6 + the Kingdom Key's 1 (magic task 5)", function()
	check.eq(Damage.sora_mag(), 7); check.eq(Damage.sora_mag(6), 12, "another Keyblade's (D-KB-8)")
end)

check.run("sora_mag (wisdom task 4)", function()
	check.eq(Damage.sora_mag(), 7, "Magic 6 + the Kingdom Key's 1")
	check.eq(Damage.sora_mag(4), 10, "another Keyblade's Magic")
	check.eq(Damage.kh2(20, Damage.sora_mag(), 0), 2, "a Wisdom bullet, Power 20")
	check.eq(Damage.kh2(100, Damage.sora_mag(), 0), 7, "the last one, Power 100")
end)

-- the victim's own floor and cap (his sheet +0x1A4 / +0x1A0; EXE)
check.run("the victim's floor and cap hold Strength - Defense: first the cap, then the floor; nil = the floor of 1", function()
	check.eq(Damage.kh2(100, 55, 51, nil, nil, 9, 27), 9, "4 -> 9")
	check.eq(Damage.kh2(100, 10, 51, nil, nil, 9, 27), 9, "below the Defense")
	check.eq(Damage.kh2(100, 65, 51, nil, nil, 9, 27), 14, "between")
	check.eq(Damage.kh2(100, 151, 51, nil, nil, 9, 27), 27)
	check.eq(Damage.kh2(100, 151, 51, nil, nil, 30, 27), 30, "the floor wins (EXE's order)")
	check.eq(Damage.kh2(25, 55, 51, 100, 100, 9, 27), 3); check.eq(Damage.kh2(100, 55, 51, 25, 100, 9, 27), 3, "the resistance after it")
	check.eq(Damage.kh2(0, 55, 51, nil, nil, 9, 27), 0); check.eq(Damage.kh2(100, 10, 51), 1)
end)
