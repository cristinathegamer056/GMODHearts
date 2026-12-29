-- Where and when a boss is drawn (D-BOSS-25; boss clock job, 2026-12-21). Source draws an entity at CurTime() - cl_interp's 8 ticks: a
-- hit on him was seen 134 ms later, while everything about the player is drawn at once. So his places come over by themselves, one per
-- KH2 frame, and each client draws him from its own short history of them, as near to the newest as is smooth. Pure: no GMod globals.
-- Under GMod: include("kh2sora/core/bossclock.lua"); LuaJIT: require("kh2sora.core.bossclock").
--
-- On the wire (entities/kh2sora_boss.lua NetworkVars): PN = the newest KH2 frame's number, PT = the time base: frame n's server time is
-- PT + n / 60; a ring of KEEP frames, frame n in slot n % KEEP: PP<slot> = his place, PA<slot> = BossClock.pack(facing, warped, snapped).
-- (A boss's weapon, D-BOSS-55: with = it stands where its player is drawn, PP is (0, 0, 0) then; pitch in 1 / 4096 turns.)
-- A snapshot carries the slots that changed since the last one this client confirmed, so a lost one loses nothing, one who joins or sees
-- him again has the last KEEP frames at once, and a boss who stands still costs only PN.
--   BossClock.pack(yaw, warped, snapped[, with, pitch]) -> int;  unpack(int) -> the same   (yaw in 1 / 65536 turns)
-- An ordinary enemy far away may be sent less often (s.step; a boss never): place n's time is PT + n x step / 60 then, and PStep = step + 8 x first tells the
-- clients the step and the first n that has it (0 = every frame, all of them).
--   BossClock.due(s, now_) -> bool     once a KH2 frame, before put: is this one sent? s.step = 1 | 2 | 4 (nil: 1). now_ = send it whatever the step (a warp, a snap)
--   BossClock.pstep(s) -> int          PStep's value | nil: never had a step
--   BossClock.lag(step) -> s           so much later such an enemy is drawn (and its hits looked for), to have a place on either side
--   BossClock.sender() -> s { n, t0 };  put(s, t) -> n, slot   the next frame, at server time t (t0 moves only for a hitch)
-- The history (a client's, and the server's own for the hits):
--   BossClock.history() -> h   { { t, x, y, z, yaw, cp, cy } .. } oldest first, HOLD s of it
--   BossClock.add(h, t, x, y, z, yaw, cp, cy[, with, pitch]) -> the entry   cp / cy: he came to this place / facing in no time (a warp, a snap)
--   BossClock.take(h, n, t0, read[, step, first]) -> how many were new   read(slot) -> x, y, z, packed. More missing than the ring holds: starts again
--   BossClock.at(h, t) -> x, y, z, yaw, entry, pitch | nil   straight between two frames, as the whole frames' places between two ticks; held
--       up to a warp / snap; never past the newest, never before the oldest. entry = the newest one reached
--   BossClock.cut(h, t) -> the time of the newest warp / snap at or before t | 0
--   BossClock.snap(h, t) -> t on its own frame's time (a NetworkVar float is 32 bit: 2 ms off after 9 hours)
-- The clock:
--   BossClock.rate(cl_updaterate, sv_maxupdaterate's ConVar | nil, sv_minupdaterate's | nil) -> snapshots a second, as the server sends them
--   BossClock.interval(tick, rate) -> s   between two snapshots: 1 / rate on the server's next tick
--   BossClock.base(tick, rate, host) -> s   how far behind: the host (and singleplayer) gets every tick: one tick, never past the newest.
--       Another client: two snapshots, one to draw between and one that may be lost; at most MAX, whatever the settings say
--   BossClock.clock() -> c;  step(c, now, newest, base[, tick]) -> the drawn time, once per frame. newest = the newest frame's time | nil,
--       tick = another client (nil: the host, who never waits longer than base: a hitch, Esc or alt-tab is no bad line). c.base = base, or
--       the measured way between two snapshots when that is longer (the server may send fewer than asked for): the middle one of the last GAPS,
--       those as short as a drawn frame not counted (a slow PC). A line that brings the frames later than c.base twice within FORGET s
--       makes c.delay grow to the second latest of them, up to MAX, and come back after it; he is drawn at most a fifth slower / faster for
--       that, never backwards. One stall alone changes nothing: he stands, and goes on where he is then
--   BossClock.told(base, s) -> s   the delay a client says it has (s | nil), as far as the server believes it: base .. MAX
local BossClock = {}

local GFR = 60
BossClock.KEEP = 16 -- frames in the ring (0.27 s: three lost snapshots at 22 a second)
BossClock.HOLD = 1.2 -- s of history (an effect may ask where he stood up to 1 s ago; the server's rewind is at most sv_maxunlag 1 s)
BossClock.TRIM = 24 -- frames taken away at once (ours)
BossClock.MAX = 0.15 -- s: a line worse than this is not waited for (ours)
BossClock.GAP = 0.25 -- s without a new frame = paused or out of sight, not a bad line (as core/draworigin.lua)
BossClock.FORGET = 3 -- s: how long a late frame counts (ours)
BossClock.GAPS = 15 -- ways between two snapshots kept (ours)
BossClock.SPARE = 0.004 -- s more than what was late, once base is not enough (ours)
BossClock.UPDATERATE = 30 -- snapshots / s when cl_updaterate is unset (PUBLIC: GMod's default)
BossClock.NEAR = 0.004 -- s: a quarter of a frame: the same frame

function BossClock.pack(yaw, warped, snapped, with, pitch)
	return math.floor(yaw % 360 / 360 * 65536 + 0.5) % 65536 + (warped and 65536 or 0) + (snapped and 131072 or 0) + (with and 262144 or 0)
		+ math.floor((pitch or 0) % 360 / 360 * 4096 + 0.5) % 4096 * 524288
end
function BossClock.unpack(v)
	return v % 65536 / 65536 * 360, math.floor(v / 65536) % 2 == 1, math.floor(v / 131072) % 2 == 1, math.floor(v / 262144) % 2 == 1,
		(math.floor(v / 524288) % 4096 / 4096 * 360 + 180) % 360 - 180
end

function BossClock.sender() return { n = 0 } end
function BossClock.due(s, now_)
	local step, was = s.step or 1, s.was or 1
	if step <= 1 and was <= 1 then return true end
	s.since = (s.since or 0) + 1
	if now_ or step ~= was or s.since >= step then
		if step ~= was or s.since ~= step then s.fresh = true end -- (off the beat: a new count begins with it)
		s.since, s.was = 0, step
		return true
	end
	return false
end
function BossClock.pstep(s) return s.first and (s.step or 1) + 8 * s.first or nil end
function BossClock.lag(step) return (math.max(1, step or 1) - 1) / GFR end
function BossClock.put(s, t)
	s.n = s.n + 1
	if s.fresh then s.fresh, s.first = nil, s.n end
	local at = s.n * (s.step or 1) / GFR
	if not s.t0 or math.abs(s.t0 + at - t) > 1e-3 then s.t0 = t - at end
	return s.n, s.n % BossClock.KEEP
end

function BossClock.history() return {} end
function BossClock.add(h, t, x, y, z, yaw, cp, cy, with, pitch)
	while h[#h] and h[#h].t >= t - 1e-6 do h[#h] = nil end
	local e = { t = t, x = x, y = y, z = z, yaw = yaw, cp = cp, cy = cy, with = with or nil, pitch = pitch }
	h[#h + 1] = e
	-- what is older than HOLD is taken away TRIM at a time: one by one the whole list would move up every frame, for every enemy. Until then nobody finds it (oldest)
	if h[BossClock.TRIM + 1] and h[BossClock.TRIM].t < t - BossClock.HOLD then
		local n = #h
		for i = 1, n do h[i] = h[i + BossClock.TRIM] end
	end
	return e
end
local function oldest(h)
	local i, least = 1, h[#h].t - BossClock.HOLD
	while h[i].t < least do i = i + 1 end
	return i
end
function BossClock.take(h, n, t0, read, step, first)
	local last = h.n
	if n == last then return 0 end
	if not last or n < last or n - last > BossClock.KEEP then
		for i = #h, 1, -1 do h[i] = nil end
		last = math.max(0, n - BossClock.KEEP)
	end
	step = math.max(1, step or 1)
	if first and first > last + 1 then last = first - 1 end -- (those before it had another step: not to be told any more)
	for i = last + 1, n do
		local x, y, z, a = read(i % BossClock.KEEP)
		BossClock.add(h, t0 + i * step / GFR, x, y, z, BossClock.unpack(a))
	end
	h.n = n
	return n - last
end

local function reached(h, t)
	if not h[1] then return nil end
	for i = #h, 1, -1 do
		if h[i].t <= t then return h[i].t >= h[#h].t - BossClock.HOLD and i or nil end
	end
	return nil
end
function BossClock.at(h, t)
	if #h == 0 then return nil end
	local i = reached(h, t) or oldest(h)
	local a, b = h[i], h[i + 1]
	if not b or t <= a.t then return a.x, a.y, a.z, a.yaw, a, a.pitch end
	local k = (t - a.t) / (b.t - a.t)
	local x, y, z, yaw = a.x, a.y, a.z, a.yaw
	if not b.cp then x, y, z = x + (b.x - x) * k, y + (b.y - y) * k, z + (b.z - z) * k end
	if not b.cy then yaw = yaw + ((b.yaw - yaw + 180) % 360 - 180) * k end
	local p = a.pitch
	if p and b.pitch and not b.cy then p = p + (b.pitch - p) * k end
	return x, y, z, yaw, a, p
end
function BossClock.cut(h, t)
	for i = reached(h, t) or 0, h[1] and oldest(h) or 1, -1 do if h[i].cp or h[i].cy then return h[i].t end end
	return 0
end
function BossClock.snap(h, t)
	for i = reached(h, t + BossClock.NEAR) or 0, 1, -1 do
		if math.abs(h[i].t - t) <= BossClock.NEAR then return h[i].t end
		break
	end
	return t
end

function BossClock.rate(rate, cap, least)
	if not rate or rate <= 0 then rate = BossClock.UPDATERATE end
	cap, least = cap and cap:GetFloat() or 0, least and least:GetFloat() or 0
	rate = math.max(rate, least)
	return cap > 0 and math.min(rate, cap) or rate
end
function BossClock.interval(tick, rate)
	if not rate or rate <= 0 then rate = BossClock.UPDATERATE end
	return math.max(1, math.ceil(1 / rate / tick - 0.02)) * tick
end
function BossClock.base(tick, rate, host)
	if host then return tick end
	return math.min(2 * BossClock.interval(tick, rate), BossClock.MAX)
end
function BossClock.told(base, s) return math.max(base, math.min(s or 0, BossClock.MAX)) end

function BossClock.clock() return {} end
-- another client: what the newest arrival tells of the line. dt = since the last drawn frame
local function learn(c, now, newest, base, tick, dt)
	local g = newest - c.newest
	if g > 0 and g <= BossClock.GAP then
		-- (a frame longer than the way brings several snapshots at once: that says nothing about the way but that it is no longer)
		table.insert(c.gaps, g <= dt + tick and tick or g)
		if #c.gaps > BossClock.GAPS then table.remove(c.gaps, 1) end
		local s = { unpack(c.gaps) }
		table.sort(s)
		c.way = math.max(1, math.floor(s[math.ceil(#s / 2)] / tick + 0.5)) * tick
	end
	if c.age > c.base + 1e-6 and c.age <= BossClock.GAP then c.late[#c.late + 1] = { t = now, age = c.age } end
end
function BossClock.step(c, now, newest, base, tick)
	if not c.now or now < c.now - 0.1 or now > c.now + 1 then
		c.now, c.delay, c.r, c.base, c.age, c.newest, c.gaps, c.late, c.way = now, base, now - base, base, 0, nil, {}, {}, nil
	end
	local dt = math.max(0, now - c.now)
	c.now = math.max(c.now, now)
	local want = base
	if tick then
		if newest and c.newest and newest ~= c.newest then learn(c, now, newest, base, tick, dt) end
		if c.way and #c.gaps >= BossClock.GAPS / 3 then want = math.max(base, math.min(2 * c.way, BossClock.MAX)) end
		c.base = want
		while c.late[1] and c.late[1].t < now - BossClock.FORGET do table.remove(c.late, 1) end
		local a, b = 0, 0 -- the latest, the second latest
		for _, l in ipairs(c.late) do if l.age > a then a, b = l.age, a elseif l.age > b then b = l.age end end
		if b > want then want = math.min(b + BossClock.SPARE, BossClock.MAX) end
	end
	c.newest, c.age = newest, newest and now - newest or 0
	local m = tick and dt * 0.2 or math.huge
	c.delay = c.delay + math.max(-m, math.min(m, want - c.delay))
	c.r = math.max(c.r, now - c.delay)
	return c.r
end

return BossClock
