-- Tests for core/animpick.lua: which KH2 motion plays, at which frame, and the cross-fade into it (Task 13).
--
-- Ported from Dusklight Hearts (read-only):
--   tests/test_kh2blend.cpp   test_loops / test_air: the blend per motion change (the base Sora locomotion rows)
--   core/anim_rule_locomotion.cpp  slots and loop frames (kSlot*, kJumpLoopFrom 8, kFallLoopFrom 12), Land a one-shot
--   core/anim.cpp 131-139     walk <-> run keep the cycle's phase; anything else starts at frame 0
-- KH2 values: Params rows anim* / blend* (DATA P_EX100.mset ref §29, EXE).
local check = require("lib.check")
local AnimPick = require("kh2sora.core.animpick")
local Params = require("kh2sora.core.params")

local function P(k)
	return Params[k].value
end

-- ---------------------------------------------------------------- motion choice and frame

check.run("run mode plays run, whole loop", function()
	local r = AnimPick.pick({ mode = "run", gfr = 10 })
	check.eq(r.base, "run")
	check.near(r.cycle, 10 / 40, 1e-9)
	check.near(AnimPick.pick({ mode = "run", gfr = 45 }).cycle, 5 / 40, 1e-9, "wraps to 0")
end)

check.run("idle / walk lengths 180 / 64 (DATA §29)", function()
	check.near(AnimPick.pick({ mode = "idle", gfr = 90 }).cycle, 0.5, 1e-9)
	check.near(AnimPick.pick({ mode = "walk", gfr = 16 }).cycle, 0.25, 1e-9)
	check.near(AnimPick.pick({ mode = "walk", gfr = 64 }).cycle, 0, 1e-9, "64 = frame 0 again")
end)

check.run("jump gfr 0 -> jump, cycle 0", function()
	local r = AnimPick.pick({ mode = "jump", gfr = 0 })
	check.eq(r.base, "jump")
	check.eq(r.cycle, 0)
	check.eq(r.blend_gfr, 0)
end)

check.run("jump loops from GFR 8 (length 26)", function()
	check.near(AnimPick.pick({ mode = "jump", gfr = 25 }).cycle, 25 / 26, 1e-9)
	check.near(AnimPick.pick({ mode = "jump", gfr = 26 }).cycle, 8 / 26, 1e-9, "end -> loop frame")
	check.near(AnimPick.pick({ mode = "jump", gfr = 30 }).cycle, 12 / 26, 1e-9)
	check.near(AnimPick.pick({ mode = "jump", gfr = 44 }).cycle, 8 / 26, 1e-9, "second wrap")
end)

check.run("fall loops from GFR 12 (length 32)", function()
	check.near(AnimPick.pick({ mode = "fall", gfr = 31 }).cycle, 31 / 32, 1e-9)
	check.near(AnimPick.pick({ mode = "fall", gfr = 32 }).cycle, 12 / 32, 1e-9)
	check.near(AnimPick.pick({ mode = "fall", gfr = 40 }).cycle, 20 / 32, 1e-9)
end)

check.run("land plays once and holds its last frame", function()
	local r = AnimPick.pick({ mode = "land", gfr = 2 })
	check.eq(r.base, "land")
	check.near(r.cycle, 2 / 26, 1e-9)
	check.eq(AnimPick.pick({ mode = "land", gfr = 26 }).cycle, 1)
	check.eq(AnimPick.pick({ mode = "land", gfr = 40 }).cycle, 1)
end)

check.run("frac adds sub-GFR time", function()
	check.near(AnimPick.pick({ mode = "run", gfr = 10, frac = 0.5 }).cycle, 10.5 / 40, 1e-9)
end)

check.run("frame() matches cycle x length", function()
	for _, m in ipairs({ "idle", "walk", "run", "jump", "fall", "land" }) do
		for t = 0, 200, 7 do
			local r = AnimPick.pick({ mode = m, gfr = t })
			check.near(r.cycle * AnimPick.length(m), r.frame, 1e-9, m .. " " .. t)
		end
	end
end)

check.run("unknown mode = idle (Mode 0 = none)", function()
	check.eq(AnimPick.pick({ mode = nil, gfr = 0 }).base, "idle")
	check.eq(AnimPick.pick({ mode = "bogus", gfr = 0 }).base, "idle")
end)

check.run("mode encoding is loco_pack's", function()
	local Pack = require("kh2sora.core.loco_pack")
	check.eq(AnimPick.MODES, Pack.MODES, "the same table")
	for _, n in ipairs({ "idle", "walk", "run", "jump", "fall", "land" }) do
		check.eq(AnimPick.mode_id(n), Pack.mode_id(n), n)
		check.eq(AnimPick.mode_name(Pack.mode_id(n)), n, n)
		check.eq(Pack.mode_name(AnimPick.mode_id(n)), n, n)
	end
end)

check.run("mode ids: 0 none, 1..6 idle walk run jump fall land", function()
	check.eq(AnimPick.mode_name(0), nil)
	local names = { "idle", "walk", "run", "jump", "fall", "land" }
	for i, n in ipairs(names) do
		check.eq(AnimPick.mode_name(i), n)
		check.eq(AnimPick.mode_id(n), i)
	end
	check.eq(AnimPick.mode_id("x"), 0)
end)

