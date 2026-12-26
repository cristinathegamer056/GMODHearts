-- Tests for core/live_policy.lua: allowlists of the live file (project decision, Task 11 fix round 1) and the capped
-- line splitter of the reader.
local check = require("lib.check")
local P = require("kh2sora.core.live_policy")

local function refused(ok, msg)
	check.eq(ok, nil)
	check.eq(type(msg), "string")
	check.eq(msg:sub(1, 8), "refused ")
end

-- ---- set ----
check.run("set: kh2sora_ ConVars and feature switches pass", function()
	check.eq(P.set_name("kh2sora_debug_pad"), "kh2sora_debug_pad")
	check.eq(P.set_name("feature.loco"), "kh2sora_feature_loco")
	check.eq(P.set_name("kh2sora_feature_x"), "kh2sora_feature_x")
end)

check.run("set: anything else is refused", function()
	refused(P.set_name("sv_cheats"))
	refused(P.set_name("rcon_password"))
	refused(P.set_name("KH2SORA_x"))
	refused(P.set_name("kh2sora_x;quit"))
	refused(P.set_name("feature.a;b"))
	refused(P.set_name("feature."))
	refused(P.set_name("kh2sora_"))
end)

check.run("set: value with ; or newline is refused", function()
	check.eq(P.set_value_ok("1"), true)
	check.eq(P.set_value_ok("hello world"), true)
	refused(P.set_value_ok("1;quit"))
	refused(P.set_value_ok("1\nquit"))
end)

-- ---- console ----
check.run("console: movement, kill and kh2sora_ commands pass", function()
	for _, c in ipairs({ "kill", "+forward", "-forward", "+back", "-back", "+moveleft", "-moveleft", "+moveright",
		"-moveright", "+jump", "-jump", "+duck", "-duck", "+attack", "-attack", "+attack2", "-attack2", "+walk", "-walk",
		"+use", "-use", "+reload", "-reload", "kh2sora_become 1", "kh2sora_become 0", "kh2sora_anything a b" }) do
		check.eq(P.console_ok(c), true, c)
	end
end)

check.run("console: everything else is refused", function()
	for _, c in ipairs({ "quit", "lua_run print(1)", "sv_cheats 1", "+speed", "kill;quit", "kill\nquit",
		"kh2sora_become 1;quit", "kh2sora_become 1\rquit", "kill 1", "+jump x", "+use x", "bind x kill", "",
		"kh2sora_become \"1\"", "Kill" }) do
		refused(P.console_ok(c))
	end
end)

-- ---- spawn ----
check.run("spawn: npc_* and prop_physics (model optional) pass", function()
	check.eq(P.spawn_ok("npc_combine_s"), true)
	check.eq(P.spawn_ok("npc_zombie"), true)
	check.eq(P.spawn_ok("prop_physics"), true)
	check.eq(P.spawn_ok("prop_physics", "models/props_junk/wood_crate001a.mdl"), true)
end)

check.run("spawn: other classes and bad models are refused", function()
	refused(P.spawn_ok("prop_dynamic"))
	refused(P.spawn_ok("point_servercommand"))
	refused(P.spawn_ok("lua_run"))
	refused(P.spawn_ok("npc_"))
	refused(P.spawn_ok("npc_zombie", "models/x.mdl"))
	refused(P.spawn_ok("prop_physics", "../../cfg/x.mdl"))
	refused(P.spawn_ok("prop_physics", "models/x.vmt"))
end)

-- ---- client set ----
check.run("client set: only kh2sora_ ConVars", function()
	check.eq(P.client_set_ok("kh2sora_debug_pad"), true)
	refused(P.client_set_ok("cl_mouseenable"))
	refused(P.client_set_ok("name"))
end)

