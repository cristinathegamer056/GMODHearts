-- KH2 Drive form effects in game (fxhook job), the pure part: what the index gen/fxdrive.lua (formfx job, our notes)
-- says to play when, where each element sits, and a lazy per-element decode cache. No GMod globals; cl_fx.lua is the glue.
-- Under GMod: local FxDrive = include("kh2sora/core/fxdrive.lua"); tests: require("kh2sora.core.fxdrive").
--   FxDrive.bone_name(bone) -> "b%03d" | nil   the recording's bone word -> the converted model's bone name: 0x4000 (16384)
--       = the actor root -> nil (his origin, DATA fxrec); 0x4005 / 0x4006 (16389 / 16390) -> "@right" / "@left" = the right / left
--       Keyblade's own bone (W_EX010 bone 2: EXE; finalfx); < 0x4000 = a P_EX100 body bone (DATA fxrec; the
--       converter names body bone n "b%03d", builder/gmod/compile.py); 0x4003 -> "@tip" (the Keyblade's tip), 0x4009 -> "@centre"
--       (his body's centre), both GUESS (Kairi); any other 0x4000 word (0x4004) -> nil (GUESS: the origin). A hit spark's 0 means
--       NO bone (DATA PAX flags): the glue gives it the hit point and never asks here.
--   FxDrive.bone_up(b, matrix, parent) -> m, b | nil   bone b's matrix, else the nearest parent's that has one
--   FxDrive.place_order(name) -> { name.. }   the places to try in order, then his origin: "@tip" = the tip, else the hand
--       (no Keyblade: Anti, thrown in Limit, its model missing); cached, not to be changed
--   FxDrive.motion_tables(idx, formKey) -> { [motion] = { len, trig = { {f = gfr, elem = name}, ... } } }   core/sndtrig.lua's
--       mdata shape, keyed by the drawn motion name (KH2Sora.Anim pick.base): base Sora (formKey nil / "base") = idx.triggers,
--       a form = idx.forms[formKey].triggers; slot keys "s210" -> "drivein" (A120), "s215" -> "entry" (A121) as
--       core/animpick.lua names them. len = huge: effect triggers sit on one-shot motions, a step back is a correction, never
--       a wrap. Cached per (idx, formKey). Unknown form / no idx: {}. Base: a key "s<slot>" of a move slots.json does not name
--       gets that move's name from the index itself (idx.ground / idx.air: the move whose list holds the row's elements).
--   Base Sora's ability effects (fx hookup task 2; packs "ground" / "air", kh2sora_feature_drive not needed):
--   FxDrive.ABILITY = { a314 = true, ... }   the moves that have some (builder/gmod/fxdata.py GROUND_SETS / AIR_SETS): the cheap
--       gate before the index is read at all; FxDrive.ability_of(idx, motion) -> pack, names | nil = what the index really holds
--   FxDrive.move_elems(idx, motion, body, atkp) -> names   what to decode for that move: its elements + the hit sparks of its body
--       windows (body = gen/bodyvol.lua motion[motion] or nil, atkp = the rows; idx.bodyhit[effect])
--   FxDrive.need(out, idx, motion, drive_on, form, to) -> out   adds the packs one Sora needs now: an ability move of base Sora ->
--       its pack; with drive_on the form he wears and the one his drive-in goes to (pack = form key). Not the pack "drive": a
--       Revert needs it, it goes when nothing is in use
--   FxDrive.preload(idx, formKey) -> names   a form's elements (idx.forms[f].elements); base = the drive pack's change + revert
--   FxDrive.revert(idx) -> names             the revert set (no motion starts it: KS_form back to 0)
--   FxDrive.aerialrec(idx, formKey) -> name | nil
--   FxDrive.form_of(name) -> "valor" | ... | nil (nil = base Sora's "sora.*")
--   Decode cache (lazy, per element; the caller's load(name) -> E | nil, err does file.Read + FxPack.element):
--   FxDrive.near(idx, defs, pts, enabled, picks) -> { key... }   (fxsmooth) the forms whose effects are decoded ahead for a Sora with pts gauge
--       points (100 a bar): those he can pay, or can pay half a bar from now, the cheapest first; defs = Forms.DEFS, enabled(id) -> bool
--   FxDrive.slice(job, fn, clock, budget) -> true, ... | false   one frame's share of fn(pause) in a coroutine kept in job.co; true and
--       fn's results at its end (nil, err when it failed)
--   FxDrive.bytes(c) -> n   what the decoded elements hold, about (E.bytes + its packed twin's)
--   FxDrive.cache() -> c; FxDrive.want(c, names, front) (front = before all the others that wait) queues the ones not cached / queued; FxDrive.pump(c, load, clock, budgetMs)
--       -> n finished this call. load(name, pause) runs in a coroutine: each pause() gives the frame back once
--       clock() - start >= budgetMs, and the next pump goes on there (master review I5: one element never blocks a frame);
--       a load that never pauses: at least one element per call. An error in it = that element failed; FxDrive.get(c, name) -> E |
--       false (failed) | nil (not yet); FxDrive.err(c, name); FxDrive.busy(c); FxDrive.count(c) decoded ones;
--       FxDrive.drop(c, pred) -> n forgets the decoded / failed ones pred(name) says (n = how many) and takes the queued
--       ones it covers out of the queue
--   FxDrive.unworn(st, worn, now, grace) -> { pack... }   the packs (form keys, ability packs: FxDrive.need) nobody needed for grace s (each once); worn = set of the
--       form keys in use now, st = {} kept by the caller (master review I5: memory with several forms on one server)
--   Keyblades (kbhit; idx.kb, builder/gmod/fxdata.py): each but the Kingdom Key has its own sparks and trail look, in a pack "kb_<set>"
--   FxDrive.kb_elem(idx, set, spark) -> element | nil   spark = "hit" | "hit_finish" | "hit_guard" (gen/fx.lua's names, the Kingdom Key's:
--       what to play for nil)
--   FxDrive.kb_want(idx, set) -> names, pack | nil   what to decode while somebody holds it (cached); FxDrive.kb_trail(idx, set) -> look | nil
--   FxDrive.kept(worn, base) -> set | nil   of the packs worn the Keyblades' (+ base's): what a drop of the Drive effects leaves alone
--   FxDrive.others(worn) -> bool   somebody needs a pack that is no Keyblade's
--   FxDrive.preload's lists are cached per (idx, form) (no per-Think allocation)
--   FxDrive.visible(E) -> bool (cached as E.visible): false = no frame has a batch with a vertex (recorded-invisible: not spawned)
--   FxDrive.want_key(base, formKey, epoch, toKey) -> key | nil   when to queue a Sora's preload again (drive-in / form / cache
--       epoch; toKey = the form the drive-in goes to, KS_drive_to)
--   FxDrive.want_sets(idx, base, formKey, toKey) -> { names, names? }   what to queue then: base Sora's drive sets + that one form's
--   FxDrive.hurried(c) -> bool   what is decoded next was asked for at the front (it is needed now)
--   FxDrive.idle() -> st; FxDrive.idle_step(st, busy, now, grace) -> true once when nothing was busy for grace s
--   Waiting triggers (an element fired before it is decoded plays from its trigger time once ready, so it is not late):
--   FxDrive.code(idx, formKey, what) -> { name.. }   the elements KH2's code starts (fx hookup task 4; forms[form].code): "charge",
--       "shot", "trail", "catch", "arcanum"; {} = none
--   FxDrive.defer(list, p) (p = { name, t0, ... any }); FxDrive.flush(list, c, now, maxAge) -> ready, dropped   ready = the
--       entries whose element is decoded (p.e set), in order; dropped = failed ones + ones older than maxAge s (both removed)
local FxDrive = {}

local ROOT = 16384 -- 0x4000
-- EXE: 0x4005 / 0x4006 = the right / left WEAPON's own bone (its collision row type 15: bone 2 in every W_EX010*.mdlx,
-- DATA), not his hand: Final's Keyblades float away from his hands (finalfx)
local HANDS = { [16389] = "@right", [16390] = "@left" }
local PLACES = { [16387] = "@tip", [16393] = "@centre" } -- GUESS (header)
local SLOT_MOTION = { s210 = "drivein", s215 = "entry" }
local NEVER_WRAP = 1e9

function FxDrive.bone_name(bone)
	if type(bone) ~= "number" or bone < 0 then return nil end
	if HANDS[bone] then return HANDS[bone] end
	if bone >= ROOT then return PLACES[bone] end
	return string.format("b%03d", bone)
end

local orders = { ["@tip"] = { "@tip", "b178" }, ["@right"] = { "@right", "b178" }, ["@left"] = { "@left", "b086" } } -- no Keyblade drawn: the hand
local NOWHERE = {}
-- the bone to place an effect at when bone b has no matrix (the body's b178 carries no vertices: without a Keyblade a "@tip" effect ended
-- at his feet): the nearest parent that has one. matrix(b) -> m | nil, parent(b) -> b | -1 | nil -> m | nil, b
function FxDrive.bone_up(b, matrix, parent)
	for _ = 1, 8 do
		if not b or b < 0 then return nil end
		local m = matrix(b)
		if m then return m, b end
		b = parent(b)
	end
	return nil
end

function FxDrive.place_order(name)
	if not name then return NOWHERE end
	local o = orders[name]
	if not o then
		o = { name }
		orders[name] = o
	end
	return o
end

FxDrive.ABILITY = { a314 = true, a315 = true, a316 = true, a318 = true, a319 = true, a320 = true, a321 = true, a343 = true,
	a346 = true }
FxDrive.ABILITY_PACK = { ground = true, air = true }
local ABILITY_PACKS = { "ground", "air" }

function FxDrive.ability_of(idx, motion)
	if type(idx) ~= "table" or not motion then return nil end
	for _, pk in ipairs(ABILITY_PACKS) do
		local names = idx[pk] and idx[pk][motion]
		if names then return pk, names end
	end
	return nil
end

local KB_ID = { hit = 1, hit_finish = 2, hit_guard = 3 } -- DATA W_EX010*.a.us: key words EffectOnHit 1, 2; a wall
function FxDrive.kb_elem(idx, set, spark)
	local r = type(idx) == "table" and idx.kb and idx.kb[set]
	return r and r.el and r.el[KB_ID[spark]] or nil
end
function FxDrive.kb_trail(idx, set)
	local r = type(idx) == "table" and idx.kb and idx.kb[set]
	return r and r.trail or nil
end
local kbWant = setmetatable({}, { __mode = "k" })
function FxDrive.kb_want(idx, set)
	local r = type(idx) == "table" and idx.kb and idx.kb[set]
	if not r then return nil end
	local w = kbWant[r]
	if not w then
		w = { names = {} }
		for _, spark in ipairs({ "hit", "hit_finish", "hit_guard" }) do
			local n = FxDrive.kb_elem(idx, set, spark)
			w.names[#w.names + 1] = n
			w.pack = w.pack or n and idx.pack_of[n]
		end
		kbWant[r] = w
	end
	if not w.pack then return nil end
	return w.names, w.pack
end
local isKb = {} -- pack -> bool (no string is made in a frame)
local function kbPack(pk)
	if isKb[pk] == nil then isKb[pk] = pk:sub(1, 3) == "kb_" end
	return isKb[pk]
end
FxDrive.kb_pack = kbPack
function FxDrive.others(worn)
	for pk in pairs(worn) do if not kbPack(pk) then return true end end
	return false
end
function FxDrive.kept(worn, base)
	local out
	for pk in pairs(base or {}) do out = out or {} out[pk] = true end
	for pk in pairs(worn) do
		if kbPack(pk) then out = out or {} out[pk] = true end
	end
	return out
end

-- the ability move whose elements hold every element of these trigger rows
local function move_of(idx, rows)
	for _, pk in ipairs(ABILITY_PACKS) do
		for motion, names in pairs(idx[pk] or {}) do
			local has, all = {}, #rows > 0
			for _, n in ipairs(names) do has[n] = true end
			for _, r in ipairs(rows) do all = all and has[r[2]] == true end
			if all then return motion end
		end
	end
	return nil
end

function FxDrive.move_elems(idx, motion, body, atkp)
	local _, names = FxDrive.ability_of(idx, motion)
	local out, has = {}, {}
	local function add(n)
		if n and not has[n] then has[n], out[#out + 1] = true, n end
	end
	for _, n in ipairs(names or {}) do add(n) end
	for _, w in ipairs(names and body and body.win or {}) do
		local row = atkp and atkp[w[3]]
		add(idx.bodyhit and row and idx.bodyhit[row.effect])
	end
	return out
end

function FxDrive.need(out, idx, motion, drive_on, form, to)
	if drive_on and (form or to) then
		if form then out[form] = true end
		if to then out[to] = true end
		return out
	end
	local pk = FxDrive.ability_of(idx, motion)
	if pk then out[pk] = true end
	return out
end

local tables = setmetatable({}, { __mode = "k" })
function FxDrive.motion_tables(idx, formKey)
	if type(idx) ~= "table" then return {} end
	local key = formKey or "base"
	local per = tables[idx]
	if not per then
		per = {}
		tables[idx] = per
	end
	if per[key] then return per[key] end
	local src
	if key == "base" then
		src = idx.triggers
	else
		src = idx.forms and idx.forms[key] and idx.forms[key].triggers
	end
	local out = {}
	for seq, rows in pairs(src or {}) do
		local trig = {}
		for i, r in ipairs(rows) do trig[i] = { f = r[1], elem = r[2] } end
		table.sort(trig, function(a, b) return a.f < b.f end)
		local name = SLOT_MOTION[seq] or key == "base" and seq:match("^s%d+$") and move_of(idx, rows) or seq
		out[name] = { len = NEVER_WRAP, trig = trig }
	end
	per[key] = out
	return out
end

local function concat(...)
	local out = {}
	for _, l in ipairs({ ... }) do
		for _, v in ipairs(l) do out[#out + 1] = v end
	end
	return out
end

local preloads = setmetatable({}, { __mode = "k" })
function FxDrive.preload(idx, formKey)
	if type(idx) ~= "table" then return {} end
	local key = formKey or "base"
	local per = preloads[idx]
	if not per then
		per = {}
		preloads[idx] = per
	end
	if per[key] then return per[key] end
	local out
	if key == "base" then
		out = concat(idx.change or {}, idx.revert or {})
	else
		local f = idx.forms and idx.forms[key]
		out = concat(f and f.elements or {})
	end
	per[key] = out
	return out
end

-- review Minor 6: an element whose every batch the bake culled draws nothing (the recorded-invisible ones)
function FxDrive.visible(e)
	if e.visible ~= nil then return e.visible end
	local v = false
	for _, f in ipairs(e.frames or {}) do
		for _, b in ipairs(f.batches or {}) do
			if (b.n or b.verts and #b.verts or 0) > 0 then -- packed (core/fxpack.lua) or plain
				v = true
				break
			end
		end
		if v then break end
	end
	e.visible = v
	return v
end

-- the preload key of a Sora (queued again when it changes): "drivein#<epoch>" in a drive-in, "<form>#<epoch>" in a form,
-- nil otherwise; epoch = the glue's cache epoch (bumped by every full drop: idle / feature off)
function FxDrive.want_key(base, formKey, epoch, toKey)
	local w = formKey
	if base == "drivein" then w = toKey and ("drivein:" .. toKey) or "drivein" end
	if not w then return nil end
	return w .. "#" .. tostring(epoch)
end

-- only the chosen form's elements, never every form's (less to decode; packed, core/fxpack.lua)
function FxDrive.want_sets(idx, base, formKey, toKey)
	local key = formKey
	if base == "drivein" then key = toKey end
	return { FxDrive.preload(idx, nil), key and FxDrive.preload(idx, key) or nil }
end

-- review I2: drop everything decoded once nothing needed it for `grace` s. st = FxDrive.idle();
-- FxDrive.idle_step(st, busy, now, grace) -> true once per idle spell (only after something was busy)
function FxDrive.idle()
	return { last = nil }
end

function FxDrive.idle_step(st, busy, now, grace)
	if busy then
		st.last = now
		return false
	end
	if st.last ~= nil and now - st.last > grace then
		st.last = nil
		return true
	end
	return false
end

function FxDrive.revert(idx)
	return concat(type(idx) == "table" and idx.revert or {})
end

function FxDrive.aerialrec(idx, formKey)
	if type(idx) ~= "table" or not formKey or formKey == "base" then return nil end
	local f = idx.forms and idx.forms[formKey]
	return f and f.aerialrec
end

function FxDrive.form_of(name)
	local p = type(name) == "string" and name:match("^([%a_]+)%.") or nil
	if p == "sora" then return nil end
	return p
end

-- ---- decode cache ----
function FxDrive.cache()
	return { elems = {}, errs = {}, queue = {}, queued = {}, hurry = {} }
end

function FxDrive.want(c, names, front)
	if front then -- before everything else that waits, in the given order
		local q, first = {}, {}
		for _, n in ipairs(names) do
			if c.elems[n] == nil then c.hurry[n] = true end
			if c.elems[n] == nil and not first[n] and not (c.job and c.job.name == n) then
				first[n], c.queued[n], q[#q + 1] = true, true, n
			end
		end
		for _, n in ipairs(c.queue) do if not first[n] then q[#q + 1] = n end end
		c.queue = q
		return
	end
	for _, n in ipairs(names) do
		if c.elems[n] == nil and not c.queued[n] and not (c.job and c.job.name == n) then
			c.queued[n] = true
			c.queue[#c.queue + 1] = n
		end
	end
end

function FxDrive.hurried(c)
	return c.job ~= nil and c.hurry[c.job.name] == true or c.queue[1] ~= nil and c.hurry[c.queue[1]] == true
end

function FxDrive.pump(c, load, clock, budget)
	local n, t0 = 0, clock()
	while c.job or #c.queue > 0 do
		local job = c.job
		if not job then
			local name = table.remove(c.queue, 1)
			c.queued[name] = nil
			if c.elems[name] == nil then
				job = { name = name, co = coroutine.create(load) }
				c.job = job
			end
		end
		if job then
			c.over = function() return clock() - t0 >= budget end -- this pump's budget, also for a job begun earlier
			local ok, e, err = coroutine.resume(job.co, job.name, function()
				if c.over() then coroutine.yield() end
			end)
			if coroutine.status(job.co) == "dead" then
				c.job, c.hurry[job.name] = nil, nil
				if ok and e then
					c.elems[job.name] = e
				else
					c.elems[job.name], c.errs[job.name] = false, tostring((ok and err) or (not ok and e) or "?")
				end
				n = n + 1
			end
		end
		if clock() - t0 >= budget then break end
	end
	return n
end

function FxDrive.near(idx, defs, pts, enabled, picks) -- picks: Anti Form is in his Drive list, for its price there
	local out = {}
	local function cost(d) return picks and d.pickCost or d.cost end
	for id, d in pairs(defs) do
		if d.cost and idx.forms and idx.forms[d.key] and pts >= cost(d) * 100 - 50 and enabled(id) then out[#out + 1] = d end
	end
	table.sort(out, function(a, b) return cost(a) < cost(b) or cost(a) == cost(b) and a.key < b.key end)
	for i, d in ipairs(out) do out[i] = d.key end
	return out
end

function FxDrive.slice(job, fn, clock, budget)
	job.co = job.co or coroutine.create(fn)
	local t0 = clock()
	job.over = function() return clock() - t0 >= budget end
	job.pause = job.pause or function()
		if job.over() then coroutine.yield() end
	end
	local ok, a, b = coroutine.resume(job.co, job.pause)
	if coroutine.status(job.co) ~= "dead" then return false end
	if not ok then return true, nil, a end
	return true, a, b
end

function FxDrive.bytes(c)
	local n = 0
	for _, e in pairs(c.elems) do
		if e then n = n + (e.bytes or 0) end
	end
	return n
end

function FxDrive.unworn(st, worn, now, grace)
	local out = {}
	for k in pairs(worn) do st[k] = now end
	for k, t in pairs(st) do
		if not worn[k] and now - t > grace then out[#out + 1] = k end
	end
	for _, k in ipairs(out) do st[k] = nil end
	return out
end

function FxDrive.get(c, name) return c.elems[name] end
function FxDrive.err(c, name) return c.errs[name] end
function FxDrive.busy(c) return c.job ~= nil or #c.queue > 0 end

function FxDrive.count(c)
	local n = 0
	for _, e in pairs(c.elems) do
		if e then n = n + 1 end
	end
	return n
end

function FxDrive.drop(c, pred)
	local n = 0
	for name in pairs(c.elems) do
		if pred(name) then
			c.elems[name], c.errs[name] = nil, nil
			n = n + 1
		end
	end
	-- review Minor 2: a queued one the drop covers leaves the queue (else it is decoded and kept after the drop)
	local q = {}
	for _, name in ipairs(c.queue) do
		if pred(name) then c.queued[name], c.hurry[name] = nil, nil else q[#q + 1] = name end
	end
	c.queue = q
	if c.job and pred(c.job.name) then c.job, c.hurry[c.job.name] = nil, nil end -- half decoded: forgotten with the rest
	return n
end

-- ---- waiting triggers ----
function FxDrive.code(idx, formKey, what)
	local fd = idx and idx.forms and idx.forms[formKey or ""]
	local n = fd and fd.code and fd.code[what]
	if type(n) == "table" then return n end
	return { n }
end

function FxDrive.defer(list, p)
	list[#list + 1] = p
end

function FxDrive.flush(list, c, now, maxAge)
	local ready, keep, dropped = {}, {}, 0
	for _, p in ipairs(list) do
		local e = c.elems[p.name]
		if e then
			p.e = e
			ready[#ready + 1] = p
		elseif e == false or now - p.t0 > maxAge then
			dropped = dropped + 1
		else
			keep[#keep + 1] = p
		end
	end
	for i = #list, 1, -1 do list[i] = nil end
	for i, p in ipairs(keep) do list[i] = p end
	return ready, dropped
end

return FxDrive
