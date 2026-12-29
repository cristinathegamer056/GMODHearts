-- KH2 Guard / Reflect (Phase 4): the pure rules. The state machine is core/loco.lua; the damage hook sv_hurt.lua.
-- Under GMod: local Guard = include("kh2sora/core/guard.lua").
--   Guard.window(mode, gfr, form, easy) -> "window" | "reflect" | nil   mode "guard": guardWinFrom <= GFR < guardWinTo -> "window" (form: its own window,
--                                                            core/forms.lua prty: Limit 1..35; EXE: an end is out);
--                                                            mode "reflect": 0 <= GFR < reflectWinTo -> "reflect"
--                                                            easy (kh2sora_feature_easyguard, ours): the Guard's window has no end, it blocks as long as the mode lasts
--   Guard.blockable(dmgtype, has_source) -> bool, why        why = "unblockable" (a DMG type in Guard.DMG.UNBLOCKABLE
--                                                            list) or "nosource" (world / trigger_hurt: no real source)
--   Guard.in_front(face_yaw, sora_xy, src_xy, deg) -> bool   within +-deg (nil = guardFrontDeg) of the facing. face_yaw: KH2 radians
--                                                            (core/movemath.lua: forward = (sin yaw, cos yaw)); the xy
--                                                            tables are {x, y} on the KH ground plane (x, KH z). Same
--                                                            spot (no direction) counts as in front.
--   Guard.slide_step(gfr) -> cm                              Reflect slide of the 2-GFR step starting at gfr
--   Guard.DMG                                                GMod DMG_* values (PUBLIC, GMod wiki Enums/DMG), copied so
--                                                            tests run without GMod
--   Guard.decide(state, dmg) -> "block" | "pass", kind, why, row  (guard task 4, sv_hurt.lua's damage hook)
--       state = {mode, gfr, inv, face, pos, air, form, easy}: Loco mode name, its GFR (nil = no Loco state), guard_inv (KH frames
--       left), face = KH2 yaw, pos = {x, y} on the KH ground plane, air = an airborne mode.
--       dmg = {type, has_source, src = {x, y} | nil (nil = no position: counts as in front), magic = an attack of KH2's Type 1}.
--       A Type 1 attack (DATA atkp Type: a finisher such as Guard Break 876, every spell) meets no Guard, Reflect or deflect window (rows
--       161 / 162 are Type 2): pass "magic" (EXE table EXE, tests EXE: Type 1 meets Type 3 only = the
--       Reflect spell and the Aerial Recovery bubble). The 80 frames (inv / queued) refuse it like any hit.
--       Order (as Loco's apply_block): not blockable -> pass "unblockable" / "nosource" (but inv > 0 with a real source ->
--       block "invuln", any damage type: fix round 1); the Reflect window, any side (atkp 162) ->
--       block "reflect"; the Guard window, front (atkp 161) -> block "window"; a swing's deflect window -> its kind; inv > 0 ->
--       block "invuln" (any side: +0xD70 > 0 refuses the hurt, EXE). The windows come before the 80 frames: two
--       attacks meet (EXE) without any look at +0xD70, so a Guard put up again inside them deflects
--       in full and has 80 new ones (decided, 2026-12-28, Sephiroth's fast blows: it did nothing here and he stood open after it); no window -> pass "air" (airborne) / "nowindow"; else pass "back".
--       state.queued (abila guard review I1) = KH frames left of the 80 of a full deflect the move step has not taken yet
--       (KH2 sets +0xD70 in the deflect itself, EXE): any hit with a real source that would pass is "invuln"; a
--       front hit in the window stays "window" (it still repels, as before).
--   Guard.should_queue(kind, tick, last_tick, pending) -> bool   queue a block for the Loco only for a "window" block
--       (the Reflect cut in; "reflect" / "invuln" change nothing in the Loco), the first one of a tick (shotgun
--       pellets), and not while an earlier one still waits for its move step (no doubled 80 frames)
--   Deflects outside the Guard (abilities_a task 5; rules EXE, guesses2-ghidra 10):
--       state.deflect = the atkp ids of the Power-0 Type-2 windows Sora's swing is in (Blade.deflect_hands, file order), nil =
--       none. The first row whose cone (Guard.ROWS, DATA atkp Range) holds the source blocks; row = its id:
--         161: +-120, RefactSelf 1 = the full Guard deflect -> "window" (queued: the Loco cuts the swing into the Reflect,
--              80 frames, the system.11 spark with BlockSeq). Flash Step 22..30.
--         162: all round, RefactSelf 2 = the spark only -> "deflect" (the move goes on, no 80 frames, no BlockSeq; the
--              system.13 spark with SparkSeq: Guard.should_spark). Guard Break 5..42, Flash Step 17..22.
--       No row holds it -> pass "back". Both rows at once: file order (GUESS-light; no KH2 motion has it, Flash Step: 162 ends at 22 as 161 starts).
--       Guard.repels("deflect", ...) = as "window"; Guard.should_queue("deflect", ...) = false.
--   Guard.should_spark(kind, tick, last_tick) -> bool        a block by atkp 162 (a "deflect", or "reflect" = A321's own window)
--       shows system.13, once a tick (pellets)
--   Guard.repels(kind, dmgtype, combo) -> bool               a blocked melee hit (DMG_CLUB / DMG_SLASH, or a KH2 combo
--       swing from sv_combat.lua: combo true) in the Guard / Reflect window repels the attacker (decided s7, KH2's
--       RefactOther repel). "invuln" does not: the hit just does not land.
local Params, Forms
if include then
	Params = include("kh2sora/core/params.lua")
	Forms = include("kh2sora/core/forms.lua")
else
	Params = require("kh2sora.core.params")
	Forms = require("kh2sora.core.forms")
end
local band, bor = bit.band, bit.bor

local Guard = {}

local function P(k)
	return Params[k].value
end

-- PUBLIC GMod wiki Enums/DMG
Guard.DMG = { GENERIC = 0, CRUSH = 1, BULLET = 2, SLASH = 4, BURN = 8, FALL = 32, BLAST = 64, CLUB = 128,
	DROWN = 16384, PARALYZE = 32768, NERVEGAS = 65536, POISON = 131072, RADIATION = 262144, DROWNRECOVER = 524288,
	ACID = 1048576, SLOWBURN = 2097152, DISSOLVE = 67108864, BUCKSHOT = 536870912 }

-- our rule (plan Global Constraints): none of these bits may be set.
local D = Guard.DMG
Guard.UNBLOCKABLE = bor(D.BLAST, D.BURN, D.SLOWBURN, D.FALL, D.DROWN, D.DROWNRECOVER, D.RADIATION, D.POISON,
	D.NERVEGAS, D.ACID, D.DISSOLVE, D.PARALYZE)

function Guard.window(mode, gfr, form, easy)
	if mode == "guard" then
		local from = Forms.param(form, "guardWinFrom") or P("guardWinFrom")
		if gfr >= from and (easy or gfr < (Forms.param(form, "guardWinTo") or P("guardWinTo"))) then return "window" end
	elseif mode == "reflect" then
		if gfr >= 0 and gfr < P("reflectWinTo") then return "reflect" end
	end
	return nil
end

function Guard.blockable(dmgtype, has_source)
	if band(dmgtype or 0, Guard.UNBLOCKABLE) ~= 0 then return false, "unblockable" end
	if not has_source then return false, "nosource" end
	return true
end

-- DATA 00battle atkp: Range (the cone) and RefactSelf (1 = the full Guard deflect, 2 = the spark only), by row
Guard.ROWS = { [161] = { cone = "guardFrontDeg", kind = "window" }, [162] = { cone = "deflectFrontDeg", kind = "deflect" },
	-- anti task 6: Anti Form's F332 / F333 (DATA RefactSelf 2; Range 0 = no cone at all, EXE: all round, as 180)
	[455] = { cone = "deflectFrontDeg", kind = "deflect" },
	-- abilities_c: Magnet Burst's body window 20..70 (DATA atkp 406: Type 2, RefactSelf 2, Range 0, column for column 455's)
	[406] = { cone = "deflectFrontDeg", kind = "deflect" } }

function Guard.in_front(face_yaw, sora, src, deg)
	local dx, dy = src.x - sora.x, src.y - sora.y
	if dx * dx + dy * dy < 1e-9 then return true end
	local len = math.sqrt(dx * dx + dy * dy)
	local dot = (math.sin(face_yaw) * dx + math.cos(face_yaw) * dy) / len
	return dot >= math.cos(math.rad(deg or P("guardFrontDeg"))) - 1e-9
end

local function judge(state, dmg)
	if dmg.magic then
		if dmg.has_source and (state.inv or 0) > 0 then return "block", "invuln" end
		return "pass", nil, "magic"
	end
	local ok, why = Guard.blockable(dmg.type, dmg.has_source)
	if not ok then
		-- fix round 1 (project decision): +0xD70 > 0 refuses every "can be hurt" check (EXE), so in
		-- the 80 frames any hit with a real source is taken away, blast / fire included; sourceless hazards still pass
		if dmg.has_source and (state.inv or 0) > 0 then return "block", "invuln" end
		return "pass", nil, why
	end
	local w = state.gfr ~= nil and Guard.window(state.mode, state.gfr, state.form, state.easy) or nil
	local function reaches(row)
		return dmg.src == nil or Guard.in_front(state.face or 0, state.pos, dmg.src, P(Guard.ROWS[row].cone))
	end
	if w == "reflect" and reaches(162) then return "block", "reflect" end
	if w == "window" and reaches(161) then return "block", "window" end -- (also in the 80 frames: a new full deflect, header)
	for _, row in ipairs(state.deflect or {}) do -- abilities_a task 5: the deflect windows of the swing playing (sv_hurt computes them)
		if Guard.ROWS[row] and reaches(row) then return "block", Guard.ROWS[row].kind, nil, row end
	end
	if (state.inv or 0) > 0 then return "block", "invuln" end
	if state.deflect then return "pass", nil, "back" end
	if not w then return "pass", nil, state.air and "air" or "nowindow" end
	return "pass", nil, "back"
end

function Guard.decide(state, dmg)
	local r, kind, why, row = judge(state, dmg)
	if r == "pass" and dmg.has_source and (state.queued or 0) > 0 then return "block", "invuln" end
	return r, kind, why, row
end

function Guard.should_queue(kind, tick, last_tick, pending)
	return kind == "window" and tick ~= last_tick and not pending
end

function Guard.should_spark(kind, tick, last_tick)
	return (kind == "deflect" or kind == "reflect") and tick ~= last_tick
end

-- KH2's rule when two attacks meet, for the owner of the first (EXE; read again s9): self = his row's RefactSelf, other =
-- the other attack's RefactOther (DATA: 0 for all of Sora's blocks, 124 / 161 / 162), air = he is in the air.
-- "spark" = nothing happens to him, his move goes on; "rebound" = A320 / A350; "deflect" = the full Guard deflect. nil = no data.
-- (KH2 also takes the rebound for two state flags not traced: action +0xC bit 1 and +0x18C bit 6.)
function Guard.clash(self, other, air)
	if not self then return nil end
	if self == 2 or other == 2 then return "spark" end
	if air or (self == 0 and other == 0) then return "rebound" end
	return "deflect"
end

local MELEE = bor(D.CLUB, D.SLASH)
function Guard.repels(kind, dmgtype, combo)
	if kind ~= "window" and kind ~= "reflect" and kind ~= "deflect" then return false end
	return combo == true or band(dmgtype or 0, MELEE) ~= 0
end

function Guard.slide_step(gfr)
	local v, k = P("reflectSlide"), P("reflectSlideDecay")
	return v * k ^ gfr + v * k ^ (gfr + 1)
end

return Guard
