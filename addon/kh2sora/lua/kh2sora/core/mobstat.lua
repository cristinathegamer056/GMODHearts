-- Heartless and Nobodies: what the enemies cost, by part (plan 2026-12-26 heartless-nobodies, T11). Pure; sh_debug.lua wraps the real functions with it.
-- Under GMod: include("kh2sora/core/mobstat.lua"); LuaJIT: require.
--   MobStat.new{ clock = SysTime (s), heap() -> KB, parts = { name, .. }, every = s a window (5) } -> S
--   MobStat.root(S, fn[, part]) -> fn'    fn with its time counted: here the enemies' work begins (a hook). Its own time goes to part (else "other")
--   MobStat.part(S, part, fn[, count]) -> fn'    a function called in there. Its time is its part's and nobody else's: what it calls that has a part of its own
--       is taken off, so all parts and "other" together are the whole. Outside a root nothing is counted (the bosses use the same functions).
--       count: also counts its calls under that name
--   MobStat.count(S, name, n), MobStat.sent(S, who, bytes)      only inside a root
--   MobStat.frame(S, heads[, hole[, mark]]) -> w | nil      once a tick (server) or picture (client): one sample ends here; w = the window that just ended.
--       hole = why this moment cannot be used; mark = a word for how it is set up now (it may not change within a window)
--   MobStat.fresh(S)                      a new case: what was measured so far is dropped
--   MobStat.line(realm, case, w, tail) -> the text for the log (tools/mobs_cost.py reads it)
-- w = { k, n, s, heads, hole } and without a hole: all, frame, parts[name] = { mean, p99 } in ms (frame = the whole time between two samples), counts[name] = a
--   sample, net[who] = bytes a second, gar / garall = MB of garbage a second (ours / all Lua here), toll = ms a sample of the measuring itself (in all=).
-- A window with a hole has no numbers at all: a stall, another number of enemies, a boss, a log that is on. It is refused, never averaged.
-- Garbage: the collector takes some away in between. Only samples in which the heap grew count, and stand for the others: about right, rather too little.
local MobStat = {}

MobStat.EVERY = 5 -- s
MobStat.GAP = 0.25 -- s between two samples: longer is a stall (ours, GUESS)
MobStat.MIN = 30 -- samples a window must have (ours, GUESS)

local function zero(S)
	S.now, S.nowN, S.nowNet = {}, {}, {}
	S.calls = 0
end
local function window(S)
	S.t0, S.n, S.hole, S.heads, S.mark = nil, 0, nil, nil, nil
	S.sumN, S.sumNet, S.sumCalls = {}, {}, 0
	S.up, S.upN, S.roots, S.upAll, S.upAllN = 0, 0, 0, 0, 0
