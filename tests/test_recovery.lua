-- Tests for KH2's A010 recovery (recovery work, kh2sora_feature_recovery): core/animpick.lua.
--
-- KH2 (EXE, read in kb_core.c; Dusklight core/stancemove.hpp read): when IDLE (motion 0) is
-- requested and the variant class of the slot playing (ctl +0x30 = slot & 3; 0/1 battle, 2/3 field) differs from the
-- idle slot's, KH2 plays motion 6 = A010 first (blend 0 = a cut), with idle {0, blend 0} queued behind it. Battle mode
-- -> slot 24 (26 GFR, field -> battle), field -> slot 27 (70 GFR, battle -> field). A010 has range 2 only (DATA
-- P_EX100.mset): standing still never re-asks idle, the stick (walk / run, loop blend 8) and the commands cut it.
-- Slot classes: builder/gmod/slots.json (swings 604.. / guard 692 / reflect 168 = variant 0; land 22, roll 838, hurt 42..
-- = variant 2: the only variant of those motions in the bake, so KH2's resolver plays them in battle mode too).
local check = require("lib.check")
local AnimPick = require("kh2sora.core.animpick")
local Params = require("kh2sora.core.params")

local function P(k) return Params[k].value end

AnimPick.set_attack({ a300 = { frames = 48 }, a302 = { frames = 72 }, a304 = { frames = 80 }, a330 = { frames = 40 } })

check.run("recovery: A010 lengths 26 / 70 GFR (DATA P_EX100.mset slots 24 / 27)", function()
	check.eq(P("animA010InLen"), 26)
	check.eq(P("animA010OutLen"), 70)
	check.eq(Params.animA010InLen.src:sub(1, 4), "DATA")
	check.eq(Params.animA010OutLen.src:sub(1, 4), "DATA")
	check.eq(AnimPick.length("a010_24"), 26)
	check.eq(AnimPick.length("a010_27"), 70)
end)

check.run("recovery: variant class per motion (slot & 3 < 2 = battle)", function()
	for _, n in ipairs({ "bidle", "bwalk", "brun", "a300", "a302", "a304", "a330", "guard", "reflect", "a010_24" }) do
		check.eq(AnimPick.class(n), "battle", n)
	end
	for _, n in ipairs({ "idle", "walk", "run", "jump", "fall", "land", "roll", "flinch_f", "flinch_b_low", "blow_f_land",
		"a010_27" }) do
		check.eq(AnimPick.class(n), "field", n)
	end
	check.eq(AnimPick.class("nonsense"), nil)
end)

check.run("recovery: rule = idle asked, class differs -> A010 of the asked class", function()
	check.eq(AnimPick.recovery("a304", "idle"), "a010_27", "swing end in field mode")
	check.eq(AnimPick.recovery("a304", "bidle"), nil, "swing end in battle mode: no A010")
	check.eq(AnimPick.recovery("guard", "idle"), "a010_27")
	check.eq(AnimPick.recovery("land", "bidle"), "a010_24", "landing in battle mode")
	check.eq(AnimPick.recovery("roll", "bidle"), "a010_24")
	check.eq(AnimPick.recovery("flinch_f", "bidle"), "a010_24")
	check.eq(AnimPick.recovery("idle", "bidle"), "a010_24", "battle mode flips while standing")
	check.eq(AnimPick.recovery("bidle", "idle"), "a010_27")
	check.eq(AnimPick.recovery("a304", "walk"), nil, "walk / run never (motion 0 only)")
	check.eq(AnimPick.recovery("bwalk", "idle"), "a010_27")
	check.eq(AnimPick.recovery(nil, "idle"), nil, "nothing played yet")
	check.eq(AnimPick.recovery("land", "idle"), nil)
end)

check.run("recovery: fades into / out of A010 are cuts; the stick leaves it with the loop blend", function()
	local f, src = AnimPick.fade("a304", "a010_27")
	check.eq(f, 0)
	check.eq(src:sub(1, 3), "EXE", src)
	f, src = AnimPick.fade("a010_27", "idle")
	check.eq(f, 0)
	check.eq(src:sub(1, 3), "EXE", src)
	check.eq(AnimPick.fade("a010_24", "bidle"), 0)
	check.eq(AnimPick.fade("a010_27", "walk"), P("blendLoop"), "range 2 + stick: EXE loop blend")
	check.eq(AnimPick.fade("a010_27", "a300"), 0, "a swing from A010: a cut")
	check.eq(AnimPick.fade("a010_27", "roll"), 0)
	check.eq(AnimPick.fade("a010_27", "jump"), 0)
	check.eq(AnimPick.fade("a010_27", "guard"), 0)
end)

-- a swing that ends in field mode: Loco's mode turns idle with its GFR from 0
local function swing_then_idle(on, battle)
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 30, 0, nil, battle, on)
	AnimPick.track(tr, "attack", 0, 0, "a304", battle, on)
	AnimPick.track(tr, "attack", 79, 0.5, "a304", battle, on)
	return tr
