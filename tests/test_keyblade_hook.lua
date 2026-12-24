-- keyblades task 7: sh_keyblade.lua + sh_abil.lua under small GMod stubs (no game): feature 0 reads nothing, picks, refusals
-- (rate-limited), the lock and back, a client's archived pick, the ability copies (main + form slot).
local check = require("lib.check")

local ROWS = {
	{ set = "00", item = 41, name = "Kingdom Key", str = 3, mag = 1, abil_item = 542, bank = 500 },
	{ set = "30", item = 0x1e0, name = "Star Seeker", str = 3, mag = 1, abil_item = 163, bank = 507 },
	{ set = "c0", item = 0x1eb, name = "Guardian Soul", str = 5, mag = 1, abil_item = 9999, bank = 517 },
	{ set = "f0", item = 0x1ee, name = "Sleeping Lion", str = 5, mag = 3, abil_item = 162, bank = 519 },
	{ set = "m0", item = 0x1f3, name = "Fenrir", str = 7, mag = 1, abil_item = 394, bank = 524 },
}
local cv = { kh2sora_feature_keyblades = "0", kh2sora_keyblade = "00", kh2sora_keyblade_lock = "0", kh2sora_valor_keyblade = "30" }
local cb, cmds, logs, players, now, reads, nwReads = {}, {}, {}, {}, 10, 0, 0
local rows = ROWS
local TRAIL = { ["00"] = { outer = 78.1 }, ["30"] = { outer = 102.6 }, m0 = { outer = 133.2 } }
_G.SERVER, _G.CLIENT = true, false
_G.IsValid = function(e) return e ~= nil end
_G.RealTime = function() return now end
_G.player = { GetAll = function() return players end }
_G.cvars = { AddChangeCallback = function(n, fn) cb[n] = fn end }
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.GetConVar = function(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetInt = function() return tonumber(cv[n]) or 0 end,
		GetString = function() return cv[n] or "" end }
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = {
	IsSora = function(p) return p.sora end,
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	GenLoad = { read = function(_, rel, o)
		if rel == "kh2sora/gen/kbtrail.lua" then check.eq(o.shared, true, "hash-checked"); return TRAIL, "lua" end
		check.eq(rel, "kh2sora/gen/keyblades.lua")
		reads = reads + 1
		return rows, "lua"
	end },
}
local function set(n, v)
	local old = cv[n]
	cv[n] = v
	if cb[n] then cb[n](n, old, v) end
end
local function load() dofile("addon/kh2sora/lua/kh2sora/sh_abil.lua"); dofile("addon/kh2sora/lua/kh2sora/sh_keyblade.lua") end
load()
local K = _G.KH2Sora

