-- Which KH2 motion Sora plays, at which frame, and the cross-fade into it. Pure: no GMod globals.
-- Under GMod: local AnimPick = include("kh2sora/core/animpick.lua").
--
-- Port of Dusklight Hearts (read-only), base Sora locomotion only (the motions core/loco.lua has):
--   core/anim_rule_locomotion.cpp  the slots (idle 2 / walk 7 / run 11 / jump 14 / fall 18 / land 22 = slots.json),
--                                  jump loops from 8, fall from 12, land a one-shot (kJumpLoopFrom / kFallLoopFrom).
--                                  Its walk / run RATE matching to Link's speed is not ported: KH2's speed is two-level
--                                  (EXE) and its loops play at rate 1 (KH2 clock = Loco's ModeGFR).
--   core/kh2blend.cpp fade()       the cross-fade per motion change (the rows for motions 0..5).
--   core/anim.cpp 131-139          walk <-> run keep the cycle's phase (KH2 EXE); anything else starts at 0.
-- Every number is a Params row (anim* / blend*, tagged DATA / EXE / GUESS).
--
-- Frame model: a motion of L GFR is baked as L + 1 poses, so Source cycle c = frame / L. Loops wrap: idle / walk / run
-- whole (frame L = frame 0), jump to GFR 8, fall to GFR 12; land holds its last frame (cycle 1).
-- The fade is played by the sequence's fade-in: the models carry each motion as `<name>` (fade-in 0 = a cut) and
-- `<name>_b8` / `<name>_b16` (fade-in 8 / 16 GFR) (builder/gmod/qc.py). pick() returns the name to play.
--
-- API
--   AnimPick.MODES / mode_name(id) / mode_id(name): core/loco_pack.lua's (NetworkVar Mode = 1..11, 0 = none)
--   AnimPick.length(name) -> GFR
--   AnimPick.fade(from, to, walkoff[, form]) -> frames (0 = a cut), src     (from nil = nothing played yet)
--   AnimPick.pick(state) -> { seq, base, cycle, frame, blend_gfr, src }
--     state = { mode = name|nil, gfr = GFR in the mode, frac = 0..1 sub-GFR (optional),
--               from = the mode before this one (optional), walkoff = bool, phase0 = cycle the motion started at }
--     Phase 2: mode roll plays "roll"; flinch / airflinch / blow / blowland play state.anim (flinch_f, blow_b_land...).
--     Phase 3: attack / airattack play state.anim = the swing ("a300".."a333"), blend 0, frame = gfr + frac, once.
--     Guard task 5: guard / reflect play "guard" / "reflect" (slots 692 / 168), once, a cut in, frame = gfr + frac.
--   AnimPick.set_attack(motion) the swings' lengths: gen/combat.lua's motion table (only aNNN and, magic task 7, mNNN keys are taken)
--     s7: state.battle = KH2's battle mode (core/bstance.lua): idle / walk / run play bidle / bwalk / brun (slots 0 / 4 /
--     8); state.t0 = motion time at a variant switch (subtracted). A swing -> idle is a cut (EXE).
--   Drive Forms (drive task 6): AnimPick.set_form(form, seq_rows) = gen/forms.lua <form>.seq (name -> { frames, loop },
--     loop = frames: once through, else the loop GFR; DATA <form>.mset via the bake); nil rows = none. AnimPick.length(name,
--     form) / AnimPick.frame(name, t, form) use the form's row first, else the base row (form nil / 0 = base, main).
--     state.form (pick) / track's 9th argument = the form drawn (KS_form). Loco mode drive plays "drivein" (A120, slot 210),
--     mode entry plays "entry" (A121, the form's slot 215), mode jump with anim "hjump" plays "hjump" (B003 / slot 806,
--     Loco's request.anim when s.hjump). Base rows: Params animDriveIn* / animHJump* / animEntryLen (Task 1 pins).
--   AnimPick.new() -> tracker ; AnimPick.track(tr, mode, gfr, frac, anim[, battle, recovery, mseq, form]) -> pick result
--   AnimPick.alias(name, has) -> name   (master task 5; has(name) = the drawn model has the sequence)
--     The tracker sees the mode over time and fills from / walkoff / phase0 at each change. A fall entered from a
--     ground mode is a walk-off (core/loco.lua: the only way to Fall from the ground).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local Pack
if include then
	Pack = include("kh2sora/core/loco_pack.lua")
	assert(Pack, "kh2sora: loco_pack.lua failed to load")
else
	Pack = require("kh2sora.core.loco_pack")
end

local BStance
if include then
	BStance = include("kh2sora/core/bstance.lua")
	assert(BStance, "kh2sora: bstance.lua failed to load")
else
	BStance = require("kh2sora.core.bstance")
end

local Board
if include then
	Board = include("kh2sora/core/board.lua")
	assert(Board, "kh2sora: board.lua failed to load")
else
	Board = require("kh2sora.core.board")
end

local floor = math.floor

local AnimPick = {}

local function P(k) -- a Params row, or the number itself (core/board.lua)
	return type(k) == "number" and k or Params[k].value
end

-- The Mode NetworkVar encoding belongs to core/loco_pack.lua (project decision): re-exported, no table of our own.
AnimPick.MODES = Pack.MODES
AnimPick.mode_name = Pack.mode_name
AnimPick.mode_id = Pack.mode_id

-- length (GFR) and loop frame (nil = one-shot) per motion
local MOTION = {
	idle = { len = "animIdleLen", loop = 0 },
	walk = { len = "animWalkLen", loop = 0 },
	run = { len = "animRunLen", loop = 0 },
	-- s7: the battle variants (slots 0 / 4 / 8), played in KH2's battle mode (state.battle, core/bstance.lua)
	bidle = { len = "animBIdleLen", loop = 0 },
	bwalk = { len = "animBWalkLen", loop = 0 },
	brun = { len = "animBRunLen", loop = 0 },
	nwalk = { len = "animNWalkLen", loop = 0 }, nrun = { len = "animNRunLen", loop = 0 }, -- empty hands (slots 6 / 10)
	jump = { len = "animJumpLen", loop = "animJumpLoop" },
	fall = { len = "animFallLen", loop = "animFallLoop" },
	land = { len = "landFrames" },
	-- Phase 2 Task 6: Dodge Roll and the hurt motions. One-shots, except the blow's air loop (animpick loops it; the qc
	-- does not). Lengths: roll = Params rollFrames, flinch = flinchFrames, airflinch = airFlinchFrames; the blow ones are
	-- Params rows too (blowFFrames / blowBFrames / blowFLandFrames / blowBLandFrames and the loop rows).
	roll = { len = "rollFrames" },
	flinch_f = { len = "flinchFrames" }, flinch_f_low = { len = "flinchFrames" },
	flinch_b = { len = "flinchFrames" }, flinch_b_low = { len = "flinchFrames" },
	airflinch_f = { len = "airFlinchFrames" }, airflinch_b = { len = "airFlinchFrames" },
	-- DATA P_EX100.mset A210 / A213 / A211 / A214 (Ref 8.4): lengths 28 / 26 / 50 / 52; blow loops from GFR 8 / 6.
	blow_f = { len = "blowFFrames", loop = "blowFLoop" }, blow_b = { len = "blowBFrames", loop = "blowBLoop" },
	blow_f_land = { len = "blowFLandFrames" }, blow_b_land = { len = "blowBLandFrames" },
}

