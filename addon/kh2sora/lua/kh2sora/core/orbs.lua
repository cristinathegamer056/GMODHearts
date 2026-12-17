-- KH2 Drive orbs as pure logic (drive task 8). Units: KH cm, GFR (KH Y up: dy is the vertical axis). No GMod globals.
-- Under GMod: local Orbs = include("kh2sora/core/orbs.lua").
--   Orbs.drop(max_hp, is_player) -> small, big   the orbs a kill drops: the first Params.orbTiers row with max_hp <= maxHp
--     (the victim's GetMaxHealth() in GMod HP, GUESS); a killed player = row 1; no max_hp = row 1.
--   Orbs.points(big) -> points   orbBig / orbSmall (EXE via Kairi): the caller adds them with Drive.gain
--     (with a full gauge he still takes the orb for 0, EXE; in a form it is form time: Drive.gain_form).
--   Orbs.in_reach(dx, dy, dz, draw) -> bool   orb minus Sora's feet: horizontal sqrt(dx^2 + dz^2) <= orbReach + draw x drawReach
--     (draw = his Draw copies, master task 7; nil = 0) and
--     |dy| <= orbReachH (EXE via Kairi).
--   Orbs.taker(orb, soras) -> index | nil   orb = { x, y, z }, soras = list of { x, y, z, draw } (feet): the nearest Sora in his own reach
--     (squared 3D distance); a tie -> the lowest index, so one orb has exactly one taker (Review Focus 4).
--   Orbs.over(live, adding) -> n   how many orbs must go (the oldest first) so live + adding stays <= orbMax.
--   Orbs.fall(vz, gfr) -> dy, vz   one step of the pop-up / fall: the orb rises at vz (starts at orbPopUp) and falls
--     with Sora's gravity row, capped at fallMax (the same rows for an orb: GUESS).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Orbs = {}

local function P(k)
	return Params[k].value
end

function Orbs.drop(max_hp, is_player)
	local tiers = P("orbTiers")
	if is_player or not tonumber(max_hp) then
		return tiers[1].small, tiers[1].big
	end
	for _, t in ipairs(tiers) do
		if max_hp <= t.maxHp then
			return t.small, t.big
		end
	end
	local t = tiers[#tiers]
	return t.small, t.big
end

function Orbs.points(big)
	return big and P("orbBig") or P("orbSmall")
end

function Orbs.in_reach(dx, dy, dz, draw)
	local r = P("orbReach") + (draw or 0) * P("drawReach")
	return dx * dx + dz * dz <= r * r and math.abs(dy) <= P("orbReachH")
end

function Orbs.taker(orb, soras)
	local best, bd = nil, math.huge
	for i, s in ipairs(soras) do
		local dx, dy, dz = orb.x - s.x, orb.y - s.y, orb.z - s.z
		if Orbs.in_reach(dx, dy, dz, s.draw) then
			local d = dx * dx + dy * dy + dz * dz
			if d < bd then -- strict: a tie keeps the lower index
				best, bd = i, d
			end
		end
	end
	return best
end

function Orbs.over(live, adding)
	return math.max(0, live + adding - P("orbMax"))
end

function Orbs.fall(vz, gfr)
	local nv = math.max(vz - P("gravity") * gfr, -P("fallMax"))
	return (vz + nv) * 0.5 * gfr, nv
end

return Orbs
