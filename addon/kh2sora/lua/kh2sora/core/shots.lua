-- Wisdom Form's bullets (wisdom task 7), pure: KH cm, GFR, rad; vectors { x, y, z } with y up. The server runs them for the hits
-- (sv_shots.lua), every client the same for the picture (cl_shots.lua). Under GMod: local Shots = include("kh2sora/core/shots.lua").
--   Shots.spawns(row, g0, g1) -> { { gfr, el }, ... }   the shots of a gen motion row with g0 <= gfr < g1 (DATA frame trigger 1)
--   Shots.sub(el) -> SubId, Shots.row(shot, el) -> the atkp 859 row | nil, Shots.burst(sub) -> the wisdom.N element of its end
--   Shots.new(pos, dir, el) -> bullet { pos, prev, dir, speed, age, el }
--   Shots.home(dir, to, max) -> a unit vector turned toward `to` by at most max
--   Shots.step(b, to) -> bool   one GFR: homes on the point `to` (nil = straight; never again once it was within shotNear of it), flies,
--     then gets faster; false = gone
--   Shots.live(b) -> bool   it can still hit: also while it fades (the attack goes with the effect); Shots.alpha(b) -> 1..0 for the picture
--   Shots.stops(ent) -> bool   a solid thing that ends it like the map: brushes (func_door), props, prop_dynamic, prop doors; not players
--     and NPCs (GUESS, ours: KH2 has only its map). One rule for the server's hits and every client's picture
--   Shots.hits(b, targets) -> index[, ball] | nil   (a target with balls = { { pos, r[, tall = half height] } .. }, a boss: those instead)   targets = { { pos = feet, r, h }, ... }: the first one its last GFR's way touched
--   Shots.budget(list, max) -> dropped   oldest first
-- The flight is DATA: the script (BDX) of the object `wisd` in P_EX100_MAGF.mdlx, read 2026-12-15 (offsets in it as `wisd` 04f4 ...).
-- Not here: `wisd` 034e..0408, a bullet whose attack was reflected starts again as a new one of whoever threw it back (D-WF-13).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Shots = {}
local sqrt, min, max = math.sqrt, math.min, math.max

local function P(k)
	return Params[k].value
end

