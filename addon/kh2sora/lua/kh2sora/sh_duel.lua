-- Duel glue, shared (duel plan task 2). KH2-style consented Keyblade duels between two Sora players (not in KH2, see
-- our notes). Pure state: core/duel.lua. Task 3 (sv_duel.lua) owns requests, NW2 writes, net and the end
-- hooks; this file only answers "who may my Keyblade lock / hit".
--   KH2Sora.DuelOn() -> bool              kh2sora_feature_duel 1 AND kh2sora_feature_combat 1
--   KH2Sora.DuelTable() -> st | nil        server: the one core/duel.lua state (ids = player ENTITIES, never SteamID:
--                                          two copies on one account share a SteamID); client: nil
--   KH2Sora.DuelOpp(ply) -> ent | nil      server: Duel.opponent(st, ply); client: NW2 entity kh2sora_duel_opp (Task 3
--                                          writes it; drawing / prediction only, every hit is decided by the server)
--   KH2Sora.DuelCanHit(a, b) -> bool       DuelOn and b is a's current duel opponent (both valid players). Not pvp:
--                                          callers OR it with kh2sora_pvp themselves.
--   KH2Sora.InBossFight(ply) -> bool       no duel for him (decided, 2026-12-22; D-BOSS-92): a fighter from the boss's call on (sv_boss.lua's
--                                          kh2sora_introt: not the boss's entity, which a client far away may not have), in the end
--                                          scene, or beaten and not yet dead. Asks only for new duels: a running one goes on
--   KH2Sora.BossFriends(a, b) -> bool      two players in the same boss fight (one fight a server): with kh2sora_pvp 1 too they neither
--                                          hit, push nor lock each other, and are friends for a Mega item (decided, 2026-12-22; D-BOSS-93)
-- Server only:
--   PlayerShouldTakeDamage "kh2sora_duel" (consent rule, spec 3): returns true only while sv_combat.lua applies a
--     KH2 combo hit (Keyblade or a combo melee weapon: DuelHitBegin's combo flag, weapons task 8 fix 1) whose attacker is the victim's current duel opponent per the
--     server table (sbox_playershurtplayers 0 cannot block a duel); otherwise returns nothing (no override).
--   KH2Sora.DuelHitBegin(atk, victim, inflictor, combo) / KH2Sora.DuelHitEnd(victim): sv_combat.lua brackets TakeDamageInfo
--     with these for player victims. Begin records the in-progress hit (KH2Sora.DuelHitNow) and, for a duel hit,
--     victim.kh2sora_duel_lastatk = { atk = attacker, t = CurTime(), lethal = false }; End sets lethal = victim dead.
--   KH2Sora.DuelKiller(victim) -> atk | nil   for PlayerDeath / DoPlayerDeath (Task 3's win message): the opponent whose
--     Keyblade hit is being applied right now (GMod runs the death inside TakeDamageInfo), or whose last duel hit was
--     lethal at this CurTime. nil = "The duel ended".
KH2Sora = KH2Sora or {}

local Duel = include("kh2sora/core/duel.lua")
assert(Duel, "kh2sora: core/duel.lua did not load")

local cvDuel = GetConVar("kh2sora_feature_duel")
local cvCombat = GetConVar("kh2sora_feature_combat")

local st = SERVER and Duel.new() or nil

function KH2Sora.DuelOn()
	return (cvDuel and cvDuel:GetBool() and cvCombat and cvCombat:GetBool()) and true or false
end

function KH2Sora.DuelTable() return st end

function KH2Sora.DuelOpp(ply)
	if not IsValid(ply) then return nil end
	local o
	if SERVER then
		o = Duel.opponent(st, ply)
	else
		o = ply:GetNW2Entity("kh2sora_duel_opp", NULL)
	end
	if IsValid(o) then return o end
	return nil
end

function KH2Sora.InBossFight(ply)
	if not IsValid(ply) then return false end
	return ply:GetNW2Float("kh2sora_introt", 0) ~= 0 or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(ply) > 0
		or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(ply) ~= nil
end

function KH2Sora.BossFriends(a, b)
	return a ~= b and KH2Sora.InBossFight(a) and KH2Sora.InBossFight(b)
end

function KH2Sora.DuelCanHit(a, b)
	if not KH2Sora.DuelOn() then return false end
	if not IsValid(a) or not IsValid(b) or a == b or not a:IsPlayer() or not b:IsPlayer() then return false end
	if not KH2Sora.IsSora(a) or not KH2Sora.IsSora(b) then return false end -- duels are Sora only (task 3)
	if SERVER then return Duel.can_hit(st, a, b, false) and true or false end
	return KH2Sora.DuelOpp(a) == b
end

if not SERVER then return end

-- the Keyblade hit sv_combat.lua is applying right now (nil outside its TakeDamageInfo)
KH2Sora.DuelHitNow = nil

function KH2Sora.DuelHitBegin(atk, victim, inflictor, combo)
	KH2Sora.DuelHitNow = { atk = atk, victim = victim, inf = inflictor, combo = combo == true }
	if KH2Sora.DuelCanHit(atk, victim) then
		victim.kh2sora_duel_lastatk = { atk = atk, t = CurTime(), lethal = false }
	end
end

function KH2Sora.DuelHitEnd(victim)
	local cur = KH2Sora.DuelHitNow
	KH2Sora.DuelHitNow = nil
	local la = IsValid(victim) and victim.kh2sora_duel_lastatk
	if cur and la and la.atk == cur.atk and la.t == CurTime() then
		la.lethal = not victim:Alive()
	end
end

local function isDuelHit(victim, attacker)
	return Duel.combo_hit(KH2Sora.DuelHitNow, victim, attacker, KH2Sora.DuelCanHit(attacker, victim))
end

function KH2Sora.DuelKiller(victim)
	local cur = KH2Sora.DuelHitNow
	if cur and isDuelHit(victim, cur.atk) then return cur.atk end
	local la = IsValid(victim) and victim.kh2sora_duel_lastatk
	if la and la.lethal and la.t == CurTime() and IsValid(la.atk) then return la.atk end
	return nil
end

hook.Add("PlayerShouldTakeDamage", "kh2sora_duel", function(ply, attacker)
	if isDuelHit(ply, attacker) then return true end
end)
