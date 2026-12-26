-- sh_formclothes.lua: Roxas's own clothes for each Drive Form (decided, 2026-12-26: on from the start): the server passes each player's switch on; each PC asks its own build
local check = require("lib.check")
local FILE = "addon/kh2sora/lua/kh2sora/"
local old = _G.include
local function player(id, info)
	local p = { info = info or {}, nw = {}, sets = 0 }
	function p:GetInfo(k) return self.info[k] or "" end
	function p:GetNW2String(k, d) return self.nw[k] or d end
	function p:GetNW2Bool(k, d) if self.nw[k] == nil then return d end return self.nw[k] end
	function p:GetNW2Var(k) return self.nw[k] end
	function p:SetNW2Bool(k, v) self.nw[k] = v; self.sets = self.sets + 1 end
	function p:EntIndex() return id end
	return p
end
local timers, logs, players, cv, made, files, gone
local function load(server)
	timers, logs, players, cv, made, files, gone = {}, {}, {}, { kh2sora_feature_formclothes = 1 }, {}, 0, nil
	_G.SERVER, _G.CLIENT = server, not server
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CurTime = function() return 100 end
	_G.timer = { Create = function(n, _, _, fn) timers[n] = fn end }
	_G.player = { GetAll = function() return players end }
	_G.GetConVar = function(n) return { GetBool = function() return cv[n] == 1 end } end
	_G.CreateClientConVar = function(n, d, save, info) made[n] = { d, save, info } end
	_G.CreateMaterial = function() end
	_G.file = { Exists = function(p) files = files + 1; return not (gone and p:find(gone, 1, true)) end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	dofile(FILE .. "sh_character.lua"); dofile(FILE .. "sh_formclothes.lua")
	KH2Sora.Arrived = function() return true end
end
local function roxas(id, plain) local p = player(id); p.nw.kh2sora_character, p.nw.kh2sora_plainforms = "roxas", plain return p end

check.run("server: everybody's switch, said once, also when it is on; a bot has it on", function()
	load(true)
	players = { player(1, { kh2sora_form_clothes = "1" }), player(2, { kh2sora_form_clothes = "0" }), player(3) }
	for _ = 1, 3 do timers.kh2sora_formclothes() end
	for i, want in ipairs({ false, true, false }) do check.eq(players[i].nw.kh2sora_plainforms, want, i); check.eq(players[i].sets, 1, i) end
	check.eq(table.concat(logs, ";"), "FORMCLOTHES ply=2 on=0")
	players[2].info.kh2sora_form_clothes = "1"; timers.kh2sora_formclothes(); check.eq(players[2].nw.kh2sora_plainforms, false)
	load(true); cv.kh2sora_feature_formclothes = 0; players = { player(1) }; timers.kh2sora_formclothes(); check.eq(players[1].sets, 0, "the host has them off")
end)
check.run("client: his own switch: on, kept, told to the server", function()
	load(false); local c = made.kh2sora_form_clothes; check.eq(c[1], "1"); check.eq(c[2], true); check.eq(c[3], true)
end)
check.run("client: 1, 4 and 8 players, each as he chose", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		load(false)
		for i = 1, n do players[i] = roxas(i, i % 2 == 0) end
		for i, p in ipairs(players) do
			check.eq(KH2Sora.FormClothes(p, "final"), i % 2 == 0 and 0 or 5); check.eq(KH2Sora.FormClothes(p, "anti"), i % 2 == 0 and 0 or 6)
		end
	end
end)
check.run("client: only Roxas, only in a form, a server from before says nothing: on", function()
	load(false)
	check.eq(KH2Sora.FormClothes(roxas(1), "valor"), 1); check.eq(KH2Sora.FormClothes(roxas(1), nil), 0); check.eq(KH2Sora.FormClothes(player(2), "valor"), 0, "Sora")
	cv.kh2sora_feature_formclothes = 0; check.eq(KH2Sora.FormClothes(roxas(1), "valor"), 0, "the host has them off")
end)
check.run("client: a build without them: his normal clothes, said once; its files are looked up once", function()
	load(false); gone = "roxas_"
	for _ = 1, 20 do check.eq(KH2Sora.FormClothes(roxas(1), "valor"), 0); check.eq(KH2Sora.FormClothes(roxas(2), "limit"), 0) end
	check.eq(#logs, 1); check.eq(logs[1], "FORMCLOTHES none in this PC's build: Roxas's normal clothes in every form (run Setup again)"); check.eq(files < 12, true, files)
	load(false); check.eq(KH2Sora.FormClothesBuilt(), true); gone = "roxas_"; load(false); gone = "roxas_"; check.eq(KH2Sora.FormClothesBuilt(), false)
end)
_G.include = old
