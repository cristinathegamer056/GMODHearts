-- core/bossfxload.lua (plan 5 Task 5 fix round 2): which of a boss's effects are decoded, how far, and what goes again. Made-up
-- elements: every frame costs 1 ms and 10,000 bytes; a decode that waits 262,144 bytes. The real pack: our notes (our notes).
local check = require("lib.check")
local Load = require("kh2sora.core.bossfxload")

local ms, log, sizes
local function clock() return ms end
local function raw(n) return sizes[n] and sizes[n] * 20000 or nil end
local function element(n, pause)
	if not sizes[n] then return nil, "no element" end
	local E = { frames = {}, count = sizes[n], bytes = 0 }
	log[#log + 1] = n
	for i = 1, sizes[n] do
		ms = ms + 1
		E.frames[i] = { batches = { { p = string.rep(string.char(i % 256), 9000) .. n .. i, c = "" } } }
		E.bytes = i * 10000
		pause(E)
	end
	return E
end
local function new(s, o)
	ms, log, sizes = 0, {}, s
	o = o or {}
	return Load.new({ small = o.small or 100000, prefix = 10, lead = 5, soon = 20, limit = o.limit or 1000000, keep = 1 })
end
local function run(L, n, now, budget)
	for i = 1, n do Load.pump(L, element, raw, clock, budget or 1e9) Load.trim(L, now) end
end
local function have(L, n) local e = Load.get(L, n) return e and #e.frames end

check.run("small ones whole, large ones their first frames; one that is told of beforehand nothing", function()
	local L = new({ a = 5, big = 200, tail = 100, told = 150 }, { limit = 100000 })
	Load.add(L, "a"); Load.add(L, "big"); Load.add(L, "tail", 30); Load.add(L, "told", 0, true); Load.add(L, "big")
	check.eq(Load.busy(L), true); check.eq(Load.urgent(L), true)
	run(L, 1, 0)
	check.eq(have(L, "a"), 5); check.eq(have(L, "big"), 10); check.eq(have(L, "tail"), 40, "its first frames count from its start")
	check.eq(Load.get(L, "told"), nil); check.eq(Load.count(L, "big"), 200); check.eq(Load.busy(L), false)
end)

check.run("a pump stops at its budget and goes on in the next one", function()
	local L = new({ a = 5, b = 5 })
	Load.add(L, "a"); Load.add(L, "b")
	Load.pump(L, element, raw, clock, 3); check.eq(ms, 3); check.eq(have(L, "a"), 3)
	local out = Load.pump(L, element, raw, clock, 3); check.eq(ms, 6); check.eq(out[1], "a"); check.eq(have(L, "b"), 1)
end)

check.run("one in use is decoded ahead of the frame shown, no further, and without a gap", function()
	local L = new({ big = 200 }, { limit = 1 })
	Load.add(L, "big"); run(L, 1, 0)
	for g = 0, 199 do
		check.eq(have(L, "big") > g, true, "frame " .. g .. " is there")
		Load.use(L, "big", g, g / 60)
		run(L, 1, g / 60)
		check.eq(have(L, "big"), math.min(200, math.max(10, g + 6)), "GFR " .. g)
	end
	check.eq(#log, 1, "in one go"); check.eq(Load.get(L, "big").flow, nil, "whole")
	L = new({ big = 200 }, { limit = 1 }); Load.add(L, "big"); run(L, 1, 0)
	check.eq(Load.get(L, "big").flow, true, "cl_fx.lua does not smooth a part of it")
end)

check.run("the one that would run out first goes first, before what is kept for later", function()
	local L = new({ x = 100, y = 100, z = 100 }, { limit = 1 })
	for _, n in ipairs({ "x", "y", "z" }) do Load.add(L, n) end
	run(L, 1, 0)
	Load.use(L, "y", 9, 1); Load.use(L, "z", 7, 1); Load.hint(L, "x", 1, 100)
	Load.pump(L, element, raw, clock, 1)
	check.eq(have(L, "y") + have(L, "z") + have(L, "x"), 31, "it goes on where it stopped")
	check.eq(have(L, "y"), 11)
	Load.pump(L, element, raw, clock, 11); check.eq(have(L, "y"), 15); check.eq(have(L, "z"), 13, "in step"); check.eq(have(L, "x"), 14, "then what is due later"); check.eq(#log, 3)
end)

check.run("over the limit the longest unused goes back to its first frames; what is in use stays; it can come again", function()
	local L = new({ x = 60, y = 60 }, { limit = 1100000 })
	Load.add(L, "x"); Load.add(L, "y")
	for g = 0, 59 do Load.use(L, "x", g, g / 60) run(L, 1, g / 60) end
	check.eq(have(L, "x"), 60)
	for g = 0, 59 do Load.use(L, "y", g, 3 + g / 60) run(L, 1, 3 + g / 60) end
	check.eq(have(L, "y"), 60); check.eq(have(L, "x"), 10); check.eq(Load.bytes(L) <= 1100000, true)
	for g = 0, 59 do
		Load.use(L, "x", g, 9 + g / 60); Load.use(L, "y", g, 9 + g / 60)
		check.eq(have(L, "x") > g, true, "again, frame " .. g)
		run(L, 1, 9 + g / 60)
	end
	check.eq(have(L, "x"), 60); check.eq(have(L, "y"), 60, "both in use: over the limit, and both stay")
	run(L, 1, 20); check.eq(have(L, "x"), 10)
end)

check.run("after a trim the kept frames stay until the new decode has passed them, however slow it is", function()
	local L = new({ x = 60 }, { limit = 1 })
	Load.add(L, "x"); run(L, 1, 0)
	for g = 0, 59 do Load.use(L, "x", g, g / 60) run(L, 1, g / 60) end
	run(L, 1, 5); check.eq(have(L, "x"), 10)
	for i = 0, 30 do -- 1 ms a call = one frame
		Load.use(L, "x", 9, 6 + i / 60)
		check.eq(have(L, "x") >= 10, true, "call " .. i .. ": " .. have(L, "x"))
		run(L, 1, 6 + i / 60, 1)
	end
	check.eq(have(L, "x"), 15)
end)

check.run("what cl_fx.lua's smoothing adds to an element counts, in the kept frames too", function()
	local L = new({ x = 60 }, { limit = 5000000 })
	Load.add(L, "x"); run(L, 5, 0)
	local E = Load.get(L, "x")
	for i, f in ipairs(E.frames) do -- as core/fxflow.lua: new strings, or the next frame's own
		local b = f.batches[1]
		b.tk, b.n1p, b.n1c, b.j1 = 1, E.frames[i - (i % 2 == 0 and 1 or 0)].batches[1].p, b.c, i % 2 == 0 and 0 or string.rep("t", 5000) .. i
	end
	E.bytes = E.bytes + 30 * 5000
	L.limit = 1; Load.trim(L, 9)
	local n = 0
	for i = 1, 10 do n = n + #E.frames[i].batches[1].p + (i % 2 == 1 and 5000 + #tostring(i) or 0) end
	check.eq(have(L, "x"), 10); check.eq(E.bytes, n)
	L.limit = 1050000; run(L, 6, 10); check.eq(have(L, "x"), 10, "its whole size is known now: it does not fit") -- 600,000 + 150,000
end)

check.run("due: something drawn or about to start lacks frames; loading what is kept at rest is not", function()
	local L = new({ x = 60 }, { limit = 1 })
	Load.add(L, "x"); check.eq(Load.urgent(L), true); check.eq(Load.due(L), false)
	run(L, 1, 0); Load.use(L, "x", 8, 1); check.eq(Load.due(L), true); run(L, 1, 1); check.eq(Load.due(L), false)
	Load.hint(L, "x", 1, 50); check.eq(Load.due(L), true)
end)

check.run("the longest unused goes first", function()
	local L = new({ x = 60, y = 60, z = 60 }, { limit = 2100000 })
	for i, n in ipairs({ "x", "y", "z" }) do Load.add(L, n) end
	for i, n in ipairs({ "y", "x", "z" }) do
		for g = 0, 59 do Load.use(L, n, g, 3 * i + g / 60) run(L, 1, 3 * i + g / 60) end
	end
	run(L, 1, 20)
	check.eq(have(L, "x"), 60); check.eq(have(L, "z"), 60); check.eq(have(L, "y"), 60, "all fit")
	L.limit = 1600000; Load.trim(L, 21)
	check.eq(have(L, "y"), 10); check.eq(have(L, "x"), 60); check.eq(have(L, "z"), 60)
end)

check.run("room under the limit is filled, with nothing else to do; what is due pushes it out", function()
	local L = new({ x = 40, y = 40, told = 40 }, { limit = 1090000 })
	Load.add(L, "x"); Load.add(L, "y"); Load.add(L, "told", 0, true)
	run(L, 10, 0)
	check.eq(have(L, "x"), 40); check.eq(have(L, "y"), 40); check.eq(have(L, "told"), nil, "no room for it"); check.eq(Load.busy(L), false)
	Load.hint(L, "told", 5, 90); check.eq(Load.urgent(L), true); run(L, 1, 5); check.eq(have(L, "told"), 20)
	Load.hint(L, "told", 5.1, 90, true); run(L, 1, 5.1); check.eq(have(L, "told"), 40)
	check.eq(have(L, "x"), 10); check.eq(have(L, "y"), 10)
end)

check.run("what was pushed out is decoded again when it plays, not to fill the room: nothing goes round and round", function()
	local S = { a = 23, b = 26, c = 88, d = 62, e = 83 }
	local L = new(S, { limit = 2500000 })
	for _, n in ipairs({ "a", "b", "c", "d", "e" }) do Load.add(L, n) end
	local t, whole = 0, {}
	local function step()
		t = t + 1 / 60
		Load.pump(L, element, raw, clock, 3)
		Load.trim(L, t)
		for n, k in pairs(S) do -- cl_fx.lua's smoothing: a whole one grows a little later
			local E = Load.get(L, n)
			if E and #E.frames == k then
				whole[E] = (whole[E] or 0) + 1
				if whole[E] == 20 then E.bytes = E.bytes + k * 4000 end
			end
		end
	end
	for _ = 1, 300 do step() end
	for _, n in ipairs({ "a", "b", "c", "d", "e" }) do
		for g = 0, S[n] - 1 do Load.use(L, n, g, t) step() end
	end
	for _ = 1, 600 do step() end
	check.eq(#log <= 18, true, #log .. " decodes of 5 effects played once each")
end)

check.run("one that turns out larger than its room is not tried again and again", function()
	local L = new({ x = 60 }, { limit = 500000 })
	Load.add(L, "x")
	local r = function() return 200000 end -- (promises 77,000 bytes, holds 600,000)
	for i = 1, 50 do Load.pump(L, element, r, clock, 1e9) Load.trim(L, i) end
	check.eq(have(L, "x"), 10); check.eq(#log <= 3, true, #log .. " times")
end)

check.run("a 32-bit game keeps less: 96 MB, 160 on 64 bits; not known = less", function()
	local MB = 1048576
	check.eq(Load.limit_for("x64"), 160 * MB); check.eq(Load.limit_for("arm64"), 160 * MB)
	check.eq(Load.limit_for("x86"), 96 * MB); check.eq(Load.limit_for(nil), 96 * MB)
	check.eq(Load.new({ limit = Load.limit_for("x86") }).limit, 96 * MB)
end)

check.run("a failed one is false with its error, once; the others go on; clear forgets all", function()
	local L = new({ b = 5 })
	Load.add(L, "gone"); Load.add(L, "b")
	local out = Load.pump(L, element, raw, clock, 1e9)
	check.eq(Load.get(L, "gone"), false); check.eq(Load.err(L, "gone"), "no element"); check.eq(out[1], "gone"); check.eq(have(L, "b"), 5)
	Load.use(L, "gone", 3, 1); Load.use(L, "never", 3, 1); check.eq(Load.busy(L), false); check.eq(#log, 1)
	Load.clear(L); check.eq(Load.get(L, "b"), nil); check.eq(Load.bytes(L), 0)
end)