-- ---------------------------------------------------------------- blends (test_kh2blend.cpp test_loops / test_air)

local function F(from, to, walkoff)
	return (AnimPick.fade(from, to, walkoff))
end

check.run("loops blend 8 (EXE)", function()
	check.eq(P("blendLoop"), 8)
	check.eq(F("idle", "walk"), 8)
	check.eq(F("walk", "run"), 8)
	check.eq(F("run", "idle"), 8)
	check.eq(F("run", "walk"), 8)
	check.eq(F("idle", "run"), 8)
	check.eq(F(nil, "idle"), 8)
end)

check.run("land -> walk / run 8, land -> idle a cut", function()
	check.eq(F("land", "run"), 8)
	check.eq(F("land", "walk"), 8)
	check.eq(F("land", "idle"), 0) -- EXE queue(0, 0)
end)

check.run("jump start a cut (EXE)", function()
	check.eq(F("idle", "jump"), 0)
	check.eq(F("run", "jump"), 0)
	check.eq(F("land", "jump"), 0)
end)

check.run("fall: from jump 8, walk-off / no floor 16", function()
	check.eq(P("blendLong"), 16)
	check.eq(F("jump", "fall"), 8) -- EXE
	check.eq(F("run", "fall", true), 16) -- EXE
	check.eq(F("jump", "fall", true), 16)
	check.eq(F("run", "fall"), 16) -- EXE no floor
	check.eq(F("idle", "fall"), 16)
	check.eq(F("land", "fall", true), 16)
end)

check.run("land a cut (EXE)", function()
	check.eq(F("fall", "land"), 0)
	check.eq(F("jump", "land"), 0)
end)

check.run("a blend <= 2 is a cut (EXE)", function()
	check.eq(P("blendCut"), 2)
end)

check.run("changes the exe has no value for are GUESS", function()
	local fr, src = AnimPick.fade("jump", "idle")
	check.eq(fr, P("blendUnread"))
	check.eq(src:sub(1, 5), "GUESS")
	local _, s2 = AnimPick.fade("fall", "idle")
	check.eq(s2:sub(1, 5), "GUESS")
	local _, s3 = AnimPick.fade("land", "fall", false)
	check.eq(s3:sub(1, 5), "GUESS")
	local _, s4 = AnimPick.fade("idle", "walk")
	check.eq(s4:sub(1, 3), "EXE")
end)

check.run("blend variant sequence names", function()
	check.eq(AnimPick.pick({ mode = "run", gfr = 0, from = "idle" }).seq, "run_b8")
	check.eq(AnimPick.pick({ mode = "run", gfr = 0, from = "idle" }).blend_gfr, 8)
	check.eq(AnimPick.pick({ mode = "fall", gfr = 0, from = "run", walkoff = true }).seq, "fall_b16")
	check.eq(AnimPick.pick({ mode = "fall", gfr = 0, from = "jump" }).seq, "fall_b8")
	check.eq(AnimPick.pick({ mode = "land", gfr = 0, from = "fall" }).seq, "land")
	check.eq(AnimPick.pick({ mode = "idle", gfr = 0, from = "land" }).seq, "idle")
	check.eq(AnimPick.pick({ mode = "jump", gfr = 0, from = "idle" }).seq, "jump")
end)

-- ---------------------------------------------------------------- the tracker (mode changes seen over time)

check.run("tracker: from / walk-off / blend at each change", function()
	local tr = AnimPick.new()
	local r = AnimPick.track(tr, "idle", 0)
	check.eq(r.seq, "idle_b8") -- nothing played yet -> idle, loop blend
	r = AnimPick.track(tr, "run", 0)
	check.eq(r.seq, "run_b8")
	r = AnimPick.track(tr, "run", 2)
	check.eq(r.seq, "run_b8", "the variant stays for the whole motion")
	r = AnimPick.track(tr, "fall", 0) -- run -> fall = a walk-off (Loco: no fall from the ground otherwise)
	check.eq(r.blend_gfr, 16)
	r = AnimPick.track(tr, "land", 0)
	check.eq(r.seq, "land")
	r = AnimPick.track(tr, "jump", 0)
	check.eq(r.seq, "jump")
	r = AnimPick.track(tr, "fall", 0)
	check.eq(r.seq, "fall_b8", "jump -> fall is not a walk-off")
	r = AnimPick.track(tr, "land", 0)
	r = AnimPick.track(tr, "fall", 0) -- walked off during Land
	check.eq(r.blend_gfr, 16)
end)

check.run("tracker: walk <-> run keep the cycle's phase (EXE)", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "walk", 0)
	local r = AnimPick.track(tr, "walk", 16) -- cycle 0.25
	check.near(r.cycle, 0.25, 1e-9)
	r = AnimPick.track(tr, "run", 0)
	check.near(r.cycle, 0.25, 1e-9, "run starts at the walk's phase")
	r = AnimPick.track(tr, "run", 10)
	check.near(r.cycle, 0.5, 1e-9)
	r = AnimPick.track(tr, "walk", 0)
	check.near(r.cycle, 0.5, 1e-9, "and back")
	r = AnimPick.track(tr, "idle", 0)
	check.eq(r.cycle, 0, "idle starts at 0")
	r = AnimPick.track(tr, "walk", 0)
	check.eq(r.cycle, 0, "idle -> walk starts at 0")
