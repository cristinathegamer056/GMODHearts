local check = require("lib.check")
local Clock = require("kh2sora.core.clock")

local function total(n, dt)
	local c, sum = Clock.new(), 0
	for _ = 1, n do sum = sum + Clock.advance(c, dt) end
	return sum, c
end

check.run("200 calls at 66.67 Hz give exactly floor(sum*60), frac kept", function()
	local dt = 1 / 66.6666666667
	local c, steps = Clock.new(), 0
	for _ = 1, 200 do steps = steps + Clock.advance(c, dt) end
	check.near(steps + c.frac, 200 * dt * 60, 1e-6)
	check.eq(steps, math.floor(200 * dt * 60 + 1e-9))
end)

check.run("66 calls at 66.67 Hz sum to 60 GFR +/-1", function()
	check.near((total(66, 1 / 66.6666666667)), 60, 1)
end)

check.run("200 calls at 33.33 Hz give floor(sum*60), frac kept", function()
	local dt = 1 / 33.3333333333
	local c, steps = Clock.new(), 0
	for _ = 1, 200 do steps = steps + Clock.advance(c, dt) end
	check.near(steps + c.frac, 200 * dt * 60, 1e-6)
	check.eq(steps, math.floor(200 * dt * 60 + 1e-9))
end)

check.run("33 calls at 33.33 Hz sum to 60 GFR +/-1", function()
	check.near((total(33, 1 / 33.3333333333)), 60, 1)
end)

check.run("60 calls at exactly 1/60 s give exactly 60 GFR", function()
	check.eq((total(60, 1 / 60)), 60)
end)

check.run("1000 random dt in (0,0.1] total floor(sum*60) +/-1", function()
	math.randomseed(12345)
	local c, steps, secs = Clock.new(), 0, 0
	for _ = 1, 1000 do
		local dt = (1 - math.random()) * 0.1 -- (0, 0.1]
		secs = secs + dt
		steps = steps + Clock.advance(c, dt)
	end
	check.near(steps, math.floor(secs * 60), 1)
end)

check.run("dt = 0 gives 0 and leaves frac alone", function()
	local c = Clock.new()
	Clock.advance(c, 0.01)
	local f = c.frac
	check.eq(Clock.advance(c, 0), 0)
	check.eq(c.frac, f)
end)

check.run("fraction is kept: 0.6 + 0.6 GFR gives 0 then 1", function()
	local c = Clock.new()
	check.eq(Clock.advance(c, 0.6 / 60), 0)
	check.eq(Clock.advance(c, 0.6 / 60), 1)
	check.near(c.frac, 0.2, 1e-9)
end)

check.run("new clock starts at frac 0; one big dt returns floor, keeps remainder", function()
	local c = Clock.new()
	check.eq(c.frac, 0)
	check.eq(Clock.advance(c, 2.5 / 60), 2)
	check.near(c.frac, 0.5, 1e-9)
end)

check.run("negative dt returns 0, state unchanged", function()
	local c = Clock.new()
	Clock.advance(c, 0.01)
	local f = c.frac
	check.eq(Clock.advance(c, -0.5), 0)
	check.eq(c.frac, f)
end)

check.run("NaN dt returns 0, state unchanged", function()
	local c = Clock.new()
	Clock.advance(c, 0.01)
	local f = c.frac
	check.eq(Clock.advance(c, 0 / 0), 0)
	check.eq(c.frac, f)
end)

check.run("infinite dt returns 0, state unchanged", function()
	local c = Clock.new()
	check.eq(Clock.advance(c, math.huge), 0)
	check.eq(c.frac, 0)
end)

check.run("huge finite dt (overflow to inf) or > 3600 s returns 0, state unchanged", function()
	local c = Clock.new()
	Clock.advance(c, 0.01)
	local f = c.frac
	check.eq(Clock.advance(c, 1e308), 0)
	check.eq(Clock.advance(c, 3601), 0)
	check.eq(c.frac, f)
	check.eq(c.frac == c.frac, true)
	check.eq(Clock.advance(c, 3600) > 0, true)
end)

check.run("no float drift: 1e6 tiny steps lose at most 1 GFR", function()
	local sum = total(1000000, 1e-6) -- 1 s = 60 GFR
	check.near(sum, 60, 1)
end)

check.run("frac stays in [0,1) after many calls", function()
	local _, c = total(1000, 0.0137)
	check.eq(c.frac >= 0 and c.frac < 1, true)
end)
