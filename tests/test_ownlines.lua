-- The mod's own messages (D-HUD-63): in our box above KH2's command menu, or in the chat, never in both, never in neither.
-- core/ownlines.lua, cl_ownlines.lua and sv_ownlines.lua under small GMod stubs.
local check = require("lib.check")
local O = require("kh2sora.core.ownlines")
local function ten() return 10 end
local function shown(st) local t = {}; for i, e in ipairs(O.stack(st, 1000, ten)) do t[i] = e.line.text end return table.concat(t, "|") end -- the newest first
local function run(st, s, room, h) for _ = 1, math.floor(s * 20 + 0.5) do O.step(st, 0.05, room or 1000, h or ten) end end
local function think(st, s, how) local out = {}; for _ = 1, math.floor(s * 20 + 0.5) do for _, t in ipairs(O.think(st, 0.05, how) or {}) do out[#out + 1] = t end end return table.concat(out, "|") end

check.run("lines: the newest last, four at most; a fifth waits until the oldest has been read, none is lost", function()
	local st = O.new()
	for _, t in ipairs({ "a", "b", "", "c", "d", "e", "f" }) do check.eq(O.add(st, t), nil) end; O.add(st, nil)
	run(st, 0.05); check.eq(shown(st), "d|c|b|a"); run(st, 2); check.eq(shown(st), "d|c|b|a", "not read yet")
	run(st, 1.05); check.eq(shown(st), "e|d|c|b", "half its time: it makes room"); run(st, 1); check.eq(shown(st), "f|e|d|c")
	run(st, 20); check.eq(#st, 0); check.eq(think(st, 100, "none"), "", "all were seen: none of them in the chat too")
end)

check.run("lines: far too many at once: the oldest that nobody has seen goes to the chat", function()
	local st, out = O.new(), {}
	for i = 1, O.QUEUE + 2 do out[#out + 1] = O.add(st, "n" .. i) end; check.eq(table.concat(out, "|"), "n1|n2"); check.eq(#st, O.QUEUE)
end)

check.run("lines: only the time they are drawn counts; a longer one stays longer; a stall is not read", function()
	local st = O.new(); O.add(st, "short"); O.add(st, ("long "):rep(30))
	run(st, 6); check.eq(#st, 1, "the short one after 5.25 s"); check.eq(st[1].text:sub(1, 4), "long")
	O.step(st, 100, 1000, ten); check.eq(#st, 1, "his game stood still 100 s"); run(st, 9); check.eq(#st, 0)
end)

check.run("lines: where the box cannot be, the chat, once, after a moment; behind a menu or a scene they wait, up to a minute", function()
	local st = O.new(); O.add(st, "a"); O.add(st, "b")
	check.eq(think(st, 1, "none"), "", "a moment: the HUD may be on its way"); check.eq(think(st, 1, "none"), "a|b"); check.eq(#st, 0); check.eq(think(st, 9, "none"), "")
	O.add(st, "a"); check.eq(think(st, 1, "none"), ""); check.eq(think(st, 0.05, "box"), ""); check.eq(think(st, 1, "none"), "", "counted anew"); st = O.new()
	O.add(st, "a"); check.eq(think(st, 59, "wait"), ""); run(st, 1); check.eq(shown(st), "a"); st = O.new()
	O.add(st, "a"); check.eq(think(st, 61, "wait"), "a", "too long"); check.eq(#st, 0)
	O.add(st, "a"); check.eq(think(st, 0.05, "off"), "a", "switched off: at once")
	O.add(st, "a"); check.eq(O.think(st, 50, "none"), nil, "a stall counts as one picture")
end)

check.run("lines: one that was on the screen goes on after a scene, not half a minute later, and never into the chat", function()
	local st = O.new(); O.add(st, "seen"); run(st, 2)
	check.eq(think(st, 29, "wait"), ""); run(st, 0.05); check.eq(shown(st), "seen"); check.eq(think(st, 0.05, "box"), "")
	check.eq(think(st, 31, "none"), ""); check.eq(#st, 0)
	O.add(st, "seen"); run(st, 2); check.eq(think(st, 0.05, "off"), ""); check.eq(#st, 0)
	O.add(st, "a blink"); run(st, 0.3); check.eq(think(st, 31, "none"), "a blink", "that short: nobody has read it")
end)

check.run("lines: the same line again and again stays lit, once, and for its whole time after the last", function()
	local st = O.new(); O.add(st, "again")
	local function a() return O.stack(st, 100, ten)[1].a end
	run(st, 1); check.eq(a(), 1)
	for n = 1, 20 do O.add(st, "again"); check.eq(a(), 1, "no blink " .. n); run(st, 1) end
	check.eq(#st, 1); run(st, 4); check.eq(#st, 1); run(st, 2); check.eq(#st, 0)
	O.add(st, "new"); O.add(st, "new"); check.eq(#st, 1); O.step(st, 0, 100, ten); O.step(st, 0.1, 100, ten); check.near(a(), 0.25, 1e-6, "it fades in"); O.add(st, "new"); check.near(a(), 0.25, 1e-6, "goes on from there")
end)

check.run("lines: one to be answered within seconds goes to the chat after a moment, also from behind a menu; the others wait on", function()
	local st = O.new(); O.add(st, "hint"); O.add(st, "invite", "ann", O.PASSES + O.SOON_MARK)
	check.eq(think(st, 1, "wait"), ""); check.eq(think(st, 1, "wait"), "invite"); check.eq(#st, 1); check.eq(think(st, 50, "wait"), "")
	st = O.new(); for i = 1, 5 do O.add(st, "n" .. i) end; run(st, 0.1); O.add(st, "invite", "ann", O.SOON_MARK); run(st, 0.6)
	check.eq(shown(st), "invite|n4|n3|n2", "a full box makes room for it at once, before the line that waits already")
end)

check.run("lines: what is over before anybody saw it goes, by a later line about the same or by drop; a result, a seen one, one about another stay", function()
	local st, P = O.new(), O.PASSES
	O.add(st, "ann invites", "ann", P); O.add(st, "bob invites", "bob", P); O.add(st, "ann ran out", "ann"); run(st, 0.1); check.eq(shown(st), "ann ran out|bob invites")
	O.add(st, "ann invites", "ann", P); check.eq(#st, 3, "a result is no passing line"); O.drop(st, "bob"); check.eq(#st, 3, "seen"); O.drop(st, "ann"); check.eq(#st, 2); O.drop(st, nil); check.eq(#st, 2)
end)

check.run("lines: wrapped at words, a word too long is cut at whole letters", function()
	local function m(s) return select(2, s:gsub("[^\128-\191]", "")) end
	check.eq(table.concat(O.wrap("Not enough flat ground here.", 10, m), "/"), "Not enough/flat/ground/here."); check.eq(table.concat(O.wrap("a\nb  c", 10, m), "/"), "a/b c")
	check.eq(table.concat(O.wrap("ab abcdefghijkl x", 5, m), "/"), "ab/abcde/fghij/kl x"); check.eq(table.concat(O.wrap("\195\164\195\164\195\164", 2, m), "/"), "\195\164\195\164/\195\164")
	check.eq(#O.wrap("abc", 0, m), 3, "no endless loop"); check.eq(#O.wrap("", 5, m), 0)
end)

check.run("lines: stacked upwards, faded in and out; no room: they come one after the other, a too long one alone", function()
	local st = O.new(); for _, t in ipairs({ "a", "b", "c" }) do O.add(st, t) end
	local function at(room) local t = {}; for i, e in ipairs(O.stack(st, room, ten)) do t[i] = e.line.text .. e.y end return table.concat(t, " ") end
	O.step(st, 0, 25, ten); check.eq(at(25), "b-10 a-20"); run(st, 4, 25); check.eq(at(25), "c-10 b-20")
	run(st, 20, 25); O.add(st, "x"); O.add(st, "y"); O.step(st, 0, 5, ten); check.eq(at(5), "x-10", "one always"); run(st, 4, 5); check.eq(at(5), "y-10")
	st = O.new(); for _, t in ipairs({ "a", "b", "c" }) do O.add(st, t) end; O.step(st, 0, 100, ten); check.eq(at(100), "c-10 b-20 a-30"); check.eq(at(25), "c-10 b-20", "the menu grew")
end)

-- the client
local hooks, recv, drawn, rects, chat_, logs, sent, now, cv, S = {}, {}, {}, {}, {}, {}, {}, 0, "1", {}
local at
local function client()
	hooks, recv, chat_, logs, sent, cv = {}, {}, {}, {}, {}, "1"; S = { hud = true, top = 550, left = 72, me = true, paints = true }
	_G.CLIENT, _G.SERVER = true, false
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CreateClientConVar = function(n, d) check.eq(n .. d, "kh2sora_chat_up1"); return { GetBool = function() return cv ~= "0" end } end
	_G.hook = { Add = function(ev, _, f) hooks[ev] = f end }
	_G.FrameTime = function() return 0.05 end
	_G.ScrW, _G.ScrH = function() return S.w or 1920 end, function() return S.h or 1080 end
	_G.IsValid = function(e) return e ~= nil and e ~= false end
	_G.LocalPlayer = function() return S.me end
	_G.gui = { IsGameUIVisible = function() return S.esc == true end }
	_G.g_SpawnMenu = { IsVisible = function() return S.q == true end }
	_G.Color, _G.color_white = function() return "c" end, "w"
	_G.chat = { AddText = function(_, tag, _, s) check.eq(tag, "[GMODHearts] "); chat_[#chat_ + 1] = s end }
	_G.net = require("lib.netend_stub")({ Receive = function(n, f) recv[n] = f end, ReadString = function() S.reads = (S.reads or 0) + 1; return S.reads % 2 == 1 and S.str or S.about or "" end, ReadUInt = function() return S.mark or 0 end, Start = function(n) sent[#sent + 1] = n end, WriteUInt = function() end, SendToServer = function() end })
	_G.surface = { CreateFont = function(_, t) S.px = t.size end, SetFont = function() end, GetTextSize = function(s) return #s * S.px * 0.6, S.px end, SetDrawColor = function() end,
		DrawRect = function(x, y, w, h) rects[#rects + 1] = { x, y, w, h } end, SetTextColor = function() end, SetTextPos = function(x, y) at = { x, y } end,
		DrawText = function(s) drawn[#drawn + 1] = s; S.low = math.max(S.low or 0, at[2] + S.px) end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, HudOn = function() return S.hud end, CMenuTop = function() return S.top, S.left, S.left + 290 end, AbilMenuOpen = function() return S.page end,
		ItemsMenuOpen = function() return S.items end, BossIntroWants = function() return S.intro end, BossIntroHides = function() return S.scene == true end }
	_G.cam = { Start2D = function() S.two = (S.two or 0) + 1 end, End2D = function() S.two = S.two - 1 end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_ownlines.lua"))()
end
-- s seconds of pictures; HUDPaintBackground is not called where S.paints is off (a scene, the Camera tool)
local function paint(s)
	for _ = 1, math.max(1, math.floor((s or 0) * 20)) do hooks.Think(); drawn, rects, S.low = {}, {}, 0; if S.paints then hooks.HUDPaintBackground() end; hooks.PostDrawHUD(); check.eq(S.two or 0, 0) end
	return table.concat(drawn, "|")
end
local function inChat() return table.concat(chat_, "|") end
local LINE = "Not enough flat ground here. Try a more open place."

check.run("client: a server's line stands above the menu, inside the screen, on small and wide ones too; then it goes", function()
	for _, s in ipairs({ { 1920, 1080, 550, -8 }, { 960, 540, 275, -4 }, { 1024, 768, 391, -20 }, { 3440, 1440, 733, 400 } }) do
		client(); S.w, S.h, S.top, S.left = s[1], s[2], s[3], s[4]; S.str = LINE; recv.kh2sora_line()
		local t = paint(1); check.eq(t:gsub("|", " "):find("Not enough", 1, true) ~= nil, true, t); check.eq(S.low <= S.top, true, s[1] .. ": over the menu")
		local at0 = require("kh2sora.core.hudlayout").frame(s[1], s[2]).at.left -- where the menu's picture begins (what it may cover begins off the screen: seen live)
		for _, r in ipairs(rects) do check.eq(math.abs(r[1] - at0) <= 1 and r[1] >= 8 and r[2] >= 0 and r[1] + r[3] <= s[1] and r[2] + r[4] <= S.top, true, s[1] .. ": the strip") end
		check.eq(paint(10), "", "gone"); check.eq(inChat(), "", "never in the chat"); check.eq(#logs, 1, "once in the console"); check.eq(logs[1], "MESSAGE " .. LINE)
	end
end)

check.run("client: three at once, one of them long, stand over the menu on every screen, the newest lowest", function()
	for _, s in ipairs({ { 1920, 1080 }, { 1024, 768 }, { 1280, 1024 }, { 3440, 1440 }, { 640, 480 } }) do
		client(); S.w, S.h = s[1], s[2]; S.top = 124 / 416 * s[2] -- (the longest page of the menu is open)
		KH2Sora.OwnLine("one"); KH2Sora.OwnLine(("word "):rep(40)); KH2Sora.OwnLine("three"); local t = paint(1)
		check.eq(t:find("one", 1, true) ~= nil and t:find("word", 1, true) ~= nil and t:find("three", 1, true) ~= nil, true, s[1] .. ": " .. t); check.eq(t:sub(1, 5), "three")
		for _, r in ipairs(rects) do check.eq(r[1] >= 0 and r[2] >= 0 and r[1] + r[3] <= s[1] and r[2] + r[4] <= S.top, true, s[1] .. ": on the screen, over the menu") end
		check.eq(inChat(), "")
	end
end)

check.run("client: the names over the players' heads (cl_nametag.lua) are painted by the box itself, before it, once a picture; also without a message or a box; a mistake in them costs no message", function()
	client(); local n, err = 0, 0
	_G.ErrorNoHalt = function(s) check.eq(s:find("kh2sora: NAMETAG ", 1, true), 1); err = err + 1 end
	KH2Sora.NameTagsPaint = function() check.eq(#rects + #drawn, 0, "under the box and its words"); n = n + 1 end
	paint(); check.eq(n, 1, "no message"); KH2Sora.OwnLine("one"); check.eq(paint(), "one|one"); check.eq(n, 2)
	S.hud = false; paint(); check.eq(n, 3, "a player who is no Sora"); S.hud = true; S.page = true; paint(); check.eq(n, 4); S.page = nil; cv = "0"; paint(); check.eq(n, 5, "messages in the chat"); cv = "1"
	KH2Sora.NameTagsPaint = function() error("oops") end; KH2Sora.OwnLine("two"); check.eq(paint():find("two", 1, true) ~= nil, true); check.eq(err, 1)
	KH2Sora.NameTagsPaint = nil; check.eq(paint():find("two", 1, true) ~= nil, true); _G.ErrorNoHalt = nil
end)
check.run("nobody else paints in HUDPaintBackground: GMod does not promise the order of two hooks", function()
	local who = {}
	for _, dir in ipairs({ "addon/kh2sora/lua/kh2sora", "addon/kh2sora/lua/entities", "addon/kh2sora/lua/autorun" }) do
		local l = io.popen('dir /b "' .. dir:gsub("/", "\\") .. '\\*.lua"')
		for name in l:lines() do
			local f = assert(io.open(dir .. "/" .. name, "rb")); local s = f:read("*a"); f:close()
			if s:find('hook.Add("HUDPaintBackground"', 1, true) then who[#who + 1] = name end
		end
		l:close()
	end
	check.eq(table.concat(who, " "), "cl_ownlines.lua")
end)

check.run("client: behind a menu, a scene or the white it waits and comes afterwards, not into the chat", function()
	for _, k in ipairs({ "page", "items", "esc", "q" }) do client(); S[k] = true; KH2Sora.OwnLine("one"); check.eq(paint(5), "", k); S[k] = nil; check.eq(paint(1), "one|one", k); check.eq(inChat(), "", k) end
	client(); KH2Sora.BossWhite = 0.4; KH2Sora.OwnLine("one"); check.eq(paint(5), "", "the white of a boss's hold"); KH2Sora.BossWhite = 0; check.eq(paint(1), "one|one"); check.eq(inChat(), "")
	client(); S.intro, S.paints = true, false; KH2Sora.OwnLine("one"); paint(6); S.intro, S.paints = nil, true; check.eq(paint(1), "one|one", "a boss's start scene"); check.eq(inChat(), "")
	client(); S.intro = true; KH2Sora.OwnLine("one"); check.eq(paint(1), "one|one", "it is still to come (or never does): the HUD is there")
	client(); S.me, S.hud = nil, false; KH2Sora.OwnLine("one"); paint(9); S.me, S.hud = true, true; check.eq(paint(1), "one|one", "he is still joining"); check.eq(inChat(), "")
	client(); S.page = true; KH2Sora.OwnLine("one"); paint(61); check.eq(inChat(), "one", "a minute"); S.page = nil; check.eq(paint(1), "")
end)

-- the four screens: 4:3, 16:9, 21:9, the Steam Deck; and 5:4
local SCREENS = { { 1024, 768 }, { 1920, 1080 }, { 3440, 1440 }, { 1280, 800 }, { 1280, 1024 } }
local function warning(name)
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/cl_bosswarn.lua", "rb")); local s = f:read("*a"); f:close()
	return assert(s:match(name .. ' = "([^"]+)" %.%. OUT'), name) .. assert(s:match('local OUT = "([^"]+)"'))
end
local function clear_of(what) -- no rectangle of the box on the command menu with its Reaction row, the HP bars or Saix's gauge (KH2's lines, where they are drawn)
	local L = require("kh2sora.core.hudlayout").frame(S.w, S.h)
	local function y(u) return (L.top + u) * L.unit end
	check.eq(#rects > 0, true, what .. ": there is a box")
	for _, r in ipairs(rects) do
		check.eq(r[2] + r[4] <= y(212), true, what .. ": over the command menu")
		check.eq(r[2] >= y(64), true, what .. ": on the HP bars or the gauge")
		check.eq(r[1] >= 0 and r[1] + r[3] <= S.w, true, what .. ": on the screen")
	end
end
check.run("client: a boss's light warning in his start scene stands in the box, not in the chat, and goes on in the fight; clear of the command menu, the HP bars and Saix's gauge on every screen", function()
	for _, s in ipairs(SCREENS) do for _, name in ipairs({ "sephiroth", "axel", "saix", "xaldin", "xigbar", "larxene" }) do
		local what = s[1] .. "x" .. s[2] .. " " .. name
		client(); S.w, S.h = s[1], s[2]; local L = require("kh2sora.core.hudlayout").frame(S.w, S.h); S.top = (L.top + 212) * L.unit
		S.intro, S.paints, S.scene = true, false, true; KH2Sora.OwnLine("an ordinary line"); KH2Sora.OwnLine(warning(name), nil, 2)
		local t = paint(4):gsub("|", " "); check.eq(t:find("If that can harm you", 1, true) ~= nil, true, what .. ": " .. t); check.eq(t:find("ordinary", 1, true), nil, "that one waits"); clear_of(what .. " scene")
		S.intro, S.paints, S.scene = nil, true, nil; KH2Sora.BossBar = function() return {} end; KH2Sora.OwnLine(("word "):rep(40))
		t = paint(1):gsub("|", " "); check.eq(t:find("If that can harm you", 1, true) ~= nil, true, what .. ": goes on"); clear_of(what .. " fight")
		paint(60); check.eq(inChat(), "", what)
	end end
	client(); S.intro, S.paints = true, false; KH2Sora.OwnLine("one", nil, 2); paint(3); check.eq(inChat(), "one", "another's camera hides the HUD, no scene: the chat")
	client(); S.scene, S.paints = true, false; cv = "0"; KH2Sora.OwnLine("one", nil, 2); check.eq(inChat(), "one", "he wants them in the chat"); check.eq(paint(1), "")
end)
check.run("core: in a start scene a line that was there before neither shows nor grows older", function()
	local st = O.new(); O.add(st, "old"); run(st, 1); O.add(st, "now", nil, 2); local age = st[1].age
	for _ = 1, 20 do O.step(st, 0.05, 1000, ten, true) end
	check.eq(st[1].age, age); check.eq(#O.stack(st, 1000, ten, true), 1); check.eq(O.stack(st, 1000, ten, true)[1].line.text, "now"); check.eq(shown(st), "now|old")
end)

check.run("client: where the box cannot be seen the chat has it, once, and the box not again", function()
	client(); S.hud = false; KH2Sora.OwnLine("one"); KH2Sora.OwnLine("two"); paint(2); check.eq(inChat(), "one|two", "not Sora, dead, HUD off"); S.hud = true; check.eq(paint(5), ""); check.eq(inChat(), "one|two"); check.eq(#logs, 2)
	client(); S.paints = false; KH2Sora.OwnLine("one"); paint(2); check.eq(inChat(), "one", "the Camera tool, an addon that hides every HUD"); S.paints = true; check.eq(paint(5), "")
	client(); KH2Sora.CMenuTop = function() end; KH2Sora.OwnLine("one"); check.eq(paint(2), "", "this build has no menu"); check.eq(inChat(), "one")
	client(); KH2Sora.HudOn, KH2Sora.CMenuTop = nil, nil; KH2Sora.OwnLine("one"); paint(2); check.eq(inChat(), "one")
	client(); cv = "0"; KH2Sora.OwnLine("one"); check.eq(inChat(), "one", "switched off: at once"); cv = "1"; check.eq(paint(3), ""); check.eq(inChat(), "one"); check.eq(#logs, 1, "the console too")
	client(); KH2Sora.OwnLine("one"); paint(2); cv = "0"; check.eq(paint(1), ""); cv = "1"; check.eq(paint(1), "", "switched off in the middle"); check.eq(inChat(), "", "it was seen")
	client(); KH2Sora.OwnLine(""); KH2Sora.OwnLine(nil); paint(3); check.eq(inChat() .. #logs, "0")
end)

check.run("client: nobody waits behind a menu for a box he does not have: not Sora, dead, HUD off, no menu in the build", function()
	for _, k in ipairs({ "q", "esc", "page" }) do client(); S[k], S.hud = true, false; KH2Sora.OwnLine("one"); paint(1); check.eq(inChat(), "", k); paint(1); check.eq(inChat(), "one", k); S[k], S.hud = nil, true; check.eq(paint(2), "", k) end
	client(); S.q = true; KH2Sora.CMenuTop = function() end; KH2Sora.OwnLine("one"); paint(2); check.eq(inChat(), "one")
end)

check.run("client: a duel invite (15 s) while he builds with the Q menu open: in the chat within two seconds, Sora or not; the menu closed sooner: in the box; over: nowhere", function()
	local function invite() client(); S.q = true; S.str, S.about, S.mark = "Ann challenges you", "duel 1", 3; recv.kh2sora_line() end
	for _, sora in ipairs({ true, false }) do invite(); S.hud = sora; paint(2); check.eq(inChat(), "Ann challenges you"); S.q, S.hud = nil, true; check.eq(paint(2), "", "not again") end
	invite(); paint(1); S.q = nil; check.eq(paint(1), "Ann challenges you|Ann challenges you"); check.eq(inChat(), "")
	invite(); paint(1); S.str, S.about, S.mark = "The invite was cancelled", "duel 1", 0; recv.kh2sora_line(); S.q = nil; check.eq(paint(1), "The invite was cancelled|The invite was cancelled"); check.eq(inChat(), "")
	invite(); paint(1); KH2Sora.OwnLineOver("duel 1"); paint(3); S.q = nil; check.eq(paint(1), ""); check.eq(inChat(), "")
	check.eq(KH2Sora.OwnCovered(), false); S.q = true; check.eq(KH2Sora.OwnCovered(), true)
end)

check.run("client: it tells the server that it has the box, once he is there, and again when the file is loaded again", function()
	client(); check.eq(#sent, 1); check.eq(sent[1], "kh2sora_line", "he was there already"); hooks.InitPostEntity(); check.eq(#sent, 2)
end)

check.run("server: Say = to his box when his game has said that it has one, else the chat; never both", function()
	local said, out, heard, mark = {}, {}, {}, nil
	_G.SERVER, _G.CLIENT, _G.KH2Sora = true, false, {}
	_G.IsValid = function(e) return e ~= nil and not e.gone end
	_G.util = { AddNetworkString = function(n) out.name = n end }
	_G.net = require("lib.netend_stub")({ Receive = function(n, f) heard[n] = f end, Start = function(n) out[#out + 1] = n end, WriteString = function(s) out[#out + 1] = s end, WriteUInt = function(v, bits) if bits == 2 then mark = v end end, Send = function(p) out[#out + 1] = p.id end })
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ownlines.lua"))()
	local function ply(id, bot) return { id = id, IsBot = function() return bot end, ChatPrint = function(_, s) said[#said + 1] = id .. s end } end
	local a, b = ply(1), ply(2)
	KH2Sora.Say(a, "x"); check.eq(table.concat(said, " "), "1x", "an older game, or still loading"); check.eq(#out, 0); check.eq(out.name, "kh2sora_line")
	heard.kh2sora_line(0, a); KH2Sora.Say(a, "y"); KH2Sora.Say(b, "z"); check.eq(table.concat(said, " "), "1x 2z"); check.eq(table.concat(out, " "), "kh2sora_line y  1")
	KH2Sora.Say(nil, "x"); KH2Sora.Say({ gone = true }, "x"); KH2Sora.Say(a, nil); check.eq(#said + #out, 6)
	KH2Sora.Say(a, "i", "duel 2", 3); check.eq(table.concat(out, " "), "kh2sora_line y  1 kh2sora_line i duel 2 1"); check.eq(mark, 3)
end)

check.run("one way for all: no file of ours writes into the chat by itself", function()
	local looked, win = 0, package.config:sub(1, 1) == "\\"
	local may = { ["cl_ownlines.lua"] = true, ["sv_ownlines.lua"] = true }
	for _, dir in ipairs({ "lua/kh2sora", "lua/entities", "lua/weapons", "lua/autorun" }) do
		local d = "addon/kh2sora/" .. dir
		local p = assert(io.popen(win and 'dir /s /b /a-d "' .. d:gsub("/", "\\") .. '\\*.lua"' or "find " .. d .. " -name '*.lua'")); local list, found = p:read("*a"), 0; p:close()
		for f in list:gmatch("[^\r\n]+") do
			f = f:gsub("\\", "/")
			if not f:find("/gen/", 1, true) then
				found = found + 1
				local h = assert(io.open(f, "rb")); local s = h:read("*a"):gsub("%-%-[^\n]*", ""); h:close()
				if not may[f:match("[^/]*$")] then for _, w in ipairs({ "chat%.AddText", "ChatPrint", "HUD_PRINTTALK", "PrintMessage" }) do check.eq(s:find(w), nil, f .. ": " .. w) end end
			end
		end
		check.eq(found > 0, true, dir); looked = looked + found
	end
	check.eq(looked > 250, true, looked .. " looked at")
end)

check.run("D-BOSS-659: a tip whose fight is over goes, also while it is read; nothing else does", function()
	local st = O.new()
	O.add(st, "do this", "bosshint", 2); O.add(st, "something else", nil, 2)
	st[1].on = true; O.drop(st, "bosshint"); check.eq(#st, 2, "as ever: it is being read"); O.drop(st, "bosshint", true); check.eq(#st, 1); check.eq(st[1].text, "something else"); O.drop(st, nil, true); check.eq(#st, 1)
end)
