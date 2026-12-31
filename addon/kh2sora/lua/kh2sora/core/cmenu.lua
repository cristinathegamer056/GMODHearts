-- KH2's command menu as pure state (HUD plan H2 task 10; spec G4 / G5). No GMod globals.
-- Under GMod: local CMenu = include("kh2sora/core/cmenu.lua"). cl_cmenu.lua draws it and runs its actions,
-- core/cmenuinput.lua routes the presses.
--   (st.over = the fight is decided: KH2Sora.FightOver)
--   st = { form = KS_form (0 = base), drive_on = kh2sora_feature_drive, drive_rows = core/drivemenu.lua rows(st),
--     items_rows = core/items.lua rows (cl_items.lua) | nil = kh2sora_feature_items 0, items_why = the top row is greyed: "empty" (no row) | "anti",
--     items_dim = every row is greyed or used up;
--     magic_rows = { { id = spell, state = 0 | 2 | 5, why } } (cl_magic.lua) | nil = kh2sora_feature_magic 0,
--     magic_charge = MP Charge runs (the top row greys: EXE Execute 2, EXE) }
--     limit_runs = one of his Limits runs now
--     limit = he is in Limit Form (limit task 11; drive_rows then = the four Limit commands + Revert), mp_charge = MP Charge runs
--   Limit Form: the Magic row is KH2's "Limit" (DATA 03system cmd 707 in Magic's slot, its icon 7), its page the four
--     commands: a pick = { kind = "limit", cmd = key } (state 2 = below cost too), CMenu.go_drive opens it
--   KH2's SECOND page (m.second; EXE: Attack / Summon / Party / Limit): Attack / an empty row, for this mod has no summons / Gestures in Party's place, ours / Limit.
--     D-pad Left on the top page turns to it and back (CMenu.turn); it stays until turned. It is there while one of its two rows has something to show.
--     An empty row is KH2's command 104, "?": grey, no picture (EXE; DATA 03system cmd 104). So is Gestures' or Limit's place without them
--   st.gest_rows = the gestures (core/gesturemenu.lua rows) | nil = kh2sora_feature_gestures 0, {} = not built. Their pages, ours: "gestures" (the one used
--     last, the groups), "gestgroup" (the group m.group)
--   st.trin_rows, st.trin_why = core/trinmenu.lua's rows and why | nil = Trinity is off or not built. The page "limits" (the page "limit" is Limit Form's four)
--   st.trin_stop = his Trinity Limit runs and can still be stopped: Limit's place is "Stop", a wider row (cmd 628) ; its pick = { kind = "trinstop" }. After it the row is a dark Limit
--   CMenu.new() -> m { page = "top" | "drive" | "items" | "magic" | "limit" | "gestures" | "gestgroup" | "limits", cur = top row 1..4, sub = the page's row,
--     second = the second page is up, key = a command opened it from the first page: closing goes back there }
--   CMenu.rows(m, st) -> the four top rows { id = "attack" | "magic" | "limit" | "items" | "drive" | "revert" ; "attack" | "empty" | "gestures" | "limits", state, icon }
--     state 0 usable / 2 below cost / 5 greyed (EXE via CONTROLLER_REF C) / 1 nothing usable inside, but it opens (EXE) / 6 used up
--     (EXE). Magic 5 while its feature is off, in a form (a later stage) or while
--     MP Charge runs, Items while its feature is off or it has no row; Drive reads Revert in a form (DATA 03system cmd rows), 5 while the Drive
--     feature is off
--   CMenu.page_rows(m, st) -> the open page's rows { id, state = 0 | 2 | 5 | 6, why, label = the text | nil } (the Drive page's on the top page)
--     (both lists are m's own, refilled on each call: drawn every frame without new tables)
--     st.board = "ground" | "air" | "rail": he rides the skateboard: KH2's three commands of there instead (core/board.lua MENU): { id, label, button = "attack" | "jump" | "square" },
--     no cursor, no page, and nothing here takes a press (core/cmenuinput.lua)
--   CMenu.move(m, d, st): the cursor of the open page, wrapping both ways (GUESS: KH2 wraps)
--   CMenu.confirm(m, st) -> action { kind, id = the row, .. }:
--     "attack" | "open" (id = the page) | "drive" + form | "item" + slot | "magic" + spell (state 2 too: KH2 casts it) | "revert" | "error" + why ("grey", "norow" or DriveMenu's
--     "bars" / "air" / "nobuild"). No dead time: KH2's confirm and execute set no timer (EXE); how
--     soon a press counts is the game's command gate (core/loco.lua cmd_lock)
--     "bosscmd" + cmd + slot (plan 3 Task 5: a boss's override row, st.boss_top / boss_names; slot 5 = a command in Attack's own row, st.boss_attack = { cmd, count, text }; the server
--     checks it)
--     "gesture" + gesture = its id ; "trinity"
--   CMenu.turn(m, st) -> bool: the other page, the cursor stays on its row (EXE, FOOTAGE) ; false: there is no second one, or a boss has the menu. Give it st
--   CMenu.go_gest(m, st), CMenu.go_limits(m, st) -> action | nil: the page Gestures / the Limit list opened ("open" | "error": nothing built, no ability) ; nil: switched off, or a boss has the menu
--   CMenu.tidy(m, st) -> bool: a page of the second one that has no row left is closed (KH2 closes every such page: EXE)
--   CMenu.first(m): the first page again (he died, he is Sora no more)
--   CMenu.picked(m): a drive / item / magic / revert / gesture / trinity action went through: the page closes, the cursor goes to Attack (GUESS for Revert:
--     else the next attack press in Valor would Revert him). Refused = not called: the page stays open
--   CMenu.go_drive(m, st) -> action: the cursor to the Drive row and its page opened ("open" | "error"); in a form there
--     is no page: { kind = "row" }, the cursor waits on Revert
--   CMenu.back(m[, st, left]) -> bool: closes the page (a group of gestures: back to its row on the page before), the cursor goes to Attack (EXE); false on the top page
--     left = by D-pad Left: on the second page the cursor stays on the row (EXE: that button only closes)
--   CMenu.reset(m) -> bool: the page closed by the game (hit, death, weapon, form ...): KH2's close is that one function, so
--     the same: the next confirm attacks. With only the top page open the cursor stays
local Params, Board
if include then
	Params, Board = include("kh2sora/core/params.lua"), include("kh2sora/core/board.lua")
else
	Params, Board = require("kh2sora.core.params"), require("kh2sora.core.board")
end

local CMenu = {}

local ICONS = Params.cmenuIcons.value
local DRIVE = 4 -- the Drive / Revert row
local NONE = {}
local NOTHING = 104 -- the command "?" (core/bosscmd.lua)

-- limit task 11: the Limit page = the Limit commands of the Drive rows (Revert is the Drive row itself)
local function limitRows(m, st)
	local out, n = m.lim, 0
	for _, r in ipairs(st.limit and st.drive_rows or NONE) do
		if r.id ~= "revert" then
			n = n + 1
			out[n] = r
		end
	end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out
end
local function src(m, st)
	if m.page == "items" then return st.items_rows or NONE elseif m.page == "magic" then return st.magic_rows or NONE
	elseif m.page == "limit" then return limitRows(m, st)
	elseif m.page == "gestures" then return st.gest_rows or NONE
	elseif m.page == "limits" then return st.trin_rows or NONE
	elseif m.page == "gestgroup" then
		for _, g in ipairs(st.gest_rows or NONE) do if g.rows and g.id == m.group then return g.rows end end
		return NONE
	end
	return st.drive_rows or NONE
end

function CMenu.new()
	return { page = "top", cur = 1, sub = 1, second = false, two = { {}, {}, {}, {} },
		top = { { id = "attack" }, { id = "magic" }, { id = "items" }, { id = "drive" } }, list = {}, pool = {}, lim = {} }
end

local STOP_TEXT = "Stop" -- DATA 03system cmd 628 MessageId 47207
local LIMIT_TEXT = "Limit" -- DATA 03system cmd 707 MessageId 0xCF0B = sys.bar 20235 (the form's own name is 20095)
-- plan 3 Task 5: a boss's command_override_top (EXE: the four top slots get his ids, priority
-- 100; core/bosscmd.lua). st.boss_top = { id1..id4 }, st.boss_names = their texts. GUESS: the open page closes (KH2 writes
-- the top rows), the rows draw usable with Attack's icon (the cmd rows' own icon column was not read)
local function bossRows(m, st)
	if m.page ~= "top" then m.page = "top" end
	local b = m.btop
	if not b then b = { {}, {}, {}, {} }; m.btop = b end
	for i = 1, 4 do
		local e = b[i]
		-- the empty command is always grey (EXE: its type 0x68 -> 5), and no row of his has an icon or the cursor (PUBLIC DP 294 s)
		e.id, e.cmd, e.state, e.why, e.icon = "bosscmd", st.boss_top[i], st.boss_top[i] == NOTHING and 5 or 0, nil, nil
		e.label = st.boss_names and st.boss_names[i] or tostring(st.boss_top[i])
	end
	return b
