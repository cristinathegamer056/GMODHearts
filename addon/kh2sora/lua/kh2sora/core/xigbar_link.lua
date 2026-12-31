-- Data Xigbar: what his three later parts (rooms, scope rules, scope view) share: the fight's state, the numbers of his shapes, the scope's eye and what goes to a client. The interface in words:
-- head of core/boss_xigbar.lua. Pure. Under GMod: include("kh2sora/core/xigbar_link.lua"); LuaJIT: require("kh2sora.core.xigbar_link").
--   Link.state(fight) -> st      the one state of the fight, for every body of his; made at the first question
--   Link.SHAPE[bg] -> n | nil    KH2's number of a shape -> ours
--   Link.show(st, bg) -> n | nil     his script shows that piece of the map: n = the new shape; nil: the shape is the same
--   Link.eye(ax, ay, az, tx, ty, tz, zoom, closeup) -> x, y, z     the scope's eye. a = his place, raised by scope.height; t = what it looks at. Any space, one unit for all lengths
--   Link.soft(c, d, p) -> { x, y, z }     one KH2 frame of the camera's own softness: its eye c on its way to d (Link.eye), which was p a frame ago. cm
--   Link.picture(ex, ey, ez, lx, ly, lz, x, y, z) -> px, py     where a point lies in the picture of an eye at e that looks at l (boss space, y down): 0, 0 = the middle, +-256 and +-208 the
--       edges of KH2's 4:3 picture, right and down count up; behind the eye: far outside
--   Link.stamp(st, time)         the end of a KH2 frame: what began in it (scope.t0, picture.t are new) began at this server time
--   Link.view(st, id) -> v | nil     what fighter id sees of it
--   Link.text(v) -> string, Link.read(string) -> v | nil      v as one network value ("" = nothing); without aim and zoom, which change in every frame
local Link = {}

-- DATA B_EX140_LV99.bdx L16205 to L17220, L18043: 2 (with 8) the plain floor, 4 holes, 7 beam, 3 strip, 6 square. n = the place in builder/arena/xigbarroom.py SHAPES
Link.SHAPE = { [2] = 0, [4] = 1, [7] = 2, [3] = 3, [6] = 4 }
Link.ZOOM, Link.CLOSEUP = 0.5, 10 -- EXE: what camera_begin_scope sets

function Link.state(fight)
	local whole = fight.whole or fight
	whole.xigbar = whole.xigbar or { shape = 0, scope = nil, pics = {} }
	return whole.xigbar
end

function Link.show(st, bg)
	local n = Link.SHAPE[bg]
	if not n or n == st.shape then return nil end
	st.shape = n
	return n
end

-- EXE: P = t + (the way from t to a, 1 long) x closeup; eye = a x (1 - zoom) + P x zoom (EXE)
function Link.eye(ax, ay, az, tx, ty, tz, zoom, closeup)
	local dx, dy, dz = ax - tx, ay - ty, az - tz
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local k = len > 0 and closeup / len or 0
	return ax + (tx + dx * k - ax) * zoom, ay + (ty + dy * k - ay) * zoom, az + (tz + dz * k - az) * zoom
end

-- EXE (camera_get_projection_pos: the PS2's 512 x 416, its middle taken off); 1.5 rad across: EXE (core/params.lua camFovH), its height from the 4:3: EXE
local WIDE = math.tan(0.75)
function Link.picture(ex, ey, ez, lx, ly, lz, x, y, z)
	local fx, fy, fz = lx - ex, ly - ey, lz - ez
	local len = math.sqrt(fx * fx + fy * fy + fz * fz)
	if len < 1e-6 then return 0, 0 end
	fx, fy, fz = fx / len, fy / len, fz / len
	local rx, rz = fz, -fx -- (down x ahead)
	local rl = math.sqrt(rx * rx + rz * rz)
	if rl < 1e-6 then rx, rz, rl = 1, 0, 1 end
	rx, rz = rx / rl, rz / rl
	x, y, z = x - ex, y - ey, z - ez
	local ahead = x * fx + y * fy + z * fz
	local side = x * rx + z * rz
	local down = x * fy * rz + y * (fz * rx - fx * rz) - z * fy * rx
	if ahead < 1 then return side < 0 and -1e6 or 1e6, down < 0 and -1e6 or 1e6 end
	return 256 * side / (ahead * WIDE), 208 * down / (ahead * WIDE * 0.75)
end

-- EXE, in every mode of the camera: half of 0.07 a frame (EXE; the half: one frame a picture), 2.5 (EXE), 0.5. Left out: Sora's own speed, which
-- changes the 0.07 by at most 0.005 (EXE). What it looks at is there at once (EXE)
local SOFT = 0.035
function Link.soft(c, d, p)
	local x, y, z = c[1] - d[1], c[2] - d[2], c[3] - d[3]
	local len = math.sqrt(x * x + y * y + z * z)
	if len == 0 then return { c[1], c[2], c[3] } end
	local v = (x * (p[1] - d[1]) + y * (p[2] - d[2]) + z * (p[3] - d[3])) * SOFT / len
	local k = (v * 0.5 + (1 - len) * 2.5) * SOFT / len
	return { c[1] + x * k, c[2] + y * k, c[3] + z * k }
end

function Link.stamp(st, time)
	local s = st.scope
	if s and s.timed ~= s.t0 then s.timed, s.time = s.t0, time end
	for _, p in pairs(st.pics) do if p.timed ~= p.t then p.timed, p.time = p.t, time end end
end

function Link.view(st, id)
	local s = st.scope
	if s and s.who ~= id then s = nil end
	local pic -- his own before one for all; of two the later
	for h, p in pairs(st.pics) do
		if p.who == nil or p.who == id then
			local a, b = p.who and 1 or 0, pic and (pic.who and 1 or 0)
			if not pic or a > b or a == b and (p.t > pic.t or p.t == pic.t and h > pic.h) then pic = { h = h, who = p.who, seq = p.seq, t = p.t, time = p.time, x = p.x, y = p.y } end
		end
	end
	if not (s or pic) then return nil end
	return { scope = s ~= nil, t0 = s and s.time or 0, height = s and s.height or 0, closeup = s and s.closeup or 0,
		seq = pic and pic.seq or -1, t = pic and pic.time or 0, x = pic and pic.x or 0, y = pic and pic.y or 0 }
end

function Link.text(v)
	if not v then return "" end
	return ("%d %.3f %g %g %d %.3f %g %g"):format(v.scope and 1 or 0, v.t0, v.height, v.closeup, v.seq, v.t, v.x, v.y)
end
function Link.read(s)
	local n = {}
	for w in tostring(s or ""):gmatch("%S+") do n[#n + 1] = tonumber(w) end
	if #n ~= 8 then return nil end
	return { scope = n[1] == 1, t0 = n[2], height = n[3], closeup = n[4], seq = n[5], t = n[6], x = n[7], y = n[8] }
end

return Link
