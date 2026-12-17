-- KH2 Aerial Recovery (A212, mset slot 162): the pure rules. The state machine part is Loco's `airrecover` mode
-- (core/loco.lua header "Aerial Recovery"). No GMod globals.
-- Under GMod: local AerialRec = include("kh2sora/core/aerialrec.lua").
--   AerialRec.gate(mode, gfr, on, after) -> ok, why     (after = the form's aerialRecAfter, master task 7: Master 8; nil = Params)
--     The trigger (EXE): only in the airborne blow (mode "blow"; not blowland, airflinch or a ground flinch),
--     the blow's GFR >= aerialRecAfter (DATA plyr BlowRecoveryTime 16; EXE +0x110 >=) on the press step, and the
--     feature + ability on (`on`). No buffer: a refused press is lost. why = "off" | "mode" | "early" (checked in that
--     order), nil when ok.
--   AerialRec.no_hit_left(gfr) -> GFR
--     A212's NO_HIT (DATA P_EX100.mset slot 162 range 27, 0 <= GFR < aerialRecNoHitEnd: EXE) as Loco's state.iframes
--     ("GFR left", like the roll's): max(0, aerialRecNoHitEnd - gfr). Loco.hit refuses while it is > 0, so a hit seen
--     at the state's GFR < 16 is ignored and one at 16+ lands.
--   AerialRec.parry_window(mode, gfr) -> bool
--     The parry bubble (aerial recovery task 3): mode "airrecover", 0 <= GFR < aerialRecParryEnd (16, the NO_HIT range).
--   AerialRec.parry(state, dmg) -> "repel" | nil, why
--     state {mode, gfr}; dmg {type, has_source, combo, dist} (dist = KH cm from the bubble centre to the source, nil =
--     unknown). A melee hit (Guard.repels: DMG_CLUB / DMG_SLASH or a combo swing) from a real source, blockable (Guard's
--     rule), within aerialRecParryR of the centre: "repel" (the hit is taken away by the iframes anyway; the attacker is
--     pushed away). Anything else nil, why = "nowindow" | "unblockable" | "nosource" | "notmelee" | "far" (checked in that
--     order). All-round: there is no facing input. The bubble (R 80 / Y 102.62) is a GUESS, the repel as the Guard's.
local Params, Guard
if include then
	Params = include("kh2sora/core/params.lua")
	Guard = include("kh2sora/core/guard.lua")
else
	Params = require("kh2sora.core.params")
	Guard = require("kh2sora.core.guard")
end

local AerialRec = {}

local function P(k)
	return Params[k].value
end

function AerialRec.gate(mode, gfr, on, after)
	if not on then
		return false, "off"
	end
	if mode ~= "blow" then
		return false, "mode"
	end
	if (gfr or 0) < (after or P("aerialRecAfter")) then
		return false, "early"
	end
	return true, nil
end

function AerialRec.no_hit_left(gfr)
	return math.max(0, P("aerialRecNoHitEnd") - (gfr or 0))
end

function AerialRec.parry_window(mode, gfr)
	return mode == "airrecover" and (gfr or 0) >= 0 and (gfr or 0) < P("aerialRecParryEnd") -- a range-10 window: its end is out (EXE)
end

-- state.r (formroot): the drive-in's / the form entry's own sphere of the same atkp 124 (KH cm), open over the whole motion
function AerialRec.parry(state, dmg)
	if not state.r and not AerialRec.parry_window(state.mode, state.gfr) then return nil, "nowindow" end
	local ok, why = Guard.blockable(dmg.type, dmg.has_source)
	if not ok then return nil, why end
	if not Guard.repels("window", dmg.type, dmg.combo == true) then return nil, "notmelee" end
	if dmg.dist == nil or dmg.dist > (state.r or P("aerialRecParryR")) then return nil, "far" end
	return "repel"
end

return AerialRec
