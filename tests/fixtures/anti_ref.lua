-- FIXTURE: Anti Form (form 6). DATA 00battle ptya pointer 6 / P_EX100_HTLF.mset, as listed in our notes
-- 5 and 6, and (cones, distances, motion windows, root tracks at a few frames, straight between them) from the converted gen/anti_combat.lua,
-- 2026-12-15. Same shape as that git-ignored file.
local function row(id, type, sub, flag, motion, t)
	local r = { id = id, type = type, sub = sub, flag = flag, motion = motion, slot = motion * 4, jump = 0, jmin = 0, jmax = 0, smin = 0,
		smax = 0, near = 0, far = 0, low = 0, high = 0, inmin = 1, inmax = 1, distadj = 0, ability = 0, offset = 0 }
	for k, v in pairs(t or {}) do r[k] = v end
	return r
end
local BACK = 0.92388 -- type 2 rows: from behind him up to 22.5 degrees off his front; straight ahead (type 1) is another row
local function keys(t) -- { frame, cm, ... }: straight between the keys
	local out = { [0] = t[2] }
	for i = 3, #t, 2 do
		local a, b = t[i - 2], t[i]
		for g = a + 1, b do out[g] = t[i - 1] + (t[i + 1] - t[i - 1]) * (g - a) / (b - a) end
	end
	return out
end
local function line(n, last) -- a straight root track: 0 at GFR 0, n cm at `last`
	local t = {}
	for g = 0, last do t[g] = n * g / last end
	return t
