-- The live test command kh2sora_dbg_hitat (sh_debug.lua, server): one hit on a Sora from an exact angle off his facing, at an
-- exact frame of a motion. Pure. Under GMod: local HitAt = include("kh2sora/core/hitat.lua").
--   HitAt.parse(args) -> q | nil      args = <who> <deg> <guard|reflect|aNNN> <gfr> <attacker> [dist_u 55] [dmgtype 4] [dmg 10] [with]
--       with = not judged on its own: it fires in the same tick, right after the hit armed before it on that player
--   HitAt.step(list, tick, on, state, fire) -> keep, missed   one server tick over the armed hits: state(q) -> mode, swing, gfr
--       (nil = none); fire(q) per hit due, one a tick and player plus its `with` hits; missed = armed over 400 ticks ago;
--       on false (kh2sora_debug_tools 0) = everything dropped
--   HitAt.due(q, mode, swing, gfr)    the Loco mode / the swing is q.what and its clock is in q.gfr .. q.gfr + 2 (steps of 2 GFR)
--   HitAt.spot(x, y, yaw, deg, dist) -> x, y, yaw   the attacker's place (GMod u / degrees, + = left) and the yaw that faces him
local HitAt = {}

function HitAt.parse(a)
	local deg, gfr = tonumber(a[2] or ""), tonumber(a[4] or "")
	if not a[1] or not deg or not a[3] or not gfr or not a[5] then return nil end
	return { who = a[1], deg = deg, what = a[3], gfr = gfr, from = a[5], dist = tonumber(a[6] or "") or 55,
		dtype = tonumber(a[7] or "") or 4, dmg = tonumber(a[8] or "") or 10, with = a[9] == "with" }
end

function HitAt.due(q, mode, swing, gfr)
	if not gfr or gfr < q.gfr or gfr > q.gfr + 2 then return false end
	if mode == "attack" or mode == "airattack" or mode == "limit" or mode == "airlimit" or mode == "trinity" then return swing == q.what end
	return mode == q.what
end

HitAt.WAIT = 400
function HitAt.step(list, tick, on, state, fire)
	local keep, missed = {}, {}
	if not on then return keep, missed end
	local fired, last = {}, {} -- per player: one fired this tick; the hit armed just before this one fired
	for _, q in ipairs(list) do
		local go
		if q.with then go = last[q.who] or false else go = not fired[q.who] and HitAt.due(q, state(q)) end
		last[q.who] = go
		if go then
			fired[q.who] = true -- one a tick: the next single one is judged on the state this one leaves
			fire(q)
		elseif tick - q.tick > HitAt.WAIT then
			missed[#missed + 1] = q
		else
			keep[#keep + 1] = q
		end
	end
	return keep, missed
end

function HitAt.spot(x, y, yaw, deg, dist)
	local r = math.rad(yaw + deg)
	return x + math.cos(r) * dist, y + math.sin(r) * dist, (yaw + deg + 180) % 360
end

return HitAt
