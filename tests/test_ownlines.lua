-- The mod's own chat lines above KH2's command menu (D-HUD-63): core/ownlines.lua, cl_ownlines.lua and sv_ownlines.lua under small GMod stubs.
local check = require("lib.check")
local O = require("kh2sora.core.ownlines")
local function texts(st) local t = {}; for i, l in ipairs(st) do t[i] = l.text end return table.concat(t, "|") end

check.run("lines: the newest last, four at most, the same one only once", function()
	local st = O.new()
	for _, t in ipairs({ "a", "b", "", "c", "a" }) do O.add(st, t, 0) end; check.eq(texts(st), "b|c|a")
	O.add(st, "d", 0); O.add(st, "e", 0); check.eq(texts(st), "c|a|d|e"); O.add(st, nil, 0); check.eq(#st, 4)
end)

check.run("lines: only the time they are drawn counts; a longer one stays longer; one nobody can see goes after 12 s", function()
	local st = O.new(); O.add(st, "short", 0); O.add(st, ("long "):rep(30), 0)
	for i = 1, 60 do O.step(st, i / 10, 0.1) end; check.eq(#st, 1, "the short one after 5.25 s"); check.eq(st[1].text:sub(1, 4), "long")
	O.step(st, 106, 100); check.eq(#st, 1, "his game stood still 100 s: not read"); for i = 1, 100 do O.step(st, 106 + i / 10, 0.1) end; check.eq(#st, 0)
	O.add(st, "waits", 200); O.expire(st, 211); check.eq(#st, 1); O.expire(st, 213); check.eq(#st, 0)
	O.add(st, "seen", 300); O.step(st, 300, 0.1); O.expire(st, 330); check.eq(#st, 1, "a scene came in between: it goes on after it")
	O.expire(st, 330.5); check.eq(#st, 0, "not half an hour later")
end)

check.run("lines: the same line again and again stays lit, and for its whole time after the last", function()
	local st = O.new(); O.add(st, "again", 0)
	local function a() return O.stack(st, 100, function() return 10 end)[1].a end
	for i = 1, 10 do O.step(st, i / 10, 0.1) end; check.eq(a(), 1)
	for n = 1, 20 do O.add(st, "again", n); check.eq(a(), 1, "no blink " .. n); for i = 1, 10 do O.step(st, n + i / 10, 0.1) end end
	check.eq(#st, 1); for i = 1, 40 do O.step(st, 21 + i / 10, 0.1) end; check.eq(#st, 1); for i = 1, 20 do O.step(st, 25 + i / 10, 0.1) end; check.eq(#st, 0)
	O.add(st, "new", 50); O.add(st, "new", 51); check.eq(a(), 0, "not seen yet: it fades in"); O.step(st, 51, 0.1); O.add(st, "new", 51); check.near(a(), 0.25, 1e-6, "goes on from there")
end)

check.run("lines: wrapped at words, a word too long is cut at whole letters", function()
	local function m(s) return select(2, s:gsub("[^\128-\191]", "")) end
	check.eq(table.concat(O.wrap("Not enough flat ground here.", 10, m), "/"), "Not enough/flat/ground/here."); check.eq(table.concat(O.wrap("a\nb  c", 10, m), "/"), "a/b c")
	check.eq(table.concat(O.wrap("ab abcdefghijkl x", 5, m), "/"), "ab/abcde/fghij/kl x"); check.eq(table.concat(O.wrap("\195\164\195\164\195\164", 2, m), "/"), "\195\164\195\164/\195\164")
	check.eq(#O.wrap("abc", 0, m), 3, "no endless loop"); check.eq(#O.wrap("", 5, m), 0)
end)

check.run("lines: stacked upwards, faded in and out, the oldest left out when there is no room", function()
	local st = O.new(); for _, t in ipairs({ "a", "b", "c" }) do O.add(st, t, 0) end
	local function at(room) local t = {}; for i, e in ipairs(O.stack(st, room, function() return 10 end)) do t[i] = e.line.text .. e.y end return table.concat(t, " ") end
	check.eq(at(100), "c-10 b-20 a-30"); check.eq(at(25), "c-10 b-20"); check.eq(at(5), "c-10", "one always")
	check.eq(O.stack(st, 100, function() return 1 end)[1].a, 0); O.step(st, 0, 0.1); O.step(st, 0, 0.1); check.near(O.stack(st, 100, function() return 1 end)[1].a, 0.5, 1e-6)
end)

-- the client
local hooks, recv, drawn, rects, now, cv, S = {}, {}, {}, {}, 0, "1", {}
local at
local function client()
	hooks, recv, now, cv = {}, {}, now + 100, "1"; S = { hud = true, top = 550, left = 72 }
	_G.CLIENT, _G.SERVER = true, false
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CreateClientConVar = function(n, d) check.eq(n .. d, "kh2sora_chat_up1"); return { GetBool = function() return cv ~= "0" end } end
	_G.hook = { Add = function(ev, _, f) hooks[ev] = f end }
	_G.RealTime, _G.FrameTime = function() return now end, function() return 0.05 end
	_G.ScrW, _G.ScrH = function() return S.w or 1920 end, function() return S.h or 1080 end
	_G.net = { Receive = function(n, f) recv[n] = f end, ReadString = function() return S.str end }
	_G.surface = { CreateFont = function(_, t) S.px = t.size end, SetFont = function() end, GetTextSize = function(s) return #s * S.px * 0.6, S.px end, SetDrawColor = function() end,
		DrawRect = function(x, y, w, h) rects[#rects + 1] = { x, y, w, h } end, SetTextColor = function() end, SetTextPos = function(x, y) at = { x, y } end,
		DrawText = function(s) drawn[#drawn + 1] = s; S.low = math.max(S.low or 0, at[2] + S.px) end }
	_G.KH2Sora = { HudOn = function() return S.hud end, CMenuTop = function() return S.top, S.left, S.left + 290 end, AbilMenuOpen = function() return S.page end, ItemsMenuOpen = function() return S.items end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_ownlines.lua"))()
end
local function paint(s) for _ = 1, math.max(1, math.floor((s or 0) * 20)) do now = now + 0.05; drawn, rects, S.low = {}, {}, 0; hooks.HUDPaint() end return table.concat(drawn, "|") end
local LINE = "Not enough flat ground here. Try a more open place."

check.run("client: a server's line stands above the menu, inside the screen, on small and wide ones too; then it goes", function()
	for _, s in ipairs({ { 1920, 1080, 550, -8 }, { 960, 540, 275, -4 }, { 1024, 768, 391, -20 }, { 3440, 1440, 733, 400 } }) do
		client(); S.w, S.h, S.top, S.left = s[1], s[2], s[3], s[4]; S.str = LINE; recv.kh2sora_line()
		local t = paint(1); check.eq(t:gsub("|", " "):find("Not enough", 1, true) ~= nil, true, t); check.eq(S.low <= S.top, true, s[1] .. ": over the menu")
		local at0 = require("kh2sora.core.hudlayout").frame(s[1], s[2]).at.left -- where the menu's picture begins (what it may cover begins off the screen: seen live)
		for _, r in ipairs(rects) do check.eq(math.abs(r[1] - at0) <= 1 and r[1] >= 8 and r[2] >= 0 and r[1] + r[3] <= s[1] and r[2] + r[4] <= S.top, true, s[1] .. ": the strip") end
		check.eq(paint(10), "", "gone")
	end
end)

check.run("client: it waits under the ability page, the settings, the items; without the HUD or with the switch off only the chat has it", function()
	client(); S.page = true; KH2Sora.OwnLine("one"); check.eq(paint(5), ""); S.page = false; check.eq(paint(1), "one|one")
	client(); S.items = true; KH2Sora.OwnLine("one"); check.eq(paint(5), ""); S.items = nil; check.eq(paint(1), "one|one")
	client(); KH2Sora.BossWhite = 0.4; KH2Sora.OwnLine("one"); check.eq(paint(5), "", "the white of a boss's hold"); KH2Sora.BossWhite = 0; check.eq(paint(1), "one|one")
	client(); S.hud = false; KH2Sora.OwnLine("one"); check.eq(paint(20), ""); S.hud = true; check.eq(paint(1), "", "too old now")
	client(); cv = "0"; KH2Sora.OwnLine("one"); cv = "1"; check.eq(paint(1), "")
	client(); KH2Sora.OwnLine("one"); paint(1); cv = "0"; check.eq(paint(1), ""); cv = "1"; check.eq(paint(1), "", "switched off in the middle")
	client(); S.top = nil; KH2Sora.CMenuTop = function() end; KH2Sora.OwnLine("one"); check.eq(paint(1), "", "this build has no menu")
end)

check.run("server: Say = the chat once, and the same line for his own screen; a bot has none", function()
	local said, sent = {}, {}
	_G.SERVER, _G.CLIENT, _G.KH2Sora = true, false, {}
	_G.util = { AddNetworkString = function(n) sent.name = n end }
	_G.net = require("lib.netend_stub")({ Start = function(n) sent[#sent + 1] = n end, WriteString = function(s) sent[#sent + 1] = s end, WriteUInt = function() end, Send = function(p) sent[#sent + 1] = p.id end })
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ownlines.lua"))()
	local function ply(id, bot) return { id = id, IsBot = function() return bot end, ChatPrint = function(_, s) said[#said + 1] = id .. s end } end
	check.eq(KH2Sora.Say(ply(1), "x"), true); check.eq(table.concat(said, " "), "1x"); check.eq(sent.name, "kh2sora_line"); check.eq(table.concat(sent, " "), "kh2sora_line x 1")
	KH2Sora.Say(ply(2, true), "y"); check.eq(#sent, 3); check.eq(#said, 2)
end)

check.run("every line of ours that goes into the chat also goes there", function()
	local n, looked, win = 0, 0, package.config:sub(1, 1) == "\\"
	for _, dir in ipairs({ "lua/kh2sora", "lua/kh2sora/core", "lua/entities", "lua/weapons", "lua/autorun" }) do
		local d = "addon/kh2sora/" .. dir
		local p = assert(io.popen(win and 'dir /s /b /a-d "' .. d:gsub("/", "\\") .. '\\*.lua"' or "find " .. d .. " -name '*.lua'")); local list, found = p:read("*a"), 0; p:close()
		for f in list:gmatch("[^\r\n]+") do
			if not f:gsub("\\", "/"):find("/gen/", 1, true) then
				found = found + 1
				local h = assert(io.open(f, "rb")); local s = h:read("*a"):gsub("%-%-[^\n]*", ""); h:close()
				local chat = select(2, s:gsub("chat%.AddText%(", "")) + select(2, s:gsub(":ChatPrint%(", "")) + select(2, s:gsub("HUD_PRINTTALK", ""))
				local own = select(2, s:gsub("KH2Sora%.OwnLine%(", "")) + select(2, s:gsub("KH2Sora%.Say%(", ""))
				if chat > 0 then n = n + 1; check.eq(own >= chat, true, f .. ": " .. chat .. " chat lines, " .. own .. " with ours") end
			end
		end
		check.eq(found > 0, true, dir); looked = looked + found
	end
	check.eq(looked > 250, true, looked .. " looked at")
	check.eq(n >= 10, true, n .. " files")
end)
