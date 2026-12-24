-- KH2 support abilities stage A: the damage rules (support_a task 3), pure. No GMod globals.
-- Under GMod: local Support = include("kh2sora/core/support.lua"). Under LuaJIT tests: require("kh2sora.core.support").
-- Server use only (sv_combat.lua = the attacker side, sv_hurt.lua = the victim side), feature kh2sora_feature_support.
-- Damage and HP here are whole numbers, as KH2's are. GMod's damage has fractions: the engine takes the whole part and adds the
-- fractions up until they make 1 more (m_flDamageAccumulator), so sv_hurt.lua does that sum itself (Support.whole) and hands the
-- engine whole numbers only. Equipped copies come as Abil.limits fields: ddc, comboUp, airComboUp, defUp.
--
-- Victim side, in KH2's order:
--   Support.damage_control(dmg, hp, max, ddc) -> dmg    Damage Control, the last step of the damage (EXE): while
--       hp <= floor(max x ddc) the damage is (50 x dmg + 99) / 100, whole number (= half, rounded up). ddc = 0.25 per copy
--       (DATA sstm DefenseMaster): two copies = from half HP. ddc 0 = not equipped.
--   Support.survive(c) -> dmg, "second" | "once" | nil   the lethal check (EXE; the HP left: EXE
--       EXE). c = { dmg, hp, second, once, in_combo, hp0, map }. Only for dmg >= hp:
--         Second Chance: hp > 1 -> hp - 1 (1 HP left). KH2 also asks that no scripted HP floor is set (EXE);
--           GMod has no such floor, so that always holds
--         Once More: in_combo -> hp - 1, also at 1 HP (damage 0)
--       Two GMod rules (decided, 2026-12-15): hp0 = his HP before the first hit of this blast (same attacker and weapon, same tick):
--           Second Chance asks that one, so a blast the engine splits is one hit. map = damage no player, NPC or NextBot deals:
--           Once More needs hp > 1 too (a crusher or repeated map blast must be able to kill)
--   Support.whole(dmg, rest) -> n, rest   the whole damage of this hit and the fraction kept for the next one
--   Support.in_combo(st) -> bool   Once More's "in a combo" (EXE): Sora already plays a damage motion (KH2
--       motion ids 10..39) when the hit lands, whoever caused it, no time window. st = {
--       hurt_mode = his Loco mode before this hit, queued = true when an earlier hit of the same tick waits for its move
--       step and will start such a motion (KH2 starts it at once; ours starts in the next move step) }
--   Support.take(c) -> dmg, what, controlled   Damage Control, then the lethal check; c = survive's + max, ddc; controlled =
--       the damage after Damage Control when it was at work, else nil. GMod rule (decided): one map hit of max or more kills, no
--       survival (instant-kill areas; compared before Damage Control, whose half would still be deadly)
--       c.one (Data Axel plan Task 10, D-BOSS-130) = the health that counts as KH2's 1 HP, only in a boss fight with a burning floor, which leaves
--       him that much; nil anywhere else: the rules above as they are. With it, at that health or less: Second Chance and Damage Control do not help
--       (KH2: more than 1 HP; half of any damage, rounded up, is still 1), Once More lets nothing through (map damage: as it kills at 1 HP)
-- Attacker side:
--   Support.boost(kh2, bits, d74, lim) -> kh2, pct   Combo Boost / Air Combo Boost (EXE, the count EXE ground / EXE air): kh2 +
--       ceil(kh2 x pct / 100), pct = min(combo limit, d74) x 10 per copy. bits = the atkp row's byte +0x2E (gen/combat.lua
--       `boost`): 1 = a ground finisher (Combo Boost, ground limit), 2 = an air finisher (Air Combo Boost, air limit).
--       KH2 asks the row only, not whether Sora is in the air (read again 2026-12-15). DATA: only finishers have a bit (a303 / a304 / a314, a332 / a333 / a343; a form by
--       its own rows): KH2's text "Increases the damage of the finishing move ... relative to the number of hits in the
--       combo". 4 = a reaction command's attack (Reaction Boost, +0x222): pct = lim.reactionUp (nil = none), whatever the count. nil bits (a build made before support_a task 2) = no boost.
--   Support.defender_def(def, hp, max, defUp) -> def   Defender (EXE): the victim's Def + 3 per copy while hp <=
--       floor(max / 4) (the rounding down of max / 4: GUESS), before the stat clamp. Sora-vs-Sora hits only (the only damage on him that is KH2's formula).
--   Support.attack_limits(set, form, aircombo) -> Abil.limits table of an attacker: the limits his combo runs with (Loco's
--       limits_of): in a form Forms.limits; base Sora's Combo Plus etc. count only with kh2sora_feature_aircombo
local Params, Abil, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Abil = include("kh2sora/core/abil.lua")
	Forms = include("kh2sora/core/forms.lua")
	assert(Params and Abil and Forms, "kh2sora: support.lua deps failed to load")
else
	Params = require("kh2sora.core.params")
	Abil = require("kh2sora.core.abil")
	Forms = require("kh2sora.core.forms")
end

local Support = {}

local floor, ceil, min = math.floor, math.ceil, math.min
local BIT_GROUND, BIT_AIR, BIT_REACTION = 1, 2, 4 -- atkp +0x2E

-- Loco's damage modes -> the first KH2 motion id each plays (id = slot // 4; builder/gmod/slots.json flinch_f 42, airflinch_f 58,
-- blow_f 66, blow_f_land 70). Every other mode plays a motion outside onceMoreLo..Hi, or none of his damage motions.
local DAMAGE_MOTION = { flinch = 10, airflinch = 14, blow = 16, blowland = 17 }