end

-- a command in Attack's own row (command_override's slot 0, EXE; Xaldin's Jump): the other three stay his. No icon (DATA 03system cmd 647), the cursor before it as ever,
-- the number of them at its right from two on (FOOTAGE)
local function attackRow(r, a)
	r.id, r.cmd, r.slot, r.cursor = "bosscmd", a[1], 5, true -- (5: core/bosscmd.lua ATTACK)
	r.label, r.count, r.icon = a[3], a[2] > 1 and a[2] or nil, nil
end

local BOARD = {} -- made once, only read
for at, l in pairs(Board.MENU) do
	BOARD[at] = {}
	for i, r in ipairs(l) do BOARD[at][i] = { id = "board_" .. r[1], label = r[2], button = r[1], state = 0 } end
end

local function hasGest(st) return st.gest_rows ~= nil and #st.gest_rows > 0 end
local function hasSecond(st) return hasGest(st) or st.trin_rows ~= nil end
-- a row that opens a page: grey without a row in it, dim when none in it can be used, but it opens (EXE)
local function opener(e, id, label, rows, why)
	local on = false
	for i = 1, #rows do if (rows[i].state or 0) == 0 or rows[i].state == 2 then on = true end end
	e.id, e.label, e.icon, e.state = id, label, Params.cmenuSecondIcons.value[1][id], #rows == 0 and 5 or on and 0 or 1
	e.why = #rows == 0 and (why or "norow") or nil
