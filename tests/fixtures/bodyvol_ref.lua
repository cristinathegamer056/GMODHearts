-- FIXTURE for tests/test_bodyvol.lua: gen/bodyvol.lua's shape (builder/gmod/combatdata.py build_bodyvol). Windows / shapes: DATA
-- sora_bodyvol.json (P_EX100.mset range 10, P_EX100.mdlx type 6), read 2026-12-14; the a320 track is SYNTHETIC (one point).
-- atkp: DATA 00battle atkp of build\kh2, read 2026-12-15 (merged into combat_ref's table by the tests).
local track = {}
for g = 20, 28 do track[g] = { 0, 113, 30 } end
local track346 = {}
for g = 64, 70 do track346[g] = { 0, 100, 0 } end -- SYNTHETIC too
return {
	gen = {
		motion = {
			a315 = { slot = 664, win = { { 32, 57, 911, 19 }, { 57, 64, 912, 19 }, { 32, 64, 124, 6 } } }, -- Explosion
			a319 = { slot = 680, win = { { 20, 30, 1869, 21 }, { 14, 32, 406, 6 } } }, -- Vicinity Break
			a320 = { slot = 684, win = { { 20, 28, 1581, 3 }, { 0, 20, 124, 6 } } }, -- Counterguard (stage C): the bone track
			a316 = { slot = 668, win = { { 34, 38, 854, 18 }, { 24, 38, 124, 6 } } }, -- Finishing Leap
			a346 = { slot = 788, win = { { 16, 56, 1900, 22 }, { 64, 70, 1903, 3 }, { 20, 70, 406, 6 }, { 20, 56, 1901, 23 } } }, -- Magnet Burst
		},
		shape = {
			[3] = { { row = 17, shape = 3, bone = 67, pos = { 0, 0, 0 }, ph = 0, r = 400, h = 400 } },
			[6] = { { row = 18, shape = 3, bone = 2, pos = { 0, 0, 0 }, ph = 0, r = 80, h = 80 } },
			[18] = { { row = 30, shape = 0, bone = 16384, pos = { 0, 0, 0 }, ph = 120, r = 350, h = 180 } },
			[22] = { { row = 34, shape = 0, bone = 16384, pos = { 0, 0, 0 }, ph = 80, r = 750, h = 450 } },
			[23] = { { row = 35, shape = 0, bone = 16384, pos = { 0, 0, 0 }, ph = 90, r = 130, h = 160 } },
			[19] = { { row = 31, shape = 0, bone = 16384, pos = { 0, 0, 0 }, ph = 120, r = 350, h = 180 } },
			[21] = { { row = 33, shape = 0, bone = 16384, pos = { 0, 0, 0 }, ph = 60, r = 450, h = 150 } },
		},
		track = { a320 = { [17] = track }, a346 = { [17] = track346 } },
	},
	atkp = {
		[911] = { power = 25, react = 9, ks1 = 3, ks2 = -1, flags = 32, type = 1, effect = 2, sound = -1, interval = 8, drive = 1, boost = 1 },
		[912] = { power = 150, react = 11, ks1 = 15, ks2 = 30, flags = 32, type = 1, effect = 2, sound = -1, interval = 0, drive = 3, boost = 1 },
		[1869] = { power = 125, react = 3, ks1 = 150, ks2 = 0, flags = 0, type = 1, effect = 2, sound = -1, interval = 0, drive = 3, boost = 0 },
		[1581] = { power = 100, react = 8, ks1 = 75, ks2 = 0, flags = 0, type = 1, effect = 2, sound = -1, interval = 0, drive = 3, boost = 0 },
		[854] = { power = 250, react = 9, ks1 = 50, ks2 = -5, flags = 0, type = 1, effect = 2, sound = -1, interval = 0, drive = 3, boost = 0 },
		[1900] = { power = 0, react = 5, ks1 = 0, ks2 = 0, swirl = 20, stat = 1, type = 1, effect = 0, sound = -1, interval = 0, drive = 0, boost = 2 },
		[1901] = { power = 25, react = 9, ks1 = 20, ks2 = -2, stat = 1, type = 1, effect = 1, sound = -1, interval = 0, drive = 1, boost = 0 },
		[1903] = { power = 150, react = 11, ks1 = 30, ks2 = 40, stat = 1, type = 1, effect = 2, sound = -1, interval = 0, drive = 3, boost = 0 },
		[124] = { power = 0, react = 0, ks1 = 32767, ks2 = 0, flags = 0, type = 3, effect = 0, sound = -1, interval = 0, drive = 0, boost = 0 },
		[406] = { power = 0, react = 0, ks1 = 32767, ks2 = 0, flags = 0, type = 2, effect = 0, sound = -1, interval = 0, drive = 0, boost = 0 },
		[162] = { power = 0, react = 0, ks1 = 32767, ks2 = 0, flags = 0, type = 2, effect = 0, sound = -1, interval = 0, drive = 0, boost = 0 },
	},
}
