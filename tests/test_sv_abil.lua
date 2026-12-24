-- HUD H4 task 16: sh_abil.lua + sv_abil.lua under small GMod stubs (no game): who may ask, what a request changes, the
-- starting set, AP max / feature changes, the host's ConVars, and that feature 0 reads the ConVars and takes nothing.
local check = require("lib.check")
local FAKE = "tests/fixtures/hud_fake.lua"
local cv = { kh2sora_feature_hud = 0, kh2sora_ap_max = 20, kh2sora_feature_roll = 1, kh2sora_roll_level = 3, kh2sora_feature_drive = 0,
	kh2sora_valor_level = 7, kh2sora_feature_aircombo = 1, kh2sora_feature_airfinish = 1, kh2sora_feature_abilities_a = 0,
	kh2sora_feature_aerialrecovery = 1, kh2sora_ability_aerialrecovery = 1 }
local logs, nets, timers, ran, players, now = {}, {}, {}, {}, {}, 100
local single, bake = false, true
_G.SERVER = true
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.RealTime = function() return now end
_G.GetConVar = function(n)
	if cv[n] == nil and not n:find("^kh2sora_ability_") then return nil end
	return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetInt = function() return cv[n] or 0 end }
end
_G.util = { AddNetworkString = function() end }
local inbox
_G.net = { Receive = function(n, fn) nets[n] = fn end, ReadUInt = function() return table.remove(inbox, 1) end,
	ReadBool = function() return table.remove(inbox, 1) end, ReadString = function() return table.remove(inbox, 1) end }
_G.timer = { Create = function(n, _, _, fn) timers[n] = fn end }
_G.player = { GetAll = function() return players end }
_G.game = { SinglePlayer = function() return single end }
_G.RunConsoleCommand = function(k, v) ran[#ran + 1] = k .. " " .. v; cv[k] = tonumber(v) end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local function ply(i, host)
	local p = { i = i, nw = {}, sora = true }
	function p:EntIndex() return i end
	function p:Nick() return "P" .. i end
	function p:IsListenServerHost() return host == true end
	function p:GetNW2String(k, d) return self.nw[k] or d end
	function p:SetNW2String(k, v) self.nw[k] = v end
	return p
end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end,
	GenLoad = { read = function() return bake and dofile(FAKE) or nil end } }
local function load()
	dofile("addon/kh2sora/lua/kh2sora/sh_abil.lua"); dofile("addon/kh2sora/lua/kh2sora/sv_abil.lua")
end
load()
local K, A, B = KH2Sora, ply(1, true), ply(2)
players = { A, B }
local function tick() now = now + 0.25; timers.kh2sora_abil() end
local function seen(s) for _, l in ipairs(logs) do if l:find(s, 1, true) then return l end end end
local function count(s) local n = 0; for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end; return n end
local function req(p, n, on) now = now + 1; return K.AbilRequest(p, { name = n, on = on }, "dbg") end

