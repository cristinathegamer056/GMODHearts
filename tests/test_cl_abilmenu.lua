-- cl_hud.lua + cl_cmenu.lua + cl_abilmenu.lua (HUD H4 task 17) under small GMod stubs (no game), made-up fixture bake:
-- opening and its refusals, pad / Xbox / keyboard / mouse input, what is sent, what closes it, the saved file, drawing.
-- KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local build. SHOT=<dir>: also writes the drawn polygons (tools/hud_shot.py).
local check = require("lib.check")
local FAKE = os.getenv("KH2SORA_HUD_GEN") or "tests/fixtures/hud_fake.lua"
local S = require("lib.abil_stub")(FAKE)
local cvars, sent, files, cmds, logs, me = S.cvars, S.sent, S.files, S.cmds, S.logs, S.me
local K = KH2Sora
local PAD = { up = 0x1000, down = 0x2000, l1 = 0x10, r1 = 0x20, cross = 1, circle = 2, tri = 8, options = 0x100 }
local function press(b) S.pad.buttons = b; S.frame(); S.pad.buttons = 0; S.frame() end
local function key(k) S.panel:OnKeyCodePressed(_G["KEY_" .. k]); S.frame() end
local function fresh(nw)
	if K.AbilMenuOpen() then cmds.kh2sora_abilities(me, nil, {}) end
	cvars.kh2sora_feature_hud, cvars.kh2sora_layout, cvars.kh2sora_ap_max = 1, "jp", 60
	me.alive, me.mode, me.sora = true, "idle", true
	me.nw = nw or "163=1,158=1"
	S.frame(); S.clear()
end
local function open() cmds.kh2sora_abilities(me, nil, {}); S.frame() end
local function at(name) -- the cursor on that ability's first row
	for i, r in ipairs(K.AbilPage.view.rows) do if r.name == name then K.AbilPage.state.cur = i; S.frame(); return end end
	error("no row " .. name)
end

check.run("test_cl_abilmenu_refused", function()
	fresh(); cvars.kh2sora_feature_hud = 0; open(); check.eq(K.AbilMenuOpen(), false, "off"); check.eq(S.seen("ABIL screen refused why=off"), true, "said")
	press(PAD.options); check.eq(K.AbilMenuOpen(), false, "the pad does nothing with the feature off")
	fresh(); me.sora = false; open(); check.eq(S.seen("why=notsora"), true, "not Sora")
	fresh(); me.alive = false; open(); check.eq(S.seen("why=dead"), true, "dead")
	fresh(); K.ItemsMenuOpen = function() return true end; open(); check.eq(S.seen("why=items"), true, "one full screen at a time"); K.ItemsMenuOpen = nil
	fresh(); me.mode = "blow"; open(); check.eq(S.seen("ABIL screen refused why=hit"), true, "hurt"); check.eq(S.seen("screen open"), false, "never opened")
	fresh(); me.nw = ""; open(); check.eq(S.seen("why=noserver"), true, "the server has no bake"); check.eq(K.AbilMenuOpen(), false, "closed")
end)

