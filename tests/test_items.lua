-- KH2's items as pure rules (items plan task 2): core/items.lua.
local check = require("lib.check")
local Items = require("kh2sora.core.items")
local Abil = require("kh2sora.core.abil")
local Params = require("kh2sora.core.params")

check.run("test_items_rows", function() -- DATA 03system item: id = the index
	local want = { { "Potion", 40, 23, 1 }, { "Hi-Potion", 60, 20, 2 }, { "Ether", 100, 21, 3 }, { "Elixir", 255, 22, 4 },
		{ "Mega-Potion", 40, 242, 1 }, { "Mega-Ether", 100, 243, 3 }, { "Megalixir", 255, 244, 4 } }
	check.eq(#Items.ROWS, 7, "seven")
	for id, w in ipairs(want) do
		local r = Items.ROWS[id]
		check.eq(r.name, w[1]); check.eq(r.value, w[2], w[1]); check.eq(r.cmd, w[3], w[1]); check.eq(r.el, w[4], w[1])
		check.eq(r.mega or false, id >= 5, w[1]); check.eq(r.hp or r.mp, true, w[1])
	end
	check.eq(Items.ROWS[3].hp, nil, "an Ether heals no HP"); check.eq(Items.ROWS[1].mp, nil); check.eq(Items.ROWS[7].mp, true)
end)
check.run("test_items_amount", function()
	check.eq(Items.amount(100, 40, 0), 40, "potion"); check.eq(Items.amount(100, 60, 0), 60, "hi")
	check.eq(Items.amount(30, 40, 1), 18, "boost 150"); check.eq(Items.amount(120, 40, 2), 96, "boost 200")
	check.eq(Items.amount(33, 40, 0), 14, "ceil 13.2"); check.eq(Items.amount(100, 255, 0), 100, "elixir")
	check.eq(Items.amount(100, 40, 9), Items.amount(100, 40, 3), "copies capped"); check.eq(Items.amount(100, 40, -1), 40)
end)
check.run("test_items_heal_odd_max", function()
	check.eq(Items.amount(1, 40, 0), 1, "max 1"); check.eq(Items.heal(150, 100, 40), 150, "overheal kept")
	check.eq(Items.heal(90, 100, 40), 100, "cap"); check.eq(Items.heal(10, 9999, Items.amount(9999, 40, 0)), 4010, "big")
	check.eq(Items.amount(37, 40, 0), 15); check.eq(Items.amount(0, 40, 0), 1, "a broken max still gives 1")
end)
check.run("test_items_decode_bad", function()
	check.eq(Items.encode(Items.decode("1,99,-2,abc,7")), "1,0,0,0,7,0,0,0", "bad ids")
	check.eq(#Items.decode(string.rep("1,", 50)), 8, "cut"); check.eq(Items.encode(Items.decode("")), "0,0,0,0,0,0,0,0", "empty")
	check.eq(Items.encode(Items.decode(nil)), "0,0,0,0,0,0,0,0", "nil")
	check.eq(Items.encode(Items.decode("1.5,nan,inf,1e0, 2 ,0x3")), "0,0,0,0,2,0,0,0", "plain digits only")
	check.eq(Items.encode(Items.decode("1,,2")), "1,0,2,0,0,0,0,0", "an empty entry keeps its place")
	check.eq(Items.encode(Items.decode(Items.DEFAULT)), "1,1,1,0,0,0,0,0", "3 Potions")
end)
check.run("test_items_fill", function()
	local st = Items.fill(Items.decode("1,0,2"), 2)
	check.eq(table.concat(st.left, ","), "2,0,2,0,0,0,0,0"); check.eq(table.concat(st.item, ","), "1,0,2,0,0,0,0,0")
	check.eq(Items.fill(Items.decode("1"), 0).left[1], 1, "at least one use"); check.eq(Items.fill(Items.decode("1"), 99).left[1], 9, "at most 9")
end)
check.run("test_items_state_string", function()
	local st = Items.fill(Items.decode("1,0,7"), 3); st.left[1] = 0
	check.eq(Items.encode_state(st), "1:0,0:0,7:3,0:0,0:0,0:0,0:0,0:0")
	local b = Items.decode_state(Items.encode_state(st))
	check.eq(b.item[3], 7); check.eq(b.left[3], 3); check.eq(b.left[1], 0); check.eq(#b.item, 8)
	check.eq(Items.decode_state(""), nil, "nothing sent yet"); check.eq(Items.decode_state(nil), nil)
end)

local function ctx(o)
	local c = { on = true, alive = true, grounded = true, busy = false, anti = false, form_ok = true, mp_on = true }
	for k, v in pairs(o or {}) do c[k] = v end
	return c
end
check.run("test_items_gate", function()
	local st = Items.fill(Items.decode("1,3,4,0,2"), 1); st.left[5] = 0
	check.eq(Items.gate(st, 1, ctx()), 1, "potion"); check.eq(Items.gate(st, 2, ctx()), 3, "ether")
	local function why(slot, o) local i, w = Items.gate(st, slot, ctx(o)); check.eq(i, nil); return w end
	check.eq(why(1, { on = false }), "off"); check.eq(why(1, { alive = false }), "dead"); check.eq(why(1, { anti = true }), "anti")
	check.eq(why(1, { form_ok = false }), "form"); check.eq(why(1, { grounded = false }), "air"); check.eq(why(1, { busy = true }), "busy")
	check.eq(why(5), "empty", "used up"); check.eq(why(4), "empty", "empty slot")
	for _, s in ipairs({ 0, 9, -1, 1.5, "x" }) do check.eq(why(s), "empty", "slot " .. tostring(s)) end
	check.eq(select(2, Items.gate(st, nil, ctx())), "empty"); check.eq(select(2, Items.gate(nil, 1, ctx())), "empty", "no slots yet")
	check.eq(why(2, { mp_on = false }), "nomp"); check.eq(why(1, { on = false, alive = false }), "off", "the order")
end)
check.run("test_items_gate_full", function() -- EXE: nobody asks for HP or MP below the max
	local st = Items.fill({ 1, 5, 3, 4, 7, 6 }, 1)
	for slot, id in ipairs({ 1, 5, 3, 4, 7, 6 }) do
		check.eq(Items.gate(st, slot, ctx({ hp = 100, max = 100, mp = 100, mpmax = 100 })), id, "full HP and MP, slot " .. slot)
	end
	check.eq(Items.gate(st, 4, ctx({ mp_on = false })), 4, "an Elixir heals HP without magic")
	check.eq(select(2, Items.gate(st, 6, ctx({ mp_on = false }))), "nomp", "no MP on this server")
end)
check.run("test_items_task_motion", function() -- the use comes from the motion's own frame, never from a clock
	local t = Items.task_new(1, 1)
	check.eq(Items.task_motion(t, true, 0), nil); check.eq(Items.task_motion(t, true, 16), nil)
	check.eq(Items.task_wait(t, 500, false), nil, "no server time uses the item"); check.eq(t.done, false)
	check.eq(Items.task_motion(t, true, 18), "use", "trigger 6"); check.eq(Items.task_motion(t, true, 20), nil, "once")
	check.eq(Items.task_motion(t, false, 0), nil, "a hit after it changes nothing")
	check.eq(Items.task_wait(t, 12, false), nil); check.eq(Items.task_wait(t, 18, false), "heal", "48"); check.eq(t.done, true)
	check.eq(Items.task_wait(t, 99, false), nil, "once")
	t = Items.task_new(1, 1); check.eq(Items.task_motion(t, true, 19), "use", "a step over the mark")
end)
check.run("test_items_task_hit", function()
	local t = Items.task_new(1, 1); Items.task_motion(t, true, 16)
	check.eq(Items.task_motion(t, false, 2), "cancel", "out of the motion before 18"); check.eq(t.done, true, "over")
	check.eq(Items.task_motion(t, true, 18), nil); check.eq(Items.task_wait(t, 99, false), nil)
end)
check.run("test_items_task_death", function()
	local t = Items.task_new(1, 1); Items.task_motion(t, true, 18)
	check.eq(Items.task_wait(t, 10, true), nil, "dead at 28: still queued")
	check.eq(Items.task_wait(t, 20, true), "fx", "48: effect, no heal"); check.eq(t.done, true, "over")
	check.eq(Items.task_wait(t, 60, false), nil, "never heals")
	t = Items.task_new(1, 1); check.eq(Items.task_wait(t, 1, true), "cancel", "dead before 18: item kept")
	t = Items.task_new(1, 1); Items.task_motion(t, true, 18); Items.task_wait(t, 5, true)
	check.eq(Items.task_wait(t, 25, false), "fx", "alive again (a revive): the task remembers")
end)
check.run("test_items_marks", function()
	local t = Items.task_new(1, 1, "final") -- DATA P_EX100_ULTF.mset slot 36 E110: trigger 6 at 20
	check.eq(Items.task_motion(t, true, 18), nil); check.eq(Items.task_motion(t, true, 20), "use")
	check.eq(Items.task_wait(t, 29, false), nil); check.eq(Items.task_wait(t, 1, false), "heal", "30 GFR after the use")
end)
check.run("test_items_free_from", function() -- DATA: Final's E110 has no range 2
	check.eq(Items.free_from(nil), 36); check.eq(Items.free_from("valor"), 36); check.eq(Items.free_from("final"), 50)
	local Roll, Forms = require("kh2sora.core.roll"), require("kh2sora.core.forms")
	local was = Forms.DEFS[5]; Forms.DEFS[5] = { key = "final" }
	local s = { mode = "item", gfr = 48, form = 5 }; check.eq(Roll.free(s), false, "Final at 48"); s.gfr = 50; check.eq(Roll.free(s), true)
	s.form, s.gfr = 0, 36; check.eq(Roll.free(s), true); s.gfr = 34; check.eq(Roll.free(s), false); Forms.DEFS[5] = was
end)
check.run("test_items_fx_place", function() -- EXE (element 0: collision row type 8), EXE case 0x4009 (1..4: type 9)
	check.eq(Items.FX_HAND, "b085", "his left palm"); check.eq(require("kh2sora.core.params").itemFxHand.value, 10)
	check.eq(Items.fx_up("base"), 105); check.eq(Items.fx_up(nil), 105); check.eq(Items.fx_up("final"), 105)
	check.eq(Items.fx_up("anti"), 70, "P_EX100_HTLF's own row")
end)
check.run("test_items_row_in_the_air", function() -- DATA cmd Flags 51, EXE: greyed, the page and the top row
	local st = Items.fill({ 1, 2 }, 1); st.left[2] = 0
	local r = Items.rows(st, { mp_on = true, grounded = false })
	check.eq(r[1].state, 5); check.eq(r[1].why, "air"); check.eq(r[2].why, "empty")
	local why, dim = Items.top(st, { grounded = false }); check.eq(why, nil, "the page opens in the air (EXE)"); check.eq(dim, true)
	why, dim = Items.top(st, { grounded = true }); check.eq(why, nil); check.eq(dim, false)
end)
check.run("test_items_mp", function() -- EXE, DATA sstm MpToMpDrive 12
	local k, v = Items.mp(20, 100, 0, 100); check.eq(k, "set"); check.eq(v, 100)
	k, v = Items.mp(0, 100, 3000, 100); check.eq(k, "charge"); check.eq(v, 1800, "12 GFR a point")
	k, v = Items.mp(0, 100, 900, 100); check.eq(k, "fill", "the charge is over"); check.eq(v, 100)
	k, v = Items.mp(120, 100, 0, 100); check.eq(v, 120, "never lowered")
end)
check.run("test_items_impulse", function()
	check.eq(Items.slot_of(231), 1); check.eq(Items.slot_of(238), 8)
	for _, n in ipairs({ 0, 100, 230, 239, 241, 248, 255 }) do check.eq(Items.slot_of(n), nil, "impulse " .. n) end
	check.eq(Items.slot_of(nil), nil); check.eq(Items.impulse_of(3), 233)
	for s = 0, 8 do check.eq(Items.unlatch(Items.latch(s)), s, "latch " .. s) end
end)
check.run("test_items_page_rows", function()
	local st = Items.fill({ 1, 2, 0, 3 }, 1); st.left[2] = 0
	local r = Items.rows(st, { mp_on = false })
	check.eq(#r, 3, "filled slots"); check.eq(r[1].id, 1); check.eq(r[3].id, 4, "the slot, not the place")
	check.eq(r[1].state .. "," .. r[2].state .. "," .. r[3].state, "0,6,5", "a used-up row stays: state 6 (EXE)"); check.eq(r[2].why, "empty"); check.eq(r[3].why, "nomp")
	check.eq(r[1].label, "Potion"); check.eq(r[1].count, 1)
	check.eq(Items.rows(st, { mp_on = true }, r) == r, true, "refilled in place"); check.eq(r[3].state, 0)
	check.eq(Items.rows(Items.fill({ 1 }, 3), {}, r)[1].label, "Potion x3"); check.eq(#r, 1, "shrinks")
	check.eq(#Items.rows(nil, {}), 0)
end)
check.run("test_items_top", function() -- the Items row of the root menu: usable, or why not
	local st = Items.fill({ 1 }, 1)
	check.eq(Items.top(st, {}), nil); check.eq(Items.top(st, { anti = true }), "anti"); check.eq(Items.top(nil, {}), "empty")
	check.eq(Items.top(Items.fill({}, 1), {}), "empty", "no rows at all: state 5")
	st.left[1] = 0; local why, dim = Items.top(st, {}); check.eq(why, nil, "all used up: state 1, opens (EXE)"); check.eq(dim, true)
	why, dim = Items.top(Items.fill({ 3 }, 1), { mp_on = false }); check.eq(why, nil); check.eq(dim, true, "all greyed")
end)
check.run("test_items_boost_def", function()
	local d = Abil.DEFS.itemboost
	check.eq(d.item, 411); check.eq(d.stat, 123); check.eq(d.ap, 2)
	local l = Abil.limits({ itemboost = 3 })
	check.eq(l.comboGround, Params.comboGround.value, "no combo sum"); check.eq(l.comboAir, Params.comboAir.value)
end)
check.run("test_items_params", function()
	for _, k in ipairs({ "itemSlots", "itemUse", "itemDelay", "itemFrames", "itemFreeFrom", "itemFreeFinal", "itemUp", "itemMpGfr", "itemSeWait" }) do
		check.eq(Params[k].src:match("^EXE") ~= nil or Params[k].src:match("^DATA") ~= nil or Params[k].src:match("^GUESS") ~= nil, true, k)
	end
	check.eq(Params.itemUse.value + Params.itemDelay.value, 48); check.eq(Params.itemMegaRadius, nil, "EXE: no distance")
end)
