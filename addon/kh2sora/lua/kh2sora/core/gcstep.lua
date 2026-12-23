-- TEST ONLY (kh2sora_test_gcstep, sh_gcstep.lua): many tiny steps of Lua's collector a frame, so that its rounds are short. Pure.
-- Under GMod: include("kh2sora/core/gcstep.lua"); LuaJIT: require("kh2sora.core.gcstep").
-- Why: one step of a round goes through every Vector, Angle and matrix that died since the last one and cannot be cut: 40 to 65 ms in a long fight
-- (our notes). Offline: 128 steps a frame cost 0.27 ms and leave 7 ms of it, 64 are too few.
-- Only collectgarbage("step", 0): neither its pace (setpause, setstepmul) nor a stop is ever set, so there is nothing to put back: a round that is
-- under way goes on as the game runs it.
--   Gc.new() -> G
--   Gc.tick(G, n, fight, clock, step) -> bool    a frame: n steps while `fight`. clock() in s, step = collectgarbage. An error: said by true, never again
--   Gc.line(G) -> text | nil    what it did since the last call
local Gc = {}
Gc.MOST = 512       -- steps a frame at most
Gc.LIMIT = 0.001    -- s a frame: no further step after that (looked at after every LOOK steps)
Gc.LOOK = 8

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

function Gc.line(G)
	if G.frames == 0 then return nil end
	local s = ("frames=%d steps=%.0f ms=%.2f a frame, rounds=%d longest=%.1f ms"):format(G.frames, G.steps / G.frames, G.spent * 1000 / G.frames, G.rounds, G.longest * 1000)
	G.frames, G.steps, G.rounds, G.spent, G.longest = 0, 0, 0, 0, 0
	return s
end

return Gc
