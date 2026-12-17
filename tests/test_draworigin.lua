-- Tests for core/draworigin.lua (combofix drawn origin fix (b) / (c), kh2sora_feature_draworigin): the local Sora's
-- drawn origin and facing from the last two tick values at the drawn clock, never past the newest tick.
local check = require("lib.check")
local DO = require("kh2sora.core.draworigin")

local function at(st, r)
	local x, y, z, yaw, past = DO.at(st, r)
	return { x = x, y = y, z = z, yaw = yaw, past = past }
end

check.run("draworigin: nothing known = nil", function()
	local st = DO.new()
	check.eq(DO.at(st, 10), nil)
end)

check.run("draworigin: between the last two ticks at the render time", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 2, 4, 0, 20)
	local p = at(st, 10.25)
	check.near(p.x, 0.5, 1e-9); check.near(p.y, 1, 1e-9); check.near(p.yaw, 5, 1e-9)
	check.eq(p.past, false)
end)

check.run("draworigin: never past the newest tick (no extrapolation: B3 overshoot)", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 1.4, 0, 0, 10)
	local p = at(st, 11.23)
	check.near(p.x, 1.4, 1e-12, "held at the newest tick's origin")
	check.near(p.yaw, 10, 1e-12)
	check.eq(p.past, true)
end)

check.run("draworigin: before the oldest kept tick = the oldest", function()
	local st = DO.new()
	DO.push(st, 10, 5, 0, 0, 0)
	DO.push(st, 11, 6, 0, 0, 0)
	check.near(at(st, 9.5).x, 5, 1e-12)
end)

check.run("draworigin: an older segment when the render time is behind the last two ticks", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 1, 0, 0, 0)
	DO.push(st, 12, 3, 0, 0, 0)
	check.near(at(st, 10.5).x, 0.5, 1e-12)
	check.near(at(st, 11.5).x, 2, 1e-12)
end)

check.run("draworigin: a skipped tick is spanned linearly", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 12, 4, 0, 0, 0)
	check.near(at(st, 11).x, 2, 1e-12)
end)

check.run("draworigin: the same tick again (a prediction re-run / a later read) replaces its value", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 1, 0, 0, 0)
	DO.push(st, 11, 2, 0, 0, 0)
	check.near(at(st, 10.5).x, 1, 1e-12)
	check.eq(#st.h, 2)
end)

check.run("draworigin: the clock going back = start over from that value", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 1, 0, 0, 0)
	DO.push(st, 5, 7, 0, 0, 0)
	check.eq(#st.h, 1)
	check.near(at(st, 4.5).x, 7, 1e-12)
	check.near(at(st, 5.5).x, 7, 1e-12)
end)

check.run("draworigin: a teleport (a step over JUMP_U) is not drawn through: start over", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, DO.JUMP_U + 1, 0, 0, 0)
	check.eq(#st.h, 1)
	check.near(at(st, 10.5).x, DO.JUMP_U + 1, 1e-12)
end)

check.run("draworigin: the facing the short way round, a snap over SNAP_DEG not turned through", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 170)
	DO.push(st, 11, 0, 0, 0, -170)
	check.near(at(st, 10.5).yaw % 360, 180, 1e-9)
	local s2 = DO.new()
	DO.push(s2, 10, 0, 0, 0, 0)
	DO.push(s2, 11, 0, 0, 0, DO.SNAP_DEG + 10)
	check.near(at(s2, 10.5).yaw, DO.SNAP_DEG + 10, 1e-9)
end)

