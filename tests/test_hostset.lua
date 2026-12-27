-- The host's switches: core/hostset.lua (words, who may) and sv_hostset.lua (the server's check) under small GMod stubs.
local check = require("lib.check")
local HostSet = require("kh2sora.core.hostset")
local function on(...)
	local s = {}
	for _, n in ipairs({ ... }) do s[n] = true end
	return function(n) return s[n] == true end
end
local DRIVE, MASTER = "kh2sora_feature_drive", "kh2sora_feature_master"

check.run("every row: a ConVar kh2sora_init.lua makes as a replicated 0..1 switch, plain words, a known need", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	local keys, at = {}, {}
	for i, r in ipairs(HostSet.ROWS) do
		check.eq(keys[r.key], nil, "twice: " .. r.key); keys[r.key], at[r.key] = true, i
		local line = init:match('CreateConVar%("' .. r.switch .. '", "[01]", ([^\n]*)')
		check.eq(line ~= nil and line:find("^FCVAR_REPLICATED,") ~= nil and line:find(", 0, 1%)%s*$") ~= nil, true, r.switch)
		check.eq(#r.label > 0 and #r.label <= 40, true, r.key .. ": label fits the page")
		check.eq(r.help:find("%.$") ~= nil and not r.help:find("kh2sora_") and not r.help:find("HUD"), true, r.key .. ": plain sentence")
		check.eq(r.needs == nil or at[r.needs] ~= nil, true, r.key .. ": what it needs stands above it")
		check.eq(r.note == nil or r.note == HostSet.NOTE_MAP or r.note == HostSet.NOTE_SORA, true)
	end
end)
check.run("no switch that is not for players: own builds, debug, combat basics", function()
	for _, r in ipairs(HostSet.ROWS) do
		check.eq(r.switch:find("ownbuild") or r.switch:find("debug") or r.switch:find("_test"), nil, r.switch)
	end
end)
check.run("a feature that is off by default has a switch here, or is named here as none for a host; so has every form", function()
	local NONE = { kh2sora_feature_wephand = true, kh2sora_feature_guardclang = true,
		kh2sora_feature_pushpull = true, kh2sora_feature_shadowlag = true, -- details of weapons / sound, for tuning
		kh2sora_feature_townareas = true } -- (should it ever go off again) the town's other areas: no row, for they go with the map's own switch
	local have = {}
	for _, r in ipairs(HostSet.ROWS) do have[r.switch] = true end
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	for _, n in ipairs({ "kh2sora_feature_costumes", "kh2sora_feature_nametags" }) do check.eq(have[n], true, n .. ": on from the start, and the guide says the host can switch it") end
	for n in init:gmatch('CreateConVar%("(kh2sora_feature_[%w_]+)", "0"') do
		if n ~= "kh2sora_feature_ownbuild" and n ~= "kh2sora_feature_standin" then
			check.eq(have[n] == true or NONE[n] == true, true, n .. ": add a row to core/hostset.lua")
		end
	end
	for _, d in pairs(require("kh2sora.core.forms").DEFS) do check.eq(d.feature == nil or have[d.feature] == true, true, d.key) end
end)
check.run("the Twilight Town map: the host's switch, on from the start", function()
	local r, v = HostSet.parse("town", "1")
	check.eq(r and r.switch, "kh2sora_feature_town"); check.eq(v, 1); check.eq(r and r.label, "Twilight Town map"); check.eq(r and r.needs, nil)
	check.eq(r and r.note, nil, "it works at once (sv_town.lua)")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_feature_town", "(%d)"'), "1")
	check.eq(HostSet.decode("town 1\n").town, 1)
end)
check.run("who may: console, single player, host, superadmin; a plain admin and a guest not", function()
	for _, k in ipairs({ "console", "single", "host", "super" }) do check.eq(HostSet.allowed({ [k] = true }), true, k) end
	check.eq(HostSet.allowed({}), false); check.eq(HostSet.allowed({ admin = true }), false)
end)
check.run("the reason names the switch that is off, also the one it needs", function()
	check.eq(HostSet.why("master", on(DRIVE, MASTER)), nil)
	check.eq(HostSet.why("master", on(DRIVE)), "The host has switched this off (Master Form).")
	check.eq(HostSet.why("master", on(MASTER)), "The host has switched this off (Drive Forms).")
	check.eq(HostSet.why("drive", on(), true), '"Drive Forms" is off (Features on / off).')
	check.eq(HostSet.why("items", on("kh2sora_feature_items")), "The host has switched this off (Kingdom Hearts II's screen).", "items are used from the command menu")
	check.eq(HostSet.help(HostSet.get("master"), on()):find('Needs "Drive Forms" as well.', 1, true) ~= nil, true)
	check.eq(HostSet.help(HostSet.get("master"), on(DRIVE)), HostSet.get("master").help)
	check.eq(HostSet.by_switch(MASTER).key, "master"); check.eq(HostSet.by_switch("sv_cheats"), nil)
	check.eq(HostSet.help({ help = "A.", note = HostSet.NOTE_MAP }, on()), "A. Works from the next map on.")
end)

check.run("what is kept: the console, single player and the host of a game; a superadmin only on a dedicated server", function()
	for _, k in ipairs({ "console", "single", "host" }) do check.eq(HostSet.keeps({ [k] = true }), true, k) end
	check.eq(HostSet.keeps({ super = true }), false, "a guest of a listen server"); check.eq(HostSet.keeps({ super = true, dedicated = true }), true)
	check.eq(HostSet.keeps({ dedicated = true }), false); check.eq(HostSet.keeps({ admin = true, dedicated = true }), false)
end)
check.run("the saved text: round trip, the table's order; what is no row or no 0 / 1 is left out", function()
	check.eq(HostSet.encode({ pvp = 1, hud = 0, drive = 1 }), "hud 0\ndrive 1\npvp 1\n"); check.eq(HostSet.encode({}), "")
	local t = HostSet.decode("drive 1\r\nhud 0\ngone_feature 1\nsv_cheats 1\nmaster 7\nduel\nitems 1 1\n\n pvp 1\nweap")
	local n = 0; for _ in pairs(t) do n = n + 1 end
	check.eq(n, 2); check.eq(t.drive, 1); check.eq(t.hud, 0)
	check.eq(next(HostSet.decode(nil)), nil); check.eq(next(HostSet.decode(("x"):rep(9000) .. "\ndrive 1\n")), nil, "not our file: too long")
end)

check.run("Cure: Curaga heals fully and friends too, both on from the start; the host's, and kept", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	for _, n in ipairs({ "kh2sora_curaga_full", "kh2sora_feature_curefriends" }) do
		check.eq(init:match('CreateConVar%("' .. n .. '", "(%d)", FCVAR_REPLICATED,[^\n]* 0, 1%)'), "1", n)
	end
	check.eq(HostSet.value("kh2sora_curaga_full", 0), "0"); check.eq(HostSet.value("kh2sora_curaga_full", 2), nil)
	check.eq(HostSet.parse("curefriends", "0").switch, "kh2sora_feature_curefriends"); check.eq(HostSet.get("curefriends").needs, "magic")
end)
check.run("boss rows (plan 2 Task 7): the switch parses 0 / 1, the boss sliders keep their own ranges", function()
	local r, v = HostSet.parse("bosses", "1")
	check.eq(r and r.switch, "kh2sora_feature_bosses"); check.eq(v, 1)
	check.eq(select(2, HostSet.parse("bosses", "0")), 0); check.eq(HostSet.parse("bosses", "2"), nil)
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_feature_bosses", "(%d)"'), "1", "on from the start")
	for cvar, want in pairs({ kh2sora_boss_admins = { -1, 1, "-1" }, kh2sora_boss_level = { 1, 99, "49" }, kh2sora_sora_level = { 1, 99, "50" }, kh2sora_sora_level_data = { 1, 99, "99" }, kh2sora_power_boosts = { 0, 100, "0" },
		kh2sora_boss_ring = { 200, 3000, "500" }, kh2sora_boss_max = { 1, 8, "8" } }) do
		local s = HostSet.setting(cvar)
		check.eq(s ~= nil and s.lo == want[1] and s.hi == want[2], true, cvar)
		check.eq(HostSet.value(cvar, want[1]), tostring(want[1])); check.eq(HostSet.value(cvar, want[2]), tostring(want[2]))
		check.eq(HostSet.value(cvar, want[1] - 1), nil, cvar .. " below"); check.eq(HostSet.value(cvar, want[2] + 1), nil, cvar .. " above")
		local line = init:match('CreateConVar%("' .. cvar .. '", "([^"]+)", ([^\n]*)')
		check.eq(line, want[3], cvar .. ": made in kh2sora_init.lua with its default")
		check.eq(init:find('CreateConVar%("' .. cvar .. '", "[^"]+", [^\n]*FCVAR_REPLICATED[^\n]*, ' .. tostring(want[1]):gsub('%-', '%%-') .. ', ' .. want[2] .. '%)') ~= nil, true,
			cvar .. ": replicated, same limits")
	end
	check.eq(HostSet.value("kh2sora_boss_admins", "-1"), "-1"); check.eq(HostSet.value("kh2sora_boss_admins", "-0"), "0"); check.eq(HostSet.value("kh2sora_boss_admins", "--1"), nil)
	check.eq(HostSet.decode("kh2sora_boss_admins 0\n").kh2sora_boss_admins, "0", "everyone, chosen: kept, also on a dedicated server"); check.eq(HostSet.decode("kh2sora_boss_admins 1\n").kh2sora_boss_admins, "1")
	local t = HostSet.decode("bosses 1\nkh2sora_boss_level 60\nkh2sora_boss_max 9\n")
	check.eq(t.bosses, 1); check.eq(t.kh2sora_boss_level, "60"); check.eq(t.kh2sora_boss_max, nil, "9 > 8 is left out")
end)

local cmd, ran, logs, clock, single = nil, {}, {}, 0, false
local disk, cv, defaults, writes, dedicated = {}, {}, {}, 0, false
_G.file = { Exists = function(p, w) assert(w == "DATA"); return disk[p] ~= nil end, Read = function(p, w) assert(w == "DATA"); return disk[p] end,
	CreateDir = function() end, Write = function(p, t) disk[p] = t; writes = writes + 1 end, Delete = function(p) disk[p] = nil end }
local pend
_G.timer = { Create = function(n, _, reps, fn) assert(n == "kh2sora_hostsave" and reps == 1); pend = fn end, Remove = function() pend = nil end }
local down
_G.hook = { Add = function(ev, _, fn) if ev == "ShutDown" then down = fn end end }
_G.GetConVar = function(n) return { GetDefault = function() return defaults[n] or "0" end, GetString = function() return cv[n] or defaults[n] or "0" end,
	SetString = function(_, v) cv[n] = v end } end
_G.SERVER, _G.KH2Sora = true, { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local values
_G.concommand = { Add = function(n, fn) if n == "kh2sora_dbg_host_values" then values = fn else assert(n == "kh2sora_set_feature"); cmd = fn end end }
_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
_G.CurTime = function() return clock end
_G.IsValid = function(e) return e ~= nil end
_G.game = { SinglePlayer = function() return single end, IsDedicated = function() return dedicated end }
local function map() cv = {}; logs = {}; dofile("addon/kh2sora/lua/kh2sora/sv_hostset.lua") end -- GMod resets the ConVars at every map
map()
local function ply(t)
	return { IsListenServerHost = function() return t.host == true end, IsSuperAdmin = function() return t.super == true end,
		IsAdmin = function() return t.admin == true or t.super == true end, EntIndex = function() return 3 end }
end
local function run(p, ...) ran, logs = {}, {}; cmd(p, "kh2sora_set_feature", { ... }); return table.concat(ran, "|") end

check.run("server: host, superadmin and the console set a switch", function()
	check.eq(run(ply({ host = true }), "drive", "1"), "kh2sora_feature_drive 1"); check.eq(logs[1], "FEATURE drive 1 by=3")
	check.eq(run(ply({ super = true }), "hud", "0"), "kh2sora_feature_hud 0")
	check.eq(run(nil, "duel", "1"), "kh2sora_feature_duel 1"); check.eq(logs[1], "FEATURE duel 1 by=0")
	single = true; check.eq(run(ply({}), "pvp", "1"), "kh2sora_pvp 1"); single = false
end)
check.run("server: a guest's or a plain admin's own command changes nothing, and can not fill the log", function()
	for _, t in ipairs({ {}, { admin = true } }) do
		local p = ply(t)
		clock = clock + 10
		check.eq(run(p, "drive", "1"), ""); check.eq(logs[1], "FEATURE refused ply=3 (host or superadmin only)")
		check.eq(run(p, "drive", "1"), ""); check.eq(#logs, 0, "once a second")
	end
end)
check.run("server: nothing but the listed switches and 0 / 1, also for the host", function()
	local h = ply({ host = true })
	for _, a in ipairs({ { "ownbuild", "0" }, { "kh2sora_feature_drive", "1" }, { "sv_cheats", "1" }, { "drive", "2" }, { "drive", "1; quit" },
		{ "drive", " 1" }, { "drive" }, {}, { "DRIVE", "1" } }) do
		check.eq(run(h, a[1], a[2]), "", tostring(a[1]) .. " " .. tostring(a[2])); check.eq(logs[1], "ERROR usage: kh2sora_set_feature <key> 0|1")
	end
end)

local FILE, MARK = "kh2sora/host_features.txt", "kh2sora/test_copy.txt"
local HOST, CONSOLE = ply({ host = true, super = true }), nil
check.run("the host's choice is back at every map start; nothing saved = today's defaults, also when a default becomes 1", function()
	disk = {}; map(); check.eq(next(cv), nil, "nothing set"); check.eq(#logs, 0)
	defaults.kh2sora_feature_hud = "1"; map(); check.eq(next(cv), nil); defaults = {}
	run(HOST, "drive", "1"); check.eq(disk[FILE], "drive 1\n")
	for _ = 1, 2 do map(); check.eq(cv.kh2sora_feature_drive, "1"); check.eq(logs[1], "FEATURE saved choices back: drive 1") end
	run(HOST, "pvp", "1"); check.eq(disk[FILE], "drive 1\npvp 1\n")
end)
check.run("back to the default = no entry any more; a 0 against a default of 1 is kept", function()
	run(HOST, "drive", "0"); check.eq(disk[FILE], "pvp 1\n")
	run(HOST, "pvp", "0"); check.eq(disk[FILE], nil, "no empty file"); map(); check.eq(next(cv), nil)
	defaults.kh2sora_feature_hud = "1"
	run(HOST, "hud", "0"); check.eq(disk[FILE], "hud 0\n"); map(); check.eq(cv.kh2sora_feature_hud, "0")
	defaults = {}; disk = {}; map()
end)
check.run("whose choice is kept", function()
	run(ply({ super = true }), "drive", "1"); check.eq(ran[1], "kh2sora_feature_drive 1", "it counts"); check.eq(disk[FILE], nil, "a guest superadmin: this map only")
	dedicated = true; run(ply({ super = true }), "drive", "1"); check.eq(disk[FILE], "drive 1\n"); dedicated = false
	disk = {}; map(); run(CONSOLE, "drive", "1"); check.eq(disk[FILE], "drive 1\n")
	disk = {}; map(); run(ply({ admin = true }), "drive", "1"); run(ply({}), "drive", "1"); run(HOST, "sv_cheats", "1"); check.eq(disk[FILE], nil)
	cv.kh2sora_feature_drive = "1"; check.eq(disk[FILE], nil, "set by the console or a live file: not a choice of the page")
	run(HOST, "pvp", "1"); check.eq(disk[FILE], "pvp 1\n", "and it is not swept in later")
end)
check.run("a file that is damaged or from another version: what is known counts, the rest is ignored", function()
	disk = { [FILE] = "gone_feature 1\ndrive 1\nhud 5\n" }; map()
	local n = 0; for _ in pairs(cv) do n = n + 1 end
	check.eq(n, 1); check.eq(cv.kh2sora_feature_drive, "1")
end)
check.run("a test copy (marker file) neither restores nor saves", function()
	disk = { [FILE] = "drive 1\n", [MARK] = "" }; writes = 0; map()
	check.eq(next(cv), nil); check.eq(#logs, 0)
	check.eq(run(HOST, "pvp", "1"), "kh2sora_pvp 1", "the switch itself works"); check.eq(writes, 0); check.eq(disk[FILE], "drive 1\n", "left alone")
end)
check.run("the same choice twice writes once", function()
	disk = {}; map(); writes = 0; run(HOST, "drive", "1"); run(HOST, "drive", "1"); check.eq(writes, 1)
end)

local Forms = require("kh2sora.core.forms")
check.run("every level, number and Keyblade a host sets on the page has its limits here, the same as its server command's", function()
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/sh_player_class.lua", "rb")); local src = f:read("*a"); f:close()
	local n = 0
	for cvar, lo, hi in src:gmatch('setInt%("[%w_]+", "([%w_]+)", (%d+), (%d+)') do
		local r = HostSet.setting(cvar); n = n + 1
		check.eq(r ~= nil, true, cvar .. ": add it to HostSet.SETTINGS"); check.eq(r.lo, tonumber(lo), cvar); check.eq(r.hi, tonumber(hi), cvar)
	end
	check.eq(n >= 5, true)
	for _, d in pairs(Forms.DEFS) do
		if d.lvCvar then check.eq(HostSet.setting(d.lvCvar).hi, 7, d.lvCvar) end
		if d.kbCvar then check.eq(HostSet.setting(d.kbCvar).keyblade, true, d.kbCvar) end
	end
	for _, c in ipairs({ "kh2sora_my_keyblade", "kh2sora_cmd_style", "sv_cheats", "kh2sora_feature_drive" }) do check.eq(HostSet.setting(c), nil, c .. ": not a host's setting") end
	local init = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local it = init:read("*a"); init:close()
	for _, r in ipairs(HostSet.SETTINGS) do check.eq(it:find('CreateConVar("' .. r.cvar .. '"', 1, true) ~= nil, true, r.cvar) end
end)
check.run("the Sandlot's day is one of them: 0 or 1, replicated, normal at the start, kept as the others", function()
	local s = HostSet.setting("kh2sora_town_day")
	check.eq(s ~= nil and s.lo == 0 and s.hi == 1, true); check.eq(HostSet.value("kh2sora_town_day", 1), "1"); check.eq(HostSet.value("kh2sora_town_day", 2), nil)
	check.eq(HostSet.decode(HostSet.encode({ kh2sora_town_day = "1" })).kh2sora_town_day, "1")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:find('CreateConVar%("kh2sora_town_day", "0", FCVAR_REPLICATED, [^\n]*, 0, 1%)') ~= nil, true)
end)
check.run("the saved text holds both; every value is checked against its own limits", function()
	local t = { pvp = 1, kh2sora_roll_level = "0", kh2sora_keyblade = "r0" }
	check.eq(HostSet.encode(t), "pvp 1\nkh2sora_roll_level 0\nkh2sora_keyblade r0\n")
	local b = HostSet.decode(HostSet.encode(t)); check.eq(b.kh2sora_roll_level, "0"); check.eq(b.kh2sora_keyblade, "r0"); check.eq(b.pvp, 1)
	for _, l in ipairs({ "kh2sora_roll_level 5", "kh2sora_roll_level -1", "kh2sora_roll_level 1.5", "kh2sora_roll_level 0x2", "kh2sora_roll_level nan", "kh2sora_drive_max 2",
		"kh2sora_ap_max 1000", "kh2sora_valor_level 8", "kh2sora_keyblade zz", "kh2sora_valor_keyblade kb", "sv_cheats 1", "kh2sora_feature_drive 1", "kh2sora_ownbuild_off 0" }) do
		check.eq(next(HostSet.decode(l .. "\n")), nil, l)
	end
end)
local function late() if pend then local f = pend; pend = nil; f() end end
check.run("levels and Keyblades: kept by the same rule, written once after a drag, back at the next map", function()
	disk = {}; map(); writes = 0
	for v = 60, 100 do KH2Sora.HostKeep(HOST, "kh2sora_ap_max", v) end
	defaults.kh2sora_ap_max = "68"; KH2Sora.HostKeep(HOST, "kh2sora_keyblade", "r0"); check.eq(writes, 0); late(); check.eq(writes, 1)
	check.eq(disk[FILE], "kh2sora_keyblade r0\nkh2sora_ap_max 100\n")
	map(); check.eq(cv.kh2sora_ap_max, "100"); check.eq(cv.kh2sora_keyblade, "r0"); check.eq(logs[1], "FEATURE saved choices back: kh2sora_keyblade r0, kh2sora_ap_max 100")
	KH2Sora.HostKeep(HOST, "kh2sora_ap_max", 68); down(); check.eq(disk[FILE], "kh2sora_keyblade r0\n", "also when the map ends first; the default has no entry")
	KH2Sora.HostKeep(ply({ admin = true }), "kh2sora_keyblade", "10"); KH2Sora.HostKeep(ply({ super = true }), "kh2sora_keyblade", "10"); late()
	check.eq(disk[FILE], "kh2sora_keyblade r0\n", "a guest's change on somebody's own game")
	dedicated = true; KH2Sora.HostKeep(ply({ super = true }), "kh2sora_keyblade", "10"); late(); check.eq(disk[FILE], "kh2sora_keyblade 10\n"); dedicated = false
	KH2Sora.HostKeep(HOST, "sv_cheats", 1); KH2Sora.HostKeep(HOST, "kh2sora_ap_max", 5000); late(); check.eq(disk[FILE], "kh2sora_keyblade 10\n")
	defaults = {}
end)
check.run("the Kingdom Key as a form's second Keyblade comes back only while Keyblades is on (else he would hold none)", function()
	defaults.kh2sora_valor_keyblade = "30"
	disk = { [FILE] = "kh2sora_valor_keyblade 00\n" }; map(); check.eq(cv.kh2sora_valor_keyblade, nil)
	run(HOST, "pvp", "1"); check.eq(disk[FILE], "pvp 1\nkh2sora_valor_keyblade 00\n", "kept for later")
	disk = { [FILE] = "kh2sora_valor_keyblade 00\nkeyblades 1\n" }; map(); check.eq(cv.kh2sora_valor_keyblade, "00"); defaults = {}
end)
check.run("a test copy keeps no level either", function()
	disk = { [FILE] = "kh2sora_roll_level 1\n", [MARK] = "" }; writes = 0; map(); check.eq(next(cv), nil)
	KH2Sora.HostKeep(HOST, "kh2sora_roll_level", 2); late(); down(); check.eq(writes, 0)
end)
check.run("every host command tells HostKeep after its own check, and after a refusal nothing", function()
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/sh_player_class.lua", "rb")); local src = f:read("*a"):gsub("\r", ""); f:close()
	local a = src:find('concommand.Add("kh2sora_set_roll_level"', 1, true); local b = src:find("-- Respawn: sandbox's GM:PlayerSpawn", a, true)
	local cmds, kept = {}, {}
	_G.math.Clamp = function(v, lo, hi) return math.min(math.max(v, lo), hi) end
	_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
	local own = KH2Sora.HostKeep; KH2Sora.AskLog = function(_, ...) KH2Sora.Log(...) end; KH2Sora.HostKeep = function(_, c, v) kept[#kept + 1] = c .. " " .. v end; KH2Sora.KbOn = function() return true end
	assert(loadstring(src:sub(a, b - 1)))()
	local ARGS = { kh2sora_set_form_level = { "master", "3" }, kh2sora_set_form_keyblade = { "master", "20" } }
	local n = 0
	for c, fn in pairs(cmds) do
		local p = ply({ admin = true }); p.Nick = function() return "x" end
		local args = ARGS[c] or { c:find("keyblade$") and "20" or "1" }
		kept, ran = {}, {}; fn(p, c, args); check.eq(#kept, 1, c); check.eq(kept[1], ran[1], c .. ": what was set"); n = n + 1
		p = ply({}); p.Nick = function() return "x" end; kept, ran = {}, {}; fn(p, c, args); check.eq(#kept + #ran, 0, c .. " refused")
	end
	check.eq(n >= 9, true); KH2Sora.HostKeep = own
end)

check.run("the restore line says what the ConVars hold afterwards, not what was asked; the test tool prints them all", function()
	disk = { [FILE] = "drive 1\nkh2sora_roll_level 1\n" }
	local real = _G.GetConVar
	_G.GetConVar = function(n) local c = real(n); if n == "kh2sora_feature_drive" then c.SetString = function() end end; return c end -- one that does not take it
	map(); check.eq(logs[1], "ERROR FEATURE saved choice drive 1 not taken: 0"); check.eq(logs[2], "FEATURE saved choices back: kh2sora_roll_level 1")
	_G.GetConVar = real; map(); logs = {}
	values(CONSOLE); check.eq(logs[1]:find("ERROR", 1, true) ~= nil, true, "a test tool"); cv.kh2sora_debug_tools = "1"; logs = {}
	values(ply({})); check.eq(#logs, 0, "not for a guest"); values(HOST)
	check.eq(logs[1]:find("host values hud=0 drive=1 ", 1, true) ~= nil and logs[1]:find("kh2sora_roll_level=1", 1, true) ~= nil, true, logs[1])
end)

check.run("Heartless and Nobodies: on at the start, those in Twilight Town off, their switch needs the other; the four numbers have the limits and starts of their ConVars, and are kept", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(HostSet.get("enemies").switch, "kh2sora_feature_enemies"); check.eq(HostSet.get("town_enemies").switch, "kh2sora_town_enemies"); check.eq(HostSet.get("town_enemies").needs, "enemies")
	for n, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_town_enemies = "0" }) do check.eq(init:match('CreateConVar%("' .. n .. '", "(%d)", FCVAR_REPLICATED'), v, n) end
	for _, k in ipairs({ "enemies", "town_enemies" }) do check.eq(HostSet.get(k).help:find("being made"), nil, k) end
	check.eq(HostSet.why("town_enemies", on("kh2sora_town_enemies")), "The host has switched this off (Heartless and Nobodies).")
	for cvar, want in pairs({ kh2sora_enemy_level = { 1, 99, "1" }, kh2sora_enemy_difficulty = { 0, 3, "1" }, kh2sora_enemy_limit = { 1, 500, "50" }, kh2sora_enemy_admins = { -1, 1, "-1" } }) do
		local s = HostSet.setting(cvar)
		check.eq(s ~= nil and s.lo == want[1] and s.hi == want[2], true, cvar)
		local d, lo, hi = init:match('CreateConVar%("' .. cvar .. '", "([^"]+)", FCVAR_REPLICATED, "[^"]*", (%-?%d+), (%d+)%)')
		check.eq(d, want[3], cvar); check.eq(tonumber(lo), want[1], cvar); check.eq(tonumber(hi), want[2], cvar)
		check.eq(HostSet.decode(HostSet.encode({ [cvar] = tostring(want[2]) }))[cvar], tostring(want[2])); check.eq(next(HostSet.decode(cvar .. " " .. want[2] + 1 .. "\n")), nil)
	end
end)

check.run("the stance distance and the always full switch are kept like the other settings, the menu's limits are the rule's", function()
	local BS = require("kh2sora.core.bstance")
	local r = HostSet.setting("kh2sora_stance_range"); check.eq(r.lo, BS.RANGE_LO); check.eq(r.hi, BS.RANGE_HI)
	disk = {}; map(); defaults = { kh2sora_stance_range = "12" }
	KH2Sora.HostKeep(HOST, "kh2sora_stance_range", 30); KH2Sora.HostKeep(HOST, "kh2sora_drive_always", 1); late()
	map(); check.eq(cv.kh2sora_stance_range, "30"); check.eq(cv.kh2sora_drive_always, "1")
	KH2Sora.HostKeep(HOST, "kh2sora_stance_range", 12); KH2Sora.HostKeep(HOST, "kh2sora_drive_always", 0); late(); check.eq(disk[FILE], nil); defaults = {}
end)

check.run("Data Axel: a switch of his own under the bosses', on from the start", function()
	local r = HostSet.by_switch("kh2sora_feature_axel")
	check.eq(r and r.key, "axel"); check.eq(r.needs, "bosses")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_feature_axel", "(%d)", FCVAR_REPLICATED'), "1"); check.eq(r.help:find("being made"), nil)
	check.eq(HostSet.why("axel", on("kh2sora_feature_axel")), "The host has switched this off (Boss fights).")
end)
check.run("the world costumes and the names over players are on for everybody from the start (costumes plan Task 11)", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	for _, n in ipairs({ "costumes", "nametags", "formclothes" }) do
		local v, words = init:match('CreateConVar%("kh2sora_feature_' .. n .. '", "(%d)", FCVAR_REPLICATED, "([^"]*)"')
		check.eq(v, "1", n); check.eq(words:find("being made"), nil, words)
	end
end)
check.run("Anti Form in the Drive list: the host's switch lets it, each player's own setting starts off", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_feature_antipick", "(%d)", FCVAR_REPLICATED'), "1")
	check.eq(init:match('CreateClientConVar%("kh2sora_anti_pick", "(%d)", true, true'), "0", "saved, and the server hears it")
	local r = HostSet.by_switch("kh2sora_feature_antipick"); check.eq(r and r.key, "antipick"); check.eq(r.needs, "anti")
	check.eq(HostSet.why("antipick", on("kh2sora_feature_antipick", "kh2sora_feature_drive")), "The host has switched this off (Anti Form).")
end)

check.run("Sephiroth: a switch of his own under the bosses', on at the start", function()
	local r = HostSet.by_switch("kh2sora_feature_sephiroth")
	check.eq(r and r.key, "sephiroth"); check.eq(r.needs, "bosses")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_feature_sephiroth", "(%d)", FCVAR_REPLICATED'), "1"); check.eq(r.help:find("being made"), nil); check.eq(r.help:find("flashing", 1, true) ~= nil, true, "the light is named")
end)

check.run("Sephiroth visits who hides (the user's own idea, not KH2): a host's switch under his, off at the start", function()
	local r = HostSet.by_switch("kh2sora_boss_visit")
	check.eq(r and r.key, "bossvisit"); check.eq(r.needs, "sephiroth"); check.eq(r.help:find("Kingdom Hearts II", 1, true) ~= nil, true, "it says that KH2 has it not")
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:match('CreateConVar%("kh2sora_boss_visit", "(%d)", FCVAR_REPLICATED'), "0")
end)
