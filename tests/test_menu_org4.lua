-- Data Saix, Xaldin, Xigbar, Larxene, the gestures and Trinity Limit (released with 2.2.0). While a host has one at 0 no menu has a word of it but its own switch; with 1 it has all that Data Axel and
-- Sephiroth have: the host's switch, the warning about light over the button and in the line below, a tip how to beat what is theirs alone, one line in the first fight, the shared rows' words.
-- One not released yet (HostSet.ROWS `new`, its switch "0" in autorun/kh2sora_init.lua, always both: the last tests) has not even the switch.
local check = require("lib.check")
local M, HostSet, P = require("kh2sora.core.setmenu"), require("kh2sora.core.hostset"), require("kh2sora.core.bosspage")
local BOSSES = { "saix", "xaldin", "xigbar", "larxene" }
local NEW = { saix = "Saix", xaldin = "Xaldin", xigbar = "Xigbar", larxene = "Larxene", gestures = "Gesture", trinity = "Trinity" }
local OLD = "roxas=Roxas;axel=Axel;sephiroth=Sephiroth"
local function open(t) -- every other switch on; t = these too
	local cv, list = { kh2sora_boss_arena = "1" }, OLD
	for _, r in ipairs(HostSet.ROWS) do cv[r.switch] = "1" end
	for key, name in pairs(NEW) do cv["kh2sora_feature_" .. key] = t[key] and "1" or "0" end
	for _, b in ipairs(BOSSES) do if t[b] then list = list .. ";" .. b .. "=" .. NEW[b] end end -- (as sv_boss.lua publish)
	local env = { str = function(n) return cv[n] or "0" end, def = function() return "0" end, may_switch = true, may_set = true, sora = true, kb_on = true, blades = {}, looks = {}, sets = {}, field = {}, battle = {},
		models = {}, bosses = list }
	return env, M.rows(), cv
