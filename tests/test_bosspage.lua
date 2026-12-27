-- (Under the bosses stands the host's difficulty for all of them: tests/test_sv_boss_difficulty.lua.)
-- core/bosspage.lua and the settings menu's page "Boss battles" (core/setmenu.lua): one row per fight the server has, why none can be called
-- now, no call by accident, the list changing while it is open. (Data Axel plan Task 25.) The spawn menu's buttons: test_cl_menu_page.lua.
local check = require("lib.check")
local P, M, BossSpawn = require("kh2sora.core.bosspage"), require("kh2sora.core.setmenu"), require("kh2sora.core.bossspawn")
local cv, env, rows, st
local PAGE
for i, c in ipairs(M.CATS) do if c.key == "bosses" then PAGE = i end end
local function fresh(list)
	cv = { kh2sora_feature_bosses = "1" }
	env = { str = function(n) return cv[n] or "0" end, def = function() return "0" end, may_switch = true, may_set = true, sora = true, bosses = list or "" }
	rows, st = M.rows(), M.new()
	st.cat = PAGE
end
local function ev(e) return M.route(st, rows, env, e or {}) end
local function shown() local o = {}; for i, r in ipairs(M.list(st, rows, env)) do o[i] = r.label end return table.concat(o, " | ") end
local function cmd(out) return out.run and table.concat(out.run[1], " ") or nil end
local HARD = " | Boss difficulty"
local function twelve() local o = {}; for i = 1, 12 do o[i] = "b" .. i .. "=Boss " .. i end return table.concat(o, ";") end

check.run("the second page; every other page keeps its order", function()
	local o = {}
	for i, c in ipairs(M.CATS) do o[i] = c.key end
	check.eq(table.concat(o, " "), "sora bosses abil screen music play drive features"); check.eq(M.CATS[2].label, "Boss battles"); check.eq(M.CATS[2].host, nil)
end)

check.run("0, 1, 2 and 12 bosses: a row each, a new one needs no code; none = a plain line", function()
	fresh(); check.eq(shown(), ""); check.eq(M.empty(st, env), "No boss is in the server's build yet."); check.eq(next(ev({ confirm = true, down = true })), nil)
	fresh("roxas=Roxas"); check.eq(shown(), "Data Roxas" .. HARD, "kh2sora_feature_axel 0: the server's list has him alone")
	fresh("roxas=Roxas;axel=Axel"); check.eq(shown(), "Data Roxas | Data Axel" .. HARD)
	fresh("larxene=Larxene"); check.eq(shown(), "Data Larxene" .. HARD)
	fresh(twelve()); check.eq(#M.list(st, rows, env), 13)
	for i = 2, 12 do
		ev({ down = true })
		local list = M.list(st, rows, env); local it = M.items(st, list); local a, b = M.window(st, it)
		check.eq(st.cur, i); check.eq(it[a].i <= i and it[b].i >= i, true, "on the screen: " .. i); check.eq((b - a + 1) * M.H_ROW <= M.H_PAGE, true)
	end
	ev(); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn b12 data")
end)

check.run("Story only with the debug tools, and only for a boss who has that fight", function()
	fresh("roxas=Roxas;axel=Axel"); env.dev = true; check.eq(shown(), "Data Roxas | Story Roxas | Data Axel" .. HARD)
	ev(); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn roxas story")
	env.dev = false; check.eq(shown(), "Data Roxas | Data Axel" .. HARD)
end)

check.run("confirm: the menu closes and the spawn menu's own command goes out", function()
	fresh("roxas=Roxas;axel=Axel"); ev(); ev({ down = true }); local o = ev({ confirm = true })
	check.eq(o.close, true); check.eq(o.sound, "decide"); check.eq(#o.run, 1); check.eq(cmd(o), "kh2sora_boss_spawn axel data")
	check.eq(ev({ right = true }).run, nil, "to the side: nothing")
end)

check.run("each reason, in the server's order, before anything is pressed; nothing is sent then", function()
	fresh("roxas=Roxas")
	local function why() return M.why(M.list(st, rows, env)[1], env) end
	local function is(want, t)
		check.eq(why(), want, t); ev(); local o = ev({ confirm = true }); check.eq(o.run, nil, t); check.eq(o.close, nil, t); check.eq(o.sound, "error", t)
		check.eq(want:find("[;=_*@]"), nil, "KH2's letters have all of it")
	end
	check.eq(why(), nil)
	env.duel = true; is(BossSpawn.refuse_line("duel"), "in a duel")
	env.down = true; is(P.DOWN, "down")
	env.sora = false; is(P.NOBODY, "not Sora or Roxas")
	env.may_set = false -- (the ways out stand over it for a host and for a fighter: tests/test_boss_leave.lua)
	env.boss_fight = true; is(BossSpawn.refuse_line("fight"), "a fight is on")
	env.boss_who = "admins"; is(BossSpawn.refuse_line("admins"), "no admin")
	cv.kh2sora_feature_bosses = "0"; env.may_switch = false; is("The host has switched this off (Boss fights).", "off")
	env.bosses = ""; check.eq(M.empty(st, env), "The host has switched this off (Boss fights).", "off since the start: no list came")
	fresh("roxas=Roxas"); env.boss_who = "admins"; check.eq(why(), nil, "an admin"); env.boss_who, env.may_set = "all", false; check.eq(why(), nil, "everyone may")
end)

check.run("words: who fights, one fight per server, in KH2's letters", function()
	fresh("roxas=Roxas"); local r = M.list(st, rows, env)[1]
	for _, t in ipairs({ M.help(st, r, env), M.help(st, nil, env) }) do
		check.eq(t:find("Sora", 1, true) and t:find("Roxas", 1, true) and t:find("ring", 1, true) and t:find("One fight", 1, true) ~= nil, true, t); check.eq(t:find("[;=_*@]"), nil)
	end
	st.cat = 1; check.eq(M.help(st, nil, env):find("search", 1, true) ~= nil, true); check.eq(M.empty(st, env), "Nothing found. Try another word.")
end)

check.run("no call by accident: the press that opened the menu or turned the page has to be let go first", function()
	fresh("roxas=Roxas"); local o = ev({ confirm = true, hold = true }); check.eq(o.run, nil, "opened by that press"); check.eq(o.sound, "error", "and it can be heard")
	for _ = 1, 5 do check.eq(ev({ confirm = true, hold = true }).run, nil, "still held") end
	ev(); check.eq(cmd(ev({ confirm = true, hold = true })), "kh2sora_boss_spawn roxas data", "a press of its own")
	fresh("roxas=Roxas"); st.cat = 1; ev(); ev({ cat = PAGE, confirm = true }); check.eq(st.cat, PAGE); check.eq(ev({ confirm = true }).run, nil, "the press that turned the page")
	ev(); st.query = "data roxas"
	for i, r in ipairs(M.list(st, rows, env)) do if r.id == "boss_roxas_data" then st.cur = i end end
	check.eq(ev({ confirm = true, hold = true }).run, nil, "typed into the search"); ev(); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn roxas data", "found and called there")
end)

check.run("the list changes under the cursor: it stays on its boss; gone = the next press calls nobody else", function()
	fresh("roxas=Roxas;axel=Axel"); ev(); ev({ down = true }); env.bosses = "axel=Axel"; check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn axel data", "still Axel"); check.eq(st.cur, 1)
	fresh("roxas=Roxas;axel=Axel"); ev(); ev({ down = true }); env.bosses = "roxas=Roxas"; ev(); check.eq(st.cur, 1)
	local o = ev({ confirm = true }); check.eq(o.run, nil, "Axel was switched off as he pressed"); check.eq(o.sound, "error"); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn roxas data", "a second press means Roxas")
	fresh("roxas=Roxas;axel=Axel"); ev(); ev({ down = true }); env.bosses = "roxas=Roxas;xigbar=Xigbar"; ev(); check.eq(ev({ confirm = true }).run, nil, "another one in his place")
	-- the mouse: what was drawn under the pointer
	fresh("roxas=Roxas;axel=Axel"); ev(); env.bosses = "axel=Axel"; check.eq(cmd(ev({ hover = 2, hover_id = "boss_axel_data", confirm = true })), "kh2sora_boss_spawn axel data")
	fresh("roxas=Roxas;axel=Axel"); ev(); env.bosses = "axel=Axel"; check.eq(ev({ hover = 1, hover_id = "boss_roxas_data", confirm = true }).sound, "error", "Roxas was drawn there")
	-- only for a moment: later the press means the boss he sees
	for wait, want in pairs({ [0.5] = false, [1.5] = true }) do
		fresh("roxas=Roxas;axel=Axel"); ev({ now = 10 }); ev({ down = true, now = 11 }); env.bosses = "roxas=Roxas"; ev({ now = 12 }); ev({ now = 12 + wait })
		check.eq(cmd(ev({ confirm = true, now = 12 + wait })) ~= nil, want, wait .. " s later")
	end
	fresh("roxas=Roxas"); ev(); ev({ down = true }); env.boss_fight, env.boss_in = true, true; ev(); check.eq(M.list(st, rows, env)[st.cur].label, "Boss difficulty", "on the difficulty: it stays there as the ways out come")
	-- a fight begins and ends
	fresh("roxas=Roxas"); ev(); env.boss_fight = true; check.eq(ev({ confirm = true }).run, nil); env.boss_fight = nil; check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn roxas data")
	fresh("roxas=Roxas"); ev(); env.bosses = ""; ev(); env.bosses = "roxas=Roxas"; ev(); check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn roxas data", "back again")
end)

check.run("nothing to reset on this page; the search finds a boss", function()
	fresh("roxas=Roxas;axel=Axel"); check.eq(M.can_reset(st, env), false); local o = ev({ reset = true }); check.eq(o.sound, "error"); check.eq(st.armed, nil)
	st.cat = 1; check.eq(M.can_reset(st, env), true); st.query = "axel"; check.eq(M.can_reset(st, env), false)
	local hit; for _, r in ipairs(M.list(st, rows, env)) do hit = hit or r.label == "Data Axel" end; check.eq(hit, true)
end)

check.run("the line at the bottom warns of the bright, flashing light before Sephiroth is called; the others' line stays", function()
	fresh("roxas=Roxas;axel=Axel;sephiroth=Sephiroth")
	local help = {}; for _, r in ipairs(M.list(st, rows, env)) do help[r.id] = M.say(r.help, env) end
	check.eq(help.boss_roxas_data, P.HELP)
	check.eq((help.boss_axel_data or ""):find("Bright, flickering fire", 1, true) ~= nil, true, help.boss_axel_data)
	check.eq(help.boss_axel_data:find("appears where you are looking", 1, true) ~= nil, true)
	check.eq(#help.boss_axel_data <= #help.boss_sephiroth_story + 4, true, "both have to fit into the same line at the bottom")
	check.eq((help.boss_sephiroth_story or ""):find("Bright, flashing light", 1, true) ~= nil, true, help.boss_sephiroth_story)
	check.eq(help.boss_sephiroth_story:find("appears where you are looking", 1, true) ~= nil, true, "and how it goes")
end)

check.run("Sephiroth: one button, by his name alone, without the debug tools too", function()
	for _, dev in ipairs({ false, true }) do
		fresh("roxas=Roxas;sephiroth=Sephiroth"); env.dev = dev
		check.eq(shown(), (dev and "Data Roxas | Story Roxas | Sephiroth" or "Data Roxas | Sephiroth") .. HARD .. " | Song in Sephiroth's fight | Try your song | The folder for your songs")
		ev(); for _ = 1, dev and 2 or 1 do ev({ down = true }) end
		check.eq(cmd(ev({ confirm = true })), "kh2sora_boss_spawn sephiroth story")
	end
end)

check.run("a song of his own: below the fights and their difficulty, over the enemies, only with Sephiroth in the list, each player's own, grey with a reason", function()
	fresh("roxas=Roxas;axel=Axel"); check.eq(shown(), "Data Roxas | Data Axel" .. HARD)
	fresh("roxas=Roxas;sephiroth=Sephiroth"); local str, cv = env.str, { kh2sora_music = "-1", kh2sora_song_sephiroth = "", kh2sora_feature_music = "1" }
	env.str = function(n) return cv[n] or str(n) end
	env.songs = function() return { { "a.mp3" }, { "b.ogg" }, { "x\195\169.mp3", "rename it" } } end
	local r = {}; for _, x in ipairs(M.list(st, rows, env)) do r[x.id] = x end
	local s, t, f = r.song_sephiroth, r.song_test_sephiroth, r.song_folder
	check.eq(s.host or t.host or f.host, nil); check.eq(s.call or t.call or t.leaves, nil)
	check.eq(M.why(s, env), nil); check.eq(M.entry(s, "", env), "Kingdom Hearts II's own"); check.eq(cmd({ run = { s.args(env, "a.mp3") } }), "kh2sora_song_sephiroth a.mp3")
	check.eq(M.why(t, env), "Pick one of your own songs first."); cv.kh2sora_song_sephiroth = "a.mp3"; check.eq(M.why(t, env), nil); check.eq(M.say(t.button, env), "Play 15 seconds")
	env.song_test = function() return "sephiroth" end; check.eq(M.say(t.button, env), "Stop"); env.boss_in = true; check.eq(M.why(t, env), "Not during a boss fight."); check.eq(M.why(s, env), nil, "the song can be changed in the fight"); env.boss_in = nil
	cv.kh2sora_music = "0"; check.eq(M.why(s, env), "KH2 music is off (page Music and sound)."); check.eq(M.why(f, env), nil); cv.kh2sora_music = "-1"
	cv.kh2sora_feature_music = "0"; check.eq(type(M.why(s, env)), "string"); cv.kh2sora_feature_music = "1"
	ev(); for _ = 1, 3 do ev({ down = true }) end; ev({ confirm = true }); check.eq(st.drop.id, "song_sephiroth"); ev({ down = true }); check.eq(cmd(ev({ confirm = true })), "kh2sora_song_sephiroth b.ogg", "with a controller")
	st.query = "own song"; local n = 0; for _, x in ipairs(M.list(st, rows, env)) do if x.id:find("^song_") then n = n + 1 end end; check.eq(n, 3, "the search finds them")
	for _, x in ipairs({ s, t, f }) do check.eq(#M.say(x.help, env) <= 180, true, #x.help) end
end)
check.run("the warning about flashing light: short, with the boss's name, the same words the settings begin with", function()
	local P = require("kh2sora.core.bosspage")
	check.eq(P.warn("axel", "Data Axel"), "Data Axel: bright, flickering fire. If that can harm you, leave this fight out.")
	check.eq(P.warn("sephiroth", "Sephiroth"), "Sephiroth: bright, flashing light. If that can harm you, leave this fight out."); check.eq(P.warn("roxas", "Data Roxas"), nil)
	check.eq(P.help("axel"), "Bright, flickering fire: if that can harm you, leave this fight out. He appears where you are looking. Every Sora or Roxas inside the ring fights when it forms.")
	check.eq(P.help("roxas"), P.HELP)
end)
check.run("no words for players call every boss one of Organization XIII", function()
	local H = require("kh2sora.core.hostset"); check.eq(H.get("bosses").label, "Boss fights"); check.eq(H.get("bosses").switch, "kh2sora_feature_bosses")
	for _, r in ipairs(H.ROWS) do check.eq((r.label .. r.help):find("Organization", 1, true), nil, r.key) end
end)