check.run("test_cl_abilmenu_pad", function() -- PS5 and Xbox pads: the same bits (cl_pad.lua)
	fresh(); S.frame(); press(PAD.options); check.eq(K.AbilMenuOpen(), true, "OPTIONS / Menu opens"); check.eq(S.seen("ABIL screen open src=pad"), true, "line")
	check.eq(K.CMenuActive(), false, "the command menu is away"); check.eq(K.Pad.Read().buttons, 0, "the game sees nothing")
	S.pad.buttons, S.pad.lx = PAD.circle, 1; check.eq(K.Pad.Read().buttons, 0, "nor a press"); check.eq(K.Pad.Read().lx, 0, "nor the stick"); S.pad.buttons, S.pad.lx = 0, 0
	at("aircomboplus"); press(PAD.circle); check.eq(K.AbilPage.state.mode, "pop", "Circle confirms (jp)")
	press(PAD.circle); check.eq(sent[1], "1 163 false", "Don't Equip sent: op, item, on"); press(PAD.tri); check.eq(sent[2], "1 163 false", "Triangle at once")
	press(PAD.down); check.eq(K.AbilPage.state.cur > 1, true, "D-pad"); S.pad.ly = -1; S.frame(); local c = K.AbilPage.state.cur; S.frame(30); check.eq(K.AbilPage.state.cur > c, true, "the stick repeats"); S.pad.ly = 0
	S.pad.buttons = PAD.cross; S.frame(); check.eq(K.AbilMenuOpen(), false, "Cross closes"); check.eq(K.Pad.Read().buttons, 0, "held: no jump"); S.pad.buttons = 0; S.frame()
	S.pad.buttons = PAD.cross; check.eq(K.Pad.Read().buttons, PAD.cross, "the next press jumps"); S.pad.buttons = 0
	local live = { buttons = PAD.cross }; open(); K.LiveRaw = function() return live, 0 end; S.frame(); check.eq(K.AbilMenuOpen(), false, "a live press closes too")
	K.Pad.Read(); S.frame(); K.Pad.Read(); check.eq(K.PadGate.latch, PAD.cross, "still held: the idle real pad does not free it"); live.buttons = 0; S.frame(); check.eq(K.PadGate.latch, 0, "let go"); K.LiveRaw = nil
	cvars.kh2sora_layout = "west"; press(PAD.options); at("aircomboplus"); press(PAD.cross); check.eq(K.AbilPage.state.mode, "pop", "Cross / A confirms (west)")
	press(PAD.circle); check.eq(K.AbilPage.state.mode, "list", "Circle / B back"); press(PAD.options); check.eq(K.AbilMenuOpen(), false, "OPTIONS closes")
end)

check.run("test_cl_abilmenu_keyboard", function()
	fresh(); open(); at("aircomboplus")
	key("ENTER"); check.eq(K.AbilPage.state.mode, "pop", "Enter"); key("BACKSPACE"); check.eq(K.AbilPage.state.mode, "list", "Backspace")
	key("R"); check.eq(sent[1], "1 163 false", "R toggles"); local c = K.AbilPage.state.cur; S.keys[KEY_UP] = true; S.frame(); check.eq(K.AbilPage.state.cur ~= c, true, "arrows"); S.keys[KEY_UP] = nil
	S.keys[KEY_S] = true; S.frame(); check.eq(K.AbilPage.state.cur, c, "W / S"); S.keys[KEY_S] = nil
	key("E"); check.eq(S.sound(), "page", "Q / E: the next group"); key("BACKSPACE"); check.eq(K.AbilMenuOpen(), false, "closed"); check.eq(S.panel.removed, true, "its panel too")
end)

check.run("test_cl_abilmenu_mouse", function()
	fresh(); open(); S.paint()
	local r = K.AbilPage.rects[2]; check.eq(r ~= nil, true, "row places known after a draw")
	S.mouse(r[1] + 4, (r[2] + r[4]) / 2); S.panel:OnCursorMoved(); S.frame(); check.eq(K.AbilPage.state.cur, 2, "points at it")
	S.panel:OnMousePressed(MOUSE_LEFT); S.frame(); S.paint(); check.eq(K.AbilPage.state.mode ~= "list" or S.sound() == "error", true, "click")
	S.mouse(-50, -50); K.AbilPage.state.mode = "list"; S.panel:OnMousePressed(MOUSE_LEFT); S.frame(); check.eq(K.AbilPage.state.mode, "list", "a click beside the rows does nothing")
	S.panel:OnMouseWheeled(-1); S.frame(); check.eq(K.AbilPage.state.cur, 3, "wheel")
end)