end
local function all(env, rows) -- every row a player can come to
	local out, st = {}, M.new()
	for i in ipairs(M.CATS) do st.cat = i; for _, r in ipairs(M.list(st, rows, env)) do out[#out + 1] = r end end
	return out
end
local function by(env, rows) local o = {}; for _, r in ipairs(all(env, rows)) do o[r.id] = r end return o end
local function words(r, env) return table.concat({ r.label, M.say(r.hint, env), M.say(r.button, env), M.say(r.help, env), r.head or "" }, " ") end

local function own(key, r) return not HostSet.get(key).new and r.id == "feature_" .. key end -- a released one's own switch: the host must find it to switch it on again

check.run("switched off: no page, no line and no search has a word of it, but its own switch once it is released", function()
	local env, rows = open({})
	local list = all(env, rows); check.eq(#list > 80, true, #list)
	for key, name in pairs(NEW) do
		for _, r in ipairs(list) do if not own(key, r) then check.eq(words(r, env):lower():find(name:lower(), 1, true), nil, key .. " in " .. r.id) end end
		local st = M.new(); st.query = name; for _, r in ipairs(M.list(st, rows, env)) do check.eq(own(key, r), true, "the search for " .. name .. " finds " .. r.id) end
		check.eq(by(env, rows)["feature_" .. key] ~= nil, HostSet.get(key).new == nil, "the switch of " .. name)
	end
end)

check.run("each alone switched on: its switch and its own rows are there, of the others still nothing", function()
	for key, name in pairs(NEW) do
		local env, rows = open({ [key] = true }); local r = by(env, rows)
		check.eq(r["feature_" .. key] ~= nil, true, key); check.eq(r["feature_" .. key] and r["feature_" .. key].get(env), 1)
		for other, word in pairs(NEW) do if other ~= key then
			for _, x in pairs(r) do check.eq(not own(other, x) and words(x, env):find(word, 1, true) or nil, nil, word .. " in " .. x.id .. " with " .. key) end
		end end
		local st = M.new(); st.query = name; check.eq(#M.list(st, rows, env) > 0, true, "the search for " .. name)
	end
	local env, rows = open({ gestures = true }); check.eq(by(env, rows).gesture ~= nil, true)
	env, rows = open({ xigbar = true }); check.eq(by(env, rows).bossscope ~= nil, true)
end)

check.run("the four bosses' switches: under Bosses after Sephiroth's, need the bosses', name the light; the host's press goes to the server", function()
	local env, rows = open({ saix = true, xaldin = true, xigbar = true, larxene = true })
	local at, n = {}, 0
	for _, r in ipairs(all(env, rows)) do n = n + 1; at[r.id] = n end
	for i, b in ipairs(BOSSES) do
		local h = HostSet.get(b)
		check.eq(h ~= nil, true, b); check.eq(h.switch, "kh2sora_feature_" .. b); check.eq(h.label, "Data " .. NEW[b]); check.eq(h.needs, "bosses")
		check.eq(h.help:find("flashing light", 1, true) ~= nil, true, h.help); check.eq(h.help:find(b == "larxene" and "call her" or "call him", 1, true) ~= nil, true, h.help)
		local r = by(env, rows)["feature_" .. b]; check.eq(r.head, "Bosses"); check.eq(table.concat(r.args(env, 0), " "), "kh2sora_menu_feature " .. b .. " 0")
		check.eq(at["feature_" .. b] > at[i == 1 and "feature_sephiroth" or "feature_" .. BOSSES[i - 1]], true, b)
	end
end)

check.run("the button's own line: the light first, then the tip, and all of it fits into the three lines at the bottom", function()
	local env, rows = open({ saix = true, xaldin = true, xigbar = true, larxene = true }); local r = by(env, rows)
	local want = { saix = { "Berserk", "Eclipse", "Magna Storm" }, xaldin = { "Learn", "Jump" }, xigbar = { "Guard", "Reflect", "combo" }, larxene = { "Merge", "combo" } }
	for _, b in ipairs(BOSSES) do
		local x = r["boss_" .. b .. "_data"]; check.eq(x and x.label, "Data " .. NEW[b])
		local h = M.say(x.help, env); check.eq(h:sub(1, 23), "Bright, flashing light:", h); check.eq(#h <= 235, true, b .. " " .. #h)
		check.eq(h:find("[;=_*@]"), nil, "KH2's letters have all of it")
		for _, w in ipairs(want[b]) do check.eq((P.tip(b) or ""):find(w, 1, true) ~= nil and h:find(w, 1, true) ~= nil, true, b .. ": " .. w) end
		check.eq(P.warn(b, x.label), x.label .. ": bright, flashing light. If that can harm you, leave this fight out.")
	end
end)

check.run("the shared rows speak of the four only while one of them is on, and still fit", function()
	local off, rows = open({}); local on = open({ saix = true, xaldin = true, xigbar = true, larxene = true }); local r = by(off, rows)
	for _, id in ipairs({ "fxbright", "bossarena", "boss_ring" }) do
		local a, b = M.say(r[id].help, off), M.say(r[id].help, on)
		check.eq(a ~= b, true, id); check.eq(#a <= 235 and #b <= 235, true, id .. " " .. #a .. " " .. #b)
	end
	check.eq(M.say(r.fxbright.help, off), "100 is as in Kingdom Hearts II. Lower it if bright maps, Data Axel's fire or Sephiroth's pillars and meteors blind you: they get softer, but they still flicker. Only on your own screen.")
	local two = open({ saix = true, larxene = true }); local t = M.say(r.boss_ring.help, two)
	check.eq(t:find("Data Saix and Data Larxene", 1, true) ~= nil, true, t); check.eq(t:find("Xaldin", 1, true), nil)
end)

check.run("not released = marked as new and off at the start; released = neither. Always both", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	for key in pairs(NEW) do
		local h = HostSet.get(key); check.eq(h ~= nil, true, key)
		check.eq(init:match('CreateConVar%("kh2sora_feature_' .. key .. '", "(%d)"'), h.new and "0" or "1", key)
	end
	for _, r in ipairs(HostSet.ROWS) do check.eq(r.new == nil or NEW[r.key] ~= nil, true, r.key .. ": name it in NEW") end
end)

check.run("the player's guide: a section for each, between marks as long as it is not released (a release with the switch at 0 leaves out what is between them), with its commands, buttons and the light", function()
	local f = assert(io.open("docs/PLAYER_GUIDE.md", "rb")); local g = f:read("*a"):gsub("\r", ""); f:close()
	local want = {
		saix = { "**Data Saix**", "**Berserk", "**Eclipse", "**Magna Storm", "Flashing lights" }, xaldin = { "**Data Xaldin**", "**Learn", "**Jump", "Flashing lights" },
		xigbar = { "**Data Xigbar**", "**Break", "**Warp Snipe**", "Flashing lights" }, larxene = { "**Data Larxene**", "**Merge**", "Flashing lights" },
		gestures = { "### Gestures" }, trinity = { "### Trinity Limit", "**Break**" } }
	for key, list in pairs(want) do
		local from, to = "<!-- NOT RELEASED kh2sora_feature_" .. key .. " -->\n", "<!-- END kh2sora_feature_" .. key .. " -->\n"
		local _, a = g:find(from, 1, true); local b = g:find(to, 1, true)
		check.eq(a ~= nil and b ~= nil, HostSet.get(key).new == true, key .. ": the marks")
		local part = a and b and g:sub(a + 1, b - 1) or g
		for _, w in ipairs(list) do check.eq(part:find(w, 1, true) ~= nil, true, key .. ": " .. w) end
		if a then check.eq(part:find("In testing", 1, true) ~= nil, true, key .. ": says so") end
		if key ~= "gestures" then for _, w in ipairs({ "Triangle", "Xbox", "keyboard" }) do check.eq(part:find(w, 1, true) ~= nil, true, key .. ": " .. w) end end
	end
end)