end)

check.run("tracker: Mode 0 (none) = idle", function()
	local tr = AnimPick.new()
	check.eq(AnimPick.track(tr, nil, 0).base, "idle")
end)

-- ---------------------------------------------------------------- Phase 2 Task 6: roll and hurt motions

check.run("test_pick_roll: roll = A180, 52 GFR once, starts with a cut", function()
	local r = AnimPick.pick({ mode = "roll", gfr = 26, from = "run" })
	check.eq(r.base, "roll")
	check.eq(r.seq, "roll")
	check.eq(r.blend_gfr, 0)
	check.near(r.cycle, 0.5, 1e-9)
	check.eq(AnimPick.pick({ mode = "roll", gfr = 60 }).cycle, 1, "holds the last frame")
	local tr = AnimPick.new()
	AnimPick.track(tr, "walk", 5)
	check.eq(AnimPick.track(tr, "roll", 0).seq, "roll", "walk -> roll is a cut")
	check.eq(AnimPick.track(tr, "fall", 0).base, "fall", "roll off a ledge, then fall")
end)

check.run("test_pick_flinch_low_back: state.anim picks the motion, 70 GFR, cut", function()
	local r = AnimPick.pick({ mode = "flinch", anim = "flinch_b_low", gfr = 35, from = "idle" })
	check.eq(r.base, "flinch_b_low")
	check.eq(r.seq, "flinch_b_low")
	check.near(r.cycle, 0.5, 1e-9)
	local a = AnimPick.pick({ mode = "airflinch", anim = "airflinch_f", gfr = 18 })
	check.eq(a.base, "airflinch_f")
	check.near(a.cycle, 0.5, 1e-9)
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 0)
	check.eq(AnimPick.track(tr, "flinch", 0, 0, "flinch_f").seq, "flinch_f")
	check.eq(AnimPick.track(tr, "flinch", 1, 0, "flinch_f").seq, "flinch_f", "no variant mid-motion")
	check.eq(AnimPick.track(tr, "flinch", 0, 0, "flinch_b").base, "flinch_b", "a new hit restarts as a new motion")
	check.eq(AnimPick.pick({ mode = "flinch", gfr = 3 }).base, "idle", "no anim name -> idle")
end)

check.run("test_pick_blow_loop: blow_f loops from 8 (len 28), blow_b from 6 (len 26); lands play once", function()
	check.near(AnimPick.pick({ mode = "blow", anim = "blow_f", gfr = 27 }).frame, 27, 1e-9)
	check.near(AnimPick.pick({ mode = "blow", anim = "blow_f", gfr = 30 }).frame, 10, 1e-9, "t 30 -> frame 10")
	check.near(AnimPick.pick({ mode = "blow", anim = "blow_f", gfr = 48 }).frame, 8, 1e-9, "second wrap")
	check.near(AnimPick.pick({ mode = "blow", anim = "blow_b", gfr = 28 }).frame, 8, 1e-9)
	check.near(AnimPick.pick({ mode = "blow", anim = "blow_b", gfr = 26 }).frame, 6, 1e-9)
	local f = AnimPick.pick({ mode = "blowland", anim = "blow_f_land", gfr = 25, from = "blow" })
	check.near(f.cycle, 0.5, 1e-9)
	check.eq(f.blend_gfr, 0)
	check.eq(AnimPick.pick({ mode = "blowland", anim = "blow_b_land", gfr = 90 }).cycle, 1)
	check.eq(AnimPick.length("blow_b_land"), 52)
end)

-- ---------------------------------------------------------------- phase 3 task 10: the swings
-- Lengths = the combat data's motion frames (tests/fixtures/combat_ref.lua, Ref 29); live: gen/combat.lua via sh_anim.lua.
-- Every swing starts with a cut: DATA 00battle ptya BlendTime 0 on all 37 entries. Frame = the Loco swing GFR (no drift).
local fixture = require("fixtures.combat_ref")
AnimPick.set_attack(fixture.motion)

