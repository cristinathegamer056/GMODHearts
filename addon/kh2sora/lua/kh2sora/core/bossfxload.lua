-- A boss's recorded effects in memory (plan 5 Task 5 fix round 2): decoded as they are needed, not all of them at once. Pure: no
-- GMod globals. cl_bossfx.lua is the glue. Under GMod: include("kh2sora/core/bossfxload.lua"); LuaJIT:
-- require("kh2sora.core.bossfxload").
-- Roxas' own elements hold about 122 MB decoded (DATA his PC pack), a handful of large ones most of it. An element's frames come out of
-- the pack in order (core/fxpack.lua), and faster than they play, so a large one is kept as its first frames only; the rest is
-- decoded while it plays, ahead of the frame shown. The small ones are kept whole.
--   Load.new(o) -> L   o = { small, prefix, lead, soon, limit, keep }   (numbers: Load.DEFAULT, ours)
--   Load.limit_for(jit.arch) -> bytes   o.limit for this game: less on 32 bits, or when it is not known
--   Load.add(L, name, at, told)   an element of the pack, in the order to decode them; at = the frames before its own start (a
--       loop's recorded end begins at frame 60: its first frames count from there); told = a hint always comes long before it
--       starts: it needs nothing kept while it is not in use
--   Load.use(L, name, frame, now)   it is drawn now, at this frame (0-based): decoded to `lead` frames past it, before the rest
--   Load.hint(L, name, now, due, all)   it will start in `due` GFR: its first `soon` frames; all = the whole of it, and it is kept
--   Load.get(L, name) -> E | false | nil   what there is of it so far (#E.frames may be less than Load.count); false = it failed;
--       nil = nothing yet. Not to be kept: ask again every frame
--   Load.count(L, name) -> the length of its recording | nil (not known yet)
--   Load.busy(L) ; Load.urgent(L) -> bool   there is work ; more than filling the room that is left: one that is drawn or due, or
--       one that has not yet what it needs at rest
--   Load.due(L) -> bool   one that is drawn or due lacks frames
--   Load.pump(L, load, raw, clock, budget) -> { name .. }   works at most `budget` ms (clock() in ms), the one that would run
--       out first, first; load(name, pause) = FxPack.element (it calls pause(E)); raw(name) -> raw bytes | nil = from the pack's
--       index. The names finished or failed in this call (Load.err(L, name))
--   Load.trim(L, now)   call it every frame. Under the limit and nothing to do: another one is decoded whole, as long as it fits. One that
--       was pushed out once is not (it would push out the next one, round and round): it comes again when it plays.
--       Over the limit: the ones not in use go back to what they have at rest, the longest unused first.
--       What is in use stays, whatever it costs
--   Load.bytes(L) -> n ; Load.clear(L)
-- A large element's decode waits where it stopped and goes on from there. After a trim it starts again from the first frame (each
-- frame is a change to the one before), in the time that is left; until it has passed the frames there are, these stay.
local Load = {}

Load.DEFAULT = {
	small = 2.4 * 1048576, -- raw bytes (~0.8 MB decoded): kept whole
	prefix = 45,           -- frames kept of a large one: 0.75 s to get ahead in
	lead = 60,             -- frames decoded past the one shown
	soon = 120,            -- frames of one that is about to start
	limit = 160 * 1048576, -- bytes: all of Roxas' fit (121 MB with their smoothing), so nothing of his is decoded twice. (64 before: round and round, 5 GB of garbage a fight)
	keep = 1,              -- s after its last use that one still counts as in use
}
-- 32-bit Garry's Mod (jit.arch "x86"): all of the game shares 2 to 4 GB of addresses, and Lua's garbage comes on top. 96 MB, as cl_fx.lua
-- gives all of Sora's forms, is the least that still holds nearly all of him. Measured offline, garbage of a first / a second fight:
-- 160 MB: 0.9 / 0.16 GB, 96: 0.9 / 0.25, 80: 1.7 / 1.2, 64: 1.8 / 1.5
Load.LIMIT_32 = 96 * 1048576
function Load.limit_for(arch) return (arch == "x64" or arch == "arm64") and Load.DEFAULT.limit or Load.LIMIT_32 end
local INF = math.huge
local RAW = 2.6 -- raw bytes for one decoded (DATA his pack: 2.9 in all, 2.2 to 4.5 for the large ones)

function Load.new(o)
	local L = { list = {}, by = {} }
	for k, v in pairs(Load.DEFAULT) do L[k] = o and o[k] or v end
	return L
end

function Load.add(L, name, at, told)
	if L.by[name] then return end
	local x = { name = name, at = at or 0, told = told, n = #L.list + 1 }
	L.list[x.n], L.by[name] = x, x
end

local function done(x) return x.e and #x.e.frames or 0 end
local function first(L, x) -- the frames it has at rest
	if x.told then return 0 end
	return x.small and INF or x.at + L.prefix
end
local function in_use(L, x, now) return x.used ~= nil and now - x.used <= L.keep end
-- how many frames it should have
local function goal(L, x)
	local g = x.fill and INF or math.max(first(L, x), x.want or 0)
	return x.count and math.min(g, x.count) or g
end
local function lacks(L, x)
	if x.e == false or x.whole then return false end
	if done(x) < goal(L, x) then return true end
	if x.job then return x.count ~= nil and done(x) >= x.count end -- (its last step: the pack's own checks)
	return not x.told -- a large one waits with its decode under way, so that it goes on at once when it starts
end

function Load.use(L, name, frame, now)
	local x = L.by[name]
	if not x then return end
	x.used, x.slack, x.want, x.fill = now, done(x) - frame, math.max(x.want or 0, math.floor(frame) + 1 + L.lead), nil
end

function Load.hint(L, name, now, due, all)
	local x = L.by[name]
	if not x then return end
	x.used, x.want = now, math.max(x.want or 0, all and INF or x.at + L.soon)
	x.slack, x.fill = math.max(0, done(x) - x.at) + due, nil
end

function Load.get(L, name) local x = L.by[name] return x and x.e end
function Load.err(L, name) local x = L.by[name] return x and x.err end
function Load.count(L, name) local x = L.by[name] return x and x.count end

function Load.busy(L)
	for _, x in ipairs(L.list) do if lacks(L, x) then return true end end
	return false
end
function Load.urgent(L)
	for _, x in ipairs(L.list) do if not x.fill and lacks(L, x) then return true end end
	return false
end

function Load.due(L)
	for _, x in ipairs(L.list) do if x.slack and lacks(L, x) then return true end end
	return false
end

-- the next one to work at: the least slack of those drawn or due, else the first of the others
local function pick(L)
	local best, slack
	for _, x in ipairs(L.list) do
		if lacks(L, x) then
			if x.slack then
				if not slack or x.slack < slack then best, slack = x, x.slack end
			elseif not best then
				best = x
			end
		end
	end
	return best
end

-- the frames decoded so far are the element's, once they are as many as before
local function take(x, E)
	if not E or #E.frames == 0 then return end
	x.count = E.count or x.count
	if #E.frames >= done(x) then x.e = E end
end

function Load.pump(L, load, raw, clock, budget)
	local out, t0 = {}, clock()
	while true do
		local x = pick(L)
		if not x then break end
		if x.small == nil then
			x.raw = raw(x.name)
			x.small = x.raw ~= nil and x.raw <= L.small
		end
		if not x.job then
			x.job = { co = coroutine.create(load) }
		end
		local job, had = x.job, done(x)
		L.over = function() -- this call's budget, also for a job begun earlier
			if clock() - t0 >= budget then return true end
			-- one that plays gives way after every frame (another may need its own sooner); all of them once they have enough
			local E = job.E
			local n = E and #E.frames or 0
			return n < (E and E.count or 0) and (x.slack ~= nil and n > had or n >= math.max(had, goal(L, x)))
		end
		local ok, e, err = coroutine.resume(job.co, x.name, function(E)
			if E and E ~= job.E then
				job.E = E
				E.flow = true -- (cl_fx.lua's smoothing waits for the whole of it)
				x.count = E.count or x.count
			end
			if L.over() then coroutine.yield() end
		end)
		if coroutine.status(job.co) == "dead" then
			x.job = nil
			if ok and e then
				e.flow = nil
				x.e, x.count, x.whole, x.fill, x.size = e, #e.frames, true, nil, e.bytes or 0
			else
				x.e, x.fill, x.err = false, nil, tostring((ok and err) or (not ok and e) or "?")
			end
			out[#out + 1] = x.name
		else
			take(x, job.E)
		end
		if x.slack then x.slack = x.slack + done(x) - had end
		if clock() - t0 >= budget then break end
	end
	return out
end

local KEYS = { "tk", "j1", "j2" }
local function size(E) -- what its frames hold: each string once, cl_fx.lua's smoothing (core/fxflow.lua) with them
	local n, seen = 0, {}
	local function add(s)
		if s and not seen[s] then seen[s], n = true, n + #s end
	end
	for _, f in ipairs(E.frames) do
		for _, b in ipairs(f.batches) do
			add(b.p) add(b.c)
			if b.tk then
				add(b.n1p) add(b.n1c) add(b.n2p) add(b.n2c)
				for _, k in ipairs(KEYS) do if type(b[k]) == "string" then add(b[k]) end end
			end
		end
	end
	return n
end

-- what a decode under way holds itself: the last frame as numbers (7 of 8 bytes a vertex) and a chunk of the pack
local function waiting(E)
	local n, f = 0, E.frames[#E.frames]
	for _, b in ipairs(f and f.batches or {}) do n = n + (b.n or 0) end
	return n * 56 + 262144
end

function Load.bytes(L)
	local n = 0
	for _, x in ipairs(L.list) do
		if x.e then n = n + (x.e.bytes or 0) end
		if x.job and x.job.E then n = n + (x.job.E ~= x.e and x.job.E.bytes or 0) + waiting(x.job.E) end
	end
	return n
end

-- everything has what it needs: the next one that is not whole, while there is room for it under the limit
local function fill(L)
	for _, x in ipairs(L.list) do if x.fill or lacks(L, x) then return end end
	local room = L.limit - Load.bytes(L)
	for _, x in ipairs(L.list) do
		if x.e ~= false and not x.whole and not x.out and x.raw and (x.size or x.raw / RAW) < room then
			x.fill = true
			return
		end
	end
end

function Load.trim(L, now)
	for _, x in ipairs(L.list) do
		if not in_use(L, x, now) then -- neither drawn nor due (any more)
			x.slack, x.want = nil, nil
			if x.told and x.job and not lacks(L, x) then x.job = nil end
		end
	end
	local over = Load.bytes(L) - L.limit
	if over <= 0 then return fill(L) end
	while over > 0 do
		local old
		for _, x in ipairs(L.list) do
			if x.e and done(x) > first(L, x) and not in_use(L, x, now) and (not old or (x.used or 0) < (old.used or 0)) then old = x end
		end
		if not old then return end
		local E, was = old.e, old.e.bytes or 0
		for i = #E.frames, first(L, old) + 1, -1 do E.frames[i] = nil end
		E.bytes, E.flow, old.whole, old.job = size(E), true, nil, nil
		old.fill, old.out = nil, true
		if #E.frames == 0 then old.e = nil end
		over = over - (was - E.bytes)
	end
end

function Load.clear(L) L.list, L.by = {}, {} end

return Load
