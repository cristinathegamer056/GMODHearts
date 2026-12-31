-- Gen table loader (release plan Task 1, project decision): every gen table (KH2-derived build output, git-ignored,
-- lua/kh2sora/gen/*.lua) is read through this file. Pure: no GMod globals (the glue kh2sora/sh_gen.lua hands in the
-- I/O). Under GMod: KH2Sora.GenLoad (one instance per realm, sh_gen.lua). Under LuaJIT tests:
-- require("kh2sora.core.genload").
--
-- kh2sora_feature_ownbuild 0 = main exactly: the server AddCSLuaFiles the gen tables and every reader includes the
--   server's copy (LUA path); readers that on main tried this client's own build first (cl_fx, cl_sound) still do.
--   Nothing is hashed.
-- kh2sora_feature_ownbuild 1: the server sends no gen table. It publishes, per file in its gen folder, an FNV-1a hash
--   (Global2 "kh2sora_gen:<rel>"; "-" for a known table it lacks, GenLoad.known_rels) and its mode (Global2
--   "kh2sora_gen_mode" = "own"). The values may arrive in any order: a table with no value yet is "pending", never
--   "server_none". The hash leaves out the comment lines at the top of the file (the builder's text), so a changed
--   comment does not make two mod versions' tables differ. Each client reads its OWN build's
--   file (GAME path "lua/<rel>", compiled with an empty environment) and compares hashes:
--     shared table (both realms predict from it: combat, rootmotion, blade (wall), forms, <form>_combat, <form>_blade (wall)): used only on
--       "match"; else this client treats it as missing (no prediction from it, main's "no ... data" fallback runs).
--     drawn table (client only: fx, sounds, scalekeys, <form>_sounds / _scalekeys / _blade, hud): used whenever this
--       PC has it (a PS2 client draws and plays its own PS2 data, as the mixed-build sound cases on main).
--   One line per rel and client: "kh2sora: GEN <match|differ|missing|server_none> rel=<rel> here=<hash|-> server=<hash|->
--   use=<0|1>". Read once per map (the Lua state is new each map); a table is a fresh copy per read (cached function;
--   opts.once: not kept, for the big tables one reader takes once).
-- Before the server's mode is here a client takes main's path early only if its cvar reads 0 and the file was sent. With
-- sv_allowcslua 1 the LUA path also finds the client's own files (include() then loads them, GMod wiki), so it waits for
-- the mode. Mode "lua" while the cvar reads 1 (a value left from the last map, not seen live) = a table that is not there
-- stays "pending" instead of missing. Not covered: both at once (a left over "lua" AND sv_allowcslua 1).
--
-- Readers on main 4660eaf+ (release Task 0), all moved here:
--   shared  sh_move.lua: rootmotion, combat, forms, <form>_combat, blade, <form>_blade (wall rebound)   sv_combat.lua (server):
--           blade, <form>_blade, kbreach, hitlines, prize (GenLoad.SERVER_ONLY)
--   drawn   cl_parts.lua: scalekeys, <form>_scalekeys   cl_sound.lua: sounds, <form>_sounds   cl_fx.lua: fx, blade
--           (trail / spark windows), <form>_blade
--           fxdrive   cl_hud.lua: hud
--   built but never read: <form>_rootmotion (dropped from the send list), but limit_rootmotion: shared, sh_move.lua (limit task 9)
--
-- API (pure)
--   GenLoad.hash(src) -> "xxxxxxxx"        FNV-1a 32-bit over the bytes, lowercase hex
--   GenLoad.content(src) -> src without the whole "--" lines at its top (what publish / read hash)
--   GenLoad.known_rels(form_defs) -> { rel, ... }   every gen table a build can have (form_defs = Forms.DEFS)
--   GenLoad.map_only(rel) -> bool          the tables of the town map: published and read only where it stands
--   GenLoad.own_only(rel) -> bool          a boss's room with a file of its own (gen/arena_<boss>.lua, over 1 MB): each PC reads its own, so the server neither hashes nor names it
--   GenLoad.state(server_hash, my_hash) -> "match" | "differ" | "missing" | "server_none"
--   GenLoad.decide(state, ownbuild, shared) -> "use" | "skip"   ownbuild false: "use" (main's path decides by itself);
--     shared: "use" only on "match"; drawn: "use" unless "missing"
-- API (reader; io = { realm, read_own(rel) -> src|nil, lua_exists(rel), include(rel) -> tbl|nil, compile(src, rel) ->
--   fn|nil (empty env), ownbuild() -> bool, server_mode() -> nil|"own"|"lua", server_hash(rel) -> hash|nil,
--   publish(rel, hash), log(fmt, ...), local_lua() -> bool (sv_allowcslua: the LUA path has this client's own files) })
--   L = GenLoad.new(io)
--   L:read(rel, opts) -> tbl | nil, why, src   src = "own" (this PC's file) | "server" (sent by the server); opts.shared (hash-gated), opts.ownfirst (main's path tries own first),
--     opts.usable(tbl) -> bool (main's path: an own table that fails it falls back to the server's), opts.once (drop the
--     compiled file after this read)
--     why: "server" (server realm), "lua" (main's path), "pending" (client: the server's mode or this table's hash not known yet),
--     or the state
--     opts.mine (client): this PC's own file and nothing else, the same with kh2sora_feature_ownbuild 0 / 1: no server mode, no
--     hash, no GEN line, never "pending" -> tbl, "mine", "own" | nil, "missing" (the command menu looks, gen/looks/*.lua)
--   L:when(rel, opts, fn)   fn(tbl, why) once, as soon as read() is not "pending" (now, or from a later L:poll())
--   L:poll() -> number of whens still pending   (client glue calls it each Think until 0; a callback's error is logged
--     "GEN ERROR rel=<rel>: <error>" and the others still run)
--   L:forget(rel)     drops the compiled file ownOf keeps
--   L:main_mode() -> true once the server said "lua" (ownbuild 0)
--   L:publish(rels)   server: publish the hash of each rel this server has, "-" for one it lacks
--   L:known() -> { rel = { why, here, server } }   what this realm decided (kh2sora_dbg_gen_cache)
local bit = bit or require("bit") -- luacheck: ignore

local GenLoad = {}

local OFFSET, PRIME_LOW = 0x811c9dc5, 403 -- FNV-1a 32: prime 16777619 = 2^24 + 403 (PUBLIC, FNV spec)

function GenLoad.hash(src)
	local h = bit.tobit(OFFSET)
	local byte, bxor, lshift, tobit = string.byte, bit.bxor, bit.lshift, bit.tobit
	for i = 1, #src do
		h = bxor(h, byte(src, i))
		-- h * prime mod 2^32 without passing 2^53: h << 24 plus h * 403 (both exact), folded to 32 bits
		local u = h % 4294967296
		h = tobit(lshift(h, 24) + u * PRIME_LOW)
	end
	return bit.tohex(h, 8)
end

function GenLoad.state(server, mine)
	if mine == nil then return "missing" end
	if server == nil then return "server_none" end
	return server == mine and "match" or "differ"
end

local NONE = "-" -- the published value of a table the server lacks

function GenLoad.content(src)
	local at = 1
	while src:sub(at, at + 1) == "--" and not src:find("^%-%-%[=*%[", at) do
		local nl = src:find("\n", at, true)
		if not nl then return "" end
		at = nl + 1
	end
	return at == 1 and src or src:sub(at)
end

local BASE_TABLES = { "blade", "board", "bodyvol", "combat", "forms", "fx", "fxdrive", "gestures", "hud", "kbreach", "kbsounds", "kbtrail",
	"keyblades", "magic", "music", "rootmotion", "scalekeys", "sounds" }
-- the server's alone: no hash is published, no client reads it (it differs between a PC and a PS2 disc build: D-HIT-1)
-- (plan 2 Task 7: soralevel.lua, the boss fights' "Sora level": one brain on the server, the clients never use it)
GenLoad.SERVER_ONLY = { ["kh2sora/gen/hitlines.lua"] = true, ["kh2sora/gen/soralevel.lua"] = true, ["kh2sora/gen/prize.lua"] = true }
-- the town map's ground (core/town.lua Town.AREAS). Not in known_rels: on every other map nobody reads or hashes them; sv_town.lua publishes the one that
-- stands, each client reads its own as a shared table. A town_<key>_pic.lua is each PC's own ("mine") and never published
function GenLoad.map_only(rel) return rel:find("^kh2sora/gen/town_") ~= nil end
function GenLoad.own_only(rel) return rel:find("^kh2sora/gen/arena_") ~= nil end
local FORM_TABLES = { "blade", "combat", "rootmotion", "scalekeys", "sounds" }
function GenLoad.known_rels(defs)
	local out = {}
	for _, k in ipairs(BASE_TABLES) do out[#out + 1] = "kh2sora/gen/" .. k .. ".lua" end
	for _, d in pairs(defs or {}) do
		for _, part in ipairs(FORM_TABLES) do out[#out + 1] = "kh2sora/gen/" .. d.key .. "_" .. part .. ".lua" end
		if d.bodyHits then out[#out + 1] = d.bodyHits end -- anti task 6
	end
	table.sort(out)
	return out
end

function GenLoad.decide(state, ownbuild, shared)
	if not ownbuild then return "use" end
	if shared then return state == "match" and "use" or "skip" end
	return state ~= "missing" and "use" or "skip"
end

-- ---------------------------------------------------------------- reader
local R = {}
R.__index = R

function GenLoad.new(io)
	return setmetatable({ io = io, own = {}, decided = {}, logged = {}, waits = {} }, R)
end

-- this PC's own file: { fn, hash } or nil (read and compiled once; hashed only when asked: main's path never needs it)
function R:ownOf(rel, hashed)
	local o = self.own[rel]
	if o == nil or (o and hashed and not o.hash) then
		o = false
		local src = self.io.read_own(rel)
		if type(src) == "string" and src ~= "" then
			local fn = self.io.compile(src, rel)
			if type(fn) == "function" then o = { fn = fn, hash = hashed and GenLoad.hash(GenLoad.content(src)) or nil } end
		end
		self.own[rel] = o
	end
	return o or nil
end

-- its compiled file is not needed any more (read again when asked for)
function R:forget(rel) self.own[rel] = nil end

local function run(fn)
	local ok, t = pcall(fn)
	if ok and type(t) == "table" then return t end
	return nil
end

function R:mainPath(rel, opts)
	if opts.ownfirst then
		local o = self:ownOf(rel)
		local t = o and run(o.fn)
		if o and opts.once then self.own[rel] = nil end
		if t and (opts.usable == nil or opts.usable(t)) then return t, "own" end
	end
	if self.io.lua_exists(rel) then
		local ok, t = pcall(self.io.include, rel)
		if ok and type(t) == "table" then return t, "server" end
	end
	return nil
end

function R:read(rel, opts)
	opts = opts or {}
	local io = self.io
	if opts.mine then
		if io.realm == "server" then return nil, "missing" end
		local o = self:ownOf(rel)
		local t = o and run(o.fn) or nil
		if opts.once or not t then self.own[rel] = nil end -- a missing one is asked again (a build made meanwhile)
		self.decided[rel] = { why = t and "mine" or "missing" }
		if t then return t, "mine", "own" end
		return nil, "missing"
	end
	if io.realm == "server" then
		local ok, t = false, nil
		if io.lua_exists(rel) then ok, t = pcall(io.include, rel) end
		local tbl = (ok and type(t) == "table") and t or nil
		self.decided[rel] = self.decided[rel] or { why = tbl and "server" or "missing" }
		return tbl, "server", "own"
	end
	local mode = io.server_mode()
	if mode == "lua" or (mode == nil and not io.ownbuild() and not io.local_lua() and io.lua_exists(rel)) then
		local t, src = self:mainPath(rel, opts)
		if t == nil and io.ownbuild() then return nil, "pending" end -- "lua" may be the last map's
		self.decided[rel] = self.decided[rel] or { why = "lua" }
		return t, "lua", src
	end
	if mode == nil then return nil, "pending" end
	-- own build
	local srv = io.server_hash(rel)
	if srv == nil then return nil, "pending" end -- the mode arrived before this table's hash
	if srv == NONE then srv = nil end
	local o = self:ownOf(rel, true)
	local tbl = o and run(o.fn) or nil
	local here = tbl and o.hash or nil
	if o and opts.once then self.own[rel] = nil end
	local st = GenLoad.state(srv, here)
	local use = GenLoad.decide(st, true, opts.shared == true) == "use"
	local key = rel .. (opts.shared and "#s" or "#d")
	if not self.logged[key] then
		self.logged[key] = true
		io.log("GEN %s rel=%s here=%s server=%s use=%d%s", st, rel, here or "-", srv or "-", use and 1 or 0,
			opts.shared and " shared=1" or "")
	end
	self.decided[rel] = { why = st, here = here, server = srv }
	if not use then return nil, st end
	return tbl, st, "own"
end

function R:when(rel, opts, fn)
	local t, why = self:read(rel, opts)
	if why ~= "pending" then return fn(t, why) end
	self.waits[#self.waits + 1] = { rel = rel, opts = opts, fn = fn }
end

function R:poll()
	if #self.waits == 0 then return 0 end
	if self.io.server_mode() == nil then return #self.waits end
	local list = self.waits
	self.waits = {}
	for _, w in ipairs(list) do
		local t, why = self:read(w.rel, w.opts)
		if why == "pending" then self.waits[#self.waits + 1] = w
		else
			local ok, err = pcall(w.fn, t, why)
			if not ok then self.io.log("GEN ERROR rel=%s: %s", w.rel, tostring(err)) end
		end
	end
	return #self.waits
end

function R:publish(rels)
	for _, rel in ipairs(rels) do
		local src = self.io.read_own(rel)
		if type(src) == "string" and src ~= "" then
			local h = GenLoad.hash(GenLoad.content(src))
			self.io.publish(rel, h)
			self.decided[rel] = self.decided[rel] or { why = "server", here = h }
			self.decided[rel].here = h
		else
			self.io.publish(rel, NONE)
		end
	end
end

-- tables a reader still waits for (the server's mode or hash is not here yet)
function R:waiting()
	return #self.waits
end

function R:main_mode()
	return self.io.server_mode() == "lua"
end

function R:known()
	return self.decided
end

return GenLoad