function Support.damage_control(dmg, hp, max, ddc)
	if (ddc or 0) <= 0 or hp > floor(max * ddc) then return dmg end
	return floor((Params.defenseMasterRatio.value * dmg + 99) / 100)
end

function Support.in_combo(st)
	if st.queued then return true end
	local id = DAMAGE_MOTION[st.hurt_mode]
	return id ~= nil and id >= Params.onceMoreLo.value and id <= Params.onceMoreHi.value
end

function Support.survive(c)
	if c.dmg < c.hp then return c.dmg, nil end
	local one = c.one or 1
	if c.second and (c.hp0 or c.hp) > one then return math.max(c.hp - 1, 0), "second" end
	if c.once and c.in_combo and not (c.map and c.hp <= one) then return c.hp <= one and 0 or c.hp - 1, "once" end
	return c.dmg, nil
end

function Support.take(c)
	local ddc = not (c.one and c.hp <= c.one) and c.ddc or 0
	local dc = Support.damage_control(c.dmg, c.hp, c.max, ddc)
	local on = ddc > 0 and c.hp <= floor(c.max * ddc)
	if c.map and c.dmg >= c.max then return dc, nil, on and dc or nil end
	local out, what = Support.survive({ dmg = dc, hp = c.hp, hp0 = c.hp0, second = c.second, once = c.once, in_combo = c.in_combo, map = c.map, one = c.one })
	return out, what, on and dc or nil
end

function Support.whole(dmg, rest)
	local sum = dmg + (rest or 0)
	local n = floor(sum)
	return n, sum - n
end

function Support.boost(kh2, bits, d74, lim)
	local pct = 0
	if bits and lim then
		-- one Boost at most: the ground one first (the exe's order; no row of the data has both bits)
		if lim.comboUp > 0 and bit.band(bits, BIT_GROUND) ~= 0 then pct = min(lim.comboGround, d74 or 0) * lim.comboUp
		elseif lim.airComboUp > 0 and bit.band(bits, BIT_AIR) ~= 0 then pct = min(lim.comboAir, d74 or 0) * lim.airComboUp
		elseif (lim.reactionUp or 0) > 0 and bit.band(bits, BIT_REACTION) ~= 0 then pct = lim.reactionUp end
	end
	if pct <= 0 or kh2 <= 0 then return kh2, 0 end
	return kh2 + ceil(kh2 * pct / 100), pct
end

function Support.defender_def(def, hp, max, defUp)
	if (defUp or 0) > 0 and hp <= floor(max / 4) then return def + defUp end
	return def
end

function Support.attack_limits(set, form, aircombo)
	if form and form ~= 0 then return Forms.limits(form, set) end
	local l = Abil.limits(set)
	if not aircombo then
		l.comboGround, l.comboAir = Params.comboGround.value, Params.comboAir.value
	end
	return l
end

return Support