function Shots.spawns(row, g0, g1)
	local out = {}
	for _, s in ipairs(row and row.shots or {}) do
		if s[1] >= g0 and s[1] < g1 then
			out[#out + 1] = { gfr = s[1], el = s[2] }
		end
	end
	return out
end

-- DATA `wisd` 0040..0104: element 40 -> SubId 5, 27 / 32 / 35 / 43 -> 3, every other one of 25..43 -> 0 (x 256 = our row key)
local SUB = { [27] = 768, [32] = 768, [35] = 768, [43] = 768, [40] = 1280 }
local BURST = { [0] = 21, [768] = 22, [1280] = 24 } -- GUESS-light: wisdom.21..24 = the end / hit bursts (builder fxbake.py)

function Shots.sub(el)
	return SUB[el] or 0
end

function Shots.row(shot, el)
	return shot and shot[Shots.sub(el)] or nil
end

function Shots.burst(sub)
	return BURST[sub] or 21
end

function Shots.new(pos, dir, el)
	return { pos = { x = pos.x, y = pos.y, z = pos.z }, prev = { x = pos.x, y = pos.y, z = pos.z },
		dir = { x = dir.x, y = dir.y, z = dir.z }, speed = P("shotSpeed0"), age = 0, el = el }
end

function Shots.home(dir, to, lim)
	local l = sqrt(to.x * to.x + to.y * to.y + to.z * to.z)
	if l < 1e-6 then return dir end
	local tx, ty, tz = to.x / l, to.y / l, to.z / l
	local c = max(-1, min(1, dir.x * tx + dir.y * ty + dir.z * tz))
	if math.acos(c) <= lim then return { x = tx, y = ty, z = tz } end
	-- the part of `to` square to dir
	local px, py, pz = tx - c * dir.x, ty - c * dir.y, tz - c * dir.z
	local p = sqrt(px * px + py * py + pz * pz)
	if p < 1e-6 then -- straight behind: to his right, level (or any side when it flies straight up / down)
		px, py, pz = -dir.z, 0, dir.x
		p = sqrt(px * px + pz * pz)
		if p < 1e-6 then px, pz, p = 1, 0, 1 end
	end
	local s, k = math.sin(lim) / p, math.cos(lim)
	return { x = k * dir.x + s * px, y = k * dir.y + s * py, z = k * dir.z + s * pz }
end

function Shots.step(b, to)
	local p, q = b.pos, b.prev
	if to and not b.straight then
		local d = { x = to.x - p.x, y = to.y - p.y, z = to.z - p.z }
		local n = P("shotNear")
		if d.x * d.x + d.y * d.y + d.z * d.z < n * n then
			b.straight = true -- `wisd` 057e: for good
		else
			b.dir = Shots.home(b.dir, d, P("shotTurn"))
		end
	end
	q.x, q.y, q.z = p.x, p.y, p.z
	p.x, p.y, p.z = p.x + b.dir.x * b.speed, p.y + b.dir.y * b.speed, p.z + b.dir.z * b.speed
	b.speed = min(P("shotSpeedMax"), b.speed + P("shotAccel"))
	b.age = b.age + 1
	return b.age < P("shotLife") + P("shotFade")
end

function Shots.live(b)
	return b.age <= P("shotLife") + P("shotFade")
end

function Shots.stops(ent)
	local s = ent:GetSolid()
	return s == SOLID_BSP or (s == SOLID_VPHYSICS and not ent:IsPlayer() and not ent:IsNPC())
end

function Shots.alpha(b)
	return max(0, min(1, 1 - (b.age - P("shotLife")) / P("shotFade")))
end

-- the nearest points of the bullet's way prev -> pos (u 0..1) and a target's upright axis -> distance^2, u
local function way_dist2(b, t)
	local a, d = b.prev, { x = b.pos.x - b.prev.x, y = b.pos.y - b.prev.y, z = b.pos.z - b.prev.z }
	local y0, h = t.pos.y, t.h or 0
	local rx, ry, rz = a.x - t.pos.x, a.y - y0, a.z - t.pos.z
	local dd = d.x * d.x + d.y * d.y + d.z * d.z
	local function clamp(v, hi) return max(0, min(hi, v)) end
	local u, v = 0, clamp(ry, h)
	if dd > 1e-9 then
		local dr = d.x * rx + d.y * ry + d.z * rz
		local flat = dd - d.y * d.y
		u = flat > 1e-9 and clamp((d.y * ry - dr) / flat, 1) or 0
		v = clamp(ry + u * d.y, h)
		u = clamp((v * d.y - dr) / dd, 1)
		v = clamp(ry + u * d.y, h)
	end
	local ex, ey, ez = rx + u * d.x, ry + u * d.y - v, rz + u * d.z
	return ex * ex + ey * ey + ez * ez, u
end

function Shots.hits(b, targets)
	if not Shots.live(b) then return nil end
	local best, bu, ball = nil, 2, nil
	local function try(i, t, k)
		local r = P("shotRadius") + (t.r or 0)
		local d2, u
		if t.tall and t.tall ~= t.r then -- an upright ellipsoid: heights squashed till the two together are round (EXE: radii added, half heights added)
			local s = r / (P("shotRadius") + t.tall)
			d2, u = way_dist2({ prev = { x = b.prev.x, y = t.pos.y + (b.prev.y - t.pos.y) * s, z = b.prev.z },
				pos = { x = b.pos.x, y = t.pos.y + (b.pos.y - t.pos.y) * s, z = b.pos.z } }, t)
		else d2, u = way_dist2(b, t) end
		if d2 <= r * r and u < bu then best, bu, ball = i, u, k end
	end
	for i, t in ipairs(targets) do
		if t.balls then for k, p in ipairs(t.balls) do try(i, p, k) end else try(i, t) end
	end
	return best, ball
end

function Shots.budget(list, n)
	local gone, over = {}, #list - n
	if over <= 0 then return gone end
	for i = 1, over do gone[i] = list[i] end
	for i = 1, #list do list[i] = list[i + over] end
	return gone
end

return Shots