end
function MobStat.new(o)
	local S = { clock = o.clock, heap = o.heap, every = o.every or MobStat.EVERY, on = true, unit = 0, k = 0, stack = {}, last = 0, order = {}, list = { all = {}, frame = {} } }
	for i, p in ipairs(o.parts) do S.order[i] = p end
	S.order[#S.order + 1] = "other"
	for _, p in ipairs(S.order) do S.list[p] = {} end
	zero(S)
	window(S)
	return S
end
function MobStat.fresh(S)
	S.k = 0
	zero(S)
	window(S)
end

-- the time since the last change belongs to the part on top
local function step(S)
	local t, top = S.clock(), S.stack[#S.stack]
	if top then S.now[top] = (S.now[top] or 0) + (t - S.last) end
	S.last = t
end
local function leave(S, depth, ok, ...)
	step(S)
	for i = #S.stack, depth + 1, -1 do S.stack[i] = nil end
	if not ok then error((...), 0) end
	return ...
end
local function run(S, name, fn, ...)
	local depth = #S.stack
	step(S)
	S.stack[depth + 1] = name
	S.calls = S.calls + 1
	return leave(S, depth, pcall(fn, ...))
end
function MobStat.count(S, name, n)
	if S.on and S.stack[1] then S.nowN[name] = (S.nowN[name] or 0) + n end
end
function MobStat.sent(S, who, bytes)
	if S.on and S.stack[1] then S.nowNet[who] = (S.nowNet[who] or 0) + bytes end
end
function MobStat.part(S, name, fn, count)
	return function(...)
		if not S.on or not S.stack[1] then return fn(...) end
		if count then S.nowN[count] = (S.nowN[count] or 0) + 1 end
		return run(S, name, fn, ...)
	end
end
local function close(S, kb, ok, ...)
	local up = S.heap() - kb
	S.roots = S.roots + 1
	if up >= 0 then S.up, S.upN = S.up + up, S.upN + 1 end
	if not ok then error((...), 0) end
	return ...
end
function MobStat.root(S, fn, name)
	name = name or "other"
	return function(...)
		if not S.on then return fn(...) end
		if S.stack[1] then return run(S, name, fn, ...) end
		return close(S, S.heap(), pcall(run, S, name, fn, ...))
	end
end

local function stat(l, n)
	local s, sum = {}, 0
	for i = 1, n do s[i] = l[i]; sum = sum + l[i] end
	table.sort(s)
	return { mean = sum / n, p99 = s[math.ceil(n * 99 / 100)] }
end
local function add(to, from) for k, v in pairs(from) do to[k] = (to[k] or 0) + v end end

local function finish(S, t)
	local s = t - S.t0
	S.k = S.k + 1
	local w = { k = S.k, n = S.n, s = s, heads = S.heads, hole = S.hole }
	if not w.hole and S.n < MobStat.MIN then w.hole = "few " .. S.n end
	if w.hole then return w end
	w.all, w.frame, w.parts, w.counts, w.net = stat(S.list.all, S.n), stat(S.list.frame, S.n), {}, {}, {}
	for _, p in ipairs(S.order) do w.parts[p] = stat(S.list[p], S.n) end
	for k, v in pairs(S.sumN) do w.counts[k] = v / S.n end
	for k, v in pairs(S.sumNet) do w.net[k] = v / s end
	w.gar = S.upN > 0 and S.up / S.upN * S.roots / s / 1024 or 0
	w.garall = S.upAllN > 0 and S.upAll / S.upAllN * S.n / s / 1024 or 0
	w.toll = S.sumCalls / S.n * S.unit
	w.order = S.order
	return w
end

function MobStat.frame(S, heads, hole, mark)
	local t, kb = S.clock(), S.heap()
	if not S.t0 then
		zero(S)
		S.t0, S.tLast, S.kbLast, S.heads, S.mark, S.hole = t, t, kb, heads, mark, hole
		return nil
	end
	local dt = t - S.tLast
	S.n = S.n + 1
	local all = 0
	for _, p in ipairs(S.order) do
		local ms = (S.now[p] or 0) * 1000
		S.list[p][S.n] = ms
		all = all + ms
	end
	S.list.all[S.n], S.list.frame[S.n] = all, dt * 1000
	add(S.sumN, S.nowN)
	add(S.sumNet, S.nowNet)
	S.sumCalls = S.sumCalls + S.calls
	if kb >= S.kbLast then S.upAll, S.upAllN = S.upAll + kb - S.kbLast, S.upAllN + 1 end
	S.hole = S.hole or hole or dt > MobStat.GAP and string.format("stall %.0f ms", dt * 1000)
		or heads ~= S.heads and string.format("heads %d>%d", S.heads, heads)
		or mark ~= S.mark and string.format("switched %s>%s", tostring(S.mark), tostring(mark)) or nil
	S.tLast = t
	zero(S)
	local w
	if t - S.t0 >= S.every - 1e-6 then
		w = finish(S, t)
		window(S)
		S.t0, S.tLast, S.heads, S.mark = t, S.clock(), heads, mark -- (its own sums are nobody's picture)
		kb = S.heap()
	end
	S.kbLast = kb
	return w
end

local function names(t)
	local l = {}
	for k in pairs(t) do l[#l + 1] = k end
	table.sort(l)
	return l
end
function MobStat.line(realm, case, w, tail)
	local head = string.format("cost %s case=%s k=%d ", realm, case, w.k)
	if w.hole then return head .. "REFUSED " .. tail .. " hole=" .. w.hole end
	local l = { head .. string.format("n=%d s=%.2f heads=%d", w.n, w.s, w.heads) }
	local function put(name, x) l[#l + 1] = string.format("%s=%.3f/%.3f", name, x.mean, x.p99) end
	put("all", w.all)
	for _, p in ipairs(w.order) do put(p, w.parts[p]) end
	put("frame", w.frame)
	for _, k in ipairs(names(w.counts)) do l[#l + 1] = string.format("%s=%.1f", k, w.counts[k]) end
	l[#l + 1] = string.format("gar=%.2f garall=%.2f toll=%.3f", w.gar, w.garall, w.toll)
	local net = {}
	for _, k in ipairs(names(w.net)) do net[#net + 1] = string.format("%s:%.0f", k, w.net[k]) end
	l[#l + 1] = "net=" .. (net[1] and table.concat(net, ",") or "-")
	l[#l + 1] = tail
	return table.concat(l, " ")
end

return MobStat
