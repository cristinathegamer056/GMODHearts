-- Lua's garbage on the client: what the engine makes the draw hooks repeat is skipped, what does not change is worked out once
local check = require("lib.check")
local garbage = require("lib.garbage")
local FILE = "addon/kh2sora/lua/kh2sora/"
local function text(p) local f = assert(io.open(FILE .. p, "rb")) local s = f:read("*a"):gsub("\r\n", "\n") f:close() return s end

check.run("AnimPick.track: one new table a picture (the pick others keep), no more", function()
	local Pick = require("kh2sora.core.animpick")
	local tr, g = Pick.new(), 0
	jit.off()
	local kb = garbage(function() g = g + 1 Pick.track(tr, "idle", g, 0.5, nil, false, false, 1, nil, false) end)
	jit.on()
	check.eq(kb < 0.3, true, "KB a picture: " .. kb) -- (0.23 for the pick; with a second table for the question 0.48)
	local a = Pick.track(tr, "idle", 5, 0, nil, false, false, 1) local s = a.frame
	local b = Pick.track(tr, "run", 9, 0, nil, false, false, 2)
	check.eq(a ~= b, true, "a new one each time") check.eq(a.frame, s, "an older pick stays as it was") check.eq(a.base, "idle") check.eq(b.base, "run")
end)

check.run("whom and what he wears: the same list each time, nothing new made", function()
	local files, inc = 0, _G.include
	_G.SERVER, _G.CLIENT = false, true
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.GetConVar = function() return { GetBool = function() return true end } end
	_G.CreateClientConVar, _G.CreateMaterial = function() end, function() end
	_G.file = { Exists = function() files = files + 1 return true end }
	_G.KH2Sora = { Log = function() end }
	dofile(FILE .. "sh_character.lua") dofile(FILE .. "sh_costume.lua")
	local nw = { kh2sora_character = "roxas", kh2sora_costume = "none" }
	local p = { GetNW2String = function(_, k) return nw[k] end }
	local Character, Costume = require("kh2sora.core.character"), require("kh2sora.core.costume")
	local yes = function() return true end
	for _, look in ipairs({ "roxas", "nm", "wi", "sora" }) do for _, body in ipairs({ "sora", "final", "nobody" }) do
		local l, w = KH2Sora.LookModels(look, body), Character.models(look, body, yes) or Costume.models(look, body, yes)
		check.eq(l == nil, w == nil, look .. " " .. body) check.eq(KH2Sora.LookModels(look, body), l, "the same list")
		for i = 1, l and #w or 0 do check.eq(l[i][1], w[i][1]) check.eq(l[i][2], w[i][2]) end
	end end
	check.eq(KH2Sora.LookOf(p), "roxas") nw.kh2sora_costume, nw.kh2sora_character = "nm", "sora" check.eq(KH2Sora.LookOf(p), "nm", "a change counts at once")
	nw.kh2sora_costume = "none" check.eq(KH2Sora.LookOf(p), "sora") nw.kh2sora_character = "roxas"
	local n = files
	local kb = garbage(function() KH2Sora.LookOf(p) KH2Sora.LookModels("roxas", "sora") KH2Sora.LookModels("sora", "sora") end)
	check.eq(kb < 0.01, true, "KB: " .. kb) check.eq(files, n, "no file asked for again")
	_G.include = inc
end)

check.run("while his parts are drawn (KH2Sora.PartsOf) our draw hooks leave at once", function()
	local parts = text("cl_parts.lua")
	check.eq(parts:find("drawing, KH2Sora.PartsOf = true, ply\n\tlocal ok, err = pcall(drawParts, ply, k, flags)\n\tdrawing, KH2Sora.PartsOf = false, nil", 1, true) ~= nil, true, "set for the parts only, taken back after an error too")
	-- debugging that is off, and what only hands him on: no need
	local free = { ["cl_arena.lua HOOK"] = 1, ['cl_gunpose.lua "kh2sora_gunpose_drift"'] = 1, ['cl_weapons.lua "kh2sora_weapons_check"'] = 1, ['sh_anim.lua "kh2sora_debug_animframe"'] = 1,
		['cl_parts.lua "kh2sora_parts"'] = 1, -- (Twilight Town's light: held while a part is drawn, so both of its hooks leave at once by themselves: tests/test_cl_townsky.lua)
		["cl_townsky.lua HOOK"] = 1 }
	local n = 0
	for f in io.popen('dir /b "addon\\kh2sora\\lua\\kh2sora\\*.lua"'):lines() do
		for name, body in text(f):gmatch('hook%.Add%("P[rost]+e?PlayerDraw", ([%w_"]+), function%([%w, ]*%)([^\n]*\n[^\n]*)') do
			if not free[f .. " " .. name] then
				n = n + 1
				check.eq(body:find("if KH2Sora.PartsOf == ply then return end", 1, true) ~= nil, true, f .. " " .. name)
			end
		end
	end
	check.eq(n, 10, "all of them are found")
end)

check.run("the hem: only the joints that are used are asked for", function()
	local Hem = require("kh2sora.core.hem")
	local nan = 0 / 0
	local body = Hem.body()
	for _, k in ipairs({ "hips", "hipR", "kneeR", "hipL", "kneeL" }) do for i = 1, 12 do body[k][i] = nan end end -- (cl_parts.lua FEW leaves these out)
	local m, o, st = { 1, 0, 0, 5, 0, 1, 0, 2, 0, 0, 1, 40 }, {}, Hem.state()
	local function whole(what) for i = 1, #o do check.eq(o[i] == o[i], true, what) end end
	Hem.tick(st, 1)
	Hem.front(o, body, Hem.FRONT[1], m) whole("front") Hem.sign(o, body.chest, m) whole("sign")
	local t = {} Hem.turn(t, body, Hem.own("idle"), 0.5) Hem.spin(o, t, m) whole("turn")
	Hem.lean(t, body, st) Hem.loose(o, t, body, m, m) whole("loose")
	check.eq(text("cl_parts.lua"):find('FEW = {}, { "chest", "back", "low", "belly" }', 1, true) ~= nil, true)
end)
