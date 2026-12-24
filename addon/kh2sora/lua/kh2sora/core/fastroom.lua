-- Is there a place for LuaJIT's machine code at all? Notices when there is none and turns the compiler off until there is one again. Pure but for the
-- `jit` it is given. Under GMod: include("kh2sora/core/fastroom.lua"); LuaJIT: require("kh2sora.core.fastroom"). Glue: sh_fastcode.lua.
-- Why (D-FX-22; LuaJIT 2.1.0-beta3, its source of 2017-05-01, PUBLIC lj_mcode.c mcode_alloc, lj_trace.c trace_abort): on 64 bits the code must lie within
-- 1 GB of LuaJIT's own library. A place of 64 KB is asked for below the last one, then at 30 random addresses; all taken = ALL compiled code is thrown
-- away, and the next hot loop begins it again, every 36 turns, for ever. That is far worse than no compiler: measured under the game's own
-- lua_shared.dll with the recorded Data Roxas fight, all effect code 3 to 4 ms a frame when all is well, 5 to 8 with the compiler off, 25 to 45 so.
-- (Later versions of LuaJIT turn the compiler off then by themselves.) It takes nearly all of those addresses to be gone. Measured with one free piece only: 1 MB is
-- as good as well; 256 KB is found again each time, so nothing is done here (about 8 ms); 64 KB is mostly missed, so the compiler goes off (20 to 27 ms -> 5 to 9).
-- Not so on Windows (four running games looked at: 92 % free); on Linux the system packs what the game maps right below its libraries: possible
-- there, not seen.
-- The sign: LuaJIT marks a loop in its bytecode when its machine code is there (jit.util.funcbc), so a small loop of our own is looked at. But a loop can stay without
-- code where there is place enough: a debug hook (then nothing is looked at), another addon's jit.opt.start (hotloop, maxrecord), a loop given up. So before the
-- compiler goes off the cause is confirmed: only without a place does EVERY short run try and fail, 40 us and more against 1 us for the same loop with
-- its compiler off (a twin, timed in the same moment, so a slow PC changes nothing; measured: 40 of 40 runs, 0 to 2 of 40 for the other causes).
-- Tried and left out (offline, worse than LuaJIT by itself): asking for large pieces when code is thrown away often, the compiler off for that alone.
--   Room.new(jit, clock, tell, hooked) -> R    clock() in s; tell(what) at each change: "none" (the compiler is off now) | "again" (a place is there, it is
--       on) | "on" (it is on again, but no longer sure why the loop is not compiled) | "unsure", n, us (once: not compiled in ROWS looks in a row, cause not
--       confirmed: n of the last TRIES runs dear, the twin's took so long; n = nil: the loop was given up);
--       hooked() -> true while a debug hook is set (debug.gethook)
--   Room.step(R, now, on)              every frame; on = false: nothing is done, and the compiler is back if it was turned off here
--   R.state = "well" | "off" | nil (cannot tell: R.why)
-- Known: another addon's own jit.off() while the compiler is off here is not seen, and is undone when a place is found or the switch is moved.
local Room = {}
-- all ours
Room.EACH = 1              -- s between two looks
Room.TRIES = 40            -- so many calls in vain (30 addresses each, some 40 us) = nothing found
Room.DEAR, Room.MOST = 8, 30 -- a run that costs so many times the twin's has tried and failed; so many of TRIES must
Room.ROWS = 3              -- looks in vain in a row = no place
Room.AGAIN = 30            -- s until it looks again, the compiler being off
Room.LOOP = 100            -- turns of the small loop in one call: enough for a try
local FORI, JFORI, FORL, IFORL, JFORL = 77, 78, 79, 80, 81 -- LuaJIT 2.1 lj_bc.h: a for loop's start, as it is / compiled; its end, as it is / given up / compiled

local function small(n)
	local s = 1.5
	for i = 1, n do s = s * 0.999 + i % 3 end
	return s
end
local function twin(n) -- the same, never compiled
	local s = 1.5
	for i = 1, n do s = s * 0.999 + i % 3 end
	return s
end

function Room.new(j, clock, tell, hooked)
	local R = { jit = j, clock = clock, tell = tell or function() end, vain = 0, run = small, plain = twin, hooked = hooked or function() return false end }
	if type(j) ~= "table" or j.arch ~= "x64" then R.why = "only in the 64-bit game" return R end
	local bc = type(j.util) == "table" and j.util.funcbc
	for _, f in ipairs({ bc or false, j.flush or false, j.on or false, j.off or false, j.status or false, type(j.opt) == "table" and j.opt.start or false }) do
		if type(f) ~= "function" then R.why = "this LuaJIT does not tell" return R end
	end
	local function op(pc)
		local ok, x = pcall(bc, small, pc)
		return ok and type(x) == "number" and x % 256 or nil
	end
	local from
	for pc = 0, 60 do
		local o = op(pc)
		if o == FORI or o == JFORI then from = pc end
		if from and (o == FORL or o == JFORL) then R.pc = pc break end
	end
	if not R.pc then R.why = "this LuaJIT does not tell" return R end
	R.there = function() return op(R.pc) == JFORL end
	R.given = function() return op(R.pc) == IFORL end
	R.again = function() j.on(small, true) end
	j.off(twin, true)
	R.state = "well"
	return R
end

-- the small loop is run until its code is there -> true | false (tried every time and failed: no place) | nil (not compiled for another reason)
local function try(R)
	if R.there() then return true end
	R.dear, R.twinUs = nil, nil
	if R.given() then R.again() return nil end -- (looked at again next time)
	local best, took = math.huge, {}
	for _ = 1, 5 do
		local t = R.clock()
		R.plain(Room.LOOP)
		best = math.min(best, R.clock() - t)
	end
	for i = 1, Room.TRIES do
		local t = R.clock()
		R.run(Room.LOOP)
		took[i] = R.clock() - t
		if R.there() then return true end
	end
	local n = 0
	for i = 1, Room.TRIES do if took[i] > best * Room.DEAR then n = n + 1 end end
	R.dear, R.twinUs = n, best * 1e6
	if n >= Room.MOST and best > 0 then return false end
	return nil
end

function Room.step(R, now, on)
	if not R.state then return end
	if on == false then
		if R.state == "off" then R.jit.on() end
		R.state, R.vain, R.at = "well", 0, nil
		return
	end
	local off = R.state == "off"
	local each = off and Room.AGAIN or Room.EACH
	if R.at and now - R.at < each and now >= R.at then return end
	R.at = now
	if R.hooked() then return end
	if off then R.jit.on() elseif not R.jit.status() then return end -- (another addon has turned it off)
	local ok = try(R)
	if ok ~= false then
		R.vain = 0
		if off then -- (also when it is no longer sure: the compiler is off for a sure cause only)
			R.state = "well"
			R.tell(ok and "again" or "on")
		end
		R.odd = ok == nil and (R.odd or 0) + 1 or 0
		if R.odd >= Room.ROWS and not R.saidOdd then
			R.saidOdd = true
			R.tell("unsure", R.dear, R.twinUs)
		end
		return
	end
	R.vain, R.odd = R.vain + 1, 0
	if R.vain < Room.ROWS then return end
	R.jit.flush()
	R.jit.off()
	R.state = "off"
	if not off then R.tell("none") end
end

return Room
