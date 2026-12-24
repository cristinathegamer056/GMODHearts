-- core/fastroom.lua: no place for LuaJIT's machine code is noticed and the compiler turned off until there is one; a good start is left alone
local check = require("lib.check")
local Room = require("kh2sora.core.fastroom")

-- a LuaJIT with `room` KB in one piece near its library (0 = none); every run of the small loop is one try, unless M.quiet (another cause: it does not try)
local function rig(room)
	local M = { room = room, t = 0, on = true, flushes = 0, tries = 0, sizes = {}, said = {}, reenabled = 0, us = 1 }
	M.jit = { arch = "x64", status = function() return M.on end,
		on = function(f) if f then M.reenabled, M.given = M.reenabled + 1, nil else M.on = true end end,
		off = function(f) if not f then M.on = false end end,
		flush = function() M.there = false M.flushes = M.flushes + 1 end,
		opt = { start = function(s) M.sizes[#M.sizes + 1] = s end },
		util = { funcbc = function(_, pc) return (pc == 4 and (M.there and 78 or 77) or pc == 7 and (M.there and 81 or M.given and 80 or 79) or 32) + 256 * 5 end } }
	M.R = Room.new(M.jit, function() return M.t end, function(what, n, us) M.said[#M.said + 1] = what M.n, M.twin = n, us end, function() return M.hook end)
	M.R.plain = function() M.t = M.t + M.us * 1e-6 end
	M.R.run = function()
		M.tries = M.tries + 1
		local tried = M.on and not M.quiet and not M.given
		M.t = M.t + (tried and 40 or 1) * M.us * 1e-6
		if tried and not M.there then M.there = M.room >= 64 end
	end
	M.go = function(secs, each) -- 60 frames a second; each(i) = what happens in between
		local worst = 0
		for i = 1, secs * 60 do
			if each then each(i) end
			local t = M.t
			Room.step(M.R, t, M.switch)
			worst = math.max(worst, M.t - t)
			M.t = t + 1 / 60
		end
		return worst
	end
	return M
end

check.run("a good start: looked at once a second, nothing is touched", function()
	local M = rig(1e6)
	M.go(120)
	check.eq(M.R.state, "well"); check.eq(M.flushes, 0); check.eq(#M.sizes, 0); check.eq(#M.said, 0); check.eq(M.tries, 1)
end)

check.run("now and then all is thrown away (full, another addon's flush): nothing is done", function()
	local M = rig(1e6)
	M.go(300, function(i) if i % 240 == 0 then M.there = false end end)
	check.eq(M.R.state, "well"); check.eq(M.flushes, 0); check.eq(#M.said, 0)
end)

check.run("thrown away all the time, but found again each time (offline: 256 KB free and more): left alone", function()
	local M = rig(64)
	M.go(60, function(i) if i % 50 == 0 then M.there = false end end)
	check.eq(M.R.state, "well"); check.eq(M.on, true); check.eq(#M.sizes, 0); check.eq(#M.said, 0)
end)

check.run("no place at all: the compiler is off, said once, tried again later, a frame never waits long", function()
	local M = rig(0)
	local worst = M.go(Room.ROWS * Room.EACH + 1)
	check.eq(M.R.state, "off"); check.eq(M.on, false); check.eq(M.said[1], "none")
	check.eq(worst < 2e-3, true, worst)
	M.go(200)
	check.eq(#M.said, 1, "once"); check.eq(M.on, false)
	M.room = 64 -- (the game has given addresses back)
	M.go(Room.AGAIN + 2)
	check.eq(M.R.state, "well"); check.eq(M.said[2], "again"); check.eq(M.on, true)
end)

check.run("one or two looks in vain are not it yet", function()
	local M = rig(0)
	M.go(1.5); M.room = 64; M.go(20)
	check.eq(M.R.state, "well"); check.eq(#M.said, 0); check.eq(M.flushes, 0)
end)

check.run("not compiled for another reason, with place enough: the compiler stays on", function()
	for what, set in pairs({
		["a debug hook"] = function(M) M.hook = true end,
		["hotloop or maxrecord of another addon"] = function(M) M.quiet = true end,
		["given up"] = function(M) M.given = true end,
	}) do
		local M = rig(0) -- (even with none: it cannot be known then)
		set(M); if M.given then M.room = 64 end
		M.go(120, function(i) if M.room == 64 and i % 600 == 0 then M.given, M.there = true, false end end)
		check.eq(M.on, true, what); check.eq(M.flushes, 0, what); check.eq(M.R.state, "well", what)
		check.eq(table.concat(M.said, " "), M.quiet and "unsure" or "", what) -- (once)
		if M.quiet then check.eq(M.n, 0); check.eq(math.floor(M.twin * 10 + 0.5), 10) end
		if what == "a debug hook" then check.eq(M.tries, 0) end
		if what == "given up" then check.eq(M.reenabled > 0, true) end
	end
end)

check.run("a PC ten times as slow: the same", function()
	local M = rig(0); M.us = 10
	M.go(5); check.eq(M.R.state, "off")
	M = rig(0); M.us, M.quiet = 10, true
	M.go(60); check.eq(M.R.state, "well")
end)

check.run("not compiled and not sure: said after three looks in a row, not after two; given up each time too", function()
	local M = rig(64); M.quiet = true
	M.go(1.5); M.quiet = nil; M.go(3); check.eq(#M.said, 0)
	M = rig(64)
	M.go(10, function() M.given, M.there = true, false end)
	check.eq(table.concat(M.said, " "), "unsure"); check.eq(M.n, nil)
end)

check.run("off, then not sure any more: the compiler is on, but nobody says there is a place", function()
	local M = rig(0)
	M.go(5); M.quiet = true; M.go(Room.AGAIN + 1)
	check.eq(M.on, true); check.eq(M.said[2], "on")
	M.go(10); check.eq(table.concat(M.said, " "), "none on unsure")
end)

check.run("off, and then a hook: it stays as it is", function()
	local M = rig(0)
	M.go(5); M.hook = true; M.go(100)
	check.eq(M.R.state, "off"); check.eq(M.on, false); check.eq(#M.said, 1)
end)

check.run("the switch off: the compiler is back; another addon's jit.off is left alone", function()
	local M = rig(0)
	M.go(5); check.eq(M.on, false)
	M.switch = false; M.go(1); check.eq(M.on, true); check.eq(M.R.state, "well")
	M = rig(0); M.on = false
	M.go(60); check.eq(M.R.state, "well"); check.eq(M.flushes, 0); check.eq(#M.said, 0); check.eq(M.on, false)
end)

check.run("32 bits, no jit.util, no jit: nothing is done", function()
	for _, j in ipairs({ { arch = "x86" }, { arch = "x64" }, { arch = "x64", util = { funcbc = function() return 5 end }, flush = print, off = print, status = print, opt = { start = print } }, false }) do
		local R = Room.new(j or nil, os.clock)
		check.eq(R.state, nil); check.eq(type(R.why), "string")
		Room.step(R, 0)
	end
end)

-- the LuaJIT these tests run on has place enough: whatever keeps the loop from being compiled, its compiler must stay on
local function real(what, set, unset)
	check.run("this LuaJIT itself: " .. what, function()
		if type(jit) ~= "table" or jit.arch ~= "x64" then return end
		jit.util = jit.util or require("jit.util")
		jit.on(); jit.flush()
		local said = {}
		local R = Room.new(jit, os.clock, function(w) if w ~= "unsure" then said[#said + 1] = w end end, function() return debug.gethook() ~= nil end)
		check.eq(R.state, "well")
		set(R)
		for i = 1, 20 do Room.step(R, i * 2) end
		local on, state = jit.status(), R.state
		unset(R)
		check.eq(on, true); check.eq(state, "well"); check.eq(#said, 0)
		R.again()
		for i = 21, 30 do Room.step(R, i * 2) end
		check.eq(R.there(), true, "compiled afterwards")
	end)
end
local function none() end
real("nothing in the way", none, none)
real("a line hook", function() debug.sethook(none, "l") end, function() debug.sethook() end)
real("hotloop=20000", function() jit.opt.start("hotloop=20000") end, function() jit.opt.start("hotloop=56") end)
real("maxrecord=5", function() jit.opt.start("maxrecord=5") end, function() jit.opt.start("maxrecord=4000") end)
real("given up (80)", function(R) jit.off(R.run, true); R.run(200); check.eq(R.given(), true) end, none)