check.run("test_sv_abil_off", function() -- feature 0: exactly main
	tick()
	check.eq(K.AbilRequest(A, { name = "aircomboplus", on = true }, "net"), false, "nothing taken")
	inbox = { 1, 163, true }; nets.kh2sora_abil(0, A)
	check.eq(#logs, 0, "no line"); check.eq(A.nw.kh2sora_abil, nil, "no loadout")
	cv.kh2sora_ability_aircomboplus = 2; A.nw.kh2sora_abil = "539=1"
	check.eq(K.AbilSet(A).aircomboplus, 2, "the ConVar"); check.eq(K.AbilSet(A).combomaster, 0, "not a left over loadout")
	check.eq(K.AbilSet(A).dodgeroll, nil, "growth says nothing: on"); A.nw.kh2sora_abil = nil
end)

check.run("test_sv_abil_start", function() -- costs of the fixture: 163 = 5, 158 = 4, 564.. = 5, 1, 2, 3
	cv.kh2sora_feature_hud = 1; B.sora = false
	tick()
	check.eq(seen("ABIL start ply=1 set="):find("aircomboplus=2", 1, true) ~= nil, true, "from the ConVars"); check.eq(B.nw.kh2sora_abil, nil, "not Sora: none")
	check.eq(K.AbilSet(A).aircomboplus, 2, "his own"); check.eq(K.AbilSet(A).dodgeroll, 1, "growth on")
	tick(); check.eq(count("ABIL start"), 1, "once")
	B.sora = true; tick(); check.eq(seen("ABIL start ply=2") ~= nil, true, "the second when he becomes Sora")
end)

check.run("test_sv_abil_request", function()
	check.eq(select(2, req(B, "ghost", true)), "unknown", "unknown"); check.eq(select(2, req(B, "slapshot", true)), "off", "feature off")
	check.eq(select(2, req(B, "highjump", true)), "level0", "no Drive: no High Jump")
	check.eq(req(B, "aircomboplus", false), true, "one copy off"); check.eq(K.AbilSet(B).aircomboplus, 1, "his")
	check.eq(K.AbilSet(A).aircomboplus, 2, "not the other's"); check.eq(#ran, 0, "a client never writes a ConVar")
	check.eq(req(A, "aircomboplus", true), false, "over 20 AP"); check.eq(seen("ply=1 name=aircomboplus on=1 ok=0 why=ap used=16 max=20") ~= nil, true, "logged")
	check.eq(req(A, "aircomboplus", false), true, "the host"); check.eq(ran[1], "kh2sora_ability_aircomboplus 1", "writes the starting set")
	check.eq(K.AbilSet(B).aircomboplus, 1, "others keep theirs")
	check.eq(req(A, "dodgeroll", false), true, "roll off"); check.eq(K.AbilSet(A).dodgeroll, 0, "level 0 for him"); check.eq(#ran, 1, "no ConVar for growth")
	B.sora = false; check.eq(select(2, req(B, "aerialdive", true)), "notsora", "not Sora"); B.sora = true
end)

check.run("test_sv_abil_net", function()
	now = now + 2; inbox = { 1, 163, false }; nets.kh2sora_abil(0, B); check.eq(K.AbilSet(B).aircomboplus or 0, 0, "op 1")
	now = now + 2; inbox = { 2, "163=2,564=0,9999=4" }; nets.kh2sora_abil(0, B)
	check.eq(K.AbilSet(B).aircomboplus, 2, "op 2"); check.eq(K.AbilSet(B).dodgeroll, 0, "growth off"); check.eq(seen("ABIL load ply=2 n=2 kept=2") ~= nil, true, "line")
	local before = B.nw.kh2sora_abil
	now = now + 2; inbox = { 2, "garbage" }; nets.kh2sora_abil(0, B); check.eq(B.nw.kh2sora_abil, before, "garbage changes nothing")
	now = now + 2; inbox = { 3 }; nets.kh2sora_abil(0, B); check.eq(B.nw.kh2sora_abil, before, "no such op")
	now = now + 2; logs = {}
	for _ = 1, 50 do inbox = { 1, 9999, true }; nets.kh2sora_abil(0, B) end
	check.eq(count("ABIL req"), 8, "eight a second"); check.eq(count("ABIL rate"), 1, "one line for the rest")
	now = now + 2; logs, B.sora = {}, false
	for _ = 1, 1000 do inbox = { 1, 163, true }; nets.kh2sora_abil(0, B) end
	check.eq(#logs, 9, "not Sora: the same limit"); B.sora = true
end)

check.run("test_sv_abil_hostfile", function() -- his saved list is his own; only a pick changes the starting set
	now = now + 2; ran = {}; inbox = { 2, "539=1" }; nets.kh2sora_abil(0, A)
	check.eq(K.AbilSet(A).combomaster, 1, "loaded"); check.eq(#ran, 0, "no ConVar written")
	now = now + 2; inbox = { 1, 539, false }; nets.kh2sora_abil(0, A); check.eq(ran[1], nil, "that ConVar is 0 already")
	now = now + 2; inbox = { 1, 539, true }; nets.kh2sora_abil(0, A); check.eq(table.concat(ran, ";"), "kh2sora_ability_combomaster 1", "his pick, and only it")
	inbox = nil; cv.kh2sora_ability_combomaster = 0; K.AbilReset(A); check.eq(K.AbilSet(A).combomaster, 0, "reset (live tests): the starting set")
	check.eq(K.AbilSet(A).aircomboplus, cv.kh2sora_ability_aircomboplus, "again from the ConVars")
end)

check.run("test_sv_abil_trim", function() -- Review Focus 1
	now = now + 2; inbox = { 2, "158=1,163=2,564=0" }; nets.kh2sora_abil(0, B)
	logs, cv.kh2sora_ap_max = {}, 9; tick()
	check.eq(seen("ABIL trim ply=2 name=aircomboplus why=apmax") ~= nil, true, "from the end"); check.eq(K.AbilSet(B).aircomboplus, 1, "one left"); check.eq(K.AbilSet(B).aerialrecovery, 1, "the first stays")
	check.eq(count("ABIL ap max=9"), 1, "line"); logs = {}; tick(); check.eq(#logs, 0, "only on a change")
	cv.kh2sora_ap_max = 40; tick(); cv.kh2sora_feature_abilities_a = 1; tick()
	check.eq(req(B, "slapshot", true), true, "stage A on: equips"); check.eq(K.AbilSet(B).slapshot, 1, "in the set")
	cv.kh2sora_feature_abilities_a = 0; check.eq(K.AbilSet(B).slapshot, 0, "gated as on main"); tick()
	check.eq(B.nw.kh2sora_abil:find("262=1", 1, true) ~= nil, true, "kept for later")
end)

check.run("test_sv_abil_flip", function() -- Review Focus 4
	local s = B.nw.kh2sora_abil
	cv.kh2sora_feature_hud, cv.kh2sora_ability_aircomboplus = 0, 3; check.eq(K.AbilSet(B).aircomboplus, 3, "off: the ConVars, at once")
	tick(); cv.kh2sora_feature_hud = 1; tick(); check.eq(B.nw.kh2sora_abil, s, "on again: his kept loadout"); check.eq(K.AbilSet(B).aircomboplus, 1, "read")
	B.sora = false; tick(); B.sora = true; tick(); check.eq(B.nw.kh2sora_abil, s, "become 0 / 1 keeps it")
end)

check.run("test_sv_abil_quickrun", function() -- base Sora's level = Wisdom Form's growth - 1; Quick Run needs Drive and Wisdom on
	local function lv(n) cv.kh2sora_wisdom_level = n; return K.AbilLevel("quickrun") end
	local drive = cv.kh2sora_feature_drive
	cv.kh2sora_feature_wisdom, cv.kh2sora_feature_drive = 0, 1; check.eq(lv(7), 0, "Wisdom off: no row")
	cv.kh2sora_feature_wisdom, cv.kh2sora_feature_drive = 1, 0; check.eq(lv(7), 0, "Drive off: no Quick Run, no row")
	cv.kh2sora_feature_drive = 1
	check.eq(table.concat({ lv(1), lv(2), lv(3), lv(4), lv(5), lv(6), lv(7) }, ","), "0,0,1,1,2,2,3", "by Wisdom's level")
	cv.kh2sora_wisdom_level = 1; check.eq(select(2, req(B, "quickrun", false)), "level0", "not learned")
	cv.kh2sora_wisdom_level, cv.kh2sora_ap_max = 3, 60; tick(); K.AbilReset(A); K.AbilReset(B)
	check.eq(K.GrowthOn(B, "quickrun"), true, "learned: on"); check.eq(req(B, "quickrun", false), true, "off")
	check.eq(K.GrowthOn(B, "quickrun"), false, "his own"); check.eq(K.GrowthOn(A, "quickrun"), true, "not the other's")
	check.eq(B.nw.kh2sora_abil:find("98=0", 1, true) ~= nil, true, "written by item id")
	cv.kh2sora_feature_hud = 0; check.eq(K.GrowthOn(B, "quickrun"), true, "no ability screen: always on"); cv.kh2sora_feature_hud = 1
	cv.kh2sora_feature_wisdom, cv.kh2sora_wisdom_level, cv.kh2sora_feature_drive, cv.kh2sora_ap_max = 0, nil, drive, 40; K.AbilReset(A); K.AbilReset(B)
end)

check.run("test_sv_abil_aerialdodge", function() -- base Sora's level = Master Form's growth - 1 (none at Master LV1-2)
	local function lv(n) cv.kh2sora_master_level = n; return K.AbilLevel("aerialdodge") end
	check.eq(lv(7), 0, "feature off: no row, Drive or not")
	cv.kh2sora_feature_aerialdodge = 1
	check.eq(table.concat({ lv(1), lv(2), lv(3), lv(4), lv(5), lv(6), lv(7) }, ","), "0,0,1,1,2,2,3", "by Master's level, Drive off")
	cv.kh2sora_feature_drive, cv.kh2sora_valor_level = 1, 3; lv(7)
	check.eq(K.AbilLevel("highjump"), 1, "High Jump still by Valor's"); cv.kh2sora_feature_drive, cv.kh2sora_valor_level = 0, 7
	cv.kh2sora_master_level = 1; check.eq(select(2, req(B, "aerialdodge", false)), "level0", "not learned")
	cv.kh2sora_master_level, cv.kh2sora_ap_max = 3, 60; tick(); K.AbilReset(A); K.AbilReset(B); ran = {}
	check.eq(K.GrowthOn(B, "aerialdodge"), true, "learned: on")
	check.eq(req(B, "aerialdodge", false), true, "off"); check.eq(K.GrowthOn(B, "aerialdodge"), false, "his own")
	check.eq(K.GrowthOn(A, "aerialdodge"), true, "not the other's"); check.eq(K.GrowthOn(B, "highjump"), true, "nor his High Jump")
	check.eq(B.nw.kh2sora_abil:find("102=0", 1, true) ~= nil, true, "written by item id")
	check.eq(req(A, "aerialdodge", false), true, "the host"); check.eq(#ran, 0, "no ConVar for growth"); req(A, "aerialdodge", true)
	local used = tonumber(seen("ply=1 name=aerialdodge on=1 ok=1"):match("used=(%d+)")); cv.kh2sora_master_level = 5; logs = {}
	req(A, "aerialdive", false); req(A, "aerialdodge", false); req(A, "aerialdodge", true)
	check.eq(tonumber(seen("ply=1 name=aerialdodge on=1 ok=1"):match("used=(%d+)")), used - 4, "LV2's own AP cost (the fixture: 5, then 1)")
	cv.kh2sora_ap_max = 0; tick(); check.eq(K.GrowthOn(A, "aerialdodge"), false, "no AP: off")
	cv.kh2sora_feature_hud = 0; check.eq(K.GrowthOn(B, "aerialdodge"), true, "no ability screen: always on, as main"); cv.kh2sora_feature_hud = 1
	cv.kh2sora_feature_aerialdodge, cv.kh2sora_master_level, cv.kh2sora_ap_max = 0, nil, 40; K.AbilReset(A); K.AbilReset(B)
end)

check.run("test_sv_abil_new_row", function() -- full AP, then the host raises Master to LV3: the new row gives way, nothing he equipped
	cv.kh2sora_feature_aerialdodge, cv.kh2sora_master_level, cv.kh2sora_ap_max = 1, 1, 40; tick()
	now = now + 2; inbox = { 2, "158=1,163=2,539=1" }; nets.kh2sora_abil(0, B); inbox = nil
	logs = {}; req(B, "ghost", true); cv.kh2sora_ap_max = tonumber(seen("ply=2 name=ghost"):match("used=(%d+)")); tick() -- AP full
	local before = B.nw.kh2sora_abil; logs, cv.kh2sora_master_level = {}, 3; tick()
	check.eq(B.nw.kh2sora_abil:find("102=0", 1, true) ~= nil, true, "the Aerial Dodge starts off")
	check.eq(B.nw.kh2sora_abil:gsub(",?102=%d", ""), before:gsub(",?102=%d", ""), "everything else as it was")
	check.eq(count("ABIL trim ply=2"), 1, "only it"); check.eq(seen("ABIL trim ply=2 name=aerialdodge why=level") ~= nil, true, "logged")
	check.eq(select(2, req(B, "aerialdodge", true)), "ap", "no room yet"); req(B, "aircomboplus", false); check.eq(req(B, "aerialdodge", true), true, "he makes room")
	req(B, "aerialdodge", false); req(B, "aerialdodge", true); logs = {}; tick(); check.eq(count("ABIL trim"), 0, "not new any more")
	cv.kh2sora_ap_max = cv.kh2sora_ap_max - 1; tick(); check.eq(seen("ABIL trim ply=2 name=combomaster why=apmax") ~= nil, true, "less AP: from the end")
	check.eq(K.GrowthOn(B, "aerialdodge"), true, "but what he moves with stays, though it was his last pick")
	cv.kh2sora_master_level = 1; cv.kh2sora_ap_max = 60; tick(); K.AbilReset(B); cv.kh2sora_master_level = 3; logs = {}; tick()
	check.eq(K.GrowthOn(B, "aerialdodge"), true, "room: the new row is on"); check.eq(count("ABIL trim"), 0, "nothing comes off")
	cv.kh2sora_feature_aerialdodge, cv.kh2sora_master_level, cv.kh2sora_ap_max = 0, nil, 40; tick(); K.AbilReset(A); K.AbilReset(B)
end)

check.run("test_sv_abil_start_fits", function() -- a new player at a full limit keeps his Dodge Roll; said in one line, no trim
	cv.kh2sora_ability_aircomboplus, cv.kh2sora_ap_max = 3, 10; tick(); logs = {}; K.AbilReset(B)
	check.eq(K.GrowthOn(B, "dodgeroll"), true); check.eq(seen("ABIL start ply=2 no room=aircomboplus") ~= nil, true, table.concat(logs, " | ")); check.eq(count("ABIL trim"), 0)
	cv.kh2sora_ability_aircomboplus, cv.kh2sora_ap_max = 3, 40; tick(); K.AbilReset(A); K.AbilReset(B)
end)

check.run("test_sv_abil_nobake", function() -- a server without the HUD bake
	bake, logs = false, {}; A, B = ply(1, true), ply(2); players = { A, B }; load(); tick(); tick()
	check.eq(count("ABIL fallback: nobake"), 1, "said once"); check.eq(A.nw.kh2sora_abil, nil, "no loadouts")
	check.eq(select(2, req(B, "aircomboplus", true)), "nobake", "refused"); logs = {}
	now = now + 2; for _ = 1, 100 do K.AbilRequest(B, { name = "aircomboplus", on = true }, "net") end; check.eq(#logs, 9, "limited too"); check.eq(K.AbilSet(B).aircomboplus, 3, "the ConVars")
end)
