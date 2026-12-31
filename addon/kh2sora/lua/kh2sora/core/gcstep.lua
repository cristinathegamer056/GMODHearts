-- TEST ONLY (kh2sora_test_gcstep, sh_gcstep.lua): many tiny steps of Lua's collector a frame, so that its rounds are short. Pure.
-- Under GMod: include("kh2sora/core/gcstep.lua"); LuaJIT: require("kh2sora.core.gcstep").
-- Why: one step of a round goes through every Vector, Angle and matrix that died since the last one and cannot be cut: 40 to 65 ms in a long fight
-- (our notes). Offline: 128 steps a frame cost 0.27 ms and leave 7 ms of it, 64 are too few.
-- Only collectgarbage("step", 0): neither its pace (setpause, setstepmul) nor a stop is ever set, so there is nothing to put back: a round that is
-- under way goes on as the game runs it.
--   Gc.new() -> G
--   Gc.tick(G, n, fight, clock, step) -> bool    a frame: n steps while `fight`. clock() in s, step = collectgarbage. An error: said by true, never again
--   Gc.follow(G, fight, clock, step) -> bool    the same with a pace of its own instead of n (kh2sora_test_gcstep -1): a share of the frame's time, so that the
--       stop at the end of each round stays near AIM. That stop is one step, 0.2 us for each Vector, Angle and matrix that died in the round (measured in the
--       game's own lua_shared.dll: none 0 ms, 133000 25 ms, 266000 48 ms), so only a shorter round or fewer of them make it shorter. 128 steps leave 30 ms every
--       3 to 6 s: those are its frames over 20 ms. After a long frame it waits. Where MOST_SHARE is too little (a slow PC, many objects) the stop stays longer.
--   Gc.line(G) -> text | nil    what it did since the last call
local Gc = {}
Gc.MOST = 512       -- steps a frame at most
Gc.LIMIT = 0.001    -- s a frame: no further step after that (looked at after every LOOK steps)
Gc.LOOK = 8

Gc.AIM = 0.010        -- s, the stop it aims at (ours)
Gc.LEAST, Gc.FIRST, Gc.MOST_SHARE = 0.01, 0.04, 0.08 -- of the time of a frame (ours)
Gc.FRAME = 0.002      -- s a frame at most
Gc.LONG = 1.5         -- a frame so many times the usual one gets no steps

function Gc.new() return { frames = 0, steps = 0, rounds = 0, spent = 0, longest = 0 } end

function Gc.tick(G, n, fight, clock, step)
	n = math.min(math.floor(tonumber(n) or 0), Gc.MOST)
	if G.bad or not fight or n < 1 then return false end
	local from = clock()
	local ok, err = pcall(function()
		local t = from
		for i = 1, n do
			if step("step", 0) then G.rounds = G.rounds + 1 end
			G.steps = G.steps + 1
			if i % Gc.LOOK == 0 or i == n then
				local now = clock()
				G.longest = math.max(G.longest, now - t)
				t = now
				if now - from > Gc.LIMIT then break end
			end
		end
	end)
	G.frames, G.spent = G.frames + 1, G.spent + clock() - from
	if not ok then G.bad = tostring(err) return true end
	return false
end

-- how long a round's stop was: our own longest step, or what the longest frame was over the usual one (the game's own steps meet it too)
local function pace(G, dt)
	G.since = G.since + dt
	if not (G.ended and G.since > 0.5 or G.since > 10) then return end
	-- (less only after a whole round of ours: in 10 s without its end there may have been no stop yet)
	G.share = math.max(Gc.LEAST, math.min(Gc.MOST_SHARE, G.share * math.max(G.ended and 0.7 or 1, math.min(1.6, G.stop / Gc.AIM))))
	G.stop, G.since, G.ended = 0, 0, false
end
function Gc.follow(G, fight, clock, step)
	if G.bad then return false end
	if not fight then G.last = nil return false end
	local from = clock()
	local dt = G.last and math.min(from - G.last, 0.25)
	G.last = from
	if not dt or dt <= 0 then return false end
	if not G.share then G.share, G.credit, G.stop, G.since, G.usual = Gc.FIRST, 0, 0, 0, dt end
	G.stop = math.max(G.stop, dt - G.usual)
	local long = dt > Gc.LONG * G.usual
	G.usual = G.usual + (dt - G.usual) * 0.05
	local due = math.min(G.share * math.min(dt, 0.05), Gc.FRAME)
	G.credit = math.min(G.credit + due, 2 * due)
	local ok, err = pcall(function()
		local t = from
		while not long and G.credit > 0 do
			local over = false
			for _ = 1, Gc.LOOK do
				G.steps = G.steps + 1
				if step("step", 0) then over = true break end
			end
			local now = clock()
			G.credit, G.stop, G.longest, t = G.credit - (now - t), math.max(G.stop, now - t), math.max(G.longest, now - t), now
			if over then G.rounds, G.ended = G.rounds + 1, true break end
		end
	end)
	G.credit = math.max(G.credit, -Gc.FRAME)
	pace(G, dt)
	G.frames, G.spent = G.frames + 1, G.spent + clock() - from
	if not ok then G.bad = tostring(err) return true end
	return false
end

function Gc.line(G)
	if G.frames == 0 then return nil end
	local s = ("frames=%d steps=%.0f ms=%.2f a frame, rounds=%d longest=%.1f ms%s"):format(G.frames, G.steps / G.frames, G.spent * 1000 / G.frames, G.rounds, G.longest * 1000, G.share and (" share=%.1f %%"):format(G.share * 100) or "")
	G.frames, G.steps, G.rounds, G.spent, G.longest = 0, 0, 0, 0, 0
	return s
end

return Gc