check.run("test_pick_attack: mode attack, atk a302, gfr 30 -> seq a302 frame 30, blend 0", function()
	local r = AnimPick.pick({ mode = "attack", anim = "a302", gfr = 30, from = "run" })
	check.eq(r.base, "a302")
	check.eq(r.seq, "a302")
	check.eq(r.blend_gfr, 0)
	check.near(r.frame, 30, 1e-9)
	check.near(r.cycle, 30 / 72, 1e-9)
	check.eq(AnimPick.length("a302"), 72)
	check.eq(AnimPick.pick({ mode = "attack", anim = "a304", gfr = 95 }).cycle, 1, "once through: holds the end")
	check.near(AnimPick.pick({ mode = "attack", anim = "a300", gfr = 10, frac = 0.5 }).frame, 10.5, 1e-9, "sub-GFR")
	check.eq(AnimPick.pick({ mode = "attack", gfr = 3 }).base, "idle", "no swing name -> idle")
	check.eq(AnimPick.pick({ mode = "attack", anim = "a399", gfr = 3 }).base, "idle", "unknown swing -> idle")
	-- the tracker: a chain is a new motion each swing, always a cut, frame from its own GFR 0
	local tr = AnimPick.new()
	AnimPick.track(tr, "run", 5)
	local a = AnimPick.track(tr, "attack", 0, 0, "a300")
	check.eq(a.seq, "a300"); check.eq(a.frame, 0)
	a = AnimPick.track(tr, "attack", 40, 0, "a300")
	check.near(a.frame, 40, 1e-9)
	a = AnimPick.track(tr, "attack", 0, 0, "a302")
	check.eq(a.seq, "a302"); check.eq(a.blend_gfr, 0); check.eq(a.frame, 0)
	a = AnimPick.track(tr, "attack", 2, 0, "a304")
	check.eq(a.seq, "a304"); check.near(a.frame, 2, 1e-9)
end)

check.run("test_pick_airattack: mode airattack plays a330..a333 by its GFR, cut, once through", function()
	local r = AnimPick.pick({ mode = "airattack", anim = "a331", gfr = 20, from = "a330" })
	check.eq(r.seq, "a331")
	check.eq(r.blend_gfr, 0)
	check.near(r.cycle, 20 / 60, 1e-9)
	check.eq(AnimPick.length("a333"), 68)
	check.eq(AnimPick.pick({ mode = "airattack", anim = "a332", gfr = 66 }).cycle, 1)
	local tr = AnimPick.new()
	AnimPick.track(tr, "jump", 10)
	check.eq(AnimPick.track(tr, "airattack", 0, 0, "a330").seq, "a330", "jump -> air swing is a cut")
	AnimPick.track(tr, "airattack", 0, 0, "a331")
	AnimPick.track(tr, "airattack", 0, 0, "a332")
	local again = AnimPick.track(tr, "airattack", 4, 0, "a330")
	check.eq(again.seq, "a330", "a new a330 in the same jump")
	check.near(again.frame, 4, 1e-9)
end)

