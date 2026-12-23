-- Sora's death, server side (phase 3 task 12; a project decision s5: death = GMod's own engine ragdoll, no KH2 death
-- motion: base Sora has none, DATA P_EX100.mset motions 131 / 132 empty). Always on for a Sora player (no feature
-- switch: it only cleans up and logs; the ragdoll and the respawn are GMod's).
--   PlayerDeath (before sh_player_class.lua's PostPlayerDeath KH2Sora.Reset("death"), which zeroes every Loco / glue
--   NetworkVar through core/netvars.lua NetVars.reset_values and clears LockTarget / AutoTarget):
--     * logs the state he died in, and "LOCK off reason=dead" when he was locked on (the reset clears the lock before
--       the Move hook could log it)
--     * drops the hit sweep's per-player data (sv_combat.lua: ply.kh2sora_steps / kh2sora_hits / kh2sora_hitlast), so a
--       swing cut by the death leaves nothing for the next life
--   Next tick: the ragdoll GMod made (sandbox GM:DoPlayerDeath -> ply:CreateRagdoll, a clientside hl2mp_ragdoll) and
--   whether Sora's body model has a physics model (.phy). sora_body.mdl is built without one (builder/gmod has no
--   $collisionjoints: a ~240-bone split rig would need its own), so the engine cannot simulate it: our notes "death
--   ragdoll". cl_parts.lua puts the parts (hair, coat, fingers) on the ragdoll; the Keyblade is not drawn on it.
-- Log (kh2sora_debug_combat 1 only, sv_combat.lua's switch; default switches log nothing new):
--   kh2sora: DEATH ply=%d mode=%s atk=%s d74=%d d75=%d cmd_lock=%d lock=%s   (atk = the swing's motion name, - = none;
--     GMod has already dropped his weapons by now, so no weapon field)
--   kh2sora: DEATH ragdoll=%s model=%s phy=%d
-- Sound plan Task 6 (kh2sora_feature_sound 1): PlayerDeath sends the KO voice (sv_sound.lua), and PlayerDeathSound
-- returns true for a Sora, so GMod's death beep does not play (log "SNDSRV gmod death sound muted ply=%d" under
-- kh2sora_debug_sound 1).
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Pack = include("kh2sora/core/loco_pack.lua")
assert(Pack, "kh2sora: core/loco_pack.lua did not load")
local Attack = include("kh2sora/core/attack.lua")
assert(Attack, "kh2sora: core/attack.lua did not load")

local function get(ply, name, def)
	local f = ply["Get" .. name]
	if not f then return def end
	return f(ply)
end

local cvDebug -- sv_combat.lua creates kh2sora_debug_combat
local function debug()
	cvDebug = cvDebug or GetConVar("kh2sora_debug_combat")
	return cvDebug ~= nil and cvDebug:GetBool()
end

hook.Add("PlayerDeath", "kh2sora_death", function(ply)
	if not (IsValid(ply) and KH2Sora.IsSora(ply) and ply.GetMode) then return end
	local lock = ply:GetLockTarget()
	if IsValid(lock) then KH2Sora.Log("LOCK off reason=dead") end
	ply.kh2sora_steps, ply.kh2sora_hits, ply.kh2sora_hitlast = nil, nil, nil
	if KH2Sora.SoundSrv and not ply.kh2sora_dying then KH2Sora.SoundSrv.ko(ply) end -- (beaten by a boss: at the blow, sv_soradown.lua) sound plan Task 6: KO voice (vtbl 2), kh2sora_feature_sound 1
	if not debug() then return end
	KH2Sora.Log("DEATH ply=%d mode=%s atk=%s d74=%d d75=%d cmd_lock=%d lock=%s", ply:EntIndex(),
		Pack.mode_name(ply:GetMode()) or "none", Attack.motion_name(get(ply, "KS_atk", 0)) or "-", get(ply, "KS_d74", 0),
		get(ply, "KS_d75", 0), get(ply, "KS_cmd_lock", 0), IsValid(lock) and tostring(lock) or "none")

	local mdl = ply:GetModel() or ""
	local phy = file.Exists(string.StripExtension(mdl) .. ".phy", "GAME") and 1 or 0
	timer.Simple(0, function()
		if not IsValid(ply) then return end
		local rag = ply:GetRagdollEntity()
		KH2Sora.Log("DEATH ragdoll=%s model=%s phy=%d", IsValid(rag) and rag:GetClass() or "none",
			IsValid(rag) and rag:GetModel() or mdl, phy)
	end)
end)

-- sound plan Task 6: GMod's death sound muted for a Sora while kh2sora_feature_sound is 1 (his KO voice replaces it)
hook.Add("PlayerDeathSound", "kh2sora_death", function(ply)
	if not (KH2Sora.SoundSrv and KH2Sora.SoundSrv.on()) then return end -- feature 0: return at once (M2)
	if not KH2Sora.SoundSrv.mute(ply) then return end
	local cv = GetConVar("kh2sora_debug_sound")
	if cv and cv:GetBool() then KH2Sora.Log("SNDSRV gmod death sound muted ply=%d", ply:EntIndex()) end
	return true
end)