check.run("test_cl_abilmenu_refuses_itself", function()
	fresh(); cvars.kh2sora_ap_max = 0; open(); at("aerialdive"); key("ENTER"); check.eq(S.sound(), "error", "too dear"); check.eq(#sent, 0, "nothing sent")
	cmds.kh2sora_abil_pick(me, nil, { "aerialdive", "1" }); check.eq(#sent, 0, "nor by the command"); check.eq(S.seen("ABIL pick aerialdive on=1 ok=0 why=ap src=cmd"), true, "said")
	cvars.kh2sora_ap_max = 60; cmds.kh2sora_abil_pick(me, nil, { "aerialdive", "1" }); check.eq(sent[1], "1 560 true", "sent")
	check.eq(K.AbilPage.view.rows[1].on, false, "the row waits for the server"); me.nw = "163=1,560=1"; S.frame(); local on = false
	for _, r in ipairs(K.AbilPage.view.rows) do if r.name == "aerialdive" then on = r.on end end; check.eq(on, true, "its answer")
end)

check.run("test_cl_abilmenu_closes", function()
	for why, f in pairs({ dead = function() me.alive = false end, hit = function() me.mode = "blow" end, off = function() cvars.kh2sora_feature_hud = 0 end,
		notsora = function() me.sora = false end }) do
		fresh(); open(); check.eq(K.AbilMenuOpen(), true, why); f(); S.frame(); check.eq(K.AbilMenuOpen(), false, why); check.eq(S.seen("ABIL screen close why=" .. why), true, why .. " line")
	end
	fresh(); check.eq(K.CMenuActive(), true, "the command menu is back")
end)

check.run("test_cl_abilmenu_file", function() -- saved only after an own pick; sent once per become
	fresh(); me.sora = false; S.frame(); files["kh2sora/abil.txt"] = nil; me.sora = true; S.frame(); check.eq(#sent, 0, "no file: nothing sent")
	me.nw = "163=2"; S.frame(); check.eq(files["kh2sora/abil.txt"], nil, "the server's own change is not saved")
	cmds.kh2sora_abil_pick(me, nil, { "aircomboplus", "1" }); me.nw = "163=3"; S.frame(); check.eq(files["kh2sora/abil.txt"], "163=3", "his pick is")
	S.clear(); me.alive = false; S.frame(); me.alive = true; S.frame(); check.eq(#sent, 0, "a death sends nothing")
	me.sora = false; me.nw = ""; S.frame(); me.sora = true; S.frame(); check.eq(#sent, 0, "not before the server's loadout is here")
	me.nw = "158=1"; S.frame(); check.eq(sent[1], "2 163=3", "then once"); S.frame(); check.eq(#sent, 1, "once"); me.nw = "163=2"; S.frame(); check.eq(files["kh2sora/abil.txt"], "163=3", "a cut answer does not replace it")
	files["kh2sora/abil.txt"] = "garbage"; me.sora = false; S.frame(); S.clear(); me.sora = true; S.frame(); check.eq(#sent, 0, "a broken file is not sent")
end)

check.run("test_cl_abilmenu_file_quick", function() -- picks closer together than a ping, and a stricter server
	local F = "kh2sora/abil.txt"
	local function ask(n, on) cmds.kh2sora_abil_pick(me, nil, { n, on }); S.frame(3) end
	local function to(nw) me.nw = nw; S.frame(3) end
	fresh(); files[F] = nil; ask("aircomboplus", "1"); ask("aerialdive", "1")
	to("163=2,158=1"); to("163=2,158=1,560=1"); check.eq(files[F], "163=2,158=1,560=1", "both answers are saved")
	ask("aircomboplus", "1"); ask("aircomboplus", "1"); to("163=4,158=1,560=1"); check.eq(files[F], "163=3,158=1,560=1", "two copies, one answer (capped)")
	ask("aerialdive", "0"); ask("aerialdive", "1"); to("163=3,158=1"); to("163=3,158=1,560=1"); check.eq(files[F], "163=3,158=1,560=1", "off and on again")
	ask("dodgeroll", "0"); to("163=3,158=1,560=1,564=0"); check.eq(files[F], "163=3,158=1,560=1,564=0", "growth off")
	S.frame(200); to("163=1"); check.eq(files[F], "163=3,158=1,560=1,564=0", "a late trim is not saved")
	files[F] = "163=3,9999=2,158=1,269=1,560=1"; fresh("163=1"); S.frame(200)
	ask("aircomboplus", "0"); to("158=1"); check.eq(files[F], "9999=2,158=1,269=1,560=1", "only the pick goes into his own list; what this server does not know stays")
	ask("combomaster", "1"); to("158=1,539=1"); check.eq(files[F], "9999=2,158=1,539=1,269=1,560=1", "and on, before what this server cut")
	S.clear(); ask("finishingplus", "1"); to("158=1,539=1"); check.eq(S.seen("ABIL file saved"), false, "refused by the server: not saved")
	files[F] = nil
end)

-- what the first server too strict for a list publishes for it (sets that limit)
local function answer(s)
	local AM, HD, Abil = require("kh2sora.core.abilmenu"), require("kh2sora.core.huddata"), require("kh2sora.core.abil")
	local _, list = AM.decode(s)
	for max = 60, 0, -1 do
		local lo = AM.new_loadout({})
		local kept, n = AM.load(lo, list, { ap_max = max, level = K.AbilLevel, cost = function(name) local r = HD.abil(K.Hud.data, Abil.item(name, K.AbilLevel(name))); return r and r.ap end }), 0
		for _, e in ipairs(list) do n = n + e[2] end
		if kept < n then cvars.kh2sora_ap_max = max; return AM.encode(lo) end
	end
end

check.run("test_cl_abilmenu_told", function() -- what is off for want of room is said: once ever for the starting set and for an old list without Dodge Roll
	local F, T, chat = "kh2sora/abil.txt", "kh2sora/abil_told.txt", S.chat
	local function said() local t = table.concat(chat, " | "); for i = #chat, 1, -1 do chat[i] = nil end return t end
	local function become(nw, frames) me.sora = false; S.frame(); me.nw = nw; me.sora = true; S.frame(frames or 300) end
	S.reload(); fresh(); files[F], files[T] = nil, nil; cvars.kh2sora_ability_aircomboplus = 3; said()
	become("163=2,158=1,564=1"); local t = said(); check.eq(t:find("Not all abilities can be on at once", 1, true) ~= nil and not t:find("Dodge Roll", 1, true), true, t)
	become("163=2,158=1,564=1"); check.eq(said(), "", "once ever")
	me.nw = "158=1,564=1"; S.frame(300); t = said(); check.eq(t:find("the limit here is 60). Off now: ", 1, true) ~= nil, true, "the host lowers it: " .. t)
	S.frame(300); check.eq(said(), "")
	cmds.kh2sora_abil_pick(me, nil, { "dodgeroll", "0" }); S.frame(3); me.nw = "158=1,564=0"; S.frame(300); check.eq(said(), "", "his own pick is no loss")
	check.eq(files[F], "158=1,564=0"); become("158=1,564=0"); check.eq(said(), "", "nor is it an older version's")
	-- a list from before: Dodge Roll off in it, nobody can tell by whom
	S.reload(); files[T] = nil; files[F] = "163=2,158=1,564=0"; become("163=2,158=1,564=0"); t = said()
	check.eq(t:find("is off in your saved abilities", 1, true) and not t:find("Switch", 1, true) ~= nil and not t:find("Not all", 1, true), true, t); check.eq(files[F], "163=2,158=1,564=0", "his list is left alone")
	become("163=2,158=1,564=0"); check.eq(said(), "", "once ever")
	S.reload(); files[T] = nil; files[F] = "163=2,158=1,564=1"; become("163=2,158=1,564=1"); check.eq(said(), "", "his list has it")
	-- a stricter server cuts his list: one line, not at every become
	files[F] = "163=3,158=1,564=1"; local cut = answer(files[F]); become(cut); check.eq(said():find("Off now: ", 1, true) ~= nil, true, cut); become(cut); check.eq(said(), ""); cvars.kh2sora_ap_max = 60
	files[F], files[T], cvars.kh2sora_ability_aircomboplus = nil, nil, nil
end)

check.run("test_cl_abilmenu_told_late", function() -- the server's answer to his list comes late, or his game stood still: nothing is judged before it
	local F, T, chat = "kh2sora/abil.txt", "kh2sora/abil_told.txt", S.chat
	local function said() local t = table.concat(chat, " | "); for i = #chat, 1, -1 do chat[i] = nil end return t end
	local function begin(file, nw, frames) files[F], files[T] = file, "roll start"; me.sora = false; S.frame(); me.nw = nw; me.sora = true; S.frame(frames) end
	S.reload(); fresh(); said()
	for _, wait in ipairs({ 240, 1200, 3 }) do
		begin("163=3,158=1,564=1", "158=1,564=1", wait); check.eq(said(), "", "no answer yet, " .. wait)
		if wait == 3 then S.skip(20) end
		me.nw = "163=3,158=1,564=1"; S.frame(300); check.eq(said(), "", "his list is on, after " .. wait)
	end
	-- a cut answer, as late: one line; what this server's own rule keeps of the list is the answer
	local cut = answer("163=3,158=1,564=1"); check.eq(cut ~= "163=3,158=1,564=1", true, cut)
	begin("163=3,158=1,564=1", "539=1", 1200); check.eq(said(), "")
	me.nw = cut; S.frame(300); local t = said(); check.eq(select(2, t:gsub("Off now: ", "")), 1, t)
	cvars.kh2sora_ap_max = 60
	-- his own pick, answered after 5 s: no loss
	begin(nil, "163=2,158=1,564=1", 300); said(); cmds.kh2sora_abil_pick(me, nil, { "aircomboplus", "0" }); S.frame(300); me.nw = "163=1,158=1,564=1"; S.frame(300); check.eq(said(), "")
	files[F], files[T] = nil, nil
end)

check.run("test_cl_abilmenu_told_no_file", function() -- the file cannot be written: once in this game all the same; the same loss is said again after he put it back on
	local F, T, chat = "kh2sora/abil.txt", "kh2sora/abil_told.txt", S.chat
	local function said() local t = table.concat(chat, " | "); for i = #chat, 1, -1 do chat[i] = nil end return t end
	local write = file.Write
	S.reload(); fresh(); said(); file.Write = function() end
	files[F], files[T], cvars.kh2sora_ability_aircomboplus = nil, nil, 3
	local n = 0
	for _ = 1, 3 do me.sora = false; S.frame(); me.nw = "163=2,158=1,564=1"; me.sora = true; S.frame(300); if said():find("Not all abilities", 1, true) then n = n + 1 end end
	file.Write = write; check.eq(n, 1)
	me.nw = "158=1,564=1"; S.frame(300); check.eq(said():find("Off now", 1, true) ~= nil, true)
	cmds.kh2sora_abil_pick(me, nil, { "aircomboplus", "1" }); me.nw = "163=1,158=1,564=1"; S.frame(300); check.eq(said(), "")
	me.nw = "158=1,564=1"; S.frame(300); check.eq(said():find("Off now", 1, true) ~= nil, true, "again")
	files[F], files[T], cvars.kh2sora_ability_aircomboplus = nil, nil, nil
end)

check.run("test_cl_abilmenu_told_room", function() -- an old list without Dodge Roll: what he can put on again, and whether there is room for it
	local F, T, chat = "kh2sora/abil.txt", "kh2sora/abil_told.txt", S.chat
	local function said() local t = table.concat(chat, " | "); for i = #chat, 1, -1 do chat[i] = nil end return t end
	local function cost(n) return require("kh2sora.core.huddata").abil(K.Hud.data, require("kh2sora.core.abil").item(n, K.AbilLevel(n))).ap end
	local function line(f, max)
		S.reload(); files[F], files[T], cvars.kh2sora_ap_max = f, nil, max
		me.sora = false; S.frame(); me.nw = f; me.sora = true; S.frame(300)
		local t = said(); cvars.kh2sora_ap_max = 60; return t
	end
	fresh(); said()
	local own = cost("aircomboplus") * 2 + cost("aerialrecovery"); local roll = cost("dodgeroll")
	local t = line("163=2,158=1,564=0", own + roll); check.eq(t:find("is off in your saved", 1, true) ~= nil, true, t); check.eq(t:find("Switch", 1, true), nil, "just room: " .. t)
	t = line("163=2,158=1,564=0", own + roll - 1); check.eq(t:find(" Switch another ability off first: it needs " .. roll .. " Ability Points.", 1, true) ~= nil, true, t)
	cvars.kh2sora_feature_support = 1
	local all = roll + cost("secondchance") + cost("oncemore")
	t = line("163=2,158=1,564=0", own + all - 1)
	check.eq(t:find("^[^,]+, .+ and .+ are off in your saved abilities") ~= nil and t:find(" Switch others off first: together they need " .. all .. " Ability Points.", 1, true) ~= nil, true, t)
	t = line("163=2,158=1,415=1,564=0", own + 40); check.eq(t:find("^[^,]+ and [^,]+ are off") ~= nil and not t:find("Switch", 1, true), true, t)
	cvars.kh2sora_feature_support = nil
	files[F], files[T] = nil, nil
end)

check.run("test_cl_abilmenu_told_no_build", function() -- no build of his own: no line about a screen he cannot open, and it is not used up
	local F, T, chat = "kh2sora/abil.txt", "kh2sora/abil_told.txt", S.chat
	local function said() local t = table.concat(chat, " | "); for i = #chat, 1, -1 do chat[i] = nil end return t end
	local ok, data = K.Hud.ok4, K.Hud.data
	S.reload(); files[F], files[T] = "163=2,158=1,564=0", nil
	K.Hud.ok4, K.Hud.data = false, nil
	me.sora = false; S.frame(); me.nw = "158=1,564=0"; me.sora = true; S.frame(600)
	check.eq(said(), ""); check.eq(files[T], nil, "nothing is marked as said")
	K.Hud.ok4, K.Hud.data = ok, data; S.frame(5); local t = said(); check.eq(t:find("off in your saved abilities", 1, true) ~= nil, true, "his build is there now: " .. t)
	files[F], files[T] = nil, nil
end)

check.run("test_cl_abilmenu_held_at_open", function() -- what is held while it opens does not move the cursor
	for _, k in ipairs({ KEY_W, KEY_DOWN }) do
		fresh(); S.keys[k] = true; open(); S.frame(40); check.eq(K.AbilPage.state.cur, 1, "held key"); S.keys[k] = nil; S.frame()
		S.keys[KEY_S] = true; S.frame(); check.eq(K.AbilPage.state.cur, 2, "the next press counts"); S.keys[KEY_S] = nil; S.frame()
	end
	fresh(); S.pad.ly = -1; S.frame(); press(PAD.options); S.frame(40); check.eq(K.AbilPage.state.cur, 1, "held stick"); S.pad.ly = 0; S.frame(); press(PAD.down); check.eq(K.AbilPage.state.cur, 2, "then free")
end)

check.run("test_cl_abilmenu_esc", function() -- behind GMod's Esc menu / console nothing works it; Esc itself = cancel
	fresh(); open(); S.gameui = true; at("aircomboplus"); local c = K.AbilPage.state.cur
	for _, b in pairs({ PAD.circle, PAD.tri, PAD.down, PAD.l1, PAD.cross, PAD.options }) do press(b) end
	S.pad.ly, S.keys[KEY_UP] = -1, true; S.frame(30)
	check.eq(K.AbilMenuOpen(), true, "still open"); check.eq(K.AbilPage.state.mode, "list", "no popup"); check.eq(K.AbilPage.state.cur, c, "cursor"); check.eq(#sent, 0, "nothing sent")
	S.gameui = false; S.frame(30); check.eq(K.AbilPage.state.cur, c, "still held when it goes away: nothing"); S.pad.ly, S.keys[KEY_UP] = 0, nil; S.frame()
	key("ENTER"); check.eq(S.hooks["OnPauseMenuShow/kh2sora_abilmenu"](), false, "GMod's menu stays away"); S.frame(); check.eq(K.AbilPage.state.mode, "list", "Esc: popup back")
	S.hooks["OnPauseMenuShow/kh2sora_abilmenu"](); S.frame(); check.eq(K.AbilMenuOpen(), false, "Esc: closed"); check.eq(S.seen("ABIL screen close why=key"), true, "line")
	check.eq(S.hooks["OnPauseMenuShow/kh2sora_abilmenu"](), nil, "closed: GMod's own menu")
end)

check.run("test_cl_abilmenu_keyblades", function() -- the kb work contract, with a stand-in
	fresh(); check.eq(K.AbilText(158) ~= nil, true, "AbilText from the bake"); check.eq(K.AbilText(1), nil, "unknown")
	open(); check.eq(K.AbilPage.view.rows[#K.AbilPage.view.rows].cat ~= "weapons", true, "without the Keyblades: no row"); open()
	K.KbAbilityRow = function() return { set = "02", blade = "Star", item = 158, label = "Recovery", fixed = true, effect = true, ap = 0 } end
	K.KbPickList = function() return { { set = "01", name = "One", str = 3, mag = 1, label = "" }, { set = "02", name = "Star", str = 4, mag = 2, label = "Recovery" } } end
	open(); local rows = K.AbilPage.view.rows; check.eq(rows[#rows].cat, "weapons", "its group"); K.AbilPage.state.cur = #rows
	key("ENTER"); check.eq(K.AbilPage.state.mode, "kb", "the list"); check.eq(K.AbilPage.state.kb, 2, "on his"); S.paint()
	key("ENTER"); check.eq(S.ran[#S.ran], "kh2sora_menu_keyblade 02", "picked"); cvars.kh2sora_keyblade_lock = 1; key("ENTER"); S.clear(); key("ENTER"); check.eq(#S.ran, 0, "locked"); check.eq(S.sound(), "error", "says so")
	K.KbAbilityRow, K.KbPickList, cvars.kh2sora_keyblade_lock = nil, nil, 0
end)

check.run("test_cl_hud_lit", function() -- HudDraw.lit: the whole brightness, added in linear light (the AP bar measured 168 for 245 with one added pass)
	local HD, got = K.HudDraw, {}
	local poly0 = HD.poly
	HD.poly = function(_, _, _, _, _, _, c, blend) got[#got + 1] = { c[1], c[2], c[3], c[4], blend } end
	local function lin(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
	local function sum(k) local n = 0; for _, c in ipairs(got) do n = n + lin(0.5 * c[k]) end; return n end
	HD.lit(1, 1, 1, 0, 0, 1, { 1.99, 1.88, 0, 1 }, 0); check.eq(got[1][5], 0, "the base is blended"); check.eq(got[2][5], 1, "the rest added"); check.near(sum(1), lin(0.995), 0.01, "yellow, red"); check.near(sum(2), lin(0.94), 0.01, "green"); check.eq(sum(3), 0, "no blue")
	got = {}; HD.lit(1, 1, 1, 0, 0, 1, { 1.5, 1, 1, 0.5 }, 0, 0.5); for _, c in ipairs(got) do check.eq(c[4], 0.25, "alpha x alpha in every pass") end
	got = {}; HD.lit(1, 1, 1, 0, 0, 1, { 1.5, 1, 1, 1 }, 2); check.eq(#got, 1, "a subtracting part is not brightened"); check.eq(got[1][5], 2, "its blend")
	HD.poly = poly0
end)

check.run("test_cl_abilmenu_cheap", function() -- review: the rows only on a change; a few blend switches a frame; none left on
	fresh(); open(); S.frame(60); local rows = K.AbilPage.view.rows
	S.frame(5); check.eq(K.AbilPage.view.rows, rows, "nothing changed: the same rows")
	collectgarbage(); collectgarbage("stop"); local k0 = collectgarbage("count"); S.frame(200); local k = (collectgarbage("count") - k0) / 200; collectgarbage("restart")
	check.eq(k < 2, true, string.format("%.2f KB a frame", k))
	local function new(what) S.frame(); check.eq(K.AbilPage.view.rows ~= rows, true, what); rows = K.AbilPage.view.rows end
	cvars.kh2sora_ap_max = 9; new("AP max"); check.eq(K.AbilPage.view.max, 9); me.nw = "163=2,158=1"; new("the loadout"); cvars.kh2sora_feature_aircombo = 0; new("a feature"); cvars.kh2sora_feature_aircombo = 1; new("back")
	K.HeldRow = function() return K.ROW end; K.ROW = {}; new("the Keyblade"); K.ROW = {}; new("its bake came"); K.HeldRow = nil; new("gone")
	local n, sw = S.paint(); check.eq(sw < n / 4, true, n .. " polygons, " .. sw .. " switches"); check.eq(S.blendOn and true or false, false, "normal blending after the page")
end)

check.run("test_cl_abilmenu_cursor", function() -- review: the command does not open it over a menu, the chat or the console; the menu's own button does
	fresh(); S.cursor = true; open(); check.eq(K.AbilMenuOpen(), false, "a cursor"); check.eq(S.seen("ABIL screen refused why=cursor"), true, "said")
	S.clear(); cmds.kh2sora_abilities(me, nil, { "menu" }); check.eq(K.AbilMenuOpen(), true, "the Q menu's button"); check.eq(S.ran[1], "-menu", "that menu goes"); open(); check.eq(K.AbilMenuOpen(), false, "the command still closes it")
	S.cursor = nil; S.gameui = true; open(); check.eq(K.AbilMenuOpen(), false, "GMod's menu"); S.gameui = nil; open(); check.eq(K.AbilMenuOpen(), true, "free")
end)

check.run("test_cl_abilmenu_resize", function() -- review: another resolution while it is open
	fresh(); open(); check.eq(S.panel.w, 1920); S.w, S.h = 1280, 720; S.frame(); check.eq(S.panel.w, 1280, "width"); check.eq(S.panel.h, 720, "height"); S.paint(); S.w, S.h = 1920, 1080; S.frame(); check.eq(S.panel.w, 1920)
end)

check.run("test_cl_abilmenu_draws", function()
	fresh(); open(); S.frame(60); local n = S.paint(); check.eq(n > 20, true, "polygons"); at("aircomboplus"); key("ENTER"); S.frame(30); check.eq(S.paint() > n, true, "the popup on top")
	for _, d in ipairs({ "keyboard", "pad" }) do K.InputDevice = d; S.paint() end
	S.shot("_pop"); key("BACKSPACE"); cvars.kh2sora_ap_max = 10; at("aerialdive"); S.frame(30); S.shot("")
	K.InputDevice = "keyboard"; at("dodgeroll"); S.frame(30); S.shot("_kb"); cvars.kh2sora_ap_max = 0; S.frame(); S.paint()
end)

check.run("test_cl_abilmenu_mesh", function() -- the page as meshes: the same picture, few draws, no garbage. Last: it replaces the stubs
	local M = require("lib.abil_stub")(FAKE, true)
	local function frames(n) M.frame(n); M.paint() end
	M.me.nw = "163=1,158=1"; M.frame(2); M.cmds.kh2sora_abilities(M.me, nil, {}); frames(200)
	local function both(what)
		M.cvars.kh2sora_test_hudpoly = 1; local want = M.lines()
		M.cvars.kh2sora_test_hudpoly = 0; M.lines(); local got = M.lines()
		check.eq(#got > 20, true, what); check.eq(#got, #want, what)
		for i = 1, #want do check.eq(got[i], want[i], what .. " line " .. i) end
		M.draws, M.built = 0, 0; M.paint()
		return #got, M.draws, M.built
	end
	local n, draws, built = both("the list")
	if os.getenv("KH2SORA_HUD_GEN") then print(string.format("  list: %d polygons, %d draws, %d corners built", n, draws, built)) end
	check.eq(draws < n, true, draws .. " draws for " .. n); check.eq(built < (os.getenv("KH2SORA_HUD_GEN") and 2000 or 1), true, "kept (the real page has four loops of 1501 frames and more: those are gathered)")
	M.panel:OnKeyCodePressed(KEY_DOWN); frames(3); both("another row")
	M.panel:OnKeyCodePressed(KEY_ENTER); frames(5); both("the popup opening"); frames(100); both("the popup")
	M.panel:OnKeyCodePressed(KEY_BACKSPACE); frames(60)
	for _ = 1, 700 do frames(1) end
	local best = math.huge
	for _ = 1, 3 do
		collectgarbage(); collectgarbage("stop"); local k0 = collectgarbage("count")
		for _ = 1, 200 do M.paint() end
		best = math.min(best, (collectgarbage("count") - k0) / 200); collectgarbage("restart")
	end
	if os.getenv("KH2SORA_HUD_GEN") then print(string.format("  %.2f KB a frame", best)) end
	check.eq(best < 2, true, string.format("%.2f KB a frame", best))
end)
