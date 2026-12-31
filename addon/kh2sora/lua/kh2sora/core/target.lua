-- KH2 targeting (pure): the auto target, the R1 lock (pick / toggle / keep / switch) and the combo context the attack pick
-- consumes. Ported from Dusklight Hearts core\autoface.hpp + lockon.{hpp,cpp} (read-only); the KH2 numbers are Params rows.
-- Under GMod: local Target = include("kh2sora/core/target.lua").
--   candidate c = { id, x, y, z (part centre, KH cm, y up), r (radius), h (half height), alive, kind, ent? }
--     up = how high that centre is over the object's own place (bosses and orbs; nil = h, a box that stands on it: core/trinity.lua)
--     noauto = only the lock-on button takes it, never the auto target (a boss's script: EXE)
--     afar = no distance is too far for the lock-on: neither lockRange nor lockRelease is asked (EXE: +0x6C8 bit 10, every boss of KH2; D-BOSS-672)
--     kind "prop" is never a target. alive == false, a nil / non-table row or a c.ent that is not valid is skipped (a gone
--     target never errors). `sora` = { x, y, z } at the FEET. face / yaw = atan2(x, z) (core/loco.lua); right = INcreasing yaw
--     (core/movemath.lua: +x is the right of +z; Dusklight's TP frame is the mirror, where right is decreasing: task 11
--     measured the Dusklight sign live in GMod: a flick right picked the target on the screen's LEFT).
--   Target.usable(c) -> bool                    such a row: neither a prop nor dead nor gone
--   Target.surface(c, sora)                      |centre - Sora's point| - r; Sora's point = feet + soraPartUp (EXE)
--   Target.auto(cands, sora, face, prev_id, hold, window, gfr, range, time, down) -> id | nil, hold   (EXE, hold EXE)
--     hold = GFR left (0 = none); window = a turn window ran last step: refills it to autoTime; while it runs (-gfr per
--     call, default 2) the previous target is kept if it is still a candidate; else the search runs again every call.
--   Target.lock_toggle(state, cands, auto_id, sora, range) -> lock_id | nil   state = { id } is mutated (EXE)
--     range here and in switch, release in keep: nil = KH2's lockRange / lockRelease (BStance.lock_cm: the stance slider)
--   Target.keep(state, cands, sora, release) -> bool   false (and the caller drops the lock) when gone / dead / surface > lockRelease
--   Target.switch(cands, cur_id, dir, sora, range) -> id | nil   dir +1 right / -1 left, smallest positive angle (EXE)
--   Target.combo_ctx(cands, sora, face, lock_id) -> { targets = { {dist, dy, cos, h, locked} }, lock = index | nil }
--     the shape core/combo.lua reads; cos is measured from the PICK DIRECTION (the lock if there is one, else `face`).
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Target = {}

local function P(k)
	return Params[k].value
end

local function wrap(a)
	while a > math.pi do a = a - 2 * math.pi end
	while a <= -math.pi do a = a + 2 * math.pi end
	return a
end

-- a usable target row (not a prop, alive, entity not NULL)
local function ok(c)
	if type(c) ~= "table" or c.kind == "prop" or c.alive == false then return false end
	local e = c.ent
	if e ~= nil and e.IsValid and not e:IsValid() then return false end
	return true
end

Target.usable = ok -- (core/trinity.lua)

local function find(cands, id)
	if id == nil then return nil end
	for i = 1, #cands do
		local c = cands[i]
		if ok(c) and c.id == id then return c, i end
	end
	return nil
end

function Target.surface(c, sora)
	local dx, dz = c.x - sora.x, c.z - sora.z
	local dy = c.y - (sora.y + P("soraPartUp"))
	return math.sqrt(dx * dx + dy * dy + dz * dz) - (c.r or P("tgtR"))
end

local function score(c, sora, face)
	local dx, dz = c.x - sora.x, c.z - sora.z
	local hd = math.sqrt(dx * dx + dz * dz)
	local cosang = hd > 0 and (dx * math.sin(face) + dz * math.cos(face)) / hd or 1
	local up = c.y - sora.y
	return (hd + math.abs(up) * P("autoHAdj")) * ((1 - cosang) * 0.5 * (1 - P("autoInner")) + 0.25), hd, up
end

local function search_auto(cands, sora, face, range, down)
	local best, bs
	for i = 1, #cands do
		local c = cands[i]
		if ok(c) and not c.noauto then
			local s, hd, up = score(c, sora, face)
			local h = c.h or 0
			if up <= P("autoUp") + h and up >= -((down or P("autoDown")) + h) and hd - (c.r or P("tgtR")) <= (range or P("autoRange")) then
				if best == nil or s < bs then best, bs = c.id, s end
			end
		end
	end
	return best
end

-- range (master task 7): the form's autoRange (KH cm), nil = Params; time (wisdom task 5): the form's autoTime (GFR), nil = Params;
-- down (formroot): the form's autoDown (KH cm), nil = Params
-- Ours (D-GC-11): whom Retaliating Slash goes to with no lock and no auto target (a high throw leaves its height): the nearest in the carry's reach
function Target.near(cands, sora)
	local best, bd
	for _, c in ipairs(cands) do
		local dx, dy, dz = c.x - sora.x, c.y - sora.y, c.z - sora.z
		local d = dx * dx + dy * dy + dz * dz
		if ok(c) and not c.noauto and (best == nil or d < bd or d == bd and c.id < best.id) then best, bd = c, d end
	end
	return best -- (out of reach: Attack.carry says so)
end
function Target.auto(cands, sora, face, prev_id, hold, window, gfr, range, time, down)
	hold = hold or 0
	local prev = prev_id ~= nil and find(cands, prev_id) or nil
	if prev and not prev.noauto then
		if window then hold = time or P("autoTime") end
		if hold > 0 then
			return prev_id, math.max(0, hold - (gfr or 2))
		end
	end
	return search_auto(cands, sora, face, range, down), 0
end

local function nearest(cands, sora, range, only) -- only(c): just those
	local best, bd
	for i = 1, #cands do
		local c = cands[i]
		if ok(c) and (not only or only(c)) then
			local d = Target.surface(c, sora)
			if (c.afar or d <= (range or P("lockRange"))) and (best == nil or d < bd) then best, bd = c.id, d end
		end
	end
	return best
end
Target.nearest = nearest

function Target.lock_toggle(state, cands, auto_id, sora, range)
	if state.id ~= nil then
		state.id = nil
		return nil
	end
	if auto_id ~= nil and find(cands, auto_id) then
		state.id = auto_id
	else
		state.id = nearest(cands, sora, range)
	end
	return state.id
end

function Target.keep(state, cands, sora, release)
	local c = find(cands, state.id)
	return c ~= nil and (c.afar or Target.surface(c, sora) <= (release or P("lockRelease")))
end

local function yaw_of(c, sora)
	return math.atan2(c.x - sora.x, c.z - sora.z)
end

function Target.switch(cands, cur, dir, sora, range)
	local cc = find(cands, cur)
	if cc == nil or dir == nil or dir == 0 then return nil end
	local base = yaw_of(cc, sora)
	local best, ba
	for i = 1, #cands do
		local c = cands[i]
		if ok(c) and c.id ~= cur and (c.afar or Target.surface(c, sora) <= (range or P("lockRange"))) then
			local y = yaw_of(c, sora)
			local a = wrap(dir > 0 and y - base or base - y) -- right = increasing yaw (this frame, task 11 live)
			if a > 0 and (best == nil or a < ba) then best, ba = c.id, a end
		end
	end
	return best
end

function Target.combo_ctx(cands, sora, face, lock_id)
	local list = {}
	for i = 1, #cands do
		if ok(cands[i]) then list[#list + 1] = cands[i] end
	end
	local lock
	for i, c in ipairs(list) do
		if lock_id ~= nil and c.id == lock_id then lock = i end
	end
	local fx, fz = math.sin(face), math.cos(face)
	if lock then
		local l = list[lock]
		local dx, dz = l.x - sora.x, l.z - sora.z
		local hd = math.sqrt(dx * dx + dz * dz)
		if hd > 0 then fx, fz = dx / hd, dz / hd end
	end
	local pc = sora.y + P("soraPartUp")
	local out = {}
	for i, c in ipairs(list) do
		local dx, dz = c.x - sora.x, c.z - sora.z
		local hd = math.sqrt(dx * dx + dz * dz)
		local cos = hd > 0 and (dx * fx + dz * fz) / hd or 1
		if cos > 1 then cos = 1 end
		if i == lock then cos = 1 end
		out[i] = {
			dist = math.max(0, hd - (c.r or P("tgtR"))),
			dy = pc - c.y,
			cos = cos,
			h = c.h or P("tgtUp"),
			locked = i == lock,
		}
	end
	return { targets = out, lock = lock }
end

return Target
