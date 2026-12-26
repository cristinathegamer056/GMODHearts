-- sh_costume.lua: the server passes each player's word on; each PC asks its own build what to draw.
local check = require("lib.check")
local FILE = "addon/kh2sora/lua/kh2sora/"
local function player(id, info)
	local p = { info = info or {}, nw = {}, sets = 0 }
	function p:GetInfo(k) return self.info[k] or "" end
	function p:GetNW2String(k, d) return self.nw[k] or d end
	function p:GetNW2Var(k) return self.nw[k] end
	function p:SetNW2String(k, v) self.nw[k] = v; self.sets = self.sets + 1 end
	function p:EntIndex() return id end
	return p
end
local timers, logs, players, cv, made, files = {}, {}, {}, {}, {}, {}
local function load(server)
	timers, logs, players, cv, made, files = {}, {}, {}, { kh2sora_feature_costumes = 1 }, {}, {}
	_G.SERVER, _G.CLIENT = server, not server
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CurTime = function() return 100 end
	_G.timer = { Create = function(n, _, _, fn) timers[n] = fn end }
	_G.player = { GetAll = function() return players end }
	_G.GetConVar = function(n) return { GetBool = function() return cv[n] == 1 end } end
	_G.CreateClientConVar = function(n, d, save, info) made[n] = { d, save, info } end
	_G.CreateMaterial = function() end
	_G.IsValid = function(e) return e ~= nil end
	_G.file = { Exists = function(p) files[p] = (files[p] or 0) + 1; return not (_G.GONE and p:find(_G.GONE, 1, true)) end }
	_G.GONE = nil
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	dofile(FILE .. "sh_character.lua"); dofile(FILE .. "sh_costume.lua")
	KH2Sora.Arrived = function() return true end -- (test_look_sent.lua)
end
local old = { include = _G.include }