end

check.run("recovery off: swing end -> field idle cut as before", function()
	local tr = swing_then_idle(false, false)
	local r = AnimPick.track(tr, "idle", 0, 0, nil, false, false)
	check.eq(r.seq, "idle")
	check.eq(r.base, "idle")
end)

check.run("recovery on: swing end in field mode plays a010_27 0..70, then idle from frame 0 with a cut", function()
	local tr = swing_then_idle(true, false)
	local r = AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	check.eq(r.seq, "a010_27")
	check.eq(r.blend_gfr, 0)
	check.eq(r.frame, 0)
	r = AnimPick.track(tr, "idle", 35, 0.5, nil, false, true)
	check.eq(r.seq, "a010_27")
	check.near(r.frame, 35.5, 1e-9)
	check.near(r.cycle, 35.5 / 70, 1e-9)
	r = AnimPick.track(tr, "idle", 69, 0.9, nil, false, true)
	check.eq(r.seq, "a010_27")
	r = AnimPick.track(tr, "idle", 70, 0.25, nil, false, true)
	check.eq(r.seq, "idle", "queued idle {0, blend 0}")
	check.eq(r.blend_gfr, 0)
	check.near(r.frame, 0.25, 1e-9, "idle starts at A010's end")
	check.eq(r.src:sub(1, 3), "EXE", r.src)
	r = AnimPick.track(tr, "idle", 160, 0, nil, false, true)
	check.near(r.frame, 90, 1e-9)
end)

check.run("recovery on: swing end in battle mode is bidle as before", function()
	local tr = swing_then_idle(true, true)
	local r = AnimPick.track(tr, "idle", 0, 0, nil, true, true)
	check.eq(r.seq, "bidle")
	check.eq(r.frame, 0)
end)

check.run("recovery on: battle mode flips while A010 plays: it plays on, then the other A010 follows", function()
	local tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	local r = AnimPick.track(tr, "idle", 40, 0, nil, true, true)
	check.eq(r.seq, "a010_27", "range 2 only: no re-ask")
	r = AnimPick.track(tr, "idle", 71, 0, nil, true, true)
	check.eq(r.seq, "a010_24", "queued idle in battle: class field -> A010 to battle")
	check.near(r.frame, 1, 1e-9)
	r = AnimPick.track(tr, "idle", 70 + 26 + 2, 0, nil, true, true)
	check.eq(r.seq, "bidle")
	check.near(r.frame, 2, 1e-9)
end)

check.run("recovery on: the stick cuts A010 (walk, loop blend 8); walk back to idle has no A010", function()
	local tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	AnimPick.track(tr, "idle", 20, 0, nil, false, true)
	local r = AnimPick.track(tr, "walk", 0, 0, nil, false, true)
	check.eq(r.seq, "walk_b8")
	check.eq(r.frame, 0)
	r = AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	check.eq(r.base, "idle", "walk (field) -> field idle")
end)

check.run("recovery on: a swing / roll / guard / jump from A010 is a cut into it", function()
	for _, m in ipairs({ { "attack", "a300", "a300" }, { "roll", nil, "roll" }, { "guard", nil, "guard" },
		{ "jump", nil, "jump" } }) do
		local tr = swing_then_idle(true, false)
		AnimPick.track(tr, "idle", 10, 0, nil, false, true)
		local r = AnimPick.track(tr, m[1], 0, 0, m[2], false, true)
		check.eq(r.seq, m[3], m[1])
		check.eq(r.blend_gfr, 0, m[1])
	end
end)

check.run("recovery on: land / roll / hurt ending in battle mode play a010_24, then bidle", function()
	for _, m in ipairs({ { "land", nil }, { "roll", nil }, { "flinch", "flinch_f" } }) do
		local tr = AnimPick.new()
		AnimPick.track(tr, m[1], 0, 0, m[2], true, true)
		AnimPick.track(tr, m[1], 20, 0, m[2], true, true)
		local r = AnimPick.track(tr, "idle", 0, 0.5, nil, true, true)
		check.eq(r.seq, "a010_24", m[1])
		check.near(r.frame, 0.5, 1e-9, m[1])
		r = AnimPick.track(tr, "idle", 26, 0.5, nil, true, true)
		check.eq(r.seq, "bidle", m[1])
		check.near(r.frame, 0.5, 1e-9, m[1])
	end
end)

