-- KH2's items as pure rules (items plan task 2; spec our notes part B).
-- Under GMod: local Items = include("kh2sora/core/items.lua"). sh_items.lua gates and latches a use, sv_items.lua owns the
-- slots, runs the task and heals, cl_items.lua draws the page and edits the slots.
--   Items.ROWS[id] = { name, value = percent of the max (255 = full), hp / mp = what it heals, mega = the party too,
--     cmd = KH2's command id, el = the system effect shown at the heal } (DATA 03system item / cmd, names DATA sys.bar)
--   Items.decode(str) -> 8 ids (0 = none; anything that is not a plain known id -> 0; more than 8 cut); Items.encode(list) -> str
--   Items.fill(list, uses) -> st = { item = 8 ids, left = 8 counts }: the only thing that raises a count
--   Items.encode_state(st) / decode_state(str): "id:left,.." (NW2 kh2sora_items); nil = no slots
--   Items.gate(st, slot, ctx) -> item | nil, why     ctx = { on, alive, anti, form_ok, grounded, busy, mp_on }; why in this
--     order: off dead anti form air busy empty nomp. Full HP / MP is no reason: KH2 lets him use it and it is gone (EXE the
--     row's state, EXE the start, EXE the task, EXE the heal). Air: DATA 03system cmd Flags 51, EXE with
--     EXE. nomp is ours: no MP pool on this server
--   Items.amount(max, value, copies) -> HP / MP points (copies of Item Boost); Items.heal(hp, max, n) -> the new HP
--   Items.mp(mp, max, charge, gain) -> "set", mp | "charge", GFR left | "fill", max
--   KH2's item task: Items.task_new(slot, item, form key) -> t; two clocks, as in KH2:
--     Items.task_motion(t, on, frame) -> "use" | "cancel" | nil   each Loco step: on = still in this A110, frame = its GFR. "use" = trigger 6
--       is reached (the item is spent); "cancel" = he left the motion before it (the item is kept). So a lag spike's burst of commands
--       uses the item exactly where his own screen did
--     Items.task_wait(t, gfr, dead) -> "heal" | "fx" | "cancel" | nil   the world's clock, gfr a call: itemDelay after the use "heal", or "fx" when
--       he died in between (the effect and the sound only, EXE); dead before the use = "cancel"
--     t.done = over
--   Items.slot_of(impulse) -> 1..8 | nil; Items.impulse_of(slot); Items.latch(slot) -> 4 bools; Items.unlatch(4 bools) -> slot | 0
--   Where KH2 shows the effects: element 0 (an item is used) in his raised left palm, Items.FX_HAND + Params.itemFxHand, and it stays there (EXE
--     EXE); 1..4 (the item's own) Items.fx_up(form key) cm over the origin and bound to him (PAX bind 0x4009, EXE). No bottle in KH2
--   Items.free_from(form key) -> the GFR the motion's free range begins at
--   Items.top(st, ctx) -> why, dim: why = the root's Items row is greyed (state 5): "anti", or "empty" = its page has no row at all; dim = every
--     row is greyed or used up: KH2's state 1, the page opens all the same, in the air too (EXE). Items.rows(st, ctx, out) -> the page's rows, filled slots in
--     order: { id = slot, item, label, count, state = 0 | 5 greyed | 6 used up (EXE: it stays in the list), why }; greyed while ctx.grounded ==
--     false (as the gate's "air")
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local Items = {}

local function P(k) return Params[k].value end
local N = P("itemSlots")

Items.ROWS = {
	{ name = "Potion", value = 40, hp = true, cmd = 23, el = 1 },
	{ name = "Hi-Potion", value = 60, hp = true, cmd = 20, el = 2 },
	{ name = "Ether", value = 100, mp = true, cmd = 21, el = 3 },
	{ name = "Elixir", value = 255, hp = true, mp = true, cmd = 22, el = 4 },
	{ name = "Mega-Potion", value = 40, hp = true, mega = true, cmd = 242, el = 1 },
	{ name = "Mega-Ether", value = 100, mp = true, mega = true, cmd = 243, el = 3 },
	{ name = "Megalixir", value = 255, hp = true, mp = true, mega = true, cmd = 244, el = 4 },
}
Items.SLOTS = N
Items.FULL = 255
Items.DEFAULT = "1,1,1,0,0,0,0,0" -- project decision (s8): 3 Potions (KH2 starts with 3 slots, PUBLIC)
Items.USES_MAX = 9
Items.BOOST_MAX = 3 -- GUESS: the most copies of Item Boost
Items.IMPULSE = 230 -- impulse 231..238 = use slot 1..8 (ours; magic1 work has 241..248, Source's own end at 203)
Items.MARKS = { final = 20 } -- DATA P_EX100_ULTF.mset slot 36 (E110, 50 GFR, no range 2 = free at 50): its trigger 6; every other body Params.itemUse

function Items.decode(str)
	local out, i = {}, 0
	for part in string.gmatch(tostring(str or "") .. ",", "([^,]*),") do
		i = i + 1
		if i > N then break end
		local id = tonumber(string.match(part, "^%s*(%d+)%s*$"))
		out[i] = id and Items.ROWS[id] and id or 0
	end
	for k = #out + 1, N do out[k] = 0 end
	return out
end

function Items.encode(list)
	local out = {}
	for i = 1, N do out[i] = list[i] or 0 end
	return table.concat(out, ",")
end

function Items.uses(n)
	return math.max(1, math.min(Items.USES_MAX, math.floor(tonumber(n) or 1)))
end

function Items.fill(list, uses)
	local st = { item = {}, left = {} }
	for i = 1, N do
		local id = list[i] or 0
		st.item[i], st.left[i] = id, id ~= 0 and Items.uses(uses) or 0
	end
	return st
end

function Items.encode_state(st)
	local out = {}
	for i = 1, N do out[i] = st.item[i] .. ":" .. st.left[i] end
	return table.concat(out, ",")
end

function Items.decode_state(str)
	local st, i = { item = {}, left = {} }, 0
	for id, left in string.gmatch(str or "", "(%d+):(%d+)") do
		i = i + 1
		if i > N then break end
		id = tonumber(id)
		st.item[i], st.left[i] = Items.ROWS[id] and id or 0, tonumber(left)
	end
	return i >= N and st or nil
end

-- EXE: (max x value x boost + 9999) / 10000 whole, boost = 100 + itemUp a copy
function Items.amount(max, value, copies)
	if value == Items.FULL then return math.max(1, max) end
	local boost = 100 + P("itemUp") * math.max(0, math.min(Items.BOOST_MAX, copies or 0))
	return math.max(1, math.floor((max * value * boost + 9999) / 10000))
end

function Items.heal(hp, max, n)
	return math.max(hp, math.min(max, hp + n))
end

-- EXE: MP while MP Charge runs shortens the charge, itemMpGfr a point
function Items.mp(mp, max, charge, gain)
	if charge > 0 then
		local left = charge - gain * P("itemMpGfr")
		if left > 0 then return "charge", left end
		return "fill", max
	end
	return "set", Items.heal(mp, max, gain)
end

function Items.gate(st, slot, c)
	if not c.on then return nil, "off" end
	if not c.alive then return nil, "dead" end
	if c.anti then return nil, "anti" end -- DATA 03system cmd DisableForm bit 6
	if c.form_ok == false then return nil, "form" end
	if not c.grounded then return nil, "air" end -- DATA cmd Flags 51, EXE
	if c.busy then return nil, "busy" end
	local id = st and st.item[slot]
	if not id or id == 0 or (st.left[slot] or 0) <= 0 then return nil, "empty" end
	if not Items.ROWS[id].hp and not c.mp_on then return nil, "nomp" end
	return id
end

-- from this GFR of the motion the stick, jump, roll, attack and the next item are taken
Items.FX_HAND = "b085" -- DATA P_EX100.mdlx (every form's too): collision row type 8, bone 85 = the left palm he raises
function Items.fx_up(form) return form == "anti" and P("itemFxUpAnti") or P("itemFxUp") end
function Items.free_from(form)
	return form == "final" and P("itemFreeFinal") or P("itemFreeFrom")
end

function Items.use_frame(form) return form and Items.MARKS[form] or P("itemUse") end

function Items.task_new(slot, item, form)
	return { slot = slot, item = item, t = 0, use = Items.use_frame(form), used = false, dead = false, done = false }
end

function Items.task_motion(t, on, frame)
	if t.done or t.used then return nil end
	if not on then
		t.done = true
		return "cancel"
	end
	if frame < t.use then return nil end
	t.used = true
	return "use"
end

function Items.task_wait(t, gfr, dead)
	if t.done then return nil end
	if not t.used then
		if not dead then return nil end
		t.done = true
		return "cancel"
	end
	t.dead = t.dead or dead
	t.t = t.t + gfr
	if t.t < P("itemDelay") - 1e-6 then return nil end
	t.done = true
	return t.dead and "fx" or "heal"
end

function Items.slot_of(n)
	local s = (n or 0) - Items.IMPULSE
	return s >= 1 and s <= N and s or nil
end

function Items.impulse_of(slot) return Items.IMPULSE + slot end

function Items.latch(slot)
	return slot % 2 >= 1, slot % 4 >= 2, slot % 8 >= 4, slot >= 8
end

function Items.unlatch(a, b, c, d)
	return (a and 1 or 0) + (b and 2 or 0) + (c and 4 or 0) + (d and 8 or 0)
end

local function rowWhy(r, left, c)
	return left <= 0 and "empty" or (not r.hp and not c.mp_on) and "nomp" or c.grounded == false and "air" or nil
end

function Items.top(st, c)
	if c.anti then return "anti", false end
	local any = false
	for i = 1, st and N or 0 do
		local r = Items.ROWS[st.item[i]]
		if r then
			any = true
			if not rowWhy(r, st.left[i], c) then return nil, false end
		end
	end
	return not any and "empty" or nil, any
end

function Items.rows(st, c, out)
	out = out or {}
	local n = 0
	for i = 1, st and N or 0 do
		local id = st.item[i]
		if id ~= 0 then
			n = n + 1
			local r, e = Items.ROWS[id], out[n] or {}
			out[n] = e
			e.id, e.item, e.count = i, id, st.left[i]
			e.label = e.count > 1 and r.name .. " x" .. e.count or r.name -- GUESS look: KH2 has one item in a slot
			e.why = rowWhy(r, e.count, c)
			e.state = e.why == "empty" and 6 or e.why and 5 or 0
		end
	end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end

return Items