check.run("server: 8 players and a bot, each his own word; once; not looked up in its own build", function()
	load(true)
	local words = { "nm", "xm", "tr", "wi", "none", "zz9", "a b", "NM" }
	for i, w in ipairs(words) do players[i] = player(i, { kh2sora_costume = w }) end
	players[9] = player(9)
	timers.kh2sora_costume()
	local want = { "nm", "xm", "tr", "wi", "none", "zz9", "none", "nm", "none" }
	for i, w in ipairs(want) do check.eq(players[i]:GetNW2String("kh2sora_costume", "none"), w, i) end
	check.eq(logs[1], "COSTUME ply=1 is=nm"); check.eq(#logs, 6); check.eq(next(files), nil)
	timers.kh2sora_costume(); check.eq(players[1].sets, 1, "only a change is sent"); check.eq(players[5].sets, 1, "none is said once, too")
	players[1].info.kh2sora_costume = "none"; timers.kh2sora_costume(); check.eq(players[1].nw.kh2sora_costume, "none")
end)

check.run("server: the switch off: nothing is sent", function()
	load(true); cv.kh2sora_feature_costumes = 0
	players[1] = player(1, { kh2sora_costume = "nm" }); timers.kh2sora_costume(); check.eq(players[1].sets, 0)
end)

check.run("the switch off and on again while a word is already passed on: normal, then his costume again; a change made meanwhile counts", function()
	load(true); local p = player(1, { kh2sora_costume = "nm" }); players[1] = p; timers.kh2sora_costume(); check.eq(p.nw.kh2sora_costume, "nm")
	cv.kh2sora_feature_costumes = 0; p.info.kh2sora_costume = "tr"; timers.kh2sora_costume(); check.eq(p.nw.kh2sora_costume, "nm", "nothing is sent while it is off")
	load(false); cv.kh2sora_feature_costumes = 0; check.eq(KH2Sora.LookOf(p), "sora"); check.eq(KH2Sora.CostumeOf(p), "none")
	cv.kh2sora_feature_costumes = 1; check.eq(KH2Sora.LookOf(p), "nm")
	load(true); players[1] = p; timers.kh2sora_costume(); check.eq(p.nw.kh2sora_costume, "tr")
	load(false); check.eq(KH2Sora.LookOf(p), "tr")
end)

check.run("client: his own setting: Normal, kept, told to the server", function()
	load(false)
	local c = made.kh2sora_costume; check.eq(c[1], "none"); check.eq(c[2], true); check.eq(c[3], true)
end)

check.run("client: what each of 1, 4 and 8 players wears", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		load(false)
		local w = { "nm", "xm", "tr", "wi" }
		for i = 1, n do players[i] = player(i); players[i].nw.kh2sora_costume = w[(i - 1) % 4 + 1] end
		for i, p in ipairs(players) do
			local key = w[(i - 1) % 4 + 1]
			check.eq(KH2Sora.CostumeOf(p), key); check.eq(KH2Sora.LookOf(p), key)
			check.eq(KH2Sora.LookModels(KH2Sora.LookOf(p), "final")[1][2], "models/kh2sora/costume/" .. key .. "/final_body.mdl")
		end
	end
	load(false); check.eq(KH2Sora.LookOf(player(1)), "sora", "a server from before the costumes says nothing"); check.eq(KH2Sora.LookModels("sora", "sora"), nil)
end)

check.run("client: the files are looked up once, not for every picture", function()
	load(false); local p = player(1); p.nw.kh2sora_costume = "nm"
	for _ = 1, 50 do KH2Sora.CostumeOf(p) end
	local n = 0; for _, k in pairs(files) do n = n + k end; check.eq(n, 56)
end)

check.run("client: half a costume is none, and said once for each", function()
	load(false); _G.GONE = "costume/nm/anti_hair"
	local a, b = player(1), player(2); a.nw.kh2sora_costume = "nm"; b.nw.kh2sora_costume = "wi"
	for _ = 1, 3 do check.eq(KH2Sora.CostumeOf(a), "none"); check.eq(KH2Sora.LookOf(a), "sora"); check.eq(KH2Sora.CostumeOf(b), "wi") end
	check.eq(#logs, 1); check.eq(logs[1], "COSTUME no nm in this PC's build: drawn as normal Sora (run Setup again)")
	b.nw.kh2sora_costume = "zz9"; check.eq(KH2Sora.CostumeOf(b), "none"); check.eq(#logs, 1, "a word we do not know is not our build's fault")
	local built = KH2Sora.CostumesBuilt(); check.eq(built.nm, false); check.eq(built.xm, true); check.eq(built.tr, true); check.eq(built.wi, true)
end)

check.run("client: Roxas keeps his look, and the costume is there again afterwards", function()
	load(false); local p = player(1); p.nw.kh2sora_costume = "nm"; p.nw.kh2sora_character = "roxas"
	check.eq(KH2Sora.CostumeOf(p), "none"); check.eq(KH2Sora.LookOf(p), "roxas"); check.eq(#KH2Sora.LookModels("roxas", "valor"), 3)
	p.nw.kh2sora_character = "sora"; check.eq(KH2Sora.LookOf(p), "nm")
	load(false); _G.GONE = "kh2sora/roxas/"; p.nw.kh2sora_character = "roxas"
	check.eq(KH2Sora.LookOf(p), "sora", "he plays Roxas, whom this PC lacks: normal Sora, no costume he does not wear")
end)

check.run("client: the switch off: as before the costumes, no file asked for", function()
	load(false); cv.kh2sora_feature_costumes = 0
	local p = player(1); p.nw.kh2sora_costume = "nm"
	check.eq(KH2Sora.CostumeOf(p), "none"); check.eq(KH2Sora.LookOf(p), "sora"); check.eq(next(files), nil)
	p.nw.kh2sora_character = "roxas"; check.eq(KH2Sora.LookOf(p), KH2Sora.CharacterOf(p)); check.eq(KH2Sora.LookOf(p), "roxas")
end)
_G.include = old.include