-- Loco modes that carry their motion name in state.anim (core/loco.lua request.anim / state.anim)
local ANIM_MODES = { flinch = true, airflinch = true, blow = true, blowland = true } -- (airwall: its motion has the mode's own name)
-- motions that start with a cut (blend 0): KH2 EXE(.., blend 0) style for the roll (EXE, as the jump);
-- GUESS-light for the hurt ones (KH2Dusk kh2hurt plays them as a fresh request on its own clock, no blend; indirect)
local CUTS = { roll = true, flinch_f = true, flinch_f_low = true, flinch_b = true, flinch_b_low = true,
	airflinch_f = true, airflinch_b = true, blow_f = true, blow_b = true, blow_f_land = true, blow_b_land = true }

-- guard task 5: the Guard (mode guard, slot 692 = motion 173, ptya A322 id 11) and its Reflect (mode reflect, slot 168 =
-- motion 42 AUTO_GUARD), built by the converter (builder/gmod/slots.json). One-shots at the Loco GFR (frame = gfr, the
-- end holds), no battle variant. Blends (Dusklight core/kh2blend.cpp, its exe reads): both start with a cut; idle after
-- them is a cut (their queue(0, 0)); walk / run out of their free range keep fade()'s loop blend 8 (EXE).
MOTION.guard = { len = "guardFrames" }
MOTION.reflect = { len = "reflectFrames" }
-- fx plan task 6: the wall rebound of a swing that touched the world, EXE: motion 41 = slot 164 A320 on the ground
-- (mode wall, 60 GFR, then idle), motion 43 = slot 172 A350 in the air (mode airwall, 40 GFR, then Fall). One-shots, a cut in
-- (EXE(ctl, motion, 0, 0)), their queue (EXE(ctl, 0 / 4, 0, 0, 0)) is a cut too.
MOTION.wall = { len = "wallFrames" }
MOTION.airwall = { len = "airWallFrames" }
-- items task 3: A110 (mode item, slot 38; Final Form's slot 36), once through. The cuts are GUESS: the command's blend is not read
MOTION.item = { len = "itemFrames" }
-- aerialrec task 1: Aerial Recovery (mode airrecover, slot 162 = A212 = motion 40, EXE). Once through at
-- the Loco GFR, no battle variant, no root motion. A cut in (Dusklight core/kh2blend.cpp M_RECOVER f(0, ...)) and a cut
-- into Fall at its end (EXE queue(4, 0): blend 0), both from its exe reads.
MOTION.airrecover = { len = "aerialRecFrames" }
-- drive task 6: High Jump (slot 806, loops from 34 like A003 from 8), the drive-in A120 (slot 210; Loco leaves it at
-- Params driveSwap), the form's entry A121 (slot 215, once through)
MOTION.hjump = { len = "animHJumpLen", loop = "animHJumpLoop" }
MOTION.drivein = { len = "animDriveInLen", loop = "animDriveInLoop" }
MOTION.entry = { len = "animEntryLen" }
-- master task 4: the Aerial Dodge (mode adodge, A160 = motion 202, slot 810), loops from GFR 4; a cut in (EXE plays it
-- with blend 0), then Fall with the loop blend as out of a jump (Dusklight core/kh2blend.cpp M_DODGE)
MOTION.a160 = { len = "airDodgeFrames", loop = "airDodgeLoop" }
-- wisdom task 6: Quick Run (modes qrun / qrun_end; A150 = motion 203, A151 = 204, slots 814 / 818). A150 loops whole; a cut in (GUESS:
-- EXE plays it as the roll's EXE), A151 with blend 8 (EXE)
MOTION.qrun = { len = "qrunFrames", loop = 0 }
MOTION.qrun_end = { len = "qrunEndFrames" }
CUTS.qrun = true
-- final task 4: the Glide (modes glide / hover; motions 205..208, slots 822 / 826 / 830 / 834, Final's 820..832): loops, blend 16 in, between
-- each other and out into Fall (EXE). A lean is a new motion inside one mode: from its frame 0
MOTION.glide = { len = "glideFrames", loop = 0 }
MOTION.glide_l = { len = "glideFrames", loop = 0 }
MOTION.glide_r = { len = "glideFrames", loop = 0 }
MOTION.hover = { len = "glideHoverFrames", loop = 0 }
-- ledge grab (modes hang / climb, motions 7 / 8 = A100 / A101): cuts in (EXE), Fall after the climb queued with blend 0,
-- after a drop blend 16 (EXE)
MOTION.hang = { len = "hangFrames", loop = "hangLoop" }
MOTION.climb = { len = "climbFrames" }
-- onto the tram (modes leap / leapon; core/leap.lua, D-TOWN-22): the tram's own motions of him, cuts in (its script: obj_motion_capture with blend 0), then Fall as out of a jump
MOTION.leap = { len = "leapFrames", loop = "leapLoop" }
MOTION.leapon = { len = "leapOnFrames", loop = "leapOnLoop" }
CUTS.leap, CUTS.leapon = true, true
-- the skateboard (core/board.lua): each mode is its motion's own name, fades Board.blend. The board's model plays the same names
for m, r in pairs(Board.MOTION) do MOTION[m] = { len = r.frames, loop = r.loop } end
local GLIDE = { glide = true, glide_l = true, glide_r = true, hover = true }
-- master task 5: a viewer without the form's body draws base Sora, whose model lacks these motions: the nearest base one
-- (GUESS: a334 = KH2's D332 / motion 185 / slot 740, a floating swing -> A330)
-- (a base model built before Quick Run lacks it: the run / the idle pose, GUESS)
-- (and before the Glide: Fall, GUESS)
AnimPick.FALLBACK = { a334 = "a330", qrun = "run", qrun_end = "idle", glide = "fall", glide_l = "fall", glide_r = "fall", hover = "fall", hang = "fall", climb = "fall", leap = "jump", leapon = "jump" }
-- (and before the skateboard: ours. He stands on it, runs while he pushes, and is in the air as in any jump)
for m, r in pairs(Board.MOTION) do AnimPick.FALLBACK[m] = r.at == "air" and "fall" or "idle" end
AnimPick.FALLBACK.board_push, AnimPick.FALLBACK.board_jump, AnimPick.FALLBACK.board_land = "run", "jump", "land"
-- the Loco modes whose motion is not named like the mode
local MODE_MOTION = { drive = "drivein", entry = "entry", adodge = "a160" }
-- a form's rows: form id -> name -> { frames, loop }
local FORMS = {}

-- recovery work (kh2sora_feature_recovery, default 1): KH2's stance-switch motion A010 (motion 6). EXE (read,
-- kb_core.c; Dusklight core/stancemove.hpp): when idle (motion 0) is asked and the variant class of the slot PLAYING
-- (ctl +0x30 = slot & 3, written by EXE for every motion; 0 / 1 battle, 2 / 3 field) differs from the class of
-- the idle slot it resolves to, KH2 plays A010 with blend 0 (EXE(ctl, 6, 0, 0): a cut) and queues {idle, blend
-- 0} behind it (EXE pops it at A010's end, again through EXE). Battle mode -> slot 24 "a010_24" (26
-- GFR, field -> battle), field -> slot 27 "a010_27" (70 GFR, battle -> field). A010 has range 2 only (DATA
-- P_EX100.mset): standing still never re-asks idle (it plays to its end); the stick (walk / run, loop blend 8) and the
-- commands (swing, guard, roll, jump) cut it. One-shots, no battle variant, no root motion (DATA sora_motion.bin).
MOTION.a010_24 = { len = "animA010InLen" }
MOTION.a010_27 = { len = "animA010OutLen" }
local A010 = { a010_24 = true, a010_27 = true }
-- variant class per motion: DATA builder/gmod/slots.json (P_EX100 slot = motion x 4 + variant), class = slot & 3 < 2
-- (EXE). Land 22 / roll 838 / hurt 42.. are the only variant of their motion in the pose bake (re-measured:
-- no 20 / 836 / 40), so KH2's resolver (EXE) plays the same slot in battle mode.
local SLOT = { idle = 2, walk = 7, run = 11, jump = 14, fall = 18, land = 22, roll = 838,
	flinch_f = 42, flinch_f_low = 46, flinch_b = 50, flinch_b_low = 54, airflinch_f = 58, airflinch_b = 62,
	blow_f = 66, blow_f_land = 70, blow_b = 74, blow_b_land = 78,
	a300 = 604, a301 = 608, a302 = 612, a303 = 616, a304 = 620, a330 = 724, a331 = 728, a332 = 732, a333 = 736,
	a340 = 764, a341 = 768, a343 = 776, a345 = 784, -- aircombo2 task 5: the air ability swings (DATA slots.json)
	a311 = 648, a312 = 652, a313 = 656, a314 = 660, a318 = 676, -- abilities_a task 6: the ground ability swings (DATA slots.json)
	a315 = 664, a319 = 680, -- abilities_b task 7: Explosion, Vicinity Break (DATA slots.json)
	a310 = 644, a316 = 668, a320 = 684, a321 = 688, a342 = 772, a346 = 788, -- abilities_c: Upper Slash .. Magnet Burst (DATA slots.json)
	guard = 692, reflect = 168, airrecover = 162, wall = 164, airwall = 172, item = 38, bidle = 0, bwalk = 4, brun = 8, nwalk = 6, nrun = 10, a010_24 = 24, a010_27 = 27,
	-- drive task 2 (DATA slots.json): drive-in P_EX100.mset 210, High Jump 806, form entry P_EX100_BTLF.mset 215 (played only with kh2sora_feature_drive 1)
	drivein = 210, hjump = 806, entry = 215,
	-- master task 2 (DATA slots.json): D332 P_EX100_TRIF.mset 740, A160 Aerial Dodge 810 (base and Master)
	a334 = 740, a160 = 810,
	-- wisdom task 3 (DATA slots.json): Quick Run A150 / A151 (P_EX100.mset and P_EX100_MAGF.mset 814 / 818)
	qrun = 814, qrun_end = 818,
	-- final task 4 (DATA slots.json): the Glide, P_EX100.mset (Final's own are 820 / 824 / 828 / 832)
	hang = 30, climb = 34, -- ledge grab (DATA slots.json)
	glide = 822, glide_l = 826, glide_r = 830, hover = 834,
	-- magic task 4 (DATA slots.json, mset slot = motion x 4): the cast motions (played only with kh2sora_feature_magic 1)
	m056 = 224, m057 = 228, m058 = 232, m059 = 236, m060 = 240, m061 = 244, m062 = 248, m063 = 252, m064 = 256, m065 = 260,
	m067 = 268,
	m068 = 272, m070 = 280, m071 = 284, m072 = 288, m073 = 292, -- magic 2 task 1
	-- limit task 4 (DATA slots.json): the Limit commands' motions, P_EX100_KH1F.mset only (played only in Limit Form)
	k400 = 844, k401 = 848, k402 = 852, k410 = 884, k411 = 888, k412 = 892, k413 = 896, k414 = 900, k415 = 904, k416 = 908,
	k420 = 924, k421 = 928, k422 = 932, k423 = 936, k430 = 964, k431 = 968, k432 = 972, k433 = 976, k434 = 980, k435 = 984,
	k436 = 988, k437 = 992,
	a870 = 1700 } -- Trinity Limit alone (DATA slots.json)
local GUARD_IN = { a160 = "EXE JUMP jump command, blend 0 (Dusklight kh2blend.cpp M_DODGE)",
	 guard = "EXE attack start (ptya Guard A322 = 173, BlendTime 0)",
	reflect = "EXE guard reaction (blend 0)",
	airrecover = "EXE Aerial Recovery, blend 0 (Dusklight kh2blend.cpp)",
	item = "GUESS: an item's motion starts with a cut, as the other commands",
	wall = "EXE(ctl, 41, 0, 0)", airwall = "EXE(ctl, 43)" }
GUARD_IN.hang, GUARD_IN.climb = "EXE motion 7, blend 0", "EXE motion 8, blend 0"
local GUARD_OUT = { guard = "EXE queue(ptya next, ptya +0x38 = 0.0)", reflect = "EXE queue(0, 0)",
	item = "GUESS: the idle queued with blend 0, as after the other commands",
	wall = "EXE queue(0, 0, 0, 0)" }
-- -> frames, src for a change into / out of the Guard's motions; nil = not one (fade() goes on)
local function guard_fade(from, to)
	if GUARD_IN[to] then return 0, GUARD_IN[to] end
	if (to == "idle" or to == "bidle") and GUARD_OUT[from] then return 0, GUARD_OUT[from] end
	if to == "fall" and from == "airwall" then return 0, "EXE queue(4, 0, 0, 0)" end
	if to == "fall" and from == "climb" then return 0, "EXE queue(4, blend 0)" end
	if to == "fall" and from == "hang" then return P("blendLong"), "EXE motion 4, EXE" end
	if to == "fall" and from == "airrecover" then return 0, "EXE queue(4, 0)" end
	return nil
end

-- Phase 3 Task 10: the swings (a300..a304 ground, a330..a333 air), modes attack / airattack with the swing's name in
-- state.anim (core/loco.lua request.anim = state.atk; live: the NetworkVar KS_atk as a name). Their lengths are the
-- combat data's motion frames (gen/combat.lua motion[name].frames, KH2-derived, git-ignored; DATA Ref 29), handed in
-- by AnimPick.set_attack. Once through (the converter bakes them without a loop): the end holds. Every swing starts
-- with a cut. No data / unknown name -> idle. Only the swing / cast names (a3NN, mNNN; A160 is the Aerial Dodge, a loop) are taken: the combat data also holds idle,
-- jump, land, roll... (Combo's free frames), which keep their own rows here (loops, lengths, blends).
local ATK_MODES = { attack = true, airattack = true, cast = true, limit = true, airlimit = true, trinity = true } -- cast (magic task 7), limit (limit task 7: k4NN, only in the form's rows): a spell's motion m056..m067, the same rules
local ATTACK = {} -- swing name -> length (GFR)

function AnimPick.set_attack(motion)
	ATTACK = {}
	for name, m in pairs(motion or {}) do
		local n = type(name) == "string" and string.lower(name) or ""
		if (n:match("^a3%d%d$") or n:match("^m%d%d%d$") or n == "a870") and type(m) == "table" and type(m.frames) == "number" and m.frames > 0 then
			ATTACK[n] = m.frames
		end
	end
end

local IDLE = { idle = true, bidle = true }
-- a swing of the base data, or (master task 5) one only the form has (Master's a334)
local function swing(name, form)
	local t = form and form ~= 0 and FORMS[form]
	return ATTACK[name] ~= nil or (t ~= nil and t[name] ~= nil and (string.match(name, "^a3%d%d$") or string.match(name, "^k4%d%d$")) ~= nil)
end

-- the motion for a Loco state: state.anim in a hurt / swing mode, else the mode (its battle variant in battle); nil when
-- unknown
local function motion_of(mode, anim, battle, form, empty)
	if MODE_MOTION[mode] then
		return MODE_MOTION[mode]
	end
	if mode == "jump" and anim == "hjump" then
		return "hjump" -- drive task 6: the High Jump's motion (Loco request.anim; feature off: never asked)
	end
	if mode == "glide" then
		return anim and GLIDE[anim] and anim or "glide" -- final task 4: the lean
	end
	if ATK_MODES[mode] then
		if anim and swing(anim, form) then return anim end
		-- no such motion (a form's own swing just after the Revert, review F1): the air pose, never a missing motion
		return (mode == "airattack" or mode == "airlimit" or mode == "trinity") and "fall" or nil
	end
	if ANIM_MODES[mode] then
		return MOTION[anim] and anim or nil
	end
	if not (MOTION[mode] or swing(mode, form)) then return nil end
	return BStance.motion(mode, battle, empty) -- a motion name (the tracker passes those)
end

-- the P_EX100 slot a motion is baked from (= builder/gmod/slots.json; tests/test_recovery.lua cross-checks), nil = none
function AnimPick.slot(name)
	return name and SLOT[name] or nil
end

local LOCO_SLOT = { idle = true, walk = true, run = true, bidle = true, bwalk = true, brun = true, nwalk = true, nrun = true }
-- "battle" / "field" (the variant class of the motion's slot), nil = unknown
-- form: its own set's variant (DATA P_EX100_{BTLF,MAGF,KH1F,TRIF,ULTF,HTLF}.mset): idle / walk / run are the battle slots only (no field
-- stand: slot 0), Final and Anti have nothing but battle slots (Land 20, hurt 40.. instead of 22, 42..)
local ALL_BATTLE = { [5] = true, [6] = true } -- Final, Anti
function AnimPick.class(name, form)
	local s = name and SLOT[name]
	if not s then return nil end
	if form and form ~= 0 and (ALL_BATTLE[form] or LOCO_SLOT[name]) then return "battle" end
	return s % 4 < 2 and "battle" or "field"
end

-- EXE: the A010 to play when `want` is asked while `cur` plays, or nil (play `want`)
function AnimPick.recovery(cur, want, form)
	if not IDLE[want] then return nil end
	local cc, wc = AnimPick.class(cur, form), AnimPick.class(want, form)
	if cc == nil or wc == nil or cc == wc then return nil end
	return wc == "battle" and "a010_24" or "a010_27"
end

-- the motion a model plays for `name`: itself, else its FALLBACK when the model has that (has(name) -> bool), else itself
-- anti task 6: a reaction the drawn body lacks = its small front flinch (GUESS: Anti's mset has no large damage, stun or tornado)
function AnimPick.alias(name, has)
	local f = name and AnimPick.FALLBACK[name]
	if name and not f and (name:find("^airflinch") or name:find("^flinch") or name:find("^blow")) then f = "flinch_f" end
	if f and not has(name) and has(f) then return f end
	return name
end

function AnimPick.set_form(form, rows)
	if not form or form == 0 then return end
	local t = nil
	for name, r in pairs(rows or {}) do
		if type(name) == "string" and type(r) == "table" and type(r.frames) == "number" and r.frames > 0 then
			t = t or {}
			t[string.lower(name)] = { frames = r.frames, loop = r.loop }
		end
	end
	FORMS[form] = t
end

local function form_row(name, form)
	local t = form and form ~= 0 and FORMS[form]
	local r = t and t[name]
	return r and type(r.frames) == "number" and r.frames > 0 and r or nil -- a row without a length = no row (the built-in one)
end

function AnimPick.length(name, form)
	local fr = form_row(name, form)
	if fr then
		return fr.frames
	end
	if ATTACK[name] then
		return ATTACK[name]
	end
	local m = MOTION[name]
	return P(m.len)
end

local function loop_from(name, form)
	local fr = form_row(name, form)
	if fr then
		if type(fr.loop) ~= "number" or fr.loop >= fr.frames then
			return nil -- once through (FrameReturn = the end)
		end
		return fr.loop
	end
	if ATTACK[name] then
		return nil
	end
	local l = MOTION[name].loop
	if l == nil then
		return nil
	end
	return type(l) == "string" and P(l) or l
end

-- the loop GFR of a motion, nil = once through (final task 6)
AnimPick.loop = loop_from

-- frame (GFR, 0..L) of motion `name` at motion time t (GFR)
function AnimPick.frame(name, t, form)
	local len, from = AnimPick.length(name, form), loop_from(name, form)
	if t < 0 then
		t = 0
	end
	if from == nil then
		return t < len and t or len
	end
	if t < len then
		return t
	end
	local span = len - from
	return from + (t - from) % span
end

local LOCO = LOCO_SLOT
local WALKRUN = { walk = true, run = true, bwalk = true, brun = true, nwalk = true, nrun = true }

local function cut(frames, src)
	if frames <= P("blendCut") then
		return 0, src
	end
	return frames, src
end

-- kh2blend.cpp fade() for motions 0..5. walkoff: this air time began by walking off a ledge.
function AnimPick.fade(from, to, walkoff, form)
	if Board.is(to) then return Board.blend(from, to), "EXE / DATA core/board.lua Board.blend" end
	local loop, long = P("blendLoop"), P("blendLong")
	local gfr, gsrc = guard_fade(from, to)
	if gfr then return gfr, gsrc end
	if A010[to] then
		return 0, "EXE(ctl, 6, 0, 0) A010 (a cut)"
	end
	if A010[from] and IDLE[to] then
		return 0, "EXE A010 queue entry {0, blend 0}"
	end
	if LOCO[to] then
		if from == nil or LOCO[from] then
			return cut(loop, "EXE IDLE tick -> EXE")
		end
		if not IDLE[to] then
			return cut(loop, "EXE IDLE tick (free range / after the end), EXE")
		end
		if from == "land" then
			return cut(0, "EXE queue(0, 0)")
		end
		if from and swing(from, form) then
			-- s7: the idle queued at a swing's end (Dusklight kh2blend's exe read, EXE_AUDIT section 10)
			return cut(0, "EXE queue(ptya next, ptya +0x38 = 0.0)")
		end
		return P("blendUnread"), Params.blendUnread.src
	end
	if swing(to, form) then
		-- every swing (a chained one too) starts with a cut: DATA 00battle ptya BlendTime 0 on all 37 entries
		return 0, "DATA ptya BlendTime 0 (all 37 entries)"
	end
	if GLIDE[to] or (GLIDE[from] and to == "fall") then
		return cut(P("glideBlend"), Params.glideBlend.src)
	end
	if to == "qrun_end" then
		return cut(loop, "EXE motion 204, blend 8 (via PHYS_REF 6.3)")
	end
	if CUTS[to] then
		return cut(0, to == "roll" and "EXE blend 0" or "GUESS-light: hurt starts with a cut (kh2hurt request)")
	end
	if to == "jump" then
		return cut(0, "EXE IDLE jump command")
	end
	if to == "hjump" then
		return cut(0, "EXE IDLE jump command (GUESS-light: the High Jump motion as A003)")
	end
	if to == "drivein" or to == "entry" then
		return 0, "GUESS: the drive-in / entry start with a cut (Kairi sora_form.h CHANGEFORM / FORM_ENTRY)"
	end
	if to == "fall" then
		if walkoff then
			return cut(long, "EXE walk-off, EXE")
		end
		if from == "jump" or from == "fall" or from == "a160" or from == "leap" or from == "leapon" then
			return cut(loop, "EXE JUMP next motion, EXE")
		end
		if from == nil or LOCO[from] then
			return cut(long, "EXE no floor, EXE")
		end
		return P("blendUnread"), Params.blendUnread.src
	end
	if to == "land" and from == "qrun_end" then
		return cut(loop, "EXE queue(4, blend 8) behind A151; GUESS: kept for the Land after it")
	end
	if to == "land" then
		return cut(0, "EXE land")
	end
	return P("blendUnread"), Params.blendUnread.src
end

function AnimPick.pick(state)
	local form = state.form
	local mode = motion_of(state.mode, state.anim, state.battle, form) or "idle"
	local len = AnimPick.length(mode, form)
	local t = (state.gfr or 0) + (state.frac or 0) - (state.t0 or 0)
	if t < 0 then t = 0 end
	t = t + (state.phase0 or 0) * len
	local frame = AnimPick.frame(mode, t, form)
	local fr, src = AnimPick.fade(state.from, mode, state.walkoff, form)
	local seq = fr > 0 and (mode .. "_b" .. floor(fr + 0.5)) or mode
	return { seq = seq, base = mode, cycle = frame / len, frame = frame, blend_gfr = fr, src = src }
end

function AnimPick.new()
	return { mode = false, from = nil, walkoff = false, phase0 = 0, t0 = 0, last = nil, loco = false }
end

-- battle (s7): KH2's battle mode (core/bstance.lua); idle / walk / run then play bidle / bwalk / brun. A variant switch
-- inside one Loco mode (the mode's GFR goes on) starts the new loop at the switch time (t0), the walk / run phase mapped
-- onto the planted foot (BStance.map_phase); idle starts at 0.
-- recovery (recovery work, kh2sora_feature_recovery): KH2's A010 rule (EXE, see A010 above). The tracker
-- plays A010 inside Loco's idle mode on the mode's own clock: from the change (t0 = 0) or from the flip while standing
-- (t0 = now); at its end the queued idle goes through the rule again (t0 = the end, so the idle starts at frame 0).
-- mseq = Loco's mode start counter (KS_mseq) of the values drawn, or nil: a new mode instance the tracker did not see
-- start (e.g. a remote Sora out of the PVS through jump / land) is not KH2's queue any more either (fix round 1).
-- empty = no Keyblade in his hands (sh_sheath.lua): walk / run play nwalk / nrun
-- -> the motion to play, its start time (nil = the usual change rule)
local IDLE_LOCO = { idle = true } -- "land" while Loco idles = the Quick Run's, not a landing of Loco's own
local function recover(tr, loco, want, t, mseq, form)
	local cur = tr.mode or nil
	if not IDLE[want] then return want, nil end
	-- Quick Run to a stand (user 2026-12-16): A151 ends in the Fall pose, 36 cm up (EXE queues Fall with blend 8 behind it).
	-- Land is drawn in between (GUESS: what ends KH2's AIRSLIDE on the floor is not read; the poses fit: DATA slots 818 / 22 / 2)
	if cur == "qrun_end" then return "land", 0 end
	if A010[cur] or cur == "land" and IDLE_LOCO[tr.loco] then
		-- a new Loco mode, a new instance of it, or its time behind A010's start: not KH2's queue any more
		if loco ~= tr.loco or (mseq ~= nil and tr.mseq ~= nil and mseq ~= tr.mseq) or t < tr.t0 - 1e-6 then
			return want, nil
		end
		local start = tr.t0
		for _ = 1, 4 do -- a hitch can pass more than one end
			local ends = start + AnimPick.length(cur, form)
			if t < ends then return cur, start end
			local nxt = AnimPick.recovery(cur, want, form)
			if not nxt then return want, ends end
			cur, start = nxt, ends
		end
		return cur, start
	end
	if cur == want then return want, nil end
	local nxt = AnimPick.recovery(cur, want, form)
	if not nxt then return want, nil end
	return nxt, loco == tr.loco and t or 0
end

local ASK = {} -- what track asks pick, used again each time (pick keeps nothing of it)
function AnimPick.track(tr, mode, gfr, frac, anim, battle, recovery, mseq, form, empty)
	local loco = mode or false
	mode = motion_of(mode, anim, battle, form, empty) or "idle"
	local rec_t0
	if recovery then
		mode, rec_t0 = recover(tr, loco, mode, (gfr or 0) + (frac or 0), mseq, form)
	end
	if tr.mode ~= mode or (rec_t0 ~= nil and rec_t0 ~= tr.t0) then
		local prev = tr.mode or nil
		local variant = prev ~= nil and loco == tr.loco and LOCO[prev] and LOCO[mode]
			and BStance.set(prev) ~= BStance.set(mode)
		tr.from = prev
		tr.walkoff = mode == "fall" and (LOCO[prev] or prev == "land" or A010[prev]) and true or false
		-- walk <-> run keep the cycle's phase (EXE; anim.cpp 131-139); across the variants the foot's phase
		local keep = tr.last and WALKRUN[prev] and WALKRUN[mode]
		if keep and BStance.set(prev) ~= BStance.set(mode) then
			tr.phase0 = BStance.map_phase(prev, mode, tr.last.cycle)
		else
			tr.phase0 = keep and tr.last.cycle or 0
		end
		if prev and loco == tr.loco and GLIDE[prev] and GLIDE[mode] then variant = true end -- final task 4: a lean starts now
		tr.t0 = variant and (gfr or 0) + (frac or 0) or 0
		if rec_t0 ~= nil then tr.t0 = rec_t0 end
		tr.mode = mode
	end
	tr.loco = loco
	tr.mseq = mseq
	local s = ASK
	s.mode, s.gfr, s.frac, s.from, s.walkoff, s.phase0, s.t0, s.form = mode, gfr, frac, tr.from, tr.walkoff, tr.phase0, tr.t0, form
	local r = AnimPick.pick(s)
	tr.last = r
	return r
end

return AnimPick
