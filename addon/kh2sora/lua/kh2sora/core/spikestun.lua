-- Spike's Stun Club on Sora (side job c, s8; kh2sora_feature_spikestun). Pure: no GMod globals.
-- Spike for GMod (the user's other addon, Spike for Garry's Mod, read-only for us) stuns a PLAYER (spike_pvp 1) in
-- spikegmod/catch.lua stunPlayer: ply.SpikeStunned = true, NW floats SpikeStunStart / SpikeStunEnd (now + 48/30 s),
-- ply:Freeze(true) (ply.SpikeFrozeIt = it froze him itself) and its stars effect; a timer lifts it. No damage, no hook,
-- no attacker is kept. On Sora that froze him in whatever pose he had (idle): our Loco gets no input and no hit.
-- With the feature on, sv_spikestun.lua sees the new stun and hands it to the KH2 hurt path as a melee club hit.
--
-- Which KH2 reaction (KH2 data, checked s8 on build\kh2):
--   KH2 Sora has no dizzy / stun reaction of his own. His P_EX100.mset has motion 54 STUN_LOOP at slot 218 (28 GFR,
--   loops from GFR 8; DATA sora_pose.bin / sora_motion.bin), but its body is the blow-front motion A210 (slot 66)
--   pose for pose (every body bone equal; only bones 228-239 differ): Sora lying back in mid-air, feet 17 cm up. It is
--   not a standing stun, and STUN_END (motion 55, slot 222) is not in his mset at all. So the matching reaction is the
--   one a melee club hit gets: HitMap.from_damage(DMG_CLUB, has_attacker) = react 3 = ground flinch A200 / A202 +
--   push (Ref 8.1 class 3, EXE), air flinch in the air: exactly what a GMod club / crowbar hit plays.
-- KH2 has no Spike, so the mapping itself is GUESS (our notes D-SS-1).
--
--   SpikeStun.is_new(seen, start, stun_end, now) -> bool   a stun Sora has not answered yet: its start is later than
--       the last one answered (seen) and it still runs (stun_end > now)
--   SpikeStun.hit() -> { react, ks1, ks2 }                    the KH2 hit (HitMap's club mapping)
--   SpikeStun.pick_source(sora, cands) -> index | nil         who swung: the nearest candidate with swing == "club"
--       within SOURCE_R (horizontal, GMod units); cands = { {x, y, swing}, ... }. nil = unknown (a slingback pellet,
--       the RC car): the hurt path then pushes him backwards (HitMap.hit_dir's fallback)
--   SpikeStun.should_unfreeze(froze_it, result) -> bool       lift Spike's freeze on Sora: only a freeze Spike set
--       itself (an admin freeze stays), and only once our hurt path answered (result "queued" = the KH2 reaction
--       runs and holds him as KH2 does, control back at GFR 50; "blocked" = Guard / roll / Aerial Recovery / the 80
--       invulnerable frames took it). "none" (kh2sora_feature_hurt 0): Spike's freeze stays as before.
local HitMap
if include then
	HitMap = include("kh2sora/core/hitmap.lua")
else
	HitMap = require("kh2sora.core.hitmap")
end

local M = {}

-- GUESS u: how far a club swinger may stand from Sora and still be taken as the source. Spike's club reach is
-- G.reach("club") + 32 broad phase (spikegmod/core/gadget_rules.lua); 250 u covers it with room.
M.SOURCE_R = 250

function M.is_new(seen, start, stun_end, now)
	start, stun_end = start or 0, stun_end or 0
	return start > 0 and start > (seen or 0) and stun_end > now
end

function M.hit()
	return HitMap.from_damage(HitMap.DMG.CLUB, 0, 0, true, false)
end

function M.pick_source(sora, cands)
	local best, bestD
	for i, c in ipairs(cands or {}) do
		if c.swing == "club" then
			local dx, dy = c.x - sora.x, c.y - sora.y
			local d = math.sqrt(dx * dx + dy * dy)
			if d <= M.SOURCE_R and (bestD == nil or d < bestD) then best, bestD = i, d end
		end
	end
	return best
end

function M.should_unfreeze(froze_it, result)
	return froze_it == true and (result == "queued" or result == "blocked")
end

return M
