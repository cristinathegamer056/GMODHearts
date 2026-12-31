-- core/bosssnd.lua (plan 5 Task 7): which of a boss's motion sounds a client plays when, and which voice wins.
local check = require("lib.check")
local BossSnd = require("kh2sora.core.bosssnd")

local SEC = {
	trig = {
		roxas_1 = { { 14, "se", 393017 }, { 52, "se", 393016 } },
		roxas_16 = { { 0, "voice", 6 } },
		roxas_201 = { { 10, "se", 393019 }, { 66, "se", 393020 }, { 200, "se", 393024 } },
		roxas_212_161 = { { 12, "voice", 27 } },
		roxas_cap253 = { { 1, "se", 393081 }, { 120, "row", 5 } },
		roxas_cap254 = { { 1, "se", 393082 } },
	},
	len = { roxas_1 = { 76, 0 }, roxas_16 = { 28, 8 }, roxas_201 = { 266, 266 }, roxas_212_161 = { 36, 36 },
		roxas_cap253 = { 210, 210 }, roxas_cap254 = { 200, 200 } },
}
local M = BossSnd.motions(SEC)
local function rec(slot, start, o)
	local r = { slot = slot, set = 1, start = start, f0 = 0, speed = 1, blend = 0 }
	for k, v in pairs(o or {}) do r[k] = v end
	return r
