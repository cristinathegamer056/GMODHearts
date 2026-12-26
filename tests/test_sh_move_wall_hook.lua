-- sh_move.lua's per-form wall data (the form-blade loop, wallSet) under small GMod stubs (no game), master review round 3
-- F7: the server publishes what it has per form; a client uses a form's blades only when its table is the server's and the
-- server has it; a form without blades never falls back to base Sora's; base needs KH2Sora.CombatData too (genload).
local check = require("lib.check")
local stub = require("lib.genload_stub")

local any -- answers every call / index with itself: engine things this file only touches at load
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local globals, hooks = {}, {}
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.Angle, _G.FindMetaTable, _G.CreateConVar, _G.CreateClientConVar = any, any, any, any
_G.GetConVar = function() return { GetBool = function() return false end, GetInt = function() return 0 end,
	GetFloat = function() return 0 end, GetString = function() return "" end } end
_G.SetGlobalBool = function(k, v) globals[k] = v end
_G.GetGlobalBool = function(k, d) if globals[k] == nil then return d end return globals[k] end
_G.SetGlobal2String = function(k, v) globals[k] = v end
_G.GetGlobal2String = function(k, d) if globals[k] == nil then return d end return globals[k] end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.cvars, _G.concommand, _G.net, _G.timer, _G.util, _G.scripted_ents = any, any, any, any, any, any
_G.IsValid = function(e) return e ~= nil and e ~= false end

local FULL -- rel -> gen table of this realm's build
local function row(id) return { atkp = { [id] = { flags = 1 } }, ptya = {}, motion = {} } end
local function build()
	return {
		["kh2sora/gen/combat.lua"] = row(126), ["kh2sora/gen/blade.lua"] = {},
		["kh2sora/gen/forms.lua"] = { valor = { seq = {} }, master = { seq = {} } },
		["kh2sora/gen/valor_combat.lua"] = row(200), ["kh2sora/gen/valor_blade.lua"] = { r = {}, l = {} },
		["kh2sora/gen/master_combat.lua"] = row(300), ["kh2sora/gen/master_blade.lua"] = { r = {}, l = {} },
	}
end
_G.file = { Exists = function(p) return FULL[p] ~= nil end, Read = function(p)
	local rel = p:gsub("^lua/", "")
	return FULL[rel] and "return kh2(" .. string.format("%q", rel) .. ")" or nil
end }
_G.include = function(p)
	if p:find("/gen/", 1, true) then return FULL[p] end
	return require((p:gsub("%.lua$", ""):gsub("/", ".")))
end

-- one realm's sh_move.lua -> its wallSet (an upvalue of the Move hook). gone = { rel = why } the loader refuses
local function load(server, gone)
	_G.SERVER, _G.CLIENT = server, not server
	_G.KH2Sora = setmetatable({ Log = function() end, IsSora = function() return false end }, nil)
	local gl = stub({ realm = server and "server" or "client" })
	local read = gl.read
	gl.read = function(self, rel, opts)
		if gone and gone[rel] then
			if opts and opts.shared then return nil, gone[rel] end
			return gone[rel] == "differ" and FULL[rel] or nil, gone[rel] -- drawn: its own table
		end
		return read(self, rel, opts)
	end
	KH2Sora.GenLoad = gl
	hooks = {}
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
	dofile("addon/kh2sora/lua/kh2sora/sh_move.lua")
	local fn = assert(hooks["Move/kh2sora_move"], "no Move hook")
	for i = 1, 200 do
		local n, v = debug.getupvalue(fn, i)
		if n == "wallSet" then return v end
		if not n then break end
	end
	error("the Move hook has no wallSet upvalue")
end
local function keys(set, form) local k, rows = set(form); return table.concat((function()
	local t = {} for i, v in ipairs(k) do t[i] = tostring(v) end return t end)(), ","), rows end
local VALOR, MASTER = 1, 4

check.run("server_publishes_each_form", function()
	FULL, globals = build(), {}
	FULL["kh2sora/gen/master_blade.lua"] = nil
	local set = load(true)
	check.eq(globals.kh2sora_wall_data, true)
	check.eq(globals.kh2sora_wall_data_valor, true); check.eq(globals.kh2sora_wall_data_master, false)
	local k, rows = keys(set, 0); check.eq(k, "false"); check.eq(rows[126] ~= nil, true)
	k, rows = keys(set, VALOR); check.eq(k, "valor_r,valor_l"); check.eq(rows[200] ~= nil, true); check.eq(rows[126], nil)
	k = keys(set, MASTER); check.eq(k, "", "no blades of its own: no rebound, never base Sora's windows")
end)

check.run("client_needs_both_sides", function()
	FULL, globals = build(), {}
	load(true)
	check.eq(globals.kh2sora_wall_data_master, true)
	local set = load(false)
	check.eq(keys(set, VALOR), "valor_r,valor_l"); check.eq(keys(set, MASTER), "master_r,master_l")
	globals.kh2sora_wall_data_master = false -- the server lacks them
	check.eq(keys(set, MASTER), ""); check.eq(keys(set, VALOR), "valor_r,valor_l")
	globals.kh2sora_wall_data_master = nil
	check.eq(keys(set, MASTER), "", "not known yet")
end)

check.run("a_half_blade_file_is_none", function()
	FULL, globals = build(), {}
	FULL["kh2sora/gen/valor_blade.lua"] = { r = {} }
	check.eq(keys(load(true), VALOR), ""); check.eq(globals.kh2sora_wall_data_valor, false)
end)

check.run("a_client_build_that_differs", function()
	FULL, globals = build(), {}
	load(true)
	local set = load(false, { ["kh2sora/gen/master_blade.lua"] = "differ" })
	check.eq(keys(set, MASTER), ""); check.eq(keys(set, VALOR), "valor_r,valor_l")
	-- base: its own combat.lua is drawn, not predicted (CombatGen set, CombatData false)
	set = load(false, { ["kh2sora/gen/combat.lua"] = "differ" })
	check.eq(KH2Sora.CombatGen ~= nil, true); check.eq(KH2Sora.CombatData, false)
	local _, rows = set(0)
	check.eq(rows, nil, "no predicted rebound from rows the server does not share")
end)
