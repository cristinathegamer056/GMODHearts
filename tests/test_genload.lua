-- Tests for core/genload.lua (release plan Task 1): each client reads its own build's gen tables; the server publishes
-- a hash per table and sends none (kh2sora_feature_ownbuild 1). Made-up table sources only (no KH2 data).
local check = require("lib.check")
local GenLoad = require("kh2sora.core.genload")

check.run("hash_stable: FNV-1a 32-bit, lowercase hex, 8 digits", function()
	check.eq(GenLoad.hash(""), "811c9dc5", "empty string = the offset basis")
	check.eq(GenLoad.hash("a"), "e40c292c")
	check.eq(GenLoad.hash("foobar"), "bf9cf968")
	check.eq(GenLoad.hash("return { a = 1 }"), GenLoad.hash("return { a = 1 }"), "same bytes, same hash")
	check.eq(GenLoad.hash("return { a = 1 }") ~= GenLoad.hash("return { a = 2 }"), true, "one byte differs")
	local big = string.rep("0123456789abcdef", 4096) -- products past 2^53 must not lose bits
	check.eq(#GenLoad.hash(big), 8)
	check.eq(GenLoad.hash(big), GenLoad.hash(big))
end)

check.run("state_cases: match / differ / missing / server_none", function()
	check.eq(GenLoad.state("11111111", "11111111"), "match")
	check.eq(GenLoad.state("22222222", "2222ffff"), "differ")
	check.eq(GenLoad.state("x", nil), "missing", "the server has it, this client not")
	check.eq(GenLoad.state(nil, nil), "missing", "neither side: nothing to use")
	check.eq(GenLoad.state(nil, "x"), "server_none", "this client has it, the server not")
end)

check.run("decide_ownbuild_off: main's path, every table used", function()
	for _, st in ipairs({ "match", "differ", "missing", "server_none" }) do
		check.eq(GenLoad.decide(st, false), "use", st)
		check.eq(GenLoad.decide(st, false, true), "use", st .. " shared")
	end
end)

check.run("decide_ownbuild_on: a shared (predicted) table only on match; a drawn table whenever this PC has it", function()
	check.eq(GenLoad.decide("match", true, true), "use")
	check.eq(GenLoad.decide("differ", true, true), "skip")
	check.eq(GenLoad.decide("missing", true, true), "skip")
	check.eq(GenLoad.decide("server_none", true, true), "skip", "server has no data: no prediction from ours")
	check.eq(GenLoad.decide("match", true, false), "use")
	check.eq(GenLoad.decide("differ", true, false), "use", "a PS2 client draws its own PS2 sounds / fx")
	check.eq(GenLoad.decide("server_none", true, false), "use")
	check.eq(GenLoad.decide("missing", true, false), "skip")
end)

-- a fake GMod for GenLoad.new: files on "disk" (GAME lua/), what the server sent (LUA path), globals from the server
local function fakeWorld(t)
	local w = { reads = 0, includes = 0, logs = {}, published = {} }
	w.io = {
		realm = t.realm or "client",
		read_own = function(rel)
			w.reads = w.reads + 1
			return t.disk and t.disk[rel] or nil
		end,
		lua_exists = function(rel) return t.sent ~= nil and t.sent[rel] ~= nil end,
		include = function(rel)
			w.includes = w.includes + 1
			local src = t.sent and t.sent[rel]
			if not src then return nil end
			return assert(loadstring(src))()
		end,
		compile = function(src, rel)
			local fn = loadstring(src, rel)
			if not fn then return nil end
			setfenv(fn, {})
			return fn
		end,
		ownbuild = function() return t.ownbuild == true end,
		server_mode = function() return w.mode end,
		server_hash = function(rel) return w.hashes and w.hashes[rel] or nil end,
		publish = function(rel, h) w.published[rel] = h end,
		log = function(fmt, ...) w.logs[#w.logs + 1] = string.format(fmt, ...) end,
		local_lua = function() return t.local_lua == true end,
	}
	w.mode, w.hashes = t.mode, t.hashes
	return w
end

local A = "kh2sora/gen/a.lua"
local SRC_A = "return { v = 1 }"
local SRC_A2 = "return { v = 2 }"

check.run("genload_once: two reads of one rel = one file read, each read a fresh table", function()
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = SRC_A }, hashes = { [A] = GenLoad.hash(SRC_A) } })
	local L = GenLoad.new(w.io)
	local t1, why1 = L:read(A, { shared = true })
	local t2, why2 = L:read(A, { shared = true })
	check.eq(w.reads, 1, "file read once")
	check.eq(why1, "match"); check.eq(why2, "match")
	check.eq(t1.v, 1); check.eq(t2.v, 1)
	check.eq(t1 ~= t2, true, "a fresh table per read (callers may change theirs)")
	local n = 0
	for _, l in ipairs(w.logs) do if l:find("^GEN match rel=kh2sora/gen/a.lua", 1) then n = n + 1 end end
	check.eq(n, 1, "one GEN line per rel")
