-- KH2 Limit Form's projectiles (limit task 8): the thrown Keyblade (Strike Raid 1866, Judgment 1867) and Ragnarok's shots (1862). Pure: KH
-- cm, GFR, rad, y up, yaw as core/loco.lua (0 = +z). The server steps them for the hits (sv_limit.lua), every client the same ones for the
-- picture (cl_limit.lua), so nothing here asks for the time or for math.random. Under GMod:
-- local LimitShot = include("kh2sora/core/limitshot.lua").
--   LimitShot.throw(pos, yaw, judgment, seq, life) -> p   pos = the Keyblade's place; seq = the throwing motion (state.swing); life = the GFR
--       from here to that motion's end (nil = no limit): longer it never flies, whatever the thrower's own clock does
--   LimitShot.ring(n, pos, yaw, seed) -> { p, ... }    n shots out of pos, shot i at yaw + 2 pi i / n
--   LimitShot.seed(entindex, seq) -> seed              one rule for server and clients
--   LimitShot.step(p, ctx) -> alive, why               one GFR. ctx = { tgt = the action target { key, x, y, z } | nil, cands = { the same rows,
--       sorted by key }, body = the middle of his body now, ground = function(p, up, down) -> y | nil (the floor from `up` over p to `down`
--       under it), wall = function(a, b) -> bool | nil, seq, motion = the owner's motion now (nil = he is gone), owner = true: shots go on }
--   LimitShot.hits(p, targets) -> { target, ... }      targets = { pos (centre), r, h (half height), key }: upright cylinders; counts them
--   LimitShot.atkp(p) -> id ; LimitShot.radius(p) -> cm ; LimitShot.centre(list) -> point, radius: the sphere round all of them
-- Rules (DATA P_EX100_KH1F `limi` script, L<n> = its code words; our notes 8.2 / 8.3):
--   Throw (L4109 raid, L3110 Judgment): p.mid goes raidSpeed along p.dir, which turns by raidTurn a GFR in 3D toward the action target
--     until it is within raidStraight of it (L4417); then straight on for good, never back. A floor between raidProbeUp over it and
--     raidHeight / judgmentHeight under it lifts it to that height over the floor, nothing pulls it down (L4495 / L3496). Then the way = 0.8 x the
--     way + 0.2 x what it really moved (L4555): a lift tilts it up. p.up (L4262) = straight up, with a target his facing's part across the way to
--     it (a higher target: up; one at his side: level); p.roll, the drawn blade's up, banks from upright to it by raidBank a GFR. Judgment's
--     picture goes judgmentWobble x sin - half of it along p.up (L3814 / L3851), its attack does not (L1007). Over (`caught`) with the throwing motion: the catch K423 or the next throw, or
--     after `life`; any other motion = `cut`. One hit for each target of a throw.
--   Shot (L285): stands for lshotWait, then lives lshotLife + 0..lshotLifeRand or until its first hit (`life` / `hit`). Its target: for
--     lshotLocked of them, drawn at random, the action target; for each other a random one of the lshotPick nearest within lshotRange (level:
--     EXE). While it has none it searches the nearest one it has not searched out before; closer than lshotLetGo it lets go. Each
--     GFR (L535) the aim is bent by a new random share lshotBend between the aim and the normal of aim and way, and it turns lshotTurn toward
--     that. Without a target the aim is a new random point each GFR, lshotAir level and up from the middle of his body (EXE: KH2's
--     points step by 45 degrees and avoid walls; here any angle, GUESS-light). KH2 tests no wall: ctx.wall (`wall`) is sh_limit.lua's switch.
--     It goes on when the Limit's motion ends, not when he is gone.
local Params, Spells
if include then
	Params = include("kh2sora/core/params.lua")
	Spells = include("kh2sora/core/spells.lua")
	assert(Params and Spells, "kh2sora: limitshot.lua deps failed to load")
else
	Params = require("kh2sora.core.params")
	Spells = require("kh2sora.core.spells")
end

local LimitShot = {}
local sin, cos, sqrt, pi = math.sin, math.cos, math.sqrt, math.pi

local function P(k)
	return Params[k].value
end

-- a unit vector `dir` turned toward `to` by at most lim (the same as wisdom's Shots.home)
local function home(dir, to, lim)
	local l = sqrt(to.x * to.x + to.y * to.y + to.z * to.z)
	if l < 1e-6 then return dir end
	local tx, ty, tz = to.x / l, to.y / l, to.z / l
	local c = math.max(-1, math.min(1, dir.x * tx + dir.y * ty + dir.z * tz))
	if math.acos(c) <= lim then return { x = tx, y = ty, z = tz } end
	local px, py, pz = tx - c * dir.x, ty - c * dir.y, tz - c * dir.z
	local p = sqrt(px * px + py * py + pz * pz)
	if p < 1e-6 then -- straight behind: round his right side
		px, py, pz = -dir.z, 0, dir.x
		p = sqrt(px * px + pz * pz)
		if p < 1e-6 then px, pz, p = 1, 0, 1 end
	end
	local s, k = sin(lim) / p, cos(lim)
	return { x = k * dir.x + s * px, y = k * dir.y + s * py, z = k * dir.z + s * pz }
end
LimitShot.home = home

-- Park-Miller: the same numbers on every machine (products below 2^53)
local function roll(p)
	p.rng = p.rng * 16807 % 2147483647
	return p.rng / 2147483647
end

function LimitShot.seed(entindex, seq)
	return (entindex * 65536 + (seq or 0)) % 2147483646 + 1
end

function LimitShot.atkp(p)
	return P(p.kind == "shot" and "lshotAtkp" or p.judgment and "judgmentAtkp" or "raidAtkp")
end

function LimitShot.radius(p)
	return P(p.kind == "shot" and "lshotRadius" or p.judgment and "judgmentRadius" or "raidRadius")
end

function LimitShot.throw(pos, yaw, judgment, seq, life)
	return { kind = "throw", judgment = judgment or false, seq = seq, age = 0, life = life, hit = {}, dir = { x = sin(yaw), y = 0, z = cos(yaw) },
		mid = { x = pos.x, y = pos.y, z = pos.z }, pos = { x = pos.x, y = pos.y, z = pos.z } }
end

function LimitShot.ring(n, pos, yaw, seed)
	local out = {}
	local g, left = { rng = seed % 2147483646 + 1 }, P("lshotLocked")
	roll(g); roll(g) -- (near seeds give near first numbers)
	for i = 0, n - 1 do
		local a = yaw + 2 * pi * i / n
		local p = { kind = "shot", age = 0, hit = {}, dir = { x = sin(a), y = 0, z = cos(a) }, wait = P("lshotWait"), rng = seed + i * 7919,
			start = { x = pos.x, y = pos.y, z = pos.z }, pos = { x = pos.x, y = pos.y, z = pos.z }, old = {} }
		p.rng = p.rng % 2147483646 + 1
		roll(p); roll(p)
		p.life = P("lshotLife") + roll(p) * P("lshotLifeRand")
		p.locked = roll(g) < left / (n - i) -- L91
		if p.locked then left = left - 1 end
		out[i + 1] = p
	end
	return out
end

local function len(v) return sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
local UP = { x = 0, y = 1, z = 0 }

-- v's part across the direction d, unit length (EXE: d x (v x d)); along d: straight up, as KH2
local function across(v, d)
	local k, l = v.x * d.x + v.y * d.y + v.z * d.z, d.x * d.x + d.y * d.y + d.z * d.z
	local o = { x = v.x - d.x * k / l, y = v.y - d.y * k / l, z = v.z - d.z * k / l }
	l = len(o)
	if l < 1e-4 then return UP end
	return { x = o.x / l, y = o.y / l, z = o.z / l }
end

local function step_throw(p, ctx)
	local m = ctx.motion
	if (m ~= "k421" and m ~= "k422") or ctx.seq ~= p.seq then
		return false, (m == "k423" or m == "k421" or m == "k422") and "caught" or "cut"
	end
	if p.life and p.age >= p.life then return false, "caught" end
	local c = p.mid
	if not p.up then
		p.up, p.roll, p.mix = UP, UP, 1
		if ctx.tgt then
			local u = across(p.dir, { x = ctx.tgt.x - c.x, y = ctx.tgt.y - c.y, z = ctx.tgt.z - c.z })
			p.up = u.y < -1e-9 and { x = -u.x, y = -u.y, z = -u.z } or u
		end
	end
	if ctx.tgt and not p.straight then
		local d = { x = ctx.tgt.x - c.x, y = ctx.tgt.y - c.y, z = ctx.tgt.z - c.z }
		if len(d) < P("raidStraight") then p.straight = true end -- (this GFR still turns)
		local l = len(p.dir)
		p.dir = home({ x = p.dir.x / l, y = p.dir.y / l, z = p.dir.z / l }, d, P("raidTurn"))
	end
	local k = P("raidSpeed") / len(p.dir)
	local mx, my, mz = p.dir.x * k, p.dir.y * k, p.dir.z * k
	c.x, c.y, c.z = c.x + mx, c.y + my, c.z + mz
	local high = P(p.judgment and "judgmentHeight" or "raidHeight")
	local g = ctx.ground and ctx.ground(c, P("raidProbeUp"), high)
	if g and g + high > c.y then
		my = my + g + high - c.y
		c.y = g + high
	end
	local keep = P("raidKeep")
	p.dir = { x = keep * p.dir.x + (1 - keep) * mx, y = keep * p.dir.y + (1 - keep) * my, z = keep * p.dir.z + (1 - keep) * mz }
	p.age = p.age + 1
	local w = p.judgment and P("judgmentWobble") * (sin(2 * pi * p.age / P("judgmentWobbleGfr")) - 0.5) or 0
	p.pos.x, p.pos.y, p.pos.z = c.x + p.up.x * w, c.y + p.up.y * w, c.z + p.up.z * w
	local u, r, m1 = p.up, p.roll, p.mix
	p.roll = across({ x = u.x + (r.x - u.x) * m1, y = u.y + (r.y - u.y) * m1, z = u.z + (r.z - u.z) * m1 }, p.dir)
	p.mix = math.max(0, m1 - P("raidBank"))
	return true
end

local function level2(c, t) return (t.x - c.x) ^ 2 + (t.z - c.z) ^ 2 end

local function find(ctx, key)
	if key == nil then return nil end
	if ctx.tgt and ctx.tgt.key == key then return ctx.tgt end
	for _, t in ipairs(ctx.cands or {}) do
		if t.key == key then return t end
	end
	return nil
end

-- the nearest candidate within lshotRange it has not had before
local function search(p, ctx)
	local best, bd = nil, P("lshotRange") ^ 2
	for _, t in ipairs(ctx.cands or {}) do
		local d = level2(p.pos, t)
		if not p.old[t.key] and (d < bd or not best and d == bd) then best, bd = t, d end
	end
	if best then p.old[best.key] = true end
	return best
end

local function first_target(p, ctx)
	if p.locked then return ctx.tgt end
	local near = {}
	for _ = 1, P("lshotPick") do
		local t = search(p, ctx)
		if not t then break end
		near[#near + 1] = t
	end
	p.old = {} -- (a new searcher: L521)
	return #near > 0 and near[math.min(#near, math.floor(roll(p) * #near) + 1)] or nil
end

local function step_shot(p, ctx)
	if not ctx.motion and not ctx.owner then return false, "cut" end
	p.age = p.age + 1
	local t = p.age - p.wait
	if t <= 0 then return true end
	if t > p.life then return false, "life" end
	local c, w = p.pos, p.dir
	local to
	if t == 1 then to = first_target(p, ctx) else to = find(ctx, p.key) end
	to = to or search(p, ctx)
	p.key = to and to.key or nil
	local range = P("lshotBend")
	local bend = range[1] + roll(p) * (range[2] - range[1])
	local ax, ay, az
	if to then
		ax, ay, az = to.x - c.x, to.y - c.y, to.z - c.z
		if ax * ax + ay * ay + az * az < P("lshotLetGo") ^ 2 then p.key = nil end -- (this GFR still aims at it)
	else
		local a, r, b = roll(p) * 2 * pi, P("lshotAir"), ctx.body or p.start
		ax, ay, az = b.x + r * sin(a) - c.x, b.y + r - c.y, b.z + r * cos(a) - c.z
	end
	local l = sqrt(ax * ax + ay * ay + az * az)
	if l > 1e-6 then ax, ay, az = ax / l, ay / l, az / l end
	-- the normal (KH2's aim x way with y down = way x aim here)
	local nx, ny, nz = w.y * az - w.z * ay, w.z * ax - w.x * az, w.x * ay - w.y * ax
	l = sqrt(nx * nx + ny * ny + nz * nz)
	if l > 1e-6 then nx, ny, nz = nx / l, ny / l, nz / l else nx, ny, nz = 0, 0, 0 end
	p.dir = home(w, { x = nx * bend + ax * (1 - bend), y = ny * bend + ay * (1 - bend), z = nz * bend + az * (1 - bend) }, P("lshotTurn"))
	local v = P("lshotSpeed")
	local was = { x = c.x, y = c.y, z = c.z }
	c.x, c.y, c.z = c.x + p.dir.x * v, c.y + p.dir.y * v, c.z + p.dir.z * v
	if ctx.wall and ctx.wall(was, c) then return false, "wall" end
	return true
end

function LimitShot.centre(list)
	local lo, hi = nil, nil
	for _, p in ipairs(list) do
		local c = p.mid or p.pos
		lo = lo or { x = c.x, y = c.y, z = c.z }
		hi = hi or { x = c.x, y = c.y, z = c.z }
		for k in pairs(lo) do lo[k], hi[k] = math.min(lo[k], c[k]), math.max(hi[k], c[k]) end
	end
	if not lo then return nil, 0 end
	local m = { x = (lo.x + hi.x) / 2, y = (lo.y + hi.y) / 2, z = (lo.z + hi.z) / 2 }
	return m, len({ x = hi.x - m.x, y = hi.y - m.y, z = hi.z - m.z })
end

function LimitShot.step(p, ctx)
	if p.done then return false, p.done end
	local ok, why = (p.kind == "throw" and step_throw or step_shot)(p, ctx)
	if not ok then p.done = why end
	return ok, why
end

function LimitShot.hits(p, targets)
	local out = {}
	if p.done or (p.kind == "shot" and p.age <= p.wait) then return out end
	local r, c = LimitShot.radius(p), p.mid or p.pos
	for _, h in ipairs(Spells.hits({ { c = c, r = r, h = r } }, targets)) do
		local t = h.target
		if not p.hit[t.key] then
			t.ball = h.ball -- (a boss: which of his balls, core/spells.lua hits)
			if p.kind == "throw" then
				out[#out + 1] = t
				p.hit[t.key] = true
			else
				local d = (t.pos.x - c.x) ^ 2 + (t.pos.y - c.y) ^ 2 + (t.pos.z - c.z) ^ 2
				if not out[1] or d < out.d then out[1], out.d = t, d end
			end
		end
	end
	if p.kind == "shot" and out[1] then p.done = "hit" end
	return out
end

return LimitShot
