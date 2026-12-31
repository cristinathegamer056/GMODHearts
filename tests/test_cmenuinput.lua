-- Tests for core/cmenuinput.lua (HUD H2 task 11): who gets each press while KH2's command menu takes input.
local check = require("lib.check")
local CMenu = require("kh2sora.core.cmenu")
local In = require("kh2sora.core.cmenuinput")

local function st(o)
	local s = { form = 0, drive_on = true, drive_rows = { { id = "valor", grey = false } } }
	for k, v in pairs(o or {}) do s[k] = v end
	return s
end

check.run("test_cmenuinput_attack_passes", function()
	for _, k in ipairs({ "confirm", "attack_key", "key_confirm" }) do
		local o = In.route(CMenu.new(), st(), { [k] = true })
		check.eq(o.attack, true, k); check.eq(o.sound, nil, "silent"); check.eq(o.action.kind, "attack", "action")
	end
end)
check.run("test_cmenuinput_confirm_on_drive_no_attack", function()
	local m = CMenu.new(); m.cur = 4
	local o = In.route(m, st(), { attack_key = true })
	check.eq(o.attack, false, "no swing"); check.eq(o.action.kind, "open", "open"); check.eq(o.sound, "submenu", "sound")
	check.eq(o.log, "CMENU open drive", "log")
	o = In.route(m, st(), { confirm = true })
	check.eq(o.action.kind, "drive", "pick"); check.eq(o.action.form, "valor", "valor"); check.eq(o.attack, false, "no swing")
	check.eq(o.sound, "decide", "decide")
end)
check.run("test_cmenuinput_drive_key", function() -- M4: kh2sora_drive_menu
	local m = CMenu.new()
	local o = In.route(m, st(), { key_drive = true })
	check.eq(o.action.kind, "open", "opens"); check.eq(o.sound, "submenu", "sound"); check.eq(o.log, "CMENU open drive", "log")
	o = In.route(m, st(), { key_drive = true }); check.eq(m.page, "top", "again: closes"); check.eq(o.log, "CMENU back", "log")
	o = In.route(m, st({ form = 1 }), { key_drive = true })
	check.eq(o.sound, "cursor", "in a form"); check.eq(o.log, "CMENU move row=revert page=top", "log"); check.eq(o.attack, false, "no swing")
	o = In.route(CMenu.new(), st({ drive_rows = {} }), { key_drive = true })
	check.eq(o.sound, "error", "nothing to open"); check.eq(o.log, "CMENU pick drive ok=0 why=norow", "says why")
end)
check.run("test_cmenuinput_back_eats_jump", function()
	for _, k in ipairs({ "jump_key", "cancel" }) do
		local m = CMenu.new(); m.page = "drive"
		local o = In.route(m, st(), { [k] = true })
		check.eq(o.jump_eaten, true, k .. " eaten"); check.eq(m.page, "top", "closed"); check.eq(o.sound, "cancel", "sound")
		o = In.route(m, st(), { [k] = true })
		check.eq(o.jump_eaten, false, k .. " jumps on the top page"); check.eq(o.sound, nil, "silent")
	end
	for _, k in ipairs({ "left", "key_back" }) do
		local m = CMenu.new(); m.page = "drive"
		local o = In.route(m, st(), { [k] = true })
		check.eq(m.page, "top", k .. " closes"); check.eq(o.log, "CMENU back", "log"); check.eq(o.jump_eaten, false, "no jump there")
	end
end)
check.run("test_cmenuinput_duel_owns_down", function()
	local m = CMenu.new(); local s = st({ slot_owns_down = true })
	local o = In.route(m, s, { down = true })
	check.eq(o.moved, 0, "down declines"); check.eq(m.cur, 1, "cursor still"); check.eq(o.sound, nil, "silent")
	check.eq(o.log, "CMENU down owned=duel_invite", "log")
	o = In.route(m, s, { up = true }); check.eq(o.moved, -1, "up moves"); check.eq(m.cur, 4, "wrapped")
	o = In.route(m, s, { wheel = -1 }); check.eq(o.moved, 1, "the wheel is not the D-pad")
	s.slot_owns_down = false
	check.eq(In.route(m, s, { down = true }).moved, 1, "after the invite")
end)
check.run("test_cmenuinput_wheel", function()
	local m = CMenu.new()
	local o = In.route(m, st(), { wheel = 3 })
	check.eq(o.moved, -3, "up 3"); check.eq(o.sound, "cursor", "one sound"); check.eq(m.cur, 2, "wrapped")
	check.eq(o.log, "CMENU move row=magic page=top", "log")
	check.eq(In.route(m, st(), { key_down = true }).moved, 1, "bound key")
end)
check.run("test_cmenuinput_grey_error", function()
	local m = CMenu.new(); m.cur = 2
	local o = In.route(m, st(), { confirm = true })
	check.eq(o.sound, "error", "error"); check.eq(o.attack, false, "no swing"); check.eq(o.log, "CMENU pick magic ok=0 why=grey", "log")
	check.eq(o.pick, true, "logged without debug")
end)
check.run("test_cmenuinput_right_opens", function()
	local m = CMenu.new()
	check.eq(In.route(m, st(), { right = true }).action, nil, "Attack has no page")
	m.cur = 2; check.eq(In.route(m, st(), { right = true }).sound, nil, "Magic: nothing yet")
	m.cur = 4; check.eq(In.route(m, st({ form = 1 }), { right = true }).action, nil, "Revert has none")
	check.eq(In.route(m, st(), { right = true }).action.kind, "open", "Drive opens")
	check.eq(In.route(m, st(), { right = true }).action, nil, "Right does not pick the form")
end)
check.run("test_cmenuinput_quiet", function() -- the out table is reused: nothing left over from the press before
	local m = CMenu.new(); m.cur = 2; In.route(m, st(), { confirm = true })
	local o = In.route(m, st(), {})
	check.eq(o.action == nil and o.sound == nil and o.log == nil, true, "clean")
	check.eq(o.attack == false and o.jump_eaten == false and o.moved == 0 and o.pick == false, true, "flags")
end)
check.run("test_cmenuinput_move_and_confirm", function() -- one slow frame: the cursor first, then the row under it
	local m = CMenu.new(); m.cur = 3
	local o = In.route(m, st(), { down = true, confirm = true })
	check.eq(o.action.kind, "open", "Drive"); check.eq(o.sound, "submenu", "the action's sound")
end)
-- the held button after its press (latches): what reaches the command
check.run("test_cmenuinput_latch", function()
	local L = {}
	check.eq(In.hold_attack(L, true, false), false, "held since before the menu / a press that opened a page: no swing")
	check.eq(In.hold_attack(L, true, true), true, "an Attack press")
	check.eq(In.hold_attack(L, true, false), true, "still held: as main")
	check.eq(In.hold_attack(L, false, false), false, "released"); check.eq(In.hold_attack(L, true, false), false, "must press again")
	check.eq(In.hold_jump(L, true, false), true, "a jump passes")
	check.eq(In.hold_jump(L, true, true), false, "it closed the page"); check.eq(In.hold_jump(L, true, false), false, "still held: no late jump")
	check.eq(In.hold_jump(L, false, false), false, "released"); check.eq(In.hold_jump(L, true, false), true, "next one jumps")
end)
check.run("test_cmenuinput_off_latch", function() -- M3: the menu goes away (gun out, noclip) with a button held
	local L = { atk = true }
	check.eq(In.off_attack(L, true), true, "never on: passes"); In.off_attack(L, false)
	In.hold_attack(L, true, false) -- a greyed row's confirm
	check.eq(In.off_attack(L, true), false, "still held: the gun does not fire"); check.eq(In.off_attack(L, true), false, "held on")
	check.eq(In.off_attack(L, false), false, "released"); check.eq(In.off_attack(L, true), true, "pressed again: fires")
	check.eq(In.hold_attack(L, true, false), true, "held while the menu comes on: goes on")
	In.hold_attack(L, true, false); check.eq(In.off_attack(L, true), true, "a running attack passes on")
	In.hold_attack(L, false, false); check.eq(In.off_attack(L, true), true, "a fresh press as the gun comes out")
	In.hold_attack(L, true, false); In.hold_attack(L, false, false); In.hold_attack(L, true, false); In.off_attack(L, true)
	check.eq(In.hold_attack(L, true, false), false, "back to the menu, still that press: no swing")
end)