end)

check.run("genload_differ: a shared table that differs from the server's is not used; a drawn one is", function()
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = SRC_A2 }, hashes = { [A] = GenLoad.hash(SRC_A) } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t, nil); check.eq(why, "differ")
	local d, why2 = L:read(A)
	check.eq(d.v, 2, "drawn from this PC's own build"); check.eq(why2, "differ")
	check.eq(w.logs[1]:find("GEN differ rel=kh2sora/gen/a.lua here=" .. GenLoad.hash(SRC_A2) .. " server="
		.. GenLoad.hash(SRC_A), 1, true) ~= nil, true, w.logs[1])
end)

check.run("genload_missing: no build on this PC, server has one (ownbuild): nil, missing; server sends nothing", function()
	local w = fakeWorld({ ownbuild = true, mode = "own", hashes = { [A] = "12345678" } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t, nil); check.eq(why, "missing")
	check.eq(w.includes, 0, "never the server's file")
end)

check.run("genload_pending: before the server's mode is known a remote client waits; when() runs once decided", function()
	local w = fakeWorld({ ownbuild = true, disk = { [A] = SRC_A } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t, nil); check.eq(why, "pending")
	local got, calls = nil, 0
	L:when(A, { shared = true }, function(tbl, w2) got, calls = tbl, calls + 1; check.eq(w2, "match") end)
	check.eq(calls, 0)
	L:poll()
	check.eq(calls, 0, "still pending")
	w.mode, w.hashes = "own", { [A] = GenLoad.hash(SRC_A) }
	L:poll()
	check.eq(calls, 1); check.eq(got.v, 1)
	L:poll()
	check.eq(calls, 1, "once")
end)

check.run("genload_main_path: ownbuild 0 = main exactly (include the server's file; own first only where main did)", function()
	local w = fakeWorld({ ownbuild = false, sent = { [A] = SRC_A }, disk = { [A] = SRC_A2 } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t.v, 1); check.eq(why, "lua")
	local d = L:read(A, { ownfirst = true })
	check.eq(d.v, 2, "cl_fx / cl_sound: this client's own build first, as on main")
	check.eq(#w.logs, 0, "no GEN lines on main's path")
	-- a remote client whose cvar still reads 0 but the server sent nothing: waits for the server's mode
	local w2 = fakeWorld({ ownbuild = false, disk = { [A] = SRC_A } })
	local L2 = GenLoad.new(w2.io)
	local t2, why2 = L2:read(A, { shared = true })
	check.eq(t2, nil); check.eq(why2, "pending")
	w2.mode, w2.hashes = "own", { [A] = GenLoad.hash(SRC_A) }
	local t3, why3 = L2:read(A, { shared = true })
	check.eq(t3.v, 1); check.eq(why3, "match")
	-- the server said "lua" (ownbuild 0) and has no file: nothing, as on main
	local w3 = fakeWorld({ ownbuild = false, mode = "lua" })
	local t4, why4 = GenLoad.new(w3.io):read(A, { shared = true })
	check.eq(t4, nil); check.eq(why4, "lua")
end)

check.run("genload_server: the server reads its own files; publish() hashes every rel once", function()
	local w = fakeWorld({ realm = "server", ownbuild = true, sent = { [A] = SRC_A }, disk = { [A] = SRC_A } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t.v, 1); check.eq(why, "server")
	L:publish({ A, "kh2sora/gen/none.lua" })
	check.eq(w.published[A], GenLoad.hash(SRC_A))
	check.eq(w.published["kh2sora/gen/none.lua"], "-", "a table the server lacks is published as such (I1)")
end)

check.run("genload_badsrc: a file that does not compile or returns no table = missing, no Lua error", function()
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = "return {" }, hashes = { [A] = "00000000" } })
	local t, why = GenLoad.new(w.io):read(A)
	check.eq(t, nil); check.eq(why, "missing")
	local w2 = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = "return print" }, hashes = { [A] = "-" } })
	local t2 = GenLoad.new(w2.io):read(A)
	check.eq(t2, nil, "an empty env: print is nil -> not a table")
