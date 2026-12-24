-- A made-up start scene for the tests of Data Axel plan Task 20 (no KH2 data): the shape of a gen's `start` (builder/boss/evcam.py scene). 300 GFR; cuts at
-- 78, 118, 156, 200 and 242, as key pairs one frame of the file apart with curve 0; from 282 on it goes over to the player's own camera.
-- Eye x = the shot's number x 100 (the first moves a line within 17 ticks, no cut), eye and look 1.5 m up; it looks at x 0, z 200.
return function()
	local CUTS = { 0, 78, 118, 156, 200, 242 }
	local ex = {}
	for i, g in ipairs(CUTS) do
		local t = math.floor(g * 512 / 60)
		if i > 1 then ex[#ex + 1] = { t - 17, 0, (i - 1) * 100, 0, 0 } end
		ex[#ex + 1] = { t, 1, i * 100, 0, 0 }
	end
	table.insert(ex, 2, { 100, 1, 100, 0, 0 }); table.insert(ex, 3, { 117, 1, 110, 0, 0 }); ex[4][3] = 100
	local function one(v) return { { 0, 1, v, 0, 0 } } end
	return { len = 300, ease = false, home = 282, smear = 280, on = {}, fades = { { 78, 2, 0 }, { 80, 6, 5 }, { 200, 2, 0 }, { 202, 6, 5 }, { 242, 2, 0 }, { 244, 6, 5 } },
		shots = { { 0, 300, { ex, one(150), one(100), one(0), one(150), one(200), one(5), one(41.5) } } } }
end
