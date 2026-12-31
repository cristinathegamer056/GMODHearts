-- The skateboard on the screen, its pure half: motions, the command menu, the hidden Keyblade, the settings.
-- Its glue: tests/test_cl_board.lua
local check = require("lib.check")
local Board, AnimPick = require("kh2sora.core.board"), require("kh2sora.core.animpick")
local CMenu, CMenuIn, Sheath = require("kh2sora.core.cmenu"), require("kh2sora.core.cmenuinput"), require("kh2sora.core.sheath")
local M, HostSet, GenLoad, NameTag = require("kh2sora.core.setmenu"), require("kh2sora.core.hostset"), require("kh2sora.core.genload"), require("kh2sora.core.nametag")

check.run("each riding motion plays under its own name, at its own frame: loops go round, the others hold their end", function()
	for m, r in pairs(Board.MOTION) do
		local p = AnimPick.pick({ mode = m, gfr = 5, frac = 0.5 })
		check.eq(p.base, m); check.near(p.frame, 5.5, 1e-9, m); check.near(p.cycle, 5.5 / r.frames, 1e-9, m)
		check.near(AnimPick.pick({ mode = m, gfr = r.frames + 1 }).frame, r.loop and r.loop + 1 or r.frames, 1e-9, m .. " past its end")
	end
end)

check.run("fades: KH2's own (Board.blend), by the name the models have", function()
	local function fade(a, b) return AnimPick.pick({ mode = b, gfr = 0, from = a }).seq end
	check.eq(fade("board_push", "board_roll"), "board_roll_b4"); check.eq(fade("board_roll", "board_leana"), "board_leana_b16"); check.eq(fade("board_jump", "board_fall"), "board_fall_b8")
	check.eq(fade("board_roll", "board_flip"), "board_flip"); check.eq(fade("run", "board_idle"), "board_idle")
	for _, a in ipairs(Board.MODES) do for _, b in ipairs(Board.MODES) do check.eq(AnimPick.pick({ mode = b, gfr = 0, from = a }).blend_gfr, Board.blend(a, b), a .. " " .. b) end end
end)

check.run("in battle, with empty hands, after a swing: still the riding motion, no stance switch on the way", function()
	local tr = AnimPick.new()
	AnimPick.track(tr, "run", 3, 0, nil, true, true, 1)
	check.eq(AnimPick.track(tr, "board_idle", 0, 0, nil, true, true, 2).base, "board_idle")
	check.eq(AnimPick.track(tr, "board_roll", 0, 0, nil, true, true, 3, nil, true).base, "board_roll")
	local off = AnimPick.track(tr, "idle", 0, 0, nil, false, true, 4)
	check.eq(off.base, "idle")
end)

check.run("a model without them (an old build) has a motion of its own for each", function()
	local old = { idle = true, run = true, jump = true, fall = true, land = true }
	for _, m in ipairs(Board.MODES) do check.eq(old[AnimPick.alias(m, function(n) return old[n] end)], true, m) end
	check.eq(AnimPick.alias("board_push", function() return true end), "board_push")
	check.eq(AnimPick.alias("board_jump", function(n) return old[n] end), "jump"); check.eq(AnimPick.alias("board_grab", function(n) return old[n] end), "fall")
end)

