-- Tests for core/sndtrig.lua: which KH2 motion triggers a frame crossed (walk / run / a300 fixture) and KH2's shared
-- footstep counter (EXE). Fixture frames: DATA P_EX100.mset as listed in our notes R§2.1
-- (shape of gen/sounds.lua motions[name]). No loop_from on walk / run: the recipe's loop table only holds 0 < from < 1,
-- so whole loops come out of the builder with loop_from nil, as here.
local check = require("lib.check")
local ST = require("kh2sora.core.sndtrig")

local K300, K301, K035, K032 = "se/se000.win32.scd#300", "se/se000.win32.scd#301", "se/se500.win32.scd#35",
	"se/se500.win32.scd#32"
local M = {
	walk = { len = 64, trig = {
		{ f = 16, kind = "step", step = 20, cycle = true },
		{ f = 32, kind = "se", key = K300 },
		{ f = 48, kind = "step", step = 20, cycle = true } } },
	run = { len = 40, trig = {
		{ f = 2, kind = "se", key = K301 },
		{ f = 12, kind = "step", step = 16, cycle = true },
		{ f = 22, kind = "se", key = K032 },
		{ f = 32, kind = "step", step = 16, cycle = true } } },
	a300 = { len = 48, trig = {
		{ f = 0, kind = "voice", row = 4 },
		{ f = 1, kind = "se", key = K035 },
		{ f = 20, kind = "step", step = 16, cycle = true },
		{ f = 44, kind = "step", step = 16, cycle = true } } },
	-- jump-like loop to a non-zero frame (DATA jump: len 26, loop_from 8); triggers made up for the wrap ranges
	loopy = { len = 50, loop_from = 10, trig = {
		{ f = 5, kind = "se", key = "x5" },
		{ f = 16, kind = "se", key = "x16" },
		{ f = 48, kind = "se", key = "x48" } } },
}