check.run("no combat data: the swing modes play idle (no error)", function()
	local saved = fixture.motion
	AnimPick.set_attack(nil)
	check.eq(AnimPick.pick({ mode = "attack", anim = "a300", gfr = 5 }).base, "idle")
	AnimPick.set_attack(saved)
	check.eq(AnimPick.pick({ mode = "attack", anim = "a300", gfr = 5 }).base, "a300")
end)
check.run("set_attack takes only the swings: idle / jump / roll in the combat data keep their loops and lengths", function()
	-- the combat data also holds idle, jump, land, roll... (Combo's free frames); found live: idle held frame 180
	check.near(AnimPick.pick({ mode = "idle", gfr = 220 }).frame, 40, 1e-9, "idle loops")
	check.near(AnimPick.pick({ mode = "jump", gfr = 26 }).frame, 8, 1e-9, "jump loops from 8")
	check.near(AnimPick.pick({ mode = "fall", gfr = 32 }).frame, 12, 1e-9, "fall loops from 12")
	check.eq(AnimPick.fade("idle", "walk"), 8, "walk keeps its blend")
	check.eq(AnimPick.pick({ mode = "attack", anim = "idle", gfr = 3 }).base, "idle", "a non-swing name in attack")
	check.eq(AnimPick.length("roll"), P("rollFrames"))
end)

-- ---------------------------------------------------------------- s7 combo-smooth: KH2's battle mode variants
-- core/bstance.lua: in battle idle / walk / run play their battle variants (slots 0 / 4 / 8 = bidle / bwalk / brun);
-- every swing starts and ends on bidle's frame 0 (pose bake), so a swing <-> battle idle cut does not pop.
check.run("battle: idle / walk / run play bidle / bwalk / brun, lengths 300 / 72 / 32 (DATA slots 0 / 4 / 8)", function()
	local r = AnimPick.pick({ mode = "idle", gfr = 150, battle = true })
	check.eq(r.base, "bidle")
	check.near(r.cycle, 0.5, 1e-9)
	check.near(AnimPick.pick({ mode = "walk", gfr = 36, battle = true }).cycle, 0.5, 1e-9)
	check.near(AnimPick.pick({ mode = "run", gfr = 40, battle = true }).cycle, 8 / 32, 1e-9, "brun loops whole")
	check.eq(AnimPick.pick({ mode = "jump", gfr = 0, battle = true }).base, "jump", "no battle jump")
	check.eq(AnimPick.pick({ mode = "attack", anim = "a300", gfr = 3, battle = true }).base, "a300")
	check.eq(AnimPick.pick({ mode = "idle", gfr = 0 }).base, "idle", "field by default")
end)

check.run("battle: loop blends 8 as the field loops; swing -> idle a cut (EXE ptya +0x38 = 0)", function()
	check.eq(AnimPick.fade("idle", "bidle"), 8, "field -> battle while standing: the IDLE tick's loop blend")
	check.eq(AnimPick.fade("brun", "run"), 8)
	check.eq(AnimPick.fade("bwalk", "brun"), 8)
	check.eq(AnimPick.fade("land", "bidle"), 0, "land -> idle stays a cut")
	check.eq(AnimPick.fade("a304", "brun"), 8, "a swing's end -> run: the IDLE tick, 8")
	local fr, src = AnimPick.fade("a302", "bidle")
	check.eq(fr, 0)
	check.eq(src:sub(1, 3), "EXE")
	local fr2, src2 = AnimPick.fade("a300", "idle")
	check.eq(fr2, 0)
	check.eq(src2:sub(1, 3), "EXE", "the field idle after a swing is the same exe cut")
	check.eq(AnimPick.fade("fall", "bidle"), P("blendUnread"), "the unread changes stay GUESS")
end)

check.run("battle tracker: variants switch with the phase kept on the planted foot", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "walk", 0)
	local r = AnimPick.track(tr, "walk", 41) -- field walk at its foot phase 41/64
	r = AnimPick.track(tr, "walk", 41, 0, nil, true) -- battle mode switches on mid-walk (Loco's walk goes on)
	check.eq(r.base, "bwalk")
	check.eq(r.blend_gfr, 8)
	check.near(r.cycle, 59 / 72, 1e-9, "bwalk starts at its own foot phase")
	r = AnimPick.track(tr, "run", 0, 0, nil, true)
	check.eq(r.base, "brun")
	check.near(r.cycle, 59 / 72, 1e-9, "walk <-> run in one variant keeps the raw phase (EXE)")
	r = AnimPick.track(tr, "attack", 0, 0, "a300", true)
	check.eq(r.seq, "a300")
	r = AnimPick.track(tr, "idle", 0, 0, nil, true)
	check.eq(r.seq, "bidle", "swing end -> battle idle: a cut")
	check.eq(r.cycle, 0)
	r = AnimPick.track(tr, "idle", 10, 0, nil, false)
	check.eq(r.seq, "idle_b8", "battle -> field idle: loop blend 8")
	check.eq(r.cycle, 0)
end)

-- merge (combo into guard): the Guard / Reflect leave to Loco's idle / walk / run (core/loco.lua loco_mode), and KH2's
-- battle mode (core/bstance.lua, per GFR, independent of the Loco mode) turns those into bidle / bwalk / brun, so a
-- Guard in battle returns to the battle idle and a Reflect left with the stick to the battle walk / run
check.run("guard / reflect exits play the battle variants in battle mode", function()
	local Loco = require("kh2sora.core.loco")
	local Stick = require("kh2sora.core.stick")
	local G = { on_ground = true, got_dz = 0, req_dz = 0 }
	local s = Loco.new(0)
	Loco.step(s, { stick = Stick.read(0, 0), roll_pressed = true, guard_on = true }, G)
	check.eq(s.mode, "guard")
	while s.mode == "guard" do Loco.step(s, {}, G) end
	check.eq(s.mode, "idle")
	check.eq(AnimPick.pick({ mode = s.mode, gfr = s.gfr, battle = true }).base, "bidle", "guard end -> battle idle")
	check.eq(AnimPick.pick({ mode = s.mode, gfr = s.gfr, battle = false }).base, "idle", "field: idle")
	Loco.step(s, { stick = Stick.read(0, 0), roll_pressed = true, guard_on = true }, G)
	while s.gfr < 10 do Loco.step(s, {}, G) end
	Loco.step(s, { block = { seq = 1, dir = { x = 1, y = 0 } } }, G)
	check.eq(s.mode, "reflect")
	while s.mode == "reflect" do Loco.step(s, { stick = Stick.read(0, 1) }, G) end
	local b = AnimPick.pick({ mode = s.mode, gfr = s.gfr, battle = true }).base
	check.eq(b == "bwalk" or b == "brun", true, "reflect free with a stick -> " .. b)
end)

-- ---------------------------------------------------------------- guard task 5: Guard / Reflect motions
-- Guard = slot 692 (motion 173, ptya A322 id 11), Reflect = slot 168 (motion 42 AUTO_GUARD); both one-shots at the Loco
-- GFR, starting with a cut (Dusklight kh2blend.cpp, its exe reads). Lengths = Params guardFrames / reflectFrames.

check.run("pick_guard: seq guard, cycle = gfr / 60, a cut, EXE src", function()
	check.eq(AnimPick.length("guard"), P("guardFrames"))
	local r = AnimPick.pick({ mode = "guard", gfr = 15, from = "idle" })
	check.eq(r.base, "guard")
	check.eq(r.seq, "guard")
	check.near(r.cycle, 15 / P("guardFrames"), 1e-9)
	check.eq(r.blend_gfr, 0)
	check.eq(r.src:sub(1, 3), "EXE", r.src)
	check.eq(AnimPick.pick({ mode = "guard", gfr = 70 }).cycle, 1, "once: holds its end")
	-- battle mode has no Guard variant
	check.eq(AnimPick.pick({ mode = "guard", gfr = 3, battle = true }).base, "guard")
end)

check.run("pick_reflect: seq reflect, cycle = gfr / 70, a cut, EXE src", function()
	check.eq(AnimPick.length("reflect"), P("reflectFrames"))
	local r = AnimPick.pick({ mode = "reflect", gfr = 35, frac = 0.5, from = "guard" })
	check.eq(r.base, "reflect")
	check.eq(r.seq, "reflect")
	check.near(r.cycle, 35.5 / P("reflectFrames"), 1e-9)
	check.eq(r.blend_gfr, 0)
	check.eq(r.src:sub(1, 3), "EXE", r.src)
	check.eq(AnimPick.pick({ mode = "reflect", gfr = 90 }).cycle, 1)
end)

check.run("guard / reflect never draw the field idle (they have their own rows)", function()
	for _, m in ipairs({ "guard", "reflect" }) do
		for _, from in ipairs({ "idle", "bidle", "walk", "run", "a300", "roll" }) do
			check.eq(AnimPick.pick({ mode = m, gfr = 0, from = from }).seq, m, from .. " -> " .. m)
		end
	end
end)

check.run("reflect_cut_from_guard: the tracker cuts guard -> reflect at frame 0", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 0)
	local r = AnimPick.track(tr, "guard", 0)
	check.eq(r.seq, "guard"); check.eq(r.frame, 0)
	r = AnimPick.track(tr, "guard", 20)
	check.eq(r.frame, 20)
	r = AnimPick.track(tr, "reflect", 0)
	check.eq(r.seq, "reflect", "a cut, no _bN variant")
	check.eq(r.blend_gfr, 0)
	check.eq(r.frame, 0, "starts at 0, no phase carried from the Guard")
	r = AnimPick.track(tr, "reflect", 41)
	check.eq(r.frame, 41)
end)