check.run("the command menu: KH2's three commands of where he is, no cursor, no page; the same tables each picture", function()
	local m, st = CMenu.new(), { form = 0, drive_on = true, drive_rows = { { id = "valor" } } }
	m.cur = 4; CMenu.confirm(m, st); check.eq(m.page, "drive")
	for at, want in pairs({ ground = "Heelflip Jump Get Off", air = "360° Spin Air Walk Method Grab", rail = "360° Spin Pop-Jump Handstand" }) do
		st.board = at
		local r, o, b = CMenu.rows(m, st), {}, {}
		check.eq(#r, 3); check.eq(m.page, "top")
		for i, x in ipairs(r) do o[i], b[i] = x.label, x.button; check.eq(x.state, 0); check.eq(x.icon, nil) end
		check.eq(table.concat(o, " "), want); check.eq(table.concat(b, " "), "attack jump square")
		check.eq(CMenu.rows(m, st) == r and CMenu.rows(m, st)[1] == r[1], true)
	end
	for _, ev in ipairs({ { confirm = true }, { attack_key = true }, { down = true }, { wheel = 1 }, { key_drive = true }, { jump_key = true }, { key_confirm = true } }) do
		local o = CMenuIn.route(m, st, ev)
		check.eq(o.action, nil); check.eq(o.sound, nil); check.eq(o.moved, 0); check.eq(o.attack, false); check.eq(o.jump_eaten, false)
	end
	st.board = nil
	check.eq(#CMenu.rows(m, st), 4, "off: his four again"); check.eq(CMenu.rows(m, st)[1].id, "attack")
end)

check.run("no Keyblade in his hands while he rides, whether put away or not", function()
	check.eq(Sheath.hidden(false, "board_roll", 0), true); check.eq(Sheath.hidden(true, "board_jump", 0), true); check.eq(Sheath.hidden(false, "run", 0), false)
	check.eq(Sheath.out("board_roll", false, false, 0), false, "it stays away afterwards if he had put it away")
end)

check.run("his name over his head goes up with a trick, not while he rolls", function()
	check.eq(NameTag.board("board_roll"), 0); check.eq(NameTag.board("run"), 0); check.eq(NameTag.board(nil), 0)
	for _, m in ipairs(Board.MODES) do local n = NameTag.board(m); check.eq(n >= 0 and n <= 30, true, m) end
	check.eq(NameTag.board("board_grab") > NameTag.board("board_jump"), true)
end)

check.run("gen/board.lua and gen/gestures.lua are each one of the tables a build can have", function()
	for _, k in ipairs({ "board", "gestures" }) do
		local n = 0
		for _, rel in ipairs(GenLoad.known_rels({})) do if rel == "kh2sora/gen/" .. k .. ".lua" then n = n + 1 end end
		check.eq(n, 1, k)
	end
end)

-- ---------------------------------------------------------------- the settings
local cv, env, rows
local function fresh(t)
	cv = { kh2sora_feature_board = "1", kh2sora_board_deck = "auto" }
	for k, v in pairs(t or {}) do cv[k] = v end
	env = { str = function(n) return cv[n] or "0" end, def = function(n) return n == "kh2sora_board_deck" and "auto" or "0" end, may_switch = true, may_set = true, sora = true, boards = {} }
	for _, d in ipairs(Board.DECKS) do env.boards[d[1]] = true end
	rows = M.rows()
end
local function row(id) for _, r in ipairs(rows) do if r.id == id then return r end end error("no row " .. id) end
local function line(t) return table.concat(t, " ") end

check.run("the page Sora has a heading Skateboard: on or off, and the deck with a picture", function()
	fresh()
	local on, deck = row("board"), row("board_deck")
	check.eq(on.head, "Skateboard"); check.eq(deck.head, "Skateboard"); check.eq(on.cat, "sora"); check.eq(on.kind, "button"); check.eq(deck.pic, "board")
	check.eq(M.say(on.button, env), "Get on"); check.eq(line(on.args(env)), "kh2sora_menu_board 1"); check.eq(M.why(on, env), nil); check.eq(on.leaves, true)
	env.board_on = true
	check.eq(M.say(on.button, env), "Put it away"); check.eq(line(on.args(env)), "kh2sora_menu_board 0")
end)

check.run("why not stands under the grey row: the host's switch, no build, the server's rule; he can always get off", function()
	fresh({ kh2sora_feature_board = "0" })
	check.eq(M.why(row("board"), env):find("Skateboard", 1, true) ~= nil, true); check.eq(M.why(row("board_deck"), env) ~= nil, true)
	fresh(); env.board_no = Board.WHY.form
	check.eq(M.why(row("board"), env), "No skateboard in a Drive Form."); check.eq(M.why(row("board_deck"), env), nil, "the deck can be chosen at any time")
	env.board_on = true; check.eq(M.why(row("board"), env), nil)
	fresh(); env.boards = nil
	check.eq(M.why(row("board"), env), "Not in your build. Run Setup again."); check.eq(M.why(row("board_deck"), env), "Not in your build. Run Setup again.")
end)

check.run("the deck: by his clothes until he chooses, then one of eight; grey what the build lacks; the reset goes back", function()
	fresh(); env.boards.ca = nil
	local r = row("board_deck")
	local o = r.options(env)
	check.eq(#o, 9); check.eq(o[1][1], "auto"); check.eq(o[1][2], "By your clothes"); check.eq(o[2][1], "sora")
	for _, e in ipairs(o) do check.eq(e.grey == true, e[1] == "ca", e[1]) end
	check.eq(r.get(env), "auto"); check.eq(line(r.args(env, "tr")), "kh2sora_board_deck tr")
	cv.kh2sora_board_deck = "WI"; check.eq(r.get(env), "wi"); cv.kh2sora_board_deck = "nonsense"; check.eq(r.get(env), "auto")
	cv.kh2sora_board_deck = "wi"
	local sent = {}
	for _, c in ipairs(M.reset(rows, "sora", env)) do sent[line(c)] = true end
	check.eq(sent["kh2sora_board_deck auto"], true); check.eq(sent["kh2sora_menu_board 0"], nil, "a reset takes nobody off")
end)

check.run("the host's switch", function()
	local r = HostSet.get("board")
	check.eq(r.switch, "kh2sora_feature_board"); check.eq(r.label, "Skateboard"); check.eq(r.needs, nil)
	fresh(); local x = row("feature_board"); check.eq(x.head, "Moving and guarding"); check.eq(line(x.args(env, 0)), "kh2sora_menu_feature board 0")
end)

check.run("plain words: what KH2's letters can write", function()
	fresh()
	for _, id in ipairs({ "board", "board_deck", "feature_board" }) do
		local t = row(id).label .. M.say(row(id).help, env) .. M.say(row(id).button, env)
		check.eq(t:find("[;=_*@]"), nil, t); check.eq(#M.say(row(id).help, env) <= 235, true, id)
	end
	for k, t in pairs(Board.WHY) do check.eq(t:find("[;=_*@]"), nil, k) end
end)
