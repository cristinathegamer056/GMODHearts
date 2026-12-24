-- A boss's own camera motions, played (bossodd work). Pure: no GMod globals. Under GMod: include("kh2sora/core/evcam.lua").
-- cam = gen/boss_<name>.lua cams["00"] (DATA his .a.us, type 0x16; made by builder/boss/evcam.py, fields and offsets there):
--   { len = GFR, ease = bool, shots = { { first GFR, last GFR, { eye x y z, look x y z, roll, fov } } }, fades }
--   a channel = { { time 1/512 s, curve, value, slope in, slope out (a second) } .. }; KH cm in the player's frame where he stood when it
--   began (+x his left, +y up, +z ahead), degrees
--   EvCam.at(cam, gfr[, held]) -> { 8 values } | nil     EXE: curve 0 holds, 1 = a line, 2..4 = Hermite
--       held (the cameras of a hold, cams; D-BOSS-210): these files change their shot by two keys one frame of the file (1/30 s) apart, joined by a curve. KH2's 60
--       pictures a second meet that way once, for 1/60 s; with more pictures a second it would be a flight through the room. So on such a way the picture is
--       KH2's: that of the last whole GFR. Not for the cameras of his defeat (their close keys are the shake) nor the start scene (real moves)
--   EvCam.view(cam, gfr, pos, yaw[, held]) -> { eye, look (u), roll, fov (GMod: degrees, across a 4:3 picture) } | nil    pos (u), yaw (GMod degrees)
--   EvCam.over(cam, gfr) -> bool
local Units, Blade, M
if include then
	Units, Blade, M = include("kh2sora/core/units.lua"), include("kh2sora/core/blade.lua"), include("kh2sora/core/movemath.lua")
else
	Units, Blade, M = require("kh2sora.core.units"), require("kh2sora.core.blade"), require("kh2sora.core.movemath")
end

local EvCam = {}
local TICKS, GFR = 512, 60 -- a second (EXE; EXE)
local STEP = 18 -- ticks: 1/30 s = 17.07, the keys lie on whole ticks

local function value(keys, t, whole)
	local n = #keys
	if n == 0 then return 0 end
	if t <= keys[1][1] then return keys[1][3] end
	if t >= keys[n][1] then return keys[n][3] end
	local i = 1
	while keys[i + 1][1] <= t do i = i + 1 end
	local a, b = keys[i], keys[i + 1]
	local d = b[1] - a[1]
	if a[2] == 0 then return a[3] end
	if whole and d <= STEP then t = math.max(whole, a[1]) end
	local u = (t - a[1]) / d
	if a[2] == 1 then return a[3] + (b[3] - a[3]) * u end
	local s, u2, u3 = d / TICKS, u * u, u * u * u
	return a[3] * (2 * u3 - 3 * u2 + 1) + b[3] * (3 * u2 - 2 * u3) + (a[5] * (u3 - 2 * u2 + u) + b[4] * (u3 - u2)) * s
end

function EvCam.at(cam, gfr, held)
	local ch
	for _, s in ipairs(cam.shots or {}) do
		if gfr >= s[1] or not ch then ch = s[3] end
	end
	if not ch then return nil end
	local out = {}
	local whole = held and math.floor(gfr + 1e-4) * TICKS / GFR -- (1e-4: a whole GFR in server time)
	for i = 1, 8 do out[i] = value(ch[i], gfr * TICKS / GFR, whole) end
	return out
end

function EvCam.over(cam, gfr) return gfr >= cam.len end

function EvCam.view(cam, gfr, pos, yaw, held)
	local v = EvCam.at(cam, gfr, held)
	if not v then return nil end
	local at, face = M.from_gmod(pos.x, pos.y, pos.z), M.cam_yaw(yaw)
	local function world(i)
		local x, y, z = M.to_gmod(Blade.world_point({ x = v[i], y = v[i + 1], z = v[i + 2] }, at, face))
		return { x = x, y = y, z = z }
	end
	return { eye = world(1), look = world(4), roll = -v[7], fov = 2 * math.deg(math.atan(math.tan(math.rad(v[8]) / 2) * 4 / 3)) }
end

return EvCam