check.run("leaving guard / reflect: idle a cut (queue 0, 0), walk / run the loop blend 8", function()
	for _, from in ipairs({ "guard", "reflect" }) do
		for _, idle in ipairs({ "idle", "bidle" }) do
			local fr, src = AnimPick.fade(from, idle)
			check.eq(fr, 0, from .. " -> " .. idle)
			check.eq(src:sub(1, 3), "EXE", src)
		end
		for _, to in ipairs({ "walk", "run", "bwalk", "brun" }) do
			check.eq(F(from, to), P("blendLoop"), from .. " -> " .. to)
		end
	end
	local tr = AnimPick.new()
	AnimPick.track(tr, "reflect", 0)
	AnimPick.track(tr, "reflect", 69)
	local r = AnimPick.track(tr, "idle", 0, 0, nil, true)
	check.eq(r.seq, "bidle", "reflect -> battle idle, a cut")
	AnimPick.track(tr, "guard", 0)
	r = AnimPick.track(tr, "walk", 0)
	check.eq(r.seq, "walk_b8")
end)

-- ---------------------------------------------------------------- fx plan task 6: the wall rebound motions
-- A320 = slot 164 (motion 41, mode wall, 60 GFR, then idle), A350 = slot 172 (motion 43, mode airwall, 40 GFR, then Fall):
-- one-shots at the Loco GFR, a cut in, EXE.
check.run("pick_wall: A320 / A350 rows (slots 164 / 172), one-shots with a cut in", function()
	check.eq(AnimPick.slot("wall"), 164)
	check.eq(AnimPick.slot("airwall"), 172)
	check.eq(AnimPick.length("wall"), P("wallFrames"))
	check.eq(AnimPick.length("airwall"), P("airWallFrames"))
	local r = AnimPick.pick({ mode = "wall", gfr = 30, frac = 0.5, from = "a300" })
	check.eq(r.base, "wall")
	check.eq(r.seq, "wall")
	check.near(r.cycle, 30.5 / P("wallFrames"), 1e-9)
	check.eq(r.blend_gfr, 0)
	check.eq(r.src:sub(1, 3), "EXE", r.src)
	check.eq(AnimPick.pick({ mode = "wall", gfr = 99 }).cycle, 1, "once: holds its end")
	local a = AnimPick.pick({ mode = "airwall", anim = "airwall", gfr = 10, from = "a330" })
	check.eq(a.base, "airwall")
	check.eq(a.seq, "airwall")
	check.near(a.cycle, 10 / P("airWallFrames"), 1e-9)
	check.eq(a.blend_gfr, 0)
	-- out: wall -> idle and airwall -> fall are cuts
	check.eq(AnimPick.pick({ mode = "idle", gfr = 0, from = "wall" }).blend_gfr, 0)
	check.eq(AnimPick.pick({ mode = "fall", gfr = 0, from = "airwall" }).blend_gfr, 0)
end)

-- Aerial Recovery plan task 1: A212 (slot 162, motion 40), once, a cut in and out
check.run("pick_airrecover: slot 162, field class, 30 GFR, cuts in and out", function()
	check.eq(AnimPick.slot("airrecover"), 162)
	check.eq(AnimPick.class("airrecover"), "field")
	check.eq(AnimPick.length("airrecover"), 30)
	local r = AnimPick.pick({ mode = "airrecover", gfr = 10, from = "blow_f" })
	check.eq(r.base, "airrecover")
	check.eq(r.seq, "airrecover")
	check.near(r.cycle, 10 / 30, 1e-9)
	check.eq(r.blend_gfr, 0)
	check.eq(AnimPick.pick({ mode = "fall", gfr = 0, from = "airrecover" }).blend_gfr, 0)
	check.eq(AnimPick.pick({ mode = "airrecover", gfr = 99 }).cycle, 1)
end)

