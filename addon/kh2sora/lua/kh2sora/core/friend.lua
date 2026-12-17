-- Friendly NPCs (s6, project decision): KH2 never targets or hits party members, so an NPC that is friendly to a Sora player
-- (npc:Disposition(ply) == D_LI, server-only API) is neither a lock / auto target nor a Keyblade hit. Pure, no GMod
-- globals. Under GMod: local Friend = include("kh2sora/core/friend.lua").
--   Friend.is_friend(disp)  -> bool    disp = the NPC's Disposition toward the player (D_LI = 3 in GMod)
--   Friend.key(idx)         -> string  the NW2 bool key on the NPC for player entity index idx ("kh2sora_fr<idx>"):
--                                      the server sets it per Sora player, so the client reads the right answer for
--                                      itself (the value depends on the player, not only on the NPC)
--   Friend.REFRESH, Friend.RADIUS_PAD   server refresh period (s) and the extra radius (KH cm) past the candidate sphere
-- GUESS: KH2 has no such rule as a number; "never targets party members" is a project decision.
local Friend = {}

Friend.D_LI = 3 -- GMod enum D_LI (liking)
Friend.REFRESH = 0.5 -- s between server refreshes of the NPCs near each Sora (GUESS)

function Friend.is_friend(disp)
	return disp == Friend.D_LI
end

-- project decision: a NEUTRAL NPC (D_NU = 4) is never a lock / auto target (KH2 locks only enemies) but the Keyblade still hits
-- it, so is_friend stays D_LI only. Friend.nkey(idx) = the NW2 bool key ("kh2sora_nu<idx>") for the client, as Friend.key.
Friend.D_NU = 4 -- GMod enum D_NU (neutral)

function Friend.is_neutral(disp)
	return disp == Friend.D_NU
end

-- may the lock / auto target pick an NPC with this Disposition? not liked, not neutral (hostile, afraid, unknown stay targets)
function Friend.is_lock_target(disp)
	return not Friend.is_friend(disp) and not Friend.is_neutral(disp)
end

function Friend.nkey(idx)
	return "kh2sora_nu" .. tostring(math.floor(idx))
end

function Friend.key(idx)
	return "kh2sora_fr" .. tostring(math.floor(idx))
end

-- project decision: KH2's battle mode (core/bstance.lua) counts only NPCs HOSTILE to the player (Disposition D_HT = 1).
-- Friend.hkey(idx) = the NW2 bool key the server keeps on the NPC per Sora player ("kh2sora_ht<idx>"), as Friend.key.
Friend.D_HT = 1 -- GMod enum D_HT (hate)

function Friend.is_hostile(disp)
	return disp == Friend.D_HT
end

function Friend.hkey(idx)
	return "kh2sora_ht" .. tostring(math.floor(idx))
end

return Friend