end
local function str(evs)
	local t = {}
	for _, e in ipairs(evs) do t[#t + 1] = e == BossSnd.CUT and "cut" or e.kind .. e.id end
	return table.concat(t, " ")
end
-- runs the drawn time from a to b at fps; recs = { {seen at, rec}, .. } -> the events, "cut" at a new motion
local function play(st, recs, a, b, fps)
	local out, t, i = {}, a, 1
	local cur
	while t <= b + 1e-9 do
		while recs[i] and recs[i][1] <= t + 1e-9 do cur = recs[i][2]; i = i + 1 end
		local s = str(BossSnd.motion(st, "roxas", cur, t, M))
		if s ~= "" then out[#out + 1] = s end
		t = t + 1 / fps
	end
	return table.concat(out, " ")
end

check.run("his motion's triggers play once each at their frames, whatever the frame rate", function()
	for _, fps in ipairs({ 20, 60, 240 }) do
		check.eq(play(BossSnd.track(), { { 0, rec(201, 1) } }, 0.9, 6, fps), "cut se393019 se393020 se393024", fps .. " fps")
	end
end)

check.run("a loop plays its triggers every round; one before the loop's start plays once", function()
	check.eq(play(BossSnd.track(), { { 0, rec(1, 1) } }, 0.9, 1 + 152 / 60 - 0.01, 60),
		"cut se393017 se393016 se393017 se393016", "two rounds of the walk")
	check.eq(play(BossSnd.track(), { { 0, rec(16, 1) } }, 0.9, 4, 60), "cut voice6")
end)

check.run("a client that sees him first in the middle of a motion plays only what comes after", function()
	check.eq(play(BossSnd.track(), { { 0, rec(201, 1) } }, 1 + 100 / 60, 6, 60), "cut se393024")
	local st = BossSnd.track()
	play(st, { { 0, rec(201, 1) } }, 0.9, 1.05, 60)
	BossSnd.away(st) -- out of the PVS
	check.eq(play(st, { { 0, rec(201, 1) } }, 1 + 100 / 60, 6, 60), "cut se393024", "back again: no burst")
end)

-- Xigbar's line of the start scene (24, on frame 0 of motion 231, 252 GFR round, his first motion) came 4.2 s late: his entity is first drawn 3 to 7 GFR after its start
-- (log: "BOSS draw ent=84 seq=p231 frame=6.9"), so it was taken for one seen in the middle; and it was said at the loop's seam, where KH2 fires only what comes AFTER the loop's
-- start (EXE: from < F <= to). FOOTAGE: once, 0.2 s after the first picture
check.run("a body's very first motion is heard from its beginning though it is drawn a few frames late; the loop's seam says nothing twice", function()
	local X = BossSnd.motions({ trig = { xigbar_231 = { { 0, "voice", 24 }, { 100, "se", 320001 } } }, len = { xigbar_231 = { 252, 0 } } }, "xigbar")
	local function heard(first, fps, until_)
		local st, out = BossSnd.track(), {}
		for i = 0, (until_ - first) * fps do
			local t = first + i / fps
			-- (the server sends the record again at the seam: KH2's step 0 -> 2)
			local r = t < 1 + 251 / 60 and rec(231, 1, { f0 = 1 }) or rec(231, 1 + 251 / 60, { f0 = 1 })
			for _, e in ipairs(BossSnd.motion(st, "xigbar", r, t, X)) do if e ~= BossSnd.CUT then out[#out + 1] = ("%s@%.1f"):format(e.kind .. e.id, t) end end
		end
		return table.concat(out, " ")
	end
	for _, fps in ipairs({ 60, 144 }) do check.eq((heard(1.1, fps, 8)):gsub("@[%d.]+", ""), "voice24 se320001 se320001", fps .. " fps") end
	check.eq(heard(1.1, 60, 2), "voice24@1.1")
	check.eq(heard(1 + 40 / 60, 60, 2), "", "over LATE: he came in the middle of it")
end)

-- D-BOSS-497: no Heartless or Nobody and none of the three older bosses has a sound in the first 0.2 s of its first motion, so the rule above gives them nothing at their spawn; who only
-- comes to see one later, just after a motion began, hears what is still to come, as in 2.1.0 (the Dusk's 181 and the Knight's 201 have a sound on frame 2)
check.run("a Heartless, a Nobody, Roxas, Axel, Sephiroth: seen first just after a motion began, nothing of it is made up for", function()
	for _, name in ipairs({ "shadow", "dusk", "soldier", "neoshadow", "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer", "roxas", "axel", "sephiroth" }) do
		local X = BossSnd.motions({ trig = { [name .. "_181"] = { { 2, "se", 1 }, { 14, "se", 2 } } }, len = { [name .. "_181"] = { 90, 90 } } }, name)
		local st, out = BossSnd.track(), {}
		for i = 0, 60 do out[#out + 1] = str(BossSnd.motion(st, name, rec(181, 1), 1 + (7 + i) / 60, X)) end
		check.eq((table.concat(out, " "):gsub("%s+", " "):gsub(" $", "")), "cut se2", name)
	end
end)

-- D-BOSS-498: a loop is a loop when the motion's time passes its end (EXE: [+0x44] >= [+0x40], then - length + top), however short it is. The Large Body's charge (205): 122 GFR, its
-- loop from 98, a sound on 102 and 114. A round of 24 GFR was taken for a correction of the drawn frame, and after the first no step was heard
check.run("a short loop sounds in every round, whatever the frame rate; a correction in it, over its seam too, sounds nothing twice", function()
	local X = BossSnd.motions({ trig = { largebody_205 = { { 46, "se", 31 }, { 102, "se", 1 }, { 114, "se", 2 } } }, len = { largebody_205 = { 122, 98 } } }, "largebody")
	local function heard(fps, recs, speed)
		local st, out = BossSnd.track(), {}
		for i = 0, 188 * fps / 60 / (speed or 1) do
			local t = 1 + (i + 0.01) / fps
			local r = rec(205, 1, { speed = speed or 1 })
			for _, x in ipairs(recs or {}) do if t >= x.start then r = x end end
			for _, e in ipairs(BossSnd.motion(st, "largebody", r, t, X)) do if e ~= BossSnd.CUT then out[#out + 1] = e.id end end
		end
		return table.concat(out, " ")
	end
	local all = "31 1 2 1 2 1 2 1 2" -- 46, 102, 114, 126, 138, 150, 162, 174, 186
	for _, fps in ipairs({ 15, 20, 60, 144, 240 }) do check.eq(heard(fps), all, fps .. " fps") end
	check.eq(heard(60, nil, 1.5), all, "faster")
	-- the server's corrections: 3 GFR back in the round, 3 back over the seam (124 -> 121), 3 on over it (121 -> 100)
	check.eq(heard(60, { rec(205, 1 + 116 / 60, { f0 = 113 }) }), "31 1 2 1 2 1 2 1", "back")
	check.eq(heard(60, { rec(205, 1 + 124 / 60, { f0 = 121 }) }), "31 1 2 1 2 1 2 1", "back over the seam")
	check.eq(heard(60, { rec(205, 1 + 121 / 60, { f0 = 100 }) }), all, "on over the seam")
	check.eq(heard(60, { rec(205, 1 + 127 / 60, { f0 = 121 }) }), "31 1 2 1 2 1 2 1", "back over the seam and over a sound: that one is not said again")
end)

-- what is heard of it: an id that still sounds is not started again (EXE), and the 30 is 0.62 s long: two starts a charge of 190 GFR (our recording: the second 1.73 s after the 31)
check.run("the Large Body's charge: its 30 begins twice", function()
	local X = BossSnd.motions({ trig = { largebody_205 = { { 46, "se", 31 }, { 102, "se", 30 }, { 114, "se", 30 } } }, len = { largebody_205 = { 122, 98 } } }, "largebody")
	for _, fps in ipairs({ 30, 60, 144 }) do
		local st, ends, out = BossSnd.track(), 0, {}
		for i = 0, 189 * fps / 60 do
			local t = 1 + (i + 0.01) / fps
			for _, e in ipairs(BossSnd.motion(st, "largebody", rec(205, 1), t, X)) do
				if e.id == 30 and t >= ends then out[#out + 1] = ("%.1f"):format(t - 1 - 46 / 60); ends = t + 0.62 end
			end
		end
		check.eq(table.concat(out, " "), "0.9 1.7", fps .. " fps")
	end
end)

-- Axel's 208: 30 GFR, its loop from 18, his line 17 on 18. KH2 asks for it once, not at each seam (EXE: from < F <= to). (His script's 18, priority 1, 1.17 s, starts with it: 17 must not come after it)
check.run("Axel's 208: his 17 is asked for once, not again at each seam", function()
	local X = BossSnd.motions({ trig = { axel_208 = { { 17, "se", 262052 }, { 18, "voice", 17 } } }, len = { axel_208 = { 30, 18 } } }, "axel")
	local function said(script)
		local st, v, out, begun = BossSnd.track(), {}, {}, nil
		if script then BossSnd.voice(v, 1, 1, 1.17, nil, nil, 1) end
		for i = 0, 102 do
			local t = 1 + i / 60
			local evs = BossSnd.motion(st, "axel", rec(208, 1), t, X)
			for k, e in ipairs(evs) do
				if e == BossSnd.CUT then begun = evs.at[k]
				elseif e.kind == "voice" and BossSnd.voice(v, t, 0, 0.45, 1, e.f, evs.at[k], begun) then out[#out + 1] = e.id .. "@" .. i end
			end
		end
		return table.concat(out, " ")
	end
	check.eq(said(false), "17@18")
	check.eq(said(true), "", "18 has the higher priority")
end)

check.run("a correction of the same motion is no new start; a real restart is", function()
	local st = BossSnd.track()
	check.eq(play(st, { { 0, rec(201, 1) }, { 1.3, rec(201, 1.4, { f0 = 26 }) }, { 1.5, rec(201, 1.6, { f0 = 34, speed = 0.5 }) } }, 0.9, 12, 60),
		"cut se393019 se393020 se393024", "f0 26 at 1.4 s, 2 GFR behind; then half speed")
	st = BossSnd.track()
	check.eq(play(st, { { 0, rec(201, 1) }, { 1.3, rec(201, 1.4) } }, 0.9, 1.8, 60), "cut se393019 cut se393019", "from 0 again")
	st = BossSnd.track() -- the walk's record sent again right behind its seam
	check.eq(play(st, { { 0, rec(1, 1) }, { 2.2, rec(1, 1 + 76.5 / 60, { f0 = 1 }) } }, 0.9, 1 + 100 / 60, 60), "cut se393017 se393016 se393017")
end)

check.run("a blend holds the start frame (speed 0): cut at its start, the start's sounds when it is over (EXE)", function()
	local recs = { { 0, rec(16, 1, { blend = 8, speed = 0 }) }, { 1.05, rec(16, 1.1, { blend = 8 }) } }
	local st = BossSnd.track()
	check.eq(play(st, { recs[1] }, 0.9, 1.095, 60), "cut")
	check.eq(play(st, recs, 1.1, 3, 60), "voice6")
	st = BossSnd.track() -- the start frame is not 0: from there on
	check.eq(play(st, { { 0, rec(201, 1, { blend = 8, speed = 0, f0 = 66 }) }, { 1.05, rec(201, 1.1, { blend = 8, f0 = 66 }) } }, 0.9, 6, 60), "cut se393020 se393024")
	st = BossSnd.track() -- another motion before the blend was over: nothing of the first
	check.eq(play(st, { { 0, rec(16, 1, { blend = 8, speed = 0 }) }, { 1.02, rec(201, 1.05) } }, 0.9, 1.3, 60), "cut cut se393019")
	-- the finish's freeze: a cut that starts at speed 0 has its first sounds, a motion that runs already goes on as it was
	st = BossSnd.track()
	check.eq(play(st, { { 0, rec(16, 1, { speed = 0 }) } }, 0.9, 1.1, 60), "cut voice6", "in the freeze")
	check.eq(play(st, { { 0, rec(16, 1, { speed = 0 }) }, { 1.4, rec(16, 1.5) } }, 1.12, 3, 60), "", "and not again")
	st = BossSnd.track()
	check.eq(play(st, { { 0, rec(201, 1, { blend = 8, f0 = 1 }) }, { 1.2, rec(201, 1.3, { blend = 8, f0 = 19, speed = 0 }) }, { 1.8, rec(201, 1.9, { blend = 8, f0 = 19 }) } },
		0.9, 7, 60), "cut se393019 se393020 se393024")
end)

check.run("a hitch: what a motion or hold that began in it should have played more than 0.5 s ago is left out", function()
	local st = BossSnd.track()
	BossSnd.motion(st, "roxas", rec(0, 1), 1, M)
	check.eq(str(BossSnd.motion(st, "roxas", rec(201, 1.1), 1.1 + 85 / 60, M)), "cut se393020", "85 GFR on: 19 (at 10) is 1.25 s old, 20 (at 66) 0.3 s")
	st = BossSnd.track()
	BossSnd.motion(st, "roxas", rec(0, 1), 1, M)
	check.eq(str(BossSnd.motion(st, "roxas", rec(212, 1.1, { set = 161 }), 3, M)), "cut", "a motion over long ago")
	st = BossSnd.track()
	BossSnd.motion(st, "roxas", rec(0, 1), 1, M)
	check.eq(str(BossSnd.motion(st, "roxas", rec(201, 1.1, { speed = 0.5 }), 1.1 + 85 / 60, M)), "cut", "half speed: 19 at 0.33 s, 1.08 s ago")
	st = BossSnd.track()
	BossSnd.motion(st, "roxas", rec(0, 1), 1.0, M); BossSnd.motion(st, "roxas", rec(16, 1.2), 1.1, M); BossSnd.motion(st, "roxas", rec(0, 1.3), 1.15, M)
	check.eq(str(BossSnd.motion(st, "roxas", rec(0, 1.3), 3, M)), "cut cut", "two motions, both old")
	local h = BossSnd.track()
	BossSnd.held(h, nil, 0, 0, 1, M)
	check.eq(str(BossSnd.held(h, "roxas_cap253", 125, 1, 1 + 125 / 60, M)), "cut row5", "its cue 81 is 2 s old")
end)

check.run("a hitch inside a running motion or hold: the age alone decides; a loop's next sounds still come, and nothing twice", function()
	local function after(name_, seen, now, r)
		local st = BossSnd.track()
		BossSnd.motion(st, "roxas", rec(0, 0.5), 0.9, M)
		for g = 0, seen do BossSnd.motion(st, "roxas", r or rec(name_, 1), 1 + g / 60, M) end
		return str(BossSnd.motion(st, "roxas", r or rec(name_, 1), 1 + now / 60, M)), st
	end
	check.eq((after(201, 30, 70)), "se393020", "40 GFR, the trigger 4 GFR old")
	check.eq((after(201, 30, 95)), "se393020", "29 GFR old"); check.eq((after(201, 30, 97)), "", "31 GFR old")
	check.eq((after(201, 5, 62)), "", "393019 is 52 GFR old")
	-- the walk (76 GFR round, triggers 14 and 52)
	for _, fps in ipairs({ 60, 24 }) do
		local s, st = after(1, 56, 116) -- a second: 14 of the next round is 26 GFR old
		check.eq(s, "se393017"); check.eq(play(st, { { 0, rec(1, 1) } }, 1 + 117 / 60, 1 + 170 / 60, fps), "se393016 se393017", "the rounds go on")
	end
	check.eq((after(1, 30, 30 + 76 * 3)), "se393017", "whole rounds: the newest one's")
	check.eq((after(1, 45, 78)), "se393016", "over the seam: 26 GFR ago"); check.eq((after(16, 2, 2 + 40)), "", "the voice before the loop's start is not said again")
	-- a one-shot that ended in the hitch
	check.eq((after(201, 150, 280)), "", "at 200: 80 GFR old, though he stands at 266")
	-- half speed: seconds, not frames
	check.eq((after(201, 40, 160, rec(201, 1, { speed = 0.5 }))), "se393020", "28 GFR of time"); check.eq((after(201, 40, 164, rec(201, 1, { speed = 0.5 }))), "")
	-- held
	local function held(seen, now)
		local h = BossSnd.track()
		BossSnd.held(h, nil, 0, 0, 0.9, M)
		for g = 0, seen do BossSnd.held(h, "roxas_cap253", g, 1, 1 + g / 60, M) end
		local a = str(BossSnd.held(h, "roxas_cap253", now, 1, 1 + now / 60, M))
		return a, str(BossSnd.held(h, "roxas_cap253", now + 1, 1, 1 + (now + 1) / 60, M))
	end
	local a, b = held(80, 124); check.eq(a, "row5", "44 GFR, 4 GFR old"); check.eq(b, "")
	check.eq((held(80, 151)), "", "31 GFR old")
	-- out of sight is no hitch: nothing old, however young
	local _, st = after(201, 30, 31); BossSnd.away(st)
	check.eq(str(BossSnd.motion(st, "roxas", rec(201, 1), 1 + 70 / 60, M)), "cut")
	local h = BossSnd.track()
	BossSnd.held(h, nil, 0, 0, 0.9, M); BossSnd.held(h, "roxas_cap253", 80, 1, 1 + 80 / 60, M); BossSnd.away(h)
	check.eq(str(BossSnd.held(h, "roxas_cap253", 124, 1, 1 + 124 / 60, M)), "")
end)

check.run("a motion that starts in its middle does not play the sounds before it", function()
	check.eq(play(BossSnd.track(), { { 0, rec(201, 1, { f0 = 60 }) } }, 0.9, 1.3, 60), "cut se393020")
end)

check.run("two motions between two frames of a slow client: both play their start", function()
	local st = BossSnd.track()
	BossSnd.motion(st, "roxas", rec(0, 1), 1.0, M)
	BossSnd.motion(st, "roxas", rec(16, 1.2), 1.1, M) -- known before the drawn time reaches it
	BossSnd.motion(st, "roxas", rec(212, 1.25, { set = 161 }), 1.15, M)
	check.eq(str(BossSnd.motion(st, "roxas", rec(212, 1.25, { set = 161 }), 1.24, M)), "cut voice6")
	check.eq(str(BossSnd.motion(st, "roxas", rec(212, 1.25, { set = 161 }), 1.48, M)), "cut voice27", "set 2's own 212")
end)

check.run("held: the capture's sounds at their frames, once; none for a client that comes later", function()
	local h = BossSnd.track()
	local function at(name, frame, t0, now) return str(BossSnd.held(h, name, frame, t0, now, M)) end
	check.eq(at(nil, 0, 0, 1), "")
	check.eq(at("roxas_cap253", 4, 1, 1.07), "cut se393081", "the hold arrives 4 GFR late (lag)")
	check.eq(at("roxas_cap253", 119, 1, 1.3), ""); check.eq(at("roxas_cap253", 121, 1, 1.35), "row5")
	check.eq(at("roxas_cap254", 1, 1.4, 1.42), "cut se393082", "the next capture")
	check.eq(at(nil, 0, 0, 1.5), "cut"); check.eq(at(nil, 0, 0, 1.6), "")
	check.eq(at("roxas_cap253", 1, 1.7, 1.72), "cut se393081", "held again")
	check.eq(str(BossSnd.held(BossSnd.track(), "roxas_cap253", 60, 1, 2, M)), "cut", "first seen in the middle")
	BossSnd.away(h)
	check.eq(at("roxas_cap253", 60, 1.7, 2.7), "", "the same hold, seen again: what sounds goes on")
	BossSnd.away(h); check.eq(at(nil, 0, 0, 3), "cut", "it ended out of sight")
	check.eq(at("roxas_cap253", 1, 4, 4.02), "cut se393081"); BossSnd.away(h); check.eq(at("roxas_cap254", 60, 5, 6), "cut")
end)

check.run("a capture's effect triggers come with its sounds; a voice trigger's own priority is kept", function()
	local T = BossSnd.motions({ trig = { roxas_cap253 = { { 1, "se", 393081 } }, roxas_9 = { { 0, "voice", 3, 2 } } }, len = { roxas_cap253 = { 210, 210 }, roxas_9 = { 20, 20 } } },
		"roxas", { [253] = { len = 210, loop_top = 210, ft = { { 1, 126, { 66 } }, { 8, 1, { 393, 81 } } } }, [252] = { len = 40, loop_top = 40, ft = { { 1, 0, { 72 } } } } })
	check.eq(#T.roxas_cap253.trig, 2); check.eq(T.roxas_cap253.trig[2].kind, "fx"); check.eq(T.roxas_cap253.trig[2].id, 66); check.eq(T.roxas_cap253.trig[2].f, 126)
	check.eq(T.roxas_cap252.trig[1].id, 72); check.eq(T.roxas_cap252.len, 40); check.eq(T.roxas_9.trig[1].prio, 2); check.eq(T.roxas_cap253.trig[1].prio, nil)
end)

check.run("a voice still speaking is only cut by one of the same or a higher priority (EXE)", function()
	local v = {}
	check.eq(BossSnd.voice(v, 10, 5, 1.2), true, "the death line 9, priority 5")
	check.eq(BossSnd.voice(v, 10.1, 0, 0.3), false, "motion 131's own")
	check.eq(BossSnd.voice(v, 10.2, 5, 0.3), true)
	check.eq(BossSnd.voice(v, 10.6, 0, 0.3), true, "over: free")
	check.eq(BossSnd.voice(v, 10.7, 0, 0), true, "equal; a cue with no audio")
	check.eq(BossSnd.voice(v, 10.7, 0, 1), true)
end)

check.run("a second line of the same motion is lost while the first one sounds, and up to 3 GFR after it", function()
	local v = {}
	local function say(now, prio, dur, inst, f) return BossSnd.voice(v, now, prio, dur, inst, f) end
	check.eq(say(10, 0, 0.491, 7, 27), true, "17")
	check.eq(say(10.517, 0, 0.279, 7, 58), false, "10, 1.5 GFR after the end of 17's clip")
	check.eq(say(10.85, 0, 0.341, 7, 78), true, "11"); check.eq(say(11.133, 0, 0.327, 7, 95), false, "12")
	check.eq(say(11.533, 0, 0.379, 7, 119), true, "14")
	check.eq(say(11.6, 0, 0.37, 8, 0), true, "another motion's line cuts it")
	check.eq(say(11.65, 5, 1, 8, 1), true, "a higher priority always does")
	check.eq(say(11.7, 5, 1), true, "the script's own, as the EXE says")
	check.eq(say(20, 0, 1, 9, 50), true); check.eq(say(20.1, 0, 1, 9, 5), true, "the motion went round")
end)

-- Data Axel's storm (FOOTAGE, 7 of 7 storms in three fights: 17 at 126 and 163 GFR after 23 and nothing else before 22): his script says 23 (1.843 s, priority 0) in
-- the frame 205 begins, and 205's own lines are due 110, 126, 147, 163 and 182 GFR later (its GFR 105, 121, 142, 158, 177). The slice: 27 (0.533 s,
-- priority 1), then 10 at 23 (lost) and 12 at 48 GFR (heard, 5 of 5)
check.run("the script's own line holds its motion's lines back as one of the motion's does", function()
	local v, said = {}, {}
	check.eq(BossSnd.voice(v, 100, 0, 1.843, nil, nil, 100), true, "23")
	for _, l in ipairs({ { 110, 105, 0.45 }, { 126, 121, 0.45 }, { 147, 142, 0.45 }, { 163, 158, 0.45 }, { 182, 177, 0.6 } }) do
		local at = 100 + l[1] / 60
		if BossSnd.voice(v, at + 0.04, 0, l[3], 8, l[2], at, 100) then said[#said + 1] = l[2] end -- (a slow PC: 0.04 s late)
	end
	check.eq(table.concat(said, " "), "121 158")
	v = {}
	check.eq(BossSnd.voice(v, 100, 0, 1, nil, nil, 100), true)
	check.eq(BossSnd.voice(v, 100.5, 0, 1, 9, 0, 100.5, 100.5), true, "a motion that begins later cuts it, as before")
	v = {}
	check.eq(BossSnd.voice(v, 100, 0, 1, nil, nil, 100), true)
	check.eq(BossSnd.voice(v, 100.5, 5, 1, 8, 30, 100.5, 100), true, "a higher priority always does")
	v = {}
	check.eq(BossSnd.voice(v, 100, 1, 0.533, nil, nil, 100), true, "27")
	check.eq(BossSnd.voice(v, 100 + 23 / 60, 0, 0.355, 8, 18, 100 + 23 / 60, 100), false, "10")
	check.eq(BossSnd.voice(v, 100 + 48 / 60, 0, 0.6, 8, 43, 100 + 48 / 60, 100), true, "12")
end)

check.run("each event says when it was due, a motion's beginning too, whatever the frame rate", function()
	for _, fps in ipairs({ 15, 60 }) do
		local st, got = BossSnd.track(), {}
		for i = 0, 3 * fps do
			local evs = BossSnd.motion(st, "roxas", rec(201, 1), 0.9 + i / fps, M)
			for k, e in ipairs(evs) do got[#got + 1] = ("%s %.3f"):format(e == BossSnd.CUT and "cut" or e.id, evs.at[k]) end
		end
		check.eq(table.concat(got, " | "), "cut 1.000 | 393019 1.167 | 393020 2.100", fps)
	end
end)

check.run("the same sound at the same place and time plays once", function()
	local l = {}
	local p = { x = 0, y = 0, z = 0 }
	check.eq(BossSnd.heard(l, 393039, p, 5), false); check.eq(BossSnd.heard(l, 393039, { x = 10, y = 0, z = 0 }, 5.01), true)
	check.eq(BossSnd.heard(l, 393039, { x = 500, y = 0, z = 0 }, 5.01), false, "another place: a second light column")
	check.eq(BossSnd.heard(l, 393040, p, 5.01), false); check.eq(BossSnd.heard(l, 393039, p, 5.2), false, "later")
	check.eq(#l, 1, "old entries go")
end)

-- EXE: EXE gives each sound its distances (EXE): full up to 560, nothing from 3550 on (10 * 142 * 2.5, EXE), straight between (EXE). KH cm
check.run("an enemy is as loud as KH2 has it against Sora's own sounds, whatever Source takes away with the distance and for a sound with a place", function()
	local u = function(cm) return cm / 2.54 end
	check.eq(BossSnd.reach(0), 1); check.eq(BossSnd.reach(560), 1); check.near(BossSnd.reach(2055), 0.5, 1e-9); check.eq(BossSnd.reach(3550), 0); check.eq(BossSnd.reach(9000), 0)
	for _, cm in ipairs({ 100, 300, 560, 800, 1500, 2500, 3500 }) do
		for _, vol in ipairs({ 0.32, 0.4, 0.8 }) do
			local lev, v, flat = BossSnd.enemy(vol, u(cm))
			check.near(v * BossSnd.source(lev, u(cm)) + flat, vol * BossSnd.reach(cm), 1e-6, cm .. " cm, " .. vol)
			check.eq(v <= 1 and flat >= 0 and flat <= 1 and (flat == 0 or v == 1), true, "Source plays none over full")
		end
	end
	local _, v, n = BossSnd.enemy(0.4, u(300)); check.eq(n, 0, "its place is enough"); _, v, n = BossSnd.enemy(0.8, u(300)); check.eq(v, 1); check.eq(n > 0.3, true)
	_, v, n = BossSnd.enemy(0.8, u(3600)); check.eq(v + n, 0, "out of hearing"); _, v, n = BossSnd.enemy(0, u(100)); check.eq(v + n, 0, "kh2sora_snd_gain 0")
	_, v, n = BossSnd.enemy(0.4, u(3600), true); check.eq(v > 0, true, "a loop, or one that ends later: the player may come nearer")
	_, v, n = BossSnd.enemy(1, u(100)); check.eq(v, 1); check.eq(n > 0.5 and n < 0.6, true, "the disc's own volumes: 1")
end)
