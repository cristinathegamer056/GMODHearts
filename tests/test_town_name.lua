-- A place's name on arriving in the Twilight Town map: core/townname.lua (KH2's words and times, when it comes and when not) and cl_townname.lua under small
-- GMod stubs. Made-up plates; the town (cl_townload.lua TownNow) is a stub here, tests/test_town_many.lua has the real one.
local check = require("lib.check")
local N = require("kh2sora.core.townname")
local Town = require("kh2sora.core.town")

-- a walk: o = { n, dark, within, off, hold, dead } for s seconds -> the names that were seen, and for how long the last one stood
local st
local function go(o, s)
	local seen, long, last = {}, 0, nil
	for _ = 1, math.floor(s * 60 + 0.5) do
		local r = N.step(st, o, 1 / 60)
		if r and r ~= last then seen[#seen + 1] = r.n; long = 0 end
		if r then long = long + 1 / 60 end
		last = r or last
	end
	return table.concat(seen, " "), long
end

check.run("every place of the town has KH2's name", function()
	for _, a in ipairs(Town.AREAS) do for _, key in ipairs(a.days) do check.eq(type(N.TEXT[key]), "string", key); check.eq(#N.TEXT[key] > 3, true, key) end end
	check.eq(N.TEXT.tt31, N.TEXT.tt38); check.eq(N.TEXT.tt12, "Sunset Hill")
end)

check.run("times: a plain text 2 s, there and gone; a plate later, softly in and out", function()
	check.eq(N.alpha(0), 1); check.eq(N.alpha(119.9), 1); check.eq(N.alpha(120), nil)
	local p = { times = { 50, 69, 139, 159 }, most = 0.8 }
	check.eq(N.alpha(0, p), 0); check.eq(N.alpha(49, p), 0); check.near(N.alpha(59.5, p), 0.4, 1e-6); check.near(N.alpha(100, p), 0.8, 1e-6); check.near(N.alpha(149, p), 0.4, 1e-6); check.eq(N.alpha(160, p), nil)
end)

check.run("a door with KH2's fade: once it gets light, once; the same place again: only from another one; the three stairs each", function()
	st = N.new()
	check.eq(go({ n = 1, dark = 1 }, 3), "", "joining, still dark"); check.eq(go({ n = 1, dark = 0.9 }, 5), "1"); check.eq(go({ n = 1, dark = 0 }, 60), "")
	check.eq(go({ n = 1, dark = 1 }, 1) .. go({ n = 1, dark = 0 }, 5), "", "dark and light again: another day of it, a respawn")
	check.eq(go({ n = 1, dark = 0.5 }, 0.2), ""); check.eq(go({ n = 2, dark = 1 }, 0.5), ""); check.eq(go({ n = 2, dark = 0.4 }, 5), "2")
	go({ n = 1, dark = 1 }, 0.5); check.eq(go({ n = 1, dark = 0.4 }, 5), "1", "back at once: KH2 says it at each door")
	for _, n in ipairs({ 25, 27, 29 }) do go({ n = n, dark = 1 }, 0.3); check.eq(go({ n = n, dark = 0 }, 3), tostring(n)) end
	go({ n = 3, dark = 1 }, 0.3); go({ n = 3, dark = 0 }, 1); check.eq(go({ n = 4, dark = 1 }, 0.3), "", "the old one goes in the dark")
end)

check.run("a passage: at its other end, not in the middle; to and fro: nothing; soon back: not again", function()
	st = N.new(); go({ n = 1, dark = 0 }, 5)
	check.eq(go({ n = 1, dark = 0, within = true }, 1) .. go({ n = 2, dark = 0, within = true }, 1), ""); check.eq(go({ n = 2, dark = 0 }, 5), "2")
	for _ = 1, 10 do check.eq(go({ n = 1, dark = 0, within = true }, 0.4) .. go({ n = 2, dark = 0, within = true }, 0.4), "") end
	check.eq(go({ n = 2, dark = 0 }, 3), "", "he came back out where he was")
	go({ n = 1, dark = 0, within = true }, 1); check.eq(go({ n = 1, dark = 0 }, 1), "1"); go({ n = 2, dark = 0, within = true }, 1); check.eq(go({ n = 2, dark = 0 }, 3), "2", "long enough ago")
	go({ n = 1, dark = 0, within = true }, 1); check.eq(go({ n = 1, dark = 0 }, 60), "", "back within some seconds: not again, nor later")
end)

check.run("another day of the Sandlot between two walks through a passage: soon back is still not again", function()
	st = N.new(); go({ n = 1, dark = 0 }, 5); go({ n = 2, dark = 0 }, 1); go({ n = 1, dark = 0, within = true }, 1); go({ n = 1, dark = 0 }, 1)
	go({ n = 1, dark = 1 }, 1); go({ n = 1, dark = 0 }, 1); go({ n = 2, dark = 0, within = true }, 1); check.eq(go({ n = 2, dark = 0 }, 5), "")
end)

check.run("fights, scenes, duels: none, nor afterwards; a menu: it waits; dead: when he lives again", function()
	st = N.new(); check.eq(go({ n = 1, dark = 0, off = true }, 3) .. go({ n = 1, dark = 0 }, 9), "")
	go({ n = 2, dark = 0 }, 0.5); go({ n = 2, dark = 0, off = true }, 0.1); check.eq(go({ n = 2, dark = 0 }, 5), "", "a fight begins: gone")
	go({ n = 3, dark = 0, hold = true }, 5); local s, long = go({ n = 3, dark = 0 }, 5); check.eq(s, "3"); check.near(long, 2, 0.05, "all of it")
	go({ n = 4, dark = 0, hold = true }, 15); check.eq(go({ n = 4, dark = 0 }, 5), "", "too late")
	check.eq(go({ n = 5, dark = 0, dead = true }, 5), ""); check.eq(go({ n = 5, dark = 0 }, 5), "5")
	check.eq(go({ dark = 0 }, 5), "", "no town"); check.eq(go({ n = 5, dark = 0 }, 5), "")
end)

-- ---- the glue
local hooks, drawn, me, S, reads, lines
local PAGES = { { mat = "kh2sora/town/plate_1", w = 512, h = 128 } }
local ART = require("kh2sora.core.townart")
local PLATE = { times = { 50, 69, 139, 159 }, most = 100 / 128, quads = { { 180, 154, 336, 230, 356, 0, 512, 76, true, 1 }, { 178, 152, 334, 228, 356, 0, 512, 76, false, 1 } } }
local function boot(o)
	S = { n = 14, dark = 0, within = false, cv = "1", hud = "1", w = 1920, h = 1080, font = true, plates = o and o.plates, disk = {}, writes = 0 }
	hooks, drawn, reads, lines = {}, {}, 0, {}
	me = { alive = true, Alive = function(s) return s.alive end, GetNW2Entity = function() return S.opp end }
	_G.CLIENT, _G.SERVER = true, false
	_G.hook = { Add = function(ev, id, fn) hooks[ev] = fn; check.eq(id, "kh2sora_townname") end, Remove = function(ev) hooks[ev] = nil end }
	_G.IsValid = function(e) return type(e) == "table" and not e.gone end
	_G.LocalPlayer = function() return me end
	_G.FrameTime = function() return S.dt or 1 / 60 end
	_G.ScrW, _G.ScrH = function() return S.w end, function() return S.h end
	_G.CreateClientConVar = function(n, d, save, info) check.eq(n .. d .. tostring(save) .. tostring(info), "kh2sora_town_names1truefalse"); return { GetInt = function() return tonumber(S.cv) end } end
	_G.GetConVar = function(n) check.eq(n, "cl_drawhud"); return { GetBool = function() return S.hud == "1" end } end
	_G.gui, _G.g_SpawnMenu = { IsGameUIVisible = function() return S.esc end }, { IsVisible = function() return S.q end }
	_G.file = { Read = function(p, where) check.eq(where, "GAME"); if S.gone then return nil end local f = assert(io.open("addon/kh2sora/" .. p, "rb")); local t = f:read("*a"); f:close(); return t end,
		Size = function(p, where) check.eq(where, "DATA"); return S.disk[p] and #S.disk[p] or -1 end, CreateDir = function(p) check.eq(p, "kh2sora/placenames") end,
		Write = function(p, t) S.disk[p] = S.full and t:sub(1, 100) or t; S.writes = S.writes + 1 end,
		Find = function(p, where) check.eq(p .. where, "kh2sora/placenames/*.pngDATA"); local l = {}; for n in pairs(S.disk) do l[#l + 1] = n:match("[^/]*$") end return l, {} end,
		Delete = function(p) S.disk[p] = nil end }
	_G.TEXT_ALIGN_CENTER = 1
	_G.Color = function(r, g, b, a) return { r, g, b, a } end
	_G.Material = function(n) return { n = n, IsError = function() return S.broken == true or S.broken == n end } end
	local mat, col
	_G.surface = { CreateFont = function() end, SetMaterial = function(m) mat = m.n end, SetDrawColor = function(...) col = { ... } end,
		DrawTexturedRectUV = function(x, y, w, h, u0, v0, u1, v1) drawn[#drawn + 1] = { "plate", mat, x, y, w, h, u0, v0, u1, v1, unpack(col) } end }
	_G.draw = { SimpleTextOutlined = function(t, _, x, y, c) drawn[#drawn + 1] = { "plain", t, x, y } end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = { Town = Town, Log = function(f, ...) lines[#lines + 1] = string.format(f, ...) end,
		TownNow = function() return S.n, S.dark, S.within end, TownArea = function(n) return Town.AREAS[n], S.key or Town.AREAS[n].days[1] end,
		TownPlain = function() return S.plain == true end, InBossFight = function() return S.boss == true end, DuelOpp = function() return S.opp end,
		GenLoad = { read = function(_, rel, q) reads = reads + 1; check.eq(rel, "kh2sora/gen/town_names.lua"); check.eq(q.mine and q.once, true); return S.plates and { v = S.v or 2, pages = PAGES, rows = S.plates } or nil end },
		HudLine = function(t, h, x, top, unit, shade) if not S.font then return false end drawn[#drawn + 1] = { "kh2", t, x, top, h * unit, shade }; return true end }
	for n, t in pairs(o and o.disk or {}) do S.disk["kh2sora/placenames/" .. n] = t end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_townname.lua"))()
	KH2Sora.TownNames(true)
end
local function frames(s) local n = 0; for _ = 1, math.floor(s * 60 + 0.5) do drawn = {}; hooks.HUDPaint(); if #drawn > 0 then n = n + 1; S.last = drawn end end return n end

check.run("our own drawings: every place has one, each part inside its page, KH2's times", function()
	for key in pairs(N.TEXT) do
		local r = ART.rows[key]; check.eq(r ~= nil, true, key); check.eq(table.concat(r.times, " "), "50 69 139 159")
		for _, q in ipairs(r.quads) do local p = ART.pages[q[10]]; check.eq(q[5] >= 0 and q[6] >= 0 and q[7] <= p.w and q[8] <= p.h and q[5] < q[7] and q[6] < q[8], true, key) end
	end
	for _, p in ipairs(ART.pages) do local f = assert(io.open("addon/kh2sora/" .. p.file, "rb")); check.eq(#f:read("*a"), p.size); f:close() end
end)

check.run("no town: no hook; the PC's build: KH2's letters, in the middle a little over it, 2 s, also for who is not Sora", function()
	boot(); KH2Sora.TownNames(false); check.eq(next(hooks), nil); KH2Sora.TownNames(true)
	for _, s in ipairs({ { 1920, 1080 }, { 1024, 768 }, { 1280, 1024 }, { 3440, 1440 } }) do
		boot(); S.w, S.h = s[1], s[2]; check.near(frames(5), 120, 1)
		local d = S.last[#S.last]; check.eq(d[1], "kh2"); check.eq(d[2], "Sunset Hill"); check.near(d[3], s[1] / 2, 1); check.eq(d[4] > s[2] * 0.35 and d[4] + d[5] < s[2] * 0.5, true, "over the middle: " .. d[4])
	end
	check.eq(#lines, 1); check.eq(lines[1], "TOWN name key=tt12 how=letters")
end)

check.run("the disc's build: its own plate, its shadow first; broken or none for this place: letters; an older build without KH2's letters: plain", function()
	boot({ plates = { tt12 = PLATE } }); check.near(frames(5), 109, 3); check.eq(reads, 1, "read once")
	check.eq(#S.last, 2); check.eq(S.last[1][1] .. S.last[1][11] .. S.last[2][11], "plate0255"); check.near(S.last[2][3] + S.last[2][5] / 2, 960, 1); check.near(S.last[2][7], 356 / 512, 1e-6)
	S.n = 11; S.dark = 1; frames(0.2); S.dark = 0; frames(1); check.eq(S.last[1][1] .. S.last[1][2], "kh2Tunnelway")
	boot({ plates = { tt12 = PLATE } }); S.broken = true; frames(1); check.eq(S.last[1][1], "kh2")
	boot({ plates = { tt12 = { quads = {} } } }); frames(1); check.eq(S.last[1][1], "kh2", "a broken row")
	boot({ plates = { tt12 = PLATE } }); S.v = 3; frames(1.2); check.eq(S.last[1][1], "kh2", "a table of another version")
	-- the three looks
	local function look(cv, o, how) boot(o); if how then how() end S.cv = cv; frames(1.2); return S.last[1][1] == "plate" and S.last[1][2]:match("[^/]*$") or S.last[1][1] end
	local used, parts = {}, 0; for _, q in ipairs(ART.rows.tt12.quads) do if not used[q[10]] then used[q[10]], parts = true, parts + 1 end end
	local all, JP = { plates = { tt12 = PLATE } }, ART.pages[ART.rows.tt12.quads[1][10]].sum .. ".png"
	check.eq(look("1", all), "plate_1", "KH2's own"); check.eq(look("3", all), "kh2", "the text"); check.eq(look("7", all), "kh2")
	check.eq(look("2", all), JP, "ours"); check.eq(S.writes, parts); check.eq(reads, 0, "KH2's are not even read"); frames(3); check.eq(S.writes, parts, "once")
	check.eq(look("2"), JP, "ours: also with a build from before, and with none")
	check.eq(look("2", all, function() S.disk["kh2sora/placenames/" .. JP] = ("x"):rep(9) end), JP); check.eq(S.writes, parts, "half a file from before: written anew")
	check.eq(look("2", all, function() S.gone = true end), "plate_1", "not in his addon: KH2's"); check.eq(look("2", nil, function() S.gone = true end), "kh2")
	check.eq(look("2", all, function() S.broken = "../data/kh2sora/placenames/" .. JP end), "plate_1")
	check.eq(look("2", all, function() S.full = true end), "plate_1", "a full disk, half a file: never shown"); check.eq(look("2", nil, function() S.full = true end), "kh2")
	-- pictures of an older version go, its own and what else lies there stay
	boot({ disk = { ["0123abcd.png"] = "old", [JP] = "x", ["my own.png"] = "his", ["123.png"] = "old" } }); S.cv = "2"; frames(1.2)
	local left = {}; for n in pairs(S.disk) do left[#left + 1] = n:match("[^/]*$") end; table.sort(left)
	check.eq(table.concat(left, " "):find("0123abcd.png", 1, true) or table.concat(left, " "):find(" 123.png", 1, true), nil); check.eq(left[#left], "my own.png"); check.eq(#left, parts + 1)
	boot(); S.font = false; frames(1); check.eq(S.last[1][1] .. S.last[1][2], "plainSunset Hill")
end)

check.run("when not: switch off, HUD off, plain floor, fight, arena, duel, dead; menus: afterwards; another day: no", function()
	local function none(what, set, unset) boot(); set(); check.eq(frames(3), 0, what); if unset then unset() end return frames(3) end
	check.eq(none("switch", function() S.cv = "0" end, function() S.cv = "1" end), 0, "switched on where he stands")
	none("cl_drawhud 0", function() S.hud = "0" end); none("plain", function() S.plain = true end)
	check.eq(none("boss", function() S.boss = true end, function() S.boss = false end), 0)
	none("arena", function() KH2Sora.ArenaDraw = function() end end); none("duel", function() S.opp = {} end)
	check.eq(none("dead", function() me.alive = false end, function() me.alive = true end) > 100, true)
	for _, k in ipairs({ "esc", "q" }) do check.eq(none(k, function() S[k] = true end, function() S[k] = nil end) > 100, true, k) end
	check.eq(none("the settings", function() KH2Sora.AbilMenuOpen = function() return true end end, function() KH2Sora.AbilMenuOpen = nil end) > 100, true)
	boot(); S.n = 1; frames(5); S.key = "tt05"; S.dark = 1; frames(0.5); S.dark = 0; check.eq(frames(5), 0, "another day of the Sandlot")
	boot(); me = nil; check.eq(frames(1), 0, "no player yet")
	boot(); S.n = nil; check.eq(frames(1), 0)
end)
