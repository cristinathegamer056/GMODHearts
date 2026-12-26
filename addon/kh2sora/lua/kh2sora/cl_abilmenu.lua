-- KH2's ability screen, client (HUD H4 task 17: our notes). Only with
-- kh2sora_feature_hud 1, this client's own HUD bake (KH2Sora.Hud.ok4) and a server that has one too (it publishes the
-- loadout, sv_abil.lua). Rules core/abilmenu.lua, cursor + page core/abilpage.lua, drawing core/camp.lua.
--   opens: a short press of OPTIONS (Xbox: Menu) on the pad (held = the settings, cl_setmenu.lua), the command kh2sora_abilities (bind it), the GMODHearts menu's button (kh2sora_abilities menu)
--   pad: D-pad / left stick = cursor, L1 / R1 = category, the layout's confirm (popup Equip / Don't Equip) and cancel,
--     Triangle / Y = switch at once, OPTIONS closes
--   keyboard / mouse: arrows or W / S, Q / E, Enter or Space, Backspace, R; point and click, right click = switch, wheel
--   While it is open the game sees an idle pad (KH2Sora.PadGate), keys and mouse go to its panel and cl_input.lua sends an
--   empty command. The world runs on (multiplayer), dimmed behind the page. It closes by itself on off / notsora / dead / hit.
-- A pick only asks the server (net "kh2sora_abil"); the row changes when the server's answer (NW2 "kh2sora_abil") is here.
--   Esc = cancel too (GMod's hook OnPauseMenuShow); behind GMod's menu or console nothing held works the page
-- File data/kh2sora/abil.txt = the player's own loadout (AbilMenu.encode): every own pick the server answers within SAVE_WAIT
--   goes into it (AbilMenu.save: the rest of the list stays, also what this server cut or does not know), never a starting
--   set, an AP trim or a load; sent once after each become, when the server's first loadout has arrived.
-- Chat lines (tell): once ever, that not all abilities fit and where to choose (no list of his own yet); once ever, that his list from an older version
--   has Dodge Roll off (up to 1.2.0 the starting set lost it for want of room, and his first pick saved that: it looks the same as switching it off
--   himself, so it is said and not changed; file data/kh2sora/abil_told.txt); each time something he had on went off for want of room
-- Keyblades (sh_keyblade.lua, when that feature is there): KbAbilityRow = the Weapons group's fixed row, confirm on it =
--   KbPickList, picked with kh2sora_menu_keyblade. KH2Sora.AbilText(item) -> KH2's name of an ability item | nil.
--   KH2Sora.AbilMenuOpen() -> bool
-- Logs: "kh2sora: ABIL screen open src=pad|cmd", "ABIL screen close why=pad|key|cmd|off|notsora|dead|hit", "ABIL screen
--   refused why=off|notsora|dead|hit|nobake|noserver|cursor" (cursor = the command while a menu, the console or the chat is open), "ABIL pick <name> on=%d ok=%d why=%s src=%s", "ABIL file sent|saved"
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Abil = include("kh2sora/core/abil.lua")
local AbilMenu = include("kh2sora/core/abilmenu.lua")
local Page = include("kh2sora/core/abilpage.lua")
local Camp = include("kh2sora/core/camp.lua")
local Gate = include("kh2sora/core/padgate.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Btn = include("kh2sora/core/buttons.lua")
local HudClip = include("kh2sora/core/hudclip.lua")
local HudData = include("kh2sora/core/huddata.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local Params = include("kh2sora/core/params.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
assert(Abil and AbilMenu and Page and Camp and Gate and Glyph and Btn and HudClip and HudData and HudSeq and HudLayout and Params
	and Pack, "kh2sora: an ability screen core file did not load")

local SEQ, C = "camp1", Params.campAbil.value
local FILE = "kh2sora/abil.txt"
local TOLD = "kh2sora/abil_told.txt" -- which lines he has had (once)
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true } -- core/loco.lua HURT (as cl_cmenu.lua)
local DIM = 0.6 -- black over the world behind the page (GUESS: KH2 stops the world and blurs it; here it runs on)
local SHADOW = { 0, 0, 0, 0.75 } -- text shadow, 1.5 units down right (Kairi sora_camp_seq.h cs_draw_node_, measured there)
local SHADOW_D = 1.5
local ICON_DY = 4 -- a button in a text sits this much lower than its cell (font px; GUESS, read off an offline picture)
local STICK_ON = 0.5 -- left stick as a direction (GUESS: Kairi cp_dir_)
local SAVE_WAIT = 2 -- s after a pick in which the server's answer is ours (GUESS)
local B_TRI, B_L1, B_R1, B_OPT, B_UP, B_DOWN = 0x0008, 0x0010, 0x0020, 0x0100, 0x1000, 0x2000 -- cl_pad.lua Pad.BTN, PS and Xbox

local band, bor, bnot = bit.band, bit.bor, bit.bnot
local cvLayout = GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout") -- cl_input.lua makes it later
local cvNoPad, cvMax, cvKbLock

local ui = { state = Page.new(), view = { rows = {}, kb = {} }, rects = {} }
KH2Sora.AbilPage = ui
local panel, openedAt, popAt, curAt
local ev = {} -- this frame's presses

local function play(name)
	if name and KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end

-- a page over the whole screen: this one, the settings (cl_setmenu.lua) or the welcome (cl_welcome.lua)
function KH2Sora.AbilMenuOpen() return panel ~= nil or KH2Sora.SetMenuOpen ~= nil and KH2Sora.SetMenuOpen() or KH2Sora.WelcomeOpen ~= nil and KH2Sora.WelcomeOpen() end

function KH2Sora.AbilText(item)
	local d = KH2Sora.Hud.data
	local l = d and type(d.labels) == "table" and d.labels["item" .. tostring(item) .. "_name"]
	return l and l.text or nil
end

-- ---------------------------------------------------------------- the rows
local function mine() return LocalPlayer():GetNW2String("kh2sora_abil", "") end

local function ctx()
	cvMax = cvMax or GetConVar("kh2sora_ap_max")
	return { ap_max = cvMax and cvMax:GetInt() or 0, level = KH2Sora.AbilLevel, cost = function(name)
		local r = HudData.abil(KH2Sora.Hud.data, Abil.item(name, KH2Sora.AbilLevel(name)))
		return r and r.ap
	end }
end

local FREE = { ap_max = math.huge, level = function() return 1 end, cost = function() return 0 end }
local function loadout()
	local lo = AbilMenu.new_loadout({})
	local _, list = AbilMenu.decode(mine())
	AbilMenu.load(lo, list or {}, FREE)
	return lo
end

local function codes(key)
	local l = key and KH2Sora.Hud.data.labels[key]
	return l and l.codes or nil
end
local function order(name)
	local r = HudData.abil(KH2Sora.Hud.data, Abil.item(name, KH2Sora.AbilLevel(name)))
	return r and r.order or 0
end

-- what the rows are made of, compared without new tables: the page asks every frame, the rows (about 70 KB) are made only on a change
local sig, NAMES, sigN, sigNew = {}, {}, 0, false
for name in pairs(Abil.DEFS) do NAMES[#NAMES + 1] = name end
table.sort(NAMES)
local function at(v)
	sigN = sigN + 1
	if sig[sigN] ~= v then sig[sigN], sigNew = v, true end
end
local function changed()
	sigN, sigNew = 0, false
	local me = LocalPlayer()
	cvMax = cvMax or GetConVar("kh2sora_ap_max")
	cvKbLock = cvKbLock or GetConVar("kh2sora_keyblade_lock")
	at(KH2Sora.Hud.data); at(mine()); at(cvMax and cvMax:GetInt() or 0)
	at(cvKbLock ~= nil and cvKbLock:GetBool())
	at(KH2Sora.KbOn ~= nil and KH2Sora.KbOn()); at(KH2Sora.HeldRow and KH2Sora.HeldRow(me) or false) -- another row table = the bake came
	for i = 1, #NAMES do at(KH2Sora.AbilLevel(NAMES[i])) end
	return sigNew
end

local function refresh(all)
	if not changed() and not all then return Page.fix(ui.state, ui.view) end
	local lo, c, v = loadout(), ctx(), ui.view
	v.used, v.max = AbilMenu.used(lo, c), c.ap_max
	v.rows = AbilMenu.rows(lo, c, order)
	for _, r in ipairs(v.rows) do
		local item = Abil.item(r.name, KH2Sora.AbilLevel(r.name))
		local row = HudData.abil(KH2Sora.Hud.data, item)
		r.label, r.desc = codes(row.name) or r.name, codes(row.desc)
	end
	v.kb = {}
	local kb = KH2Sora.KbAbilityRow and KH2Sora.KbAbilityRow(LocalPlayer())
	if kb then
		local row = kb.item and HudData.abil(KH2Sora.Hud.data, kb.item)
		local has = kb.label and kb.label ~= ""
		v.rows[#v.rows + 1] = { cat = "weapons", on = true, fixed = true, set = kb.set, label = has and kb.label or kb.blade or kb.set,
			desc = row and codes(row.desc) or kb.blade }
		for i, k in ipairs(KH2Sora.KbPickList and KH2Sora.KbPickList() or {}) do
			v.kb[i] = { set = k.set, label = k.name, desc = string.format("Strength %d  Magic %d  %s", k.str or 0, k.mag or 0, k.label or "") }
		end
		cvKbLock = cvKbLock or GetConVar("kh2sora_keyblade_lock")
		v.kb_locked = cvKbLock ~= nil and cvKbLock:GetBool()
	end
	Page.fix(ui.state, v)
end

-- ---------------------------------------------------------------- asking the server
local asked = {} -- [name] = { at, n = copies seen last, up, down = asked for }

local said -- the last line about what went off (below); a pick that puts something on lets it come again
local function pick(name, on, src)
	local ok, why = AbilMenu.request(loadout(), { name = name, on = on }, ctx())
	KH2Sora.Log("ABIL pick %s on=%d ok=%d why=%s src=%s", tostring(name), on and 1 or 0, ok and 1 or 0, why or "-", src)
	if not ok then
		play("error")
		return
	end
	play("decide")
	if on then said = nil end
	local now, a = RealTime(), asked[name]
	if not a or now - a.at >= SAVE_WAIT then
		a = { n = loadout().set[name] or 0 }
		asked[name] = a
	end
	a.at, a[on and "up" or "down"] = now, true
	net.Start("kh2sora_abil")
	net.WriteUInt(1, 2)
	net.WriteUInt(Abil.item(name, 1), 16)
	net.WriteBool(on)
	NetEnd.server()
end

local seen, loaded = nil, false
local had, checkAt -- what he should have on; when to look whether he has
local waits, askAt = nil, 0 -- his own list (text) is on its way: nothing is judged before the server's answer to it is here, however long that takes
local told = {} -- once() in this game, should its file not be writable
local LATE = 30 -- s after a pick in which a change of that ability is still taken for its answer (ours)
local WHERE = KH2Sora.PAD_SETTINGS and "the ability screen (Abilities in the settings; controller: " .. KH2Sora.PAD_SETTINGS .. ")"
	or "the ability screen (a short press of OPTIONS, Xbox: Menu, or Abilities in the settings)"
local function tell(line, ...)
	KH2Sora.OwnLine(string.format(line, ...)) -- (cl_ownlines.lua)
end
local function once(word)
	if told[word] then return false end
	told[word] = true
	local t = file.Read(TOLD, "DATA") or ""
	if (" " .. t .. " "):find("%s" .. word .. "%s") then return false end
	file.CreateDir("kh2sora")
	file.Write(TOLD, t == "" and word or t .. " " .. word)
	return true
end
local function called(name) return KH2Sora.AbilText(Abil.item(name, math.max(1, KH2Sora.AbilLevel(name)))) or name end
local function checkLost(set)
	checkAt = nil
	local out = AbilMenu.lost(had, set, KH2Sora.AbilLevel)
	had = set
	if #out == 0 then return end
	local n, l = #out, {}
	for i = 1, math.min(n, 6) do l[i] = called(out[i]) end
	if n > 6 then l[7] = (n - 6) .. " more" end
	cvMax = cvMax or GetConVar("kh2sora_ap_max")
	local line = ("Not enough Ability Points for all you had on (the limit here is %d). Off now: %s."):format(cvMax and cvMax:GetInt() or 0, table.concat(l, ", "))
	if line ~= said then said = line; tell("%s", line) end -- (his own list on a stricter server: not at every become)
end
-- the published set is what the server makes of his list (its rule on the same numbers; a server with others: never, and nothing is said)
local function answered(set)
	local _, list = AbilMenu.decode(waits)
	local lo = AbilMenu.new_loadout({})
	AbilMenu.load(lo, list or {}, ctx())
	for _, name in ipairs(Abil.menu_names()) do if (lo.set[name] or 0) ~= (set[name] or 0) then return false end end
	return true
end
local greet -- { his list as saved | nil, the set he was given }: said once his screen is there (ok4), so nobody is sent to one he cannot open
local OLD = { "dodgeroll", "secondchance", "oncemore" } -- what the versions up to 1.2.0 took off that a new player has now
local function hello(f, set) -- his first loadout here
	if AbilMenu.lost({ dodgeroll = 1 }, {}, KH2Sora.AbilLevel)[1] and once("roll") and f then
		local own, list = AbilMenu.decode(f)
		if own.dodgeroll == 0 then
			local c, lo, names, need = ctx(), AbilMenu.new_loadout({}), {}, 0
			AbilMenu.load(lo, list, c)
			for _, name in ipairs(OLD) do
				if KH2Sora.AbilLevel(name) > 0 and (own[name] or 0) == 0 and c.cost(name) then names[#names + 1] = called(name); need = need + c.cost(name) end
			end
			local one, last = #names <= 1, table.remove(names)
			local line = ("%s %s off in your saved abilities. Older versions could switch %s off by themselves. You can put %s on again on %s."):format(
				#names > 0 and table.concat(names, ", ") .. " and " .. last or last or called("dodgeroll"), one and "is" or "are", one and "it" or "them", one and "it" or "them", WHERE)
			if AbilMenu.used(lo, c) + need > c.ap_max then
				line = line .. (one and " Switch another ability off first: it needs %d Ability Points." or " Switch others off first: together they need %d Ability Points."):format(need)
			end
			tell("%s", line)
		end
	end
	if not f and AbilMenu.lost(AbilMenu.new_loadout(KH2Sora.AbilConvars()).set, set, KH2Sora.AbilLevel)[1] and once("start") then
		tell("Not all abilities can be on at once: your Ability Points are full. Choose your own on %s.", WHERE)
	end
end
local function persist(me)
	if not KH2Sora.IsSora(me) then
		seen, loaded, asked, had, checkAt, waits, greet = nil, false, {}, nil, nil, nil, nil
		return
	end
	local screen = KH2Sora.HudOn() and KH2Sora.Hud.ok4
	if greet and screen then hello(greet.f, greet.set); greet = nil end
	if screen and waits and RealTime() >= askAt then
		askAt = RealTime() + 1
		if answered(loadout().set) then waits, checkAt = nil, RealTime() end
	end
	if screen and checkAt and RealTime() >= checkAt then checkLost(loadout().set) end
	local s = mine()
	if s == "" or s == seen then return end
	seen = s
	local f = file.Read(FILE, "DATA")
	f = f and f:match("^%s*(.-)%s*$")
	if not AbilMenu.decode(f) then f = nil end
	local out, lo = f or s, loadout()
	if had and not waits then checkAt = RealTime() + SAVE_WAIT end
	for name, a in pairs(asked) do
		local n = lo.set[name] or 0
		if had and RealTime() - a.at < LATE and (n > a.n and a.up or n < a.n and a.down) then had[name] = n end
		if RealTime() - a.at >= SAVE_WAIT then
			asked[name] = nil
		elseif n > a.n and a.up or n < a.n and a.down then
			out = AbilMenu.save(out, name, n, n > a.n, lo.set)
			if out ~= f then
				file.CreateDir("kh2sora")
				file.Write(FILE, out)
				KH2Sora.Log("ABIL file saved")
				f = out
				if waits then waits = out end
			end
		end
		a.n = n
	end
	if not loaded then
		loaded = true
		local own = f and AbilMenu.decode(f) or nil
		greet = { f = f, set = lo.set }
		if screen then hello(f, lo.set); greet = nil end
		had, waits, askAt = own or lo.set, own and f or nil, 0
		if not f or f == s then return end
		net.Start("kh2sora_abil")
		net.WriteUInt(2, 2)
		net.WriteString(f)
		NetEnd.server()
		KH2Sora.Log("ABIL file sent")
	end
end

-- ---------------------------------------------------------------- raw pad (the game's own reads are gated)
local last, rep = 0, {}

local function nopad()
	cvNoPad = cvNoPad or GetConVar("kh2sora_debug_nopad")
	return cvNoPad ~= nil and cvNoPad:GetBool()
end
-- held buttons, presses since the last frame, left stick y, device, left stick x
local function rawPad()
	local live, presses = nil, 0
	if KH2Sora.LiveRaw then live, presses = KH2Sora.LiveRaw() end
	local held, y, dev, x = 0, 0, nil, 0
	if live then
		held, y, dev, x = live.buttons or 0, live.stick and live.stick.y or 0, "live", live.stick and live.stick.x or 0
	elseif not nopad() and KH2Sora.Pad and KH2Sora.Pad.ReadRaw then
		local p = KH2Sora.Pad.ReadRaw()
		if p then held, y, dev, x = p.buttons or 0, p.ly or 0, "pad", p.lx or 0 end
	end
	local new = bor(band(held, bnot(last)), presses)
	last = held
	return held, new, y, dev, x
end

-- ---------------------------------------------------------------- open / close
local function close(why)
	if not panel then return end
	local p = panel
	panel = nil
	if IsValid(p) then p:Remove() end
	if KH2Sora.TakeLivePress then KH2Sora.TakeLivePress() end -- the press that closes it is not the game's
	Gate.close(KH2Sora.PadGate, last)
	KH2Sora.Log("ABIL screen close why=%s", why)
end

local function lost(me)
	if not KH2Sora.AbilOn() then return "off" end
	if not IsValid(me) or not KH2Sora.IsSora(me) then return "notsora" end
	if not me:Alive() then return "dead" end
	return nil
end

local function hit(me) return me.GetMode and HURT[Pack.mode_name(me:GetMode()) or ""] and "hit" or nil end

local makePanel
local function open(src)
	local me = LocalPlayer()
	local why = KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen() and "items" or lost(me) or hit(me) or not (KH2Sora.HudOn() and KH2Sora.Hud.ok4) and "nobake" or mine() == "" and "noserver" or nil
	if why then
		KH2Sora.Log("ABIL screen refused why=%s", why)
		return false
	end
	if KH2Sora.ItemPickDrop then KH2Sora.ItemPickDrop() end -- an item pick that still waits is not for after the screen
	ui.state = Page.new()
	openedAt, popAt, curAt = RealTime(), RealTime(), RealTime()
	rep, ev, ui.rects = { wait = true }, {}, {} -- wait: what is held right now does not move the cursor
	refresh(true)
	Gate.open(KH2Sora.PadGate)
	panel = makePanel()
	play("submenu")
	KH2Sora.Log("ABIL screen open src=%s", src)
	return true
end

concommand.Add("kh2sora_abilities", function(_, _, args)
	if panel then
		play("cancel")
		close("cmd")
	elseif args and args[1] == "menu" then -- the Q menu's button: that menu goes first
		RunConsoleCommand("-menu")
		open("menu")
	elseif gui.IsGameUIVisible() or vgui.CursorVisible() then -- chat, console, a menu: not over them
		KH2Sora.Log("ABIL screen refused why=cursor")
	else
		open("cmd")
	end
end, nil, "KH2 ability screen: open / close (needs kh2sora_feature_hud 1; bind it to a key)")

concommand.Add("kh2sora_abil_pick", function(_, _, args)
	local me = LocalPlayer()
	if lost(me) or not KH2Sora.Hud.ok4 or mine() == "" then return KH2Sora.Log("ABIL pick refused: no ability screen here") end
	pick(args[1], args[2] == "1", "cmd")
end, nil, "kh2sora_abil_pick <ability> 0|1: what the ability screen's confirm sends")

-- ---------------------------------------------------------------- the panel: keys, mouse, drawing
local function hover()
	local x, y = gui.MousePos()
	for i, r in pairs(ui.rects) do
		if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then return i end
	end
	return nil
end

local KEYS = { [KEY_ENTER] = "confirm", [KEY_PAD_ENTER] = "confirm", [KEY_SPACE] = "confirm", [KEY_BACKSPACE] = "cancel", [KEY_R] = "toggle",
	[KEY_Q] = "prev", [KEY_E] = "next" }
local draw
local panelW, panelH

function makePanel()
	local p = vgui.Create("EditablePanel")
	panelW, panelH = ScrW(), ScrH()
	p:SetPos(0, 0)
	p:SetSize(panelW, panelH)
	p:MakePopup()
	function p:OnKeyCodePressed(k)
		if not (KH2Sora.PadKey and KH2Sora.PadKey(k)) then KH2Sora.InputDevice = "keyboard" end
		if input.LookupKeyBinding(k) == "kh2sora_abilities" then
			ev.shut = true
		elseif KEYS[k] then
			ev[KEYS[k]] = true
		end
	end
	function p:OnCursorMoved() ev.hover = hover() end
	function p:OnMousePressed(b)
		KH2Sora.InputDevice = "keyboard"
		local i = hover()
		if b == MOUSE_LEFT and i then
			ev.hover, ev.confirm = i, true
		elseif b == MOUSE_RIGHT then
			if i and ui.state.mode == "list" then ev.hover, ev.toggle = i, true elseif ui.state.mode ~= "list" then ev.cancel = true end
		end
	end
	function p:OnMouseWheeled(d) ev.wheel = (ev.wheel or 0) + d end
	function p:Paint(w, h) draw(w, h) end
	return p
end

hook.Add("Think", "kh2sora_abilmenu", function()
	local abil = KH2Sora.AbilOn()
	if not abil and panel then close("off") end
	local me = LocalPlayer()
	if not IsValid(me) then return end
	if abil then persist(me) end
	if KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen() then -- the items' slot editor has the pad: its presses are not read here
		last = -1 -- what is held when it closes is no new press
		return
	end
	local held, new, y, dev, x = rawPad()
	if KH2Sora.WelcomeOpen and KH2Sora.WelcomeOpen() then return KH2Sora.WelcomeThink(held, new, x, y, dev) end
	if KH2Sora.SetMenuOpen and KH2Sora.SetMenuOpen() then return KH2Sora.SetMenuThink(held, new, x, y, dev) end -- the settings have it
	if not panel then
		Gate.release(KH2Sora.PadGate, held) -- let go: free again
		local tap = band(new, B_OPT) ~= 0
		if KH2Sora.SetMenuOptions then tap = KH2Sora.SetMenuOptions(new, held) end -- held = the settings, so a short press counts on letting go
		if abil and tap and not lost(me) and not gui.IsGameUIVisible() and not vgui.CursorVisible() then open("pad") end
		return
	end
	local why = lost(me) or hit(me)
	if why then return close(why) end
	if not IsValid(panel) then return close("off") end
	if ScrW() ~= panelW or ScrH() ~= panelH then -- another resolution
		panelW, panelH = ScrW(), ScrH()
		panel:SetSize(panelW, panelH)
	end
	local busy = gui.IsGameUIVisible() -- GMod's menu or console is in front: the pad and the held keys are not for the page
	if busy then held, new, y, rep = 0, 0, 0, { wait = true } end
	if dev and held ~= 0 then KH2Sora.InputDevice = dev end
	cvLayout = cvLayout or GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout")
	local R = Btn.roles(cvLayout and cvLayout:GetString() or nil)
	if band(new, R.confirm) ~= 0 then ev.confirm = true end
	if band(new, R.cancel) ~= 0 then ev.cancel = true end
	if band(new, B_TRI) ~= 0 then ev.toggle = true end
	if band(new, B_L1) ~= 0 then ev.prev = true end
	if band(new, B_R1) ~= 0 then ev.next = true end
	local up = band(bor(held, new), B_UP) ~= 0 or y >= STICK_ON or not busy and (input.IsKeyDown(KEY_UP) or input.IsKeyDown(KEY_W))
	local down = band(bor(held, new), B_DOWN) ~= 0 or y <= -STICK_ON or not busy and (input.IsKeyDown(KEY_DOWN) or input.IsKeyDown(KEY_S))
	local d = Page.held(rep, (down and 1 or 0) - (up and 1 or 0), FrameTime())
	ev.down, ev.up = d > 0, d < 0
	refresh()
	local e, st = ev, ui.state
	ev = {}
	if e.shut or band(new, B_OPT) ~= 0 then
		play("cancel")
		return close(e.shut and "key" or "pad")
	end
	local mode, at = st.mode, st.mode == "kb" and st.kb or st.mode == "pop" and st.pop or st.cur
	local out = Page.route(st, ui.view, e)
	if st.mode ~= mode then popAt, ui.rects = RealTime(), {} end
	if st.mode ~= mode or at ~= (st.mode == "kb" and st.kb or st.mode == "pop" and st.pop or st.cur) then curAt = RealTime() end
	if out.send then
		pick(out.send.name, out.send.on, new ~= 0 and dev or "key")
	else
		play(out.sound)
	end
	if out.kb then RunConsoleCommand("kh2sora_menu_keyblade", out.kb) end
	if out.close then close(band(new, R.cancel) ~= 0 and "pad" or "key") end
end)

-- Esc: GMod asks before it shows its menu (GM:OnPauseMenuShow, false = do not); for the page it is cancel
hook.Add("OnPauseMenuShow", "kh2sora_abilmenu", function()
	if not panel then return end
	ev.cancel = true
	return false
end)

-- ---------------------------------------------------------------- drawing
local function cellPoly(sh, cell, x, y, sx, sy)
	local cw, ch = sh.cell[1], sh.cell[2]
	local u, v = (cell % sh.cols) * cw, math.floor(cell / sh.cols) * ch
	return HudClip.rect(x, y, x + cw * sx, y + ch * sy, u, v, u + cw, v + ch)
end

local iconDev, iconRoles = "kb", nil
local function icon(c) return Glyph.text_cells(KH2Sora.Hud.data.icons.buttons, iconDev, c, iconRoles) end

-- text polygons, kept per text / scale while the buttons stay the same
local cache, cacheN, cacheDev, cacheRoles = {}, 0, nil, nil
local function textPolys(text, sx, sy)
	if iconDev ~= cacheDev or iconRoles ~= cacheRoles or cacheN > 300 then
		cache, cacheN, cacheDev, cacheRoles = {}, 0, iconDev, iconRoles
		Camp.forget() -- an icon is another width
	end
	local by = cache[text]
	if not by then
		by = {}
		cache[text], cacheN = by, cacheN + 1
	end
	local key = sx * 1000 + sy
	local t = by[key]
	if t then return t end
	local d = KH2Sora.Hud.data
	t = { font = {}, icon = {} }
	for _, g in ipairs(Camp.text(d.font, text, icon)) do
		if g.icon then
			t.icon[#t.icon + 1] = cellPoly(d.icons, g.icon, g.x * sx, (g.y + ICON_DY) * sy, sx, sy)
		else
			t.font[#t.font + 1] = cellPoly(d.font, g.cell, g.x * sx, g.y * sy, sx, sy)
		end
	end
	by[key] = t
	return t
end

local white, ink = { 1, 1, 1, 1 }, nil -- ink = the letters' colour while a text is drawn
local function shadow(x, y, unit, t)
	local Hud, poly = KH2Sora.Hud, KH2Sora.HudDraw.poly
	SHADOW[4] = ink[4] * 0.75
	for i = 1, #t.font do poly(Hud.mats.font, Hud.data.sheets.font, t.font[i], x, y, unit, SHADOW, 0) end
end
local function letters(x, y, unit, t)
	local Hud, poly, lit = KH2Sora.Hud, KH2Sora.HudDraw.poly, KH2Sora.HudDraw.lit
	local mat, sheet = Hud.mats.font, Hud.data.sheets.font
	local more = false -- the letters do not overlap: every first pass, then every added one
	for i = 1, #t.font do more = lit(mat, sheet, t.font[i], x, y, unit, ink, 0, nil, 1) or more end
	if more then for i = 1, #t.font do lit(mat, sheet, t.font[i], x, y, unit, ink, 0, nil, 2) end end
	white[4] = ink[4]
	for i = 1, #t.icon do poly(Hud.mats.icon, Hud.data.sheets.icon, t.icon[i], x, y, unit, white, 0) end
end

local function byte(v) return math.floor(math.max(0, math.min(255, v * 128)) + 0.5) end -- as KH2 has it
local function drawText(op, ox, oy, unit)
	local HD = KH2Sora.HudDraw
	local t, c = textPolys(op.text, op.sx, op.sy), op.c
	local x, y, s = ox + op.x * HD.ux, oy + op.y * unit, SHADOW_D * unit
	ink = c
	if c[4] >= 1 then -- kept as meshes per text and colour (cl_hudmesh.lua)
		HD.keep(t, "shadow", 1, x + s, y + s, unit, shadow)
		HD.keep(t, "ink", (byte(c[1]) * 256 + byte(c[2])) * 256 + byte(c[3]), x, y, unit, letters)
	else -- fading: another picture every frame
		shadow(x + s, y + s, unit, t)
		letters(x, y, unit, t)
	end
end

local oldRects = {} -- the rectangles of the last frame, used again
local function grow(i, op, ox, oy, ux, unit)
	for _, q in ipairs((HudSeq.quads(KH2Sora.Hud.data, SEQ, op.ag, op.f))) do
		local r = ui.rects[i]
		for k = 1, 4 do
			local x, y = ox + (op.x + q.x[k]) * ux, oy + (op.y + q.y[k]) * unit
			if not r then
				local n = #oldRects
				r, oldRects[n] = oldRects[n] or {}, nil
				r[1], r[2], r[3], r[4] = x, y, x, y
				ui.rects[i] = r
			end
			r[1], r[2], r[3], r[4] = math.min(r[1], x), math.min(r[2], y), math.max(r[3], x), math.max(r[4], y)
		end
	end
end

local nodes = nil -- the page as nodes, until something changes
function draw(w, h)
	local Hud = KH2Sora.Hud
	if not Hud.ok4 then return end
	surface.SetDrawColor(0, 0, 0, 255 * DIM)
	surface.DrawRect(0, 0, w, h)
	local L = HudLayout.camp(w, h)
	local ox, oy = HudLayout.px(L, 0, 0)
	local unit, now, data, HD = L.unit, RealTime(), Hud.data, KH2Sora.HudDraw
	local ux = L.ux
	local test = GetConVar("kh2sora_test_padname")
	test = test and test:GetString() or ""
	iconRoles = Btn.roles(cvLayout and cvLayout:GetString())
	iconDev = Glyph.device(KH2Sora.InputDevice, test ~= "" and test or KH2Sora.PadName and KH2Sora.PadName())
	local st = ui.state
	st.pop_age, st.cur_age = (now - popAt) * 60, (now - curAt) * 60
	local age = (now - openedAt) * 60
	local hits = false
	local function emit(op)
		if op.text then return drawText(op, ox, oy, unit) end
		HD.ux = ux * (op.wx or 1)
		HD.seq(SEQ, op.ag, op.f, ox + op.x * ux, oy + op.y * unit, unit, 1)
		HD.ux = ux
		if hits and op.hit then grow(op.hit, op, ox, oy, ux, unit) end
	end
	HD.ux = ux
	local own = HD.batch(true) -- only HudDraw's polygons from here on
	local n = Camp.layout_length(data, SEQ, "camp", 0)
	Camp.layout(data, SEQ, "camp", age < n and 0 or 1, math.floor(age < n and age or age - n), emit, true)
	if not nodes or not Page.same(st, ui.view, data) then nodes = Page.nodes(st, ui.view, data, C) end
	local N = nodes
	Camp.draw(data, SEQ, N.title, age, emit, nil, true)
	for i, r in pairs(ui.rects) do oldRects[#oldRects + 1], ui.rects[i] = r, nil end
	hits = not N.popup
	Camp.draw(data, SEQ, { N.window }, age, emit, nil, true)
	hits = false
	Camp.draw(data, SEQ, { N.ap, N.prompt, N.help }, age, emit, icon, true)
	if N.popup then
		hits = true
		Camp.draw(data, SEQ, { N.popup }, age, emit, nil, true)
	end
	HD.ux = nil
	if own then HD.batch(false) end
end