-- ---- capped line splitter ----
check.run("split: whole lines taken, a partial tail waits", function()
	local lines, used, skip, errs = P.split("a\nb\r\nc", false)
	check.eq(#lines, 2); check.eq(lines[1], "a"); check.eq(lines[2], "b\r")
	check.eq(used, 5); check.eq(skip, false); check.eq(#errs, 0)
end)

check.run("split: nothing complete -> nothing used", function()
	local lines, used, skip = P.split("abc", false)
	check.eq(#lines, 0); check.eq(used, 0); check.eq(skip, false)
end)

check.run("split: a line over MAX_LINE is dropped with an ERROR", function()
	local long = string.rep("x", P.MAX_LINE + 1)
	local lines, used, skip, errs = P.split(long .. "\necho ok\n", false)
	check.eq(#lines, 1); check.eq(lines[1], "echo ok"); check.eq(used, #long + 9); check.eq(skip, false)
	check.eq(#errs, 1); check.eq(errs[1]:sub(1, 6), "ERROR ")
end)

check.run("split: an unterminated tail over MAX_LINE is dropped and the rest of that line skipped", function()
	local long = string.rep("x", P.MAX_LINE + 1)
	local lines, used, skip, errs = P.split(long, false)
	check.eq(#lines, 0); check.eq(used, #long); check.eq(skip, true); check.eq(#errs, 1)
	-- next chunk: the rest of the long line, then a good line
	lines, used, skip, errs = P.split("yyyy\necho ok\n", true)
	check.eq(#lines, 1); check.eq(lines[1], "echo ok"); check.eq(used, 13); check.eq(skip, false); check.eq(#errs, 0)
	-- still no newline while skipping: everything used, still skipping
	lines, used, skip = P.split("zzzz", true)
	check.eq(#lines, 0); check.eq(used, 4); check.eq(skip, true)
end)

check.run("split: a tail at exactly MAX_LINE waits", function()
	local lines, used, skip, errs = P.split(string.rep("x", P.MAX_LINE), false)
	check.eq(#lines, 0); check.eq(used, 0); check.eq(skip, false); check.eq(#errs, 0)
end)

check.run("caps: 64 KB per tick, 4 KB per line", function()
	check.eq(P.MAX_READ, 65536)
	check.eq(P.MAX_LINE, 4096)
end)

-- drive task 7 (decision 9, R10: a pin, it passes on main too): the dev-only Drive commands reach the console through
-- the kh2sora_ rule; a chained command is refused
check.run("dbg_drive_allowed", function()
	check.eq(P.console_ok("kh2sora_dbg_drive_fill 900"), true)
	check.eq(P.console_ok("kh2sora_dbg_drive_fill full human2"), true)
	check.eq(P.console_ok("kh2sora_dbg_form_left 120"), true)
	check.eq(P.console_ok("kh2sora_dbg_drive_as human2 valor"), true)
	check.eq(P.console_ok("kh2sora_dbg_drive_as host revert"), true)
	refused(P.console_ok("kh2sora_dbg_drive_fill 9;kill"))
	refused(P.console_ok("kh2sora_dbg_drive_as human2 \"valor\""))
end)

-- magic task 1 (a pin: passes on main too): the dev-only MP command
check.run("dbg_mp_allowed", function()
	check.eq(P.console_ok("kh2sora_dbg_mp 30"), true)
	check.eq(P.console_ok("kh2sora_dbg_mp full human2"), true)
	check.eq(P.console_ok("kh2sora_dbg_mp charge host"), true)
	refused(P.console_ok("kh2sora_dbg_mp 30;kill"))
end)

check.run("dbg_cast_allowed", function()
	check.eq(P.console_ok("kh2sora_dbg_cast_as human2 3"), true)
	check.eq(P.console_ok("kh2sora_dbg_castkey_as human2 3"), true)
	check.eq(P.console_ok("kh2sora_cast 1"), true)
	check.eq(P.console_ok("kh2sora_menu_shortcuts fire none cure thunder"), true)
	check.eq(P.console_ok("kh2sora_dbg_spell_list"), true)
	check.eq(P.console_ok("kh2sora_set_magic_level 2"), true)
	check.eq(P.console_ok("kh2sora_set_curaga_full 0"), true)
	refused(P.console_ok("kh2sora_dbg_cast_as human2 3;kill"))
end)

-- master task 1: the per-form commands pass by the kh2sora_ rule; a chained one is refused
check.run("form_cmds_allowed", function()
	check.eq(P.console_ok("kh2sora_dbg_drive_as human2 master"), true)
	check.eq(P.console_ok("kh2sora_dbg_sethp npc_citizen 5000"), true) -- master task 8
	refused(P.console_ok("kh2sora_dbg_sethp npc_citizen 5000;kill"))
	check.eq(P.console_ok("kh2sora_set_form_level master 7"), true)
	check.eq(P.console_ok("kh2sora_menu_form_keyblade master 10"), true)
	refused(P.console_ok("kh2sora_set_form_level master 7;kill"))
	check.eq(P.console_ok("kh2sora_dbg_drive_as human2 final"), true) -- final task 9
	check.eq(P.console_ok("kh2sora_set_form_level final 7"), true)
	check.eq(P.console_ok("kh2sora_menu_form_keyblade final 30"), true)
	refused(P.console_ok("kh2sora_set_form_level final 7;kill"))
	check.eq(P.console_ok("kh2sora_dbg_drive_as human2 wisdom"), true) -- wisdom task 8
	check.eq(P.console_ok("kh2sora_set_form_level wisdom 7"), true)
	check.eq(P.console_ok("kh2sora_dbg_shot_info"), true)
	refused(P.console_ok("kh2sora_dbg_shot_info;kill"))
end)

check.run("hud_mp.live, hud_own.live, menustyle*.live, master_merge.live, abilities_b, abilities_b_mp, lockloss_mp.live: every line parses, is allowed and names a command that exists", function()
	if not io.open("docs/RESUME.md") then return end -- the live files are only in the private repo
	local LiveCmd = require("kh2sora.core.live_cmd")
	local src = ""
	for _, f in ipairs({ "sh_debug", "sh_gen", "cl_menu", "cl_setmenu", "sv_hostset" }) do
		local h = io.open("addon/kh2sora/lua/kh2sora/" .. f .. ".lua", "rb")
		if h then src = src .. h:read("*a"); h:close() end
	end
	local n = 0
	local lines = {}
	for _, f in ipairs({ "hud_mp", "hud_own", "menustyle", "menustyle_missing", "menustyle_mp", "master_merge", "lockloss_mp", "savehold_push", "savehold_blow", "savehold_catch",
		"savehold_physgun", "savehold_propfloor", "savehold_change", "savehold_change2", "settings_page", "settings_screen", "settings_mp", "fbsliders", "hpmax", "music_boss", "music_songs", "hostsave_1", "hostsave_1b", "hostsave_2", "nomotion_lack", "nomotion_full",
		"nomotion_own2", "nomotion_own3", "type1guard_mp", "iframehit_mp", "abilities_b", "abilities_b_mp", "abilities_c", "abilities_c_mp", "abilities_c_screen", "magic2_mp", "press_mp" }) do
		for l in io.lines("tests/live/" .. f .. ".live") do lines[#lines + 1] = l end
	end
	for _, l in ipairs(lines) do
		local c, err = LiveCmd.parse_line(l)
		if err then error(l .. ": " .. err) end
		if c and c.verb == "console" then
			n = n + 1
			local ok, why = P.console_ok(c.text)
			if not ok then error(why) end
			local name = c.text:match("^(kh2sora_dbg_[%w_]+)")
			if name and not src:find('concommand.Add("' .. name .. '"', 1, true) then error("no such command: " .. name) end
		end
	end
	check.eq(n > 50, true, "commands read")
end)

-- limit task 9: the dev-only Limit commands (they still need kh2sora_debug_tools 1)
check.run("dbg_limit_allowed", function()
	for _, c in ipairs({ "sonic_rave", "ars_arcanum", "strike_raid", "ragnarok" }) do
		check.eq(P.console_ok("kh2sora_dbg_limit_as human2 " .. c), true)
	end
	check.eq(P.console_ok("kh2sora_dbg_react_as host"), true)
	refused(P.console_ok("kh2sora_dbg_react_as host;kill"))
end)

-- magic2.live's first run: the antlion guard killed Sora in G3, sethp_as was refused (kh2sora_test_duel 0), so every later case ran with a dead player
check.run("magic2*.live: a case starts with a living Sora and no NPC of the case before", function()
	local have = io.open("tests/live/magic2.live") -- the public copy has no live files
	if not have then return end
	have:close()
	for _, f in ipairs({ "magic2", "magic2_off", "magic2_mp" }) do
		local duel, alive, clear, cases = false, false, false, 0
		for l in io.lines("tests/live/" .. f .. ".live") do
			l = l:gsub("\r$", "")
			if l == "set kh2sora_test_duel 1" then duel = true end
			if l:match("^console kh2sora_dbg_sethp_as ") then
				if not duel then error(f .. ": sethp_as is refused without kh2sora_test_duel 1") end
				alive = true
			end
			if l == "console kh2sora_dbg_npc_clear" then clear = true end
			if f == "magic2" and l == "console kh2sora_dbg_tp 300 -600 -140 90" then
				cases = cases + 1
				if not (alive and clear) then error("magic2: case " .. cases .. " starts without sethp_as / npc_clear") end
				alive, clear = false, false
			end
		end
		check.eq(f ~= "magic2" or cases > 15, true, "cases read")
	end
	local h = io.open("addon/kh2sora/lua/kh2sora/sh_debug.lua", "rb")
	local src = h:read("*a"); h:close()
	check.eq(src:find('concommand.Add("kh2sora_dbg_npc_clear"', 1, true) ~= nil, true, "the command exists")
end)

check.run("anti_cmds_allowed", function() -- anti task 5
	for _, l in ipairs({ "kh2sora_dbg_antipts 10", "kh2sora_dbg_antipts 10 human2", "kh2sora_dbg_antiforce 1", "kh2sora_dbg_sethp_as host 80" }) do
		check.eq(P.console_ok(l), true, l)
	end
	refused(P.console_ok("kh2sora_dbg_antipts 10;kill"))
	check.eq(P.set_name("feature.anti"), "kh2sora_feature_anti")
	local h = assert(io.open("addon/kh2sora/lua/kh2sora/sh_debug.lua", "rb")); local src = h:read("*a"); h:close()
	for _, n in ipairs({ "kh2sora_dbg_antipts", "kh2sora_dbg_antiforce" }) do
		check.eq(src:find('concommand.Add("' .. n .. '"', 1, true) ~= nil, true, n)
		check.eq(src:find('allowed(ply, "' .. n .. '")', 1, true) ~= nil, true, n .. " is for the debug tools only")
	end
end)

check.run("master_merge.live: no teleport ends a form before its attacks (kh2sora_dbg_tp resets him to base)", function()
	if not io.open("docs/RESUME.md") then return end -- the live files are only in the private repo
	local form, attacks, drives = nil, 0, 0
	local echo = "?"
	for l in io.lines("tests/live/master_merge.live") do
		l = l:gsub("\r$", "")
		echo = l:match("^echo (.+)") or echo
		local f = l:match("^console kh2sora_dbg_drive_as host (%w+)")
		if f then
			if form and attacks == 0 then error(echo .. ": " .. form .. " ends with no attack: " .. l) end
			form, attacks = f ~= "revert" and f or nil, 0
			if form then drives = drives + 1 end
		elseif l:match("^console kh2sora_dbg_tp ") then
			if form and attacks == 0 then error(echo .. ": the teleport ends " .. form .. " before its attacks: " .. l) end
			form = nil
		elseif l:match("^console kh2sora_dbg_form_left %d+ host") and not form then
			error(echo .. ": form_left outside a form")
		elseif l:match("^console kh2sora_dbg_cmd_as host attack 1") then
			attacks = attacks + 1
		end
		if l:match("^echo G7[ wp]") then drives = 0 end
		if l:match("^echo SHOT g7") and drives ~= 1 then error(echo .. ": Drives in this case = " .. drives) end
	end
end)
