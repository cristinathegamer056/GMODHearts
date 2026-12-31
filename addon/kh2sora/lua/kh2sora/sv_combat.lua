-- Sora's Keyblade hits, server side (phase 3 task 9). Off (no hook does any work, no log) unless
-- kh2sora_feature_combat 1. Pure parts: core/blade.lua (sweep), core/damage.lua, core/react.lua, core/strike.lua.
--
-- Flow:
--   sh_move.lua's Move (shared, predicted) calls KH2Sora.CombatStep(ply, before, after) on the SERVER after every Loco step
--   that ends in a swing (attack enabled: feature on, Keyblade out, combo data). Records pile up per player
--   (ply.kh2sora_steps) and the FinishMove hook below (same user command, after Move) takes them:
--     Strike.step_range -> the step's blade GFR (f0 + 1 .. f1); Blade.step at the step's end position / body yaw (KH cm)
--     -> spheres, converted to GMod units (core/movemath.lua + core/units.lua); ply:LagCompensation(true); one
--     ents.FindInSphere around them all (Strike.enclose + HIT_MARGIN); per candidate Blade.sphere_box against its world
--     AABB (WorldSpaceAABB) and Blade hits h:first(EntIndex, swing, window index); ply:LagCompensation(false)
--     (the sweep runs under pcall: LagCompensation(false) always runs, an error logs "kh2sora: combat: ERROR sweep failed")
--     Then each hit: DamageInfo (attacker ply, inflictor the Keyblade, DMG_CLUB, amount Strike.damage = Damage.to_gmod(KH2
--     damage, kh2sora_hp_scale), force from the reaction (GUESS; props: zero, sv_react's AddVelocity is their push), position = the sphere's centre), TakeDamageInfo,
--     the reaction (sv_react.lua: KH2Sora.ReactStart), KS_connected = true when the hit belongs to the swing now playing.
--   NPCs / NextBots get SetLagCompensated(true) when a sweep first sees them (PUBLIC wiki Entity:SetLagCompensated).
--   Who is hit: React.kind (players only with kh2sora_pvp 1 or the duel opponent, sh_duel.lua, re-checked at apply
--   time: KH2Sora.CanHitPlayer); is_self = Sora himself and anything he owns (his Keyblade
--   and other weapons), so he never hits his own blade. Dead NPCs / NextBots / players are skipped (KH2Sora.IsDead,
--   sh_target.lua), also one an earlier hit of the same command killed.
--   atkp row = gen/combat.lua atkp[window atkp] (KH2Sora.CombatGen, loaded once by sh_move.lua); a missing row falls back
--   to the window's own baked power with react 0.
-- Weapons task 8 (melee, kh2sora_feature_weapons 1): with a combo melee weapon out (KH2Sora.ComboWeapon, kind "melee")
--   the same sweep runs with Blade.step's scale = WK.sphere_scale(WK.length(class, the world model's longest OBB extent))
--   (G6, GUESS); each hit deals the weapon's own damage (WK.melee_damage: crowbar 10
--   DMG_CLUB, stunstick 40 DMG_SHOCK, fists random in HitDamage, SWEP Primary.Damage; G7: one full damage per KH2 window;
--   the KH2 damage is still computed and logged as kh2=), damage type from the weapon, inflictor = the weapon; the KH2
--   reaction (push / blow) is unchanged. Sounds (WK.sounds): the swing sound at the swing start (EmitSound on the weapon),
--   the hit sound per hit (on the target). The Keyblade path is unchanged (scale 1, its KH2 damage, DMG_CLUB, no sounds).
-- Module data (GMod include() returns a NEW table per call): Blade's data is set here, on this file's own include, and
--   that instance is the only one that sweeps; it is published as KH2Sora.Blade for later glue. Damage / React / Strike
--   hold no data (Params is a static table).
-- HP (spec 9, same scale both ways): KH2Sora.ApplySoraHp(ply, on): on become / respawn as Sora while
--   kh2sora_feature_combat is 1, max HP = HP = soraHp (20, DATA) x kh2sora_hp_scale x kh2sora_hp_max / 100; become 0: back to the maximum he had before
--   (ply.kh2sora_plainmax) when we had set ours (whatever the feature is by then). In the middle of a life both keep his share of health, and a boss fight's maximum is the fight's.
-- Log (kh2sora_debug_combat 1):
--   kh2sora: SWING %s d74=%d d75=%d wep=%s len=%.1f k=%.3f   per swing start (motion name, combo counters after the
--       press, the weapon class, its length (u) and the sphere scale: 33.5 / 1.000 for the Keyblade)
--   kh2sora: HIT swing=%d win=%d atkp=%d ent=%s kh2=%d gmod=%.1f react=%s wep=%s (a boss: kh2=boss gmod=boss, his numbers are the BOSS hit line)
--       react = push | blow | none (class 0 / 2: damage only) | killed (the hit killed it: GMod's death, the force)
--   sv_react.lua adds kh2sora: REACT end ... per finished push / blow drive.
--   drive task 7: in a form the HIT line ends with " hand=<key>_r|<key>_l" (valor_r / valor_l).
--   master task 6: a body hit (core/blade.lua body window: D334's spin) ends with " body=1".
--   kh2sora: HIT swing=%d win=%d atkp=%d ent=%s blocked=window|reflect|invuln wep=%s   (guard task 4) the target Sora's
--       Guard blocked it (sv_hurt.lua decides; KH2Sora.GuardCombo brackets the damage): no reaction, no hit SE
--   aircombo2 task 4 (kh2sora_feature_airfinish 1 only): both HIT lines end with " sub=%d n=%d g=%d" (SubId used, hits this
--       key had already landed on the target, the swing GFR of the hit); feature 0: unchanged.
-- A hit the target Sora's i-frames refuse (roll, the Guard's 80 frames after a block; iframehit): as KH2 (EXE for the
--   attacker, EXE for the victim, EXE for the spark) it still connects: combo bit, Drive gauge, hit SE; but no damage,
--   no reaction on him and no hit spark. The HIT line says react=refused.
--   magic task 8: a spell's HIT lines end with " spell=<kind>" (wep=spell, win=0, sub = the atkp SubId): KH2Sora.SpellHit below.
-- KH2 repeat hits (aircombo2 task 4, kh2sora_feature_airfinish 1; feature 0 keeps hitsStart / h:first exactly):
--   ply.kh2sora_serial += 1 at every swing start (never reset, unlike the swing number a Loco reset restarts); the swing ->
--   serial map keeps the current and the previous swing (as hitsStart). Blade.step gets g6 = true (group-6 spheres). Per
--   candidate entity and window the touching spheres are tried in g order; the first g core/rehit.lua allows lands (one per
--   window per step): key = Rehit.key(UserID, serial, window index), book = ent.kh2sora_rehit (made on first use, server only),
--   row = Rehit.row(atkp row, n) (SubId min(n, last)), Rehit.land with that row's Interval. applyHit uses h.row (damage,
--   reaction, hit SE). A landed hit counts in the book even when apply drops it later (dead / pvp / Guard block: GUESS).
-- Ground abilities stage A (abilities_a task 4, kh2sora_feature_abilities_a 1 = ga, read once per command): Blade.step gets
--   ga (Power-0 windows skipped, Keyblade group 5 spheres) and g6 = af or ga (Flash Step's atkp 1897 is group 6). ga 0 = main.
-- Drive Forms (drive task 7, kh2sora_feature_drive 1): a step record in a form (after.form ~= 0, sh_move.lua) sweeps both
--   of the form's blades: Blade.step(..., hand) with hand { key = "valor_r", sph = gen/kbreach.lua["00"] } (the main slot's
--   Kingdom Key) and { key = "valor_l", sph = gen/kbreach.lua[kh2sora_valor_keyblade] } (Blade.fit_hands)
--   (DATA forms/valor_hits_r.bin / _l.bin via gen/valor_blade.lua; DATA W_EX010_<set>.mdlx type-6 rows). The one-hit /
--   repeat-hit window index of a sphere is Blade.hand_wi(index, hand) (+100 for the left blade, R11), so each blade hits
--   once per window. Its atkp row comes from the form's gen data (KH2Sora.FormGen[form], else gen/combat.lua). No
--   gen/valor_blade.lua: the base blade sweeps (one log line "combat: no valor blade data"). Each landed hit (not blocked)
--   on a living target (Drive.fills(kind): npc / nextbot / player / sora; fix 1: never a prop) -> KH2Sora.DriveHit(ply, row.drive, atkp) (sv_drive.lua: the gauge, in a form its time; DATA atkp DriveDrain). Feature 0 = main exactly.
-- Support abilities stage A (support_a task 4, kh2sora_feature_support 1; core/support.lua), on the Keyblade's KH2 damage only
--   (a GMod melee weapon keeps its own): Combo Boost / Air Combo Boost from the attacker's set (KH2Sora.AbilSet), the hit
--   row's `boost` byte and the combo count of the step that landed (finishers only: DATA); Defender from a victim Sora's set
--   and health (Sora-vs-Sora hits). Logs, hits that were not blocked:
--   kh2sora: SUPPORT boost swing=%s d74=%d pct=%d in=%d out=%d   (KH2 damage)
--   kh2sora: SUPPORT defender ply=%d hp=%d def=%d   (the victim's UserID, health, his Def with Defender)
-- Ground abilities stage B (abilities_b task 6, kh2sora_feature_abilities_b 1 = ab, read once per command): the hit shapes on Sora
--   himself (core/bodyvol.lua: Explosion, Vicinity Break; base Sora only, gen/bodyvol.lua is his mset's) join the sweep as sw.body,
--   apart from the Keyblade's spheres. They always land through core/rehit.lua, whatever airfinish is (Explosion: 911 every
--   8 GFR, then 912), under their own window numbers 201.. in the same serials. Their two swings (Abil.B_MOTIONS) also get stage
--   A's ga, so Vicinity Break's Power-0 Keyblade window never hits; no other swing changes. A melee weapon's swing deals its own damage
--   per landed body hit, the shape is not scaled (GUESS). Logs: a body hit's HIT line has " sub= n= g=" and ends " bvol=%d" (the
--   shape group); once, at the first swing with the feature on:
--   kh2sora: BVOL cost sweep=%.2f hits=%.2f ms n=%d   one command with a body shape: the sweep; its hits (their log lines included)
--   kh2sora: BVOL data motions=%s groups=%s tracks=%d | BVOL no data (gen/bodyvol.lua missing: Build-KH2 + Convert-Sora)
-- Stage C (kh2sora_feature_abilities_c 1 = ac; base Sora's six swings Abil.C_MOTIONS only, cs below): the same body path (Finishing Leap,
--   Counterguard, Magnet Burst: its Power-0 pull lands with no damage and is a catch while GFR 16..56), stage A's ga, and the repeat
--   hits whatever airfinish is (Retaliating Slash). Of the sword's windows only group 2 counts: the rest are the body's, listed twice.
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Blade = need("kh2sora/core/blade.lua")
local React = need("kh2sora/core/react.lua")
local Strike = need("kh2sora/core/strike.lua")
local Damage = need("kh2sora/core/damage.lua")
local Units = need("kh2sora/core/units.lua")
local Actor = need("kh2sora/core/actor.lua")
local Params = need("kh2sora/core/params.lua")
local M = need("kh2sora/core/movemath.lua")
local WK = need("kh2sora/core/weaponkind.lua")
local Rehit = need("kh2sora/core/rehit.lua") -- aircombo2 task 4
local Drive = need("kh2sora/core/drive.lua") -- drive task 7 fix 1: Drive.fills
local Support = need("kh2sora/core/support.lua") -- support_a task 4
local Abil = need("kh2sora/core/abil.lua")
local BodyVol = need("kh2sora/core/bodyvol.lua") -- abilities_b task 6
local MobGuard = need("kh2sora/core/mobguard.lua") -- an enemy's own guard (Large Body's belly)
local BossBody = need("kh2sora/core/bossbody.lua") -- bossodd work: where a boss is hit

