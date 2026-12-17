-- FIXTURE for tests/test_limit.lua and test_loco.lua: the numbers of the Limit motions the research notes print (GFR windows, the ptya
-- rows 52..56; our notes, DATA P_EX100_KH1F.mset / 00battle ptya pointer 66). Same shape as the
-- git-ignored gen/limit_combat.lua / limit_rootmotion.lua; root tracks are made up (even speed). Nothing is read from game files.
local function r(id, motion, jump, jmax, jmin, smin, smax, flag)
	return { id = id, type = 0, sub = -1, flag = flag or 1, motion = motion, slot = motion * 4, jump = jump, jmax = jmax, jmin = jmin, smin = smin,
		smax = smax, near = 0, far = 0, low = 0, high = 0, inmin = 1, inmax = 1, distadj = 85, ability = 0, offset = 0 }
end
local function bash(frames, a, b, cmd) return { frames = frames, nofall = { 0, a + 10 }, react = { { a, b, cmd } } } end
local combat = {
	ptya = {
		[0] = r(5, 151, 0, 0, 0, 0, 0, 0), [1] = r(11, 173, 0, 0, 0, 0, 0, 0), [2] = r(9, 181, 21, 71, 21, -8, 8, 1),
		[3] = r(52, 242, 60, 200, 30, -8, 8, 0), [4] = r(53, 243, 40, 80, 20, -8, 8), [5] = r(54, 244, 40, 80, 20, -8, 8),
		[6] = r(55, 245, 40, 80, 20, -8, 8), [7] = r(56, 246, 40, 80, 20, 0, 0),
	},
	atkp = {},
	motion = {
		idle = { frames = 60, free_from = 0 }, walk = { frames = 40, free_from = 0 }, run = { frames = 30, free_from = 0 },
		land = { frames = 20, free_from = 12 },
		a300 = { frames = 48, combo_from = 23 }, a330 = { frames = 60, combo_from = 22 }, guard = { frames = 60, free_from = 35 },
		k400 = { frames = 28, nohit = { { 0, 27 } }, nofall = { 0, 27 }, turn = { { 0, 27, 15 } }, cmdlock = 8 },
		k401 = { frames = 54, nohit = { { 0, 12 } }, nofall = { 0, 26 }, fu1 = { 16, 46 }, fu2 = { 16, 46 }, turn = { { 0, 6, 30 } }, cmdlock = 8 },
		k402 = { frames = 82, nohit = { { 0, 48 } }, nofall = { 0, 32 }, cmdlock = 8 },
		k410 = bash(170, 120, 136, 702), k411 = bash(60, 20, 30, 702), k412 = bash(60, 24, 34, 702), k413 = bash(60, 24, 34, 702),
		k414 = bash(60, 24, 34, 702), k415 = bash(60, 30, 46, 703), k416 = { frames = 80, nohit = { { 0, 42 } }, cmdlock = 8 },
		k420 = { frames = 24, nohit = { { 0, 23 } } }, k421 = { frames = 52, nohit = { { 0, 51 } }, t9 = { 8 } },
		k422 = { frames = 86, nohit = { { 0, 85 } }, t9 = { 27 } }, k423 = { frames = 62, fu1 = { 0, 38 }, fu2 = { 0, 38 } },
		k430 = { frames = 18, nohit = { { 0, 17 } } },
		k431 = { frames = 14, nohit = { { 0, 13 } }, noland = { { 0, 13 } } }, k432 = { frames = 16, nohit = { { 0, 15 } }, noland = { { 0, 15 } } },
		k433 = { frames = 12, nohit = { { 0, 11 } }, noland = { { 0, 11 } } }, k434 = { frames = 16, nohit = { { 0, 15 } }, noland = { { 0, 15 } } },
		k435 = { frames = 110, nohit = { { 0, 19 } }, noland = { { 0, 16 } }, nograv = { 16, 100 }, move = { 19, 100 }, t9 = { 28 }, cmdlock = 32,
			turn = { { 0, 19, 15 }, { 19, 100, 2 } }, react = { { 42, 72, 684 }, { 72, 82, 685 }, { 82, 92, 686 }, { 92, 100, 684 } } },
		k436 = { frames = 66, nohit = { { 0, 10 } }, nograv = { 0, 50 }, t7 = { { 2, 100 } }, cmdlock = 32 },
		k437 = { frames = 66, nohit = { { 0, 10 } }, nograv = { 0, 50 }, t7 = { { 2, 100 } }, cmdlock = 32 },
	},
}
local function track(n, total)
	local z, x, y, yaw = {}, {}, {}, {}
	for g = 0, n do z[g], x[g], y[g], yaw[g] = total * g / n, 0, 0, 0 end
	return { z = z, x = x, y = y, yaw = yaw }
end
return { combat = combat, root = { k401 = track(54, 540), a300 = track(48, 96), roll = track(52, 520) } }
