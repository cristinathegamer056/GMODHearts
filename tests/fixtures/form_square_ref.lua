-- FIXTURE: the forms' condition moves (D-GC-5). DATA 00battle ptya pointers 2 (Valor), 3 (Wisdom), 66 (Limit) and their msets' ranges, from the converted
-- gen/<form>_combat.lua (PC and disc alike), 2026-12-26. Only the rows and motions these tests need; same shape as those git-ignored files.
local function row(id, type, sub, flag, motion, t)
	local r = { id = id, type = type, sub = sub, flag = flag, motion = motion, slot = motion * 4, jump = 0, jmin = 0, jmax = 0, smin = 0,
		smax = 0, near = 0, far = 0, low = 0, high = 0, inmin = 1, inmax = 1, distadj = 0, ability = 0, offset = 0 }
	for k, v in pairs(t or {}) do r[k] = v end
	return r
end
local HURT = { blow_f = { frames = 28 }, blow_b = { frames = 26 }, fall = { frames = 38, free_from = 0 }, jump = { frames = 28, free_from = 0 }, idle = { frames = 60, free_from = 0 } }
local function with(t) for k, v in pairs(HURT) do t[k] = v end return t end
return {
	[1] = { ptya = {
		[3] = row(3, 3, 2, 4, 155), [6] = row(5, 3, 6, 0, 151), [8] = row(8, 3, 7, 5, 183, { jump = 14, jmin = 14, jmax = 64, distadj = 85 }),
		[10] = row(9, 3, 10, 1, 181, { jump = 40, jmin = 40, jmax = 90, smin = -12, smax = 12, distadj = 85 }),
		[11] = row(12, 0, -1, 0, 155), [12] = row(38, 0, -1, 1, 183, { jump = 14, jmin = 14, jmax = 64, distadj = 85 }),
		[13] = row(40, 0, -1, 1, 182, { jump = 100, jmin = 100, jmax = 200, smax = 18, distadj = 55 }),
		[14] = row(11, 0, -1, 2, 181, { jump = 90, jmin = 90, jmax = 90, smin = 16, smax = 24, distadj = 85 }) },
		motion = with({ a300 = { frames = 64, combo_from = 38, cmdlock = 8 }, a304 = { frames = 112, nofall = { 0, 64 }, fin = { 65, 96 } },
			a330 = { frames = 48, combo_from = 26, cmdlock = 12 }, a331 = { frames = 44, combo_from = 24, cmdlock = 16 },
			a332 = { frames = 90, nograv = { 16, 89 }, fin = { 46, 89 }, cmdlock = 20 },
			wall = { frames = 52, combo_from = 16, free_from = 40 }, airwall = { frames = 48, cmdlock = 12 } }) },
	[2] = { ptya = {
		[1] = row(5, 3, 5, 0, 151), [2] = row(1, 0, -1, 0, 181, { jump = 14, jmin = 14, jmax = 64 }), [3] = row(9, 3, 9, 1, 181, { jump = 14, jmin = 14, jmax = 14 }),
		[4] = row(40, 0, -1, 1, 181, { jump = 14, jmin = 14, jmax = 114 }) },
		motion = with({ a300 = { frames = 62, combo_from = 36, cmdlock = 8 }, a330 = { frames = 62, nograv = { 16, 40 }, move = { 0, 61 } } }) },
	[3] = { ptya = {
		[3] = row(3, 3, 2, 4, 154), [9] = row(5, 3, 6, 0, 151), [12] = row(9, 3, 10, 1, 181, { jump = 21, jmin = 21, jmax = 71, smin = -8, smax = 8, distadj = 85 }),
		[13] = row(11, 0, -1, 0, 173), [14] = row(12, 0, -1, 0, 173), [15] = row(39, 0, -1, 0, 154) },
		motion = with({ a300 = { frames = 48, combo_from = 23, cmdlock = 8 }, a303 = { frames = 100, nofall = { 0, 47 }, fin = { 56, 72 } },
			a330 = { frames = 60, combo_from = 20 }, guard = { frames = 60, free_from = 35, snap = 360 }, reflect = { frames = 70, free_from = 40 },
			wall = { frames = 60, combo_from = 16, free_from = 40 }, airwall = { frames = 40, cmdlock = 20 } }) },
}
