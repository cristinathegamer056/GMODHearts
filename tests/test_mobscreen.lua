-- Heartless and Nobodies on the settings screen (a controller's way to them): the page "Boss battles" has them under the bosses (core/setmenu.lua, core/mobpage.lua)
local check = require("lib.check")
local P, M = require("kh2sora.core.mobpage"), require("kh2sora.core.setmenu")
local cv, env, rows, st
local PAGE
for i, c in ipairs(M.CATS) do if c.key == "bosses" then PAGE = i end end
local function fresh(bosses, enemies)
	cv = { kh2sora_feature_bosses = "1", kh2sora_feature_enemies = "1" }
	env = { str = function(n) return cv[n] or "0" end, def = function() return "0" end, may_switch = true, may_set = true, sora = true, bosses = bosses or "", enemies = enemies or "" }
	rows, st = M.rows(), M.new()
	st.cat = PAGE
end
local TWO = "shadow=Shadow;dusk=Dusk"
local function ev(e) return M.route(st, rows, env, e or {}) end
local function list() return M.list(st, rows, env) end
local function shown() local o = {}; for i, r in ipairs(list()) do o[i] = (r.head and r.head .. ": " or "") .. r.label end return table.concat(o, " | ") end
local function cmd(out) return out.run and table.concat(out.run[1], " ") or nil end
local function go(label) for i, r in ipairs(list()) do if r.label == label then st.cur = i; ev() return r end end error("no row " .. label) end

check.run("under the bosses, by kind, and the way to send them away; without any the page is as it was", function()
	fresh("roxas=Roxas", TWO)
	check.eq(shown(), "Bosses: Data Roxas | Bosses: Boss difficulty | Heartless: Shadow | Nobodies: Dusk | Heartless and Nobodies: Remove all")
	fresh("roxas=Roxas"); check.eq(shown(), "Data Roxas | Boss difficulty")
	fresh("", TWO); check.eq(shown(), "Heartless: Shadow | Nobodies: Dusk | Heartless and Nobodies: Remove all")
	fresh(); check.eq(shown(), "")
	env.enemies = "shadow=Shadow"; check.eq(#list(), 2, "it follows while the page is open")
end)

check.run("a press of its own: the spawn menu's command, and the screen stays for the next one; none by accident", function()
	fresh("roxas=Roxas", TWO); go("Dusk")
	check.eq(cmd(ev({ hold = true })), nil)
	local o = ev({ confirm = true }); check.eq(cmd(o), "kh2sora_enemy dusk"); check.eq(o.close, nil); check.eq(o.sound, "decide")
	fresh("roxas=Roxas", TWO); go("Remove all"); check.eq(cmd(ev({ confirm = true })), "kh2sora_enemy_clear")
	local bad = M.new(); bad.cat = PAGE; st = bad; check.eq(cmd(ev({ confirm = true })), nil, "the press that opened the page")
end)

check.run("why not: only admins, down; whoever may not call them may still send his own away; a duel or a boss's fight is no reason", function()
	fresh("roxas=Roxas", TWO); env.enemy_who, env.may_set = "admins", false
	check.eq(M.why(go("Shadow"), env), P.refused("admins", false)); check.eq(ev({ confirm = true }).sound, "error"); check.eq(M.why(go("Remove all"), env), nil)
	env.may_set = true; check.eq(M.why(go("Shadow"), env), nil)
	env.down = true; check.eq(M.why(go("Shadow"), env), P.line("down")); env.down = nil
	env.duel, env.boss_fight, env.sora = true, true, false; check.eq(M.why(go("Shadow"), env), nil)
end)

check.run("the search finds them by name and by kind", function()
	fresh("roxas=Roxas", TWO)
	for q, want in pairs({ dusk = "Dusk", nobod = "Dusk", shadow = "Shadow" }) do
		st.query = q; local hit = false; for _, r in ipairs(list()) do hit = hit or r.label == want end; check.eq(hit, true, q)
	end
end)