local function newPly(id, info)
	local p = { sora = true, nw = {}, info = info or "", form = 0 }
	p.EntIndex = function() return id end
	p.GetNW2String = function(s, k, d) nwReads = nwReads + 1; return s.nw[k] or d end
	p.SetNW2String = function(s, k, v) s.nw[k] = v end
	p.GetInfo = function(s) return s.info end
	p.GetKS_form = function(s) return s.form end
	players[#players + 1] = p
	return p
end
local function reset(on)
	players, logs, now = {}, {}, now + 100
	set("kh2sora_keyblade_lock", "0"); set("kh2sora_keyblade", "00")
	cv.kh2sora_feature_keyblades = on and "1" or "0"
	logs = {}
end
local function held(list)
	local out = {}
	for i, p in ipairs(list) do out[i] = K.HeldKeyblade(p) end
	return table.concat(out, " ")
end

check.run("test_keyblade_hook_off", function()
	local p = newPly(1, "m0")
	nwReads = 0
	check.eq(K.HeldKeyblade(p), "00"); check.eq(K.HeldRow(p).set, "00"); check.eq(K.HeldAbility(p), nil)
	local s = K.AbilSet(p)
	check.eq(s.aircomboplus, 0); check.eq(s.negativecombo, 0)
	check.eq(K.KbApply(p, "become"), false)
	set("kh2sora_keyblade_lock", "1"); set("kh2sora_keyblade_lock", "0")
	check.eq(reads, 0, "no gen/keyblades.lua read"); check.eq(nwReads, 0, "no NW2 read"); check.eq(#logs, 0, "no KB line")
	check.eq(K.KbRequest(p, "m0"), false); check.eq(p.nw.kh2sora_kb, nil)
end)

check.run("test_keyblade_hook_pick", function()
	reset(true)
	local p = newPly(1)
	K.KbApply(p, "become")
	check.eq(logs[1], "KB pick ply=1 set=00 src=become ok=1 why=default")
	check.eq(K.KbRequest(p, "M0", "cmd"), true)
	check.eq(K.HeldKeyblade(p), "m0"); check.eq(K.HeldRow(p).bank, 524); check.eq(K.HeldAttack(p), K.HeldRow(p).str)
	local slot = K.HeldSlot
	p.GetKS_form = function() return 1 end; K.HeldSlot = function() return "00" end
	check.eq(K.HeldAttack(p), K.HeldRow(p).str + 3, "Valor: the second one, a Kingdom Key, too"); K.HeldSlot, p.GetKS_form = slot, nil
	check.eq(logs[2], "KB pick ply=1 set=m0 src=cmd ok=1 why=ok")
	local ok, why = K.KbRequest(p, "zz")
	check.eq(ok, false); check.eq(why, "unknown"); check.eq(K.HeldKeyblade(p), "m0")
	check.eq(logs[3], "KB pick ply=1 set=m0 src=cmd ok=0 why=unknown want=zz")
	K.KbRequest(p, "")
	check.eq(K.HeldKeyblade(p), "00", "no own pick: the server's")
	p.sora = false
	now = now + 5
	check.eq(select(2, K.KbRequest(p, "m0")), "nosora")
end)

check.run("test_keyblade_hook_burst", function()
	reset(true)
	local p = newPly(1)
	for i = 1, 50 do
		now = now + 0.02 -- a second in all
		K.KbRequest(p, i % 2 == 0 and "zz" or "\n%s;quit")
	end
	check.eq(#logs <= 2, true, "at most one refusal line a second: " .. #logs)
	for _, l in ipairs(logs) do check.eq(l:find("[\n;]"), nil, "the want is cleaned") end
	check.eq(K.HeldKeyblade(p), "00")
end)

check.run("test_keyblade_hook_lock_roundtrip", function()
	reset(true)
	local a, b, c, d = newPly(1), newPly(2, "30"), newPly(3), newPly(4)
	d.sora = false
	for _, p in ipairs({ a, b, c }) do K.KbApply(p, "become") end
	K.KbRequest(a, "m0")
	local all = { a, b, c }
	check.eq(held(all), "m0 30 00", "b: his client's archived pick")
	set("kh2sora_keyblade", "c0")
	check.eq(held(all), "m0 30 c0"); check.eq(logs[#logs], "KB server set=c0 n=1")
	set("kh2sora_keyblade_lock", "1")
	check.eq(held(all), "c0 c0 c0"); check.eq(logs[#logs], "KB lock 1 set=c0 n=2")
	check.eq(select(2, K.KbRequest(a, "00")), "lock"); check.eq(K.HeldKeyblade(a), "c0")
	b.info = "m0" -- his menu while locked
	set("kh2sora_keyblade_lock", "0")
	check.eq(held(all), "m0 m0 c0", "each his own back")
	check.eq(d.nw.kh2sora_kb, nil, "not Sora: left alone")
end)

check.run("test_keyblade_hook_info_order", function()
	reset(true)
	local p = newPly(1, "c0")
	K.KbApply(p, "become")
	check.eq(K.HeldKeyblade(p), "c0")
	K.KbRequest(p, "30") -- a console pick: newer than the archived one
	set("kh2sora_keyblade_lock", "1"); set("kh2sora_keyblade_lock", "0")
	check.eq(K.HeldKeyblade(p), "30")
	p.info = "m0" -- menu: the archived value and the pick; then another console pick
	K.KbRequest(p, "m0"); K.KbRequest(p, "00")
	set("kh2sora_keyblade_lock", "1"); set("kh2sora_keyblade_lock", "0")
	check.eq(K.HeldKeyblade(p), "00")
end)

check.run("test_keyblade_hook_stage_a", function()
	reset(true)
	local p = newPly(1)
	K.KbRequest(p, "f0")
	check.eq(K.HeldKeyblade(p), "f0")
	check.eq(K.AbilSet(p).comboplus, 0, "kh2sora_feature_abilities_a 0: Sleeping Lion's Combo Plus is off too")
	check.eq(K.KbAbilityRow(p).effect, false)
	cv.kh2sora_feature_abilities_a = "1"
	check.eq(K.AbilSet(p).comboplus, 1); check.eq(K.KbAbilityRow(p).effect, true)
	cv.kh2sora_feature_abilities_a = nil
end)

check.run("test_keyblade_hook_ability", function()
	reset(true)
	cv.kh2sora_ability_aircomboplus = "1"
	local p = newPly(1)
	K.KbRequest(p, "30")
	check.eq(K.AbilSet(p).aircomboplus, 2, "Star Seeker: one more copy")
	K.KbRequest(p, "m0")
	local s = K.AbilSet(p)
	check.eq(s.aircomboplus, 1); check.eq(s.negativecombo, 1)
	p.form = 1 -- Valor with Star Seeker in the slot: both count, only in the form
	s = K.AbilSet(p)
	check.eq(s.aircomboplus, 2); check.eq(s.negativecombo, 1)
	check.eq(K.HeldSlot(p), "30")
	K.KbRequest(p, "30")
	local slot, clash = K.HeldSlot(p)
	check.eq(slot, "00"); check.eq(clash, true)
	check.eq(K.AbilSet(p).aircomboplus, 2, "the slot shows the Kingdom Key then: one copy of Star Seeker's")
	p.form = 0
	check.eq(K.HeldSlot(p), nil)
	cv.kh2sora_ability_aircomboplus = nil
end)

-- merge with Master: each hand's line at a wall = the Keyblade in that hand
check.run("test_keyblade_hook_wall_reaches", function()
	reset(true)
	local p = newPly(1)
	local function two() local r = K.HeldWallReaches(p); return tostring(r.r) .. " " .. tostring(r.l) end
	check.eq(two(), "nil nil", "base Sora, Kingdom Key: the Params line")
	K.KbRequest(p, "m0")
	check.eq(two(), "133 nil", "base Sora: one blade, the slot ConVar (30) does not count")
	p.form = 1
	check.eq(two(), "133 103", "Valor: right = held Fenrir, left = the slot's Star Seeker")
	K.KbRequest(p, "30")
	check.eq(two(), "103 nil", "the same one twice: the left hand shows the Kingdom Key")
	K.KbRequest(p, "00")
	check.eq(two(), "nil 103", "held Kingdom Key")
	K.KbRequest(p, "m0")
	cv.kh2sora_valor_keyblade = "zz"
	check.eq(two(), "133 nil", "unknown slot set")
	cv.kh2sora_valor_keyblade = "30"
	local Forms = require("kh2sora.core.forms")
	local was = Forms.DEFS[2]
	Forms.DEFS[2] = { key = "wisdom" } -- a form without a Keyblade slot
	p.form = 2
	check.eq(two(), "133 nil", "no left blade")
	Forms.DEFS[2] = was
	p.form = 1
	cv.kh2sora_feature_keyblades = "0"
	check.eq(two(), "nil nil", "feature off")
end)

check.run("test_keyblade_hook_nogen", function()
	reset(true)
	rows = nil
	load() -- a server without gen/keyblades.lua: only the Kingdom Key, one line
	local p = newPly(1)
	check.eq(select(2, K.KbRequest(p, "m0")), "unknown")
	K.KbApply(p); K.KbApply(p)
	local n = 0
	for _, l in ipairs(logs) do if l:find("KB fallback why=nogen", 1, true) then n = n + 1 end end
	check.eq(n, 1); check.eq(K.HeldKeyblade(p), "00")
	rows = ROWS
end)

check.run("test_keyblade_hook_contract", function() -- task 9: what the HUD ability screen (H4) reads
	reset(false)
	load()
	local p = newPly(1)
	reads = 0
	check.eq(K.KbAbilityRow(p), nil, "feature 0")
	local l = K.KbPickList()
	check.eq(#l, 24); check.eq(l[1].set, "00"); check.eq(l[21].name, "Fenrir"); check.eq(l[21].str, 7); check.eq(l[21].mag, 1)
	check.eq(reads, 0, "no gen/keyblades.lua with the feature off")
	cv.kh2sora_feature_keyblades = "1"
	K.KbRequest(p, "30")
	local r = K.KbAbilityRow(p)
	check.eq(r.set, "30"); check.eq(r.blade, "Star Seeker"); check.eq(r.name, "aircomboplus"); check.eq(r.item, 163)
	check.eq(r.label, "163"); check.eq(r.fixed, true); check.eq(r.effect, true); check.eq(r.ap, 0)
	K.AbilText = function(i) return "text" .. i end
	K.KbRequest(p, "00")
	r = K.KbAbilityRow(p)
	check.eq(r.name, "damagecontrol"); check.eq(r.effect, false, "kh2sora_feature_support 0"); check.eq(r.label, "text542")
	check.eq(K.AbilSet(p).damagecontrol, 0)
	cv.kh2sora_feature_support = "1"
	check.eq(K.KbAbilityRow(p).effect, true); check.eq(K.AbilSet(p).damagecontrol, 1, "the Kingdom Key's own copy")
	cv.kh2sora_feature_support = nil
	l = K.KbPickList()
	check.eq(l[4].set, "30"); check.eq(l[4].label, "text163"); check.eq(l[2].label, "", "a row this build lacks"); check.eq(l[2].name, "Oathkeeper")
	K.AbilText = nil
end)