check.run("draworigin: keeps HIST ticks", function()
	local st = DO.new()
	for k = 1, DO.HIST + 5 do DO.push(st, k, k, 0, 0, 0) end
	check.eq(#st.h, DO.HIST)
	check.eq(st.h[1].tick, 6)
end)

-- the drawn origin and facing come from one clock (c): at any render time both are the same blend of the same two
-- tick values
check.run("draworigin: origin and facing share the blend", function()
	local st = DO.new()
	DO.push(st, 20, 0, 0, 0, 80)
	DO.push(st, 21, 10, 0, 0, 100)
	for _, r in ipairs({ 20, 20.3, 20.7, 21 }) do
		local p = at(st, r)
		check.near((p.yaw - 80) / 20, p.x / 10, 1e-9)
	end
end)

-- 60 fps against 66 ticks: the drawn time r = c - 1 advances 1.1 ticks per frame; the newest value (tick floor(c)) is
-- known at every frame, so nothing is ever drawn past it and the drawn path never goes back
check.run("draworigin: a lunge then a stop at 60 / 144 fps: monotonic, never past the newest", function()
	for _, fps in ipairs({ 60, 144, 300 }) do
		local st, last = DO.new(), -1
		local function pos(k) return k < 50 and 1.4 * k or 1.4 * 50 end -- a stop at tick 50
		for f = 0, 2 * fps do
			local c = f / fps * 66
			local k = math.floor(c + 1e-4)
			DO.push(st, k, pos(k), 0, 0, 0)
			local p = at(st, c - 1)
			check.eq(p.x >= last - 1e-9, true, "never back at " .. fps)
			check.eq(p.x <= pos(k) + 1e-9, true, "never past the newest at " .. fps)
			last = p.x
		end
	end
end)

-- fix round: at 60 fps against 66 ticks every ~10th tick is never seen by a frame; across a step boundary the chord
-- from the tick before it to the tick after it cuts the mover's corner (0.12-0.27 u off the server path in A304's turn
-- window, fix60 C1 / Z2 / C01). The mover's drawn path is straight within a step with the corner at StepPrev (core of
-- sh_move "Drawn origin"), so the corner is put back when ticks were skipped
check.run("draworigin: a skipped tick across a step boundary: the corner (StepPrev) is put back", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	-- tick 12: the step began at tick 11.5 at (1, 0) (StepPrev), now at (1, 1); tick 11 was never seen
	DO.push(st, 12, 1, 1, 0, 90, { tick = 11.5, x = 1, y = 0, z = 0, yaw = 0 })
	check.eq(#st.h, 3)
	local p = at(st, 11.5)
	check.near(p.x, 1, 1e-12); check.near(p.y, 0, 1e-12)
	check.near(at(st, 11).x, 2 / 3, 1e-12, "the skipped tick on the first straight piece")
	check.near(at(st, 11.75).y, 0.5, 1e-12)
end)

check.run("draworigin: no corner inserted between consecutive ticks or outside the gap", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 0)
	DO.push(st, 11, 1, 1, 0, 0, { tick = 10.5, x = 1, y = 0, z = 0, yaw = 0 })
	check.eq(#st.h, 2, "consecutive: the server's tick path as it is")
	DO.push(st, 13, 2, 2, 0, 0, { tick = 10.9, x = 5, y = 5, z = 0, yaw = 0 })
	check.eq(#st.h, 3, "corner before the last kept tick: ignored")
end)

-- fix round 1 (review M3): sh_anim passes the corner without a facing: it is blended by time between the two ticks,
-- the short way round; across a facing snap (> SNAP_DEG) it takes the new facing, as DO.at does
check.run("draworigin: a corner without a facing: time-blended, a snap not turned through", function()
	local st = DO.new()
	DO.push(st, 10, 0, 0, 0, 170)
	DO.push(st, 12, 1, 1, 0, -150, { tick = 11.5, x = 1, y = 0, z = 0 })
	check.eq(#st.h, 3)
	check.near(st.h[2].yaw % 360, (170 + 40 * 0.75) % 360, 1e-9, "3/4 of the 40 deg turn, the short way")
	local s2 = DO.new()
	DO.push(s2, 10, 0, 0, 0, 0)
	DO.push(s2, 12, 1, 1, 0, DO.SNAP_DEG + 20, { tick = 11, x = 1, y = 0, z = 0 })
	check.near(s2.h[2].yaw, DO.SNAP_DEG + 20, 1e-9, "a snap: the new facing at the corner")
	check.near(at(s2, 10.5).yaw, DO.SNAP_DEG + 20, 1e-9)
end)

-- decided s9: another player's Sora flinched / jumped on the spot and moved 0.15 s later (the engine draws his origin cl_interp late).
-- his path f(seconds); snapshots every tick reach this client lat + jit(i) late; -> worst distance behind, worst step backwards, steps
local TI = 1 / 66
local function play(f, secs, o)
	o = o or {}
	local st, seen, worst, back, big, last = {}, 0, 0, 0, 0, nil
	local arr = {}
	for i = 0, math.floor(secs / TI) do arr[i] = i * TI + (o.lat or 0) + (o.jit and o.jit(i) or 0) if i > 0 and arr[i] < arr[i - 1] then arr[i] = arr[i - 1] end end
	for fr = 1, math.floor(secs * 144) do
		local now = fr / 144
		while arr[seen + 1] and arr[seen + 1] <= now do seen = seen + 1 end
		if arr[0] <= now then
			local s = seen * TI
			local x = DO.other(st, now, "run", s * 60 + 1, f(s), 0, 0, TI)
			if now > 0.5 then
				worst = math.max(worst, f(now - (o.lat or 0)) - x)
				if last then back, big = math.max(back, last - x), math.max(big, x - last) end
			end
			last = x
		end
	end
	return worst, back, big
end
check.run("draworigin: another Sora is drawn at most two ticks behind, smoothly, at any latency", function()
	for _, lat in ipairs({ 0, 0.05, 0.2 }) do
		local worst, back, big = play(function(t) return 190 * t end, 3, { lat = lat })
		check.eq(worst < 190 * 0.04, true, "behind " .. worst)
		check.near(back, 0, 1e-9, "backwards")
		check.eq(big < 190 / 144 * 1.6, true, "an even run: " .. big)
	end
end)
check.run("draworigin: a high jump and a finisher's throw are drawn through, never backwards", function()
	for _, v in ipairs({ 500, 800 }) do
		local worst, back = play(function(t) return t < 1 and 0 or t < 1.4 and v * (t - 1) or v * 0.4 end, 2)
		check.eq(worst < v * 0.04, true, v .. ": behind " .. worst)
		check.near(back, 0, 1e-9, v .. ": backwards")
	end
end)
check.run("draworigin: a line with jitter: later, still even, never backwards", function()
	local worst, back, big = play(function(t) return 190 * t end, 6, { lat = 0.05, jit = function(i) return (i * 7 % 5) * 0.006 end })
	check.eq(worst < 190 * 0.11, true, "behind " .. worst)
	check.near(back, 0, 1e-6, "backwards")
	check.eq(big < 190 / 144 * 4, true, "steps " .. big)
end)
check.run("draworigin: a teleport is not drawn through", function()
	local st = {}
	for i = 0, 20 do DO.other(st, i * TI, "idle", i + 1, 0, 0, 0, TI) end
	for i = 21, 26 do
		local x = DO.other(st, i * TI, "idle", i + 1, 900, 0, 0, TI)
		check.eq(x == 0 or x == 900, true, "in between: " .. x)
	end
	check.eq((DO.other(st, 27 * TI, "idle", 28, 900, 0, 0, TI)), 900)
end)
check.run("draworigin: a server slower than real time never throws another Sora back", function()
	for _, rate in ipairs({ 0.95, 0.8, 0.5 }) do -- ticks come at rate x real time
		local st, seen, last, back = {}, 0, nil, 0
		for fr = 1, 144 * 10 do
			local now = fr / 144
			seen = math.floor(now * rate / TI)
			local x = DO.other(st, now, "run", seen + 1, 800 * seen * TI, 0, 0, TI)
			if last then back = math.max(back, last - x) end
			last = x
		end
		check.near(back, 0, 1e-6, "backwards at " .. rate)
	end
end)
