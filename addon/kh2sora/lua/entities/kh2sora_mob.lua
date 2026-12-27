-- A Heartless or a Nobody in the world (our notes). Only sv_mob.lua makes one (KH2Sora.MobSpawn); one spawned any other
-- way removes itself (the base's Initialize). It is a boss's entity (entities/kh2sora_boss.lua: the NetworkVars, how its place and motion are sent and drawn) with
-- BossName = its kind, and answers every question a boss does (kh2sora_boss); kh2sora_mob says that no fight, ring, song or scene is his.
-- It does not think by itself: sv_mob.lua runs them all in one hook.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "kh2sora_boss"
ENT.PrintName = "Heartless or Nobody"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.kh2sora_boss, ENT.kh2sora_mob = true, true

if SERVER then
	function ENT:Think() end
	function ENT:OnTakeDamage(dmg) if KH2Sora and KH2Sora.MobHurt then KH2Sora.MobHurt(self, dmg) end end -- guns, explosions: GMod's own damage hurts it
end
