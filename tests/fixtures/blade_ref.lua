-- FIXTURE for tests/test_blade.lua: same shape as the git-ignored gen/blade.lua (name -> { win = {{start, stop, atkp,
-- group, power}...}, seg = { [gfr] = {gx, gy, gz, tx, ty, tz} } }), but with ONLY the numbers the Ref prints.
--   WINDOWS: KH2 notes 7.1 / 29 (a300 15..23 atkp 126, a302 20..32 atkp 128 and 38..47 atkp 147, a303 23..38
--   atkp 130, a330 12..23). The groups (a300 g1, a303 g2) are Ref 7.1 / hitbox section. The Ref prints no atkp / group for
--   a330 or a302's group, nor any Power: those fields are placeholders (g1, power 0), not KH2 data.
--   SEGMENTS: SYNTHETIC test positions, NOT KH2 data (the real ones come from the bake): a straight blade 100 cm long
--   along +z from (0, 100, 0), its tip row moving 2 cm per GFR along +x. Entry "sw" is a made-up window {10, 20} whose
--   blade jumps 200 cm in x between GFR 10 and 11 (to test the sweep).
local function slow(n)
	local seg = {}
	for f = 0, n do seg[f] = { 0, 100, 0, 2 * f, 100, 100 } end
	return seg
end
local sw = { [9] = { 0, 100, 0, 0, 100, 100 }, [10] = { 0, 100, 0, 0, 100, 100 }, [11] = { 200, 100, 0, 200, 100, 100 },
	[12] = { 200, 100, 0, 200, 100, 100 } }
return {
	a300 = { win = { { 15, 23, 126, 1, 0 } }, seg = slow(48) },
	a302 = { win = { { 20, 32, 128, 1, 0 }, { 38, 47, 147, 1, 0 } }, seg = slow(72) },
	a303 = { win = { { 23, 38, 130, 2, 0 } }, seg = slow(80) },
	a330 = { win = { { 12, 23, 131, 1, 0 } }, seg = slow(48) },
	sw = { win = { { 10, 20, 0, 1, 0 } }, seg = sw },
	-- aircombo2 task 4: SYNTHETIC entry "g6" (a group-6 window shaped as Aerial Finish's first, research air-finishers.md 3:
	-- 18..31 atkp 915 group 6), on the synthetic slow blade
	g6 = { win = { { 18, 31, 915, 6, 0 } }, seg = slow(116) },
	-- abilities_a task 4: windows DATA sora_hits.bin (read 2026-12-14), segment SYNTHETIC (the slow blade)
	a314 = { win = { { 28, 42, 876, 5, 250 }, { 5, 42, 162, 2, 0 } }, seg = slow(76) },
	a318 = { win = { { 8, 17, 1896, 2, 50 }, { 19, 25, 1897, 6, 100 }, { 17, 22, 162, 2, 0 }, { 22, 30, 161, 2, 0 } },
		seg = slow(60) },
	-- abilities_b task 5: windows DATA sora_hits.bin (read 2026-12-15), segment SYNTHETIC. a315's two are its BODY windows (sorabake
	-- FBODY puts them here too; group 19 is no Keyblade group), a319's is the deflect row
	a315 = { win = { { 32, 57, 911, 19, 25 }, { 57, 64, 912, 19, 150 } }, seg = slow(88) },
	a319 = { win = { { 14, 32, 162, 2, 0 } }, seg = slow(62) },
}