check.run("test_cmenuinput_items", function() -- items plan task 5
	local In, CM = require("kh2sora.core.cmenuinput"), require("kh2sora.core.cmenu")
	local m, st = CM.new(), { form = 0, items_rows = { { id = 2, label = "Potion", state = 0 } } }
	m.cur = 3
	local out = In.route(m, st, { right = true }); check.eq(m.page, "items"); check.eq(out.log, "CMENU open items"); check.eq(out.sound, "submenu")
	out = In.route(m, st, { confirm = true }); check.eq(out.action.kind, "item"); check.eq(out.action.slot, 2); check.eq(out.sound, "decide")
	check.eq(out.attack, false, "no swing"); out = In.route(m, st, { jump_key = true }); check.eq(out.jump_eaten, true); check.eq(m.page, "top")
	m.cur = 3; out = In.route(m, { form = 0 }, { right = true }); check.eq(m.page, "top"); check.eq(out.sound, nil, "greyed: right does nothing")
end)

check.run("test_cmenuinput_magic", function() -- magic task 9
	local s = st({ magic_rows = { { id = "fire", state = 0 }, { id = "cure", state = 5, why = "charge" } } })
	local m = CMenu.new(); m.cur = 2
	local o = In.route(m, s, { right = true })
	check.eq(o.action.kind, "open", "right opens"); check.eq(o.log, "CMENU open magic", "log"); check.eq(o.sound, "submenu", "sound")
	o = In.route(m, s, { confirm = true })
	check.eq(o.action.spell, "fire", "pick"); check.eq(o.sound, "decide", "decide"); check.eq(o.attack, false, "no swing")
	o = In.route(m, s, { down = true }); check.eq(o.log, "CMENU move row=cure page=magic", "move")
	o = In.route(m, s, { confirm = true }); check.eq(o.log, "CMENU pick cure ok=0 why=charge", "says why"); check.eq(o.sound, "error", "error")
	o = In.route(m, s, { cancel = true }); check.eq(m.page, "top", "back"); check.eq(o.jump_eaten, true, "no jump")
	m.cur = 2
	o = In.route(m, st(), { right = true }); check.eq(m.page, "top", "feature off: nothing"); check.eq(o.action, nil, "no action")
end)