-- ---------------------------------------------------------------- drive task 6: a form's motion rows, the drive motions
check.run("form_lengths", function()
	local fixture = require("fixtures.combat_ref")
	AnimPick.set_attack(fixture.motion)
	-- gen/forms.lua shape (valor.seq: name -> {frames, loop}; loop = frames = once through). DATA P_EX100_BTLF.mset via
	-- sorabake, measured 2026-12-14 (Task 1 pins: a300 64, jump / hjump 64 loop 34, fall 32 loop 12, entry 6)
	AnimPick.set_form(1, { a300 = { frames = 64, loop = 64 }, jump = { frames = 64, loop = 34 },
		hjump = { frames = 64, loop = 34 }, fall = { frames = 32, loop = 12 }, idle = { frames = 300, loop = 0 },
		entry = { frames = 6, loop = 6 } })
	check.eq(AnimPick.length("a300", 1), 64, "Valor's A300")
	check.eq(AnimPick.length("a300", 0), 48, "base unchanged")
	check.eq(AnimPick.length("a300"), 48)
	check.eq(AnimPick.length("a300", 2), 48, "no rows for form 2: base")
	check.eq(AnimPick.length("run", 1), 40, "a motion the rows lack: base")
	check.eq(AnimPick.frame("a300", 70, 1), 64, "once through: holds the end")
	check.eq(AnimPick.frame("jump", 70, 1), 34 + (70 - 34) % 30, "loops from 34")
	check.eq(AnimPick.frame("idle", 310, 1), 10, "loops whole")
	check.eq(AnimPick.frame("jump", 30, 0), 8 + (30 - 8) % 18, "base jump loops from 8")
	-- pick / track with the form
	local r = AnimPick.pick({ mode = "attack", anim = "a300", gfr = 32, form = 1 })
	check.near(r.cycle, 0.5, 1e-9)
	r = AnimPick.pick({ mode = "attack", anim = "a300", gfr = 24 })
	check.near(r.cycle, 0.5, 1e-9, "base")
	local tr = AnimPick.new()
	r = AnimPick.track(tr, "idle", 150, 0, nil, false, false, nil, 1)
	check.near(r.cycle, 0.5, 1e-9, "Valor idle 300")
	AnimPick.set_attack(nil)
end)

check.run("drive_motions", function()
	-- base rows (Task 1 pins, DATA P_EX100.mset): drivein 160 (A120, slot 210), hjump 64 loop 34 (slot 806); entry 6 (slot 215)
	check.eq(AnimPick.length("drivein"), 160); check.eq(AnimPick.length("hjump"), 64); check.eq(AnimPick.length("entry"), 6)
	check.eq(AnimPick.frame("hjump", 64), 34, "loops from 34")
	-- the Loco modes: drive plays drivein, entry plays entry, jump plays hjump when Loco asks it (request.anim)
	check.eq(AnimPick.pick({ mode = "drive", gfr = 10 }).base, "drivein")
	check.eq(AnimPick.pick({ mode = "entry", gfr = 2 }).base, "entry")
	check.eq(AnimPick.pick({ mode = "jump", gfr = 2, anim = "hjump" }).base, "hjump")
	check.eq(AnimPick.pick({ mode = "jump", gfr = 2 }).base, "jump", "no anim: A003 (main)")
	check.eq(AnimPick.pick({ mode = "fall", gfr = 2, anim = "hjump" }).base, "fall")
	check.eq(AnimPick.mode_id("drive"), 19); check.eq(AnimPick.mode_id("entry"), 20)
	local tr = AnimPick.new()
	check.eq(AnimPick.track(tr, "jump", 0, 0, "hjump").seq, "hjump", "a cut in, as the jump")
	check.eq(AnimPick.track(tr, "drive", 0, 0, nil).seq, "drivein")
	check.eq(AnimPick.track(tr, "entry", 0, 0, nil, false, false, nil, 1).seq, "entry")
end)

-- ---------------------------------------------------------------- master task 4 / 5: A160, Master's lengths, the viewer alias
check.run("pick_adodge", function()
	check.eq(AnimPick.slot("a160"), 810); check.eq(AnimPick.length("a160"), 12)
	check.eq(AnimPick.frame("a160", 30), 4 + (30 - 4) % 8, "loops from 4")
	AnimPick.set_attack({ a160 = { frames = 12 }, a300 = { frames = 48 } }) -- gen/combat.lua's motion table names it too
	check.eq(AnimPick.frame("a160", 30), 4 + (30 - 4) % 8, "not a swing: still loops")
	local r = AnimPick.pick({ mode = "adodge", gfr = 6, from = "fall", anim = "a160" })
	check.eq(r.base, "a160"); check.eq(r.seq, "a160", "a cut in (EXE blend 0)"); check.near(r.cycle, 0.5, 1e-9)
	check.eq(AnimPick.pick({ mode = "fall", gfr = 0, from = "a160" }).blend_gfr, Params.blendLoop.value, "Fall as out of a jump")
	AnimPick.set_attack(nil)
end)