-- the blade data (gen/blade.lua, KH2-derived build output, git-ignored): may be absent -> no hits
-- (release task 1: read through KH2Sora.GenLoad, sh_gen.lua; on the server that is its own file, as before)
-- gen/hitlines.lua (D-HIT-1): the GFR whose hit line follows KH2's own pose. This file's only: they differ between a PC and a PS2 disc
-- build, so a client never sees or compares them, and the wall rebound (sh_move.lua, both realms) keeps blade.lua's. Absent = those.
local hitLines = KH2Sora.GenLoad:read("kh2sora/gen/hitlines.lua") or {}
local hitLaid = 0
do
	local tbl = KH2Sora.GenLoad:read("kh2sora/gen/blade.lua", { shared = true })
	if tbl then
		hitLaid = Blade.lay(tbl, hitLines.sora)
		Blade.make_up(tbl, Params.slashMakeUp.value)
		Blade.set_data(tbl)
		KH2Sora.BladeData = true
		KH2Sora.DriveinMag, KH2Sora.DriveinParry = tbl.drivein and tbl.drivein.mag, tbl.drivein and tbl.drivein.parry -- formroot
	else
		KH2Sora.BladeData = false
	end
end
KH2Sora.Blade = Blade -- the one instance with the data
-- abilities_b task 6: the body volumes (gen/bodyvol.lua, server only: never sent); absent = no body hits
local bvLine = "BVOL no data (gen/bodyvol.lua missing: Build-KH2 + Convert-Sora)"
do
	local t = KH2Sora.GenLoad:read("kh2sora/gen/bodyvol.lua", { shared = true })
	BodyVol.set_data(t, KH2Sora.CombatGen and KH2Sora.CombatGen.atkp)
	if t then
		local function keys(o)
			local k = {}
			for n in pairs(o or {}) do k[#k + 1] = tostring(n) end
			table.sort(k)
			return table.concat(k, ","), #k
		end
		bvLine = string.format("BVOL data motions=%s groups=%s tracks=%d", (keys(t.motion)), (keys(t.shape)), select(2, keys(t.track)))
	end
end

-- drive task 7 / master task 1: each form row's blades (gen/<key>_blade.lua r / l -> hand keys <key>_r / <key>_l; a
-- one-hand form (Forms.hands 1) sweeps r only; the l sphere set follows kbCvar when the row has one) and the Keyblades' reach rows (KH2-derived build output, git-ignored: may
-- be absent)
local Forms = include("kh2sora/core/forms.lua")
local formHands, kbReach = {}, nil -- formHands[id] = { r = hand, l = hand | nil, kb = ConVar | nil }
local HAND_OF = {}
-- anti task 6: body volumes of a form whose hits are on its body (DEFS bodyHits; gen/<key>_bodyvol.lua, server only: never sent), under its
-- key in core/bodyvol.lua. KH2Sora.BodyVolData[id] = true: sv_anti.lua refuses the roll without it. (abilities_b work adds base Sora's.)
KH2Sora.BodyVol = BodyVol -- the one instance, loaded above (abilities_b): a second need() would be an empty module in GMod
KH2Sora.BodyVolData = {}
for id, d in pairs(Forms.DEFS) do
	if d.bodyHits then
		local t = KH2Sora.GenLoad:read(d.bodyHits, { shared = true })
		local fg = KH2Sora.FormGen and KH2Sora.FormGen[id]
		BodyVol.set_data(t, fg and fg.atkp, d.key)
		KH2Sora.BodyVolData[id] = t ~= nil and fg ~= nil
	end
end
do
	local function gen(rel) return (KH2Sora.GenLoad:read(rel, { shared = true })) end
	for id, d in pairs(Forms.DEFS) do
		local fb = gen("kh2sora/gen/" .. d.key .. "_blade.lua")
		local two = Forms.hands(id) == 2
		if fb and type(fb.r) == "table" and (not two or type(fb.l) == "table") then
			local h = { r = { key = d.key .. "_r" }, kb = d.kbCvar and GetConVar(d.kbCvar) or nil }
			hitLaid = hitLaid + Blade.lay(fb.r, hitLines[h.r.key])
			Blade.set_data(fb.r, h.r.key)
			HAND_OF[h.r.key] = h.r
			if two then
				h.l = { key = d.key .. "_l" }
				hitLaid = hitLaid + Blade.lay(fb.l, hitLines[h.l.key])
				Blade.set_data(fb.l, h.l.key)
				HAND_OF[h.l.key] = h.l
			end
			formHands[id] = h
		end
	end
	kbReach = gen("kh2sora/gen/kbreach.lua")
end
KH2Sora.Log("HITLINES gfr=%d%s", hitLaid, hitLaid == 0 and " (no gen/hitlines.lua: the plain lines, run the Convert again)" or "")
-- keyblades task 7 (kh2sora_feature_keyblades 1): what a swing hits with, read once at its start, so a pick in the middle of a
-- swing changes the next one: ply.kh2sora_kbswing[swing] = { set, attack (his Keyblades' sum), reach (the held set's spheres |
-- nil = Params), slot }. nil with the feature off.
local function kbSnap(ply, form)
	if not (KH2Sora.KbOn and KH2Sora.KbOn()) then return nil end
	local set = KH2Sora.HeldKeyblade(ply)
	local slot = KH2Sora.HeldSlot(ply, form or 0)
	local row = Forms.kb_row(set)
	return { set = set, slot = slot, reach = kbReach and kbReach[set] or nil,
		mag = KH2Sora.HeldRow and KH2Sora.HeldRow(ply).mag or nil, -- a row with stat 1 (Wisdom's bullets)
		attack = Forms.attack(form, slot, row and row.str or nil, true) }
end
local function kbStart(ply, swing, form)
	local old, prev = ply.kh2sora_kbswing, ply.kh2sora_kbswinglast
	local snap = kbSnap(ply, form)
	if not snap and not old then return end
	ply.kh2sora_kbswing = snap and { [swing] = snap } or nil
	if snap and old and prev and prev ~= swing then ply.kh2sora_kbswing[prev] = old[prev] end
	ply.kh2sora_kbswinglast = swing
end
local function kbFor(ply, swing, form)
	local t = ply.kh2sora_kbswing
	if not (KH2Sora.KbOn and KH2Sora.KbOn()) then return nil end
	if not t or not t[swing] then -- a swing that started while the feature was 0
		kbStart(ply, swing, form)
		t = ply.kh2sora_kbswing
	end
	return t and t[swing] or nil
end

local formBladeWarned = {}
-- the hands a step record sweeps: nil = the base blade (main). kb = the swing's kbSnap | nil
local function handsFor(form, kb)
	if not form or form == 0 then return kb and kb.reach and { { sph = kb.reach } } or nil end
	local h = formHands[form]
	local d = Forms.DEFS[form]
	if d and (d.bodyHits or not h and d.shoots) then return {} end -- wisdom task 8: his Keyblade hits nothing (DATA); anti task 6: no Keyblade
	if not h then
		if not formBladeWarned[form] then
			formBladeWarned[form] = true
			local key = Forms.name(form) or tostring(form)
			KH2Sora.Log("combat: no %s blade data (gen/%s_blade.lua missing): the base blade hits", key, key)
		end
		return nil
	end
	if kb then
		Blade.fit_hands(h.r, h.l, kbReach, kb.slot or "00", kb.set)
	else
		Blade.fit_hands(h.r, h.l, kbReach, string.lower(h.kb and h.kb:GetString() or ""))
	end
	return { h.r, h.l } -- one hand: h.l nil
end
-- abila review I1: the form's hands for sv_hurt.lua's deflect lookup (nil = base Sora's rows)
KH2Sora.CombatHands = handsFor
-- the one-hit / repeat-hit window index of a sphere (R11: + 100 for the left blade)
local function handWi(s)
	return Blade.hand_wi(s.win.index, s.hand and HAND_OF[s.hand] or nil)
end

-- how many attacks a sphere's window is for this target (Rehit.twins), and the key of each. A hit player is safe from another attack for 30 GFR
-- (EXE), so for him it is one; so it is for GMod's own things, a loose prop and a swung GMod weapon
local ONCE = { player = true, sora = true, prop = true }
local function copies(s, kind, wsw)
	return (ONCE[kind] or wsw.melee) and 1 or Rehit.copies(s.win, s.f or s.g)
end
local function copyKey(wi, c) return c == 2 and wi .. "+2" or wi end

local cvCombat = GetConVar("kh2sora_feature_combat")
local cvPvp = GetConVar("kh2sora_pvp")
local cvAirFinish = GetConVar("kh2sora_feature_airfinish") -- aircombo2 task 4: KH2 repeat hits, group 6
local cvScale = GetConVar("kh2sora_hp_scale")
local cvDebug = CreateConVar("kh2sora_debug_combat", "0", FCVAR_NONE,
	"1 = log Sora's swings and Keyblade hits (kh2sora: SWING / HIT / REACT)", 0, 1)

local KEYBLADE = "weapon_kh2_keyblade"
local SWING_MODES = { attack = true, airattack = true, limit = true, airlimit = true, trinity = true } -- limit task 9
local LIMIT = 3 -- Forms.ID.limit
local C_KEY_GROUP = 2 -- abilities_c: the one Keyblade sphere group of stage C's swings (DATA P_EX100.mset / W_EX010.mdlx)
local HIT_MARGIN = 16 -- u added to the query sphere (FindInSphere's own bounds test is not documented: GUESS)
local FORCE_MASS = 75 -- damage force = the reaction's first-step speed (u/s) x this (GUESS: a ragdoll-sized mass)
local FORCE_MIN = 3000 -- damage force of a hit with no push / blow (class 0 / 2), along the hit (GUESS)
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND
local bladeWarned = false

local function on() return cvCombat and cvCombat:GetBool() end
local function afOn() return (cvAirFinish and cvAirFinish:GetBool()) and true or false end
local cvAbilA = GetConVar("kh2sora_feature_abilities_a") -- abilities_a task 4: group 5, Power-0 windows skipped
local function abilOn() return (cvAbilA and cvAbilA:GetBool()) and true or false end
local cvAbilB = GetConVar("kh2sora_feature_abilities_b") -- abilities_b task 6
local function abilBOn() return (cvAbilB and cvAbilB:GetBool()) and true or false end
local cvAbilC = GetConVar("kh2sora_feature_abilities_c")
local function abilCOn() return (cvAbilC and cvAbilC:GetBool()) and true or false end
local function debug() return cvDebug:GetBool() end
local cvSupport = GetConVar("kh2sora_feature_support") -- support_a task 4
local cvAirCombo = GetConVar("kh2sora_feature_aircombo")
-- Strike.damage's sup table for one Keyblade hit; nil = the feature is off or the hit is not the Keyblade's
local function supportOf(ply, h)
	if h.sw.melee or not (cvSupport and cvSupport:GetBool()) then return nil end
	local sup = { d74 = h.d74, lim = Support.attack_limits(KH2Sora.AbilSet(ply), h.form, cvAirCombo and cvAirCombo:GetBool()) }
	if h.kind == "sora" then
		sup.defUp = Abil.limits(KH2Sora.OwnAbils(h.ent)).defUp -- (none in Anti Form)
		sup.hp, sup.max = h.ent:Health(), h.ent:GetMaxHealth()
	end
	return sup
end

-- ---------------------------------------------------------------- HP (spec 9)
local cvHpMax = GetConVar("kh2sora_hp_max")
local function soraMax() return Damage.sora_max(Params.soraHp.value, cvHpMax and cvHpMax:GetFloat() or 100, cvScale and cvScale:GetFloat() or 1) end
-- the host's slider (user 2026-12-16): every Sora at once, each keeps his share of health (no free heal in a fight)
cvars.AddChangeCallback("kh2sora_hp_max", function()
	local max = soraMax()
	for _, p in ipairs(player.GetAll()) do
		local old = p:GetMaxHealth()
		if p.kh2sora_hp and p:Alive() and old ~= max and not p.kh2sora_bosshp then -- a boss fighter: his level's max (sv_boss.lua A1)
			local hp = Damage.keep_share(p:Health(), old, max)
			p:SetMaxHealth(max)
			p:SetHealth(hp)
			KH2Sora.Log("HP max ply=%d hp=%d/%d", p:EntIndex(), hp, max)
		end
	end
end, "kh2sora_combat_hp")

-- his health after his maximum became `max`: the same share of it (off and on again would heal him otherwise)
local function share(ply, max)
	local hp = math.min(max, Damage.keep_share(ply:Health(), ply:GetMaxHealth(), max))
	ply:SetMaxHealth(max)
	ply:SetHealth(hp)
end
-- the server's own maximum of a player who has none of ours: before Sora's, and before a fight's (sv_boss.lua hpApply)
function KH2Sora.KeepPlainMax(ply)
	if not ply.kh2sora_bosshp then ply.kh2sora_plainmax = ply:GetMaxHealth() end
end
-- keep: he becomes Sora in the middle of a life; else (a new life, the host's switches) his health is full
function KH2Sora.ApplySoraHp(ply, become, keep)
	if not IsValid(ply) then return end
	if become then
		if not on() then return end
		local had, inFight = ply.kh2sora_hp, keep and ply.kh2sora_bosshp
		ply.kh2sora_hp = true
		if inFight then return end -- the fight's own maximum: sv_boss.lua puts his back
		if not had then KH2Sora.KeepPlainMax(ply) end
		local hp = soraMax()
		if keep then share(ply, hp) return end
		ply:SetMaxHealth(hp)
		ply:SetHealth(hp)
	elseif ply.kh2sora_hp then
		ply.kh2sora_hp = nil
		if not ply.kh2sora_bosshp then share(ply, ply.kh2sora_plainmax or 100) end
	end
end
-- a new life begins (sh_player_class.lua, before the game mode's own spawn code): the server's maximum again, and what the spawn makes of it is kept anew
function KH2Sora.SoraHpEnd(ply)
	if not ply.kh2sora_hp then return end
	ply.kh2sora_hp = nil
	ply:SetMaxHealth(ply.kh2sora_plainmax or 100)
end

-- ---------------------------------------------------------------- step records (from sh_move.lua)
function KH2Sora.CombatStep(ply, before, after)
	if not on() then return end
	local t = ply.kh2sora_steps
	if not t then
		t = {}
		ply.kh2sora_steps = t
	end
	t[#t + 1] = { before = before, after = after }
end

-- formroot (kh2sora_feature_formroot 1, sh_move.lua): the drive-in's own hit: one step of A120 with gen/blade.lua `drivein` (its body
-- window, DATA atkp 125) through the swings' path below: lag compensation, pvp / duel / friends, one hit per target. HIT lines: wep=drivein
local BLAST_SW = { wep = NULL, class = "drivein", melee = false, len = 0, k = 1 }
local BLAST_SWING = 100000 -- + the Drive's number: never a swing's own
function KH2Sora.DriveBlast(ply, s, pos)
	local was = ply.kh2sora_driveblast
	local now = { atk = "drivein", swing = BLAST_SWING + (s.drive_done or 0), gfr = s.gfr, yaw = s.yaw, pos = pos, form = 0, blast = true }
	ply.kh2sora_driveblast = now
	KH2Sora.CombatStep(ply, was and was.gfr < now.gfr and was or nil, now)
end

-- s of server time; not CurTime(): in FinishMove that is the player's own command time
local function serverTime() return engine.TickCount() * engine.TickInterval() end

-- master review I2: is the attack window (swing number, its end: Blade win.over) of ply still open? KH2: the attack object exists.
-- Not longer than the window itself when his commands stop arriving (round 3 F1; React.attack_open).
-- A cut swing (another motion, landing, a hit, Revert) is another mode or another swing number.
function KH2Sora.AttackLive(ply, swing, stop)
	if not IsValid(ply) or not ply:Alive() or not on() or not KH2Sora.IsSora(ply) or not ply.GetKS_swing then return false end
	local mode = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode())
	if not SWING_MODES[mode] or ply:GetKS_swing() ~= swing then return false end
	return React.attack_open(ply.kh2sora_atknow, swing, stop, serverTime())
end

local function vec(t) return Vector(t.x, t.y, t.z) end

-- KH sphere (KH cm, KH axes) -> {c = Vector (u), r (u), win, g}
local function toGmod(s)
	local gx, gy, gz = M.to_gmod(s.c)
	return { c = Vector(gx, gy, gz), r = Units.khcm_to_u(s.r), h = s.h and Units.khcm_to_u(s.h), win = s.win, g = s.g, hand = s.hand }
end

-- a body shape -> GMod units; kept apart from the Keyblade's spheres
local function bodyToGmod(s)
	local gx, gy, gz = M.to_gmod(s.c)
	return { kind = s.kind, c = Vector(gx, gy, gz), r = Units.khcm_to_u(s.r), h = Units.khcm_to_u(s.h), win = s.win, wi = s.wi,
		group = s.group, g = s.g }
end

local LIVING = { npc = true, nextbot = true, player = true, sora = true }

-- duel plan task 2 (Review Focus 3): a player is hit only with kh2sora_pvp 1 or while he is my duel opponent, asked
-- again at apply time (a duel may end between the sweep and the damage)
local function pvp(ply, ent) -- (never among the fighters of one boss: D-BOSS-93)
	return cvPvp and cvPvp:GetBool() and not (KH2Sora.BossFriends and KH2Sora.BossFriends(ply, ent)) or false
end
function KH2Sora.CanHitPlayer(ply, ent)
	return pvp(ply, ent) or KH2Sora.DuelCanHit(ply, ent)
end

local function kindOf(ply, ent)
	if ent.kh2sora_orb then return KH2Sora.OrbFor(ply, ent) and "orb" or nil end -- (sh_target.lua)
	if ent == ply or ent:GetOwner() == ply or ent:GetParent() == ply then return nil end
	if ent.kh2sora_boss and KH2Sora.BossAway and KH2Sora.BossAway(ent) then return nil end -- out of reach: nothing is used up on him
	local phys = ent:GetMoveType() == MOVETYPE_VPHYSICS and IsValid(ent:GetPhysicsObject())
	local isPly = ent:IsPlayer()
	local kind = React.kind({
		is_npc = ent:IsNPC(), is_nextbot = ent:IsNextBot(), is_player = isPly,
		is_boss = ent.kh2sora_boss and KH2Sora.BossCanHit and KH2Sora.BossCanHit(ply, ent) or false, -- plan 2 Task 7 (sv_boss.lua: fighters only)
		is_sora = isPly and KH2Sora.IsSora(ent) or false, phys = phys, is_self = false, is_world = ent:IsWorld(),
		pvp = isPly and pvp(ply, ent),
		duel = isPly and KH2Sora.DuelCanHit(ply, ent) or false, -- duel plan task 2 (sh_duel.lua)
	})
	if not kind then return nil end
	if ent:IsNPC() and KH2Sora.IsFriendly(ply, ent) then return nil end -- s6: never a party member
	if LIVING[kind] and KH2Sora.IsDead(ent) then return nil end
	if ent:IsNPC() or ent:IsNextBot() then -- (a boss: never; seenBox puts him where the attacker saw him)
		if not ent.kh2sora_lc then
			ent.kh2sora_lc = true
			ent:SetLagCompensated(true)
		end
	end
	return kind
end

-- once per (entity, swing, window): one Blade hit log per swing number, a fresh one at every swing START (the counter
-- restarts at 1 after a Loco reset: tp, respawn, the engine moving him, so a number alone is not unique); the swing just
-- before is kept (a tick may still sweep its last step)
local function hitsStart(ply, swing)
	local old = ply.kh2sora_hits or {}
	local prev = ply.kh2sora_hitlast
	ply.kh2sora_bounced = nil
	ply.kh2sora_hits = { [swing] = Blade.hits_new() }
	if prev and prev ~= swing then ply.kh2sora_hits[prev] = old[prev] end
	ply.kh2sora_hitlast = swing
end

-- aircombo2 task 4: the swing's serial (never restarts); the map keeps the current and the previous swing
local function serialStart(ply, swing)
	ply.kh2sora_serial = (ply.kh2sora_serial or 0) + 1
	local old = ply.kh2sora_serials or {}
	local prev = ply.kh2sora_seriallast
	ply.kh2sora_serials = { [swing] = ply.kh2sora_serial }
	if prev and prev ~= swing then ply.kh2sora_serials[prev] = old[prev] end
	ply.kh2sora_seriallast = swing
end

local function serialFor(ply, swing)
	local t = ply.kh2sora_serials
	if not t then
		t = {}
		ply.kh2sora_serials = t
	end
	if not t[swing] then -- a swing that started while the feature was 0: give it a serial now
		ply.kh2sora_serial = (ply.kh2sora_serial or 0) + 1
		t[swing] = ply.kh2sora_serial
	end
	return t[swing]
end

local function hitsFor(ply, swing)
	local t = ply.kh2sora_hits
	if not t then
		t = {}
		ply.kh2sora_hits = t
	end
	if not t[swing] then t[swing] = Blade.hits_new() end
	return t[swing]
end

-- the weapon the swing uses: { wep, class, melee, len, k }. Keyblade (or anything else): scale 1, melee false.
-- Length = the world model's longest OBB extent, read once per model from a fresh unspawned prop_dynamic (the held
-- weapon's own bounds are not the model's: measured on g2, a bonemerged w_crowbar reports 42.2 u, a fresh entity
-- 34.9 u = cl_weapons.lua's ClientsideModel OBB); none / degenerate -> nil (WK.length falls back to the Keyblade's).
local lenCache = {} -- model path -> length (u), or false
local function modelLen(w)
	local mdl = w:GetModel() or ""
	local v = lenCache[mdl]
	if v == nil then
		v = false
		if mdl ~= "" and util.IsValidModel(mdl) then
			local e = ents.Create("prop_dynamic")
			if IsValid(e) then
				e:SetModel(mdl)
				local d = e:OBBMaxs() - e:OBBMins()
				e:Remove()
				local l = math.max(d.x, d.y, d.z)
				if l > 0.5 then v = l end -- GUESS: under 0.5 u = a degenerate OBB (no length)
				lenCache[mdl] = v
			end
		else
			lenCache[mdl] = v -- task-8 review minor 2: only a bad model is pinned, not a failed ents.Create
		end
	end
	return v or nil
end

local function swingWeapon(ply)
	local w = ply:GetActiveWeapon()
	local class = IsValid(w) and w:GetClass() or "none"
	if IsValid(w) and class ~= KEYBLADE and KH2Sora.WeaponKind and KH2Sora.WeaponKind(ply) == "melee" then
		local len = WK.length(class, modelLen(w))
		return { wep = w, class = class, melee = true, len = len, k = WK.sphere_scale(len) }
	end
	return { wep = w, class = class, melee = false, len = WK.KEYBLADE_LEN, k = 1 }
end

local function dmgType(t)
	if type(t) == "number" then return t end
	local v = type(t) == "string" and _G[t] or nil
	return type(v) == "number" and v or DMG_CLUB
end

local function atkRow(win, form)
	local gen = (form and form ~= 0 and KH2Sora.FormGen and KH2Sora.FormGen[form]) or KH2Sora.CombatGen -- drive task 7
	local row = gen and gen.atkp and gen.atkp[win.atkp]
	return row or { power = win.power or 0, react = 0, ks1 = 0, ks2 = 0 }
end

-- limit: DATA atkp HpDrain heals the attacker for every hit (EXE -> his vtable +0xE8 = EXE:
-- HP + n, at most the maximum). KH2 HP -> GMod HP as Cure's (sv_magic.lua). Only gen/limit_combat.lua's rows carry `drain`; living
-- targets only, as the gauge (GUESS), and not for a hit that a Guard blocked or his i-frames refused (no damage: GUESS-light)
local function drain(ply, n, atkp)
	local hp = ply:Health()
	if not ply:Alive() or hp <= 0 then return end
	local to = math.max(hp, math.min(ply:GetMaxHealth(), math.floor(hp + Damage.to_gmod(n, cvScale and cvScale:GetFloat() or 1) + 0.5)))
	if to == hp then return end
	ply:SetHealth(to)
	if debug() then KH2Sora.Log("DRAIN ply=%d atkp=%d add=%d hp=%d", ply:EntIndex(), atkp, to - hp, to) end
end

-- A Shadow Flare orb (entities/kh2sora_bossorb.lua): any attack of his sends it away, a spell, Magnet, a shot, a Limit's too. Its script only notes "I was hit", which KH2 tells it for every hit,
-- one without Power or against an element as well (EXE trigger 6; DATA B_EX360.bdx). No HP, no reaction, no gauge
local function orbHit(ply, h)
	if not (KH2Sora.BossOrbHit and KH2Sora.BossOrbHit(ply, h.ent)) then return "dropped" end
	if KH2Sora.SoundSrv and not h.spell and not h.shot and not h.far then KH2Sora.SoundSrv.hit(h.pos, h.row or atkRow(h.win, h.form), not h.sw.melee, ply, h.win.atkp, h.at) end
	if h.swing == ply:GetKS_swing() then ply:SetKS_connected(true) end
	if debug() then KH2Sora.Log("HIT orb swing=%s atkp=%s wep=%s", tostring(h.swing), tostring(h.win.atkp), h.sw.class) end
	return "hit"
end
local function applyHit(ply, h)
	if h.kind == "orb" then return orbHit(ply, h) end
	local ent, row = h.ent, h.row or atkRow(h.win, h.form)
	if h.sw == BLAST_SW then row = setmetatable({ stat = KH2Sora.DriveinMag }, { __index = row }) end -- formroot: Magic, not Strength
	local isPly = ent:IsPlayer()
	if isPly and not KH2Sora.CanHitPlayer(ply, ent) then
		if debug() then KH2Sora.Log("HIT dropped ent=%s (no pvp, not my duel opponent at apply time)", tostring(ent)) end
		return "dropped"
	end
	local isSora = h.kind == "sora"
	local sup = supportOf(ply, h) -- support_a task 4
	-- the form slot's Keyblade adds its Attack, for either hand (Forms.attack); keyblades task 7: h.kb = read at the swing's start. A spell:
	-- the held Keyblade's Magic at its cast (sv_magic.lua)
	local attack = h.kb and h.kb.attack
	if row.stat == 1 then
		attack = h.mag or h.kb and h.kb.mag -- DATA atkp CriticalAdjust 1 = Magic: a spell's at its cast, a bullet's at the shot (nil = the Kingdom Key's)
	elseif not attack then
		local fh2 = h.form and formHands[h.form]
		attack = Forms.attack(h.form, fh2 and fh2.kb and string.lower(fh2.kb:GetString()) or nil)
	end
	local scale = cvScale and cvScale:GetFloat() or 1
	-- KH2's order (EXE): the element Boost (magic 2 task 7), then Combo Boost (support_a task 4, inside Strike.damage)
	local mpBoost = KH2Sora.MpBoost
	local elem = mpBoost and function(k) return (mpBoost(ply, k, 0, row, scale)) end
	local boss = h.kind == "boss" -- his numbers are sv_boss.lua's own (kh2 below = the plain non-boss sum, no element Boost: one MPABIL line)
	if sup and not boss then sup.elem = elem end
	local mrow = KH2Sora.MpRow and KH2Sora.MpRow(ply, row) or row -- magic 2 task 6: Berserk Charge
	local kh2, gmod, supInfo = Strike.damage(mrow, isSora, scale, attack, sup)
	if not sup and mpBoost and not boss then kh2, gmod = mpBoost(ply, kh2, gmod, row, scale) end
	local plan = React.plan(row)
	-- the push / blow direction: Sora -> the target on the ground plane (KH2 pushes away from the attacker); on top of
	-- him: his facing
	local d = h.dir and Vector(h.dir.x, h.dir.y, 0) or ent:WorldSpaceCenter() - ply:GetPos() -- h.dir: a bullet flies
	d.z = 0
	if d:LengthSqr() < 1e-6 then
		local a = math.rad(M.gmod_yaw(h.yaw))
		d = Vector(math.cos(a), math.sin(a), 0)
	end
	d:Normalize()
	local fh, fv = Strike.first_speed(plan)
	local force
	if h.kind == "prop" then
		force = Vector(0, 0, 0) -- props: sv_react.lua's AddVelocity is their one push (a damage force would push them twice)
	elseif plan and plan.kind ~= "catch" then
		force = (d * Units.khcm_to_u(fh) + Vector(0, 0, Units.khcm_to_u(fv))) * GFR_S * FORCE_MASS
	else
		force = d * FORCE_MIN
	end
	local dmg = DamageInfo()
	dmg:SetAttacker(ply)
	local sw = h.sw
	if sw.melee and IsValid(sw.wep) then
		-- weapons task 8 (G7): the weapon's own damage per connecting window; kh2 stays the reference
		local amount, dtype = WK.melee_damage(sw.class, KH2Sora.WeaponInfo(sw.wep), math.random)
		gmod = amount
		dmg:SetInflictor(sw.wep)
		dmg:SetDamageType(dmgType(dtype))
	else
		local kb = ply:GetWeapon(KEYBLADE)
		dmg:SetInflictor(IsValid(kb) and kb or ply)
		dmg:SetDamageType(h.spell == "thunder" and DMG_SHOCK or (h.spell or h.shot) and DMG_GENERIC or DMG_CLUB)
	end
	dmg:SetDamage(gmod)
	dmg:SetDamageForce(force)
	dmg:SetDamagePosition(h.pos)
	local refused, immune, safe
	if isPly then
		-- sh_duel.lua: the consent hook (PlayerShouldTakeDamage) and the win message read the hit in progress; pcall so
		-- the bracket always closes
		KH2Sora.DuelHitBegin(ply, ent, dmg:GetInflictor(), true) -- a KH2 combo hit (Keyblade or melee weapon)
		-- guard task 4: sv_hurt.lua's Guard decides on this hit like any GMod damage; the bracket tells it the hit is a
		-- combo swing (a melee hit: it repels me) and brings back whether it was blocked
		-- magic = an attack of KH2's Type 1 (some swings, every spell, Wisdom's bullets, most of Limit): no Guard stops it (type1guard; EXE);
		-- a projectile (h.far) repels nobody, like a spell
		-- repel work: refself = what happens to me when it is blocked (Guard.clash; my own swings and body hits, no projectile or spell); met comes
		-- back true = it met his block
		local away = (h.spell or h.shot or h.far) and true or nil
		local combo = { ent = ent, spell = away, vol = h.vol, magic = Strike.pierces(row), refself = not away and row.refself or nil }
		KH2Sora.GuardCombo = combo
		local ok, err = pcall(ent.TakeDamageInfo, ent, dmg)
		KH2Sora.GuardCombo = nil
		KH2Sora.DuelHitEnd(ent)
		if not ok then KH2Sora.Log("combat: ERROR TakeDamageInfo failed: %s", tostring(err)) end
		refused = combo.refused
		if combo.blocked then
			-- blocked (no damage): no hit sound, no reaction on him. My swing connected if it met his attack (EXE sets
			-- +0x120 bit 25 first); his 80 invulnerable frames meet nothing
			if combo.met and h.swing == ply:GetKS_swing() then ply:SetKS_connected(true) end
			if debug() then
				KH2Sora.Log("HIT swing=%d win=%d atkp=%d ent=%s blocked=%s wep=%s%s%s", h.swing, h.win.index, h.win.atkp,
					tostring(ent), combo.blocked, sw.class, h.g and string.format(" sub=%d n=%d g=%d", h.sub, h.n, h.g) or "",
					h.spell and (" spell=" .. h.spell) or h.bvol and (" bvol=" .. h.bvol) or "")
			end
			return "blocked", combo.blocked
		end
	elseif boss then
		-- plan 2 Task 7: the boss fight's own numbers (sv_boss.lua: Sora level, the boss's Defense, group HP, karma); no
		-- GMod damage on the entity
		-- bossboost work: KH2 runs the same damage function for a boss (EXE), so his Berserk Charge (mrow.str_add) and
		-- the steps after the boss's resistance (element Boost, then Combo Boost: Strike.boosts) are this attacker's, on this hit
		local bits = row.boost
		local own = ent.kh2sora_mob and sw.melee and IsValid(sw.wep) and KH2Sora.MobHp(gmod) or nil -- (a crowbar on an ordinary enemy: its own damage, as a gun's; D-MOB-33)
		immune = KH2Sora.BossTakeHit(ent, ply, mrow, attack, kh2, function(k) return own or (Strike.boosts(k, bits, sup, elem)) end, h.ball, h.win.atkp)
		if immune == "safe" then immune, safe = nil, true end -- (range 27 of his motion: heard, but no Keyblade has a light for it, DATA W_EX010_*.a.us)
	else
		ent:TakeDamageInfo(dmg)
	end
	if sup and debug() then -- support_a task 4
		if supInfo.pct > 0 and not boss then -- a boss: the BOSS hit line's boost=
			KH2Sora.Log("SUPPORT boost swing=%s d74=%d pct=%d in=%d out=%d", tostring(h.atk), h.d74 or 0, supInfo.pct, supInfo.base, kh2)
		end
		if supInfo.def then KH2Sora.Log("SUPPORT defender ply=%d hp=%d def=%d", ent:UserID(), sup.hp, supInfo.def) end
	end
	-- drive task 7: the gauge (off: nothing); fix 1: living targets only (Drive.fills: no gauge from props / world)
	if KH2Sora.DriveHit and Drive.fills(h.kind) then KH2Sora.DriveHit(ply, row.drive or 0, h.win.atkp) end
	if h.form == LIMIT and not refused and (row.drain or 0) > 0 and Drive.fills(h.kind) then drain(ply, row.drain, h.win.atkp) end
	if sw.melee and sw.hit and IsValid(ent) then ent:EmitSound(sw.hit) end
	-- sound plan Task 6: the KH2 hit SE (atkp sound = se500 #n) at the hit point, Keyblade hits only (sv_sound.lua).
	-- fx final review I1: h.pos (main's spot) unless kh2sora_feature_fx 1, then the spark's contact point h.at (SndEvent.hit_pos)
	-- a boss immune to the hit: KH2 plays neither its SE (EXE) nor its spark (EXE: system.18 instead, not in our build)
	if safe then refused = true end -- (for this line only: no spark)
	if KH2Sora.SoundSrv and not h.spell and not h.shot and not immune then KH2Sora.SoundSrv.hit(h.pos, row, not sw.melee, ply, h.win.atkp, h.at, refused, h.atYaw, h.rel, h.ball, h.hand ~= nil and h.hand:sub(-2) == "_l", h.bvol ~= nil or h.win.r ~= nil, h.form) end
	if safe then refused = nil end
	local label
	if not IsValid(ent) then
		label = "killed"
	elseif refused then
		label = "refused"
	else
		-- master review I2: src = the attack a catch (class 5) belongs to: it holds him while that window is open
		label = KH2Sora.ReactStart(ply, ent, h.kind, plan, row, d, { swing = h.swing, stop = h.win.over or h.win.stop })
	end
	if h.swing == ply:GetKS_swing() then ply:SetKS_connected(true) end -- the combo gate's hit bit (Loco latches it)
	if debug() then
		KH2Sora.Log("HIT swing=%d win=%d atkp=%d ent=%s kh2=%s gmod=%s react=%s wep=%s%s%s%s%s", h.swing, h.win.index,
			h.win.atkp, tostring(ent), boss and "boss" or string.format("%d", kh2), boss and "boss" or string.format("%.1f", gmod), label, sw.class,
			h.g and string.format(" sub=%d n=%d g=%d", h.sub, h.n, h.g) or "",
			(h.bvol and (" bvol=" .. h.bvol) or "") .. (h.hand and (" hand=" .. h.hand) or h.spell and (" spell=" .. h.spell) or ""), -- drive task 7: a form's blade (<key>_r / <key>_l)
			(h.win.r and " body=1" or "") .. (h.motion and " src=motion m=" .. h.motion or ""),
			(h.kb and string.format(" kb=%s %s=%d", h.kb.set, row.stat == 1 and "mag" or "str",
				row.stat == 1 and Params.soraMag.value + (h.kb.mag or Params.keyMag.value) or Params.soraStr.value + h.kb.attack) or "")) -- keyblades task 7
	end
	return label == "killed" and label or "hit"
end

-- wisdom task 8: one bullet of sv_shots.lua landed. h = { ent, kind, row = the atkp 859 row, sub = 0 | 3 | 5 (SubId / 256), g = the bullet's age
-- (GFR), swing, pos, dir = its flight, yaw, form }: the swing's hit path with Sora's Magic (row.stat 1), its own push direction, no blade
-- hit sound / spark (atkp 859 has none: DATA sound -1; the burst is drawn by cl_shots.lua). HIT lines: wep=shot win=0 sub= g=
-- -> "hit" | "killed" | "blocked" | "dropped"
local SHOT_SW = { wep = NULL, class = "shot", melee = false }
function KH2Sora.ShotHit(ply, h)
	if not on() then return "dropped" end
	h.sw, h.win, h.shot, h.n = SHOT_SW, { index = 0, atkp = 859 }, true, 0
	-- the Keyblade he held when he shot (its swing's start; a bullet may outlive the two swings kept: then the one he holds now)
	local now = kbSnap(ply, h.form)
	h.kb = now and (ply.kh2sora_kbswing and ply.kh2sora_kbswing[h.swing] or now)
	return applyHit(ply, h)
end

-- final task 6: the spheres of one step of a motion that is no swing (Forms.DEFS motionHits), added to sweeps. A motion's start is a new attack
-- with its own serial; swing = -1 in its HIT lines (no combo gate), key = its entry in the hit logs
local function motionSweep(ply, r, af, sweeps, wsw)
	local a = r.after
	if not formHands[a.form] or not KH2Sora.AnimPick then return end
	local len, loop = KH2Sora.AnimPick.length(a.motion, a.form), KH2Sora.AnimPick.loop(a.motion, a.form)
	local m, started, runs = Strike.motion_range(ply.kh2sora_motion, r.before, a, len, loop)
	ply.kh2sora_motion = m
	if started then
		ply.kh2sora_motionn = (ply.kh2sora_motionn or 0) + 1
		m.key = "m" .. ply.kh2sora_motionn
		hitsStart(ply, m.key)
		if af then serialStart(ply, m.key) end
		kbStart(ply, m.key, a.form)
	end
	local kb = kbFor(ply, m.key, a.form) -- keyblades task 7: the Keyblades he held at the motion's start
	local hands = handsFor(a.form, kb)
	local kp = M.from_gmod(a.pos.x, a.pos.y, a.pos.z)
	local gs = {}
	for _, run in ipairs(runs) do
		for _, hd in ipairs(hands) do
			for _, s in ipairs(Blade.step(a.motion, run[1], run[2], kp, a.yaw, 1, af, hd, true)) do
				local q = toGmod(s)
				q.f, q.g = s.g, s.g + run[3]
				gs[#gs + 1] = q
			end
		end
	end
	if #gs > 0 then
		sweeps[#sweeps + 1] = { swing = -1, key = m.key, motion = a.motion, yaw = a.yaw, spheres = gs, body = {}, form = a.form, wsw = wsw, kb = kb }
	end
end

-- magic task 8: one spell hit (sv_magic.lua). h = { ent, kind (KH2Sora.HitKind), row (a gen/magic.lua atkp row), atkp, spell, swing, sub, n,
-- g, pos, at (Vectors), dir (unit, ground plane), vol = its volume { c (KH point), r, h } }. As a Keyblade hit: consent, damage (the row's stat: Magic), KH2 reaction, gauge,
-- the combo gate's hit bit for the cast it came from only. GUESS (GMod damage type): Thunder DMG_SHOCK, else DMG_GENERIC (DMG_BURN
-- is no KH2 hit for sv_hurt.lua). A Guard blocks no spell (sv_hurt.lua). No Keyblade hit sound / spark. -> "hit" | "killed" | "dropped", or "blocked", kind
KH2Sora.HitKind = kindOf
local SPELL_SW = { wep = NULL, class = "spell", melee = false, spell = true }
function KH2Sora.SpellHit(ply, h)
	if not on() then return "dropped" end
	h.sw, h.win = SPELL_SW, { index = 0, atkp = h.atkp }
	return applyHit(ply, h)
end

-- limit task 9: a hit of a Limit projectile (sv_limit.lua): the thrown Keyblade (atkp 1866 / 1867) or a Ragnarok shot (1862). h as SpellHit's
-- without row / spell; KH2's Type 1: no Guard stops it, the Aerial Recovery bubble does (vol = its volume). Damage type = the Keyblade's
local FAR_SW = { wep = NULL, class = "limit", melee = false }
function KH2Sora.LimitShotHit(ply, h)
	if not on() then return "dropped" end
	h.sw, h.win, h.form, h.far = FAR_SW, { index = 0, atkp = h.atkp }, LIMIT, true
	h.kb = kbFor(ply, h.swing, LIMIT) -- the Keyblade he held when the throw / ring began
	return applyHit(ply, h)
end

-- What he sees is what he hits (decided s9): every client draws another player's Sora at his newest places (sh_anim.lua DO.other, under
-- kh2sora_feature_draworigin), not cl_interp late as the engine, so LagCompensation rewinds a Sora too far. His box is moved from the rewound
-- place to where he stood at the tick of the attacker's command less SEEN_BACK, the client's own small delay.
local SEEN_BACK = 1  -- ticks
local SEEN_REACH = 120 -- u: the search reaches this much farther (0.15 s of a throw)
local SEEN_KEEP = 100 -- ticks kept; how far back counts: SEEN_SLACK
local SEEN_SLACK = 0.2 -- s more than his ping (a client names the tick itself: an older one gets the engine's own rewind), never over sv_maxunlag
local cvDOrg, cvDSm, cvUnlag = GetConVar("kh2sora_feature_draworigin"), GetConVar("kh2sora_feature_drawsmooth"), GetConVar("sv_maxunlag")
hook.Add("Tick", "kh2sora_seen", function()
	local tc = engine.TickCount()
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) then
			local h = p.kh2sora_seen or {}
			p.kh2sora_seen = h
			-- mode 0 = the engine moves him (water, a seat ..): drawn at the engine's place, so tested there too
			h[tc % SEEN_KEEP] = p:GetMode() ~= 0 and { tc = tc, pos = p:GetPos() } or nil
		end
	end
end)
-- -> mins, maxs, balls | nil   balls: a boss is hit on those (sv_boss.lua BossBalls), the box is round them then
local function seenBox(ply, ent)
	local mn, mx = ent:WorldSpaceAABB()
	if ent.kh2sora_orb then -- where he saw it, as the boss himself (sv_bossorb.lua)
		local c = KH2Sora.BossOrbSeen and not ply:IsBot() and ply:GetCurrentCommand()
		local d = c and KH2Sora.BossOrbSeen(ply, ent, c:TickCount()) or nil
		if d then return mn + d, mx + d end
		return mn, mx
	end
	if ent.kh2sora_boss and (KH2Sora.BossSeen or KH2Sora.BossBalls) then -- drawn from his own places too (core/bossclock.lua): the server's history of them
		local c = not ply:IsBot() and ply:GetCurrentCommand()
		local l = KH2Sora.BossBalls and KH2Sora.BossBalls(ent, c and ply or nil, c and c:TickCount() or nil)
		if l then
			local a, b = BossBody.box(l)
			return vec(a), vec(b), l
		end
		if not KH2Sora.BossSeen then return mn, mx end
		local d = c and KH2Sora.BossSeen(ply, ent, c:TickCount()) or nil
		if d then return mn + d, mx + d end
		return mn, mx
	end
	local seen = ent.kh2sora_seen
	if not seen or ply:IsBot() or not (cvDOrg and cvDOrg:GetBool() and cvDSm and cvDSm:GetBool()) or not KH2Sora.IsSora(ent) then return mn, mx end
	local cmd = ply:GetCurrentCommand()
	local tc = math.min(cmd and cmd:TickCount() or 0, engine.TickCount()) - SEEN_BACK
	local s = seen[tc % SEEN_KEEP]
	if not s or s.tc ~= tc then return mn, mx end
	if (engine.TickCount() - tc) * engine.TickInterval() > math.min(ply:Ping() / 1000 + SEEN_SLACK, cvUnlag and cvUnlag:GetFloat() or 1) then return mn, mx end
	local d = s.pos - ent:GetPos()
	return mn + d, mx + d
end

-- Trinity Limit: his target as it stands now, before the rewind. He flies to it and pushes it along (core/trinity.lua home), up to 20 cm a GFR in the last thrust, so where a player with a
-- ping saw it is behind him by then and the tenth hit missed. It counts at either place. -> ent, mins, maxs, balls | nil
local TRINITY = "a870"
local function trinTarget(ply, sweeps)
	for _, sw in ipairs(sweeps) do
		if sw.atk == TRINITY then
			local id = ply.GetKS_cmd_lock and ply:GetKS_cmd_lock() or 0 -- (core/trinmove.lua keeps his target there)
			local ent = id > 0 and Entity(id) or nil
			if not IsValid(ent) then return nil end
			local l = ent.kh2sora_boss and KH2Sora.BossBalls and KH2Sora.BossBalls(ent) or nil
			if l then
				local a, b = BossBody.box(l)
				return ent, vec(a), vec(b), l
			end
			return ent, ent:WorldSpaceAABB()
		end
	end
end

-- a sphere (h: an upright ellipsoid) meets what seenBox gave -> the ball's number, 0 = the box | nil
local function met(c, r, h, mn, mx, balls)
	if balls then return BossBody.touch(balls, c, r, h) end
	return Blade.sphere_box(c, r, mn, mx, h) and 0 or nil
end
-- where a volume at c (u) meets t, a target of Spells.hits / Shots.hits / LimitShot.hits: the nearest point of the ball i of a boss, else of his box
function KH2Sora.HitNear(t, c, i)
	if t.at and t.at[i] then return vec(BossBody.nearest(t.at[i], c)) end
	return Vector(math.Clamp(c.x, t.mn.x, t.mx.x), math.Clamp(c.y, t.mn.y, t.mx.y), math.Clamp(c.z, t.mn.z, t.mx.z))
end

-- finalfx: the hit spark's place and turn (core/blade.lua contact = KH2's EXE). What KH2 has no like of (props, doors, the world:
-- no round body, often long and thin) keeps the nearest point of its box. -> Vector, yaw
-- A boss: the ball he was hit on (balls, i: met above). A client that draws him puts it on that ball as drawn (cl_boss.lua BossContact),
-- from rel = the blade's ball c from his place then. Without balls (an old build) his box stands over a bent body, so the ellipsoid of
-- his lock-on part (core/actor.lua). -> .., rel, i
local function contact(ply, kind, c, mn, mx, ent, balls, i)
	if kind == "boss" and balls and balls[i] then
		local b = balls[i]
		local p = Blade.contact(c, { x = b.x - b.r, y = b.y - b.r, z = b.z - b.r }, { x = b.x + b.r, y = b.y + b.r, z = b.z + b.r }, b)
		local from, o = ply:GetPos(), balls.place
		local yaw = (o.x - from.x) ^ 2 + (o.y - from.y) ^ 2 > 1e-6 and math.deg(math.atan2(o.y - from.y, o.x - from.x)) or nil
		return vec(p), yaw, vec(c) - o, i
	end
	if kind == "boss" and ent and ent.OBBMins then
		local place = mn - ent:OBBMins() -- where the attacker saw him (seenBox)
		local m, t = Actor.point_at(ent, place), Actor.target(ent)
		local r, h = Units.khcm_to_u(t.r), Units.khcm_to_u(t.h)
		local p, yaw = Blade.contact(c, m - Vector(r, r, h), m + Vector(r, r, h), ply:GetPos())
		return vec(p), yaw, vec(c) - place, 0
	end
	local p, yaw = Blade.contact(c, mn, mx, ply:GetPos())
	return vec(LIVING[kind] and p or Blade.box_nearest(c, mn, mx)), yaw
end
KH2Sora.HitContact = contact

-- An enemy's own guard (core/mobguard.lua; sv_mobhit.lua MobGuards: nil for everybody without one, and that is all it costs). KH2 lets the attacks of a frame meet each
-- other before it looks at a body: so from the first GFR in which one of his attacks meets the guard on, that attack is stopped by it, wherever else it touches him.
-- -> { [window] = the shape that met it } | nil     spheres in g order; wiOf(s) = its window
local function guardStops(ply, ent, balls, spheres, wiOf, form)
	local g = ent.kh2sora_mob and KH2Sora.MobGuards and KH2Sora.MobGuards(ent, balls)
	if not g then return nil end
	local p, out = ply:GetPos(), nil
	local from = { x = p.x - g.at.x, y = p.y - g.at.y }
	for _, s in ipairs(spheres) do
		local wi = wiOf(s)
		if not (out and out[wi]) and MobGuard.stops(g, g.face, from, { x = s.c.x, y = s.c.y, z = s.c.z, r = s.r, h = s.kind ~= "sphere" and s.h or nil }, atkRow(s.win, form)) then
			out = out or {}
			out[wi] = s
		end
	end
	return out
end
local function bodyWi(s) return s.wi end
-- his attack met it: no damage, no reaction, no gauge, no hit sound; it connected (EXE: +0x120 bit 25), and he bounces off or goes on (KH2Sora.SwingMet).
-- After a bounce that attack hits nobody any more, from that GFR on (its flag 0x40)
local function guardMet(ply, h)
	local row, d = h.row or atkRow(h.win, h.form), ply:GetPos() - h.ent:GetPos()
	if h.swing == ply:GetKS_swing() then ply:SetKS_connected(true) end
	local s = h.stop
	local spark = not KH2Sora.MobGuardSpark or KH2Sora.MobGuardSpark(h.ent, h.balls, ply:GetPos(), { x = s.c.x, y = s.c.y, z = s.c.z, r = s.r, h = s.kind ~= "sphere" and s.h or nil }, row.refself)
	local how = KH2Sora.SwingMet and KH2Sora.SwingMet(ply, row.refself, MobGuard.OTHER, d.x, d.y, not spark) or "spark"
	if how == "rebound" then
		local b = ply.kh2sora_bounced or {}
		ply.kh2sora_bounced = b
		b[h.attack] = math.min(b[h.attack] or math.huge, h.when)
	end
	if debug() then KH2Sora.Log("HIT swing=%s win=%d atkp=%d ent=%s guard=%s wep=%s", tostring(h.swing), h.win.index, h.win.atkp, tostring(h.ent), how, h.sw.class) end
end

hook.Add("FinishMove", "kh2sora_combat", function(ply)
	local steps = ply.kh2sora_steps
	if not steps then return end
	ply.kh2sora_steps = nil
	if not on() or not KH2Sora.IsSora(ply) or not ply.GetKS_swing then return end
	if not KH2Sora.BladeData then
		if not bladeWarned then
			bladeWarned = true
			KH2Sora.Log("combat: no blade data (gen/blade.lua missing): no hits")
		end
		return
	end
	-- spheres of every step of this command
	local sweeps = {}
	-- master review I2: the attack's present GFR, for a catch to know when its window is over (KH2Sora.AttackLive)
	local la = steps[#steps].after
	ply.kh2sora_atknow = { swing = la.swing or -1, gfr = la.gfr, t = serverTime() }
	local wsw = swingWeapon(ply) -- weapons task 8: the weapon of this command's swing (scale, damage, sounds)
	-- limit task 9: Limit Form is KH2's own rules whatever the base ability features are: repeat hits, group 6, a Power-0 window is no hit
	local lim = la.form == LIMIT
	local af = lim or afOn() -- aircombo2 task 4: read once per command
	local ga = lim or abilOn() -- abilities_a task 4: read once per command
	local ab = abilBOn() -- abilities_b task 6: read once per command
	local ac = abilCOn() -- abilities_c: the same for stage C's six swings
	if (ab or ac) and bvLine then
		KH2Sora.Log("%s", bvLine)
		bvLine = nil
	end
	if wsw.melee then
		local snd, hit = WK.sounds(wsw.class, KH2Sora.WeaponInfo(wsw.wep))
		wsw.swingSnd, wsw.hit = snd, hit
	end
	for _, r in ipairs(steps) do
		local a = r.after
		local wsw = a.blast and BLAST_SW or wsw -- formroot
		local name, f0, f1, started = Strike.step_range(r.before, a)
		if a.motion then
			if not wsw.melee then motionSweep(ply, r, af, sweeps, wsw) end -- final task 6
		else
			ply.kh2sora_motion = nil
		end
		if a.cast and wsw.melee then name = nil end -- finalair: a cast swings no other melee weapon
		if name then
			local cs = ac and (a.form or 0) == 0 and Abil.C_MOTIONS[name] or nil -- a stage C swing of base Sora
			if started then
				hitsStart(ply, a.swing)
				local fd = Forms.DEFS[a.form or 0]
				if af or ab or cs or a.cast or fd and fd.bodyHits then serialStart(ply, a.swing) end
				kbStart(ply, a.swing, a.form)
				if wsw.melee and wsw.swingSnd and IsValid(wsw.wep) then wsw.wep:EmitSound(wsw.swingSnd) end
				if debug() then
					KH2Sora.Log("SWING %s d74=%d d75=%d wep=%s len=%.1f k=%.3f", name, a.d74 or 0, a.d75 or 0, wsw.class,
						wsw.len, wsw.k)
				end
			end
			local gaS -- abila review minor 2: ga latched at this swing's start (a mid-swing flip keeps it)
			ply.kh2sora_galatch, gaS = Blade.ga_latch(ply.kh2sora_galatch, a.swing, started, ga or ab and Abil.B_MOTIONS[name] or cs ~= nil)
			local p = a.pos
			local kp = M.from_gmod(p.x, p.y, p.z)
			-- keyblades task 7: the swing's Keyblade (another melee weapon swings the Kingdom Key's blade line: not his Keyblade)
			local kb = not wsw.melee and kbFor(ply, a.swing, a.form) or nil
			local hands = handsFor(a.form, kb) -- drive task 7: a form's two blades
			local ks
			if hands then
				ks = {}
				local pow = gaS or (Forms.DEFS[a.form] and Forms.DEFS[a.form].powerOnly) -- final task 6; for a hand only the Power-0 rule
				for _, hd in ipairs(hands) do
					for _, sp in ipairs(Blade.step(name, f0, f1, kp, a.yaw, wsw.k, af, hd, pow)) do ks[#ks + 1] = sp end
				end
			else
				ks = Blade.step(name, f0, f1, kp, a.yaw, wsw.k, af, nil, gaS) -- ga opens base group 6 itself (Flash Step 1897)
			end
			if cs then -- the sword lists the body's windows too (sorabake FBODY): only group 2 is the Keyblade's own in stage C (DATA)
				local own = {}
				for _, sp in ipairs(ks) do
					if sp.win.group == C_KEY_GROUP then own[#own + 1] = sp end
				end
				ks = Blade.make_up_slam(name, own)
			end
			local body = {}
			local fd = Forms.DEFS[a.form or 0]
			if cs or ab and (a.form or 0) == 0 and not Abil.C_MOTIONS[name] then
				for i, s in ipairs(BodyVol.step(name, f0, f1, kp, a.yaw)) do body[i] = bodyToGmod(s) end
			elseif fd and fd.bodyHits then -- anti task 6
				for i, s in ipairs(BodyVol.step(name, f0, f1, kp, a.yaw, fd.key)) do body[i] = bodyToGmod(s) end
			end
			if #ks > 0 or #body > 0 then
				local gs = {}
				for i, s in ipairs(ks) do gs[i] = toGmod(s) end
				sweeps[#sweeps + 1] = { swing = a.swing, yaw = a.yaw, spheres = gs, body = body, form = a.form, wsw = wsw, atk = name, d74 = a.d74, kb = kb,
					rep = cs or a.cast, cast = a.cast } -- rep: KH2's repeat hits (Retaliating Slash, atkp 1582; a cast's) without kh2sora_feature_airfinish too
			end
		end
	end
	if #sweeps == 0 then return end

	local hits = {}
	local bodies = 0 -- abilities_b: the cost line of a command that swept a body volume (kh2sora_debug_combat 1 only)
	for _, sw in ipairs(sweeps) do bodies = bodies + #sw.body end
	local t0 = bodies > 0 and debug() and SysTime() or nil
	local clockG = CurTime() * GFR_S -- master review I3: the targets' timers run on one clock
	-- the sweep runs under pcall: an error must not leave the world rewound (LagCompensation(false) always runs)
	local tEnt, tMn, tMx, tBalls = trinTarget(ply, sweeps)
	ply:LagCompensation(true)
	local ok, err = pcall(function()
		for _, sw in ipairs(sweeps) do
			local all = {}
			for i, s in ipairs(sw.spheres) do all[i] = { c = { x = s.c.x, y = s.c.y, z = s.c.z }, r = s.r } end
			local body = sw.body or {}
			for _, s in ipairs(body) do all[#all + 1] = { c = { x = s.c.x, y = s.c.y, z = s.c.z }, r = BodyVol.bound(s) } end
			local c, r = Strike.enclose(all)
			local hs = hitsFor(ply, sw.key or sw.swing)
			local serial = (af or sw.rep or #body > 0) and serialFor(ply, sw.key or sw.swing)
			local near = ents.FindInSphere(vec(c), r + HIT_MARGIN + SEEN_REACH)
			if KH2Sora.BossNear then near = KH2Sora.BossNear(ply, near) end -- (a slide in 0.2 s of ping goes farther than SEEN_REACH)
			for _, ent in ipairs(near) do
				local kind = IsValid(ent) and kindOf(ply, ent)
				if kind and (af or sw.rep) then
					-- aircombo2 task 4: KH2 repeat hits. Spheres come in g order (Blade.step); per window the first
					-- touching sphere whose g the target's timer allows lands
					local mn, mx, balls = seenBox(ply, ent)
					local landed = {} -- window index -> landed this step
					local stops = guardStops(ply, ent, balls, sw.spheres, handWi, sw.form)
					for _, s in ipairs(sw.spheres) do
						local wi = handWi(s) -- drive task 7 (R11): the left blade's own windows; base = the index
						local many = copies(s, kind, sw.wsw)
						local stop = stops and stops[wi]
						if stop and s.g < stop.g then stop = nil end
						local ball = not landed[copyKey(wi, many)] and (stop and 0 or met(s.c, s.r, s.h, mn, mx, balls))
						local mn, mx, balls = mn, mx, balls
						if ball == nil and ent == tEnt then
							ball = met(s.c, s.r, s.h, tMn, tMx, tBalls)
							if ball then mn, mx, balls = tMn, tMx, tBalls end
						end
						for c = 1, ball and many or 0 do
							local wi = copyKey(wi, c)
							local book = ent.kh2sora_rehit
							if not book then
								book = Rehit.new()
								ent.kh2sora_rehit = book
							end
							local key = Rehit.key(ply:UserID(), serial, wi)
							local n = not landed[wi] and Rehit.can(book, key, s.g)
							if n then
								landed[wi] = true
								local atk = atkRow(s.win, sw.form)
								local group = key
								if s.win.lead then -- one hit group with the window before: its hits count too (Slide Dash's spin after the lunge: 25, not 100)
									local own = handWi(s)
									local base = Blade.hand_wi(s.win.lead, s.hand and HAND_OF[s.hand] or nil)
									group = Rehit.key(ply:UserID(), serial, base)
									n = Rehit.landed(book, group, group .. "+2", Rehit.key(ply:UserID(), serial, own), Rehit.key(ply:UserID(), serial, own) .. "+2")
								end
								local row, sub = Rehit.row(atk, n)
								Rehit.land(book, key, s.g, row.interval or 0, clockG)
								-- finalair: beside the spell, and the other hand, on the same target: KH2's rule for two attacks
								local st = sw.cast and (ent.kh2sora_spellst or {}) or nil
								if st then ent.kh2sora_spellst = st end
								if not st or Rehit.meet(st, "kb:" .. group, clockG, kind == "player" or kind == "sora") then hits[#hits + 1] = { ent = ent, kind = kind, win = s.win, swing = sw.swing, yaw = sw.yaw,
									pos = s.c, at = s.c, mn = mn, mx = mx, balls = balls, ball = ball, sw = sw.wsw,
									row = row, sub = sub, n = n, g = s.g, form = sw.form, hand = s.hand, atk = sw.atk, d74 = sw.d74,
									attack = (sw.key or sw.swing) .. ":" .. wi, when = s.g, stop = stop,
									kb = sw.kb, motion = sw.motion } end
							end
						end
					end
				elseif kind then
					local mn, mx, balls = seenBox(ply, ent)
					local tried = {} -- window index -> asked h:first already (the first touching sphere of a window decides)
					local stops = guardStops(ply, ent, balls, sw.spheres, handWi, sw.form)
					for _, s in ipairs(sw.spheres) do
						local wi = handWi(s) -- drive task 7 (R11)
						local many = copies(s, kind, sw.wsw)
						local stop = stops and stops[wi]
						if stop and s.g < stop.g then stop = nil end
						local ball = not tried[copyKey(wi, many)] and (stop and 0 or met(s.c, s.r, s.h, mn, mx, balls))
						local mn, mx, balls = mn, mx, balls
						if ball == nil and ent == tEnt then
							ball = met(s.c, s.r, s.h, tMn, tMx, tBalls)
							if ball then mn, mx, balls = tMn, tMx, tBalls end
						end
						for c = 1, ball and many or 0 do
							local wi = copyKey(wi, c)
							if not tried[wi] and hs:first(ent:EntIndex(), sw.key or sw.swing, wi) then
								-- at: the spark's contact point comes from mn, mx after the sweep (contact above)
								hits[#hits + 1] = { ent = ent, kind = kind, win = s.win, swing = sw.swing, yaw = sw.yaw,
									pos = s.c, at = s.c, mn = mn, mx = mx, balls = balls, ball = ball, sw = sw.wsw, form = sw.form, hand = s.hand,
									atk = sw.atk, d74 = sw.d74, kb = sw.kb, attack = (sw.key or sw.swing) .. ":" .. wi, when = s.g, stop = stop,
									motion = sw.motion }
							end
							tried[wi] = true
						end
					end
				end
				if kind and #body > 0 then -- the shapes come in g order, the target's timers decide (abilities_b task 6, anti task 6)
					local mn, mx, balls = seenBox(ply, ent)
					local stops = guardStops(ply, ent, balls, body, bodyWi, sw.form)
					for _, s in ipairs(body) do
						local stop = stops and stops[s.wi]
						if stop and s.g < stop.g then stop = nil end
						local ball = stop and 0 or balls and met(s.c, s.r, s.kind == "ellipsoid" and s.h or nil, mn, mx, balls) or not balls and BodyVol.touch(s, mn, mx) and 0
						for c = 1, ball and copies(s, kind, sw.wsw) or 0 do
							ent.kh2sora_rehit = ent.kh2sora_rehit or Rehit.new()
							local row, n, sub = BodyVol.land(ent.kh2sora_rehit, Rehit.key(ply:UserID(), serial, copyKey(s.wi, c)), s.g,
								atkRow(s.win, sw.form), clockG)
							if row then
								hits[#hits + 1] = { ent = ent, kind = kind, win = s.win, swing = sw.swing, yaw = sw.yaw,
									pos = s.c, at = s.c, mn = mn, mx = mx, balls = balls, ball = ball, sw = sw.wsw, row = row, sub = sub, n = n, g = s.g,
									form = sw.form, bvol = s.group, atk = sw.atk, d74 = sw.d74, kb = sw.kb,
									attack = (sw.key or sw.swing) .. ":b" .. s.wi, when = s.g, stop = stop }
							end
						end
					end
				end
			end
		end
	end)
	ply:LagCompensation(false)
	if not ok then
		KH2Sora.Log("combat: ERROR sweep failed: %s", tostring(err))
		return
	end
	local t1 = t0 and SysTime()

	local function done(h) -- (its attack bounced off a guard)
		local at = ply.kh2sora_bounced and ply.kh2sora_bounced[h.attack]
		return at and h.when >= at
	end
	for _, h in ipairs(hits) do
		if h.stop and not done(h) then guardMet(ply, h) end -- (all of them before any body: KH2's order)
	end
	for _, h in ipairs(hits) do
		local lands = not h.stop and not done(h)
		if lands then h.at, h.atYaw, h.rel, h.ball = contact(ply, h.kind, h.at, h.mn, h.mx, h.ent, h.balls, h.ball) end
		-- a target an earlier hit of this command killed is not hit again
		if lands and IsValid(h.ent) and not ((LIVING[h.kind] or h.ent.kh2sora_mob) and KH2Sora.IsDead(h.ent)) then applyHit(ply, h) end
	end
	if t0 then KH2Sora.Log("BVOL cost sweep=%.2f hits=%.2f ms n=%d", (t1 - t0) * 1000, (SysTime() - t1) * 1000, #hits) end
end)

-- feature switched off: drop what is pending
cvars.AddChangeCallback("kh2sora_feature_combat", function(_, _, new)
	if tonumber(new) == 1 then return end
	for _, p in ipairs(player.GetAll()) do
		p.kh2sora_steps, p.kh2sora_hits, p.kh2sora_hitlast = nil, nil, nil
		p.kh2sora_kbswing, p.kh2sora_kbswinglast = nil, nil
	end
end, "kh2sora_combat")
