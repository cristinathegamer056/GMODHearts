-- Beaten by one of the four newest bosses while friends still fight him: his view follows one of them (decided, 2026-12-31; D-BOSS-689). Ours all of it: KH2 has one
-- player. Pure: no GMod globals. Under GMod: include("kh2sora/core/follow.lua") (glue: cl_follow.lua). Places in u, angles in deg (pitch + = down), times in s.
--   st = Follow.new()
--   Follow.pick(st, list, at) -> id | nil     whom he follows: the one he follows already while that one is in the list, else the nearest to at (his own body).
--       list = { { id, x, y, z } .. }: friends who live and fight. Nobody left: nil
--   Follow.view(st, i) -> pos, pitch, yaw | nil      once a picture. i = { dt, id = pick's | nil, friend = { x, y, z } his feet | nil, boss = { x, y, z } his feet | nil,
--       wall(look, eye) -> eye (the room's), from = { pos, pitch, yaw } the picture before, for the first one }. Behind the friend, the boss before both. Another friend, or one who is
--       somewhere else at once: a glide of GLIDE. Nobody to follow any more: the picture stands still. nil: there never was one
--   Follow.start(fall) -> s after his death from which on he follows: when his body has come down
--   Follow.hint(device, key) -> text          what brings him back. device = core/glyph.lua's ("kb" = keys and mouse), key = the name of the jump key
local Follow = {}

Follow.DIST = 190       -- u behind the friend
Follow.UP = 16          -- deg: the eye so far over him, so that he does not stand before the boss
Follow.MIDDLE = 48      -- u over his feet: what the eye goes round
Follow.BOSS = 45        -- u over the boss's
Follow.GLIDE = 1.2      -- s
Follow.JUMP = 250       -- u in one picture: he is somewhere else, not running
Follow.NEAR = 60        -- u: closer to the boss than this his side of him says nothing, the view keeps its own
Follow.SOFT, Follow.TURN, Follow.SPIN, Follow.TILT = 0.12, 0.45, 150, 0.35 -- s, s, deg/s, s: how it lags behind his place, his side of the boss; at most so fast; up and down
Follow.OUT = 220        -- u/s: back from a wall (to it at once: it never shows the other side)
Follow.HIGH, Follow.EDGE = 40, 22 -- deg: most it looks up or down; the friend stays this near the middle of the picture
Follow.AFTER = 0.5      -- s, his body lies there first

local min, max, rad, deg, sin, cos = math.min, math.max, math.rad, math.deg, math.sin, math.cos
local function clamp(v, a, b) return max(a, min(b, v)) end
local function short(a, b) return (b - a + 180) % 360 - 180 end
local function soft(dt, tau) return 1 - math.exp(-dt / tau) end
local function ease(k) k = clamp(k, 0, 1); return k * k * (3 - 2 * k) end

function Follow.new() return {} end
function Follow.start(fall) return max(fall or 0, 0) + Follow.AFTER end

function Follow.pick(st, list, at)
	local best, far
	for _, f in ipairs(list) do
		if f.id == st.id then return f.id end
		local d = (f.x - at.x) ^ 2 + (f.y - at.y) ^ 2 + (f.z - at.z) ^ 2
		if not far or d < far then best, far = f.id, d end
	end
	return best
end

local function pitchTo(eye, x, y, z) return -deg(math.atan2(z - eye.z, math.sqrt((x - eye.x) ^ 2 + (y - eye.y) ^ 2))) end

function Follow.view(st, i)
	local dt, f, b = i.dt, i.friend, i.boss
	if not (i.id and f) then
		st.id = nil -- (whoever comes next: a glide from here)
		if st.pos then return st.pos, st.pitch, st.yaw end
		return nil
	end
	local new = st.id ~= i.id or (f.x - st.fx) ^ 2 + (f.y - st.fy) ^ 2 + (f.z - st.fz) ^ 2 > Follow.JUMP ^ 2
	if new then
		local from = st.pos and { pos = st.pos, pitch = st.pitch, yaw = st.yaw } or i.from
		st.from, st.t = from, 0
		st.x, st.y, st.z = f.x, f.y, f.z + Follow.MIDDLE
		st.turn, st.tilt, st.dist = nil, nil, nil
	end
	st.id, st.fx, st.fy, st.fz = i.id, f.x, f.y, f.z
	local k = soft(dt, Follow.SOFT)
	st.x, st.y, st.z = st.x + (f.x - st.x) * k, st.y + (f.y - st.y) * k, st.z + (f.z + Follow.MIDDLE - st.z) * k
	-- from the friend to the boss
	local want = st.turn or st.from and st.from.yaw or 0
	if b and (b.x - f.x) ^ 2 + (b.y - f.y) ^ 2 > Follow.NEAR ^ 2 then want = deg(math.atan2(b.y - f.y, b.x - f.x)) end
	if not st.turn then st.turn = want
	else st.turn = (st.turn + clamp(short(st.turn, want) * soft(dt, Follow.TURN), -Follow.SPIN * dt, Follow.SPIN * dt)) % 360 end
	local y, p = rad(st.turn), rad(Follow.UP)
	local c = { x = st.x, y = st.y, z = st.z }
	local ux, uy, uz = -cos(p) * cos(y), -cos(p) * sin(y), sin(p)
	local e = i.wall(c, { x = c.x + ux * Follow.DIST, y = c.y + uy * Follow.DIST, z = c.z + uz * Follow.DIST })
	local room = clamp((e.x - c.x) * ux + (e.y - c.y) * uy + (e.z - c.z) * uz, 0, Follow.DIST) -- (the wall's part of that line)
	st.dist = st.dist and min(room, st.dist + Follow.OUT * dt) or room
	local eye = { x = c.x + ux * st.dist, y = c.y + uy * st.dist, z = c.z + uz * st.dist }
	local his = pitchTo(eye, c.x, c.y, c.z)
	local both = b and clamp((his + pitchTo(eye, b.x, b.y, b.z + Follow.BOSS)) / 2, his - Follow.EDGE, his + Follow.EDGE) or his
	both = clamp(both, -Follow.HIGH, Follow.HIGH)
	st.tilt = st.tilt and st.tilt + (both - st.tilt) * soft(dt, Follow.TILT) or both
	local pitch, yaw = st.tilt, st.turn % 360
	local a = st.from
	if a then
		st.t = st.t + dt
		local g = ease(st.t / Follow.GLIDE)
		if g >= 1 then st.from = nil end
		eye = { x = a.pos.x + (eye.x - a.pos.x) * g, y = a.pos.y + (eye.y - a.pos.y) * g, z = a.pos.z + (eye.z - a.pos.z) * g }
		pitch, yaw = a.pitch + short(a.pitch, pitch) * g, (a.yaw + short(a.yaw, yaw) * g) % 360
	end
	st.pos, st.pitch, st.yaw = eye, pitch, yaw
	return eye, pitch, yaw
end

function Follow.hint(device, key)
	if device ~= "kb" then return "Watching the fight. Press any button to go back." end
	key = tostring(key or "")
	return "Watching the fight. Click or press " .. ((key == "" or key:upper() == "SPACE") and "Space" or key:upper()) .. " to go back."
end

return Follow
