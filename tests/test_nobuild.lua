-- A missing, half or different GMODHearts build (core/nobuild.lua, sv_nobuild.lua, cl_buildtell.lua). project decision
-- 2026-12-15: a server without a build is unsupported and says so; a player is told about his own build. No KH2 data.
local check = require("lib.check")
local NoBuild = require("kh2sora.core.nobuild")
local DEFS = { { key = "valor" }, [4] = { key = "master", feature = "kh2sora_feature_master" } }
local DRIVE, MASTER = "kh2sora_feature_drive", "kh2sora_feature_master"
local MODEL = "models/kh2sora/sora_body.mdl"
local GEN = "kh2sora/gen/"
local BASE = { MODEL, GEN .. "blade.lua", GEN .. "combat.lua", GEN .. "rootmotion.lua" }
local function on(...) local s = {}; for _, n in ipairs({ ... }) do s[n] = true end; return function(n) return s[n] == true end end
local function has(list, f) return (" " .. table.concat(list, " ") .. " "):find(" " .. GEN .. f .. ".lua ", 1, true) ~= nil end
local function find(s, w) return s:find(w, 1, true) ~= nil end

check.run("needs: model and base tables; Drive's with Drive on; a form with its own switch only with both", function()
	check.eq(table.concat(NoBuild.needs(DEFS, on()), " "), table.concat(BASE, " "))
	check.eq(table.concat(NoBuild.needs(DEFS, on(MASTER)), " "), table.concat(BASE, " "), "Master without Drive")
	local d = NoBuild.needs(DEFS, on(DRIVE))
	for _, f in ipairs({ "forms", "valor_combat", "valor_blade", "kbreach" }) do check.eq(has(d, f), true, f) end
	check.eq(has(d, "master_combat"), false, "Master is off")
	d = NoBuild.needs(DEFS, on(DRIVE, MASTER))
	check.eq(has(d, "master_combat") and has(d, "master_blade"), true)
end)
check.run("Keyblades on: their rows, trails (the wall line) and reach count, each file once also with Drive on", function()
	local KB = "kh2sora_feature_keyblades"
	for _, is in ipairs({ on(KB), on(KB, DRIVE) }) do
		local n = NoBuild.needs(DEFS, is)
		for _, f in ipairs({ "keyblades", "kbtrail", "kbreach" }) do check.eq(has(n, f), true, f) end
		local seen = {}
		for _, f in ipairs(n) do check.eq(seen[f], nil, f .. " twice"); seen[f] = true end
	end
	check.eq(has(NoBuild.needs(DEFS, on(DRIVE)), "keyblades"), false)
	check.eq(has(NoBuild.needs(DEFS, on(KB)), "kbsounds"), false, "a sound table is each PC's own")
end)
check.run("magic on: the spells' table (the shared mover and the hits read it)", function()
	check.eq(has(NoBuild.needs(DEFS, on("kh2sora_feature_magic")), "magic"), true); check.eq(has(NoBuild.needs(DEFS, on(DRIVE)), "magic"), false)
end)
check.run("HUD on: gen/hud.lua is no part of a complete build (only the ability screen needs it); the server has a line of its own", function()
	local HUD, SW = GEN .. "hud.lua", "kh2sora_feature_hud"
	check.eq(has(NoBuild.needs(DEFS, on(SW)), "hud"), false)
	check.eq(table.concat(NoBuild.server_only(on(SW)), " "), HUD); check.eq(#NoBuild.server_only(on()), 0)
	for _, ded in ipairs({ true, false }) do
		local l = NoBuild.server_only_line(HUD, ded)
		check.eq(find(l, ded and "this server" or "this PC") and find(l, "ability screen") and find(l, "run Setup again") and not find(l, "PS2") and find(l, "hud.lua"), true, l)
		check.eq(find(l, "incomplete"), false, "not a broken build")
	end
end)
check.run("another feature adds one row: its tables count while it is on, and its switch is watched", function()
	local n = #NoBuild.FEATURES
	NoBuild.FEATURES[n + 1] = { switch = "kh2sora_feature_test", files = { "testtable" } }
	check.eq(has(NoBuild.needs(DEFS, on()), "testtable"), false)
	check.eq(has(NoBuild.needs(DEFS, on("kh2sora_feature_test")), "testtable"), true)
	check.eq(table.concat(NoBuild.switches(DEFS), " "), "kh2sora_feature_drive kh2sora_feature_hud kh2sora_feature_keyblades kh2sora_feature_magic kh2sora_feature_master kh2sora_feature_test")
	NoBuild.FEATURES[n + 1] = nil
end)
check.run("state: ok, none, half with the missing ones", function()
	check.eq(NoBuild.state(BASE, function() return true end), "ok")
	check.eq(NoBuild.state(BASE, function() return false end), "none")
	local s, miss = NoBuild.state(BASE, function(f) return f ~= GEN .. "combat.lua" end)
	check.eq(s, "half"); check.eq(table.concat(miss, " "), GEN .. "combat.lua")
end)
check.run("words: what is wrong and who must do what: dedicated server, own PC, a guest; nothing when the build is fine", function()
	for _, s in ipairs({ "none", "half" }) do
		local srv = table.concat(NoBuild.console(s, { GEN .. "combat.lua" }, true), "\n")
		check.eq(find(srv, "on this server") and find(srv, "Setup") and find(srv, "addons/kh2sora"), true, "both ways to fix it")
		local pc = table.concat(NoBuild.console(s, { GEN .. "combat.lua" }, false), "\n")
		check.eq(find(pc, "Run Setup on this PC") and not find(pc, "server"), true, pc)
		check.eq(find(srv, "combat.lua") and find(pc, "combat.lua"), s == "half", "names the files of a half build")
		check.eq(find(NoBuild.chat(s, "dedicated"), "owner must run Setup"), true)
		check.eq(find(NoBuild.chat(s, "host"), "Run Setup on this PC"), true)
		check.eq(find(NoBuild.chat(s, "guest"), "host must run Setup"), true)
		for _, w in ipairs({ "dedicated", "host", "guest" }) do check.eq(#NoBuild.chat(s, w) <= 127, true, w) end
		check.eq((srv .. pc):find("ERROR"), nil)
	end
	check.eq(#NoBuild.console("ok", {}, true), 0); check.eq(NoBuild.chat("ok", "host"), nil)
end)

-- ---- server glue: one Lua state per map; as in GMod an unsaved ConVar is its default again on every map (measured)
local cvars_, callbacks, boot = {}, {}, 1000
local realTime = os.time
local function start(opts)
	local log, chat = {}, {}
	callbacks = {}
	_G.CreateConVar = function(n, v, flags)
		if flags ~= _G.FCVAR_ARCHIVE then cvars_[n] = nil end
		cvars_[n] = cvars_[n] or { v = v }
		cvars_[n].GetString = function(s) return s.v end
		cvars_[n].SetString = function(s, x) s.v = x end
		return cvars_[n]
	end
	_G.GetConVar = function(n)
		local k = n == DRIVE and "drive" or n == "kh2sora_feature_hud" and "hud"
		return k and { GetBool = function() return opts[k] == true end } or nil
	end
	_G.cvars = { AddChangeCallback = function(n, f) callbacks[n] = f end }
	_G.FCVAR_NONE, _G.FCVAR_ARCHIVE = 0, 128
	_G.game = { IsDedicated = function() return opts.pc ~= true end }
	_G.SysTime = function() return opts.up or 1 end
	os.time = function() return boot + math.floor(opts.up or 1) end
	_G.IsValid = function(p) return type(p) == "table" end
	_G.file = { Exists = function(f) return f == MODEL and opts.model == true end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = { Say = function(p, l) p:ChatPrint(l) end, Log = function(f, ...) log[#log + 1] = string.format(f, ...) end,
		GenLoad = { read = function(_, rel) opts.reads = opts.reads or {}; opts.reads[rel] = (opts.reads[rel] or 0) + 1; return opts.tables and not (opts.lack or {})[rel] and {} or nil end } }
	dofile("addon/kh2sora/lua/kh2sora/sv_nobuild.lua")
	local function ply(bot, host)
		return { IsBot = function() return bot == true end, IsListenServerHost = function() return host == true end,
			ChatPrint = function(_, s) chat[#chat + 1] = s end }
	end
	return log, chat, ply, _G.KH2Sora.NoBuildTell
end
local function cfgDrive(opts) opts.drive = true; callbacks[DRIVE]() end -- server.cfg: kh2sora_feature_drive 1, on every map

check.run("no build: the console says it once per server start; each player who picks Sora reads it once per map", function()
	cvars_, boot = {}, boot + 1000
	local log, chat, ply, tell = start({})
	check.eq(#log, 2)
	local a, b = ply(), ply()
	tell(a); tell(a); tell(b); tell(ply(true))
	check.eq(#chat, 2, "once per player, not for a bot")
	log = start({ up = 300.6 })
	check.eq(#log, 0, "not again at the next map")
	boot = boot + 400
	check.eq(#(start({})), 2, "again when the server is started again")
end)
for name, o in pairs({ none = {}, half = { model = true, tables = true, lack = { [GEN .. "combat.lua"] = true, [GEN .. "forms.lua"] = true } } }) do
	check.run("Drive set in server.cfg, " .. name .. ": nothing new on the second and third map", function()
		cvars_, boot = {}, boot + 1000
		for m = 1, 3 do
			local opts = { up = m * 100, model = o.model, tables = o.tables, lack = o.lack }
			local log = start(opts)
			cfgDrive(opts)
			if m == 1 then check.eq(#log, name == "none" and 2 or 4, "half: the Drive table is news once") else check.eq(#log, 0, "map " .. m) end
		end
	end)
end
check.run("switching a feature reads only the new tables: each file once per map, there or not", function()
	cvars_, boot = {}, boot + 1000
	local opts = { model = true, tables = true, lack = { [GEN .. "combat.lua"] = true } }
	start(opts)
	for i = 1, 6 do opts.drive = i % 2 == 1; callbacks[DRIVE]() end
	local n = 0
	for rel, c in pairs(opts.reads) do check.eq(c, 1, rel); n = n + 1 end
	check.eq(opts.reads[GEN .. "forms.lua"], 1); check.eq(n > 5, true)
end)
check.run("server: only gen/hud.lua missing with the HUD on in server.cfg: one line per server start, nobody's chat", function()
	for _, case in ipairs({ { lines = 1 }, { lines = 3, combat = true } }) do -- combat.lua missing too: its two lines + this one
		cvars_, boot = {}, boot + 1000
		for m = 1, 3 do
			local opts = { up = m * 100, model = true, tables = true, lack = { [GEN .. "hud.lua"] = true, [GEN .. "combat.lua"] = case.combat } }
			local log, chat, ply, tell = start(opts)
			opts.hud = true; callbacks["kh2sora_feature_hud"]()
			tell(ply())
			check.eq(#log, m == 1 and case.lines or 0, "map " .. m); check.eq(#chat, case.combat and 1 or 0, "chat")
			if m == 1 then check.eq(find(log[#log], "ability screen"), true, log[#log]) end
		end
	end
	cvars_, boot = {}, boot + 1000
	local opts = {}; local log = start(opts); opts.hud = true; callbacks["kh2sora_feature_hud"]()
	check.eq(#log, 2, "no build at all: its two lines say enough")
end)
check.run("a build: silent, for a server and for a host, also for who picks Sora", function()
	for _, pc in ipairs({ false, true }) do
		cvars_, boot = {}, boot + 1000
		local log, chat, ply, tell = start({ model = true, tables = true, drive = true, pc = pc })
		tell(ply())
		check.eq(#log + #chat, 0)
	end
end)
check.run("single player / listen host without a build: 'this PC' for the host, 'the host' for a guest", function()
	cvars_, boot = {}, boot + 1000
	local log, chat, ply, tell = start({ pc = true })
	tell(ply(false, true)); tell(ply())
	check.eq(find(log[1], "on this PC"), true); check.eq(find(chat[1], "this PC"), true); check.eq(find(chat[2], "host"), true)
end)

-- ---- a player's own build
local function known(why, server) local k = {}; for i = 2, #BASE do k[BASE[i]] = { why = why, server = server } end; return k end
check.run("own build: missing, half, different; not when it matches or when the server itself lacks a table", function()
	check.eq(NoBuild.mine(BASE, known("match", "aa"), true), nil)
	check.eq(NoBuild.mine(BASE, known("missing", "aa"), false), "missing")
	check.eq(NoBuild.mine(BASE, known("differ", "aa"), true), "differ")
	local k = known("match", "aa"); k[GEN .. "combat.lua"].why = "missing"
	check.eq(NoBuild.mine(BASE, k, true), "half")
	check.eq(NoBuild.mine(BASE, known("missing", nil), false), nil, "the server says it itself")
	k = known("differ", "aa"); k[GEN .. "blade.lua"] = { why = "server_none" }
	check.eq(NoBuild.mine(BASE, k, true), nil)
	check.eq(NoBuild.mine(BASE, known("lua"), true), nil, "dev: the server's tables")
end)
check.run("own build, client glue: one chat line once he is Sora and the tables are compared, then never again", function()
	local chat, tick, sora, waiting, removed = {}, nil, false, 1, false
	_G.Color = function() return {} end
	_G.color_white = {}
	_G.timer = { Create = function(_, _, _, f) tick = f end, Remove = function() removed = true end }
	_G.LocalPlayer = function() return {} end
	_G.IsValid = function() return true end
	_G.GetConVar = function() return nil end
	_G.file = { Exists = function() return true end }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.KH2Sora = { OwnLine = function(l) chat[#chat + 1] = l end, Log = function() end, IsSora = function() return sora end,
		GenLoad = { known = function() return known("differ", "aa") end, waiting = function() return waiting end } }
	dofile("addon/kh2sora/lua/kh2sora/cl_buildtell.lua")
	tick(); sora = true; tick()
	check.eq(#chat, 0, "not compared yet")
	waiting = 0; tick()
	check.eq(#chat, 1); check.eq(removed, true)
	check.eq(find(chat[1], "a little late") and find(chat[1], "which version") and find(chat[1], "Setup"), true, chat[1])
	check.eq(find(NoBuild.mine_chat("missing"), "run Setup") and find(NoBuild.mine_chat("half"), "Setup again"), true)
end)
-- the same glue with the real table reader (core/genload.lua): gone = files this PC lacks, other = files with other contents
local function player_reads(o)
	local GenLoad = require("kh2sora.core.genload")
	local function src(rel) return "return { k = '" .. rel .. "' }" end
	local L = GenLoad.new({ realm = "client", ownbuild = function() return true end, local_lua = function() return false end,
		server_mode = function() return "own" end, server_hash = function(rel) return GenLoad.hash(GenLoad.content(src(rel))) end,
		read_own = function(rel) if not o.gone[rel] then return src(rel) .. ((o.other or {})[rel] and " -- other" or "") end end,
		compile = function(s, n) return loadstring(s, n) end, lua_exists = function() return false end,
		include = function() error("the server's copy") end, log = function() end })
	local is = on(unpack(o.on or {}))
	for _, f in ipairs(NoBuild.needs(DEFS, is)) do if f ~= MODEL then L:read(f, { shared = true }) end end
	local said, log, tick = {}, {}, nil
	_G.timer = { Create = function(_, _, _, f) tick = f end, Remove = function() tick = function() end end }
	_G.GetConVar = function(n) return { GetBool = function() return is(n) end } end
	_G.file = { Exists = function(f) return not o.gone[f] end }
	_G.KH2Sora = { OwnLine = function(l) said[#said + 1] = l end, Log = function(f, ...) log[#log + 1] = string.format(f, ...) end, IsSora = function() return true end, GenLoad = L }
	dofile("addon/kh2sora/lua/kh2sora/cl_buildtell.lua")
	for _ = 1, 3 do tick() end
	return said, log
end
check.run("a player's incomplete build: told once, as incomplete, whatever is missing", function()
	local KB = "kh2sora_feature_keyblades"
	for name, o in pairs({
		["one table"] = { gone = { [GEN .. "combat.lua"] = true } },
		["one table, the others different"] = { gone = { [GEN .. "combat.lua"] = true }, other = { [GEN .. "blade.lua"] = true } },
		["only the model"] = { gone = { [MODEL] = true } },
		["the model and one table"] = { gone = { [MODEL] = true, [GEN .. "combat.lua"] = true } },
		["all tables, not the model"] = { gone = { [GEN .. "blade.lua"] = true, [GEN .. "combat.lua"] = true, [GEN .. "rootmotion.lua"] = true } },
		["a build from before the Keyblades"] = { gone = { [GEN .. "keyblades.lua"] = true, [GEN .. "kbtrail.lua"] = true }, on = { KB } },
	}) do
		local said, log = player_reads(o)
		local want = o.gone[MODEL] and "nomodel" or "half"
		check.eq(#said, 1, name); check.eq(said[1], NoBuild.mine_chat(want), name); check.eq(log[1], "BUILD own=" .. want, name)
	end
	check.eq(#player_reads({ gone = {} }), 0, "a full build")
	local s = NoBuild.mine_chat("nomodel")
	check.eq(find(s, "other characters instead of Sora") and find(s, "Setup again") and not find(s, "late"), true, s)
	check.eq(#player_reads({ gone = { [GEN .. "keyblades.lua"] = true } }), 0, "Keyblades are off: not needed")
end)
-- ---- a boss his own build lacks (his old build beside a new server): cl_boss.lua's own word for what it draws, once per map
local function boss_told(o)
	local chat, log, ticks = {}, {}, {}
	local boss, named = {}, function() return o.name or "axel" end
	if not o.late then boss.GetBossName = named end
	local none = { none = true }
	local me = { GetNW2Entity = function(_, k) return k == "kh2sora_boss" and o.fighter ~= false and boss or none end }
	_G.timer = { Create = function(n, _, _, f) ticks[n] = f end, Remove = function(n) ticks[n] = nil end }
	_G.LocalPlayer = function() return me end
	_G.IsValid = function(e) return e ~= nil and not e.none end
	_G.GetConVar = function() return nil end
	_G.GetGlobal2String = function(k) return k == "kh2sora_boss_list" and "roxas=Roxas;axel=Axel;new_one=The Next" or "" end
	_G.file = { Exists = function() return o.model ~= false end }
	_G.KH2Sora = { OwnLine = function(l) chat[#chat + 1] = l end, Log = function(f, ...) log[#log + 1] = string.format(f, ...) end, IsSora = function() return true end,
		GenLoad = { known = function() return known(o.own or "match", "aa") end, waiting = function() return o.waiting or 0 end },
		BossDrawn = function(e) if e.mob then return e.as == nil, e.as end; check.eq(e, boss); assert(e:GetBossName()); if o.drawn then return false, o.drawn end; return true end }
	_G.KH2Sora.MobEnts = o.mobs
	dofile("addon/kh2sora/lua/kh2sora/cl_buildtell.lua")
	for k = 1, 3 do if k == o.late then boss.GetBossName = named end for _, n in ipairs({ "kh2sora_buildtell", "kh2sora_buildtell_boss", "kh2sora_buildtell_mob" }) do if ticks[n] then ticks[n]() end end end
	return chat, log, ticks
end
check.run("a boss known before he has his functions: it waits for them, no error, then the line", function()
	local said, log = boss_told({ drawn = "standin", late = 3 })
	check.eq(#said, 1); check.eq(said[1], NoBuild.boss_chat("Axel")); check.eq(#log, 1)
	check.eq(#boss_told({ drawn = "standin", late = 9 }), 0)
end)
check.run("a boss his own build lacks: a fighter reads it once, by the boss's name; a full build, a watcher, the test boss: nothing", function()
	for name, label in pairs({ axel = "Axel", roxas = "Roxas", new_one = "The Next", unlisted = "unlisted" }) do
		local said, log = boss_told({ drawn = "standin", name = name })
		check.eq(#said, 1, name); check.eq(log[1], "BUILD own=noboss boss=" .. name)
		check.eq(find(said[1], "has no " .. label .. ",") and find(said[1], "stand-in") and find(said[1], "run Setup on your PC") and find(said[1], "restart Garry's Mod"), true, said[1])
	end
	check.eq(#boss_told({}), 0, "a full build"); check.eq(#boss_told({ drawn = "stock" }), 0, "the test boss"); check.eq(#boss_told({ drawn = "wait" }), 0, "his name is not here yet")
	check.eq(#boss_told({ drawn = "standin", fighter = false }), 0, "a watcher")
	check.eq(#boss_told({ drawn = "standin", waiting = 1 }), 0, "tables not compared yet")
end)
check.run("no build at all: only the line that says so, never 'your build has no Axel' beside it; an old build: both", function()
	local said, _, ticks = boss_told({ drawn = "standin", own = "missing", model = false })
	check.eq(#said, 1); check.eq(said[1], NoBuild.mine_chat("missing")); check.eq(ticks.kh2sora_buildtell_boss ~= nil, true)
	said = boss_told({ drawn = "standin", own = "differ" })
	check.eq(#said, 2); check.eq(said[1], NoBuild.mine_chat("differ")); check.eq(said[2], NoBuild.boss_chat("Axel"))
	check.eq(find(said[1], "Everything else works"), false, "not true beside the second line")
end)
-- (audit of 1ea68843: he saw a stand-in for each Heartless, without effects and sounds, and nobody told him why)
check.run("Heartless and Nobodies his own build lacks: he reads it once, when he sees one; a full build, one out of sight, no build at all: nothing of it", function()
	local function ent(as, away) return { mob = true, as = as, GetBossName = function() return "dusk" end, IsDormant = function() return away == true end } end
	local said, log = boss_told({ fighter = false, mobs = { ent(nil), ent("standin"), ent("standin") } })
	check.eq(#said, 1); check.eq(said[1], NoBuild.mob_chat()); check.eq(log[1], "BUILD own=nomob")
	check.eq(find(said[1], "Heartless and Nobodies") and find(said[1], "stand-in") and find(said[1], "run Setup on your PC") and find(said[1], "restart Garry's Mod"), true, said[1])
	check.eq(#boss_told({ fighter = false, mobs = { ent(nil) } }), 0); check.eq(#boss_told({ fighter = false, mobs = { ent("standin", true) } }), 0); check.eq(#boss_told({ fighter = false, mobs = { ent("wait"), ent("stock") } }), 0)
	check.eq(#boss_told({ fighter = false, mobs = {} }), 0); check.eq(#boss_told({ fighter = false, waiting = 1, mobs = { ent("standin") } }), 0)
	said = boss_told({ fighter = false, own = "missing", model = false, mobs = { ent("standin") } }); check.eq(#said, 1); check.eq(said[1], NoBuild.mine_chat("missing"))
end)
os.time = realTime
