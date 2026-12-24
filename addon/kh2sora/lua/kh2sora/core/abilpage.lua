-- KH2's Abilities page: cursor, scrolling, the Equip popup, the Keyblade list and its nodes (HUD H4 task 17). Pure: no GMod
-- globals. Under GMod: local Page = include("kh2sora/core/abilpage.lua"). Layout: Kairi sora_camp_abil.h (EXE addresses
-- there), drawn by core/camp.lua. cl_abilmenu.lua builds the view, sends and draws.
--   p = Page.new() = { mode = "list" | "pop" | "kb", cur, top (list), pop (1 Don't Equip, 2 Equip), kb, kbtop }
--   view = { used, max, rows = { { name, cat, on, grey, cost, label, desc [, fixed, set] } .. } (AbilMenu.rows + their texts;
--     fixed = the Keyblade's own ability: cannot be taken off, confirm opens the Keyblade list), kb = { { set, label, desc } .. },
--     kb_locked = the server forbids picking }
--   Page.route(p, view, ev) -> out    ev: up down prev next (category) confirm cancel toggle, wheel = notches (> 0 up),
--     hover = the row under the mouse pointer (list / popup / Keyblade row)
--     out = { sound = a Sound.play_ui name | nil, send = { name, on } | nil, kb = set | nil, close = bool }
--     p.short = the name of the row whose press was just refused for want of AP: its help line says so (ours), till he goes on
--   Page.fix(p, view)                 after the rows changed
--   Page.held(st, dir, dt) -> dir | 0 a held direction: at once, then repeating (Params.campRepeat); st.wait = nothing until
--     no direction is held
--   Page.nodes(p, view, data, G) -> { title, window, ap, prompt, help, popup | nil } core/camp.lua nodes (data = the bake,
--     G = Params.campAbil.value; pop_age / cur_age = node ages, set by the caller in p and read when drawn: the nodes stay
--     good while Page.same(p, view, data) says so)
local Params, KH2Text
if include then
	Params = include("kh2sora/core/params.lua")
	KH2Text = include("kh2sora/core/kh2text.lua")
else
	Params = require("kh2sora.core.params")
	KH2Text = require("kh2sora.core.kh2text")
end

local Page = {}

local OFF = { 1.1, 1.1, 1.1, 1 } -- GUESS
local ROWS = Params.campAbil.value[1].rows

function Page.new() return { mode = "list", cur = 1, top = 1, pop = 1, kb = 1, kbtop = 1, pop_age = 0, cur_age = 0 } end

local function scroll(cur, top, n)
	top = math.max(math.min(top, cur), cur - ROWS + 1)
	return math.max(1, math.min(top, n - ROWS + 1))
end

function Page.fix(p, v)
	local n = #v.rows
	p.cur = math.max(1, math.min(p.cur, n))
	p.top = scroll(p.cur, p.top, n)
	local r = v.rows[p.cur]
	if p.mode == "pop" and (not r or r.fixed) or p.mode == "kb" and (not r or not r.fixed or #v.kb == 0) then p.mode = "list" end
	p.kb = math.max(1, math.min(p.kb, #v.kb))
	p.kbtop = scroll(p.kb, p.kbtop, #v.kb)
end

function Page.held(st, dir, dt)
	if st.wait then
		st.wait = dir ~= 0
		return 0
	end
	if dir == 0 or dir ~= st.dir then
		st.dir, st.t = dir, 0
		return dir
	end
	local first, every = Params.campRepeat.value[1], Params.campRepeat.value[2]
	local a = st.t
	st.t = a + dt * 60
	local function count(t) return t < first - 1e-6 and 0 or math.floor((t - first + 1e-6) / every) + 1 end
	return count(st.t) > count(a) and dir or 0
end

local function groupFirst(rows, i)
	while i > 1 and rows[i - 1].cat == rows[i].cat do i = i - 1 end
	return i
end

function Page.route(p, v, ev)
	local out = { close = false }
	Page.fix(p, v)
	local rows = v.rows
	local at0, short = p.cur, p.short
	local n = p.mode == "pop" and 2 or p.mode == "kb" and #v.kb or #rows
	local key = p.mode == "pop" and "pop" or p.mode == "kb" and "kb" or "cur"
	local was = p[key]
	local d = -(ev.wheel or 0) + (ev.down and 1 or 0) - (ev.up and 1 or 0)
	if n > 0 then
		if ev.hover and ev.hover >= 1 and ev.hover <= n then p[key] = ev.hover end
		p[key] = (p[key] - 1 + d) % n + 1
		if p[key] ~= was then out.sound = "cursor" end
		if p.mode == "list" and (ev.prev or ev.next) then
			local i
			if ev.next then
				i = p.cur
				while i <= n and rows[i].cat == rows[p.cur].cat do i = i + 1 end
				if i > n then i = 1 end
			else
				i = groupFirst(rows, p.cur) - 1
				i = groupFirst(rows, i < 1 and n or i)
			end
			p.cur, out.sound = i, "page"
		end
	end
	local r = rows[p.cur]
	local function ask(on) out.send, out.sound = { name = r.name, on = on }, "decide" end
	if ev.confirm and p.mode == "pop" then
		if (p.pop == 2) ~= r.on then ask(p.pop == 2) else out.sound = "decide" end
		p.mode = "list"
	elseif ev.confirm and p.mode == "kb" then
		if v.kb_locked then out.sound = "error" else out.kb, out.sound, p.mode = v.kb[p.kb].set, "decide", "list" end
	elseif ev.confirm then
		if r and r.grey then short = r.name end
		if not r or r.grey or r.fixed and #v.kb == 0 then
			out.sound = "error"
		elseif r.fixed then
			p.mode, p.kbtop, out.sound = "kb", 1, "submenu"
			for i, k in ipairs(v.kb) do if k.set == r.set then p.kb = i end end
		else
			p.mode, p.pop, out.sound = "pop", r.on and 1 or 2, "submenu"
		end
	elseif ev.toggle and p.mode == "list" then
		if r and r.grey then short = r.name end
		if not r or r.grey or r.fixed then out.sound = "error" else ask(not r.on) end
	elseif ev.cancel then
		out.sound, out.close = "cancel", p.mode == "list"
		p.mode = "list"
	end
	Page.fix(p, v)
	p.short = (p.cur == at0 or r and short == r.name and r.grey) and p.mode == "list" and short or nil
	return out
end

-- ---------------------------------------------------------------- what is drawn
local function cursorKids(C, p, into)
	into[#into + 1] = { loop = C.cursor, no_child_tx = true, clock = p, age = "cur_age" }
	into[#into + 1] = { start = C.spark, loop = C.spark_l, clock = p, age = "cur_age" }
end

-- KH2's AP bar (EXE, PC Epic build: read 2026-12-15), groups scaled across by a part of AP max, children of the AP
-- box: solid = min(used, after), under it the preview = max(used, after), blue when the hovered row (popup: the chosen answer)
-- would take AP, the pulsing yellow when it would give some back; no preview without a change
local function apBar(p, v, r, C)
	local kids = {}
	if v.max <= 0 then return kids end
	local after = v.used
	if r and r.cost and not r.fixed and p.mode ~= "kb" then
		local want = not r.on
		if p.mode == "pop" then want = p.pop == 2 end
		if want ~= r.on then after = math.min(v.used + (want and r.cost or -r.cost), v.max) end
	end
	local a, b = math.min(1, v.used / v.max), math.max(0, math.min(1, after / v.max))
	if after ~= v.used and math.max(a, b) > 0 then kids[1] = { loop = b >= a and C.ap_up or C.ap_down, wx = math.max(a, b) } end
	if math.min(a, b) > 0 then kids[#kids + 1] = { loop = C.ap_fill, wx = math.min(a, b) } end
	return kids
end

-- true when p / v / data give the nodes of the last call (the caller's rows are a new table after any change)
local seen = {}
function Page.same(p, v, data)
	local s = seen
	if s.p == p and s.rows == v.rows and s.data == data and s.mode == p.mode and s.cur == p.cur and s.top == p.top and s.pop == p.pop
		and s.kb == p.kb and s.kbtop == p.kbtop and s.short == p.short then return true end
	s.p, s.rows, s.data, s.mode, s.cur, s.top, s.pop, s.kb, s.kbtop, s.short = p, v.rows, data, p.mode, p.cur, p.top, p.pop, p.kb, p.kbtop, p.short
	return false
end

function Page.short(cost, free)
	return ("This needs %d Ability Points, %d %s free.\nSwitch another ability off first."):format(cost, math.max(0, free), free == 1 and "is" or "are")
end

local POP = { action = 2, growth = 3, support = 4 } -- Params.campAbil rows
function Page.nodes(p, v, data, G)
	local C = G[1]
	local P, L = data.pieces.abil, data.labels
	local kb = p.mode == "kb"
	local list, cur, top = kb and v.kb or v.rows, kb and p.kb or p.cur, kb and p.kbtop or p.top
	local kids, hand = {}, nil
	for i = top, math.min(#list, top + ROWS - 1) do
		local r = list[i]
		local cat = kb and "weapons" or r.cat
		local y = C.row_step * (i - top)
		local on = r.on
		if kb then on = not v.kb_locked end
		-- on = white, off = mid grey, off and too dear = KH2's dark grey (KH2 shows on / off as an icon we do not have: GUESS)
		local rk = { { loop = on and C.name_on or C.name_off, text = r.label, tint = not kb and not on and not r.grey and OFF or nil } }
		if r.cost and not r.fixed then rk[2] = { loop = C.cost, text = tostring(r.cost), right = true, small = true } end
		if i == cur and p.mode ~= "pop" then -- drawn last: the hand points over the headers (GUESS)
			hand = { y = y, loop = P.row_ags[cat], hidden = true, kids = {} }
			cursorKids(C, p, hand.kids)
		end
		kids[#kids + 1] = { y = y, loop = P.row_ags[cat], kids = rk, hit = i }
		if i == top or not kb and list[i - 1].cat ~= cat then
			kids[#kids + 1] = { y = y, loop = P.head_ags[cat], text = L["abil_" .. cat].codes, small = true }
		end
	end
	kids[#kids + 1] = hand
	if #list == 0 then kids[1] = { loop = C.empty, kids = { { loop = C.name_on, text = L.abil_none and L.abil_none.codes or "-" } } } end
	local r = list[cur]
	local out = {
		title = {},
		window = { start = C.window, loop = C.window_l, kids = kids },
		ap = { start = P.ap_box_ags[1], loop = P.ap_box_ags[2], text = v.used .. "/" .. v.max, right = true, small = true,
			kids = apBar(p, v, r, C) },
		help = { x = P.help_x, y = P.help_y, loop = C.help, text = r and r.desc, white = true },
	}
	if r and r.grey and p.mode == "list" and p.short == r.name then out.help.text = KH2Text.codes(Page.short(r.cost, v.max - v.used)) end
	local titles = { L.camp_abilities.codes, "Sora", p.mode ~= "list" and r and L["abil_" .. (kb and "weapons" or r.cat)].codes or nil }
	for i, t in ipairs(titles) do
		out.title[i] = { start = C.title, loop = C.title_l, index = i - 1, stack_x = true, text = t, white = true, text_tx = true }
	end
	out.prompt = { start = P.switch_ags[1], loop = P.switch_ags[2], text = L.abil_switch and L.abil_switch.codes, right = true, white = true } -- ends in the blue bar (GUESS: its text_x would be off the screen)
	local W = p.mode == "pop" and G[POP[r.cat]]
	if W then
		out.help.text = L[p.pop == 2 and "abil_help_equip" or "abil_help_dont_equip"].codes
		local pk = { { loop = W.title, text = r.label, small = true, clock = p, age = "pop_age" } }
		for i, l in ipairs({ "abil_dont_equip", "abil_equip" }) do
			local k = {}
			if i == p.pop then cursorKids(C, p, k) end
			pk[i + 1] = { y = C.row_step * i, loop = W.row, text = L[l].codes, text_tx = true, small = true, kids = k, hit = i }
		end
		out.popup = { start = W.window, loop = W.window_l, kids = pk, clock = p, age = "pop_age" }
	end
	return out
end

return Page
