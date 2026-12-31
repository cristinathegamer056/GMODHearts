-- The parts of a boss that his motions fade, one by one (Xaldin's lances): frame triggers 26 [part, frames] out and 27 in. Client, pure (tests/test_bossfade.lua).
-- KH2: EXE cases 0x1A, 0x1B -> EXE: a fader for each part, from where it is now to its end over that many frames (up to 1: at once, EXE). What is
-- out stays out over the next motions, until one brings it back.
--   BossFade.new(row, n) -> st                 n = how many parts he has (1 .. n). row = the first motion he is seen in: one that brings lances back needs them out before it
--   BossFade.step(st, rec, row, frame, t)      once a picture: rec = the drawn motion record (a table of its own; .slot, .from its time, .f0, .speed), row = its motion (.ft, .len, .loop_top),
--                                              frame = drawn now, t = the drawn time (s)
--   BossFade.alpha(st, part, t) -> 0 .. 1
--   BossFade.groups(st, t) -> { { a, parts = { [n] = true } } .. }    parts by what is seen of them, the most first; those that are gone are in none
--   BossFade.gone(row, frame) -> bool          a held player's own fade (triggers 23, 24) is half over or more: he is not drawn (D-BOSS-430)
local BossFade = {}
BossFade.OUT, BossFade.IN = 26, 27 -- EXE
local GFR = 60

local function begin(st, part, to, frames, t)
	st.f[part] = { a = BossFade.alpha(st, part, t), to = to, t = t, n = math.max(0, frames or 0) }
end
-- the triggers of a motion with a < F <= b (incl: from a on), at their own times
local function run(st, rec, row, a, b, incl)
	local speed = rec.speed and rec.speed > 0 and rec.speed or 1
	for _, e in ipairs(row and row.ft or {}) do
		local F = e[2]
		if (e[1] == BossFade.OUT or e[1] == BossFade.IN) and e[3] and (F > a or incl and F == a) and F <= b then
			begin(st, e[3][1], e[1] == BossFade.IN and 1 or 0, e[3][2], rec.from + math.max(0, F - (rec.f0 or 0)) / GFR / speed)
		end
	end
end

function BossFade.new(row, n)
	local st = { f = {}, n = n }
	local first = true
	for _, e in ipairs(row and row.ft or {}) do -- (whoever sees him for the first time in the middle of it: ours)
		if e[1] == BossFade.IN and e[2] == 0 and first then
			first = false
			for i = 1, n do st.f[i] = { a = 0, to = 0, t = 0, n = 0 } end
		end
	end
	return st
end

function BossFade.step(st, rec, row, frame, t)
	if st.rec ~= rec then
		local o = st.rec
		if o and st.row then -- what the last one had still to do when this one began
			local f = (o.f0 or 0) + (rec.from - o.from) * GFR * (o.speed or 1)
			if f > st.at then run(st, o, st.row, st.at, math.min(f, st.row.len or f)) end
		end
		local f0 = rec.f0 or 0
		if o and o.slot == rec.slot and f0 > 1 then run(st, rec, row, math.min(st.at, f0), f0) -- (the same start, its clock set right: core/bossdraw.lua anchor)
		else run(st, rec, row, 0, f0, true) end
		st.rec, st.row, st.at = rec, row, f0
	end
	if frame < st.at then -- it has begun its loop again
		local top = row.loop_top or 0
		run(st, { from = t, f0 = top, speed = 1 }, row, top, frame, true)
	elseif frame > st.at then run(st, rec, row, st.at, frame) end
	st.at = frame
end

function BossFade.alpha(st, part, t)
	local e = st.f[part]
	if not e then return 1 end
	if e.n <= 1 then return t >= e.t and e.to or e.a end
	local k = math.max(0, math.min(1, (t - e.t) * GFR / e.n))
	return e.a + (e.to - e.a) * k
end

function BossFade.groups(st, t)
	local out = {}
	for i = 1, st.n do
		local a = BossFade.alpha(st, i, t)
		if a > 0.004 then -- (under one step of 255)
			local g
			for _, q in ipairs(out) do if math.abs(q.a - a) < 0.004 then g = q break end end
			if not g then g = { a = a, parts = {} }; out[#out + 1] = g end
			g.parts[i] = true
		end
	end
	table.sort(out, function(p, q) return p.a > q.a end)
	return out
end

function BossFade.gone(row, frame)
	local gone = false
	for _, e in ipairs(row and row.ft or {}) do
		local half = e[2] + (e[3] and e[3][1] or 0) / 2
		if e[1] == 23 and frame >= half then gone = true elseif e[1] == 24 and frame >= half then gone = false end
	end
	return gone
end

return BossFade