end)

-- ---------------------------------------------------------------- review fixes
check.run("genload_mode_first: the mode arrives before a table's hash: still pending, then the table is used (I1)", function()
	local w = fakeWorld({ ownbuild = true, disk = { [A] = SRC_A } })
	local L = GenLoad.new(w.io)
	local calls, got, why = 0, nil, nil
	L:when(A, { shared = true }, function(t, y) calls, got, why = calls + 1, t, y end)
	w.mode, w.hashes = "own", {}
	check.eq(L:poll(), 1, "the hash is not here yet")
	check.eq(calls, 0)
	local t, y = L:read(A)
	check.eq(t, nil); check.eq(y, "pending", "a drawn table too")
	check.eq(#w.logs, 0, "no GEN line for an undecided table")
	w.hashes[A] = GenLoad.hash(SRC_A)
	check.eq(L:poll(), 0)
	check.eq(calls, 1); check.eq(got and got.v, 1); check.eq(why, "match")
end)

check.run("genload_server_lacks: '-' = the server has no such table: decided at once (server_none)", function()
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = SRC_A }, hashes = { [A] = "-" } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t, nil); check.eq(why, "server_none")
	local d, why2 = L:read(A)
	check.eq(d and d.v, 1); check.eq(why2, "server_none")
	check.eq(w.logs[1], "GEN server_none rel=" .. A .. " here=" .. GenLoad.hash(SRC_A) .. " server=- use=0 shared=1")
end)

