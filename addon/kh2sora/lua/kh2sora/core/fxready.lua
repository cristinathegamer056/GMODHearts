-- Which of Sora's effects are decoded ahead of a boss fight, and how long they stay. Pure. Under GMod: include("kh2sora/core/fxready.lua") (the glue
-- is cl_fxready.lua); LuaJIT: require("kh2sora.core.fxready").
-- Why: a form's or a spell's first use decodes and smooths its elements for seconds, 2.2 ms of every frame, in the middle of the fight.
--   Ready.new() -> R
--   Ready.step(R, now, mine, any, pre) -> held   mine = this player is in a boss fight, any = a boss is here at all. It begins with his own fight and
--       lasts until no boss is left (beaten, he watches the others). R.fight = that. pre = he may have one soon: held too, from Ready.JOIN s of it on. R.since = when it began, R.said = its line was written
--   Ready.spare() -> S ; Ready.frame(S, ft, cap, floor, more) -> ms    how much of a frame may go into what nobody waits for (S.ms): once a frame, ft = how long the
--       last one took (s; 0 = not known), cap = fps_max (0 = none). It grows slowly while there is time left and shrinks fast when there is none, between
--       floor and Ready.TOP (more = nobody fights: Ready.MORE, but only under a cap). Time is left while the frames come at the cap, or without one over Ready.GOOD a second, or as evenly as only a
--       screen's own rate or a busy graphics card makes them (then the processor waits anyway)
--   Ready.fought(text, now) -> boss | nil ; Ready.fight_text(boss, now) -> text    whom this player fought last, kept from map to map; older than Ready.DAYS = nobody
--   Ready.given(K, now, fight, ready) -> bool    K = {} at first. What was made ready for a fight to come is given back: no boss called for Ready.GIVE s since it
--       was ready, or since the last fight, or for Ready.LONG s in any case (a PC that never gets it ready). A fight begins it all anew
--   Ready.intro(now, t0, len) -> bool   his start wait runs (t0 = 0: none): nobody fights yet
--   Ready.list() -> L ; Ready.add(L, key, fn) ; Ready.one(L) -> key | nil, err   single pieces, one a call, each key only once a map
--   Ready.lean(arch) -> bool   32 bits, or not known: only Reflect, Cure and the forms his gauge nearly pays
--   Ready.spells(known, slots, lean) -> { spell .. }   in the order they are wanted: Reflect, Cure, then his shortcuts. known(spell) = he has it
local Ready = {}

function Ready.new() return { held = false } end

Ready.JOIN = 10 -- s (ours): the map's own loading is over
function Ready.step(R, now, mine, any, pre)
	local fight = any and (R.fight or mine) or false
	if fight and not R.fight then R.since, R.said = now, nil end
	R.fight = fight
	R.pre = pre and (R.pre and R.pre <= now and R.pre or now) or nil
	R.held = fight or R.pre ~= nil and now - R.pre >= Ready.JOIN
	return R.held
end

Ready.TOP, Ready.GOOD = 1, 125    -- ms a frame at most; frames a second that are enough without a cap (all ours)
Ready.HIGH = 200                  -- a cap over this counts as none
Ready.NEAR, Ready.CLOSE, Ready.FAR, Ready.EVEN = 1.03, 1.01, 1.15, 0.02 -- at the cap: at most so many times its frame, with more than TOP ms closer still; something else holds the frames: more than FAR times; even: so far from the mean, as a part of it
Ready.UP, Ready.DOWN = 1.03, 0.85 -- a frame
Ready.SEED = 0.05                 -- ms: it grows from there; no more than that = nothing
Ready.HITCH = 0.1                 -- s: such a frame says nothing
Ready.MORE = 3                    -- ms a frame at most outside a fight, held back by a cap: nobody sees it as long as the frames still come at it
Ready.BACK, Ready.EASE, Ready.LOW = 0.7, 1.003, 0.3 -- when it was too much: so much of that is the new top, and that grows again by so much a frame; never lower than LOW ms
function Ready.spare() return { ms = 0, v = Ready.SEED, top = Ready.TOP } end
function Ready.frame(S, ft, cap, floor, more)
	if ft <= 0 then S.ms, S.top = Ready.TOP, Ready.TOP return S.ms end
	if ft < Ready.HITCH then
		S.mean = S.mean and S.mean + (ft - S.mean) * 0.1 or ft
		S.off = (S.off or 1) + (math.abs(ft - S.mean) / S.mean - (S.off or 1)) * 0.05
		local has = cap > 0 and cap <= Ready.HIGH
		local at = has and S.mean <= (S.v > Ready.TOP and Ready.CLOSE or Ready.NEAR) / cap
		-- (even frames near the cap are ours: we have pushed them under it)
		local held = at or S.off < Ready.EVEN and not (has and S.mean < Ready.FAR / cap)
		S.top = more and at and Ready.MORE or Ready.TOP
		if held or not has and S.mean <= 1 / Ready.GOOD then
			S.lim = math.min(S.top, (S.lim or S.top) * Ready.EASE)
			S.v, S.over = math.min(S.v * Ready.UP, S.lim), nil
		else
			if not S.over and S.v > Ready.SEED then S.lim = math.max(Ready.LOW, S.v * Ready.BACK) end -- (it was at work: that was too much)
			S.over = true
			S.v = S.v * Ready.DOWN
		end
	end
	S.v = math.max(Ready.SEED, math.min(S.top, S.v))
	S.ms = math.max(floor, S.v > Ready.SEED and S.v or 0)
	return S.ms
end

Ready.DAYS = 14 -- (ours)
function Ready.fight_text(boss, now) return ("%s %d"):format(boss, now) end
function Ready.fought(text, now)
	local boss, t = tostring(text or ""):match("^([%w_]+) (%d+)$")
	t = tonumber(t)
	return t and now - t < Ready.DAYS * 86400 and now >= t - 86400 and boss or nil
end

Ready.GIVE, Ready.LONG = 600, 1800 -- (ours: some 220 MB are too much for an evening without a boss)
function Ready.given(K, now, fight, ready)
	if fight then
		K.at, K.from, K.gone, K.fought = nil, nil, false, true
		return false
	end
	K.from = K.from or now
	if not K.at and (ready or K.fought) then K.at = now end
	if K.at and now - K.at >= Ready.GIVE or now - K.from >= Ready.LONG then K.gone = true end
	return K.gone == true
end

function Ready.intro(now, t0, len) return t0 > 0 and now < t0 + len end

function Ready.list() return { has = {}, q = {}, n = 0 } end
function Ready.add(L, key, fn)
	if L.has[key] then return end
	L.has[key] = true
	L.q[#L.q + 1] = { key, fn }
end
function Ready.one(L)
	local x = table.remove(L.q, 1)
	if not x then return nil end
	L.n = L.n + 1
	local ok, err = pcall(x[2])
	return x[1], not ok and tostring(err) or nil
end

function Ready.lean(arch) return not (arch == "x64" or arch == "arm64") end

local FIRST = { "reflect", "cure" }
function Ready.spells(known, slots, lean)
	local out, has = {}, {}
	local function add(s)
		if s and not has[s] and known(s) then has[s], out[#out + 1] = true, s end
	end
	for _, s in ipairs(FIRST) do add(s) end
	if not lean then for i = 1, 4 do add(slots[i]) end end
	return out
end

return Ready