end
local function empty(e) e.id, e.label, e.icon, e.state, e.why = "empty", "?", nil, 5, "empty" end -- DATA 03system cmd 104 MessageId 34051
local function secondRows(m, st)
	local r = m.two
	if st.boss_attack then r[1].state = 0; attackRow(r[1], st.boss_attack) -- (GUESS on this page: the override is of Attack's place, which both pages have)
	else r[1].id, r[1].state, r[1].icon, r[1].cmd, r[1].slot, r[1].cursor, r[1].label, r[1].count = "attack", 0, ICONS[1], nil, nil, nil, nil, nil end
	empty(r[2])
	if hasGest(st) then opener(r[3], "gestures", "Gestures", st.gest_rows) else empty(r[3]) end
	r[4].wide = st.trin_stop and true or nil
	if st.trin_stop then r[4].id, r[4].label, r[4].icon, r[4].state, r[4].why = "trinstop", STOP_TEXT, nil, 0, nil
	elseif st.trin_rows then opener(r[4], "limits", LIMIT_TEXT, st.trin_rows, st.trin_why) else empty(r[4]) end -- DATA 03system cmd 81: the same word
	return r
end

local close
local NONE_LEFT = { limit = true, air = true, nodata = true }
function CMenu.rows(m, st)
	if st.board then
		m.page = "top"
		return BOARD[st.board]
	end
	if st.boss_top then return bossRows(m, st) end
	if m.second and not hasSecond(st) then CMenu.first(m) end
	if m.key and m.page == "top" and not st.trin_stop then close(m) end -- (go_limits had turned the page for "Stop" alone)
	if m.second then return secondRows(m, st) end
	local r = m.top
	r[1].state = 0
	local no = not st.magic_rows and "grey" or (st.form or 0) ~= 0 and not st.magic_form and "form" or st.magic_charge and "charge" or nil
	local dim = false
	if st.limit then
		no = st.mp_charge and "charge" or nil
		dim = st.limit_runs == true or st.over == true
		if not dim then -- none of the commands inside can be used (a swing of his does not count: FOOTAGE)
			local n, off = 0, 0
			for _, e in ipairs(st.drive_rows or NONE) do
				if e.id ~= "revert" then n = n + 1; if e.grey and NONE_LEFT[e.why] then off = off + 1 end end
			end
			dim = n > 0 and off == n
		end
	end
	r[2].id, r[2].state, r[2].why = st.limit and "limit" or "magic", no and 5 or dim and 1 or 0, no
	no = not st.items_rows and "grey" or st.items_why
	r[3].state, r[3].why = no and 5 or st.items_dim and 1 or 0, no
	r[DRIVE].id = (st.form or 0) ~= 0 and "revert" or "drive"
	local grey = nil
	for _, e in ipairs(r[DRIVE].id == "revert" and st.drive_rows or NONE) do
		if e.id == "revert" and e.grey then grey = e.why or "grey" end
	end
	r[DRIVE].state, r[DRIVE].why = st.drive_on and not grey and 0 or 5, grey
	if r[DRIVE].id == "drive" and r[DRIVE].state == 0 then -- dim: no form in it can be used (EXE), D-HUD-65
		local rows, off = st.drive_rows or NONE, 0
		for i = 1, #rows do if rows[i].grey then off = off + 1 end end
		if #rows > 0 and (st.over or off == #rows) then r[DRIVE].state = 1 end
	end
	for i = 1, #r do r[i].icon = ICONS[i] end
	if st.boss_attack then attackRow(r[1], st.boss_attack)
	elseif r[1].id ~= "attack" then r[1].id, r[1].cmd, r[1].slot, r[1].cursor, r[1].label, r[1].count = "attack", nil, nil, nil, nil, nil end
	r[2].label = st.limit and LIMIT_TEXT or nil
	if st.limit then r[2].icon = Params.cmenuLimitIcon.value end
	return r
end

function CMenu.page_rows(m, st)
	local out, rows = m.list, src(m, st)
	for i = 1, #rows do
		local e = m.pool[i]
		if not e then e = {}; m.pool[i] = e end
		e.id, e.state, e.why = rows[i].id, rows[i].state or (rows[i].grey and 5 or rows[i].below and 2 or 0), rows[i].why
		e.label = rows[i].label
		out[i] = e
	end
	for i = #out, #rows + 1, -1 do out[i] = nil end
	return out
end

local function wrap(i, n) return (i - 1) % n + 1 end

function CMenu.move(m, d, st)
	if m.page ~= "top" then
		m.sub = wrap(m.sub + d, math.max(1, #src(m, st)))
	else
		m.cur = wrap(m.cur + d, #m.top)
	end
end

function CMenu.confirm(m, st)
	local onPage = m.page ~= "top"
	local rows = onPage and CMenu.page_rows(m, st) or CMenu.rows(m, st)
	if onPage and m.sub > #rows then m.sub = math.max(1, #rows) end
	local r = rows[onPage and m.sub or m.cur]
	local id = r and r.id or "none"
	if not r then return { kind = "error", id = id, why = "norow" } end
	if id == "bosscmd" then return { kind = "bosscmd", id = id, cmd = r.cmd, slot = r.slot or m.cur } end
	if r.state == 5 or r.state == 6 then return { kind = "error", id = id, why = r.why or "grey" } end
	if m.page == "items" then return { kind = "item", id = "slot" .. id, slot = id } end
	if m.page == "magic" then return { kind = "magic", id = id, spell = id } end
	if m.page == "limit" then return { kind = "limit", id = id, cmd = id } end
	if m.page == "limits" then return { kind = "trinity", id = id } end
	if m.page == "gestures" and st.gest_rows[m.sub].rows then
		m.page, m.group, m.sub = "gestgroup", id, 1
		return { kind = "open", id = id }
	end
	if m.page == "gestures" or m.page == "gestgroup" then return { kind = "gesture", id = id, gesture = id } end
	if id == "attack" or id == "revert" or id == "trinstop" then return { kind = id, id = id } end
	if id == "limit" and not onPage then -- the top row; on the Drive page it is the Limit Form
		if #limitRows(m, st) == 0 then return { kind = "error", id = id, why = "norow" } end
		m.page, m.sub = id, 1
		return { kind = "open", id = id }
	end
	if id == "gestures" or id == "limits" then
		m.page, m.sub = id, 1
		return { kind = "open", id = id }
	end
	if id == "drive" or id == "items" or id == "magic" then
		if #(st[id .. "_rows"] or NONE) == 0 then return { kind = "error", id = id, why = "norow" } end
		m.page, m.sub = id, 1
		return { kind = "open", id = id }
	end
	return { kind = "drive", id = id, form = id }
end

function close(m)
	m.page, m.cur = "top", 1
	if m.key then m.second, m.key = false, nil end
end
function CMenu.picked(m) close(m) end
function CMenu.first(m) m.second, m.key = false, nil end
function CMenu.turn(m, st)
	if m.page ~= "top" or st.boss_top or st.board or not hasSecond(st) then return false end
	m.second, m.key = not m.second, nil
	return true
end

function CMenu.go_drive(m, st)
	local was, two = m.cur, m.second
	m.page, m.cur, m.second = "top", st.limit and 2 or DRIVE, false
	local r = CMenu.rows(m, st)[DRIVE]
	if r.id == "revert" and not st.limit then return { kind = "row", id = r.id } end
	local a = CMenu.confirm(m, st)
	if a.kind ~= "open" then m.cur, m.second = was, two end
	return a
end

local function go(m, page, row)
	if not m.second then m.key = true end
	m.second, m.page, m.cur, m.sub = true, page, row, 1
	return { kind = "open", id = page }
end

function CMenu.go_gest(m, st)
	if not st.gest_rows or st.boss_top then return nil end
	if #st.gest_rows == 0 then return { kind = "error", id = "gestures", why = "nobuild" } end
	return go(m, "gestures", 3)
end

function CMenu.go_limits(m, st)
	if not st.trin_rows or st.boss_top then return nil end
	if st.trin_stop then -- the keyboard's way to "Stop": the cursor waits on it ; once more: back
		if m.second and m.cur == 4 and m.page == "top" then
			CMenu.picked(m)
			return { kind = "row", id = "attack" }
		end
		if not m.second then m.key = true end
		m.second, m.page, m.cur = true, "top", 4
		return { kind = "row", id = "trinstop" }
	end
	if #st.trin_rows == 0 then return { kind = "error", id = "limits", why = st.trin_why or "norow" } end
	return go(m, "limits", 4)
end

function CMenu.reset(m)
	if m.page == "top" then return false end
	close(m)
	return true
end

local OWN = { gestures = true, gestgroup = true, limits = true }
function CMenu.tidy(m, st) return OWN[m.page] ~= nil and #src(m, st) == 0 and CMenu.reset(m) end

function CMenu.back(m, st, left)
	if m.page == "gestgroup" then
		m.page, m.sub = "gestures", 1
		for i, g in ipairs(st and st.gest_rows or NONE) do if g.rows and g.id == m.group then m.sub = i end end
		return true
	end
	local row, stays = m.cur, left and m.second and not m.key
	local shut = CMenu.reset(m)
	if shut and stays then m.cur = row end
	return shut
end

return CMenu
