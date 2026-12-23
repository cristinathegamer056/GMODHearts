-- Sora beaten by a boss, both realms (D-BOSS-80 to 84; core/soradown.lua has KH2's side). He is "down" from the blow to GMod's own death:
-- NW2Float "kh2sora_down" = the blow's server time (sv_soradown.lua; 0 = not), NW2String "kh2sora_downb" = the boss's name.
--   KH2Sora.DownT0(ply) -> server time | 0     sh_move.lua (he stands where he was, no step), sh_anim.lua (KH2's motion on the slow clock,
--   the same on every screen), sh_target.lua (nobody aims at him), sv_boss.lua, cl_soradown.lua and the HUD, music and pad files ask it
KH2Sora = KH2Sora or {}

function KH2Sora.DownT0(ply)
	return ply.GetNW2Float and ply:GetNW2Float("kh2sora_down", 0) or 0
end

-- KH2Sora.FightOver(ply) -> bool   his fight against a boss is decided: he is beaten, or he is in the finish scene of one he beat. KH2 takes the
-- commands without flag 0x20 away then: the forms and the Limits (EXE set bit 1 of its battle flags, EXE; D-HUD-65)
function KH2Sora.FightOver(ply)
	if KH2Sora.DownT0(ply) > 0 then return true end
	if KH2Sora.BossFinishWaits and KH2Sora.BossFinishWaits() then return false end -- his own screen (cl_boss.lua): the last blow is not drawn yet
	return KH2Sora.BossScene ~= nil and KH2Sora.BossScene(ply) ~= nil
end
