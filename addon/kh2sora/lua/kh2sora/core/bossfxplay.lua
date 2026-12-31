-- A boss's effects as one client keeps them (plan 5 Task 5, D-BOSS-28): the records of core/bossfxnet.lua wait until the
-- drawn time reaches them, then start, steer and end instances by handle; how old each one is, which recorded picture it
-- shows and where it stands. Pure: no GMod globals. cl_bossfx.lua is the glue. Under GMod:
-- include("kh2sora/core/bossfxplay.lua"); LuaJIT: require("kh2sora.core.bossfxplay").
--
-- Times are server seconds (rec.t), ages GFR (60 Hz), places KH cm in ring space (y down) or GMod units {x, y, z}.
-- row = one element of gen/boss_<name>.lua fx.el (DATA his PAX rows, builder/boss/paxlife.py): { loop, total, tail, bound,
-- bone, flags, off, scale, delay }. A missing field reads as unbound / 0.
--
--   BossFxPlay.new(cap[, many, keep]) -> q   one per boss: { recs (waiting), live (start order), by (handle -> instance) }
--       many = { [element] = n } (core/bossgen.lua FEW): of what his script starts for every fighter in turn this viewer gets the nearest n of a
--       round (few); keep = { [element] = true }: never dropped for the cap (his burning floor)
--   BossFxPlay.few(q, x, z) -> { inst.. }   after the records that were due (each has its place then): takes those out again that are not among the
--       nearest n to the viewer at x, z (KH cm in ring space), why = "far", and what the cap has no room for, why = "full". Compared with all of
--       that element which began less than ROUND before or after it, drawn or not, so it stays the same fighters' when they do not begin together. Asked
--       once: what is drawn stays to its end
--   BossFxPlay.push(q, rec)            kept in time order; records of the same time stay in the order they came
--   BossFxPlay.due(q, t) -> { rec.. }  the records with rec.t <= t, taken out (a shared empty table for none)
--   BossFxPlay.step(q, rec, el) -> inst, what, old   one due record: a start (el = the rows by id) -> the new
--       instance, "start", the ones it put out (their why = "reused" | "full"); the others -> the instance they steered and "cut" (loop_end, loop_end_kill,
--       fade) | "kill" | "set" | "unbind". nil = nothing happened: no such row, no such handle (a late joiner), se / voice.
--       A start on a handle that is still live drops the old instance first (handles come again after 65,536)
--   BossFxPlay.motion_start(q, t) -> { rec.. }   their owner starts another motion at t: the records that end the ones tied to the
--       last one, for step (the capture effects on a player, whose motions the server sends no records for; the rule is the
--       server's core/bossfx.lua motion_start: flags bit 0 + 0x20, 0x80 = loop_end_kill, else 0x40 = a fade over row.fade)
--   BossFxPlay.sweep(q, t) -> n   drops the ones that are over; map(q, handle) -> inst | nil; drop_all(q) -> n
--   q.scene = the server time his finish scene began | nil: set by step from the first `death` record; hand it to the
--       functions below. Read it again after every record: the ones after the death are already in the scene
--       or { t0 = } from BossFxPlay.slow(q, t0): he won, KH2's game over event from t0 on (D-BOSS-83)
--   BossFxPlay.age(inst, t, scene) -> GFR since its start, on the scene's time from q.scene on (core/bossfinish.lua, D-BOSS-23):
--       the freeze (to GFR 104) is not counted, except for type 3, his death burst (EXE: every effect stands while
--       the game status bit is set, but fx+8 == 3; EXE sets that type); the tenth of the speed (126 to 386) counts for
--       all of them (the whole game's frame time, EXE). Lengths, tails and fades run on this age
--   q.born = { [id] = frames }   how long a loop lasts whose loop_end comes in the frame of its start (each program runs once, from its begin: EXE,
--       EXE), else its row's tail; such an instance has born = frames, and its picture's tail is that recording's, at = 0 (D-BOSS-507)
--   BossFxPlay.picture(inst, t, scene, frames, tail, turn) -> "main" | "tail", frame, alpha | nil   frames = the length of its
--       recording, tail = { at =, frames = } the recorded end of a loop (loop_end sent at frame `at`) | nil, turn = the frames a loop goes round in where its
--       picture comes again after another time than its total (builder/gmod/fxdata.py turn_of, D-BOSS-520) | nil
--   BossFxPlay.ribbon_look(inst, t, scene, band) -> color, alpha | nil   a ribbon (core/bossribbon.lua) now: band.color, after
--       loop_end band.tail's colours one after the other, then nothing (as recorded: GFR 1, 3, 5 after it)
--       a row with look = { {GFR, r, g, b, a}, .. } has colour and strength of its age (EXE; a: 255 = 1, may be more), a tail's {r, g, b, a} its
--       own; both times the effect's alpha
--   BossFxPlay.wants_bone(inst, t, scene) -> bool   it follows its bone now, or has not stood anywhere yet
--   BossFxPlay.on_view(row) -> bool   flags 0x20000: it hangs on the camera, not on its bone (EXE -> +0x70 bit 1;
--       EXE every frame: the view matrix of EXE inverted, x the row's offset, turn and scale).
--       stand it at the eye with the camera's axes, every frame, tied to its bone or not (DATA: Roxas' 69 is, the grain in Xigbar's scope, 52 and 53, is not); view_axes(row, R, U, F) -> those axes
--   BossFxPlay.draw_key(layer, view, depth) -> key   KH2 draws its effects by this key, the largest first (EXE): one that asks for
--       a layer (gen/fxdrive.lua layer, EXE): odd = behind all others, 1 the farthest; even = in front of them, 2
--       the nearest; one that hangs on the camera = 0; else how far its place is ahead of the eye
--   BossFxPlay.stood(inst, t) -> the time (<= t) whose place it takes at t: t while it follows, else the last KH2 frame it followed in
--       (the one before its delay had run, or its unbind; not before its own start). Later than that only after a long frame. (In the finish scene the delay's stretching is left out)
--   BossFxPlay.unseen(q[, hidden, ent]) -> { inst.. }   (a shared empty table for none) the one it hangs on is out of sight now,
--       hidden(ent, inst) (nil: all of them): the ones that take a place only once and have not yet are
--       lost (nobody here knows where that was) and never drawn, unless set_pos gives them a place. Each is told once
--   BossFxPlay.stand(inst, pos, basis)   this frame's bone: pos GMod units, basis = where the RECORDING's axes point: FxBind.root(yaw)
--       for bone word 0x4000, FxBind.turned(the bone's own) for a real bone
--   BossFxPlay.anew(q, t0) -> n   his farewell begins at t0: all effects from before it go, the cubes stay (D-BOSS-651)
--   BossFxPlay.hits_left(q) -> q2 | nil   he goes: the hits among his effects, taken out of q, and the fires on the struck ones' bodies (a
--       bind_other record with burn = true, made by the client)
--   BossFxPlay.hit_at(inst, pos)   a `hit` (D-BOSS-46: what a struck fighter shows; rec.id = the element here, its own handle < 0) stands
--       free at the place told from the feet of inst.on (entity index): pos = where he is drawn as it starts. Not drawn without
--   BossFxPlay.place(inst, ring) -> pos, basis, scale | nil   for core/fxplay.lua; ring = the ring's centre (GMod units):
--       a place in boss space needs it (nil: not drawn)
--
-- Over the cap (ours; not expected: his script ends what it starts) the oldest one already told to end goes, then the oldest. With `many`
-- (Axel, eight fighters: 40 columns, 50 hits at once) first a column, then what a hit shows, then as ever; `keep` last of all.
-- How long (EXE): the delay runs first, then the first picture. Not a loop: over
-- after delay + total. A loop: never by time; `tail` after loop_end (a tail nobody measured: its total, GUESS, as the
-- server's core/bossfx.lua). kill: at once. fade: alpha to 0 over n from what it is, then over (EXE); n <= 0: at once.
-- Where (EXE; the bits as core/fxbind.lua):
--   flags bit 0 clear: at a point of boss space: its own offset, start_pos's or set_pos's place instead of it
--   bit 0: on its bone, turned by it. + bit 1: until its delay has run, then it stays. + bit 2: its offset is laid out by
--   the bone, its turn is the world's
--   start, start_pos and limit have no owner: at a point in the world's axes, whatever the flags (the owner argument of
--   EXE is 0 in EXE); as the server's core/bossfx.lua OWNED
--   set_pos / set_rot do nothing on one that follows (KH2 writes both again every frame); set_scale stays (written once)
-- A recording holds the row's offset, turn and scale already. So nothing is multiplied by row.scale; a new place or scale
-- only replaces what is in the recording (row.off, row.scale), about the effect's own origin.
-- flags 0x10000 (his Keyblade ribbons 19 / 20, scale {0, 0, 0}): EXE gives such an effect two world points and
-- EXE fills them each frame from the bones at row +0x40 / +0x42, with off and rot as the two points' own offsets
-- (row +0x4C set). The ribbon is made from the points: the row's scale sizes nothing.
local FxBind, Units, Finish, Down
if include then
	Down = include("kh2sora/core/soradown.lua")
	FxBind = include("kh2sora/core/fxbind.lua")
	Finish = include("kh2sora/core/bossfinish.lua")
	Units = include("kh2sora/core/units.lua")
else
	Down = require("kh2sora.core.soradown")
	FxBind = require("kh2sora.core.fxbind")
	Finish = require("kh2sora.core.bossfinish")
	Units = require("kh2sora.core.units")
end
local floor, max, min, sin, cos = math.floor, math.max, math.min, math.sin, math.cos

local BossFxPlay = {}

BossFxPlay.CAP = 64 -- live instances per boss (ours)
BossFxPlay.RIBBON = 0x10000 -- EXE (header)
BossFxPlay.DEATH = 2 -- DATA: the element every enemy's act "dead" binds on it (its shards, its heart); a boss's 2 is something else
BossFxPlay.DEAD, BossFxPlay.DEAD_FADE = 4, 4 -- how many of those live, over all enemies; the oldest fades over so many GFR (EXE)
BossFxPlay.VIEW = 0x20000 -- (on_view)
local EPS = 1e-4 -- GFR: 0.1 s of server time must read as 6 GFR, not 5.9999999
local NONE = {}
local Net -- the ops: core/bossfxnet.lua's list
if include then Net = include("kh2sora/core/bossfxnet.lua") else Net = require("kh2sora.core.bossfxnet") end
local NAME, OP = Net.NAME, Net.OP
local START = { start = true, start_pos = true, bind = true, bind_other = true, limit = true, motion = true, death = true, hit = true }
local OWNED = { bind = true, bind_other = true, motion = true, death = true } -- the others have no owner (header)

local function bit_of(row, b) return floor((row.flags or 0) / b) % 2 == 1 end
local function tail_of(row) return row.tail or row.total or 0 end

function BossFxPlay.on_view(row) return bit_of(row, BossFxPlay.VIEW) end

function BossFxPlay.view_axes(row, R, U, F)
	local k = row.bound == true and 1 or -1 -- a tied element's recording has (x, -y, -z) of KH2's (EXE: x = right, y = down, z = ahead), the others' (-x, -y, z)
	return { x = { x = R.x * k, y = R.y * k, z = R.z * k }, y = U, z = { x = -F.x * k, y = -F.y * k, z = -F.z * k } }
end

local FAR = 1e9 -- (u, farther than any place)
function BossFxPlay.draw_key(layer, view, depth)
	if layer and layer > 0 then return layer % 2 == 1 and FAR - (layer + 1) / 2 or layer / 2 end
	return view and 0 or depth
end

function BossFxPlay.new(cap, many, keep) return { cap = cap or BossFxPlay.CAP, recs = {}, live = {}, by = {}, many = many, keep = keep, fresh = 0, round = {} } end

function BossFxPlay.push(q, rec)
	local r = q.recs
	local i = #r
	while i > 0 and r[i].t > rec.t do i = i - 1 end
	table.insert(r, i + 1, rec)
end

function BossFxPlay.due(q, t)
	local r = q.recs
	if not r[1] or r[1].t > t then return NONE end
	local out, keep = {}, {}
	for _, rec in ipairs(r) do
		if rec.t <= t then out[#out + 1] = rec else keep[#keep + 1] = rec end
	end
	q.recs = keep
	return out
end

function BossFxPlay.map(q, handle) return q.by[handle] end

local function remove(q, inst)
	inst.over = true
	if inst.fresh then inst.fresh, q.fresh = nil, q.fresh - 1 end
	if q.by[inst.handle] == inst then q.by[inst.handle] = nil end
	for i, v in ipairs(q.live) do
		if v == inst then table.remove(q.live, i) break end
	end
end

function BossFxPlay.drop_all(q)
	local n = #q.live
	for _, inst in ipairs(q.live) do inst.over = true end
	q.recs, q.live, q.by, q.fresh, q.round = {}, {}, {}, 0, {}
	return n
end

-- D-BOSS-651: his farewell is a scene of its own, for which KH2 loads the room anew: nothing of the fight is left in it (FOOTAGE, all four). What was there or due
-- before t0 goes, but for the scene's own cubes -> how many
function BossFxPlay.anew(q, t0)
	local n = 0
	local function old(id, t) return id ~= BossFxPlay.ENDING and t < t0 - EPS end
	for i = #q.recs, 1, -1 do if old(q.recs[i].id, q.recs[i].t) and START[NAME[q.recs[i].op]] then table.remove(q.recs, i) end end
	for i = #q.live, 1, -1 do
		local inst = q.live[i]
		if old(inst.id, inst.t0) then
			inst.over = true
			remove(q, inst)
			n = n + 1
		end
	end
	return n
end

-- he goes: what fighters he struck show goes on without him (D-BOSS-46), also what is still to start -> a queue of its own | nil.
-- KH2 keeps him and all his effects when Sora falls (EXE: no commands, the music out); here he is gone
-- mob: an enemy. Its script takes the body away 31 frames after the blow; its shards and heart (60 or 90 GFR, DATA) play to their end
-- where they were (FOOTAGE: Creeper 8012.1 to 8012.8 s, Large Body's heart 902.0 to 902.4 s)
function BossFxPlay.hits_left(q, mob)
	local n = BossFxPlay.new(q.cap)
	for _, rec in ipairs(q.recs) do
		if Net.NAME[rec.op] == "hit" or rec.burn then n.recs[#n.recs + 1] = rec end
	end
	for i = #q.live, 1, -1 do
		local inst = q.live[i]
		local dead = mob and inst.id == BossFxPlay.DEATH and inst.tied
		if dead then inst.tied, inst.lost = false, not inst.origin end -- (never drawn: nowhere)
		if inst.on or inst.burn or dead then
			table.remove(q.live, i)
			q.by[inst.handle] = nil
			table.insert(n.live, 1, inst)
			n.by[inst.handle] = inst
		end
	end
	return (n.recs[1] or n.live[1]) and n or nil
end

-- GFR of effect time in the first g GFR of the finish scene (the sum of BossFinish.scale; the burst's without the freeze)
local function in_scene(g, burst)
	return Finish.game(g) + (burst and min(g, Finish.FREEZE_END) or 0)
end
BossFxPlay.ENDING = 250 -- core/bossending.lua FX
-- D-BOSS-83: he has beaten the last fighter at t0: everything of his goes on at the game over event's speed (core/soradown.lua)
function BossFxPlay.slow(q, t0) q.scene = q.scene or { t0 = t0 } end
function BossFxPlay.age(inst, t, scene)
	local t0 = inst.t0
	if inst.id == BossFxPlay.ENDING then return max(0, (t - t0) * 60) end -- (D-BOSS-604: the farewell is after the finish scene, at full speed again)
	if type(scene) == "table" then
		local s = scene.t0
		return max(0, (min(t, s) - min(t0, s)) * 60 + Down.game((t - s) * 60) - Down.game((t0 - s) * 60))
	end
	if not scene or t <= scene then return max(0, (t - t0) * 60) end
	local burst = inst.type == 3
	return max(0, (scene - min(t0, scene)) * 60 + in_scene((t - scene) * 60, burst) - in_scene(max(0, t0 - scene) * 60, burst))
end

local function alpha_at(inst, g)
	local f = inst.fade
	if not f then return 1 end
	return max(0, f.a * (1 - (g - f.g) / f.n))
end

local function over(inst, g)
	local row = inst.row
	if inst.fade and g >= inst.fade.g + inst.fade.n - EPS then return true end
	if row.loop then return inst.ended ~= nil and g >= inst.ended + (inst.born or tail_of(row)) - EPS end
	return g >= (row.delay or 0) + (row.total or 0) - EPS
end

function BossFxPlay.sweep(q, t)
	local n = 0
	for i = #q.live, 1, -1 do
		local inst = q.live[i]
		if over(inst, BossFxPlay.age(inst, t, q.scene)) then
			remove(q, inst)
			n = n + 1
		end
	end
	return n
end

-- by time alone, so every client answers a set_pos the same way, whether it has stood it yet or not
local function follows(inst, g)
	return inst.tied and not (bit_of(inst.row, 2) and g >= (inst.row.delay or 0) - EPS)
end

local function out(q, old, inst, why)
	remove(q, inst)
	inst.why = why
	old[#old + 1] = inst
end
-- which goes first when there is no room (header)
local function worth(q, v)
	if q.keep and q.keep[v.id] then return 5 end
	if q.many and q.many[v.id] then return 1 end
	if q.many and (v.on or v.burn) then return 2 end
	return (v.ended or v.fade) and 3 or 4
end
local function room(q, old, most)
	while #q.live - q.fresh > most do -- (the fresh ones are not chosen yet)
		local gone, least
		for _, v in ipairs(q.live) do
			local w = not v.fresh and worth(q, v)
			if w and (not least or w < least) then gone, least = v, w end
		end
		out(q, old, gone, "full")
	end
end

BossFxPlay.ROUND = 29 -- GFR: his columns' watcher waits 30 between two (DATA his script)
function BossFxPlay.few(q, x, z)
	if q.fresh == 0 then return NONE end
	local old, new, last = {}, {}, -math.huge
	for _, inst in ipairs(q.live) do
		if inst.fresh then
			local at = inst.at or NONE
			local s = { t = inst.t0, id = inst.id, d = ((at[1] or 0) - x) ^ 2 + ((at[3] or 0) - z) ^ 2, x = at[1] or 0, z = at[3] or 0, inst = inst }
			new[#new + 1], q.round[#q.round + 1], last = s, s, max(last, s.t)
		end
	end
	for _, s in ipairs(new) do
		local n, me = 0, false
		for _, o in ipairs(q.round) do
			if o == s then me = true
			elseif o.id == s.id and math.abs(o.t - s.t) * 60 < BossFxPlay.ROUND then
				local d = (o.x - x) ^ 2 + (o.z - z) ^ 2
				if d < s.d or d == s.d and not me then n = n + 1 end
			end
		end
		if n >= q.many[s.id] then out(q, old, s.inst, "far") else s.inst.fresh = nil end
	end
	q.fresh = 0
	for i = #q.round, 1, -1 do
		q.round[i].inst = nil
		if (last - q.round[i].t) * 60 >= BossFxPlay.ROUND then table.remove(q.round, i) end
	end
	room(q, old, q.cap)
	return old
end

local function start(q, rec, kind, row)
	local old = {}
	if q.by[rec.handle] then out(q, old, q.by[rec.handle], "reused") end
	local fresh = q.many ~= nil and q.many[rec.id] ~= nil
	if #q.live >= q.cap then BossFxPlay.sweep(q, rec.t) end -- (several records in one frame: what is over makes room)
	if not fresh then room(q, old, q.cap - 1) end
	local inst = { handle = rec.handle, id = rec.id, row = row, t0 = rec.t, kind = kind, type = kind == "death" and 3 or 0,
		late = rec.late } -- (told to who came later: core/bossfxnet.lua)
	inst.tied = row.bound == true and OWNED[kind] == true
	inst.owned = inst.tied or BossFxPlay.on_view(row) and OWNED[kind] == true -- stays when it is unbound: it stands on the bone once at least
	if kind == "bind_other" then
		inst.other = rec.ent
		inst.nobody = (rec.ent or 0) == 0 -- the other one is not known: drawn nowhere
		inst.burn = rec.burn -- (it is the struck fighter's: hits_left)
	end
	if kind == "hit" then
		inst.on, inst.way, inst.rot = rec.ent, { rec.x, rec.y, rec.z }, { 0, -math.rad((rec.yaw or 0) * 360 / 256) }
	elseif not inst.owned then
		local o = row.off or NONE
		if rec.rx then inst.rot = { rec.rx, rec.ry } end -- (a shot that met the map: turned to it)
		inst.at = kind == "start_pos" and { rec.x, rec.y, rec.z } or { o[1] or 0, o[2] or 0, o[3] or 0 }
	end
	if fresh then inst.fresh, q.fresh = true, q.fresh + 1 end
	q.live[#q.live + 1], q.by[rec.handle] = inst, inst
	return inst, "start", old
end

function BossFxPlay.step(q, rec, el)
	local kind = NAME[rec.op]
	if kind == "death" then q.scene = q.scene or rec.t end -- also when this build has no such element
	if START[kind] then
		local row = el and el[rec.id]
		if not row then return nil end
		return start(q, rec, kind, row)
	end
	if kind == "se" or kind == "voice" or kind == "light" or kind == "face" then return nil end -- (their handle is no effect's, but may be the same number)
	local inst = q.by[rec.handle]
	if not inst then return nil end
	local g = BossFxPlay.age(inst, rec.t, q.scene)
	if kind == "kill" then
		remove(q, inst)
		return inst, "kill"
	elseif kind == "loop_end" or kind == "loop_end_kill" then
		if inst.row.loop and not inst.ended then -- (the flag is only read for a loop: EXE)
			inst.ended, inst.born = g, g < 1 and q.born and q.born[inst.id] or nil
		end
		return inst, "cut"
	elseif kind == "fade" then
		if not (rec.n and rec.n > 0) then
			remove(q, inst)
			return inst, "kill"
		end
		inst.fade = { g = g, n = rec.n, a = alpha_at(inst, g) }
		return inst, "cut"
	elseif kind == "unbind" then
		if inst.tied then inst.freed = rec.t end
		inst.tied = false
		return inst, "unbind"
	end
	if kind == "set_scale" then
		inst.size = { rec.x, rec.y, rec.z }
	elseif kind == "set_color" then
		inst.color = { rec.x, rec.y, rec.z, rec.w }
	elseif follows(inst, g) then
		return nil
	elseif kind == "set_pos" then
		inst.at = { rec.x, rec.y, rec.z }
	elseif kind == "set_rot" then
		inst.rot = { rec.x, rec.y }
	end
	return inst, "set"
end

-- the frame a loop shows at p GFR after its first picture: the recording holds the first round and then steady ones
-- (builder/gmod/fxdata.py BOSS_ROUNDS: 2 x total frames, the delay's empty ones among them), so it goes round in its last
-- `total` frames; a recording shorter than one round goes round in all of it
local function loop_frame(p, total, n)
	if p < n - EPS then return p end
	if total > 0 and n >= total then return n - total + max(0, p - n) % total end
	return p % n
end

function BossFxPlay.motion_start(q, t)
	local out = {}
	for _, inst in ipairs(q.live) do
		local row = inst.row
		if inst.tied and not inst.off and bit_of(row, 0x20) then
			inst.off = true
			if bit_of(row, 0x80) then
				out[#out + 1] = { op = OP.loop_end_kill, handle = inst.handle, t = t }
			elseif bit_of(row, 0x40) then
				out[#out + 1] = { op = OP.fade, handle = inst.handle, t = t, n = row.fade or 0, free = true }
			end
		end
	end
	return out
end

function BossFxPlay.picture(inst, t, scene, frames, tail, turn)
	local row, g = inst.row, BossFxPlay.age(inst, t, scene)
	local p = g - (row.delay or 0)
	if p < -EPS or over(inst, g) then return nil end
	local a = alpha_at(inst, g)
	if inst.ended then
		local since = g - inst.ended
		if tail then
			local f = tail.at + since
			if f >= tail.frames then return nil end
			return "tail", f, a
		end
		a = a * (1 - since / max(tail_of(row), EPS)) -- no recorded end (GUESS): the loop goes on and fades out over the tail
	end
	if (frames or 0) < 1 then return nil end
	-- the recorder waited the delay out as well: its empty frames come first (DATA: frame 0 of all 109 bound elements is empty)
	local d = row.delay or 0
	if row.loop and frames > d then return "main", d + loop_frame(max(0, p), turn or row.total or 0, frames - d), a end
	if g >= frames then return nil end
	return "main", g, a
end

local LOOKS = setmetatable({}, { __mode = "k" }) -- [row.look] = its colours as {r, g, b, a} (once: a ribbon asks every drawn frame)
local function looks(look)
	local l = LOOKS[look]
	if not l then
		l = {}
		for i, e in ipairs(look) do l[i] = { e[2], e[3], e[4], e[5] } end
		LOOKS[look] = l
	end
	return l
end

function BossFxPlay.ribbon_look(inst, t, scene, band)
	local g = BossFxPlay.age(inst, t, scene)
	if g < (inst.row.delay or 0) - EPS or over(inst, g) then return nil end
	local c = band.color
	if band.look then
		local n = 1
		for i, e in ipairs(band.look) do if e[1] <= g + EPS then n = i end end
		c = looks(band.look)[n]
	end
	if inst.ended then
		local i = floor((g - inst.ended + 1 + EPS) / 2) -- KH2 steps its colour every 2 GFR
		if i > 0 then c = band.tail and band.tail[i] end
	end
	return c, alpha_at(inst, g) * (c and c[4] or 255) / 255
end

-- ---- where ----
local KHCM = Units.KHCM_PER_UNIT
local WORLD = FxBind.root(FxBind.WORLD_YAW) -- KH2's axes in boss space: GMod x = KH z, y = -KH x, z = -KH y (core/ring.lua)

-- a bound element's recording holds (x, -y, -z) of KH2's point, the others' (-x, -y, z) (builder/gmod/fxdata.py)
local function bound_style(row) return row.bound == true and not bit_of(row, 4) end
local function held(row, x, y, z)
	if bound_style(row) then return x, -y, -z end
	return -x, -y, z
end
-- KH2 turns x (rx), then y (ry), EXE; z is always 0 (effect_set_dir EXE) -> the recording's axes in GMod
local function turned(row, rx, ry)
	local s, c, sy, cy = sin(rx), cos(rx), sin(ry), cos(ry)
	local function gm(x, y, z, k) return { x = k * z, y = -k * x, z = -k * y } end
	local kx, _, kz = held(row, 1, 0, 1)
	return { x = gm(cy, 0, -sy, kx), y = gm(sy * s, c, cy * s, -1), z = gm(sy * c, -s, cy * c, kz) }
end
local function along(p, b, x, y, z, k)
	k = k / KHCM
	local X, Y, Z = b.x, b.y, b.z
	return { x = p.x + k * (X.x * x + Y.x * y + Z.x * z), y = p.y + k * (X.y * x + Y.y * y + Z.y * z),
		z = p.z + k * (X.z * x + Y.z * y + Z.z * z) }
end

function BossFxPlay.wants_bone(inst, t, scene)
	if inst.lost or inst.nobody or not inst.owned then return false end
	return not inst.origin or BossFxPlay.on_view(inst.row) or follows(inst, BossFxPlay.age(inst, t, scene))
end

function BossFxPlay.stood(inst, t)
	if bit_of(inst.row, 2) then t = min(t, inst.t0 + max(0, (inst.row.delay or 0) - 1) / 60) end
	return inst.freed and min(t, inst.freed) or t
end

function BossFxPlay.unseen(q, hidden, ent)
	local out = NONE
	for _, inst in ipairs(q.live) do
		if inst.owned and not (inst.origin or inst.lost or inst.nobody or BossFxPlay.on_view(inst.row)) and (bit_of(inst.row, 2) or not inst.tied)
			and (not hidden or hidden(ent, inst)) then
			inst.lost = true
			if out == NONE then out = {} end
			out[#out + 1] = inst
		end
	end
	return out
end

function BossFxPlay.stand(inst, pos, basis)
	local row = inst.row
	local o = not bit_of(row, BossFxPlay.RIBBON) and row.off or NONE
	-- the effect's own origin: the offset on the bone's axes (x, -y, -z), as a tied element's recording has them
	local side = BossFxPlay.on_view(row) and not bound_style(row) and -1 or 1 -- (on_view: the axes of its own recording)
	inst.origin = along(pos, basis, side * (o[1] or 0), -(o[2] or 0), side * -(o[3] or 0), 1)
	inst.basis = bit_of(row, 4) and WORLD or basis
end

function BossFxPlay.hit_at(inst, pos)
	inst.origin = { x = pos.x + inst.way[1], y = pos.y + inst.way[2], z = pos.z + inst.way[3] }
end

function BossFxPlay.place(inst, ring)
	if inst.nobody then return nil end
	local row = inst.row
	local at, p = inst.at, inst.origin
	if at then
		if not ring then return nil end
		p = { x = ring.x + at[3] / KHCM, y = ring.y - at[1] / KHCM, z = ring.z - at[2] / KHCM }
	end
	if not p then return nil end
	local b = inst.rot and turned(row, inst.rot[1], inst.rot[2]) or inst.basis or turned(row, 0, 0)
	if bit_of(row, BossFxPlay.RIBBON) then return p, b, 1 end
	local scale = 1
	local s, s0 = inst.size, row.scale or NONE
	if s then
		local k = {}
		for i = 1, 3 do k[i] = (s0[i] or 1) ~= 0 and s[i] / (s0[i] or 1) or 1 end
		if k[1] == k[2] and k[2] == k[3] then
			scale = k[1]
		else -- not the same each way: in the axes (GUESS: a billboard's own size stays)
			local function long(v, n) return { x = v.x * n, y = v.y * n, z = v.z * n } end
			b = { x = long(b.x, k[1]), y = long(b.y, k[2]), z = long(b.z, k[3]) }
		end
	end
	local o = row.off
	if not o then return p, b, scale end
	local x, y, z = held(row, o[1], o[2], o[3])
	return along(p, b, x, y, z, -scale), b, scale
end

return BossFxPlay