end
local function hit(power, interval, react) return { power = power, react = react or 0, ks1 = 0, ks2 = 0, interval = interval, drive = 1, sound = 5, effect = 1 } end
return {
	ptya = {
		[0] = row(0, 1, -1, 10, 182, { jump = 14, jmax = 164, jmin = 14, far = 370, low = -110, high = -250, inmin = 0.999962 }),
		[1] = row(2, 2, -1, 4, 154, { far = 300, low = -20, high = -110, inmin = -1, inmax = BACK }),
		[2] = row(3, 3, 2, 4, 155),
		[3] = row(6, 1, 5, 0, 153, { near = 240, far = 500, low = -20, high = -110, inmin = 0.999962 }),
		[4] = row(4, 2, 5, 0, 152, { far = 240, low = -20, high = -110, inmin = -1, inmax = BACK }),
		[5] = row(5, 3, 6, 0, 151),
		[6] = row(1, 0, -1, 0, 181, { jump = 14, jmax = 114, jmin = 14 }),
		[7] = row(7, 2, -1, 5, 184, { jump = 64, jmax = 264, jmin = 64, far = 300, low = 180, high = -320, inmin = -1, inmax = BACK }),
		[8] = row(8, 3, 7, 5, 183, { jump = 14, jmax = 214, jmin = 14 }),
		[9] = row(10, 1, 9, 9, 182, { jump = 14, jmax = 164, jmin = 14, far = 370, low = -70, high = -10000, inmin = 0.999962 }),
		[10] = row(9, 3, 10, 1, 181, { jump = 14, jmax = 114, jmin = 14 }),
		[11] = row(11, 0, -1, 0, 173),
		[12] = row(12, 0, -1, 0, 161),
	},
	motion = {
		idle = { frames = 354, free_from = 0 }, walk = { frames = 72, free_from = 0 }, run = { frames = 32, free_from = 0 },
		jump = { frames = 28, free_from = 0 }, fall = { frames = 38, free_from = 0 }, land = { frames = 14, free_from = 0 },
		airrecover = { frames = 30, free_from = 20, nohit = { { 0, 20 } } },
		a300 = { frames = 122, combo_from = 26 }, a301 = { frames = 152, combo_from = 42 },
		a302 = { frames = 122, combo_from = 27 },
		a303 = { frames = 58, nograv = { 12, 57 }, nohit = { { 12, 44 } }, fin = { 46, 57 } },
		a304 = { frames = 92, fin = { 54, 66 }, nograv = { 8, 91 }, nohit = { { 12, 91 } } },
		a310 = { frames = 120, combo_from = 78, nofall = { 0, 94 }, nograv = { 94, 119 }, turn = { { 0, 90, 22 } } }, -- Square in a combo, ptya Id 12
		a322 = { frames = 108, free_from = 92, nograv = { 2, 107 }, nohit = { { 0, 8 } } },
		a330 = { frames = 90, combo_from = 45, nograv = { 16, 82 } }, a331 = { frames = 144, combo_from = 74, nograv = { 16, 132 } },
		a332 = { frames = 164, nograv = { 16, 163 }, fin = { 138, 154 } }, a333 = { frames = 74, nograv = { 16, 73 }, fin = { 58, 70 } },
	},
	root = { a300 = { z = line(499.4, 122) }, -- the dash draws back 2.7 m, then shoots 12.5 m on; it lifts him from GFR 3 (range 3 from 2)
		a322 = { z = keys({ 0, 0, 2, 0, 3, -26.1, 8, -165.5, 24, -270, 44, -10, 68, 1071, 76, 1230, 108, 1252.2 }),
			y = keys({ 0, 0, 2, 0, 3, 1.26, 6, 18.8, 12, 62.3, 18, 92.1, 24, 93.7, 36, 59.9, 48, 7.9, 54, 0.2, 108, 3.85 }) },
		a310 = { z = keys({ 0, 0, 18, 70.4, 24, 106.9, 30, 255.2, 36, 187.9, 48, 242.1, 54, 159.8, 60, 268.7, 78, 210.7, 84, 165.4, 102, 217.3, 120, 210 }),
			x = keys({ 0, 0, 18, -109.9, 24, -117.5, 36, 52.8, 42, -57.4, 78, 58.5, 96, -26.2, 120, 18.4 }), y = keys({ 0, 0, 94, 0, 96, 4.9, 102, 29.7, 108, 49.5, 114, 62.9, 120, 67.7 }) },
		a333 = { z = keys({ 0, 0, 74, 2.6 }), y = keys({ 0, 0, 6, 49.3, 12, 69.5, 18, 58.8, 24, 78.9, 30, 88.7, 60, 101.4, 74, 85.7 }) } },
	atkp = { [454] = hit(0, 0), [542] = hit(50, 0, 3), [543] = hit(20, 8, 4), [544] = (function() local r = hit(20, 6, 4) r.subs = { hit(20, 6, 4), hit(100, 0, 4) } return r end)(), [455] = hit(0, 0), [456] = hit(20, 0), [457] = hit(20, 0), [531] = hit(20, 10), [459] = hit(50, 0), [532] = hit(20, 0), [545] = hit(20, 0), [549] = hit(20, 0), [533] = hit(50, 0), [474] = hit(20, 4), [475] = hit(20, 0), [476] = hit(20, 8), [530] = hit(50, 0),
		[538] = hit(300, 0, 11), [553] = hit(20, 16), [554] = hit(300, 0, 11), [555] = hit(20, 8), [556] = hit(200, 0, 11) },
	-- gen/anti_bodyvol.lua: windows DATA, the tracks made up (M): every bone shape straight ahead at chest height
	bodyvol = (function()
		local out = { motion = { a300 = { slot = 604, win = { { 15, 26, 456, 6 }, { 29, 40, 475, 4 }, { 48, 80, 476, 3 }, { 90, 98, 530, 4 } } },
			a301 = { slot = 608, win = { { 6, 13, 457, 7 }, { 12, 42, 531, 8 }, { 17, 37, 531, 7 }, { 64, 69, 459, 4 }, { 85, 96, 532, 8 },
				{ 115, 125, 533, 8 } } },
			a330 = { slot = 724, win = { { 10, 24, 549, 6 } } }, a331 = { slot = 728, win = { { 8, 16, 545, 8 } } }, -- (their first windows only)
			a310 = { slot = 644, win = { { 9, 19, 542, 1 }, { 26, 94, 543, 10 }, { 94, 120, 544, 1 } } },
			a304 = { slot = 620, win = { { 12, 66, 474, 1 }, { 84, -1, 538, 13 } } },
			a332 = { slot = 732, win = { { 6, 138, 553, 11 }, { 6, 138, 455, 3 }, { 158, -1, 554, 13 }, { 158, -1, 454, 3 } } } },
			shape = { [1] = { { row = 1, shape = 3, bone = 67, pos = { 0, 0, 0 }, ph = 0, r = 150, h = 150 } },
				[3] = { { row = 3, shape = 3, bone = 2, pos = { 0, 0, 0 }, ph = 0, r = 80, h = 80 } },
				[4] = { { row = 4, shape = 3, bone = 85, pos = { 0, 0, 0 }, ph = 0, r = 55, h = 55 } },
				[6] = { { row = 6, shape = 3, bone = 177, pos = { 0, 0, 0 }, ph = 0, r = 55, h = 55 } },
				[7] = { { row = 7, shape = 3, bone = 18, pos = { 0, 0, 0 }, ph = 0, r = 60, h = 60 } },
				[8] = { { row = 8, shape = 3, bone = 47, pos = { 0, 0, 0 }, ph = 0, r = 60, h = 60 } },
				[10] = { { row = 29, shape = 3, bone = 2, pos = { 0, 0, 0 }, ph = 0, r = 120, h = 120 } },
				[11] = { { row = 11, shape = 0, bone = 16384, pos = { 0, 0, -50 }, ph = 90, r = 100, h = 110 } },
				[13] = { { row = 13, shape = 0, bone = 2, pos = { 0, 0, 0 }, ph = 100, r = 260, h = 150 } } }, track = {} }
		for name, m in pairs(out.motion) do
			out.track[name] = {}
			for _, w in ipairs(m.win) do
				for _, s in ipairs(out.shape[w[4]]) do
					if s.bone ~= 16384 then
						local t = {}
						for g = 0, 170 do t[g] = { 0, 100, 60 } end
						out.track[name][s.row] = t
					end
				end
			end
		end
		return out
	end)(),
}
