-- KH2's gestures, server: a hit ends one, and for Gesture.HIT s after it he starts none (sh_gesture.lua, core/gesture.lua). Hits with a hurt motion end it in his step by
-- themselves; this is for all the others: a bullet, fire, a fall. A blow that took nothing (god mode) is none. No protection comes from a gesture
if not SERVER then return end
hook.Add("PostEntityTakeDamage", "kh2sora_gesture", function(ent, dmg, took)
	if took and ent:IsPlayer() and KH2Sora.GesturesOn() and dmg:GetDamage() > 0 and KH2Sora.IsSora(ent) then ent:SetNW2Float("kh2sora_gest_hit", CurTime()) end
end)
