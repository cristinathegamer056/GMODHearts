-- Notices when LuaJIT has given one of the effects' hot loops up, and starts it anew (kh2sora_test_fxrepair, on). Pure but for
-- LuaJIT's own `jit` (cl_fx.lua is the glue). Under GMod: include("kh2sora/core/fxjit.lua"); LuaJIT: require("kh2sora.core.fxjit").
-- Why: a loop that failed to compile often enough is never tried again (or was compiled along an unlucky path): working a corner out goes from 55 to 300
-- ns, for good. More room for compiled code (core/fastcode.lua) makes that rare, not impossible: live, one start of some with the larger room lost it in the middle
-- of a fight, the boss's effects took 5 ms a frame instead of 1.9 and everything else was as fast as ever. jit.flush(f) + jit.on(f) allow the loops again.
-- The first try acted on every slow moment (29 times in a fight) and made it rougher: a repair costs some slow frames. So now it must be slow for three
-- seconds in a row (each one of them), and there are few repairs.
-- And before it comes to that: jit.on(f) alone takes the "never again" off a loop (LuaJIT 2.1 lib_jit.c, lj_trace_reenableproto; measured under the game's own
-- lua_shared.dll with loops given up on purpose: fast again after it, not after jit.flush()). It throws nothing away and costs 0.04 us for a small function. So it is
-- done once a second while much is drawn: a loop given up is tried again within that second. Only for the files that are nothing but Lua: the loop that
-- hands corners to the engine calls C all the time, LuaJIT may be right about that one and would try it for nothing every second.
--   Jit.keep(J, now, list) -> bool    does that, once every Jit.AGAIN s
--   Jit.new({ function .. }) -> J     the files' own functions (debug.getinfo(1, "f").func at their top): each with all that is written in it
--   Jit.note(J, now, kind, seconds, n) -> what | nil, ns, best    n corners took that long. kind = "build" (worked out) or "hand" (handed over); each has its own best
--       "slow" = it is (said once until it is fast again) ; "helped" / "no help" = some seconds after a repair
--   Jit.slow(J) -> bool    a loop is slow now, as far as is known: also when it was before (nothing big is drawn between two fights)
--   Jit.repair(J, now) -> bool    does it, when it may: false = too soon, too many, or the last one did not help (then not for Jit.PER s)
local Jit = {}
-- all ours
Jit.MANY = 5000                 -- corners in one go: fewer take longer each (80 to 111 ns in healthy starts), they do not count
Jit.SPAN, Jit.LEAST = 1, 30000  -- a window: at least so many s and corners; not full after 4 spans: forgotten (nothing much is on the screen)
Jit.ROWS = 3                    -- slow windows in a row
Jit.SKIP, Jit.TRY = 2, 3        -- windows after a repair that do not count (they are compiling), and then so many in which it must have helped
Jit.TIMES = 2.2                 -- slow = so many times the best window
Jit.FLOOR = { build = 95e-9, hand = 450e-9 } -- s a corner: never slow below that (healthy in the game: build 30 to 70, hand about 200; a lost loop live: 41 before, 109 after; another 59 and 370)
Jit.SURE = { build = 170e-9 }   -- slow whatever the best was (it was never fast)
Jit.WAIT = 20                   -- s between two repairs
Jit.MOST, Jit.PER = 4, 600      -- so many repairs in so many s
Jit.HELPED = 0.65               -- a window after it at most that much of the one before

function Jit.new(list) return { list = list, kinds = {}, at = {}, fixed = 0 } end

function Jit.note(J, now, kind, seconds, n)
	if n < Jit.MANY then return nil end
	local k = J.kinds[kind]
	if not k then
		k = { t = 0, n = 0, from = now, rows = 0 }
		J.kinds[kind] = k
	end
	if now < k.from then k.t, k.n, k.from = 0, 0, now end -- (a clock set back)
	k.t, k.n = k.t + seconds, k.n + n
	local long = now - k.from
	if long < Jit.SPAN or k.n < Jit.LEAST and long < 4 * Jit.SPAN then return nil end
	local rate, enough = k.t / math.max(1, k.n), k.n >= Jit.LEAST
	k.t, k.n, k.from = 0, 0, now
	if not enough then return nil end
	if (k.skip or 0) > 0 then k.skip = k.skip - 1 return nil end
	k.best, k.last = math.min(k.best or rate, rate), rate
	local said = nil
	if k.before then
		k.try = k.try + 1
		if rate <= k.before * Jit.HELPED then said = "helped" elseif k.try >= Jit.TRY then said = "no help" end
		if said then
			J.useless = said == "no help" and now or nil
			k.before, k.rows, k.said = nil, 0, J.useless ~= nil
		end
	end
	local sure = Jit.SURE[kind]
	if rate > math.max(Jit.FLOOR[kind], k.best * Jit.TIMES) or sure and rate > sure then
		k.rows = k.rows + 1
		k.rate = rate
		if not said and k.rows >= Jit.ROWS and not k.said then
			k.said, said = true, "slow"
		end
	else
		k.rows, k.said = 0, nil
	end
	return said, rate * 1e9, k.best * 1e9
end

Jit.AGAIN = 1 -- s
function Jit.keep(J, now, list)
	if J.kept and now - J.kept < Jit.AGAIN and now >= J.kept or not (jit and jit.on) then return false end
	J.kept = now
	for _, f in ipairs(list) do jit.on(f, true) end
	return true
end

function Jit.slow(J)
	for _, k in pairs(J.kinds) do if k.rows >= Jit.ROWS and not k.before then return true end end
	return false
end

function Jit.repair(J, now)
	if J.useless and (now - J.useless > Jit.PER or now < J.useless) then J.useless = nil end
	if J.useless or not (jit and jit.flush and jit.on) then return false end
	while J.at[1] and (now - J.at[1] > Jit.PER or now < J.at[1]) do table.remove(J.at, 1) end
	if #J.at >= Jit.MOST or J.at[1] and now - J.at[#J.at] < Jit.WAIT then return false end
	J.at[#J.at + 1], J.fixed = now, J.fixed + 1
	for _, k in pairs(J.kinds) do
		if k.rows >= Jit.ROWS then k.before, k.try = k.rate, 0 end
		k.skip = Jit.SKIP
	end
	for _, f in ipairs(J.list) do
		jit.flush(f, true)
		jit.on(f, true)
	end
	return true
end

return Jit