check.run("genload_known_rels: every table a reader asks for is in the list the server publishes (I1)", function()
	local Forms = require("kh2sora.core.forms")
	local rels, set = GenLoad.known_rels(Forms.DEFS), {}
	for _, r in ipairs(rels) do
		check.eq(set[r], nil, "once: " .. r)
		set[r] = true
	end
	local dir, n = "addon/kh2sora/lua/kh2sora/", 0
	local function want(rel, f)
		if GenLoad.SERVER_ONLY[rel] then check.eq(f:match("^sv_") ~= nil, true, f .. ": a server file"); check.eq(set[rel], nil, "not published: " .. rel); return end
		n = n + 1
		check.eq(set[rel], true, f .. " reads " .. rel)
	end
	for _, f in ipairs({ "cl_fx", "cl_hud", "cl_music", "cl_parts", "cl_sound", "sh_move", "sv_combat", "sh_anim", "sv_boss" }) do
		local fh = assert(io.open(dir .. f .. ".lua", "rb"))
		local src = fh:read("*a"):gsub("%-%-[^\n]*", "")
		fh:close()
		src = src:gsub('"kh2sora/gen/[%w_]+%.lua", { mine = true', "") -- (this PC's own build alone: the server is never asked)
		for name in src:gmatch('"kh2sora/gen/([%w_]+)%.lua"') do want("kh2sora/gen/" .. name .. ".lua", f) end
		for part in src:gmatch('"kh2sora/gen/" %.%. [%w_%.]+ %.%. "(_%w+)%.lua"') do
			for _, d in pairs(Forms.DEFS) do want("kh2sora/gen/" .. d.key .. part .. ".lua", f) end
		end
	end
	check.eq(n >= 15, true, "found the readers: " .. n)
	check.eq(set["kh2sora/gen/magic.lua"], true, "magic task 4")
end)

check.run("genload_poll_error: one callback's error does not lose the others", function()
	local B, C = "kh2sora/gen/b.lua", "kh2sora/gen/c.lua"
	local h = GenLoad.hash(SRC_A)
	local w = fakeWorld({ ownbuild = true, disk = { [A] = SRC_A, [B] = SRC_A, [C] = SRC_A } })
	local L = GenLoad.new(w.io)
	local ran = {}
	L:when(A, nil, function() ran[#ran + 1] = "a" end)
	L:when(B, nil, function() error("boom") end)
	L:when(C, nil, function() ran[#ran + 1] = "c" end)
	w.mode, w.hashes = "own", { [A] = h, [B] = h, [C] = h }
	check.eq(L:poll(), 0, "a failed callback is not asked again")
	check.eq(table.concat(ran, ","), "a,c")
	local line
	for _, l in ipairs(w.logs) do if l:find("ERROR", 1, true) then line = l end end
	check.eq(line ~= nil and line:find(B, 1, true) ~= nil and line:find("boom", 1, true) ~= nil, true, tostring(line))
end)

local function countHashes(fn)
	local n, real = 0, GenLoad.hash
	GenLoad.hash = function(s) n = n + 1; return real(s) end
	local ok, e = pcall(fn)
	GenLoad.hash = real
	if not ok then error(e, 0) end
	return n
end

check.run("genload_hash_lazy: main's path never hashes; own mode hashes a table once", function()
	check.eq(countHashes(function()
		local w = fakeWorld({ mode = "lua", disk = { [A] = SRC_A } })
		check.eq(GenLoad.new(w.io):read(A, { ownfirst = true }).v, 1)
	end), 0)
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = SRC_A }, hashes = { [A] = GenLoad.hash(SRC_A) } })
	local L = GenLoad.new(w.io)
	check.eq(countHashes(function()
		L:read(A); L:read(A, { shared = true })
	end), 1)
end)

check.run("genload_once_opt: opts.once drops the compiled table source after a read (both modes)", function()
	for _, mode in ipairs({ "lua", "own" }) do
		local w = fakeWorld({ ownbuild = mode == "own", mode = mode, disk = { [A] = SRC_A },
			hashes = { [A] = GenLoad.hash(SRC_A) } })
		local refs = setmetatable({}, { __mode = "v" })
		local compile = w.io.compile
		w.io.compile = function(src, rel) local fn = compile(src, rel); refs[1] = fn; return fn end
		local L = GenLoad.new(w.io)
		check.eq(L:read(A, { ownfirst = true, once = true }).v, 1, mode)
		collectgarbage(); collectgarbage()
		check.eq(refs[1], nil, mode .. ": the chunk is gone")
		check.eq(L:read(A, { ownfirst = true }).v, 1, mode .. ": a later read loads it again")
	end
end)

check.run("genload_usable: main's path: an own file of the wrong shape falls back to the server's table", function()
	local w = fakeWorld({ mode = "lua", disk = { [A] = "return { old = 1 }" }, sent = { [A] = SRC_A } })
	local t, why, src = GenLoad.new(w.io):read(A, { ownfirst = true, usable = function(x) return x.v ~= nil end })
	check.eq(t and t.v, 1); check.eq(why, "lua"); check.eq(src, "server")
end)

check.run("genload_header: the comment lines at the top of a table are not part of its hash", function()
	local h = GenLoad.hash(GenLoad.content("return { a = 1 }\n"))
	check.eq(GenLoad.hash(GenLoad.content("-- made by v1\n-- rows\nreturn { a = 1 }\n")), h)
	check.eq(GenLoad.hash(GenLoad.content("-- made by v2\r\nreturn { a = 1 }\n")), h)
	check.eq(GenLoad.content("return { '--' }"), "return { '--' }", "only whole lines at the top")
	check.eq(GenLoad.content("--[[ x\n]] return 1"), "--[[ x\n]] return 1", "a block comment stays")
	check.eq(GenLoad.content("-- only"), "")
	-- both sides: a server built with another builder text still matches
	local s = fakeWorld({ realm = "server", disk = { [A] = "-- v1\n" .. SRC_A } })
	GenLoad.new(s.io):publish({ A })
	local w = fakeWorld({ ownbuild = true, mode = "own", disk = { [A] = "-- v2\n" .. SRC_A }, hashes = s.published })
	local t, why = GenLoad.new(w.io):read(A, { shared = true })
	check.eq(why, "match"); check.eq(t and t.v, 1)
end)

check.run("genload_allowcslua: sv_allowcslua 1: this PC's own file on the LUA path is not taken for the server's", function()
	local w = fakeWorld({ local_lua = true, sent = { [A] = SRC_A2 }, disk = { [A] = SRC_A2 } })
	local L = GenLoad.new(w.io)
	local t, why = L:read(A, { shared = true })
	check.eq(t, nil); check.eq(why, "pending", "waits for the server's mode")
	w.mode, w.hashes = "own", { [A] = GenLoad.hash(SRC_A) }
	local t2, why2 = L:read(A, { shared = true })
	check.eq(t2, nil); check.eq(why2, "differ")
	w.mode = "lua" -- ownbuild 0: main's path, a few ticks later
	check.eq(GenLoad.new(w.io):read(A, { shared = true }).v, 2)
end)

check.run("genload_stale_lua: the last map's mode 'lua' with ownbuild now 1: a table nobody sent stays pending", function()
	local w = fakeWorld({ ownbuild = true, mode = "lua", disk = { [A] = SRC_A } })
	local L = GenLoad.new(w.io)
	local got
	L:when(A, { shared = true }, function(t) got = t end)
	check.eq(L:poll(), 1)
	w.mode, w.hashes = "own", { [A] = GenLoad.hash(SRC_A) }
	check.eq(L:poll(), 0); check.eq(got and got.v, 1)
	-- ownbuild set to 1 in mid map (the tables WERE sent): a client that joins then still gets them
	local w2 = fakeWorld({ ownbuild = true, mode = "lua", sent = { [A] = SRC_A } })
	local t2, why2 = GenLoad.new(w2.io):read(A, { shared = true })
	check.eq(t2 and t2.v, 1); check.eq(why2, "lua")
end)

check.run("predict_form: no predicted swing in a form whose data this client does not share with the server (I2)", function()
	local Forms = require("kh2sora.core.forms")
	local Combo = require("kh2sora.core.combo")
	check.eq(Forms.can_predict(0, {}, false), true, "base: combat.lua alone decides (CombatData)")
	check.eq(Forms.can_predict(nil, {}, false), true)
	check.eq(Forms.can_predict(1, {}, false), false, "Valor without its data: the base set would be predicted")
	check.eq(Forms.can_predict(1, nil, false), false)
	check.eq(Forms.can_predict(1, { [1] = true }, false), true)
	check.eq(Forms.can_predict(5, { [1] = true }, false), false)
	check.eq(Forms.can_predict(1, {}, true), true, "ownbuild 0: both realms fall back to the base set, as on main")
	check.eq(Combo.has_form(1), false, "the fallback this guards against: no form set loaded = the base set is used")
	-- the guard is in the Move hook, on the client only, before the attack press is read
	local fh = assert(io.open("addon/kh2sora/lua/kh2sora/sh_move.lua", "rb"))
	local src = fh:read("*a")
	fh:close()
	local at = src:find("Forms.can_predict(", 1, true)
	local press = src:find("local atkPress = atkOn", 1, true)
	check.eq(at ~= nil and press ~= nil and at < press, true, "sh_move.lua asks before atkPress")
	local line = at and src:sub(1, at):match("[^\n]*$") or ""
	check.eq(line:find("CLIENT", 1, true) ~= nil, true, "client only: " .. line)
end)

check.run("main_mode: true only once the server said ownbuild 0", function()
	local w = fakeWorld({ ownbuild = true })
	local L = GenLoad.new(w.io)
	check.eq(L:main_mode(), false)
	w.mode = "own"; check.eq(L:main_mode(), false)
	w.mode = "lua"; check.eq(L:main_mode(), true)
end)

-- a line that may load or send a gen file: its path is there, or the path is built elsewhere (not one plain text)
local function loadsGen(code)
	if code:find("CompileString", 1, true) then return true end -- only the loader compiles gen sources
	if code:find("local function need(path)", 1, true) or code:find("local m = include(path)", 1, true) then return false end -- cl_fx.lua's wrapper: its calls count
	for _, fn in ipairs({ "include", "AddCSLuaFile", "need" }) do
		for arg in code:gmatch("%f[%w_.:]" .. fn .. "%s*(%b())") do
			local path = arg:match('^%(%s*"([^"]*)"%s*%)$') or arg:match("^%(%s*'([^']*)'%s*%)$")
			if path and path:find("gen/", 1, true) then return true end
			if not path and not arg:match("^%(%s*%)$") then return true end
		end
	end
	return false
end
check.run("the guard below sees a gen path and a path built elsewhere", function()
	for _, l in ipairs({ 'include("kh2sora/gen/fx.lua")', 'need("kh2sora/gen/fx.lua")', 'AddCSLuaFile("kh2sora/gen/fx.lua")', "AddCSLuaFile(path)", "include(rel)",
		'AddCSLuaFile("kh2sora/" .. f)', 'local t = include ("kh2sora/gen/" .. k)', "CompileString(src, n)" }) do
		check.eq(loadsGen(l), true, l)
	end
	for _, l in ipairs({ 'include("kh2sora/core/forms.lua")', 'AddCSLuaFile("kh2sora/cl_fx.lua")', "AddCSLuaFile()", "StandIn.need(true, x)", 'x = "gen/"' }) do
		check.eq(loadsGen(l), false, l)
	end
end)

-- Review Focus: no reader includes / sends a gen file except core/genload.lua and the ownbuild-0 branch in kh2sora_init
check.run("genload_only_path: no include / AddCSLuaFile / CompileString of kh2sora/gen outside the loader", function()
	local root = "addon/kh2sora/lua/"
	local p = io.popen('dir /s /b "addon\\kh2sora\\lua\\*.lua" 2>nul')
	local list = {}
	for l in p:lines() do list[#list + 1] = l:gsub("\\", "/") end
	p:close()
	check.eq(#list > 10, true, "found the addon's Lua files")
	local bad = {}
	for _, f in ipairs(list) do
		local rel = f:match("addon/kh2sora/lua/(.*)$")
		if rel and not rel:match("^kh2sora/gen/") and rel ~= "kh2sora/core/genload.lua" and rel ~= "kh2sora/sh_gen.lua" then
			local fh = assert(io.open(root .. rel, "rb"))
			local inMain = false
			local n = 0
			for line in fh:lines() do
				n = n + 1
				if line:find("GENLOAD_MAIN_BEGIN", 1, true) then inMain = true end
				if line:find("GENLOAD_MAIN_END", 1, true) then inMain = false end
				local code = line:gsub("%-%-.*$", "")
				if loadsGen(code) and not inMain then
					bad[#bad + 1] = rel .. ":" .. n .. ": " .. line
				end
			end
			fh:close()
		end
	end
	check.eq(#bad, 0, table.concat(bad, "\n"))
end)

-- ---- the defaults since 2026-12: own builds and the stand-in are on; a 0 saved by an older version does not win
local function initText()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local s = f:read("*a"); f:close()
	return (s:gsub("\r", ""))
end
check.run("defaults: ownbuild 1 and stand-in 1, neither saved on disk", function()
	for _, n in ipairs({ "ownbuild", "standin" }) do
		local line = initText():match('[^\n]*CreateConVar%("kh2sora_feature_' .. n .. '"[^\n]*')
		check.eq(line:match('_' .. n .. '", "(%d)"'), "1", n)
		check.eq(line:find("FCVAR_ARCHIVE", 1, true), nil, n .. " not archived")
	end
end)

check.run("the saved value is put right before the send list is made", function()
	local s = initText()
	local a, b = s:find('include("kh2sora/sv_ownbuild.lua")', 1, true), s:find('if KH2Sora.DevSendTables == true and not GetConVar("kh2sora_feature_ownbuild")', 1, true)
	check.eq(a ~= nil and b ~= nil and a < b, true)
end)

-- menu looks task 4: opts.mine = this PC's own file only, whatever the server does (a command menu look is local)
check.run("test_genload_mine", function()
	local REL = "kh2sora/gen/looks/zz0.lua"
	for _, mode in ipairs({ "none", "lua", "own" }) do
		for _, own in ipairs({ false, true }) do
			local tag = mode .. (own and " ownbuild" or "")
			local function world(t)
				t.ownbuild = own
				local w = fakeWorld(t)
				w.mode = mode ~= "none" and mode or nil
				return w, GenLoad.new(w.io)
			end
			local w, L = world({ disk = { [REL] = "return { k = 1 }" }, sent = { [REL] = "return { k = 2 }" } })
			local t, why, src = L:read(REL, { mine = true, once = true })
			check.eq(t and t.k, 1, tag .. ": this PC's"); check.eq(why, "mine", tag); check.eq(src, "own", tag)
			check.eq(#w.logs, 0, tag .. ": no GEN line"); check.eq(L:known()[REL].why, "mine", tag)
			check.eq(w.includes, 0, tag .. ": the server's copy is not touched")
			L:read(REL, { mine = true, once = true }); check.eq(w.reads, 2, tag .. ": once = not kept")
			w, L = world({ sent = { [REL] = "return { k = 2 }" } })
			t, why = L:read(REL, { mine = true, once = true })
			check.eq(t, nil, tag .. ": the server's is not ours"); check.eq(why, "missing", tag); check.eq(w.includes, 0, tag)
			w, L = world({ disk = { [REL] = "return {" } })
			t, why = L:read(REL, { mine = true, once = true }); check.eq(t, nil, tag .. ": broken"); check.eq(why, "missing", tag)
			L:read(REL, { mine = true, once = true }); check.eq(w.reads, 2, tag .. ": a missing one is asked again")
		end
	end
	local w = fakeWorld({ realm = "server", disk = { [REL] = "return {}" } })
	check.eq(select(2, GenLoad.new(w.io):read(REL, { mine = true })), "missing", "a server has no HUD")
end)
