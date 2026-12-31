-- GMod damage -> KH2 hit (Task 5, server). Off unless kh2sora_feature_hurt 1.
--   KH2Sora.QueueHit(ply, hit, gx, gy): writes the hit NetworkVars (HitReact / HitKs1 / HitKs2 / HitDir = the unit GMod
--     direction the hit pushes Sora, z 0) and bumps HitSeq; sh_move.lua applies it once in the predicted Move step.
--   EntityTakeDamage: Sora takes core/hitmap.lua's mapping (all GUESS); direction = HitMap.hit_dir (Sora - attacker on the
--     ground plane; explosions: Sora - the damage position, else the horizontal force; no source: Sora's own back). A roll's invulnerability (KS_iframes > 0) takes
--     the damage away too (the Loco ignores the hit; GMod's health must agree).
--   Aerial Recovery parry (aerial recovery plan task 3, kh2sora_feature_aerialrecovery 1): in Loco mode "airrecover" GFR
--     0..16 a melee hit from a source within the bubble (R aerialRecParryR, centre aerialRecParryY up; GUESS) repels the
--     attacker as a Guard block does (log "kh2sora: AERIAL parry ent=%s type=%d dist=%.0f ..."); the damage goes via KS_iframes (the NO_HIT frames).
--   GetFallDamage: 0 for Sora (KH2 has no fall damage).
-- Log (kh2sora_debug_move 1): "kh2sora: HURT dmg=%d force=%.0f react=%d dir=%.2f,%.2f" per mapped hit.
-- Guard (guard task 4, kh2sora_feature_guard 1; with 0 nothing below changes): before the hit mapping, Guard.decide
--   (core/guard.lua) on Sora's networked Loco state (Mode / ModeGFR / KS_guard_inv / Yaw / position) and the damage
--   (type, a real source = attacker or inflictor that is not the world / a trigger_hurt, its position).
--   "block" (kind window / reflect / invuln): the damage is taken away (return true: no damage, no hurt reaction). A
--   "window" block queues the Reflect: KH2Sora.QueueBlock(ply, gx, gy) writes BlockDir (as HitDir: the unit GMod
--   direction the attack pushes Sora, z 0) and bumps BlockSeq; sh_move.lua hands it to the Loco once. Only the first
--   block of a tick is queued, and none while one still waits for its move step (shotgun pellets, several attackers:
--   every hit blocked, one Reflect, one set of 80 frames). "pass": the hurt mapping below as before.
--   Fix round 1: in the 80 invulnerable frames every hit with a real source is blocked (kind invuln, any damage type);
--   a sourceless hit that maps to a KH2 reaction is taken away too (the Loco refuses the reaction: health agrees);
--   sourceless hazards with no reaction (trigger_hurt, falls, drowning) still hurt, no reaction, as outside the frames.
--   A blocked melee hit (DMG_CLUB / DMG_SLASH, or any combo swing of another Sora: sv_combat.lua brackets its
--   TakeDamageInfo with KH2Sora.GuardCombo = {ent, magic} and reads .blocked back; {ent, magic, spell = true, vol} = a spell, a bullet or a Limit's projectile, below) in the
--   Guard / Reflect window repels the attacker, once per attacker per tick: a Sora gets KH2Sora.QueueHit with Params guardRepelReact (light push, GUESS),
--   a plain player one velocity kick of that push's first-step speed (GUESS), an NPC / NextBot sv_react.lua's push
--   driver (+ SCHED_FLINCH_PHYSICS for an NPC: the stagger, GUESS).
--   A spell (magic task 8; vol = the volume that hit, {c = KH point, r, h} KH cm) goes through every Guard window (core/guard.lua, EXE
--   EXE); only the 80 frames refuse it ("invuln") and the Aerial Recovery bubble stops it ("aerial"). Neither repels the caster
--   (EXE: a spell's attack has flag 0x100).
-- Magic 2, before every rule of this file (kh2sora_feature_magic2 / _mpabil 1 only): while Reflect's barrier is up (KH2Sora.ReflectTake,
--   sv_magic.lua) nothing hurts Sora, from any side and of any type, and nobody is repelled (but with kh2sora_feature_reflectrepel 1 a
--   melee attacker is, as by a Guard: fbguard, D-FB-1); a spell that meets it ends as at the bubble
--   ("barrier"). Then Leaf Bracer's 60 GFR after Cure (KH2Sora.LeafOn, sv_mpabil.lua): the same, and a melee hit repels its owner ("leaf").
--   Logs: sv_magic.lua's REFLECT lines; "kh2sora: LEAF block type=%d dmg=%d att=%s" (kh2sora_debug_move 1)
-- Guard logs (kh2sora_debug_move 1):
--   "kh2sora: GUARD block kind=%s dmg=%d type=%d dir=%.2f,%.2f queued=%d att=%s combo=%d mode=%s gfr=%s inv=%d"
--     (mode / gfr / inv = Sora's Loco state when the hit is judged; guard task 6, to time the 80 frames live)
--   "kh2sora: GUARD pass why=back|unblockable|nosource|nowindow|magic mode=%s gfr=%s inv=%d dmg=%d type=%d" (only while Sora
--     is in guard / reflect or a deflect window, or has invulnerable frames left)
--   "kh2sora: GUARD repel ent=%s how=sora|rebound|player|npc|nextbot dir=%.2f,%.2f"
-- Vicinity Break (a319, GFR 14..32 atkp 162; abilities_b task 6): the same rule under kh2sora_feature_abilities_b, its own swing only.
-- Stage C (kh2sora_feature_abilities_c, base Sora's own swings only): Magnet Burst (a346, GFR 20..70, atkp 406 on the body) the same rule;
--   Finishing Leap 24..38 and Counterguard 0..20 (atkp 124, the Aerial Recovery bubble's row and sphere): aerialParry below.
-- Deflects (abilities_a task 5, kh2sora_feature_abilities_a 1 AND kh2sora_feature_guard 1): in Loco mode "attack" / "airattack" the swing
--   (Attack.motion_name(KS_atk)) at ModeGFR inside Power-0 windows whose atkp row is Type 2 (KH2Sora.Blade.deflect,
--   sv_combat.lua's instance holding gen/blade.lua, with KH2Sora.CombatGen.atkp) gives Guard.decide their rows as state.deflect. DATA
--   atkp 161 / 162 windows on A314 / A318 (research R4); rules per row core/guard.lua (EXE, guesses2-ghidra 10):
--   162 (Guard Break 5..42, Flash Step 17..22), all round: kind "deflect", the move goes on, KH2Sora.QueueSpark writes
--     SparkDir / SparkSeq once a tick (cl_fx.lua: system.13).
--   161 (Flash Step 22..30), +-120 deg: kind "window", queued like the Guard's own block (the Loco cuts the swing into the
--     Reflect, 80 frames; BlockSeq brings system.11).
--   Air swings the same (DATA: only Valor's a332 29..46, row 162, has such a window; a row 161 there would need the ground).
--   Final Form's hover the same (row 162 over the whole motion).
--   A hit in the Reflect's own window (kind "reflect", atkp 162 too) shows that system.13 spark as well, any feature value.
--   Log: "kh2sora: GUARD block kind=deflect|window ... mode=attack|airattack gfr= inv=%d swing=%s row=%d"; a hit outside the cone
--   "kh2sora: GUARD pass why=back mode=attack ...". Feature 0: exactly main's state table.
--   abila review I1: in a Drive Form (kh2sora_feature_drive 1, KS_form ~= 0) the lookup reads the form's hands
--   (KH2Sora.CombatHands, Blade.deflect_hands: Valor a304 40..65 / a332 29..46 atkp 162, DATA gen/valor_blade.lua), never
--   base Sora's rows.
-- A boss's attack (plan 3 Task 4; sv_boss.lua brackets its TakeDamageInfo with KH2Sora.BossAtk = core/bosshits.lua's
--   bracket, attacker = the boss entity): the hurt mapping takes the atkp row's react / ks1 / ks2; the Guard judges it as
--   KH2 does: a Type 1 row (unguardable) passes every Guard / deflect window like a Sora's Type 1 swing ("magic", EXE
--   EXE), and the front test uses the place of a script's attack (bracket pos), for a blow of his body or weapon (no pos) his own. Whatever stops it
--   is written back: .blocked = the kind (window / reflect / deflect / invuln / barrier / leaf / aerial), .refused =
--   invulnerable frames (roll, the 80 after a block); sv_boss.lua then counts no hit for his script.
-- Support abilities stage A, the victim's side (support_a task 4, kh2sora_feature_support 1; rules core/support.lua): Damage
--   Control, then Second Chance / Once More on a deadly hit, with the victim's own set (KH2Sora.AbilSet) and GMod's health = KH2's HP.
--   Two hooks (review C1). The engine's order for a player (server.dll, read 2026-12-15; live test open): EntityTakeDamage, the
--   `skill` scale (sk_dmg_take_scale1..3 = 0.5 / 1 / 1.5; an NPC's hits only, EXE), god mode, PlayerShouldTakeDamage, HandlePlayerArmorReduction (also with 0
--   armor), then the health. So:
--   1. EntityTakeDamage: HurtTake as ever; Once More's "in a combo" is read BEFORE it queues this hit's own reaction: his Loco mode, or
--      an earlier hit of class 2+ that still waits for its move step (KH2 starts it at once). Kept for step 2 of this hit, this tick only.
--   2. HandlePlayerArmorReduction: KH2Sora.SupportTake on the damage that really comes. Returns nothing (but in a boss fight, sv_soradown.lua): the gamemode's armor runs
--      after it, on what is left (with armor he keeps more than KH2's 1 HP). A hit that skipped step 1 (another addon's hook answered
--      first): his state is read here.
--   Not seen by either: kill / ply:Kill() (the health goes to 0 with no damage) and SetHealth: they always kill.
--   With one of the three equipped the damage handed on is always a whole number (Support.whole: the fractions wait on him), else the
--   engine's own fraction sum could take the last HP.
--   Every source counts. Map damage (GMod rules, user 2026-12-15) = the attacker is no player, NPC or NextBot, or a trigger_hurt is
--   named: Once More needs more than 1 HP, and one hit of his whole max health kills at once. One blast = one hit: the HP before
--   the first hit of a tick is kept per attacker + inflictor (the engine merges the pellets on one target; they come split only when
--   they alternate between targets, or from a weapon that deals each by itself).
--   A player whose commands stop: his mode and a waiting reaction count for Params.onceMoreStall at most (server ticks).
--   Logs (kh2sora_debug_combat 1): "kh2sora: SUPPORT dmgctl ply=%d hp=%d max=%d in=%d out=%d",
--   "kh2sora: SUPPORT survive ply=%d what=second|once hp=%d dmg=%d".
KH2Sora = KH2Sora or {}
local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local HitMap = need("kh2sora/core/hitmap.lua")
local Guard = need("kh2sora/core/guard.lua")
local AerialRec = need("kh2sora/core/aerialrec.lua")
local Pack = need("kh2sora/core/loco_pack.lua")
local Forms = need("kh2sora/core/forms.lua")
local M = need("kh2sora/core/movemath.lua")
local React = need("kh2sora/core/react.lua")
local Hurt = need("kh2sora/core/hurt.lua")
local Strike = need("kh2sora/core/strike.lua")
local Units = need("kh2sora/core/units.lua")
local Params = need("kh2sora/core/params.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND
local Attack = need("kh2sora/core/attack.lua")
local Support = need("kh2sora/core/support.lua")
local Abil = need("kh2sora/core/abil.lua")

local cvHurt = GetConVar("kh2sora_feature_hurt")
local cvGuard = GetConVar("kh2sora_feature_guard")
local cvEasyGuard = GetConVar("kh2sora_feature_easyguard") -- ours: the Guard blocks to its end
local cvReflectRepel = GetConVar("kh2sora_feature_reflectrepel") -- fbguard
local cvDebug = GetConVar("kh2sora_debug_move")
local cvAerial = GetConVar("kh2sora_feature_aerialrecovery")
local cvAbilA = GetConVar("kh2sora_feature_abilities_a") -- abilities_a task 5: deflect windows
local cvAbilB = GetConVar("kh2sora_feature_abilities_b") -- abilities_b task 6: Vicinity Break's deflect window
local cvAbilC = GetConVar("kh2sora_feature_abilities_c") -- abilities_c: Magnet Burst's deflect window, the two parry bubbles
local cvFormRoot = GetConVar("kh2sora_feature_formroot") -- the drive-in's parry
local cvDrive = GetConVar("kh2sora_feature_drive") -- abila review I1: a form's own deflect rows

function KH2Sora.QueueHit(ply, hit, gx, gy)
	if not IsValid(ply) or not ply.SetHitSeq then return end
	local l = math.sqrt(gx * gx + gy * gy)
	if l > 0 then gx, gy = gx / l, gy / l else gx, gy = 1, 0 end
	ply:SetHitReact(hit.react)
	ply:SetHitKs1(hit.ks1)
	ply:SetHitKs2(hit.ks2)
	ply:SetHitDir(Vector(gx, gy, 0))
	ply:SetHitSeq(ply:GetHitSeq() + 1)
end

local function on() return cvHurt and cvHurt:GetBool() end

-- multiplayer note: a hit is queued here, before GMod's god mode / PlayerShouldTakeDamage may cancel the damage; such
-- a hit still plays (our notes)
local function isTrigger(e) return IsValid(e) and e:GetClass() == "trigger_hurt" end
local function xy(v) return { x = v.x, y = v.y } end
local function khxy(v) -- GMod position -> {x, y} on the KH ground plane (x, KH z), as Guard.in_front wants
	local k = M.from_gmod(v.x, v.y, 0)
	return { x = k.x, y = k.z }
end

-- ---------------------------------------------------------------- Guard (guard task 4)
function KH2Sora.QueueBlock(ply, gx, gy)
	if not IsValid(ply) or not ply.SetBlockSeq then return end
	local l = math.sqrt(gx * gx + gy * gy)
	if l > 0 then gx, gy = gx / l, gy / l else gx, gy = 1, 0 end
	ply:SetBlockDir(Vector(gx, gy, 0))
	ply:SetBlockSeq(ply:GetBlockSeq() + 1)
end

-- a deflect with no reaction of Sora's (atkp 162): only its spark, on every client. The move step never reads it.
function KH2Sora.QueueSpark(ply, gx, gy)
	if not IsValid(ply) or not ply.SetSparkSeq then return end
	ply:SetSparkDir(Vector(gx, gy, 0))
	ply:SetSparkSeq(ply:GetSparkSeq() + 1)
end

local SWING_MODES = { attack = true, airattack = true, limit = true, airlimit = true, trinity = true } -- limit task 9
local LIMIT = 3 -- Forms.ID.limit
local GUARD_MODES = { guard = true, reflect = true }
local AIR_MODES = { jump = true, fall = true, airflinch = true, blow = true, airattack = true, airrecover = true, adodge = true, airlimit = true, glide = true, hover = true, leap = true, leapon = true, trinity = true }
local function debug() return cvDebug and cvDebug:GetBool() end

-- the light KH2 push a blocked melee hit gives its attacker (Params guardRepelReact, GUESS)
local function repelRow()
	local ks = Params.ksDefault.value
	return { react = Params.guardRepelReact.value, ks1 = ks, ks2 = ks }
end

-- a blocked melee hit repels the attacker (decided s7): dx, dy = unit GMod direction Sora -> attacker. Once per attacker
-- per tick (a combo window may touch twice in one command).
-- repel work: a KH2 swing whose row has the Refact columns (combo.refself) follows KH2's own rule instead (Guard.clash): he rebounds
-- or nothing happens to him. "deflect" (RefactSelf 1: only Flash Step's 1897) is not built: nothing happens to him.
local function repel(sora, att, dx, dy, combo)
	if not IsValid(att) or att == sora or att:IsWorld() then return end
	local tick = engine.TickCount()
	if att.kh2sora_repel_tick == tick then return end
	att.kh2sora_repel_tick = tick
	local row = repelRow()
	local how
	local clash = combo and Guard.clash(combo.refself, 0, att.GetMode and AIR_MODES[Pack.mode_name(att:GetMode()) or ""] or false) -- 0 = RefactOther of 124 / 161 / 162 (DATA)
	if clash then
		combo.met = true
		if clash == "rebound" then row = { react = Hurt.REBOUND, ks1 = 0, ks2 = 0 }
		else
			if debug() then KH2Sora.Log("GUARD clash ent=%s self=%d -> %s: he goes on", tostring(att), combo.refself, clash) end
			return
		end
	end
	local plan = not clash and React.plan(row) or nil
	if att:IsPlayer() then
		if not att:Alive() then return end
		-- final fix I2: a player / Sora is pushed only with consent (kh2sora_pvp 1 or my duel opponent, sv_combat.lua),
		-- as sv_react.lua's ReactStart; the block itself stays (D-T5-1)
		if not (KH2Sora.CanHitPlayer and KH2Sora.CanHitPlayer(sora, att)) then
			if debug() then KH2Sora.Log("GUARD repel skipped ent=%s (no pvp, not my duel opponent)", tostring(att)) end
			return
		end
		if KH2Sora.IsSora(att) and att.SetHitSeq then
			KH2Sora.QueueHit(att, row, dx, dy) -- his own Loco plays the push (needs kh2sora_feature_hurt on him)
			how = clash or "sora"
		elseif plan then
			-- a plain player: the push's first-step speed as one velocity kick (GUESS, no KH2 rule for him)
			local fh = Strike.first_speed(plan)
			att:SetVelocity(Vector(dx, dy, 0) * Units.khcm_to_u(fh) * GFR_S)
			how = "player"
		end
	elseif att:IsNPC() or att:IsNextBot() then
		if KH2Sora.IsDead(att) then return end
		how = att:IsNPC() and "npc" or "nextbot"
		-- knockback: sv_react.lua's push driver (it holds an NPC still while it runs = the stagger), plus a flinch
		-- schedule (GUESS: KH2's enemy repel motion is per enemy)
		KH2Sora.ReactStart(sora, att, how, plan, row, Vector(dx, dy, 0))
		if att:IsNPC() and SCHED_FLINCH_PHYSICS then att:SetSchedule(SCHED_FLINCH_PHYSICS) end
	else
		return
	end
	if debug() then KH2Sora.Log("GUARD repel ent=%s how=%s dir=%.2f,%.2f", tostring(att), how, dx, dy) end
end

-- his own swing met a guard that no player holds (Large Body's belly, core/mobguard.lua): KH2's rule for him (Guard.clash; self, other = the two rows' RefactSelf / RefactOther),
-- dx, dy = from that guard to him; dull = the guard has shown its own (sv_mobhit.lua MobGuardSpark). Once a tick, as above: two windows, or two enemies, make one rebound. -> "rebound" | "spark" | "deflect" (not built, as above: he goes on)
function KH2Sora.SwingMet(att, self, other, dx, dy, dull)
	local clash = Guard.clash(self or 0, other, att.GetMode and AIR_MODES[Pack.mode_name(att:GetMode()) or ""] or false)
	local tick = engine.TickCount()
	if att.kh2sora_repel_tick == tick then return clash end
	att.kh2sora_repel_tick = tick
	if clash == "rebound" then KH2Sora.QueueHit(att, { react = Hurt.REBOUND, ks1 = 0, ks2 = 0 }, dx, dy) end
	if not dull then KH2Sora.QueueSpark(att, -dx, -dy) end -- (system.13, before him: EXE draws it for both answers)
	return clash
end

-- final fix I1: the invulnerable KH frames left after a block. Mode 0 = no Loco state (the engine moves him: ladder,
-- noclip, vehicle, deep water, dead): the Loco does not step, so KS_guard_inv would freeze; the state he gets back is a
-- fresh one (guard_inv 0), so the 80 frames end when the Loco stops (never longer than KH2's 80). sh_move.lua also
-- clears the netvar on that path.
-- iframehit: a Sora's combo hit (the GuardCombo bracket) his invulnerable frames refuse (roll, the 80 after a block; KH2 has one test
-- for all, EXE): sv_combat.lua reads .refused, the attacker still connects. Not .blocked (a Guard block)
local function refuseCombo(ent, att)
	local combo = KH2Sora.GuardCombo
	if combo and combo.ent == ent then combo.refused = true end
	local ba = att and KH2Sora.BossAtk
	if ba and ba.ent == att then ba.refused = true end
end

-- plan 3 Task 4: the boss bracket when this damage is his attack (nil otherwise)
local function bossAtk(att)
	local ba = KH2Sora.BossAtk
	return ba and att ~= nil and att == ba.ent and ba or nil
end

local function guardInv(ent)
	if not ent.GetKS_guard_inv or ent:GetMode() == 0 then return 0 end
	return ent:GetKS_guard_inv()
end

-- abila guard review I1: a full deflect is queued (BlockSeq) and the move step starts its 80 frames; a second hit before that
-- step would still hurt and cancel it. KH frames left of those 80, counted from the block; 0 once the step took the seq (also
-- as "late"), when death / respawn / become / mode 0 dropped it (KS_block_done = BlockSeq), or with the Guard off. A row 162
-- deflect never bumps BlockSeq, so it gives none.
local function queuedInv(ent)
	if not (cvGuard and cvGuard:GetBool()) or not ent.GetBlockSeq or ent:GetMode() == 0 then return 0 end
	if ent:GetBlockSeq() == ent:GetKS_block_done() or not ent.kh2sora_block_tick then return 0 end
	local gone = (engine.TickCount() - ent.kh2sora_block_tick) * engine.TickInterval() * GFR_S
	return math.max(0, math.ceil(Params.guardInvuln.value - gone - 1e-6))
end

local noRule = {} -- atkp ids logged once (no Guard.ROWS entry)

-- where the attack comes from and which way it pushes Sora (guard task 4; moved out of guardHit unchanged, aerial task 3):
-- the attacker (shooter, NPC, swinging Sora); a thrown / flying prop (DMG_CRUSH with a physics inflictor that is not the
-- attacker's weapon): the prop. Returns srcEnt, srcPos, dx, dy (unit GMod direction the attack pushes Sora: Sora - source,
-- else Sora - damage position, else his back).
local function srcAndDir(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	local hasInf = IsValid(inf) and inf ~= ent and not fromTrigger and not inf:IsWorld()
	local srcEnt = hasAtt and att or (hasInf and inf or nil)
	if hasInf and inf ~= att and not inf:IsWeapon() and bit.band(dtype, Guard.DMG.CRUSH) ~= 0 then srcEnt = inf end
	local sp = ent:GetPos()
	local srcPos = IsValid(srcEnt) and srcEnt:GetPos() or nil
	local dpos = dmg:GetDamagePosition()
	if dpos:IsZero() then dpos = nil end
	local dx, dy = HitMap.hit_dir(false, xy(sp), srcPos and xy(srcPos) or nil, dpos and xy(dpos) or nil)
	if not dx then
		local a = math.rad(ent:GetYaw())
		dx, dy = -math.cos(a), -math.sin(a)
	end
	local l = math.sqrt(dx * dx + dy * dy)
	dx, dy = dx / l, dy / l
	return srcEnt, srcPos, dx, dy
end

-- Aerial Recovery parry bubble (aerial recovery plan task 3, kh2sora_feature_aerialrecovery 1): in the airrecover mode's
-- GFR 0..16 a melee hit from a source within the bubble (centre = Sora + aerialRecParryY up, R aerialRecParryR) repels the
-- attacker like a Guard block. The damage itself is taken away by KS_iframes (Loco sets them for the NO_HIT frames); a hit
-- the bubble does not catch falls through to that same return. Distance = nearest point of the source's box (GUESS: GMod
-- has no attack collision); for a spell (EXE: its Type 1 meets the bubble's Type 3) the nearest point of the volume that
-- hit (an ellipsoid read as a cylinder: GUESS-light), and its caster is not repelled. true = parried; nil = not.
-- formroot (kh2sora_feature_formroot 1): the drive-in (A120) and the form's entry (A121) have the same attack row 124 over their whole
-- length (r 150 / 80, gen/blade.lua drivein.parry); the damage is gone through KS_iframes there too
-- abilities_c: the name of base Sora's stage C swing playing, or nil
local function cSwing(ent)
	if not (cvAbilC and cvAbilC:GetBool()) or not ent.GetKS_atk then return nil end
	if cvDrive and cvDrive:GetBool() and ent.GetKS_form and ent:GetKS_form() ~= 0 then return nil end
	local n = Attack.motion_name(ent:GetKS_atk())
	return Abil.C_MOTIONS[n] and n or nil
end

local function aerialParry(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	if not ent.GetMode then return nil end
	local mode = Pack.mode_name(ent:GetMode())
	local r
	if (mode == "drive" or mode == "entry") and cvFormRoot and cvFormRoot:GetBool() and KH2Sora.DriveinParry then
		r = KH2Sora.DriveinParry[mode == "drive" and 1 or 2]
	elseif SWING_MODES[mode] then -- abilities_c: the same atkp 124 in two of its swings
		local n = cSwing(ent)
		r = n and KH2Sora.BodyVol and KH2Sora.BodyVol.parry(n, ent:GetModeGFR())
		if not r then return nil end
	elseif mode ~= "airrecover" or not (cvAerial and cvAerial:GetBool()) then
		return nil
	end
	local hasInf = IsValid(inf) and inf ~= ent and not fromTrigger and not inf:IsWorld()
	local srcEnt, _, dx, dy = srcAndDir(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	local centre = ent:GetPos() + Vector(0, 0, Units.khcm_to_u(Params.aerialRecParryY.value))
	local combo = KH2Sora.GuardCombo
	combo = combo and combo.ent == ent and combo or nil
	local vol = combo and combo.vol
	local dist
	if vol then
		local c = M.from_gmod(centre.x, centre.y, centre.z)
		local side = math.max(0, math.sqrt((vol.c.x - c.x) ^ 2 + (vol.c.z - c.z) ^ 2) - vol.r)
		dist = math.sqrt(side ^ 2 + math.max(0, math.abs(vol.c.y - c.y) - vol.h) ^ 2)
	elseif IsValid(srcEnt) then
		dist = Units.u_to_khcm((srcEnt:NearestPoint(centre) - centre):Length())
	end
	local r, why = AerialRec.parry({ mode = mode, gfr = ent:GetModeGFR(), r = r }, {
		type = dtype, has_source = hasAtt or hasInf, combo = combo ~= nil, dist = dist })
	if r ~= "repel" then
		if debug() then KH2Sora.Log("AERIAL parry pass why=%s dmg=%d type=%d", tostring(why), dmg:GetDamage(), dtype) end
		return nil
	end
	if combo then combo.blocked = "aerial" end
	local ba = bossAtk(att)
	if ba then ba.blocked = "aerial" end
	if debug() then
		KH2Sora.Log("AERIAL parry ent=%s type=%d dist=%.0f dmg=%d dir=%.2f,%.2f att=%s", tostring(srcEnt), dtype, dist or -1,
			dmg:GetDamage(), dx, dy, tostring(att))
	end
	-- a spell / projectile repels nobody; a Type 1 swing (RefactSelf 2 in DATA, as 1100 / 1101) is stopped but not repelled: it goes on (Guard.clash; without the column: the Type; EXE, D-AR-4)
	if hasAtt and not (combo and (combo.spell or combo.magic and not combo.refself)) then repel(ent, att, -dx, -dy, combo) end
	return true
end

-- true = blocked (no damage, no hurt reaction); nil = not blocked, the hurt mapping below goes on
local function guardHit(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	if not (cvGuard and cvGuard:GetBool()) or not ent.GetBlockSeq or not ent.GetKS_guard_inv then return nil end
	local mode = Pack.mode_name(ent:GetMode()) -- nil = no Loco state yet
	local inv, queued = guardInv(ent), queuedInv(ent)
	local hasInf = IsValid(inf) and inf ~= ent and not fromTrigger and not inf:IsWorld()
	local sp = ent:GetPos()
	local _, srcPos, dx, dy = srcAndDir(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	local combo = KH2Sora.GuardCombo
	combo = combo and combo.ent == ent and combo or nil
	local ba = bossAtk(att)
	if ba and ba.pos then -- plan 3 Task 4: an attack of the boss's script is judged where it is (a ball / line); his blows from him: core/bosshits.lua guard_from
		srcPos = ba.pos
		local l = math.sqrt((sp.x - srcPos.x) ^ 2 + (sp.y - srcPos.y) ^ 2)
		if l > 0 then dx, dy = (sp.x - srcPos.x) / l, (sp.y - srcPos.y) / l end
	end
	local state = {
		mode = mode, gfr = mode and ent:GetModeGFR() or nil, inv = inv, face = M.cam_yaw(ent:GetYaw()),
		pos = khxy(sp), air = mode and AIR_MODES[mode] or false, queued = queued,
	}
	-- abilities_a task 5: the Power-0 deflect windows of the swing playing, ground or air (kh2sora_feature_abilities_a 1 only; feature 0
	-- = exactly main's state table)
	-- final: his hover holds such a window too (atkp 162, GFR 1..100); base Sora's hover has none
	local dswing
	-- anti task 6: a form whose hits are on its body has its windows there (his own moves, not an ability: whatever abilities_a is)
	local form = cvDrive and cvDrive:GetBool() and ent.GetKS_form and ent:GetKS_form() or 0
	local onBody = KH2Sora.BodyVolData ~= nil and KH2Sora.BodyVolData[form] == true
	state.form = form ~= 0 and form or nil -- limit task 9: the form's own Guard window (Limit 1..35)
	state.easy = cvEasyGuard ~= nil and cvEasyGuard:GetBool() or nil
	-- (Limit Form's own windows, K401 / K402 / K303 atkp 162, need no ability: limit task 9)
	if (SWING_MODES[mode] or mode == "hover") and ent.GetKS_atk then
		local n = mode == "hover" and "hover" or Attack.motion_name(ent:GetKS_atk())
		if onBody or form == LIMIT or cvAbilA and cvAbilA:GetBool() or Abil.B_MOTIONS[n] and cvAbilB and cvAbilB:GetBool() then dswing = n end
	end
	local cs = SWING_MODES[mode] and cSwing(ent) or nil
	if cs then dswing = cs end
	if dswing then
		local gen, B = KH2Sora.CombatGen, KH2Sora.Blade -- sv_combat.lua's Blade: the instance holding gen/blade.lua
		-- abila review I1: a form reads its own hands' rows (Valor a304 / a332 atkp 162), base Sora its own
		local hands = form ~= 0 and KH2Sora.CombatHands and KH2Sora.CombatHands(form) or nil
		local wins
		if cs then
			wins = KH2Sora.BodyVol and KH2Sora.BodyVol.deflect(cs, ent:GetModeGFR()) -- its windows are on the body (P_EX100.mset range 10)
		elseif onBody then
			wins = KH2Sora.BodyVol.deflect(dswing, ent:GetModeGFR(), Forms.name(form))
		else
			wins = dswing and gen and B and B.deflect_hands and B.deflect_hands(dswing, ent:GetModeGFR(), gen.atkp, hands)
		end
		if wins then
			state.deflect = {}
			for i, w in ipairs(wins) do
				state.deflect[i] = w.atkp
				if not Guard.ROWS[w.atkp] and not noRule[w.atkp] then -- new data: it blocks nothing until it has a rule
					noRule[w.atkp] = true
					KH2Sora.Log("GUARD no deflect rule for atkp %d (swing %s): core/guard.lua ROWS", w.atkp, tostring(dswing))
				end
			end
		end
	end
	local r, kind, why, row = Guard.decide(state, { type = dtype, has_source = hasAtt or hasInf, src = srcPos and khxy(srcPos) or nil,
		magic = combo and (combo.magic or combo.spell) or ba and ba.unguardable }) -- type1guard: a Sora's Type 1 swing, a spell; a boss's Type 1 row
	if r ~= "block" then
		if debug() and (GUARD_MODES[mode] or inv > 0 or state.deflect) then
			KH2Sora.Log("GUARD pass why=%s mode=%s gfr=%s inv=%d dmg=%d type=%d", why, tostring(mode),
				tostring(mode and ent:GetModeGFR()), inv, dmg:GetDamage(), dtype)
		end
		return nil
	end
	local tick = engine.TickCount()
	local pending = ent:GetBlockSeq() ~= ent:GetKS_block_done()
	local q = Guard.should_queue(kind, tick, ent.kh2sora_block_tick, pending)
	if q then
		ent.kh2sora_block_tick = tick
		KH2Sora.QueueBlock(ent, dx, dy)
	end
	if Guard.should_spark(kind, tick, ent.kh2sora_spark_tick) then
		ent.kh2sora_spark_tick = tick
		KH2Sora.QueueSpark(ent, dx, dy)
	end
	if kind == "invuln" then refuseCombo(ent, att) elseif combo then combo.blocked = kind end
	if ba and kind ~= "invuln" then ba.blocked = kind end
	if debug() then
		KH2Sora.Log("GUARD block kind=%s dmg=%d type=%d dir=%.2f,%.2f queued=%d att=%s combo=%d mode=%s gfr=%s inv=%d%s", kind,
			dmg:GetDamage(), dtype, dx, dy, q and 1 or 0, tostring(att), combo and 1 or 0, tostring(mode),
			tostring(mode and ent:GetModeGFR()), math.max(inv, queued), row and string.format(" swing=%s row=%d", tostring(dswing), row) or "")
	end
	if hasAtt and Guard.repels(kind, dtype, combo ~= nil and not combo.spell) then repel(ent, att, -dx, -dy, combo) end
	return true
end

-- magic 2: the Reflect barrier and Leaf Bracer (header) -> true = the hit is gone
local function magicTake(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
	local reflect, leaf = KH2Sora.ReflectTake, KH2Sora.LeafOn
	local combo = KH2Sora.GuardCombo
	combo = combo and combo.ent == ent and combo or nil
	if reflect then
		local hasInf = IsValid(inf) and inf ~= ent and not fromTrigger and not inf:IsWorld()
		local src = hasAtt and att or hasInf and inf or nil
		-- (a KH2 hit of another Sora is Type 0 or 1 whatever its GMod damage type is: always counted)
		local r = reflect(ent, { type = combo and Guard.DMG.CLUB or dtype, has_source = src ~= nil, src_id = src and src:EntIndex() or 0 })
		if r then
			if combo then combo.blocked = "barrier" end
			local ba = bossAtk(att)
			if ba then ba.blocked = "barrier" end
			-- fbguard: what an attacker does when he is blocked is his own attack's, whatever it met (EXE reads only his
			-- row; a Sora's, EXE, the block's RefactOther, 0 for 573 as for 161): the Guard's repel. The bubble's test: a Type 1 swing meets
			-- Type 3 too, a spell or projectile repels nobody ("void" = no melee hit)
			if r == "block" and hasAtt and cvReflectRepel and cvReflectRepel:GetBool() and Guard.repels("window", dtype, combo ~= nil)
				and not (combo and (combo.spell or combo.magic and not combo.refself)) then
				local _, _, dx, dy = srcAndDir(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
				repel(ent, att, -dx, -dy, combo)
			end
			return true
		end
	end
	if leaf and leaf(ent) then
		if combo then combo.blocked = "leaf" end
		local ba = bossAtk(att)
		if ba then ba.blocked = "leaf" end
		if debug() then KH2Sora.Log("LEAF block type=%d dmg=%d att=%s", dtype, dmg:GetDamage(), tostring(att)) end
		if hasAtt and not (combo and (combo.magic or combo.spell)) and (combo or bit.band(dtype, Guard.DMG.CLUB + Guard.DMG.SLASH) ~= 0) then
			local _, _, dx, dy = srcAndDir(ent, dmg, att, inf, fromTrigger, hasAtt, dtype)
			repel(ent, att, -dx, -dy)
		end
		return true
	end
	return nil
end

-- KH2's "nothing can hurt him now" (EXE) for a boss's script (obj_is_star, sv_boss.lua): a roll and the like, the 80 GFR
-- after a block, Reflect's barrier, Leaf Bracer (DATA magic/CURE_n.mag: obj_star 60, the same counter). Held by a boss: core/bossrun.lua knows it
function KH2Sora.HurtStar(ent)
	if not ent.GetKS_iframes then return false end
	return ent:GetKS_iframes() > 0 and not (KH2Sora.LimitStale and KH2Sora.LimitStale(ent)) or guardInv(ent) > 0 or queuedInv(ent) > 0
		or KH2Sora.ReflectUp ~= nil and KH2Sora.ReflectUp(ent) or KH2Sora.LeafOn ~= nil and KH2Sora.LeafOn(ent) or false
end

-- The whole damage -> KH2 hit path as one function (side job c: sv_spikestun.lua hands Spike's club stun to it with a
-- DamageInfo of its own, DMG_CLUB, 0 damage). true = taken away (blocked / iframes / ...); nil = not.
function KH2Sora.HurtTake(ent, dmg)
	if not KH2Sora.IsSora(ent) then return end
	if KH2Sora.BossOpening and KH2Sora.BossOpening(ent) then return true end -- KH2's start scene of his boss fight (sv_boss.lua)
	if KH2Sora.TownPassing and KH2Sora.TownPassing(ent) then return true end -- on his way through a door of Twilight Town (sv_townload.lua)
	if KH2Sora.MagnetSpares and KH2Sora.MagnetSpares(ent, dmg) then return true end -- magic 2: a prop Magnet pulls (sv_magnet.lua)
	local att, inf = dmg:GetAttacker(), dmg:GetInflictor()
	-- a trigger_hurt (as attacker or inflictor, any damage type) and the world are not real attackers
	local fromTrigger = isTrigger(att) or isTrigger(inf)
	local hasAtt = IsValid(att) and att ~= ent and not fromTrigger and not att:IsWorld()
	local dtype = dmg:GetDamageType()
	if hasAtt and KH2Sora.TrinityHolds and KH2Sora.TrinityHolds(ent) then -- Trinity Limit: nothing hits him, a Guard has nothing to do (EXE read his +0x126 bit 0)
		refuseCombo(ent, att)
		return true
	end
	if magicTake(ent, dmg, att, inf, fromTrigger, hasAtt, dtype) then return true end
	-- guard task 4: the Guard decides first (kh2sora_feature_guard 1); a block = no damage, no hurt reaction
	if guardHit(ent, dmg, att, inf, fromTrigger, hasAtt, dtype) then return true end
	if not on() or not ent.SetHitSeq then return end
	local forceV = dmg:GetDamageForce()
	local force = forceV:Length()
	local hit = HitMap.from_damage(dtype, dmg:GetDamage(), force, hasAtt, fromTrigger)
	-- plan 2 Task 7: a boss's attack (entities/kh2sora_boss.lua brackets its TakeDamageInfo) brings its own atkp row's
	-- reaction (DATA atkp of the boss: react, ks1, ks2) instead of the GMod damage type's guess
	local ba = KH2Sora.BossAtk
	if ba and att == ba.ent then hit = { react = ba.react or 0, ks1 = ba.ks1 or 0, ks2 = ba.ks2 or 0 } end
	if not hit then return end
	-- a boss holds him (its reaction command): a part of that motion cannot be hit, by nobody
	if KH2Sora.BossHitHeld and KH2Sora.BossHitHeld(ent, true) == "refused" then
		refuseCombo(ent, att)
		return true
	end
	-- cratefix: a prop his own movement shoves (a Keyblade lunge into a crate) is no attack: no damage, no reaction
	if hasAtt and att == inf and att.GetMoveType and att:GetMoveType() == MOVETYPE_VPHYSICS and bit.band(dtype, HitMap.DMG.CRUSH) ~= 0 then
		local v, pp, sp0, sv = att:GetVelocity(), att:GetPos(), ent:GetPos(), ent:GetVelocity()
		if HitMap.pushed_prop(v.x, v.y, v.z, pp.x, pp.y, pp.z, sp0.x, sp0.y, sp0.z, sv.x, sv.y) then
			if cvDebug and cvDebug:GetBool() then
				KH2Sora.Log("HURT swallowed: prop %s shoved by Sora (prop v=%.0f,%.0f,%.0f sora v=%.0f,%.0f,%.0f)", tostring(att),
					v.x, v.y, v.z, sv.x, sv.y, sv.z)
			end
			return true
		end
	end
	if aerialParry(ent, dmg, att, inf, fromTrigger, hasAtt, dtype) then return true end -- aerial task 3
	if ent:GetKS_iframes() > 0 and not (KH2Sora.LimitStale and KH2Sora.LimitStale(ent)) then -- rolling: no damage either
		refuseCombo(ent, att)
		return true
	end
	-- guard fix round 1: in the Guard's 80 invulnerable frames the Loco refuses every hit (Loco.hit, EXE /
	-- EXE), so a sourceless hit that would react (a world blast...) deals no damage either: health and the
	-- reaction agree (neither). Sourceless hazards with no KH2 reaction (trigger_hurt, falls, drowning, fire: from_damage
	-- nil above) still hurt, with no reaction, exactly as outside the 80 frames.
	local inv80 = math.max(guardInv(ent), queuedInv(ent))
	if inv80 > 0 then
		if cvDebug and cvDebug:GetBool() then
			KH2Sora.Log("GUARD block kind=invuln why=nosource dmg=%d type=%d inv=%d", dmg:GetDamage(), dtype,
				inv80)
		end
		refuseCombo(ent, att)
		return true
	end
	local dpos = dmg:GetDamagePosition()
	if dpos:IsZero() then dpos = nil end
	local blast = bit.band(dtype, HitMap.DMG.BLAST) ~= 0
	-- the hold ends, then the blow. An enemy's: first, for he is put down where it has taken him, and from there he flies (Dancer: 3.8 m from where he stood)
	local moved = KH2Sora.MobHolding and KH2Sora.MobHolding(ent) and Hurt.class(hit.react) >= 2 and KH2Sora.BossHitHeld and KH2Sora.BossHitHeld(ent, false)
	local sp = ent:GetPos()
	local from = hasAtt and att:GetPos() or nil
	if ba and att == ba.ent and ba.from then from, sp = ba.from, ba.to end -- (one who runs into him: both places of one frame, D-BOSS-494)
	local dx, dy = HitMap.hit_dir(blast, xy(sp), from and xy(from) or nil, dpos and xy(dpos) or nil,
		forceV.x, forceV.y)
	if not dx then
		local a = math.rad(ent:GetYaw()) -- on top of him: push him backwards
		dx, dy = -math.cos(a), -math.sin(a)
	end
	if not moved and KH2Sora.BossHeldHit and KH2Sora.BossHeldHit(ent, hit, dx, dy) then return end -- (he carries a boss's weapon: pushed, no more)
	if not moved and KH2Sora.BossHitHeld and Hurt.class(hit.react) >= 2 then KH2Sora.BossHitHeld(ent, false) end
	KH2Sora.QueueHit(ent, hit, dx, dy)
	if cvDebug and cvDebug:GetBool() then
		KH2Sora.Log("HURT dmg=%d force=%.0f react=%d dir=%.2f,%.2f", dmg:GetDamageType(), force, hit.react, dx, dy)
	end
end

-- ---------------------------------------------------------------- support abilities (support_a task 4)
local cvSupport = GetConVar("kh2sora_feature_support")
local cvDebugC -- kh2sora_debug_combat (made by sv_combat.lua, which loads later)

local function supportOn() return cvSupport and cvSupport:GetBool() end

-- still inside Params.onceMoreStall, counted from a server tick
local function fresh(tick)
	return (engine.TickCount() - tick) * engine.TickInterval() * GFR_S <= Params.onceMoreStall.value
end

-- Once More's "in a combo": is he in a damage motion now (call it before HurtTake)
local function reacting(ply)
	local waits = ply.GetHitSeq and ply:GetHitSeq() ~= ply:GetHitDone()
	if not waits then ply.kh2sora_react_wait = nil end
	local mode = ply.GetMode and Pack.mode_name(ply:GetMode()) or nil
	if ply.kh2sora_cmd_tick and not fresh(ply.kh2sora_cmd_tick) then mode = nil end
	return Support.in_combo({ hurt_mode = mode, queued = ply.kh2sora_react_wait and fresh(ply.kh2sora_react_wait) or nil })
end

-- damage nobody who fights (a player, NPC, NextBot, boss) deals: the world, a trigger_hurt, a door, a prop, fire, a barrel with no one named
local Actor = include("kh2sora/core/actor.lua")
local function fromMap(att, inf)
	if isTrigger(att) or isTrigger(inf) or not IsValid(att) then return true end
	return not Actor.is(att)
end

-- his HP before the first hit of this tick from this attacker with this weapon (a heal between two of them counts)
local function blastHp(ent, att, inf, hp)
	local b, now = ent.kh2sora_blast, engine.TickCount()
	if not b or b.tick ~= now then
		b = { tick = now }
		ent.kh2sora_blast = b
	end
	for _, e in ipairs(b) do
		if e.att == att and e.inf == inf then
			e.hp = math.max(e.hp, hp)
			return e.hp
		end
	end
	b[#b + 1] = { att = att, inf = inf, hp = hp }
	return hp
end

-- his ability set; nothing in a form that has none of Sora's (DEFS ownAbilities = false: Anti Form, DATA plrp)
function KH2Sora.OwnAbils(ply)
	local d = Forms.DEFS[ply.GetKS_form and ply:GetKS_form() or 0]
	if d and d.ownAbilities == false then return {} end
	return KH2Sora.AbilSet(ply)
end

-- a hit that lands on a Sora: changes its damage; inCombo = reacting() from before this hit
function KH2Sora.SupportTake(ent, dmg, inCombo)
	local amount, hp = dmg:GetDamage(), ent:Health()
	if amount <= 0 or hp < 1 then return end
	local set = KH2Sora.OwnAbils(ent)
	local second, once, ddc = (set.secondchance or 0) > 0, (set.oncemore or 0) > 0, Abil.limits(set).ddc
	if not second and not once and ddc <= 0 then
		ent.kh2sora_dmg_rest = nil
		return
	end
	local n, rest = Support.whole(amount, ent.kh2sora_dmg_rest)
	ent.kh2sora_dmg_rest = rest
	local att, inf = dmg:GetAttacker(), dmg:GetInflictor()
	local map = fromMap(att, inf)
	local hp0 = not map and blastHp(ent, att, inf, hp) or nil
	local out, what, dc = Support.take({ dmg = n, hp = hp, hp0 = hp0, max = ent:GetMaxHealth(), ddc = ddc, second = second, once = once,
		in_combo = inCombo, map = map, one = KH2Sora.BossOneHp and KH2Sora.BossOneHp(ent) or nil })
	dmg:SetDamage(out)
	cvDebugC = cvDebugC or GetConVar("kh2sora_debug_combat")
	if cvDebugC and cvDebugC:GetBool() then
		if dc then KH2Sora.Log("SUPPORT dmgctl ply=%d hp=%d max=%d in=%d out=%d", ent:UserID(), hp, ent:GetMaxHealth(), n, dc) end
		if what then KH2Sora.Log("SUPPORT survive ply=%d what=%s hp=%d dmg=%d", ent:UserID(), what, hp, out) end
	end
end

-- anti task 5: x1.5 in Anti Form, after HurtTake: hooks run in no fixed order, and the reaction comes from the unscaled damage
local function antiTake(ent, dmg)
	if KH2Sora.AntiDamage then KH2Sora.AntiDamage(ent, dmg) end
end

hook.Add("EntityTakeDamage", "kh2sora_hurt", function(ent, dmg)
	if ent.kh2sora_dying then return end -- sv_soradown.lua: he was beaten before, this is only GMod's death
	if not supportOn() or not KH2Sora.IsSora(ent) then
		local r = KH2Sora.HurtTake(ent, dmg)
		if not r then antiTake(ent, dmg) end
		return r
	end
	local inCombo, seq = reacting(ent), ent.GetHitSeq and ent:GetHitSeq()
	local r = KH2Sora.HurtTake(ent, dmg)
	if r then return r end
	antiTake(ent, dmg) -- before the armour step, so Second Chance sees the x1.5
	-- this hit's own reaction now waits for his move step (class 1 = a push with no damage motion); more hits do not renew it
	if seq and ent:GetHitSeq() ~= seq and Hurt.class(ent:GetHitReact()) >= 2 then
		ent.kh2sora_react_wait = ent.kh2sora_react_wait or engine.TickCount()
	end
	local now, l = engine.TickCount(), ent.kh2sora_sup
	if not l or l.tick ~= now then
		l = { tick = now }
		ent.kh2sora_sup = l
	end
	l[#l + 1] = { att = dmg:GetAttacker(), inf = dmg:GetInflictor(), combo = inCombo }
end)

-- the "in a combo" step 1 read for this hit: the newest hit of this tick with the same attacker and weapon (another hit may run
-- inside this one's damage call), else the newest one (another addon changed the attacker or weapon); nil = step 1 saw no hit
local function comboOf(ply, dmg)
	local l = ply.kh2sora_sup
	if not l or l.tick ~= engine.TickCount() or #l == 0 then return nil end
	local att, inf, k = dmg:GetAttacker(), dmg:GetInflictor(), #l
	for i = #l, 1, -1 do
		if l[i].att == att and l[i].inf == inf then k = i break end
	end
	return table.remove(l, k).combo
end

hook.Add("HandlePlayerArmorReduction", "kh2sora_support", function(ply, dmg)
	if ply.kh2sora_dying or not KH2Sora.IsSora(ply) then return end
	if supportOn() then
		local inCombo = comboOf(ply, dmg)
		if inCombo == nil then inCombo = reacting(ply) end
		KH2Sora.SupportTake(ply, dmg, inCombo)
	end
	if KH2Sora.DownTake then return KH2Sora.DownTake(ply, dmg) end -- D-BOSS-80 (true: the armour was asked in there)
end)

-- the last server tick a command of his ran in (a lagging or frozen client: none)
hook.Add("SetupMove", "kh2sora_support", function(ply)
	if supportOn() then ply.kh2sora_cmd_tick = engine.TickCount() end
end)

hook.Add("PlayerSpawn", "kh2sora_support", function(ply)
	ply.kh2sora_sup, ply.kh2sora_react_wait, ply.kh2sora_blast, ply.kh2sora_driveblast, ply.kh2sora_dmg_rest = nil, nil, nil, nil, nil
end)

hook.Add("GetFallDamage", "kh2sora_hurt", function(ply)
	if on() and KH2Sora.IsSora(ply) then return 0 end
end)
