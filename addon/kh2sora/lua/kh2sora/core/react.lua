-- Who a Sora hit reacts, and how (phase 3 task 6), pure. Under GMod: local React = include("kh2sora/core/react.lua").
-- Enemies run the same reaction code as Sora (Ref 9, EXE), so the numbers come from core/hurt.lua.
--   React.kind(info) -> "npc" | "nextbot" | "prop" | "player" | "sora" | nil
--       info = {is_npc, is_nextbot, is_player, is_sora, phys, is_self, is_world, pvp, duel}; nil = no reaction.
--       Players (and Sora) only with pvp (wish: PvP off by default), or a Sora with duel = he is the attacker's current
--       duel opponent (KH2Sora.DuelCanHit, sh_duel.lua; not in KH2).
--   React.plan(atk) -> {kind="push", power} | {kind="blow", up, out} | nil      atk = {react, ks1, ks2} (an atkp row)
--       class 1 / 3 / 6 push (as Loco.hit; 6 is class 3, GUESS for enemies), class 4 blow, class 5 {kind="catch", lo, hi,
--       swirl} (below), class 2 (flinch without push) and 0 (damage only): nil, the motion is the glue's.
--   React.push_path(power) -> { cm per 2-GFR Loco step }
--   React.blow_path(up, out [, G, fallMax [, drop]]) -> { {dxz, dy}, ... } until landing on flat ground (y <= -drop, 0);
--       G defaults to Sora's (EXE); an enemy's own G is per enemy in KH2 (GUESS: Sora's).
-- The catch (class 5 = ACTION_TORNADO; EXE case 5 -> EXE; pull EXE; master review I2). atk.ks1 /
-- ks2 are not push powers here: the hold radius is random between them, rolled again at every hit; atk.swirl = the atkp
-- row's Unknown field. While the attack that caught him exists (its destructor EXE lets go) the victim is drawn to
-- the attacker's position (EXE) and whirls around it.
--   React.attack_open(at, swing, stop, now) -> bool     is the attack window still open? stop = its end (Blade win.over: the first GFR it no longer holds); at = { swing, gfr, t } the
--       attacker's last command, t / now in s of server time: without newer commands it ends when the rest of the window
--       (stop - gfr) plus catchMargin is over (review round 3 F1: a cut connection)
--   React.catch_hold(plan, rnd) -> hold radius, KH cm     rnd = 0 .. 1
--   React.catch_vel(dx, dy, dz, hold, swirl) -> vx, vy, vz   KH cm per GFR; d = attacker - victim (KH axes, y up): along d
--       (|d| - hold) x catchPull within +-catchMax, plus swirl cm level, to the right of d
--   React.catch_move(trace, p, d) -> x, y, z   a caught body at p = {x, y, z} moved by d, sliding along every surface it meets
--     (GMod axes or any other: no unit, no up axis). trace(p, q, skip) -> x, y, z, frac, nx, ny, nz, solid, who: a hull sweep
--     from p to q that ignores the keys of skip; who = the actor hit, nil = the world. One slide was not enough (live s9: a
--     citizen hung in the catch on GMod terrain): a sweep from a hull with its feet on a displacement floor is blocked at once even
--     along the floor (PUBLIC: Source SDK dispcoll_common.cpp ResolveRayPlaneIntersect; a port of it on gm_construct's own floor
--     hangs at the same three spots), and two surfaces (floor + wall, a dip) need a move along their edge. GUESS: KH2's actor collision in a catch is not traced; its speeds are not touched here.
--     A body inside another actor moves out through him; inside the world it stays (a body too big for the place).
local Hurt, Params
if include then
	Hurt = include("kh2sora/core/hurt.lua")
	Params = include("kh2sora/core/params.lua")
	assert(Hurt and Params, "kh2sora: hurt.lua / params.lua failed to load")
else
	Hurt = require("kh2sora.core.hurt")
	Params = require("kh2sora.core.params")
end

local GFR_S = (include and include("kh2sora/core/clock.lua") or require("kh2sora.core.clock")).GFR_PER_SECOND

local React = {}

function React.kind(info)
	if info.is_self or info.is_world then
		return nil
	end
	if info.is_player then
		if info.pvp and info.pvp ~= 0 then
			return info.is_sora and "sora" or "player"
		end
		-- duel plan task 2: my current duel opponent (server table), only ever a Sora
		if info.duel and info.is_sora then return "sora" end
		return nil
	end
	-- plan 2 Task 7: an Organization XIII boss (entities/kh2sora_boss.lua): the boss fight takes the hit (sv_boss.lua), no push
	if info.is_boss then return "boss" end
	if info.is_nextbot then return "nextbot" end
	if info.is_npc then return "npc" end
	if info.phys then return "prop" end
	return nil
end

function React.plan(atk)
	local c = Hurt.class(atk.react)
	if c == 4 then
		local up, out = Hurt.blow_speeds(atk.ks1, atk.ks2)
		return { kind = "blow", up = up, out = out }
	end
	if c == 5 then
		return { kind = "catch", lo = atk.ks1 or 0, hi = atk.ks2 or 0, swirl = atk.swirl or 0 }
	end
	if c == 1 or c == 3 or c == 6 then
		return { kind = "push", power = Hurt.flinch_power(atk.ks1, atk.react) }
	end
	return nil
end

function React.attack_open(at, swing, stop, now)
	if not at or at.swing ~= swing or at.gfr >= stop then return false end
	return now <= at.t + (stop - at.gfr) / GFR_S + Params.catchMargin.value
end

function React.catch_hold(plan, rnd)
	return plan.lo + (plan.hi - plan.lo) * rnd
end

function React.catch_vel(dx, dy, dz, hold, swirl)
	local l = math.sqrt(dx * dx + dy * dy + dz * dz)
	if l < 1e-6 then return 0, 0, 0 end
	local max = Params.catchMax.value
	local v = math.max(-max, math.min(max, (l - hold) * Params.catchPull.value)) / l
	local flat = math.sqrt(dx * dx + dz * dz)
	local k = flat > 1e-6 and swirl / flat or 0
	return dx * v + dz * k, dy * v, dz * v - dx * k
end

local BUMPS = 6 -- sweeps for one step at most
local OFF = 0.1 -- units off a surface it already touches (the engine keeps 0.03 itself)

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function off(v, n) -- v without its part into or out of the plane n
	local k = dot(v, n)
	return { v[1] - n[1] * k, v[2] - n[2] * k, v[3] - n[3] * k }
end

-- the part of v that goes into none of the planes: v, along one plane, along the edge of two, or nothing
local function clip(v, planes)
	local function free(w)
		for _, n in ipairs(planes) do
			if dot(w, n) < -1e-4 then return false end
		end
		return true
	end
	if free(v) then return v end
	local best, bl = { 0, 0, 0 }, 0
	local function take(w)
		local l = dot(w, w)
		if l > bl and free(w) then best, bl = w, l end
	end
	for _, n in ipairs(planes) do take(off(v, n)) end
	if bl > 0 then return best end
	for i = 1, #planes do
		for j = i + 1, #planes do
			local a, b = planes[i], planes[j]
			local e = { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
			local l = dot(e, e)
			if l > 1e-6 then
				local k = dot(v, e) / l
				take({ e[1] * k, e[2] * k, e[3] * k })
			end
		end
	end
	return best
end

function React.catch_move(trace, p, d)
	local at, want, go = { p[1], p[2], p[3] }, { d[1], d[2], d[3] }, d
	local planes, skip = {}, {}
	for _ = 1, BUMPS do
		local x, y, z, frac, nx, ny, nz, solid, who = trace(at, { at[1] + go[1], at[2] + go[2], at[3] + go[3] }, skip)
		if solid and frac <= 0 then -- (a sweep that starts in something and gets out of it has frac > 0: a normal move)
			if who == nil or skip[who] then break end
			skip[who] = true
		else
			at = { x, y, z }
			if frac >= 1 then break end
			local n = { nx, ny, nz }
			planes[#planes + 1] = n
			for i = 1, 3 do want[i] = want[i] * (1 - frac) end
			go = clip(want, planes)
			if dot(go, go) < 1e-6 then break end
			if frac <= 0 then go = { go[1] + nx * OFF, go[2] + ny * OFF, go[3] + nz * OFF } end
		end
	end
	return at[1], at[2], at[3]
end

function React.push_path(power)
	local p, path = Hurt.push_start(power), {}
	while p.v ~= 0 and #path < 200 do
		local d = Hurt.push_step(p)
		if d ~= 0 then
			path[#path + 1] = d
		end
	end
	return path
end

function React.blow_path(up, out, G, fallMax, drop)
	G = G or Params.gravity.value
	fallMax = fallMax or Params.fallMax.value
	local b, path = Hurt.blow_start(up, out), {}
	for _ = 1, 500 do
		local dxz, dy = Hurt.blow_step(b, G, fallMax)
		path[#path + 1] = { dxz, dy }
		if b.y <= -(drop or 0) then
			break
		end
	end
	return path
end

return React