check.run("master_lengths", function()
	-- gen/forms.lua master.seq rows (DATA P_EX100_TRIF.mset via the bake)
	AnimPick.set_attack(require("fixtures.combat_ref").motion)
	AnimPick.set_form(4, { a333 = { frames = 254, loop = 254 }, a332 = { frames = 132, loop = 132 },
		a334 = { frames = 52, loop = 52 }, a160 = { frames = 12, loop = 4 } })
	check.eq(AnimPick.length("a333", 4), 254, "D334"); check.eq(AnimPick.length("a332", 4), 132, "D333")
	check.eq(AnimPick.pick({ mode = "airattack", anim = "a334", gfr = 26, form = 4 }).cycle, 0.5, "D332")
	check.eq(AnimPick.pick({ mode = "airattack", anim = "a334", gfr = 0, form = 4, from = "jump" }).blend_gfr, 0, "swings cut in")
	check.eq(AnimPick.pick({ mode = "idle", gfr = 0, form = 4, from = "a334" }).blend_gfr, 0, "and the idle after them")
	check.eq(AnimPick.pick({ mode = "airattack", anim = "a334", gfr = 26 }).base, "fall", "base has none: the air pose, never a missing motion (F1)")
	check.eq(AnimPick.length("a334", 4), 52); check.eq(AnimPick.frame("a160", 13, 4), 5)
	check.eq(AnimPick.length("a333"), 68, "base unchanged"); check.eq(AnimPick.length("a332"), 66)
	AnimPick.set_form(4, nil); AnimPick.set_attack(nil)
end)

check.run("fallback_alias", function()
	local base = { a330 = true, a331 = true }
	local function has(n) return base[n] == true end
	check.eq(AnimPick.alias("a334", has), "a330", "base has no slot 740 (GUESS)")
	check.eq(AnimPick.alias("a331", has), "a331"); check.eq(AnimPick.alias("entry", has), "entry", "no alias: unchanged")
	check.eq(AnimPick.alias("a334", function() return true end), "a334", "the form body has it")
	check.eq(AnimPick.alias("a334", function() return false end), "a334", "nothing to fall back to")
end)

check.run("gb_lengths", function() -- abilities_b task 7: Explosion / Vicinity Break play their own sequences (DATA slots 664 / 680)
	AnimPick.set_attack(require("fixtures.combat_ref").motion)
	for n, len in pairs({ a315 = 88, a319 = 62 }) do
		check.eq(AnimPick.length(n), len, n); check.eq(AnimPick.pick({ mode = "attack", anim = n, gfr = 40 }).base, n)
	end
end)

check.run("gc_lengths", function() -- abilities_c: stage C's six motions play their own sequences (DATA slots 644 .. 788)
	AnimPick.set_attack(require("fixtures.combat_ref").motion)
	for n, len in pairs({ a310 = 76, a316 = 64, a320 = 56, a321 = 72, a342 = 60, a346 = 90 }) do
		check.eq(AnimPick.length(n), len, n); check.eq(AnimPick.pick({ mode = "attack", anim = n, gfr = 40 }).base, n)
	end
end)

-- the rebound in the air: its motion has its mode's name, and track() hands pick() the motion without an anim (it drew idle)
check.run("track_airwall_is_drawn", function()
	local tr = {}
	AnimPick.track(tr, "airattack", 5, 0, "a330")
	for g = 0, 6, 3 do
		local a = AnimPick.track(tr, "airwall", g, 0, "airwall")
		check.eq(a.seq, "airwall", "gfr " .. g); check.eq(a.blend_gfr, 0); check.eq(a.frame, g)
	end
	check.eq(AnimPick.track(tr, "fall", 0, 0).seq, "fall", "out: a cut")
	check.eq(AnimPick.track({}, "wall", 3, 0).seq, "wall")
end)

check.run("empty hands: the Keyblade put away in the middle of a run goes on in KH2's empty-hand run, same foot, and back", function()
	local tr = AnimPick.new()
	local r = AnimPick.track(tr, "run", 30, 0, nil, false, true, 1)
	check.eq(r.base, "run"); check.near(r.frame, 30, 1e-9)
	r = AnimPick.track(tr, "run", 31, 0, nil, false, true, 1, nil, true)
	check.eq(r.base, "nrun"); check.near(r.frame, 30, 1e-9, "from the pose last shown"); check.eq(r.blend_gfr, 8)
	r = AnimPick.track(tr, "run", 36, 0, nil, false, true, 1, nil, true)
	check.near(r.frame, 35, 1e-9)
	r = AnimPick.track(tr, "walk", 0, 0, nil, false, true, 2, nil, true)
	check.eq(r.base, "nwalk"); check.near(r.cycle, 35 / 40, 1e-9, "walk <-> run keeps the cycle")
	r = AnimPick.track(tr, "walk", 4, 0, nil, false, true, 2)
	check.eq(r.base, "walk")
	r = AnimPick.track(tr, "idle", 0, 0, nil, false, true, 3, nil, true)
	check.eq(r.base, "idle", "the field stand is the same slot")
	check.eq(AnimPick.class("nrun"), "field")
end)
