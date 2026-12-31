-- Who gets each press while KH2's command menu takes input (HUD plan H2 task 11; spec G11, project decision). Pure.
-- Under GMod: local CMenuIn = include("kh2sora/core/cmenuinput.lua").
--   CMenuIn.route(m, st, ev) -> out (one reused table: read it before the next call)
--     ev = fresh presses only: up down left right confirm cancel (the pad / a live pad), attack_key (+attack), jump_key
--       (+jump), key_up key_down key_confirm key_back (the kh2sora_cmenu_* commands),
--       key_gest (kh2sora_gestures: the page Gestures opens, over another one too, and closes from everywhere in it),
--       key_limit (kh2sora_limit: the Limit list, the same way),
--       key_drive (kh2sora_drive_menu: opens the Drive page from any row, closes an open one), wheel = notches (> 0 up)
--     st = core/cmenu.lua's + slot_owns_down (the Reaction slot shows a duel invite: D-pad Down declines it)
--       shortcut = KH2's shortcut page is over the menu (L1 / +kh2sora_shortcut held, magic task 9): it has no cursor and the menu's is
--       hidden, so nothing moves, opens or closes; only Attack under the cursor still runs (+attack)      (D-pad there: GUESS, KH2 not read)
--       board = he rides the skateboard: its three commands are the buttons themselves, which go to the game as they are
--     out = { action = core/cmenu.lua's action | nil, moved = rows (+ down), attack = send IN_ATTACK (only when the press
--       ran the Attack row: Q4), jump_eaten = the press closed the page (no jump), sound = a Sound.play_ui name | nil,
--       log = the CMENU line | nil, pick = that line is logged without kh2sora_debug_hud too }
--   Left on the top page turns to KH2's second page and back (EXE; core/cmenu.lua turn); without anything on it: nothing. With a page open: one step back
--   Order in one frame: moves, then confirm, else Right (opens the page of a row that has one), else Left / cancel / back.
--   Cancel and jump are one button (core/buttons.lua `db`): on the top page it stays the jump.
--   The button stays down after its press; both return what the command gets (one call per command):
--   CMenuIn.hold_attack(L, down, ran) -> bool: passes from a press that ran Attack until it is released
--   CMenuIn.hold_confirm(L, conf, ran) -> down, gap: kh2sora_cmenu_confirm has no key that is down: its attack (conf) stays down for
--     CONFIRM commands, so a command the server drops does not lose it (presshold work). gap = this command is let go, because
--     another press ran Attack meanwhile (ran): it starts one command later. CMenuIn.off_attack ends it
--   CMenuIn.hold_jump(L, down, eaten) -> bool: passes unless its press closed the page (until it is released)
--   CMenuIn.off_attack(L, down) -> bool: the same with the menu off (another weapon, noclip): passes, except a button the
--     menu held back (a greyed row's confirm must not fire the gun) until it is released
local CMenu
if include then
	CMenu = include("kh2sora/core/cmenu.lua")
else
	CMenu = require("kh2sora.core.cmenu")
end

local CMenuIn = {}
local out = {}
local SOUND = { open = "submenu", drive = "decide", item = "decide", magic = "decide", limit = "decide", gesture = "decide", trinity = "decide", trinstop = "decide", revert = "decide", bosscmd = "decide", error = "error" } -- DATA se000 #3 #2 #5; Attack is silent

local function act(a)
	out.action, out.sound = a, SOUND[a.kind]
	if a.kind == "attack" then
		out.attack = true
		out.log = "CMENU attack"
	elseif a.kind == "open" then
		out.log = "CMENU open " .. a.id
	elseif a.kind == "row" then
		out.sound, out.log = "cursor", "CMENU move row=" .. a.id .. " page=top"
	elseif a.kind == "error" then
		out.log, out.pick = string.format("CMENU pick %s ok=0 why=%s", a.id, a.why), true
	end -- drive / item / magic / revert / gesture / trinity: the caller logs the pick with its answer
end

function CMenuIn.route(m, st, ev)
	out.action, out.sound, out.log = nil, nil, nil
	out.moved, out.attack, out.jump_eaten, out.pick = 0, false, false, false
	if st.board then return out end
	if st.shortcut then
		if (ev.confirm or ev.attack_key or ev.key_confirm) and m.page == "top" and m.cur == 1 then act(CMenu.confirm(m, st)) end
		return out
	end
	local d = -(ev.wheel or 0)
	if ev.up then d = d - 1 end
	if ev.key_up then d = d - 1 end
	if ev.key_down then d = d + 1 end
	if ev.down then
		if st.slot_owns_down then out.log = "CMENU down owned=duel_invite" else d = d + 1 end
	end
	if d ~= 0 then
		CMenu.move(m, d, st)
		local onPage = m.page ~= "top"
		local r = (onPage and CMenu.page_rows(m, st) or CMenu.rows(m, st))[onPage and m.sub or m.cur]
		out.moved, out.sound = d, "cursor"
		out.log = string.format("CMENU move row=%s page=%s", r and r.id or "none", m.page)
	end
	if ev.confirm or ev.attack_key or ev.key_confirm then
		act(CMenu.confirm(m, st))
	elseif ev.key_drive and m.page == "top" then
		act(CMenu.go_drive(m, st))
	elseif ev.right and m.page == "top" then
		local r = CMenu.rows(m, st)[m.cur]
		if (r.id == "drive" or r.id == "items" or r.id == "magic" or r.id == "limit") and r.state == 0 or (r.id == "gestures" or r.id == "limits") and r.state < 4 then act(CMenu.confirm(m, st)) end
	elseif ev.key_gest or ev.key_limit then
		if m.page == "limits" and ev.key_limit or (m.page == "gestures" or m.page == "gestgroup") and ev.key_gest then
			CMenu.reset(m)
			out.sound, out.log = "cancel", "CMENU back"
		else
			local a = (ev.key_gest and CMenu.go_gest or CMenu.go_limits)(m, st)
			if a then act(a) end
		end
	elseif ev.left and m.page == "top" then
		if CMenu.turn(m, st) then out.sound, out.log = "page", "CMENU turn page=" .. (m.second and 2 or 1) end -- DATA se000 #20 (EXE)
	elseif (ev.left or ev.cancel or ev.jump_key or ev.key_back or ev.key_drive) and CMenu.back(m, st, ev.left) then
		out.jump_eaten = (ev.cancel or ev.jump_key) and true or false
		out.sound, out.log = "cancel", "CMENU back"
	end
	return out
end

function CMenuIn.hold_attack(L, down, ran)
	if ran then L.atk = true end
	if not down then L.atk = false end
	L.block = down and not L.atk or false
	return (down and L.atk) or false
end

local CONFIRM = 6 -- ours
function CMenuIn.hold_confirm(L, conf, ran)
	local left = L.conf or 0 -- commands to go + 1; 1 = the last command was the last one
	if left > 0 and ran then
		L.conf = CONFIRM + 1
		return true, true
	end
	if conf then left = CONFIRM + 1 end
	L.conf = math.max(0, left - 1)
	return left > 1, false
end

function CMenuIn.off_attack(L, down)
	L.conf = 0
	if not down then L.block = false end
	L.atk = down and not L.block -- the menu comes on with it held: it goes on as it was
	return (down and not L.block) or false
end

function CMenuIn.hold_jump(L, down, eaten)
	if eaten then L.jump = true end
	if not down then L.jump = false end
	return (down and not L.jump) or false
end

return CMenuIn
