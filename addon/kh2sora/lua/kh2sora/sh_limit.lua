-- What both realms ask the map for Limit's projectiles (limit task 9): the server's hits (sv_limit.lua) and every client's picture
-- (cl_limit.lua) step core/limitshot.lua with the same rules, so a drawn one is a few cm off at most. Nothing runs here by itself.
--   KH2Sora.LimitShot = core/limitshot.lua
--   KH2Sora.LimitSpawn(ply, ev, feet, yaw, seq) -> { p, ... }   ev = { throw = "raid" | "judgment" | nil, ring = n | nil }; feet = a Vector
--   KH2Sora.LimitCtx(ply, mode, form, motion, seq, list) -> ctx  for LimitShot.step: the action target (his lock, else his auto target: KH2's
--       +0xDC8, EXE), the floor, the walls, his motion and, for `list` (his projectiles), ctx.near = the entities round
--       them (ONE query for all) and ctx.cands = the targets among them. ctx.owner = a living Sora in Limit Form: his shots go on after
--       their motion and when he is hit (DATA limi script: their threads do not look at him), and end with Revert, death or become.
--   KH2Sora.LimitWall(a, b) -> bool   the ONE place that says whether a wall stops a shot. KH2's script tests none: false
-- Both leave from where they are in the pose of their trigger (Params raidFrom ..): the Keyblade in the hand, the shots at its tip.
KH2Sora = KH2Sora or {}

local LimitShot = include("kh2sora/core/limitshot.lua")
local Params = include("kh2sora/core/params.lua")
local M = include("kh2sora/core/movemath.lua")
local Limit = include("kh2sora/core/limit.lua")
local Units = include("kh2sora/core/units.lua")
assert(LimitShot and Params and M and Limit and Units, "kh2sora: sh_limit.lua deps did not load")
KH2Sora.LimitShot = LimitShot

local LIMIT = 3 -- Forms.ID.limit
local WALLS = false -- true = a shot ends at a wall (not KH2; the user decides)
local MARGIN = 16 -- u added to the query (as sv_combat.lua's)

local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end
local function line(a, b, ply)
	return KH2Sora.MapLine({ start = a, endpos = b, filter = KH2Sora.MapBrush }, ply)
end

local function ground(p, up, down, ply)
	local a = gm(p)
	local tr = line(a + Vector(0, 0, Units.khcm_to_u(up)), a - Vector(0, 0, Units.khcm_to_u(down)), ply)
	if not tr.Hit or tr.StartSolid then return nil end
	return kh(tr.HitPos).y
end
function KH2Sora.LimitWall(a, b) return WALLS and line(gm(a), gm(b)).Hit or false end

local Actor = include("kh2sora/core/actor.lua")
local function alive(e)
	return IsValid(e) and not (KH2Sora.IsDead and KH2Sora.IsDead(e))
end

local function target(ply)
	local e = ply:GetLockTarget()
	if not alive(e) then e = ply:GetAutoTarget() end
	if not alive(e) then return nil end
	local c = kh(Actor.point_drawn(e))
	return { key = e:EntIndex(), x = c.x, y = c.y, z = c.z }
end

-- every target of `near` for him, sorted by key: both realms draw the same ones
-- (and Shadow Flare's orbs within rad of mid: not solid, so the engine's sphere may leave them out)
local function targets(ply, near, mid, rad)
	local out, has = {}, {}
	local function add(e)
		local r = not has[e] and KH2Sora.TargetRow(ply, e)
		has[e] = true
		if r and r.alive then out[#out + 1] = { key = r.id, x = r.x, y = r.y, z = r.z } end
	end
	for _, e in ipairs(near) do add(e) end
	for e in pairs(KH2Sora.Orbs or {}) do if IsValid(e) and (e:GetPos() - mid):Length() <= rad then add(e) end end
	table.sort(out, function(a, b) return a.key < b.key end)
	return out
end

function KH2Sora.LimitCtx(ply, mode, form, motion, seq, list)
	local ground = KH2Sora.TownPlain(ply) and function(p, up, down) return ground(p, up, down, ply) end or ground -- (his own floor)
	if form ~= LIMIT or mode == nil then return { ground = ground } end
	local ctx = { owner = true, motion = motion or "-", seq = seq, ground = ground, wall = KH2Sora.LimitWall, tgt = target(ply), body = kh(ply:GetPos()) }
	ctx.body.y = ctx.body.y + Params.cureRingUp.value -- bone word 0x4001
	local mid, rad = LimitShot.centre(list or {})
	if mid then
		local shots = false
		for _, p in ipairs(list) do shots = shots or p.kind == "shot" end
		local reach = shots and Params.lshotRange.value or Params.judgmentRadius.value
		local c, far = gm(mid), Units.khcm_to_u(rad + reach) + MARGIN
		ctx.near = ents.FindInSphere(c, far)
		if shots then ctx.cands = targets(ply, ctx.near, c, far) end
	end
	return ctx
end

local function from(feet, yaw, at) -- at = { left, up, ahead }
	local p, s, c = kh(feet), math.sin(yaw), math.cos(yaw)
	return { x = p.x - c * at[1] + s * at[3], y = p.y + at[2], z = p.z + s * at[1] + c * at[3] }
end

function KH2Sora.LimitSpawn(ply, ev, feet, yaw, seq)
	if ev.throw then
		local jud = ev.throw == "judgment"
		local g = KH2Sora.FormGen and KH2Sora.FormGen[LIMIT]
		local row = g and g.motion and g.motion[jud and "k422" or "k421"]
		local life = row and row.t9 and row.frames - row.t9[1] or nil
		return { LimitShot.throw(from(feet, yaw, Params[jud and "judgmentFrom" or "raidFrom"].value), yaw, jud, seq, life) }
	end
	if ev.ring then
		local at = Params.lshotFrom.value[ev.ring == Limit.FINISH[686].shots and 2 or 1]
		return LimitShot.ring(ev.ring, from(feet, yaw, at), yaw, LimitShot.seed(ply:EntIndex(), seq))
	end
	return {}
end