check.run("recovery on: battle mode flips while standing: A010 (cut) instead of the 8-GFR loop fade", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	AnimPick.track(tr, "idle", 100, 0, nil, false, true)
	local r = AnimPick.track(tr, "idle", 101, 0, nil, true, true)
	check.eq(r.seq, "a010_24")
	check.eq(r.frame, 0)
	r = AnimPick.track(tr, "idle", 101 + 26 + 3, 0, nil, true, true)
	check.eq(r.seq, "bidle")
	check.near(r.frame, 3, 1e-9)
	r = AnimPick.track(tr, "idle", 400, 0, nil, false, true)
	check.eq(r.seq, "a010_27")
	-- off: the s7 loop fade stays
	tr = AnimPick.new()
	AnimPick.track(tr, "idle", 100, 0, nil, false, false)
	check.eq(AnimPick.track(tr, "idle", 101, 0, nil, true, false).seq, "bidle_b8")
end)

check.run("recovery on: walking off a ledge during A010 is a walk-off fall", function()
	local tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 10, 0, nil, false, true)
	local r = AnimPick.track(tr, "fall", 0, 0, nil, false, true)
	check.eq(r.blend_gfr, P("blendLong"))
end)

-- fix round 1 (review-recovery.md)
check.run("recovery on: a different Loco mode that resolves to idle ends A010 (loco ~= tr.loco)", function()
	local tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	check.eq(AnimPick.track(tr, "idle", 20, 0, nil, false, true).seq, "a010_27")
	-- an unknown mode name falls back to idle (motion_of) but is not Loco's idle: not KH2's queue any more
	local r = AnimPick.track(tr, "nonsense", 21, 0, nil, false, true)
	check.eq(r.base, "idle")
end)

check.run("recovery on: a hitch that passes two A010 ends at once lands in the right one", function()
	local tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	AnimPick.track(tr, "idle", 60, 0, nil, true, true) -- battle mode flipped meanwhile: 27 plays on
	local r = AnimPick.track(tr, "idle", 70 + 26 + 5, 0, nil, true, true) -- one call past 27's end AND 24's end
	check.eq(r.seq, "bidle")
	check.near(r.frame, 5, 1e-9)
	tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	AnimPick.track(tr, "idle", 60, 0, nil, true, true)
	r = AnimPick.track(tr, "idle", 80, 0, nil, true, true) -- past 27's end, inside 24
	check.eq(r.seq, "a010_24")
	check.near(r.frame, 10, 1e-9)
end)

check.run("recovery on: a new mode instance (mseq) not seen in between drops a stale A010", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "attack", 0, 0, "a304", false, true, 5)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true, 6)
	check.eq(AnimPick.track(tr, "idle", 10, 0, nil, false, true, 6).seq, "a010_27")
	-- jump / fall / land passed undrawn (out of PVS); idle again with a later instance, its GFR from 0
	local r = AnimPick.track(tr, "idle", 3, 0, nil, false, true, 10)
	check.eq(r.base, "idle", "not the old A010 replayed")
	check.near(r.frame, 3, 1e-9)
	-- no mseq (offline callers): the old behaviour
	tr = swing_then_idle(true, false)
	AnimPick.track(tr, "idle", 0, 0, nil, false, true)
	check.eq(AnimPick.track(tr, "idle", 10, 0, nil, false, true).seq, "a010_27")
end)

check.run("recovery on: idle time going backwards (a new idle the tracker did not see start) drops A010", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 100, 0, nil, false, true)
	AnimPick.track(tr, "idle", 101, 0, nil, true, true) -- flip while standing: a010_24 from t0 = 101
	local r = AnimPick.track(tr, "idle", 2, 0, nil, true, true) -- a new idle instance at GFR 2
	check.eq(r.base, "bidle")
end)

check.run("recovery: the SLOT table equals builder/gmod/slots.json", function()
	local f = assert(io.open("builder/gmod/slots.json", "r"))
	local txt = f:read("*a")
	f:close()
	local n = 0
	for name, slot in txt:gmatch('"([%w_]+)"%s*:%s*(%d+)') do
		n = n + 1
		check.eq(AnimPick.slot(name), tonumber(slot), name)
	end
	check.eq(n > 30, true, "parsed slots.json")
	for _, name in ipairs({ "a010_24", "a010_27", "bidle", "a304", "land" }) do
		check.eq(AnimPick.slot(name) ~= nil, true, name)
	end
end)

