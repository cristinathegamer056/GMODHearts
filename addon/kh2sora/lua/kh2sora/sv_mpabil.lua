-- The support abilities of Magic in the game (magic 2 task 6), server. Sums: core/mpabil.lua; who has what: KH2Sora.AbilSet (all nine are 0
-- while kh2sora_feature_mpabil is 0: then nothing here does anything).
--   MP Rage       PostEntityTakeDamage: the HP he really lost -> MP (not during MP Charge)
--   MP Haste ..   KH2Sora.MpRate(ply) -> MP Charge's speed, asked by sv_mp.lua every tick
--   Leaf Bracer   KH2Sora.LeafStart(ply) at Cure's cast frame (sv_magic.lua): for leafInv GFR nothing hurts him (KH2's obj_star) and an
--       attack of type 3 is on him (DATA atkp 1247): what reaches him meets it, so a melee hit throws its owner back and a Blizzard
--       shard ends, as with the Aerial Recovery bubble. KH2Sora.LeafOn(ply) -> bool, asked by sv_hurt.lua. Server only
--   Berserk Charge  KH2Sora.MpRow(ply, row) -> the atkp row with the Str to add to a Keyblade hit now; "no finisher" is in the shared mover (sh_move.lua)
--   Boosts        KH2Sora.MpBoost(ply, kh2, gmod, row, scale) -> kh2, gmod   the last step of every hit's damage (sv_combat.lua)
--   The Drive gauge fills twice as fast during MP Charge: KH2Sora.MpDriveRate(ply) -> bool (sv_drive.lua; with the feature, no ability)
-- Logs: kh2sora: MPABIL rage ply=%d lost=%.1f add=%d mp=%d | MPABIL haste ply=%d rate=%.2f | MPABIL berserk ply=%d on=%d |
--   MPABIL leaf ply=%d | MPABIL boost ply=%d element=%d copies=%d pct=%d
if not SERVER then return end
KH2Sora = KH2Sora or {}
local MpAbil = include("kh2sora/core/mpabil.lua")
local MP = include("kh2sora/core/mp.lua")
local Params = include("kh2sora/core/params.lua")
local Clock = include("kh2sora/core/clock.lua")
assert(MpAbil and MP and Params and Clock, "kh2sora: sv_mpabil.lua deps did not load")

local cv = GetConVar("kh2sora_feature_mpabil")
local function on() return cv ~= nil and cv:GetBool() end
local function charging(ply)
	local m = KH2Sora.MPOf(ply)
	return m ~= nil and MP.charging(m)
end

function KH2Sora.MpRate(ply) return on() and MpAbil.rate(KH2Sora.AbilSet(ply)) or nil end
function KH2Sora.MpDriveRate(ply) return on() and MpAbil.drive_rate(true, charging(ply)) or false end
function KH2Sora.MpRow(ply, row)
	if not on() then return row end
	return MpAbil.with_str(row, MpAbil.berserk(KH2Sora.AbilSet(ply), charging(ply)))
end

-- MP Charge began / ended (sv_mp.lua): the log lines
function KH2Sora.MpCharge(ply, start)
	if not on() then return end
	local set = KH2Sora.AbilSet(ply)
	local rate = MpAbil.rate(set)
	if start and rate ~= Params.mpChargeRate.value then KH2Sora.Log("MPABIL haste ply=%d rate=%.2f", ply:EntIndex(), rate) end
	if MpAbil.berserk(set, true) > 0 then KH2Sora.Log("MPABIL berserk ply=%d on=%d", ply:EntIndex(), start and 1 or 0) end
end

function KH2Sora.MpBoost(ply, kh2, gmod, row, scale)
	if not on() or not MpAbil.BOOST[row.element or 0] then return kh2, gmod end
	local set = KH2Sora.AbilSet(ply)
	local pct = MpAbil.boost(set, row.element)
	if pct == 100 then return kh2, gmod end
	KH2Sora.Log("MPABIL boost ply=%d element=%d copies=%d pct=%d", ply:EntIndex(), row.element, set[MpAbil.BOOST[row.element]], pct)
	return MpAbil.boosted(kh2, gmod, pct, scale)
end

-- ---------------------------------------------------------------- Leaf Bracer
function KH2Sora.LeafStart(ply)
	if not on() or (KH2Sora.AbilSet(ply).leafbracer or 0) <= 0 then return end
	ply.kh2sora_leaf = CurTime() + Params.leafInv.value / Clock.GFR_PER_SECOND
	KH2Sora.Log("MPABIL leaf ply=%d", ply:EntIndex())
end
function KH2Sora.LeafOn(ply)
	return ply.kh2sora_leaf ~= nil and on() and CurTime() < ply.kh2sora_leaf
end

-- ---------------------------------------------------------------- MP Rage
hook.Add("EntityTakeDamage", "kh2sora_mprage", function(ent)
	if on() and ent:IsPlayer() then ent.kh2sora_hpwas = ent:Health() end -- (his armour and other addons may still change the damage)
end)
hook.Add("PostEntityTakeDamage", "kh2sora_mprage", function(ent, dmg, took)
	if not on() or not ent:IsPlayer() then return end
	local was = ent.kh2sora_hpwas
	ent.kh2sora_hpwas = nil
	if not took or not KH2Sora.IsSora(ent) or not ent:Alive() then return end
	local n = KH2Sora.AbilSet(ent).mprage or 0
	if n <= 0 then return end
	local lost = MpAbil.lost(dmg:GetDamage(), was, ent:Health())
	local add, mp = KH2Sora.MPGain(ent, MpAbil.rage(lost, ent:GetMaxHealth(), n))
	if add > 0 then KH2Sora.Log("MPABIL rage ply=%d lost=%.1f add=%d mp=%d", ent:EntIndex(), lost, add, mp) end
end)
