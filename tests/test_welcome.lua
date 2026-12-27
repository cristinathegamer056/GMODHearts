-- core/welcome.lua: the small welcome for new players: who gets it, when, what stands on its three cards, what a press does
local check = require("lib.check")
local W = require("kh2sora.core.welcome")
local SetMenu = require("kh2sora.core.setmenu")

local BINDS = { ["+attack"] = "MOUSE1", ["+attack2"] = "MOUSE2", ["+jump"] = "SPACE", ["+speed"] = "SHIFT", ["+menu"] = "q", invnext = "MWHEELDOWN" }
local function env(o) -- a new player at home, a whole build, a PS5 pad
	local e = { dev = "ps", pad = true, layout = "jp", who = "sora", bind = function(b) return BINDS[b] end, menu = true, attack = true, lock = true, guard = true, roll = true, magic = true,
		spell = "Fire", spell_at = 1, abil = true, items = true, blades = 24, roxas = true, costumes = true, music = true, drive = true, bosses = { "Data Roxas", "Data Axel" }, boss_may = true,
		town = "map", tram = true, npcs = true }
	for k, v in pairs(o or {}) do if v == "none" then e[k] = nil else e[k] = v end end
	return e
end
local function words(card) -- everything on a card
	local t = { card.title, card.sub or "", card.foot or "", card.note or "" }
	if card.pick then t[#t + 1] = card.pick.q; for _, o in ipairs(card.pick.options) do t[#t + 1] = o[2] end end
	for _, c in ipairs(card.cells or {}) do t[#t + 1] = c.title; t[#t + 1] = c.sub; t[#t + 1] = table.concat(c.keys, "+") end
	for _, c in ipairs(card.tiles or {}) do t[#t + 1] = c.title; t[#t + 1] = c.text end
	return table.concat(t, "\n")
end
local function all(e) local c = W.cards(e); return words(c[1]) .. "\n" .. words(c[2]) .. "\n" .. words(c[3]) end
local function has(t, s) return t:find(s, 1, true) ~= nil end
local function cell(card, title) for _, c in ipairs(card.cells) do if c.title:sub(1, #title) == title then return c, table.concat(c.keys, "+") end end end

check.run("who gets it: a new player once; nobody who was Sora before; one it was cut off for gets it again", function()
	check.eq(W.due(nil, false), true); check.eq(W.due(nil, true), false, "he knows the mod")
	check.eq(W.due("wait", true), true, "began it, map changed"); check.eq(W.due("1", false), false); check.eq(W.due("1", true), false); check.eq(W.due("rubbish", true), false)
	check.eq(W.due("nobuild", true), true, "he was a stand-in; now his build is there")
end)

check.run("when it may come by itself: only calm; every reason keeps it away", function()
	local function s(o) local t = { sora = true, alive = true, ground = true, still = true }; for k, v in pairs(o or {}) do t[k] = v end return t end
	check.eq(W.wait(s()), nil)
	for _, k in ipairs({ "vehicle", "boss", "server_boss", "duel", "invite", "hit", "enemy", "load", "menu", "engine", "board", "held" }) do check.eq(W.wait(s({ [k] = true })), k) end
	for k, why in pairs({ sora = "notsora", alive = "dead", ground = "air", still = "moves" }) do check.eq(W.wait(s({ [k] = false })), why) end
	local st = {}
	check.eq(W.calm(st, true, W.CALM - 0.1), false); check.eq(W.calm(st, true, 0.2), true); check.eq(W.calm(st, false, 1), false); check.eq(W.calm(st, true, 0.2), false, "from the beginning")
end)

check.run("what closes it while he reads: danger; opened by hand only what really needs him", function()
	local ok = { sora = true, alive = true, ground = true, still = true }
	local function s(k, v) local t = {}; for a, b in pairs(ok) do t[a] = b end t[k] = v; return t end
	check.eq(W.danger(ok, false), nil); check.eq(W.danger(ok, true), nil)
	for _, k in ipairs({ "vehicle", "boss", "duel", "invite", "hit", "enemy", "load", "menu" }) do check.eq(W.danger(s(k, true), false), k) end
	for _, k in ipairs({ "server_boss", "engine", "board", "held" }) do check.eq(W.danger(s(k, true), false), nil, k .. " is no danger to who reads already") end
	check.eq(W.danger(s("still", false), false), nil, "pushed a little"); check.eq(W.danger(s("alive", false), true), "dead"); check.eq(W.danger(s("sora", false), true), "notsora")
	for k, closes in pairs({ enemy = false, hit = true, boss = true, duel = true, invite = true, menu = true, load = true }) do check.eq(W.danger(s(k, true), true) ~= nil, closes, k .. " by hand") end
end)

check.run("cut off: it comes back where he was, a third time not any more", function()
	local n = {}
	check.eq(W.cut(n), true); check.eq(W.cut(n), true); check.eq(W.cut(n), false)
end)

check.run("card 1, PS5: KH2's six, the buttons of both schemes", function()
	local c = W.cards(env())[1]
	check.eq(c.title, "You are Sora now!"); check.eq(#c.cells, 6)
	for t, k in pairs({ Attack = "ps_circle", Jump = "ps_cross", Guard = "ps_square", ["Command menu"] = "dpad", ["Lock on"] = "R1", ["Magic at once"] = "L1+ps_triangle" }) do
		local _, keys = cell(c, t); check.eq(keys, k, t)
	end
	check.eq(cell(c, "Guard").sub, "while you run: Dodge Roll"); check.eq(cell(c, "Magic at once").sub, "Fire. Other buttons, other spells")
	check.eq(c.pick.on, "jp"); check.eq(c.pick.options[1][2], "Circle (Japanese)"); check.eq(c.pick.options[2][2], "Cross (American)")
	c = W.cards(env({ layout = "west" }))[1]
	check.eq(c.pick.on, "west"); local _, k = cell(c, "Attack"); check.eq(k, "ps_cross"); _, k = cell(c, "Jump"); check.eq(k, "ps_circle")
	check.eq(W.cards(env({ who = "roxas" }))[1].title, "You are Roxas now!")
end)

check.run("the words of the schemes are those of the settings row", function()
	for _, r in ipairs(SetMenu.rows()) do
		if r.id == "layout" then
			check.eq(r.label, "Control scheme")
			for i, o in ipairs(r.options({ str = function() return "" end })) do
				check.eq(o[1], W.cards(env())[1].pick.options[i][1]); check.eq(has(W.cards(env())[1].pick.options[i][2], o[2]:match("^%a+")), true, o[2])
			end
		end
	end
end)

check.run("Xbox, and a pad through Garry's Mod: L1 + View opens the settings, the abilities are in them", function()
	local c = W.cards(env({ dev = "xbox", layout = "west" }))
	for t, k in pairs({ Attack = "xb_a", Jump = "xb_b", Guard = "xb_x", ["Lock on"] = "RB", ["Magic at once"] = "LB+xb_y" }) do local _, keys = cell(c[1], t); check.eq(keys, k, t) end
	check.eq(c[1].pick.options[1][2], "B (Japanese)"); check.eq(c[1].pick.options[2][2], "A (American)")
	local _, k = cell(c[2], "Settings"); check.eq(k, "Menu"); _, k = cell(c[2], "Items"); check.eq(k, "View")
	c = W.cards(env({ dev = "xbox", layout = "west", engine = true }))
	local s, sk = cell(c[2], "Settings"); check.eq(sk, "LB+View"); check.eq(has(s.title, "hold LB, press View"), true)
	local a, ak = cell(c[2], "Abilities"); check.eq(ak, "LB+View"); check.eq(has(a.sub, SetMenu.cat_label("abil")), true); check.eq(has(all(env({ dev = "xbox", engine = true })), "Menu\n"), false)
	_, k = cell(c[2], "Items"); check.eq(k, "View")
end)

check.run("PS5, card 2: hold and press OPTIONS, Create", function()
	local c = W.cards(env())[2]
	local s, k = cell(c, "Settings"); check.eq(k, "OPTIONS"); check.eq(s.title, "Settings: hold it"); local a; a, k = cell(c, "Abilities"); check.eq(a.title, "Abilities: press it once"); check.eq(k, "OPTIONS")
	local i; i, k = cell(c, "Items and Keyblades"); check.eq(k, "Create"); check.eq(i.sub, "24 Keyblades, each with its own strength")
end)

check.run("keyboard: his own keys, no choice of a pad's buttons, the page in the spawn menu; the words are the page's", function()
	local c = W.cards(env({ dev = "kb", pad = false }))
	for t, k in pairs({ Attack = "mouse_l", Jump = "key:SPACE", Guard = "key:SHIFT", ["Command menu"] = "mouse_w", ["Lock on"] = "mouse_r", ["Settings and more"] = "key:Q" }) do local _, keys = cell(c[1], t); check.eq(keys, k, t) end
	check.eq(c[1].pick, nil); check.eq(has(c[1].sub, "Plug it in"), true); check.eq(cell(c[1], "Magic"), nil)
	check.eq(has(W.cards(env({ dev = "kb" }))[1].sub, "Plug it in"), false, "it is there already")
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/cl_menu.lua")); local menu = f:read("*a"); f:close()
	for _, w in ipairs({ "Open GMODHearts settings", "Choose your abilities", "Choose your items" }) do check.eq(has(menu, '"' .. w .. '"'), true, w); check.eq(has(words(c[2]), w), true, w) end
	for _, x in ipairs(c[2].cells) do check.eq(table.concat(x.keys), "key:Q") end
	BINDS.kh2sora_settings, BINDS.kh2sora_abilities, BINDS.kh2sora_items_menu, BINDS["+kh2sora_shortcut"], BINDS["+attack"] = "o", "j", "k", "v", "f"
	c = W.cards(env({ dev = "kb" }))
	local _, k = cell(c[2], "Settings"); check.eq(k, "key:O"); _, k = cell(c[2], "Abilities"); check.eq(k, "key:J"); _, k = cell(c[2], "Items"); check.eq(k, "key:K"); _, k = cell(c[1], "Magic at once"); check.eq(k, "key:V+key:1"); _, k = cell(c[1], "Attack"); check.eq(k, "key:F")
	BINDS.kh2sora_settings, BINDS.kh2sora_abilities, BINDS.kh2sora_items_menu, BINDS["+kh2sora_shortcut"], BINDS["+attack"] = nil, nil, nil, nil, "MOUSE1"
	local jump = BINDS["+jump"]; BINDS["+jump"] = nil; local j = cell(W.cards(env({ dev = "kb" }))[1], "Jump"); check.eq(#j.keys, 0); check.eq(has(j.sub, "no key yet"), true); BINDS["+jump"] = jump
end)

check.run("nothing that is switched off or not there is praised", function()
	local function without(o, ...) local t = all(env(o)); for _, w in ipairs({ ... }) do check.eq(has(t, w), false, w) end return t end
	without({ magic = false }, "Magic at once", "magic"); without({ lock = false }, "Lock on"); without({ attack = false }, "Attack"); without({ guard = false, roll = false }, "Guard", "Dodge Roll")
	local t = without({ guard = false }, "Guard"); check.eq(has(t, "Dodge Roll"), true); t = without({ roll = false }, "Dodge Roll"); check.eq(has(t, "Guard"), true)
	without({ menu = false }, "Command menu", "command menu"); without({ drive = false }, "Drive"); without({ bosses = {} }, "Boss", "boss"); without({ town = "none" }, "Twilight Town", "tram", "gm_twilight_town")
	without({ tram = false }, "tram"); without({ abil = false }, "Abilities"); without({ items = false }, "Items", "items"); without({ blades = "none" }, "Keyblades"); without({ blades = "none", items = false }, "Create", "Items")
	without({ roxas = false }, "Roxas now", "Sora or Roxas"); without({ costumes = false }, "costumes"); without({ music = false }, "music"); without({ spell = "none" }, "Magic at once")
	without({ dev = "kb", items = false, abil = false }, "Choose your items", "Choose your abilities")
	check.eq(has(all(env({ blades_locked = true })), "each with its own strength"), false, "the host's one for all")
end)

check.run("card 3: three things he can do now; the page's name is the menu's; others take an empty place", function()
	local c = W.cards(env())[3]
	check.eq(#c.tiles, 3); check.eq(c.tiles[1].title, "A Drive Form"); check.eq(c.tiles[2].title, "A boss"); check.eq(c.tiles[3].title, "Twilight Town")
	check.eq(has(c.tiles[2].text, "Data Roxas or Data Axel"), true); check.eq(has(c.tiles[2].text, SetMenu.cat_label("bosses")), true); check.eq(has(c.tiles[3].text, require("kh2sora.core.town").MAP), true); check.eq(has(c.tiles[3].text, "tram"), true)
	check.eq(has(c.foot, "page " .. SetMenu.cat_label("sora")), true); local row; for _, r in ipairs(SetMenu.rows()) do if r.id == "welcome" then row = r end end
	check.eq(row.cat, "sora"); check.eq(has(c.foot, '"' .. row.button .. '"'), true, row.button)
	check.eq(has(W.cards(env({ friends = true }))[3].tiles[2].text, "friends"), true); check.eq(has(c.tiles[2].text, "friends"), false, "alone")
	check.eq(has(W.cards(env({ boss_may = false }))[3].tiles[2].text, "An admin"), true); check.eq(has(W.cards(env({ boss_may = false }))[3].tiles[2].text, "Boss battles"), false)
	check.eq(has(W.cards(env({ town = "here" }))[3].tiles[3].text, "gm_twilight_town"), false, "he is in it"); check.eq(has(W.cards(env({ drive_full = true }))[3].tiles[1].text, "always full"), true)
	check.eq(has(W.cards(env({ menu = false }))[3].tiles[1].text, "D-pad Up"), true)
	check.eq(has(all(env({ menu = false, dev = "kb" })), "Drive"), false, "no key for it"); BINDS.kh2sora_drive_menu = "g"; check.eq(has(all(env({ menu = false, dev = "kb" })), "press G"), true); BINDS.kh2sora_drive_menu = nil
	c = W.cards(env({ town = "none", bosses = {}, board = true }))[3]; check.eq(#c.tiles, 3); check.eq(c.tiles[2].title, "The skateboard"); check.eq(c.tiles[3].title, "An enemy")
	c = W.cards(env({ town = "none", bosses = {}, drive = false }))[3]; check.eq(#c.tiles, 1); check.eq(c.tiles[1].title, "An enemy")
	c = W.cards(env({ town = "none", bosses = {}, npcs = false }))[3]; check.eq(#c.tiles, 1); check.eq(has(words(c), "Zombie"), false, "where he may not call any")
	c = W.cards(env({ town = "none", bosses = {}, drive = false, npcs = false }))[3]; check.eq(#c.tiles, 1, "never an empty card"); check.eq(c.tiles[1].title, "A combo")
	c = W.cards(env({ town = "none", bosses = {}, drive = false, npcs = false, attack = false }))[3]; check.eq(c.tiles[1].title, "A high jump")
end)

check.run("keys as Garry's Mod names them", function()
	for b, k in pairs({ MOUSE1 = "mouse_l", MOUSE2 = "mouse_r", MOUSE3 = "mouse_w", MWHEELUP = "mouse_w", MWHEELDOWN = "mouse_w", q = "key:Q", SPACE = "key:SPACE", F3 = "key:F3" }) do check.eq(W.key(b), k) end
	check.eq(W.key(nil), nil); check.eq(W.key(""), nil)
end)

check.run("KH2's own pictures: all from the PC's sheet, the few of the disc's; the rest is drawn by us", function()
	local B = { ps_circle = 70, ps_cross = 68, ps_square = 69, ps_triangle = 67, xb_a = 35, xb_b = 37, xb_x = 36, xb_y = 34 }
	local function both(k, pc, disc, dev) check.eq(W.cell(k, B, true, dev), pc, k .. " pc"); check.eq(W.cell(k, B, false, dev), disc, k .. " disc") end
	both("ps_circle", 70, 70); both("L1", 73, 73); both("RB", 30, 30); both("key:A", 111, 111); both("key:Q", 127, 127); both("key:SHIFT", 137, 137); both("key:SPACE", 145, 145)
	both("OPTIONS", 80, nil); both("View", 20, nil); both("Menu", 21, nil); both("mouse_l", 190, nil); both("dpad", 83, nil, "ps"); both("dpad", 61, nil, "xbox"); both("key:F3", 180, nil); both("key:1", 149, nil); both("key:0", 158, nil); both("key:ESCAPE", 146, nil); both("Create", nil, nil); both("key:KP_INS", nil, nil)
end)

check.run("presses: on, back, skip; left and right on the first card choose the scheme at once", function()
	local C, st = W.cards(env()), W.new()
	local o = W.route(st, C, { right = true }); check.eq(o.layout, "west"); check.eq(o.sound, "cursor"); check.eq(st.card, 1)
	C = W.cards(env({ layout = "west" })); o = W.route(st, C, { right = true }); check.eq(o.layout, nil, "nothing right of it"); o = W.route(st, C, { left = true }); check.eq(o.layout, "jp")
	o = W.route(st, W.cards(env()), { pick = "jp" }); check.eq(o.layout, nil, "it is that already"); o = W.route(st, W.cards(env()), { pick = "west" }); check.eq(o.layout, "west", "the mouse")
	o = W.route(st, C, { confirm = true }); check.eq(st.card, 2); check.eq(o.sound, "page"); check.eq(o.close, nil)
	W.route(st, C, { left = true }); check.eq(st.card, 1, "back"); W.route(st, C, { next = true }); W.route(st, C, { right = true }); check.eq(st.card, 3); o = W.route(st, C, { right = true }); check.eq(st.card, 3); check.eq(o.close, nil, "only the button ends it")
	W.route(st, C, { prev = true }); check.eq(st.card, 2); W.route(st, C, { next = true }); o = W.route(st, C, { confirm = true }); check.eq(o.close, "done"); check.eq(o.sound, "decide")
	for i = 1, 3 do st.card = i; o = W.route(st, C, { skip = true }); check.eq(o.close, "skip"); check.eq(o.sound, "cancel") end
	st.card = 1; o = W.route(st, W.cards(env({ dev = "kb" })), { right = true }); check.eq(st.card, 2, "no choice there: on"); check.eq(o.layout, nil)
	st.card = 2; o = W.route(st, C, { go = 1 }); check.eq(st.card, 1, "a dot clicked"); o = W.route(st, C, {}); check.eq(next(o), nil)
end)

check.run("skipping is held for half a second; a short press only shows the hint, for a while", function()
	local st = W.new()
	check.eq(W.SKIP, 0.5); check.eq(W.skip(st, false, 0.1), false); check.eq(st.skip, 0); check.eq(W.hinted(st), false)
	check.eq(W.skip(st, true, 0.2), false); check.near(st.skip, 0.4, 1e-6); check.eq(W.skip(st, true, 0.2), false); check.eq(W.skip(st, false, 0.1), false); check.eq(st.skip, 0, "let go: from the beginning"); check.eq(W.hinted(st), true)
	check.eq(W.skip(st, false, W.HINT), false); check.eq(W.hinted(st), false, "over")
	W.skip(st, true, 0.3); check.eq(W.skip(st, true, 0.21), true); check.eq(st.skip, 1)
	st = W.new(); W.skip(st, true, 5); check.eq(st.skip < 1, true, "one long frame is no holding"); st = W.new(); W.tap(st); check.eq(W.hinted(st), true, "pressed and let go between two frames")
end)

check.run("Heartless and Nobodies: one line on the third card, only while the server has them and he may call them; all else stays", function()
	local M = require("kh2sora.core.mobpage")
	for _, dev in ipairs({ "ps", "xbox", "kb" }) do
		local c = W.cards(env({ dev = dev, enemies = true })); check.eq(has(c[3].note, M.TITLE), true); check.eq(has(c[3].note, "page " .. SetMenu.cat_label("bosses")), true, "there for a controller too"); check.eq(#c[3].tiles, 3)
		check.eq(has(all(env({ dev = dev })), M.TITLE), false, "switched off")
	end
end)