-- user 2026-12-16: Quick Run ended with a snap. A151 (slot 818) ends in the Fall pose, the feet 36 cm up (EXE queues Fall
-- behind it), 45 cm from the idle; Land (slot 22) starts near it and ends on the idle's pose. Drawn only: Loco is free at once.
check.run("test_qrun_end_lands", function()
	local function seqs(battle, to, stop)
		local tr, out, last = AnimPick.new(), {}, nil
		for g = 0, 34, 2 do last = AnimPick.track(tr, "qrun_end", g, 0, nil, battle, true, 1).seq end
		for g = 0, stop or 70, 2 do
			local r = AnimPick.track(tr, to or "idle", g, 0, nil, battle, true, 2)
			if r.seq ~= last then last = r.seq; out[#out + 1] = last .. "@" .. g; check.near(r.frame, 0, 2.01, "from its start") end
		end
		return table.concat(out, " "), tr
	end
	check.eq((seqs(false)), "land_b8@0 idle@26")
	check.eq((seqs(true)), "land_b8@0 a010_24@26 bidle@52", "in battle the Keyblade comes up after it, as after every Land")
	check.eq((seqs(false, "run")), "run_b8@0", "the stick: no landing")
	local _, tr = seqs(false, "idle", 10)
	check.eq(AnimPick.track(tr, "run", 0, 0, nil, false, true, 3).seq, "run_b8", "the stick cuts it")
	_, tr = seqs(false, "idle", 10)
	check.eq(AnimPick.track(tr, "jump", 0, 0, nil, false, true, 3).seq, "jump", "a command cuts it")
	_, tr = seqs(false, "idle", 10)
	check.eq(AnimPick.track(tr, "idle", 0, 0, nil, false, true, 9).seq, "idle", "another idle the tracker did not see start")
end)

-- user 2026-12-16 (Limit Form's Dodge Roll snapped to the stand): a form has ONE idle, slot 0 = the battle class (DATA P_EX100_*.mset),
-- in field mode too, so KH2's A010 rule sees battle there; Final and Anti have only battle slots, no A010 ever
check.run("test_recovery_forms", function()
	local LIMIT, WISDOM, FINAL, ANTI = 3, 2, 5, 6
	AnimPick.set_form(LIMIT, { idle = { frames = 300, loop = 0 }, bidle = { frames = 300, loop = 0 }, roll = { frames = 52, loop = 52 }, a010_24 = { frames = 26, loop = 26 } })
	AnimPick.set_form(WISDOM, { idle = { frames = 142, loop = 0 }, bidle = { frames = 142, loop = 0 }, a010_24 = { frames = 40, loop = 40 } })
	AnimPick.set_form(FINAL, { idle = { frames = 160, loop = 0 }, bidle = { frames = 160, loop = 0 }, land = { frames = 32, loop = 32 }, a010_24 = { frames = 36, loop = 36 } })
	AnimPick.set_form(ANTI, { idle = { frames = 354, loop = 0 }, bidle = { frames = 354, loop = 0 }, land = { frames = 14, loop = 14 }, a010_24 = { frames = 354, loop = 0 } })
	local function seqs(form, from, battle, anim)
		local tr, out, last = AnimPick.new(), {}, nil
		for g = 0, 12, 2 do last = AnimPick.track(tr, from, g, 0, anim, battle, true, 1, form).seq end
		for g = 0, 90, 2 do
			local q = AnimPick.track(tr, "idle", g, 0, nil, battle, true, 2, form).seq
			if q ~= last then last = q; out[#out + 1] = q .. "@" .. g end
		end
		return table.concat(out, " ")
	end
	check.eq(seqs(LIMIT, "roll", false), "a010_24@0 idle@26", "Limit's roll outside a battle")
	check.eq(seqs(LIMIT, "roll", true), "a010_24@0 bidle@26")
	check.eq(seqs(WISDOM, "land", false), "a010_24@0 idle@40", "the form's own A010 length")
	check.eq(seqs(WISDOM, "qrun_end", true), "land_b8@0 a010_24@26 bidle@66")
	check.eq(seqs(LIMIT, "guard", false), "idle@0", "battle -> battle: no A010 (it played a wrong one)")
	for _, f in ipairs({ FINAL, ANTI }) do
		check.eq(seqs(f, "land", false), "idle@0"); check.eq(seqs(f, "land", true), "bidle@0")
	end
	local tr = AnimPick.new()
	AnimPick.track(tr, "idle", 0, 0, nil, false, true, 1, LIMIT)
	check.eq(AnimPick.track(tr, "idle", 20, 0, nil, true, true, 1, LIMIT).base, "bidle", "a battle starts while he stands: the same pose, no A010")
	for _, f in ipairs({ LIMIT, WISDOM, FINAL, ANTI }) do AnimPick.set_form(f, {}) end
end)
