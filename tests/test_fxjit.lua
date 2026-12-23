-- core/fxjit.lua: a hot loop that LuaJIT has given up is noticed after some seconds, and started anew a few times at most
local check = require("lib.check")
local Jit = require("kh2sora.core.fxjit")

local did = {}
local function with(fn)
	local old = _G.jit
	did = {}
	_G.jit = { flush = function(f, r) did[#did + 1] = "flush " .. f .. tostring(r) end, on = function(f, r) did[#did + 1] = "on " .. f .. tostring(r) end }
	local ok, err = pcall(fn)
	_G.jit = old
	if not ok then error(err, 0) end
end
-- secs of a fight, 100 frames a second, 12000 corners each; ns(t) = what one takes; repair = do it -> the lines "t what"
local function fight(J, from, secs, ns, repair, corners)
	local out = {}
	for i = 1, secs * 100 do
		local t = from + i / 100
		local n = corners or 12000
		local what = Jit.note(J, t, "build", ns(t, J) * 1e-9 * n, n)
		if what then out[#out + 1] = ("%.0f %s"):format(t - from, what) end
		if repair and Jit.slow(J) then Jit.repair(J, t) end
	end
	return table.concat(out, ", ")
end

check.run("healthy, uneven or with single slow moments: nothing", function()
	with(function()
		check.eq(fight(Jit.new({ "a" }), 0, 300, function(t) return t % 0.2 < 0.1 and 30 or 70 end, true), "")
		check.eq(fight(Jit.new({ "a" }), 0, 300, function(t) return t % 20 < 1.5 and 300 or 50 end, true), "", "1.5 s in 20: compiled anew by itself")
		check.eq(fight(Jit.new({ "a" }), 0, 60, function() return 300 end, true, 50), "", "hardly anything drawn")
		check.eq(fight(Jit.new({ "a" }), 0, 60, function(t) return t < 20 and 40 or 110 end, true, 4000), "", "few corners take longer each")
		check.eq(#did, 0)
	end)
end)

check.run("given up in the middle of a fight: noticed within five seconds, one repair, helped", function()
	with(function()
		local J = Jit.new({ "a", "b" })
		check.eq(fight(J, 0, 60, function() return 55 end, true), "")
		local lines = fight(J, 60, 60, function(_, j) return j.fixed > 0 and 60 or 300 end, true)
		check.eq(lines:match("^%d+ slow, %d+ helped$") ~= nil, true, lines); check.eq(tonumber(lines:match("^%d+")) <= 5, true, lines)
		check.eq(table.concat(did, ","), "flush atrue,on atrue,flush btrue,on btrue"); check.eq(J.fixed, 1)
		-- without the repair: said once
		check.eq(fight(Jit.new({ "a" }), 0, 120, function(t) return t < 30 and 55 or 300 end, false):match("^%d+ slow$") ~= nil, true)
	end)
end)

check.run("the case seen live, 41 to 109 ns: noticed", function()
	with(function()
		check.eq(fight(Jit.new({ "a" }), 0, 120, function(t) return t < 60 and 41 or 109 end, false):match("^%d+ slow$") ~= nil, true)
	end)
end)

check.run("slow from the start: one repair; it did not help: not again for ten minutes", function()
	with(function()
		local J = Jit.new({ "a" })
		local lines = fight(J, 0, 600, function() return 200 end, true)
		check.eq(lines:match("^%d+ slow, %d+ no help$") ~= nil, true, lines); check.eq(J.fixed, 1)
	end)
end)

check.run("slow while nothing was done about it: as soon as something may be, also in the next fight", function()
	with(function()
		local J = Jit.new({ "a" })
		fight(J, 0, 60, function(t) return t < 30 and 50 or 370 end, false)
		check.eq(Jit.slow(J), true); check.eq(#did, 0)
		fight(J, 60, 100, function() return 100 end, false, 1000) -- (between two fights: small things only)
		check.eq(Jit.slow(J), true)
		fight(J, 160, 0.02, function() return 370 end, true); check.eq(J.fixed, 1); check.eq(Jit.slow(J), false, "its answer is waited for")
	end)
end)

check.run("allowed again once a second, nothing thrown away", function()
	with(function()
		local J, n = Jit.new({ "a", "engine" }), 0
		for i = 0, 999 do if Jit.keep(J, 50 + i / 100, { "a" }) then n = n + 1 end end
		check.eq(n >= 10 and n <= 11, true, n); check.eq(#did, n); check.eq(did[1], "on atrue"); check.eq(table.concat(did):find("flush"), nil)
		check.eq(Jit.keep(J, 3, { "a" }), true, "a clock set back")
	end)
	local old = _G.jit
	_G.jit = nil; check.eq(Jit.keep(Jit.new({}), 1, {}), false); _G.jit = old
end)

check.run("lost again and again: 20 s between two repairs, four in ten minutes", function()
	with(function()
		local J, since = Jit.new({ "a" }), 0
		fight(J, 0, 30, function() return 55 end, true)
		fight(J, 30, 560, function(t, j)
			if j.fixed ~= since then since = j.fixed j.when = t end
			return t - (j.when or 0) < 15 and 55 or 300
		end, true)
		check.eq(J.fixed, 4)
		for i = 2, 4 do check.eq(J.at[i] - J.at[i - 1] >= 20, true) end
	end)
end)

check.run("working out and handing over have their own best; a clock set back, no jit: no error", function()
	local J = Jit.new({ "a" })
	for i = 1, 1000 do
		check.eq(Jit.note(J, i / 100, "build", 50e-9 * 12000, 12000), nil)
		check.eq(Jit.note(J, i / 100, "hand", 200e-9 * 12000, 12000), nil)
	end
	Jit.note(J, 5, "build", 1, 12000)
	with(function()
		check.eq(Jit.repair(J, 100), true); check.eq(Jit.repair(J, 119), false, "too soon"); check.eq(Jit.repair(J, 121), true)
		J.useless = 190; check.eq(Jit.repair(J, 200), false, "the last one did not help"); check.eq(Jit.repair(J, 791), true)
	end)
	local old = _G.jit
	_G.jit = nil
	check.eq(Jit.repair(J, 6), false)
	_G.jit = old
end)
