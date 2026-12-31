-- Who is an actor (a body KH2 pushes apart, that is never a floor, a wall, a ledge or something for a camera to stop at), and what an
-- Organization XIII boss is among them: one question for every system. A boss (entities/kh2sora_boss.lua) is a scripted entity,
-- so IsNPC / IsNextBot / IsPlayer all say no for him: ask here, never those three alone (our notes, user 2026-12-21).
-- Asks only the entity's own methods (and Vector, CLIENT, KH2Sora.BossCenter for the places). Under GMod: include("kh2sora/core/actor.lua").
--   Actor.boss(ent) -> bool         ent.kh2sora_boss, set by the entity in both realms
--   Actor.is(ent) -> bool           a player, NPC, NextBot or boss (ent valid)
-- A boss's own body (KH cm), by his name (NetworkVar BossName), and his state now (NetworkVar BodyBits, sv_boss.lua from core/bossobj.lua
-- BossObj.body_bits), so the server and a predicting client answer the same:
--   Actor.push(ent) -> ph, r, h, w | nil     his push body: the middle's height over his place, radius, half height, weight (0 = immovable); nil = none now
--   Actor.body(name, bits) -> ph, r, h, w | nil   the same for a boss's name and BodyBits (the server's own step: core/bossrun.lua)
--   Actor.target(ent) -> { up, r, h }        his lock-on part: its middle over his place, radius, half height
--   Actor.target_up(name) -> up              the same height for a boss's name
--   Actor.hurt(ent) -> { r, { bone, x } .. } | nil   the balls he is hit on (KH cm; x along the bone): on a client that draws him: the place of a
--       hit's spark, the bullets it draws (cl_boss.lua). The server tests the same balls from its build (core/bossbody.lua; same order). nil: a boss without his own row
--   Actor.lockable(ent), Actor.auto(ent)     may the lock-on button take him ; may the auto target. Whether he is THIS player's boss:
--       sh_target.lua KH2Sora.BossOf
-- Where a boss is has two answers on a client, and each line wants one of them (on the server both are his current place):
--   Actor.place_now(ent) -> Vector (u), Actor.point_now(ent)   the newest place the server sent: for what the predicted move works out
--       (push, lock-on and auto target rows, the battle stance), so that it comes to the server's answer
--   Actor.point_drawn(ent)                   where he is seen: cameras, marks, what is only drawn (shots, spells, a gun's pose), the aim at the
--       crosshair's side. A boss: cl_boss.lua's KH2Sora.BossCenter once he is drawn
--   The points = where to aim at anybody: a boss's lock-on part, moved as his box is (sv_boss.lua: where his body is drawn; along the
--       world's axes, so his yaw does not turn it); anybody else's WorldSpaceCenter, in both
--   Actor.point_at(ent, pos)                 a boss's point if he stood at pos (cl_boss.lua)
-- Heartless and Nobodies (entities/kh2sora_mob.lua) are bosses for every question here, with their own rows (core/mobrows.lua). ent.kh2sora_mob is for who
-- means the one boss of a fight
local Units, Mobs, Own
if include then Units, Mobs, Own = include("kh2sora/core/units.lua"), include("kh2sora/core/mobrows.lua").ROWS, include("kh2sora/core/bossown.lua")
else Units, Mobs, Own = require("kh2sora.core.units"), require("kh2sora.core.mobrows").ROWS, require("kh2sora.core.bossown") end

local Actor = {}

Actor.NOLOCK, Actor.NOAUTO, Actor.NOBODY, Actor.FIXED, Actor.HEAVY = 1, 2, 4, 8, 16
Actor.ATTACHED = 32 -- he hangs on the fighter he holds (obj+0x6A0)
Actor.GONE = 64 -- he is in the wall of fire (Axel's script: flags 0 and 1 together, from the leap in to the way out; Roxas' never)
Actor.HEAVY_W = 10000 -- EXE (motion range 44: EXE)

-- Roxas: DATA B_EX390.mdlx collision row 1 (type 1 push, shape 0, on the object: ph 90, r 50, h 70) and row 2 (type 3 target, shape 0,
-- bone 118 (-12, 0, 0): r 35, h 60); 00objentry B_EX390 +0x50 = 500. up: GUESS-light, one height for that bone: DATA pose.bin, it
-- is 72 cm over his place when he stands, 41 to 121 in his other motions (the server has no skeleton to ask).
-- hurt: rows 4 to 8 (type 2 = where he is hit, all balls r 25): bone 178, 6 (18 along it), 15 (18), 2 (26), 119 (7)
local ROWS = { roxas = { ph = 90, r = 50, h = 70, w = 500, target = { up = 72, r = 35, h = 60, bone = "b118", x = -12 },
	hurt = { r = 25, { bone = "b178", x = 0 }, { bone = "b006", x = 18 }, { bone = "b015", x = 18 }, { bone = "b002", x = 26 }, { bone = "b119", x = 7 } } },
	-- Axel: DATA B_EX110_LV99.mdlx collision (push: ph 120, r 60, h 100; target: bone 96, 4 along it, r 50, h 80); 00objentry 0x9C4 +0x50 = 500.
	-- up: GUESS-light, as Roxas': DATA pose.bin, 121 cm over his place when he stands (115 to 125), 75 to 166 in his other motions. No hurt yet: the hull
	axel = { ph = 120, r = 60, h = 100, w = 500, target = { up = 121, r = 50, h = 80, bone = "b096", x = 4 } },
	-- Sephiroth: DATA N_HB630.mdlx collision (push: ph 120, r 70, h 110; target: bone 161, r 30, h 100); 00objentry 0x8B6 +0x50 = 1000. up: GUESS-light, as theirs:
	-- DATA pose.bin, 141 cm over his place when he stands (138 to 142), 76 to 236 in his other motions. No hurt here: the gen has it
	sephiroth = { ph = 120, r = 70, h = 110, w = 1000, target = { up = 141, r = 30, h = 100, bone = "b161", x = 0 } } }
-- a boss without a row yet: as Roxas (a man-size body; 500 = most of KH2's bosses, DATA 00objentry). GUESS until his own row is here
local DEFAULT = ROWS.roxas
for name, r in pairs(Mobs) do ROWS[name] = r end
for _, name in ipairs(Own.LIST) do for n, r in pairs(Own.of(name).actor or {}) do ROWS[n] = r end end -- (core/boss_<name>.lua)

function Actor.boss(ent) return ent ~= nil and ent.kh2sora_boss == true end

function Actor.is(ent)
	return ent:IsPlayer() or ent:IsNPC() or (ent.IsNextBot ~= nil and ent:IsNextBot()) or ent.kh2sora_boss == true
end

local function row(ent) return ROWS[ent.GetBossName and ent:GetBossName() or ""] or DEFAULT end
local function bits(ent) return ent.GetBodyBits and ent:GetBodyBits() or 0 end
local function on(n, b) return n % (b * 2) >= b end -- (b a power of two)
local function has(ent, b) return on(bits(ent), b) end

function Actor.body(name, n)
	if on(n, Actor.NOBODY) then return nil end
	local b = ROWS[name] or DEFAULT
	return b.ph, b.r, b.h, on(n, Actor.FIXED) and 0 or on(n, Actor.HEAVY) and Actor.HEAVY_W or b.w
end
function Actor.swept(ent) return row(ent).swept == true end -- his push is solved in every frame of his way (sh_move.lua CV.way, D-BOSS-494)
function Actor.push(ent) return Actor.body(ent.GetBossName and ent:GetBossName() or "", bits(ent)) end
function Actor.target(ent) return row(ent).target end
function Actor.target_up(name) return (ROWS[name] or DEFAULT).target.up end -- (by the boss's name: core/bossgen.lua)
function Actor.hurt(ent) local b = ROWS[ent.GetBossName and ent:GetBossName() or ""] return b and b.hurt or nil end
function Actor.lockable(ent) return not has(ent, Actor.NOLOCK) end
function Actor.attached(ent) return has(ent, Actor.ATTACHED) end
function Actor.gone(ent) return has(ent, Actor.GONE) end
function Actor.auto(ent) return not has(ent, Actor.NOLOCK) and not has(ent, Actor.NOAUTO) end

function Actor.place_now(ent) return CLIENT and ent:GetNetworkOrigin() or ent:GetPos() end

function Actor.point_at(ent, p)
	local mn, mx, a, b = ent:OBBMins(), ent:OBBMaxs(), ent.HULL_MIN, ent.HULL_MAX
	return Vector(p.x + (mn.x + mx.x - a.x - b.x) * 0.5, p.y + (mn.y + mx.y - a.y - b.y) * 0.5,
		p.z + (mn.z + mx.z - a.z - b.z) * 0.5 + Units.khcm_to_u(row(ent).target.up))
end

function Actor.point_now(ent)
	if not Actor.boss(ent) then return ent:WorldSpaceCenter() end
	return Actor.point_at(ent, Actor.place_now(ent))
end

function Actor.point_drawn(ent)
	if ent.kh2sora_orb and CLIENT and KH2Sora and KH2Sora.BossCenter then return KH2Sora.BossCenter(ent) end -- (Shadow Flare's: its light)
	if not Actor.boss(ent) then return ent:WorldSpaceCenter() end
	return CLIENT and KH2Sora and KH2Sora.BossCenter and KH2Sora.BossCenter(ent) or Actor.point_at(ent, ent:GetPos())
end

return Actor
