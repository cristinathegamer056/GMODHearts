-- FIXTURE for tests/test_attack.lua: attack root tracks built ONLY from the numbers KH2 notes 7.1 prints
-- (Dusklight Hearts docs, "Root motion (DATA, bake)" table): A300 94.3 cm @ GFR 28, 150.0 @ 48 (its end);
-- A304 127.0 @ 36, 157.1 @ 64, 80 GFR long. Between those points the curve is a straight line (the real per-GFR curve is
-- the git-ignored gen/rootmotion.lua; never read here). Same shape as gen/rootmotion.lua: track = { z = {[0] = 0, ...},
-- x, y, yaw } cumulative per GFR; a missing x / y / yaw = 0. Nothing here is read from game files.
local function lerp_track(points, frames)
	local z = {}
	for g = 0, frames do
		local v = points[#points][2]
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			if g >= a[1] and g <= b[1] then
				v = a[2] + (b[2] - a[2]) * (g - a[1]) / (b[1] - a[1])
				break
			end
		end
		z[g] = v
	end
	return z
end

return {
	a300 = { z = lerp_track({ { 0, 0 }, { 28, 94.3 }, { 48, 150.0 } }, 48) },
	-- A302 219.8 @ 32, 264.4 @ 48, 72 GFR long (Ref 7.1 / 18 combo table); held after 48 here
	a302 = { z = lerp_track({ { 0, 0 }, { 32, 219.8 }, { 48, 264.4 }, { 72, 264.4 } }, 72) },
	a304 = { z = lerp_track({ { 0, 0 }, { 36, 127.0 }, { 64, 157.1 }, { 80, 157.1 } }, 80) },
	-- abilities_a task 2: DATA sora_motion.bin root z, read 2026-12-14 (synthetic shape: the sampled GFR only, linear between)
	a313 = { z = lerp_track({ { 0, 0 }, { 8, 8 }, { 16, 310 }, { 24, 511 }, { 32, 601 }, { 40, 675 }, { 48, 700 }, { 56, 700 } }, 56) },
	a314 = { z = lerp_track({ { 0, 0 }, { 8, -45 }, { 16, -92 }, { 24, -123 }, { 32, 25 }, { 40, 152 }, { 48, 199 }, { 56, 250 },
		{ 64, 260 }, { 76, 260 } }, 76) },
	-- abilities_b task 2: DATA sora_motion.bin root z, R4: 0 up to 64, -50 at 72, -100 from 80 (linear between)
	a315 = { z = lerp_track({ { 0, 0 }, { 64, 0 }, { 80, -100 }, { 88, -100 } }, 88) },
	-- abilities_c task 3: DATA sora_motion.bin root, read 2026-12-16 at every 8 GFR; linear between (tests read those GFR only)
	a310 = { z = lerp_track({ { 0, 0 }, { 64, 150 }, { 76, 150 } }, 76) },
	a316 = { z = lerp_track({ { 0, 0 }, { 64, 250 } }, 64), y = lerp_track({ { 0, 0 }, { 8, 17 }, { 16, 49 }, { 24, 66.2 }, { 32, 0 },
		{ 40, 38 }, { 48, 108 }, { 64, 150 } }, 64) },
	a320 = { z = lerp_track({ { 0, 0 }, { 56, 120 } }, 56) },
}
