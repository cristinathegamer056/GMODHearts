-- The boss's effects as the server keeps them (plan 5 Task 2): which starts answer an effect, how long it is active and
-- where it is. Nothing is drawn here; every start is an event for the clients. Pure. Under GMod:
-- include("kh2sora/core/bossfx.lua"); LuaJIT: require("kh2sora.core.bossfx"). It includes neither bossobj.lua nor the
-- calls (they include it); it keeps no state of its own (GMod's include runs the file again for every user).
--
-- The element table o.def.fx.el (gen/boss_<name>.lua, DATA his effect file's PAX rows, builder/boss/paxlife.py):
--   [id] = { loop, total, tail, bone, flags, off = {x, y, z}, delay, fade, ... }   GFR, KH cm (y down)
--
--   BossFx.start(o, id, kind, x, y, z, args) -> handle | 0   kind = start | pos | bind | bind_other | limit | motion |
--       death; x, y, z = where (nil: his place); args = what the event carries after the id and position. 0 and no event
--       when the table has no such id (EXE compares the rows' u16 ids: -1 is never one) or he has no table
--       (obj+0x80 == 0, EXE). The event: { "fx" | "fx_<kind>", id, [x, y, z,] args..., handle =, id = }
--   o.fx[handle] = { id, row, age, ended, until_, type, pos = {x, y, z}, yaw, fresh, tied }   handle = FX0 (his weapons as objects: o.fx0, core/bossally.lua) + 16 n
--       age = GFR since the start; ended = GFR since loop_end (nil: none); until_ = GFR left of a fade (nil: none);
--       type 3 = his death burst, the one that runs through the freeze (EXE), else 0
--       tied = it ends when his next motion starts (motion_start below): flags bit 0 and 0x20 with him as its owner (EXE
--       EXE: a bind, a motion trigger, the death burst; bind_other hangs on the other object's motion,
--       which has none here; start and pos have no owner)
--   BossFx.motion_start(o)     his motion starts (EXE, every start, a slot he does not have too):
--       each tied record, once (EXE): flags 0x80 = loop_end_kill, else 0x40 = a fade over the row's `fade` GFR (DATA
--       PAX row u8 +5) that frees it; an event for each. A gen without `fade`: 0 and one log line
--   BossFx.unbind(r)           obj_effect_unbind: no owner any more, so no motion ends it (EXE +0x50)
--   BossFx.active(r) -> bool   effect_is_active: the render part is there (EXE). It ends (EXE)
--       not a loop: `delay` + `total` GFR after the start (the part exists from the start on; the delay runs first);
--       a loop: never by time; after loop_end no program starts again (EXE) and it ends with the last one: `tail`
--   BossFx.loop_end(r, kill)   the loop-end flag (EXE). kill (EXE) also frees KH2's record at the end; ours
--       always goes then
--   BossFx.kill(o, h)          at once (EXE)
--   BossFx.fade(r, n, free)    alpha to 0 over n GFR from what it is now, then the part is freed; n <= 0: at once. EXE: both
--       forms set bit 0x20000 (EXE free = 0, EXE free = 1), which EXE tests at alpha 0; free only
--       adds bit 0 (the record itself is freed). So is_active turns 0 in both
--   BossFx.set_pos(r, x, y, z) effect_set_pos: replaces the place, offset included (EXE)
--   BossFx.pos(o, r) -> x, y, z   effect_pos: an element on the object itself (bone 0x4000) placed only at the start (flags
--       bit 1) = his place + its offset in his matrix; else the start place (no skeleton here, D-BOSS-12;
--       but one on a bone whose track the gen has, motions[slot].bones: there, moved along that bone's x axis). His matrix (EXE
--       EXE, copied for 0x4000 by EXE, times the row's offset in EXE): x = his left (-cos, 0, sin),
--       y down, z = his BACK (-sin, 0, -cos): Roxas' 71 (0, 0, 918) is 9.18 m behind him.
--       When (fresh = not placed yet): KH2 moves the objects and builds their matrices (task 20000: EXE),
--       then places the new effects (20300: EXE), then runs the magic threads (20500: EXE). So
--       the place is the one after his move of the start frame (BossFx.age). Asked before that (trigger 16's own code): the
--       row's bare offset (EXE writes it there), and so for good when nothing holds it (obj_effect_start, or a row
--       without flags bit 0) until an effect_set_pos
--   BossFx.age(o, gfr)         after his move: places the new ones (above), then one step of every record; the ended ones are dropped (BossObj.tick)
--   BossFx.TAIL_GUESS(row) -> GFR   for a loop whose tail nobody measured: one loop's total. GUESS
--   BossFx.event(o, e)         the event list (core/bossobj.lua BossObj.event)
local BdxVM
if include then BdxVM = include("kh2sora/core/bdxvm.lua") else BdxVM = require("kh2sora.core.bdxvm") end

local BossFx = {}

BossFx.FX0 = BdxVM.SCRATCH + 0x200000
BossFx.ROOT = 0x4000 -- DATA PAX row bone: the object itself (EXE)
BossFx.EVENTS_MAX = 256
-- DATA PAX row flags (EXE)
local BOUND, ONLY_START, TIED, END_FADE, END_LOOP = 1, 2, 0x20, 0x40, 0x80 -- (bit 1: core/fxbind.lua)
local HELD = { bind = true, motion = true, death = true, bind_other = true } -- the starts with an object to hang on
local OWNED = { bind = true, motion = true, death = true } -- the starts with him as the owner
local function flag(row, b) return (row.flags or 0) % (2 * b) >= b end

local function log(o, s) if o.vm then o.vm.log(s) end end

function BossFx.event(o, e)
	local ev = o.events
	if #ev >= BossFx.EVENTS_MAX then
		table.remove(ev, 1)
		o.events_dropped = (o.events_dropped or 0) + 1
		if o.events_dropped == 1 then log(o, "BDX events full") end
	end
	ev[#ev + 1] = e
end

function BossFx.start(o, id, kind, x, y, z, args)
	local fx = o.def and o.def.fx
	local row = fx and fx.el and fx.el[id]
	if not row then return 0 end
	o.fx_n = (o.fx_n or 0) + 1
	local h = (o.fx0 or BossFx.FX0) + 16 * o.fx_n
	x, y, z = x or o.pos.x, y or o.pos.y, z or o.pos.z
	o.fx = o.fx or {}
	local fresh = "never" -- placed by: "his" move | "other" (another object: its place at the start) | "never" (a script only)
	if HELD[kind] and flag(row, BOUND) then fresh = OWNED[kind] and "his" or "other" end
	if kind == "pos" then fresh = nil end
	o.fx[h] = { id = id, row = row, age = 0, ended = nil, until_ = nil, type = kind == "death" and 3 or 0,
		pos = { x, y, z }, yaw = kind ~= "pos" and o.dir or nil, fresh = fresh,
		tied = OWNED[kind] and flag(row, BOUND) and flag(row, TIED) or nil } -- start_pos writes over the offset (EXE)
	local e = { kind == "start" and "fx" or "fx_" .. kind, id, handle = h, id = id }
	if kind == "pos" then e[3], e[4], e[5] = x, y, z end
	for _, v in ipairs(args or {}) do e[#e + 1] = v end
	BossFx.event(o, e)
	return h
end

function BossFx.TAIL_GUESS(row) return row.total end

function BossFx.active(r)
	if not r or (r.until_ and r.until_ <= 0) then return false end
	local row = r.row
	if not row.loop then return r.age < (row.delay or 0) + row.total end
	return not r.ended or r.ended < (row.tail or BossFx.TAIL_GUESS(row))
end

function BossFx.loop_end(r) r.ended = r.ended or 0 end
function BossFx.kill(o, h) if o.fx then o.fx[h] = nil end end
function BossFx.fade(r, n) r.until_ = n end
function BossFx.set_pos(r, x, y, z) r.pos, r.yaw, r.fresh = { x, y, z }, nil, nil end

function BossFx.unbind(r) r.tied = nil end

function BossFx.motion_start(o)
	local hs = {}
	for h, r in pairs(o.fx or {}) do if r.tied then hs[#hs + 1] = h end end
	table.sort(hs)
	for _, h in ipairs(hs) do
		local r = o.fx[h]
		local row = r.row
		r.tied = nil
		if flag(row, END_LOOP) then
			BossFx.loop_end(r, true)
			BossFx.event(o, { "fx_loop_end_kill", h, handle = h, id = r.id })
		elseif flag(row, END_FADE) then
			if not row.fade and not o.fx_nofade then
				o.fx_nofade = true
				log(o, "BOSS fx no fade frames id=" .. r.id .. " (rebuild)")
			end
			local n = row.fade or 0
			BossFx.fade(r, n, true)
			BossFx.event(o, { "fx_fade", h, n, 1, handle = h, id = r.id })
		end
	end
end

function BossFx.pos(_, r)
	local p, row = r.pos, r.row
	local off = row.off or { 0, 0, 0 }
	if r.fresh then return off[1], off[2], off[3] end
	if not (r.yaw and row.bone == BossFx.ROOT and flag(row, ONLY_START)) then return p[1], p[2], p[3] end
	local s, c = math.sin(r.yaw), math.cos(r.yaw)
	return p[1] - c * off[1] - s * off[3], p[2] + off[2], p[3] - c * off[3] + s * off[1] -- EXE
end

function BossFx.age(o, gfr)
	for h, r in pairs(o.fx or {}) do
		if r.fresh == "his" then
			local x, y, z = nil, nil, nil
			local m = o.motions and o.motion and o.motions[o.motion.slot]
			if o.bone_point and m and m.bones and m.bones[r.row.bone] then x, y, z = o.bone_point(o, r.row.bone, r.row.off and r.row.off[1] or 0, 1) end -- (BossObj.key_point: a bone whose way is known)
			r.pos, r.yaw = { x or o.pos.x, y or o.pos.y, z or o.pos.z }, o.dir
		end
		if r.fresh ~= "never" then r.fresh = nil end
		r.age = r.age + gfr
		if r.until_ then r.until_ = r.until_ - gfr end
		if r.ended then
			r.ended = r.ended + gfr
			if r.row.loop and not r.row.tail then
				o.fx_guess = o.fx_guess or {}
				if not o.fx_guess[r.id] then
					o.fx_guess[r.id] = true
					log(o, "BOSS fx tail guess id=" .. r.id)
				end
			end
		end
		if not BossFx.active(r) then o.fx[h] = nil end
	end
end

return BossFx
