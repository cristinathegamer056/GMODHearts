-- Twilight Town of many areas: in which one something is, which pictures a PC holds, the way through a door that KH2 leads through with a fade
-- (doors draft 2026-12-24, "Rules for all ways", "Loading"). Pure: no GMod globals (tests/test_townload.lua). The glue: sv_townload.lua, cl_townload.lua and
-- a few lines in the town's other files, all asleep while one area stands. Lengths in GMod units, places on the map; an area's own axes only where said.
--   Load.world(rows, own) -> w       rows = { { n = row of Town.AREAS, key, nums = { KH2's numbers of it }, part (Town.AREAS), at = where its middle stands, lo, hi = its box, t = its ground's table (entries,
--                               exits, attack, camera) | nil: not on this PC }, .. }. w[n] = the row, w.list, w.keys = { [key of a table that is here] = true }
--                               own = Town.DOORS: they are among a row's doors, press = the word on them
--   Load.link(w, a, b, beyond, inside)     one walks from a to b (a passage: core/townpass.lua): no fade there. beyond(x, y, z): on b's side of its middle; inside(x, y, z): in the
--                               passage, where both are seen
--   Load.where(w, x, y, z, was) -> n | nil           the box it is in (the nearest one). In two boxes: the passage's middle decides, else was
--   Load.unseen(w, shown, x, y, z) -> bool           it belongs to an area that is not drawn
--   Load.door(w, n, x, y, z, press) -> door | nil           feet in KH2's box of an open way out of n: { to, at = the place one arrives at, yaw, x, y, z = the box's middle }. press = true: one of
--                               ours that a button opens, else never one of those
--   Load.shut(w, n, body) -> { faces }, { faces }    the closing walls (kind x; a way without one: its box's middle): of ways closed for all | closed for him: the area stands, his PC has not its ground
--   Load.touches(p, x, y, z, x2, y2, z2) -> bool     does that way touch the area p (ground, attack and camera walls)
--   Load.new() -> st ; Load.hold(st, w, cam, x, y, z, now, also) -> order, gone      which pictures: the camera's area first, also (where the server sends him), neighbours
--                               from NEAR before the door on (one behind a passage from EARLY on); gone = to be dropped: DROP s two or more doors away. Both lists are filled again each time
--   Load.view(st, n, ready, jumped, now) -> shown, dark, late      the area to draw while n (the camera's) is built. Flying: the old one so long; jumped: dark. After MOST: n in plain colours (late)
--   Load.go(door, now) -> g ; Load.step(g, now, ready) -> "move" | "in" | "end" | nil     the server's side of a way through a door: OUT s darker, moved, dark until ready (MOST at most:
--                               g.late), IN s back
--   Load.veil(a, dark, jumped, dt) -> 0 .. 1          how dark a player's screen is, a picture later
--   Load.call(f, key | nil, now) ; Load.fade(f, now, key, how, here) -> dark, atOnce, late     the dark over a picture that is built anew (another day of the Sandlot; the first one after
--                               joining). f = {} at first. call: the server will put up the ground key in Load.LEAD s | nil: it will not. fade, each picture: key = the ground that stands
--                               (nil: none for a moment), how = "there": its picture stands (plain colours too) | "comes" | nil: none will come ; here = false: the call is not about what
--                               he sees. late: MOST s of dark are over, show plain colours
--   Load.words(at, lo, hi) -> "x y z x y z" ; Load.box(words) -> lo, hi | nil         an area's box for all clients: the friend in an area whose ground one has not
local Load = {}

Load.NEAR, Load.DROP, Load.MOST = 1000, 30, 3 -- u, s, s (the draft's)
Load.OUT, Load.IN = 0.5, 0.5 -- s. GUESS: how long KH2's own picture takes is not read
Load.HERE = 254 -- "area" of a fade that ends on the same map, where he is: out of a boss fight (sv_bossleave.lua). Town.AREAS will not have so many, 255 is the hidden arena
Load.LEAD = Load.OUT + 0.1 -- s from the server's word to another day's ground: dark on every screen by then, and a little for the way there (ours)
Load.JUMP = 500 -- u between two pictures: nobody runs so far, he was put there (ours)
Load.EARLY = 1500 -- u: a passage's other area is drawn from NEAR on, so it has to be built before (ours)
local SLACK = 8 -- u under a door's box: feet on uneven ground, the map's plain floor (ours)
local huge, max, min = math.huge, math.max, math.min

-- ---------------------------------------------------------------- the areas and their doors
local function hops(w)
	local out = {}
	for _, p in ipairs(w.list) do
		local far, queue, i = {}, { p.n }, 1
		for _, q in ipairs(w.list) do far[q.n] = huge end
		far[p.n] = 0
		while queue[i] do
			local n = queue[i]
			for _, e in ipairs(w.ways) do
				local m = e[1] == n and e[2] or e[2] == n and e[1]
				if m and far[m] == huge then
					far[m] = far[n] + 1
					queue[#queue + 1] = m
				end
			end
			i = i + 1
		end
		out[p.n] = far
	end
	w.hops = out
end

local function reach(p) -- the box of all its walls
	local a, b = { p.lo[1], p.lo[2], p.lo[3] }, { p.hi[1], p.hi[2], p.hi[3] }
	for _, set in ipairs({ "attack", "camera" }) do
		for _, f in ipairs(p.t and p.t[set] or {}) do
			for k = 2, #f do -- (one value ahead of the corners in both)
				local i = (k - 2) % 3 + 1
				local v = f[k] + p.at[i]
				a[i], b[i] = min(a[i], v), max(b[i], v)
			end
		end
	end
	p.rlo, p.rhi = a, b
end

-- one arrives by the entry the exit names (DATA .ard), on KH2's own Sora's place: the first of its number, the party's come after it. A table that names none (a build of before
-- 2026-12-25), or one that is not there: by the entry beside the way back, of two doors between the same two areas the first with the first
local function arrival(from, to, nth, door)
	local t = to.t
	if not t or not t.entries[1] then return nil end
	for _, e in ipairs(door and t.entries or {}) do
		if e[1] == door then return { to.at[1] + e[2], to.at[2] + e[3], to.at[3] + e[4] }, e[5] end
	end
	local back, seen = nil, 0
	for _, e in ipairs(t.exits or {}) do
		for _, num in ipairs(from.nums) do
			if e[1] == num then
				seen = seen + 1
				if seen <= nth then back = e end
			end
		end
	end
	local best, far = t.entries[1], huge
	for _, e in ipairs(back and t.entries or {}) do
		local d = (e[2] - back[2]) ^ 2 + (e[3] - back[3]) ^ 2 + (e[4] - back[4]) ^ 2
		if d < far then best, far = e, d end
	end
	return { to.at[1] + best[2], to.at[2] + best[3], to.at[3] + best[4] }, best[5]
end

local function sides(from, to, x, y, z, yaw, wide, deep, high)
	yaw = math.rad(yaw)
	return { from = from.n, to = to.n, x = from.at[1] + x, y = from.at[2] + y, z = from.at[3] + z, nx = -math.sin(yaw), ny = math.cos(yaw), wide = wide, deep = deep, high = high }
end

function Load.world(rows, own)
	local w, by = { list = {}, keys = {}, ways = {}, links = {} }, {}
	for i, r in ipairs(rows) do
		local p = {}
		for k, v in pairs(r) do p[k] = v end
		p.doors = {}
		w.list[i], w[p.n] = p, p
		if p.t then w.keys[p.key] = true end
		for _, num in ipairs(p.nums) do by[num] = p end
		reach(p)
	end
	table.sort(w.list, function(a, b) return a.n < b.n end)
	for _, p in ipairs(w.list) do
		local nth = {}
		for _, e in ipairs(p.t and p.t.exits or {}) do
			local to = by[e[1]]
			if to and to ~= p and to.part == p.part then
				nth[to.n] = (nth[to.n] or 0) + 1
				local d = sides(p, to, unpack(e, 2, 8))
				d.at, d.yaw = arrival(p, to, nth[to.n], e[9])
				p.doors[#p.doors + 1] = d
				w.ways[#w.ways + 1] = { p.n, to.n }
			end
		end
	end
	for _, o in ipairs(own or {}) do
		local p, to = by[o.from], by[o.to]
		if p and to then
			local d = sides(p, to, unpack(o.box))
			d.press, d.at, d.yaw = o.text, { to.at[1] + o.come[1], to.at[2] + o.come[2], to.at[3] + o.come[3] }, o.come[4]
			p.doors[#p.doors + 1] = d
			w.ways[#w.ways + 1] = { p.n, to.n }
		end
	end
	hops(w)
	return w
end

function Load.link(w, a, b, beyond, inside)
	w.links[#w.links + 1] = { a = a, b = b, beyond = beyond, inside = inside }
	w.ways[#w.ways + 1] = { a, b }
	for _, p in ipairs({ w[a], w[b] }) do
		for _, d in ipairs(p.doors) do if d.to == a or d.to == b then d.walk = true end end
	end
	hops(w)
end

-- ---------------------------------------------------------------- where
local function off(p, x, y, z) -- u squared to its box
	local lo, hi = p.lo, p.hi
	local a, b, c = max(lo[1] - x, 0, x - hi[1]), max(lo[2] - y, 0, y - hi[2]), max(lo[3] - z, 0, z - hi[3])
	return a * a + b * b + c * c
end
local function between(w, a, b)
	for i = 1, #w.links do
		local l = w.links[i]
		if l.a == a and l.b == b or l.a == b and l.b == a then return l end
	end
	return nil
end

function Load.where(w, x, y, z, was)
	local best, near = nil, huge
	for i = 1, #w.list do
		local p = w.list[i]
		local d = off(p, x, y, z)
		if d < near then
			best, near = p, d
		elseif d == near and best then
			local l = between(w, best.n, p.n)
			if l then best = w[l.beyond(x, y, z) and l.b or l.a] elseif p.n == was then best = p end
		end
	end
	return best and best.n
end

function Load.unseen(w, shown, x, y, z)
	local n = Load.where(w, x, y, z, shown)
	if n == shown or n == nil then return false end
	local l = between(w, n, shown)
	return not (l and l.inside(x, y, z))
end

local function within(d, x, y, z, more)
	local px, py, pz = x - d.x, y - d.y, z - d.z
	return math.abs(px * d.nx + py * d.ny) <= d.deep + more and math.abs(py * d.nx - px * d.ny) <= d.wide + more and pz >= -d.high - SLACK - more and pz <= d.high + more
end
function Load.door(w, n, x, y, z, press)
	local p = w[n]
	for i = 1, p and #p.doors or 0 do
		local d = p.doors[i]
		if not d.walk and (d.press ~= nil) == (press == true) and within(d, x, y, z, 0) then return d end
	end
	return nil
end

local BESIDE = 24 -- u: a closing wall stands in its box, or this near to it (ours)
local function box(e, at) -- of an exit; at: where its area stands
	local yaw = math.rad(e[5])
	return { x = at[1] + e[2], y = at[2] + e[3], z = at[3] + e[4], nx = -math.sin(yaw), ny = math.cos(yaw), wide = e[6], deep = e[7], high = e[8] }
end
local function closes(f, d, at)
	local c, x, y, lo, hi = (#f - 1) / 3, 0, 0, huge, -huge
	for i = 2, #f, 3 do x, y, lo, hi = x + f[i] / c, y + f[i + 1] / c, min(lo, f[i + 2]), max(hi, f[i + 2]) end
	local z = max(lo + at[3], min(hi + at[3], d.z)) -- (KH2's go up far over the door: where it is nearest to the door's middle)
	return within(d, x + at[1], y + at[2], z, BESIDE)
end
function Load.shut(w, n, body)
	local shut, his, p = {}, {}, w[n]
	for _, f in ipairs(body) do
		if f[1] == "x" then
			local open
			for _, d in ipairs(p and p.doors or {}) do if closes(f, d, p.at) then open = d end end
			if not open then shut[#shut + 1] = f elseif not w[open.to].t then his[#his + 1] = f end
		end
	end
	-- a way out without a closing wall (DATA: the trains, the station's front): its box's middle, for the line that says why
	local done = {}
	for _, e in ipairs(p and p.t and p.t.exits or {}) do
		local d, own, to = box(e, { 0, 0, 0 }), false, nil
		for _, f in ipairs(body) do own = own or f[1] == "x" and closes(f, d, { 0, 0, 0 }) end
		for _, o in ipairs(p.doors) do if o.x == p.at[1] + d.x and o.y == p.at[2] + d.y and o.z == p.at[3] + d.z then to = o end end
		local id = table.concat(e, " ", 2, 4)
		if not own and not done[id] and not (to and w[to.to].t) then
			done[id] = true
			local x, y, lo, hi = d.ny * d.wide, -d.nx * d.wide, d.z - d.high, d.z + d.high
			local list = to and his or shut
			list[#list + 1] = { "x", d.x - x, d.y - y, lo, d.x + x, d.y + y, lo, d.x + x, d.y + y, hi, d.x - x, d.y - y, hi }
		end
	end
	return shut, his
end

function Load.touches(p, x, y, z, x2, y2, z2)
	local lo, hi, from, to = p.rlo, p.rhi, 0, 1
	for i = 1, 3 do
		local a, b = i == 1 and x or i == 2 and y or z, i == 1 and x2 or i == 2 and y2 or z2
		local d = b - a
		if d == 0 then
			if a < lo[i] or a > hi[i] then return false end
		else
			local s, e = (lo[i] - a) / d, (hi[i] - a) / d
			if s > e then s, e = e, s end
			from, to = max(from, s), min(to, e)
			if from > to then return false end
		end
	end
	return true
end

-- ---------------------------------------------------------------- a PC's pictures
function Load.new() return { held = {}, far = {}, order = {}, gone = {}, gap = {}, near = {} } end

function Load.hold(st, w, cam, x, y, z, now, also)
	local held, far, order, gone, gap, near = st.held, st.far, st.order, st.gone, st.gap, st.near
	for i = #order, 1, -1 do order[i] = nil end
	for i = #gone, 1, -1 do gone[i] = nil end
	for i = #near, 1, -1 do near[i] = nil end
	local here = w[cam]
	if here and here.t then held[cam], order[1] = true, cam end
	if also and also ~= cam and w[also] and w[also].t then held[also], order[#order + 1] = true, also end
	for i = 1, here and #here.doors or 0 do
		local d = here.doors[i]
		local r = math.sqrt((x - d.x) ^ 2 + (y - d.y) ^ 2 + (z - d.z) ^ 2)
		if r <= (d.walk and Load.EARLY or Load.NEAR) and w[d.to].t and d.to ~= also then
			local old = #near + 1 -- (two doors to the same area: the nearer one)
			for k = 1, #near do if near[k] == d.to then old = k end end
			if old > #near or r < gap[d.to] then
				for k = old, #near do near[k] = near[k + 1] end
				local k = 1
				while near[k] and gap[near[k]] <= r do k = k + 1 end
				for j = #near, k, -1 do near[j + 1] = near[j] end
				near[k], gap[d.to] = d.to, r
			end
			held[d.to] = true
		end
	end
	for i = 1, #near do order[#order + 1] = near[i] end
	for i = 1, #w.list do
		local n = w.list[i].n
		if held[n] then
			local listed = false
			for k = 1, #order do listed = listed or order[k] == n end
			if listed or w.hops[cam] and w.hops[cam][n] < 2 then
				far[n] = nil
			else
				far[n] = far[n] or now
			end
			if far[n] and now - far[n] >= Load.DROP then
				held[n], far[n] = nil, nil
				gone[#gone + 1] = n
			elseif not listed then
				order[#order + 1] = n
			end
		end
	end
	return order, gone
end

function Load.view(st, n, ready, jumped, now)
	if ready or not st.shown then
		st.shown, st.wait = n, nil
		return n, false, false
	end
	if st.shown == n then return n, false, st.wait == n end
	if st.wait ~= n then st.wait, st.since, st.dark = n, now, jumped end
	if now - st.since >= Load.MOST then
		st.shown = n
		return n, false, true
	end
	return st.shown, st.dark, false
end

-- ---------------------------------------------------------------- KH2's fade
function Load.go(door, now) return { door = door, at = "out", t = now, late = false } end
function Load.step(g, now, ready)
	if g.at == "out" and now - g.t >= Load.OUT then
		g.at, g.t = "dark", now
		return "move"
	elseif g.at == "dark" and (ready or now - g.t >= Load.MOST) then
		g.at, g.t, g.late, g.wait = "in", now, not ready, now - g.t
		return "in"
	elseif g.at == "in" and now - g.t >= Load.IN then
		g.at = "over"
		return "end"
	end
	return nil
end

function Load.veil(a, dark, jumped, dt)
	if dark then return jumped and 1 or min(1, a + dt / Load.OUT) end
	return max(0, a - dt / Load.IN)
end

-- the ground changes for all at once, each PC builds its picture for itself. Dark by the server's word while the old picture stands ; the picture gone without a word: dark at once
function Load.call(f, key, now)
	f.to = key
	if key then f.t = now + Load.OUT end -- (all dark: from here on MOST counts, for each change anew)
end
function Load.fade(f, now, key, how, here)
	if f.to and (key == f.to or now - f.t >= Load.MOST) then f.to = nil end -- (it stands | it never came)
	local gap = how == "comes"
	if gap and f.gap ~= key and not f.dark then f.t = now end
	f.gap = gap and key or nil
	local late = gap and now - f.t >= Load.MOST
	local wait = f.to ~= nil and here ~= false and (how ~= nil or key == nil and f.dark == true) -- (who sees no picture has none to lose)
	f.dark, f.late = gap and not late or wait, late
	return f.dark, gap and not late, late
end

-- ---------------------------------------------------------------- from the server to the clients
function Load.words(at, lo, hi)
	local out = {}
	for i = 1, 3 do out[i], out[i + 3] = math.floor(at[i] + lo[i]), math.ceil(at[i] + hi[i]) end
	return ("%d %d %d %d %d %d"):format(unpack(out))
end
function Load.box(words)
	local v = {}
	for s in tostring(words):gmatch("%S+") do v[#v + 1] = tonumber(s) or "?" end
	if #v ~= 6 then return nil end
	for _, x in ipairs(v) do if type(x) ~= "number" or x ~= x or math.abs(x) > 65536 then return nil end end
	return { v[1], v[2], v[3] }, { v[4], v[5], v[6] }
end

return Load