-- advance and return the fired frames as "f16 f32" (a trigger's key / row / step after a colon)
local function adv(st, name, inst, frame, now)
	local out = {}
	for _, t in ipairs(ST.advance(st, name, inst, frame, M[name], now)) do
		out[#out + 1] = "f" .. t.f .. ":" .. tostring(t.key or t.row or t.step)
	end
	return table.concat(out, " ")
end

check.run("walk f15->f17 fires the f16 step", function()
	local st = ST.new()
	check.eq(adv(st, "walk", 1, 0), "")
	check.eq(adv(st, "walk", 1, 15), "")
	check.eq(adv(st, "walk", 1, 17), "f16:20")
	check.eq(adv(st, "walk", 1, 17), "")      -- no advance = nothing
end)

check.run("new instance at f0 fires the f0 voice", function()
	local st = ST.new()
	check.eq(adv(st, "a300", 1, 0), "f0:4")
	check.eq(adv(st, "a300", 1, 1.5), "f1:" .. K035)
	-- a first frame already past f1 (frame skip at the start): both, in order
	local s2 = ST.new()
	check.eq(adv(s2, "a300", 7, 1.2), "f0:4 f1:" .. K035)
end)

check.run("new instance, same motion (a300 then a300): whoosh and voice twice", function()
	local st = ST.new()
	check.eq(adv(st, "a300", 1, 0.5), "f0:4")
	check.eq(adv(st, "a300", 1, 3), "f1:" .. K035)
	check.eq(adv(st, "a300", 1, 30), "f20:16")
	check.eq(adv(st, "a300", 2, 0.5), "f0:4")  -- the next swing of the combo: same name, instance + 1
	check.eq(adv(st, "a300", 2, 3), "f1:" .. K035)
	check.eq(adv(st, "a300", 2, 25), "f20:16")
end)

check.run("loop wrap f60->f4 fires nothing past len and the f2 trigger if any", function()
	local st = ST.new()
	adv(st, "walk", 1, 0)
	check.eq(adv(st, "walk", 1, 60), "f16:20 f32:" .. K300 .. " f48:20")
	check.eq(adv(st, "walk", 1, 4), "")       -- walk: nothing in (60, 64] or [0, 4]
	check.eq(adv(st, "walk", 1, 20), "f16:20") -- next pass fires again
	local r = ST.new()
	adv(r, "run", 1, 0)
	check.eq(adv(r, "run", 1, 36), "f2:" .. K301 .. " f12:16 f22:" .. K032 .. " f32:16")
	check.eq(adv(r, "run", 1, 4), "f2:" .. K301) -- run: the f2 cloth on every pass
	check.eq(adv(r, "run", 1, 13), "f12:16")
end)

check.run("loop wrap to a non-zero loop_from: (prev, len] then [loop_from, now]", function()
	local st = ST.new()
	check.eq(adv(st, "loopy", 1, 46), "f5:x5 f16:x16")
	check.eq(adv(st, "loopy", 1, 17), "f48:x48 f16:x16") -- 46 -> 50 (f48) -> 10 .. 17 (f16); f5 is before the loop
	check.eq(adv(st, "loopy", 1, 46), "")
	check.eq(adv(st, "loopy", 1, 10), "f48:x48")          -- exactly on loop_from: nothing at 10 itself here
end)

check.run("walk->run carry fires nothing at the switch", function()
	local st = ST.new()
	adv(st, "walk", 1, 0)
	check.eq(adv(st, "walk", 1, 10), "")
	check.eq(adv(st, "run", 1, 13), "")       -- the phase goes on: f2 / f12 of run do not burst
	check.eq(adv(st, "run", 1, 23), "f22:" .. K032) -- then run's own triggers as it advances
	check.eq(adv(st, "walk", 1, 40), "")      -- and back
	check.eq(adv(st, "walk", 1, 50), "f48:20")
	-- the glue may hand a new instance key with the switch: still a carry (animpick keeps the phase always)
	check.eq(adv(st, "run", 2, 30), "")
	check.eq(adv(st, "run", 2, 33), "f32:16")
end)

check.run("frame skip f10->f40 on run fires f12, f22, f32 in order", function()
	local st = ST.new()
	adv(st, "run", 1, 0)
	check.eq(adv(st, "run", 1, 10), "f2:" .. K301)
	check.eq(adv(st, "run", 1, 40), "f12:16 f22:" .. K032 .. " f32:16")
end)

check.run("backward frame f20->f18->f20 fires f19..f20 triggers once", function()
	local st = ST.new()
	adv(st, "a300", 1, 0)
	adv(st, "a300", 1, 15)
	check.eq(adv(st, "a300", 1, 20), "f20:16")
	check.eq(adv(st, "a300", 1, 18), "")      -- prediction correction: nothing
	check.eq(adv(st, "a300", 1, 20), "")      -- re-cross: already fired in this pass
	check.eq(adv(st, "a300", 1, 21), "")
	check.eq(adv(st, "a300", 1, 45), "f44:16") -- the rest of the pass still fires
	-- a loop: a small step back is a correction too, the wrap after it still re-arms the pass
	local w = ST.new()
	adv(w, "walk", 1, 0)
	check.eq(adv(w, "walk", 1, 17), "f16:20")
	check.eq(adv(w, "walk", 1, 14), "")
	check.eq(adv(w, "walk", 1, 18), "")
	check.eq(adv(w, "walk", 1, 63), "f32:" .. K300 .. " f48:20")
	check.eq(adv(w, "walk", 1, 1), "")
	check.eq(adv(w, "walk", 1, 17), "f16:20")
end)

check.run("a frame exactly on the trigger fires once (prev < f <= now)", function()
	local st = ST.new()
	adv(st, "a300", 1, 0)
	check.eq(adv(st, "a300", 1, 1.0), "f1:" .. K035)
	check.eq(adv(st, "a300", 1, 1.5), "")
end)

check.run("resume after a gap fires nothing", function()
	local st = ST.new()
	adv(st, "walk", 1, 0, 10.0)
	check.eq(adv(st, "walk", 1, 10, 10.2), "")
	-- dormant for 3 s, back at f50 (the steps at 16 / 32 / 48 are stale): nothing, then normal
	check.eq(adv(st, "walk", 1, 50, 13.2), "")
	check.eq(adv(st, "walk", 1, 63, 13.4), "")
	check.eq(adv(st, "walk", 1, 17, 13.6), "f16:20")
	-- a gap that lands in a new instance (a swing started while away) fires nothing either
	check.eq(adv(st, "a300", 5, 3, 20.0), "")
	check.eq(adv(st, "a300", 5, 21, 20.25), "f20:16")
	-- exactly RESUME_GAP is not a gap (0.5 s: exact in binary)
	check.eq(adv(st, "a300", 5, 45, 20.75), "f44:16")
	-- no clock given: no gap rule
	local s2 = ST.new()
	adv(s2, "walk", 1, 0)
	check.eq(adv(s2, "walk", 1, 50), "f16:20 f32:" .. K300 .. " f48:20")
end)

check.run("a correction right after a carry or a gap resume does not re-fire the skipped triggers", function()
	-- carry walk -> run lands at run f13 (f2 / f12 skipped); a correction back to f11 and forward again fires nothing
	local st = ST.new()
	adv(st, "walk", 1, 0)
	adv(st, "walk", 1, 10)
	check.eq(adv(st, "run", 1, 13), "")
	check.eq(adv(st, "run", 1, 11), "")
	check.eq(adv(st, "run", 1, 13), "")
	check.eq(adv(st, "run", 1, 23), "f22:" .. K032) -- later triggers still fire
	-- gap resume at walk f50 (16 / 32 / 48 skipped); a correction to f47 and back to f50 fires nothing
	local g = ST.new()
	adv(g, "walk", 1, 0, 1.0)
	check.eq(adv(g, "walk", 1, 50, 5.0), "")
	check.eq(adv(g, "walk", 1, 47, 5.02), "")
	check.eq(adv(g, "walk", 1, 50, 5.04), "")
	check.eq(adv(g, "walk", 1, 63, 5.2), "")
	check.eq(adv(g, "walk", 1, 17, 5.4), "f16:20") -- the wrap re-arms the pass
end)

check.run("an absent motion (idle, fall: no row) fires nothing; coming back is a new start", function()
	local st = ST.new()
	check.eq(#ST.advance(st, "idle", 1, 0, nil), 0)
	check.eq(#ST.advance(st, "idle", 1, 100, nil), 0)
	check.eq(adv(st, "walk", 2, 17), "f16:20")
	check.eq(#ST.advance(st, "fall", 3, 5, nil), 0)
	check.eq(adv(st, "walk", 4, 17), "f16:20") -- walk -> fall -> walk: not a carry
end)

check.run("a one-shot holding its end fires nothing more", function()
	local st = ST.new()
	adv(st, "a300", 1, 0)
	check.eq(adv(st, "a300", 1, 48), "f1:" .. K035 .. " f20:16 f44:16")
	check.eq(adv(st, "a300", 1, 48), "")
	check.eq(adv(st, "a300", 1, 48), "")
end)

check.run("reset: the next frame is a new start", function()
	local st = ST.new()
	adv(st, "a300", 1, 0)
	adv(st, "a300", 1, 30)
	ST.reset(st)
	check.eq(adv(st, "a300", 1, 1), "f0:4 f1:" .. K035)
end)

-- final review M4: Anim gave nil (respawn, kh2sora anim toggled off / on) -> pause, not reset: the first pick after it
-- is a resume (nothing fires for the frames already played) unless the motion has just started (frame <= RESUME_START)
check.run("pause: back mid-motion fires nothing (no burst); back at the start fires the start; later frames fire", function()
	local st = ST.new()
	adv(st, "run", 1, 0, 1.0)
	adv(st, "run", 1, 10, 1.1)
	ST.pause(st)
	check.eq(adv(st, "run", 2, 30, 1.2), "")              -- f2 / f12 / f22 already played or skipped: no burst
	check.eq(adv(st, "run", 2, 28, 1.22), "")             -- a correction right after it re-fires nothing
	check.eq(adv(st, "run", 2, 33, 1.3), "f32:16")        -- then normal
	ST.pause(st)
	check.eq(adv(st, "a300", 3, 0, 1.4), "f0:4")          -- a motion that starts on the tick after the pause
	ST.pause(st)
	check.eq(adv(st, "a300", 4, ST.RESUME_START, 1.5), "f0:4 f1:" .. K035)
	ST.pause(st)
	check.eq(adv(st, "a300", 5, ST.RESUME_START + 0.5, 1.6), "")
	check.eq(adv(st, "a300", 5, 21, 1.7), "f20:16")
	-- a pause with no motion picked next (Anim nil again, then absent row) is consumed by that call
	ST.pause(st)
	check.eq(#ST.advance(st, "idle", 6, 40, nil, 1.8), 0)
	check.eq(adv(st, "walk", 7, 17, 1.9), "f16:20")       -- idle -> walk: an ordinary new start
end)

check.run("fired records are the trigger rows of mdata.trig", function()
	local st = ST.new()
	local f = ST.advance(st, "walk", 1, 17, M.walk)
	check.eq(#f, 1)
	check.eq(f[1] == M.walk.trig[1], true)
end)

check.run("step counter shared across walk and run (EXE)", function()
	local st = ST.new()
	-- run kind 0 (#16..19) and walk kind 4 (#20..23): kind + (counter & 3), +1 per use, one counter for both
	check.eq(ST.step_index(st, 16, true), 16)
	check.eq(ST.step_index(st, 16, true), 17)
	check.eq(ST.step_index(st, 20, true), 22)
	check.eq(ST.step_index(st, 16, true), 19)
	check.eq(ST.step_index(st, 20, true), 20)
	-- stop #24 (kind 8), jump #25 (kind 9), land #26 (kind 10): fixed, the counter does not move
	check.eq(ST.step_index(st, 24, false), 24)
	check.eq(ST.step_index(st, 25, false), 25)
	check.eq(ST.step_index(st, 26, false), 26)
	check.eq(ST.step_index(st, 16, true), 17)
	-- through the tracker: run f12, walk f48 (carried), run f12 after a wrap, run f32: one sequence
	local s2 = ST.new()
	local got = {}
	local function go(name, frame)
		for _, t in ipairs(ST.advance(s2, name, 1, frame, M[name])) do
			if t.kind == "step" then got[#got + 1] = ST.step_index(s2, t.step, t.cycle) end
		end
	end
	go("run", 0); go("run", 13); go("walk", 40); go("walk", 49); go("run", 33); go("run", 39); go("run", 13); go("run", 33)
	check.eq(table.concat(got, " "), "16 21 18 19")
end)

check.run("step counter: the EXE kind decides, not the cycle flag; kind 13 alternates; byte wraps", function()
	local st = ST.new()
	check.eq(ST.step_index(st, 16, false), 16) -- kind 0 cycles in the exe whatever the row says
	check.eq(ST.step_index(st, 26, true), 26)  -- kind 10 never does
	check.eq(ST.step_index(st, 16, true), 17)
	-- kind 13 (#29): 13 + (counter & 1), shares the counter (now 2)
	check.eq(ST.step_index(st, 29, false), 29)
	check.eq(ST.step_index(st, 29, false), 30)
	for _ = 1, 251 do ST.step_index(st, 16, true) end -- 4 + 251 = 255
	check.eq(ST.step_index(st, 16, true), 19)  -- counter 255
	check.eq(ST.step_index(st, 16, true), 16)  -- counter 0 (byte)
	-- reset keeps the counter (one byte per actor, the tracker reset is not a new actor)
	ST.reset(st)
	check.eq(ST.step_index(st, 16, true), 17)
	-- outside the material-1 bank: unchanged, no counter
	check.eq(ST.step_index(st, 5, true), 5)
	check.eq(ST.step_index(st, 16, true), 18)
end)
