-- Spike's Stun Club on Sora (side job c, s8; server). Off unless kh2sora_feature_spikestun 1. Rules and the KH2 choice:
-- core/spikestun.lua. Spike's addon is not changed: we only read what its stunPlayer leaves on the player (NW floats
-- SpikeStunStart / SpikeStunEnd, ply.SpikeFrozeIt, NW string SpikeSwingKind on the swinger) and, once our hurt path has
-- answered, lift the freeze Spike set on Sora (ply:Freeze(false), ply.SpikeFrozeIt = false so Spike's own timer does
-- not unfreeze a later admin freeze). Spike's stun state (SpikeStunned, its timer, the 2 s immunity after it, the stars)
-- runs on unchanged, so Spike cannot re-stun him before it ends.
-- Each server tick, per Sora: a new stun (SpikeStun.is_new) -> a DamageInfo (DMG_CLUB, 0 damage, attacker = the nearest
-- club swinger within SpikeStun.SOURCE_R, its position as the damage position) through KH2Sora.HurtTake (sv_hurt.lua):
-- Guard / Reflect, roll iframes, Aerial Recovery and the 80 invulnerable frames decide first, then HitMap's club
-- mapping queues react 3 (flinch + push; air flinch in the air) in the predicted Move step.
-- Log (always while the feature is on): "kh2sora: SPIKESTUN start src=<ent|none> result=queued|blocked|none react=<n>
--   unfreeze=0|1 left=<s>"
KH2Sora = KH2Sora or {}
local SpikeStun = include("kh2sora/core/spikestun.lua")
assert(SpikeStun, "kh2sora: core/spikestun.lua did not load")

local cvOn = GetConVar("kh2sora_feature_spikestun")

local function source(sora)
	local cands, ents_ = {}, {}
	local sp = sora:GetPos()
	for _, p in ipairs(player.GetAll()) do
		if p ~= sora and p:Alive() then
			local pp = p:GetPos()
			cands[#cands + 1] = { x = pp.x, y = pp.y, swing = p:GetNWString("SpikeSwingKind", "") }
			ents_[#ents_ + 1] = p
		end
	end
	local i = SpikeStun.pick_source({ x = sp.x, y = sp.y }, cands)
	return i and ents_[i] or nil
end

local function answer(ply, now)
	local src = source(ply)
	local d = DamageInfo()
	d:SetDamage(0)
	d:SetDamageType(DMG_CLUB)
	if IsValid(src) then
		d:SetAttacker(src)
		local w = src:GetActiveWeapon()
		d:SetInflictor(IsValid(w) and w or src)
		d:SetDamagePosition(src:GetPos())
	end
	local seq0 = ply.GetHitSeq and ply:GetHitSeq() or 0
	local blocked = KH2Sora.HurtTake(ply, d)
	local result = blocked and "blocked" or ((ply.GetHitSeq and ply:GetHitSeq() ~= seq0) and "queued" or "none")
	local unfreeze = SpikeStun.should_unfreeze(ply.SpikeFrozeIt, result)
	if unfreeze then
		ply.SpikeFrozeIt = false
		ply:Freeze(false)
	end
	KH2Sora.Log("SPIKESTUN start src=%s result=%s react=%d unfreeze=%d left=%.2f", IsValid(src) and tostring(src) or "none",
		result, result == "queued" and ply:GetHitReact() or 0, unfreeze and 1 or 0,
		ply:GetNWFloat("SpikeStunEnd", 0) - now)
end

hook.Add("Tick", "kh2sora_spikestun", function()
	if not (cvOn and cvOn:GetBool()) then return end
	local now = CurTime()
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(ply) and ply:Alive() then
			local start = ply:GetNWFloat("SpikeStunStart", 0)
			if SpikeStun.is_new(ply.kh2sora_spikestun_seen, start, ply:GetNWFloat("SpikeStunEnd", 0), now) then
				ply.kh2sora_spikestun_seen = start
				answer(ply, now)
			end
		end
	end
end)