check.run("test_cmenuinput_shortcut", function() -- magic review M-1: KH2's shortcut page is over the menu: its hidden cursor stays
	local rows = { { id = "fire", state = 0 }, { id = "cure", state = 0 } }
	local s, m = st({ magic_rows = rows, shortcut = true }), CMenu.new()
	for _, ev in ipairs({ { down = true }, { up = true }, { wheel = -2 }, { key_down = true } }) do
		local o = In.route(m, s, ev)
		check.eq(m.cur, 1); check.eq(o.moved, 0); check.eq(o.sound, nil); check.eq(o.log, nil)
	end
	check.eq(In.route(m, s, { attack_key = true }).attack, true, "on Attack the mouse still swings")
	m.cur = 2
	check.eq(In.route(m, s, { attack_key = true }).action, nil, "a hidden row does not run"); In.route(m, s, { right = true }); check.eq(m.page, "top")
	m.page, m.sub = "magic", 1
	In.route(m, s, { down = true }); check.eq(m.sub, 1); In.route(m, s, { left = true }); check.eq(m.page, "magic", "nor close under it")
	s.shortcut = false; In.route(m, s, { down = true }); check.eq(m.sub, 2, "L1 up: as before")
end)

check.run("test_cmenuinput_attack_row_taken", function() -- org4 B3: Jump in Attack's place: the press is the command, no swing
	for _, sc in ipairs({ false, true }) do
		local o = In.route(CMenu.new(), st({ boss_attack = { 647, 3, "Jump" }, shortcut = sc }), { attack_key = true })
		check.eq(o.attack, false); check.eq(o.action.kind .. o.action.cmd .. ":" .. o.action.slot, "bosscmd647:5")
	end
end)
