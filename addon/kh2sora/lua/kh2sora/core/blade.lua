-- The Keyblade's hit volume (phase 3 task 5): hit windows, the blade segment, KH2's swept spheres, one hit per window. Pure,
-- no GMod globals. Under GMod: local Blade = include("kh2sora/core/blade.lua").
-- Ref = Dusklight Hearts KH2 notes 7.1 / 29. Port of kh2hitbox.cpp (kh2_sweep, along, to_world, gate).
-- Units KH cm, GFR; yaw = atan2(x, z) as core/loco.lua. Data = gen/blade.lua: name -> { win = {{start, stop, atkp, group,
-- power}...}, seg = { [gfr] = {gx, gy, gz, tx, ty, tz} } } in Sora's frame (+x left, +y up, +z forward). Vectors are {x, y, z}.
--   Blade.set_data(d)
--   Blade.lay(d, lines) -> n   before set_data: the hit lines that follow KH2's own poses over the plain ones (sv_combat.lua, D-HIT-1)
--   Blade.window(name, f) -> win | nil     win = {start, stop, atkp, group, power, index, over, twin, lead}; start <= f < over. twin: Rehit.twins
--       lead = the index of the window whose hit group this one goes on with (KH2 range trigger 33 [atkp, group, n], n above 0 = w[6]; EXE)
--       EXE (every motion range: start <= f < end; -1 = to the motion's end), EXE: the attack dies on
--       the first tick its range is off, so the mset's end GFR itself hits nothing. over = stop; a window baked up to the
--       motion's last GFR (the bake writes an open end, -1, as the motion's length) keeps that GFR: over = stop + 1.
--   Blade.seg(name, f) -> grip, tip | nil  linear between the two baked GFR, clamped to the table
--   Blade.spheres(grip, tip, group, scale) -> { {c, r} } | nil   Params: group 1 / 2 / 6 only (3 / 4 / 5 from sph; Ref: W_EX010.mdlx type-6 rows; group 6
--       = row 15, aircombo2 task 4); centres at
--       -d along grip -> tip (Params bladeG<n>D are negative: -x of the weapon bone runs along the blade)
--   Blade.sweep(cur, prev, r) -> { centre }   EXE: from cur toward prev every r while the distance left > sweepK x r
--   Blade.step(name, f0, f1, pos, yaw, scale, g6) -> { {c, r, win, g} }   world spheres of every GFR f0+1..f1 inside a window
--       (one Loco step = 2 GFR), in ascending g (g = the GFR the sphere belongs to; aircombo2 task 4: core/rehit.lua's timer
--       runs in it). A window of group 6 gives no spheres unless g6 (kh2sora_feature_airfinish 1; 0 = main: no group-6
--       sphere). A sphere is swept back toward the same sphere one GFR earlier when that GFR is in the same window
--       (KH2: none on an attack's first frame). The blade is placed at pos / yaw for both GFR (root motion inside one
--       step is not applied: GUESS-light, at most one step of root).
--       scale (weapons plan task 8, G6, GUESS): every sphere centre's distance from the grip along the blade times scale
--       (another melee weapon on the Keyblade's blade line, shorter or longer); radii unchanged. nil / 1 = the Keyblade.
--   Blade.world_point(l, pos, yaw) -> {x, y, z}   a Sora-frame point (seg's grip / tip) at pos / yaw, KH cm (fx plan task 6)
--   Blade.sphere_box(c, r, mins, maxs, h) -> bool   sphere vs AABB (KH2's shape tests are static spheres, EXE); h (GMod axes,
--     z up) = an upright ellipsoid, half height h (collision shape 0: EXE)
--   Blade.box_nearest(c, mins, maxs) -> {x,y,z}   the point of the AABB nearest c (c itself when inside); the hit
--     spark's contact point (GUESS: KH2 places it from its own attack-shape contact, EXE not traced)
--   Blade.hits_new() -> h; h:first(ent_id, swing, win_index) -> true once per (entity, swing, window)
-- Drive Forms (drive task 6): a form's blades. Blade.set_data(d, key) keeps a data set per key (nil = base Sora's
--   gen/blade.lua; "valor_r" / "valor_l" = gen/valor_blade.lua r / l, DATA forms/valor_hits_r.bin / _l.bin).
--   Blade.window(name, f, key) / Blade.seg(name, f, key) read that set (nil = base). An unknown key = no data (no spheres).
--   Blade.step(name, f0, f1, pos, yaw, scale, g6, hand): hand = { key = data key | nil, sph = sphere rows | nil } (nil =
--     base blade, Params spheres: main). Every sphere carries hand = hand.key.
--   Blade.spheres(grip, tip, group, scale, sph): sph = gen/kbreach.lua rows of one Keyblade set ({ [group] = {{d, r}...} },
--     file order, not sorted; DATA obj/W_EX010_<set>.mdlx type-6 rows): the group's rows replace the Params radii /
--     offsets; nil, or a group the rows lack = Params (1 / 2 / 6; any other group: nil).
--   Blade.fit_hands(r, l, reach, set, main)   the reach of a form's two hands: r.sph = reach[main], l.sph = reach[set] (reach =
--     gen/kbreach.lua; a set it lacks = the Kingdom Key's, no table = nil = Params). main nil = "00"; keyblades task 7 gives the
--     held Keyblade. l nil = a one-blade form
--   abilities_a task 4 (kh2sora_feature_abilities_a = ga): Blade.step(..., hand, ga): ga true = the window of a GFR is
--     the first holding it with Power > 0 (Blade.window_hit(name, f, key)) and group 5 gives spheres (Params bladeG5D /
--     bladeG5R: two spheres, R per sphere; DATA W_EX010.mdlx); ga falsy = exactly main (the first window wins even with
--     Power 0, group 5 gives none for base Sora). Blade.deflect(name, f, atkp, key) -> { win, ... } | nil: every window holding f with
--     Power 0 whose atkp[win.atkp].type == 2 (DATA 00battle atkp 161 / 162: Type 2, Power 0; research R4).
--   abila review I1 (form blades, conductor project decision: the form's own data everywhere): group 5 gives spheres for base Sora with
--     ga (hand nil or without a key: Params bladeG5 or the held Keyblade's rows, DATA W_EX010), or for a hand whose own rows (hand.sph) hold group 5, ga or not (Master a332); a build
--     whose gen/kbreach.lua lacks group 5 gives none (D-GA-9). ga opens group 6 for base Sora only (Flash Step 1897); a hand's
--     group 6 follows g6 (kh2sora_feature_airfinish) as on main. Power-0 windows never hit with ga, hands included (Valor
--     a304 40..65 / a332 29..46 atkp 162 deflect instead).
--   Blade.deflect_hands(name, f, atkp, hands) -> { win, ... } | nil: Blade.deflect over each hand's key in order (hands nil = base
--     Sora's rows): a form reads only its own rows.
--   Blade.ga_latch(L, swing, started, on) -> L, on_for_this_swing: ga latched at the swing's start (the feature flipped
--     mid-swing keeps the swing's start value: no Power-0 161 / 162 row turns into a hit); L is reused (one table per
--     player); a swing with no latch (joined mid-swing) gets the live value.
--   Blade.hand_wi(win_index, hand) -> the window index for one-hit / rehit keys: + 100 for a left hand (key ending "_l"),
--     so the two blades keep separate entries without changing Rehit.key (R11); base / right = the index itself.
-- Body hit windows (master task 6): a window with a field r (gen blade tables of forms with FORMS body_win: an attack sphere of
--   the BODY, DATA P_EX100_TRIF.mdlx collision row 17: group 3, bone 67, r 400 cm, for D334) gives one sphere per GFR at the
--   segment's grip (the bake writes the bone point as both ends), radius r KH cm; no Keyblade scale, no Keyblade rows
--   (sph). Its spheres carry body = true. With fields h and up too (limit: Zantetsuken a304, DATA P_EX100_KH1F.mdlx group 20: r 750,
--   h 300, 250 up) it is an upright ellipsoid over his root. GUESS: the touch test is the Keyblade spheres' own (KH2's body shape test is not
--   traced: our notes).
local Params, Rehit
if include then
	Params = include("kh2sora/core/params.lua")
	Rehit = include("kh2sora/core/rehit.lua")
else
	Params = require("kh2sora.core.params")
	Rehit = require("kh2sora.core.rehit")
end

local sin, cos, sqrt, floor = math.sin, math.cos, math.sqrt, math.floor

local Blade = {}

local data = {}
local last = {} -- name -> highest baked GFR
local sets = {} -- key -> { data = ..., last = ... } (drive task 6: the form's hands)
local NONE = { data = {}, last = {} }

local function P(k)
	return Params[k].value
end

local function build(d)
	local lst = {}
	for name, e in pairs(d) do
		local m = -1
		for f in pairs(e.seg or {}) do
			if f > m then m = f end
		end
		lst[name] = m
		local twins = Rehit.twins(e.win or {})
		local lead
		for i, w in ipairs(e.win or {}) do
			if not (w[6] and w[6] > 0) then lead = i end
			if not w.index then
				w.lead = lead ~= i and lead or nil
				w.twin = twins[i]
				w.start, w.stop, w.atkp, w.group, w.power, w.index = w[1], w[2], w[3], w[4], w[5], i
				w.over = (m >= 0 and w.stop >= m) and w.stop + 1 or w.stop
			end
		end
	end
	return lst
end

function Blade.set_data(d, key)
	if key ~= nil then
		sets[key] = d and { data = d, last = build(d) } or nil
		return
	end
	data = d or {}
	last = build(data)
end

-- the data / last tables of a key (nil = base)
local function set_of(key)
	if key == nil then
		return data, last
	end
	local st = sets[key] or NONE
	return st.data, st.last
end

-- Ours (the user's wish, D-GC-11): a spin hit of Retaliating Slash that found nobody (a boss whose script had him out of reach just then) is made up for.
-- Blade.make_up(d, stop), before set_data: the spin's window stays open to `stop`; it must end before the slam's starts, or Rehit.twins makes the
-- slam land twice. Blade.make_up_slam(name, ks): from there to the slam the blade is behind his back, so the slam's spheres in ks (Blade.step) count
-- for the spin too: the same spheres once more with its window. Never more hits: atkp 1582 lands twice at most, 10 GFR apart (core/rehit.lua)
function Blade.make_up(d, stop)
	for _, w in ipairs(d and d.a321 and d.a321.win or {}) do
		if w[3] == 1582 and w[2] < stop then w[2] = stop end
	end
end
function Blade.make_up_slam(name, ks)
	local w = name == "a321" and Blade.window(name, 2) or nil
	if not w or w.atkp ~= 1582 then return ks end
	for i = 1, #ks do
		local s = ks[i]
		if s.win.atkp == 1583 then
			local c = {}
			for k, v in pairs(s) do c[k] = v end
			c.win = w
			ks[#ks + 1] = c
		end
	end
	return ks
end

-- lines = gen/hitlines.lua's rows of one hand: motion -> gfr -> {grip, tip}; a motion or GFR d lacks is left out
function Blade.lay(d, lines)
	local n = 0
	for name, rows in pairs(d and lines or {}) do
		local seg = d[name] and d[name].seg
		for g, l in pairs(seg and rows or {}) do
			if seg[g] then seg[g], n = l, n + 1 end
		end
	end
	return n
end

function Blade.hand_wi(wi, hand)
	if hand and type(hand.key) == "string" and hand.key:sub(-2) == "_l" then
		return wi + 100
	end
	return wi
end

function Blade.window(name, f, key)
	local e = set_of(key)[name]
	if not e or not e.win then return nil end
	for _, w in ipairs(e.win) do
		if f >= w.start and f < w.over then return w end
	end
	return nil
end

function Blade.seg(name, f, key)
	local dat, lst = set_of(key)
	local e = dat[name]
	if not e or not e.seg or lst[name] < 0 then return nil end
	if f < 0 then f = 0 end
	if f > lst[name] then f = lst[name] end
	local i = floor(f)
	local a = e.seg[i]
	local b = e.seg[i + 1] or a
	a = a or b
	if not a then return nil end
	local t = f - i
	local function lerp(k) return a[k] + (b[k] - a[k]) * t end
	return { x = lerp(1), y = lerp(2), z = lerp(3) }, { x = lerp(4), y = lerp(5), z = lerp(6) }
end

function Blade.fit_hands(r, l, reach, set, main)
	local kk = reach and reach["00"] or nil
	r.sph = reach and reach[main or "00"] or kk
	if l then l.sph = reach and reach[set] or kk end
end

function Blade.spheres(grip, tip, group, scale, sph)
	local rows = sph and sph[group]
	local r, d
	if rows then
		d = {}
		for i, row in ipairs(rows) do d[i] = row[1] end
	else
		r, d = Params["bladeG" .. tostring(group) .. "R"], Params["bladeG" .. tostring(group) .. "D"]
		if not r or not d then return nil end
		r, d = r.value, d.value
	end
	scale = scale or 1
	local vx, vy, vz = tip.x - grip.x, tip.y - grip.y, tip.z - grip.z
	local l = sqrt(vx * vx + vy * vy + vz * vz)
	local out = {}
	local rlist = (not rows and type(r) == "table") and r or nil -- abilities_a task 4: per-sphere radii (group 5)
	for i, di in ipairs(d) do
		if rows then r = rows[i][2] elseif rlist then r = rlist[i] end
		local c
		if l < 1e-4 then
			c = { x = grip.x, y = grip.y, z = grip.z }
		else
			local k = -di * scale / l
			c = { x = grip.x + vx * k, y = grip.y + vy * k, z = grip.z + vz * k }
		end
		out[i] = { c = c, r = r }
	end
	return out
end

function Blade.sweep(cur, prev, r)
	local out = {}
	if r <= 0 then return out end
	local dx, dy, dz = prev.x - cur.x, prev.y - cur.y, prev.z - cur.z
	local left = sqrt(dx * dx + dy * dy + dz * dz)
	if left < 1e-6 then return out end
	local k = r / left
	dx, dy, dz = dx * k, dy * k, dz * k
	local x, y, z = cur.x, cur.y, cur.z
	local lim = P("sweepK") * r
	while left > lim and #out < 32 do -- KH2 keeps up to 32 per shape (GUESS: the cap is not sourced from the exe here)
		x, y, z = x + dx, y + dy, z + dz
		out[#out + 1] = { x = x, y = y, z = z }
		left = left - r
	end
	return out
end

-- Sora's frame -> world at pos, yaw: forward (0, 0, 1) -> (sin yaw, 0, cos yaw), left (1, 0, 0) -> (-cos yaw, 0, sin yaw):
-- the world's +x is the yaw + pi/2 direction, his RIGHT (core/movemath.lua). (It mapped left onto (cos, -sin), his right:
-- the hit sweep was mirrored across his facing; review-spin out-of-scope, landing / blade side check.)
local function to_world(l, pos, yaw)
	local s, c = sin(yaw), cos(yaw)
	return { x = -c * l.x + s * l.z + pos.x, y = l.y + pos.y, z = s * l.x + c * l.z + pos.z }
end

-- fx plan task 6: a point of Sora's frame (grip / tip of Blade.seg) at pos (KH cm), yaw -> world (KH cm)
function Blade.world_point(l, pos, yaw)
	return to_world(l, pos, yaw)
end

local function frame_spheres(name, g, win, scale, key, sph)
	local grip, tip = Blade.seg(name, g, key)
	if not grip then return nil end
	if win.up then return { { c = { x = 0, y = win.up, z = 0 }, r = win.r, h = win.h } } end -- a body window at his root: an ellipsoid
	if win.r then return { { c = grip, r = win.r } } end -- a body window: its own sphere
	return Blade.spheres(grip, tip, win.group, scale, sph)
end

-- abilities_a task 4: the first window holding f with Power > 0 (a Power-0 window is a deflect row, never a hit)
function Blade.window_hit(name, f, key)
	local e = set_of(key)[name]
	if not e or not e.win then return nil end
	for _, w in ipairs(e.win) do
		if f >= w.start and f < w.over and (w.power or 0) > 0 then return w end
	end
	return nil
end

-- abilities_a task 4: every window holding f with Power 0 whose atkp row is Type 2 (DATA 00battle atkp 161 / 162), file order:
-- each has its own cone (core/guard.lua ROWS), so all of them count (Flash Step: 162 ends on the GFR 161 starts, 22)
function Blade.deflect(name, f, atkp, key)
	local e = set_of(key)[name]
	if not e or not e.win or not atkp then return nil end
	local out = nil
	for _, w in ipairs(e.win) do
		if f >= w.start and f < w.over and (w.power or 0) == 0 then
			local a = atkp[w.atkp]
			if a and a.type == 2 then
				out = out or {}
				out[#out + 1] = w
			end
		end
	end
	return out
end

-- abila review I1: Blade.deflect over a form's hands (nil = base Sora)
function Blade.deflect_hands(name, f, atkp, hands)
	if not hands then return Blade.deflect(name, f, atkp, nil) end
	local out = nil
	for _, h in ipairs(hands) do
		for _, w in ipairs(Blade.deflect(name, f, atkp, h.key) or {}) do
			out = out or {}
			out[#out + 1] = w
		end
	end
	return out
end

-- abila review minor 2: ga for this swing, latched at its start
function Blade.ga_latch(L, swing, started, on)
	L = L or {}
	if started then L.swing, L.on = swing, on and true or false end
	if L.swing == swing and L.on ~= nil then return L, L.on end
	return L, on
end

function Blade.step(name, f0, f1, pos, yaw, scale, g6, hand, ga)
	local out = {}
	local key, sph = hand and hand.key, hand and hand.sph
	-- a hand with no key = base Sora with the held Keyblade's spheres ({ sph = .. }), not a form's hand; a group its rows
	-- lack uses Params' spheres (Blade.spheres). gen/kbreach.lua has every group, so base Sora's rows never open group 5
	local base = key == nil
	local g5 = (not base and sph and sph[5] ~= nil) or (ga and base) -- a form's hand: its own group-5 rows, ga or not (Master's a332); base Sora only with ga (I1)
	g6 = g6 or (ga and base) -- I1: ga opens group 6 for base Sora only (Flash Step 1897)
	for g = f0 + 1, f1 do
		local win
		if ga then
			win = Blade.window_hit(name, g, key)
		else
			win = Blade.window(name, g, key)
		end
		if win and win.group == 5 and not g5 and not win.r then win = nil end -- no group-5 sphere (as main)
		if win and win.group == 6 and not g6 then win = nil end
		local cur = win and frame_spheres(name, g, win, scale, key, sph)
		if cur then
			local prev = (g - 1 >= win.start) and frame_spheres(name, g - 1, win, scale, key, sph) or nil
			for i, s in ipairs(cur) do
				out[#out + 1] = { c = to_world(s.c, pos, yaw), r = s.r, h = s.h, win = win, g = g, hand = key, body = win.r and true or nil }
				if prev and prev[i] then
					for _, c in ipairs(Blade.sweep(s.c, prev[i].c, s.r)) do
						out[#out + 1] = { c = to_world(c, pos, yaw), r = s.r, win = win, g = g, hand = key, body = win.r and true or nil }
					end
				end
			end
		end
	end
	return out
end

function Blade.sphere_box(c, r, mins, maxs, h)
	local d2 = 0
	for _, k in ipairs({ "x", "y", "z" }) do
		local v = c[k]
		local e = 0
		if v < mins[k] then e = mins[k] - v elseif v > maxs[k] then e = v - maxs[k] end
		if h and k == "z" then e = e * r / h end -- squashed: the ellipsoid is a sphere then
		d2 = d2 + e * e
	end
	return d2 <= r * r
end

function Blade.box_nearest(c, mins, maxs)
	local p = {}
	for _, k in ipairs({ "x", "y", "z" }) do
		local v = c[k]
		p[k] = v < mins[k] and mins[k] or (v > maxs[k] and maxs[k] or v)
	end
	return p
end

-- finalfx: where KH2 puts a hit's spark and how it turns it. c = the attack sphere's centre, mins / maxs = the target's box, from = the
-- attacker's origin (all GMod, z up) -> the point, the yaw (GMod degrees; nil = he stands in the target's middle)
-- Place (EXE): on the target's OWN round shape, on the side of the attack sphere, at that sphere's height (not over its top or
-- under its foot): centre + side * r * sqrt(1 - (y / h)^2). So never inside a body, also while the sphere's centre is in it.
-- Turn (EXE): from the attacker to the target, flat; not the way the attacker faces.
-- GUESS-light: a GMod target's shape = the ellipsoid in its box (KH2's enemies have a shape of their own in their files).
function Blade.contact(c, mins, maxs, from)
	local mx, my, mz = (mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, (mins.z + maxs.z) / 2
	local hx, hy, hz = (maxs.x - mins.x) / 2, (maxs.y - mins.y) / 2, (maxs.z - mins.z) / 2
	local dx, dy, dz = c.x - mx, c.y - my, c.z - mz
	dz = dz > hz and hz or dz < -hz and -hz or dz
	local k = hz > 0 and 1 - (dz / hz) ^ 2 or 0
	local e = hx > 0 and hy > 0 and sqrt((dx / hx) ^ 2 + (dy / hy) ^ 2) or 0 -- the side's way out to the edge (hx = hy: the length / r)
	k = e > 1e-9 and sqrt(k > 0 and k or 0) / e or 0
	local tx, ty = mx - from.x, my - from.y
	return { x = mx + dx * k, y = my + dy * k, z = mz + dz }, tx * tx + ty * ty > 1e-6 and math.deg(math.atan2(ty, tx)) or nil
end

-- Where Sora himself is hit (D-BOSS-46): five balls on his bones, the type 2 rows of his body (DATA P_EX100.mdlx and all six forms', rows 4 to 8, the same
-- everywhere: x cm along the bone, r cm). The first one in the file's order that the attack meets is the one (EXE). The server has no
-- skeleton of him, so there they stand as in his battle stance: { left, up, ahead } cm, the mean of motion 0 (DATA, by form id). A client that
-- draws him puts it on the same ball as drawn (cl_fx.lua struck)
--   Blade.body(form, pos, yaw) -> balls { x, y, z, r } (GMod) ; Blade.on_body(balls, c, rad, from, pos) -> the point, the yaw, which ball
--     c, rad = the attack's ball ; from, pos = the attacker's and his place ; Blade.on_which(balls, q) -> which ball a point of on_body's is on, its way from the middle
local KHCM = (include and include("kh2sora/core/units.lua") or require("kh2sora.core.units")).KHCM_PER_UNIT
Blade.BODY = { { bone = 140, x = 8, r = 16 }, { bone = 12, x = 6, r = 18 }, { bone = 41, x = 6, r = 18 }, { bone = 2, x = 12, r = 18 }, { bone = 67, x = 8, r = 18 } }
Blade.STANCE = {
	[0] = { { -10.3, 117.5, 19.5 }, { 9.0, 46.7, 24.2 }, { -21.5, 48.2, -24.0 }, { 5.3, 71.7, -6.0 }, { 0.8, 98.2, 4.3 } },
	{ { -5.4, 108.9, 28.3 }, { 11.3, 47.9, 27.6 }, { -29.4, 41.2, -17.4 }, { 0.0, 65.2, -4.3 }, { 0.0, 90.6, 9.1 } },
	{ { -4.9, 137.3, 13.5 }, { 18.2, 50.2, 16.8 }, { -23.4, 51.9, -11.6 }, { 1.8, 82.5, -3.4 }, { -0.3, 111.2, 3.0 } },
	{ { -10.3, 117.5, 19.5 }, { 9.0, 46.7, 24.2 }, { -21.5, 48.2, -24.0 }, { 5.3, 71.7, -6.0 }, { 0.8, 98.2, 4.3 } },
	{ { -6.0, 141.0, 6.3 }, { 11.2, 49.6, 21.2 }, { -26.5, 51.4, -10.1 }, { -3.4, 82.9, 1.4 }, { -2.8, 112.8, 1.4 } },
	{ { -4.8, 160.6, 16.6 }, { 26.7, 78.1, -3.4 }, { -3.5, 71.0, 27.0 }, { 3.7, 105.9, 7.8 }, { -4.5, 134.6, 6.0 } },
	{ { -3.2, 81.4, 24.1 }, { 20.1, 46.1, -2.7 }, { -27.2, 45.8, -1.9 }, { -4.3, 62.5, -8.4 }, { -5.4, 73.5, 6.7 } },
}
function Blade.body(form, pos, yaw)
	local a, out = math.rad(yaw or 0), {}
	local s, c = math.sin(a), math.cos(a)
	for i, p in ipairs(Blade.STANCE[form] or Blade.STANCE[0]) do
		local l, u, f = p[1] / KHCM, p[2] / KHCM, p[3] / KHCM
		out[i] = { x = pos.x + c * f - s * l, y = pos.y + s * f + c * l, z = pos.z + u, r = Blade.BODY[i].r / KHCM }
	end
	return out
end
local function on_ball(b, c, from)
	return Blade.contact(c, { x = b.x - b.r, y = b.y - b.r, z = b.z - b.r }, { x = b.x + b.r, y = b.y + b.r, z = b.z + b.r }, from)
end
function Blade.on_body(balls, c, rad, from, pos)
	local at, gap = nil, nil
	for i, b in ipairs(balls) do
		local d = sqrt((c.x - b.x) ^ 2 + (c.y - b.y) ^ 2 + (c.z - b.z) ^ 2) - b.r
		if d <= (rad or 0) then at = i break end
		if not gap or d < gap then at, gap = i, d end -- (it met our rounder body only: the nearest)
	end
	local tx, ty = pos.x - from.x, pos.y - from.y
	return on_ball(balls[at], c, from), tx * tx + ty * ty > 1e-6 and math.deg(math.atan2(ty, tx)) or nil, at
end
function Blade.on_which(balls, q)
	local at, off, way = nil, nil, nil
	for i, b in ipairs(balls) do
		local w = { x = q.x - b.x, y = q.y - b.y, z = q.z - b.z }
		local d = math.abs(sqrt(w.x * w.x + w.y * w.y + w.z * w.z) - b.r)
		if not off or d < off then at, off, way = i, d, w end
	end
	return at, way
end

local Hits = {}
Hits.__index = Hits

function Blade.hits_new()
	return setmetatable({ seen = {} }, Hits)
end

function Hits:first(ent_id, swing, win_index)
	local k = tostring(ent_id) .. ":" .. tostring(swing) .. ":" .. tostring(win_index)
	if self.seen[k] then return false end
	self.seen[k] = true
	return true
end

return Blade
