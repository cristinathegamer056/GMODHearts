-- cl_mob.lua with the real cl_boss.lua on small GMod stubs: whose effects a screen shows, the enemies' names in the kill feed, no engine shadow for a kind that KH2
-- gives none, and who has no build sees a stand-in. No KH2 data: a made-up gen table.
local check = require("lib.check")
local garbage = require("lib.garbage")
local Ring = require("lib.bossring")
local hooks, logs, words, now, frame = {}, {}, {}, 100, 1
local cv = { kh2sora_enemy_effects = 24, kh2sora_debug_boss = 0, cl_updaterate = 0, kh2sora_standin_model = "models/player/kleiner.mdl" }
local function var(n) return { GetBool = function() return cv[n] ~= 0 end, GetFloat = function() return cv[n] end, GetInt = function() return cv[n] end, GetString = function() return tostring(cv[n]) end } end
_G.CLIENT, _G.SERVER = true, false
_G.CreateClientConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end
_G.GetConVar = function(n) return cv[n] ~= nil and var(n) or nil end
_G.CurTime, _G.RealTime, _G.FrameNumber = function() return now end, function() return now end, function() return frame end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.game = { SinglePlayer = function() return true end }
_G.language = { Add = function(k, v) words[k] = v end }
local present = { ["models/player/kleiner.mdl"] = true }
_G.file = { Exists = function(p) return present[p] == true end }
local eye, fwd = Vector(0, 0, 0), Vector(1, 0, 0)
_G.EyePos, _G.EyeVector = function() return eye end, function() return fwd end
local players = {}
_G.player = { GetAll = function() return players end }
local made = {}
local function model(path)
	local m = { path = path, drawn = 0, shadow = true, DrawModel = function(s) s.drawn = s.drawn + 1 end, GetModel = function(s) return s.path end }
	for _, n in ipairs({ "ResetSequence", "SetSequence", "SetCycle", "SetPlaybackRate", "SetupBones", "InvalidateBoneCache", "SetNoDraw", "SetRenderBounds", "SetRenderOrigin", "SetRenderAngles" }) do m[n] = function() end end
	function m:LookupSequence() return 1 end
	function m:GetSequence() return 1 end
	function m:SequenceDuration() return 1 end
	function m:SetPos(p) self.pos = p end
	function m:SetAngles(a) self.ang = a end
	function m:GetPos() return self.pos or Vector() end
	function m:GetAngles() return self.ang or Angle(0, 0, 0) end
	function m:DrawShadow(b) self.shadow = b end
	function m:EntIndex() return 90 end
	function m:Remove() self.removed = true end
	return m
end
_G.ClientsideModel = function(p) made[#made + 1] = model(p); return made[#made] end
local GEN = { v = 1, motions = { [0] = { len = 60, loop_top = 0 } }, motion_sets = {}, captures = {}, scaleparts = { models = { "boss/x" }, groups = {}, events = {}, soft = {}, sets = {} } }
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	GenLoad = { read = function(_, rel) if rel == "kh2sora/gen/boss_dusk.lua" or rel == "kh2sora/gen/boss_shadow.lua" then return GEN end return nil, "missing" end },
}
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_mob.lua"))()

local function mob(kind, x, y)
	local e = model("models/kh2sora/boss/" .. kind .. ".mdl")
	e.kh2sora_boss, e.kh2sora_mob, e.hp = true, true, 10
	for n, v in pairs({ BossName = kind, MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1, MBlend = 0, MHide = 0, BossHpMax = 10 }) do e["Get" .. n] = function() return v end end
	function e:GetBossHp() return self.hp end
	Ring.give(e)
	e:frame(now, x, y or 0, 0, 0)
	KH2Sora.BossAdd(e)
	return e
end
local function clear() for _, e in ipairs(KH2Sora.MobEnts) do e.removed = true end; KH2Sora.BossAll(); players, logs, made = {}, {}, {} end
local function picture() now, frame = now + 1 / 60, frame + 1 end
local function shows(l) picture(); local n = 0; for _, e in ipairs(l) do if KH2Sora.MobShows(e) then n = n + 1 end end return n end

check.run("the kill feed: where the gamemode cannot name the kind, it is a Heartless or a Nobody", function()
	check.eq(words.kh2sora_mob, "Heartless or Nobody")
end)

check.run("effects: the nearest in front, as many as the player's own setting says", function()
	clear()
	local l = {}
	for i = 1, 30 do l[i] = mob("dusk", i * 50) end
	check.eq(shows(l), 24); check.eq(KH2Sora.MobShows(l[24]), true); check.eq(KH2Sora.MobShows(l[25]), false)
	cv.kh2sora_enemy_effects = 3; check.eq(shows(l), 3); check.eq(KH2Sora.MobShows(l[3]), true)
	cv.kh2sora_enemy_effects = 60; check.eq(shows(l), 30); cv.kh2sora_enemy_effects = 0; check.eq(shows(l), 0); cv.kh2sora_enemy_effects = 3
	fwd = Vector(-1, 0, 0); l[31] = mob("dusk", -2000); picture(); check.eq(KH2Sora.MobShows(l[31]), true, "he turned round"); fwd = Vector(1, 0, 0)
	check.eq(KH2Sora.MobShows(l[1]), true, "one picture, one answer"); picture(); check.eq(KH2Sora.MobShows(l[31]), false)
end)

check.run("effects: one that is hit, one that dies and one that holds somebody are always seen", function()
	clear(); cv.kh2sora_enemy_effects = 2
	local l = {}
	for i = 1, 6 do l[i] = mob("dusk", i * 50) end
	check.eq(shows(l), 2)
	l[5].hp = 7; check.eq(shows(l), 2); check.eq(KH2Sora.MobShows(l[5]), true, "hit")
	for _ = 1, 90 do shows(l) end
	check.eq(KH2Sora.MobShows(l[5]), false, "a second later no more")
	l[6].hp = 0; for _ = 1, 90 do shows(l) end; check.eq(KH2Sora.MobShows(l[6]), true, "beaten: to its end")
	players = { { GetNW2Entity = function(_, k) return k == "kh2sora_mob" and l[4] or nil end } }
	shows(l); check.eq(KH2Sora.MobShows(l[4]), true, "it holds somebody")
end)

check.run("effects: none of one in an area of Twilight Town that is not drawn, and it takes nobody's place", function()
	clear(); cv.kh2sora_enemy_effects = 2
	local l = { mob("dusk", 50), mob("dusk", 100), mob("dusk", 150) }
	KH2Sora.TownUnseen = function(e) return e == l[1] end
	check.eq(shows(l), 2); check.eq(KH2Sora.MobShows(l[1]), false); KH2Sora.TownUnseen = nil
end)

check.run("effects: sixty of them asked without garbage", function()
	clear(); cv.kh2sora_enemy_effects = 24
	local l = {}
	for i = 1, 60 do l[i] = mob("dusk", 900 * math.cos(i), 900 * math.sin(i)) end
	shows(l)
	jit.off(); jit.flush()
	local kb = garbage(function() shows(l) end, 60) - garbage(function() picture(); KH2Sora.BossDrawnTime() end, 60) -- (the clock's own share: cl_boss.lua)
	jit.on(); check.eq(kb < 0.05, true, kb .. " KB a picture")
end)

check.run("GMod's own shadow: none under a kind that has none in KH2, also after a fade gave it one", function()
	clear()
	local a, b = mob("shadow", 50), mob("dusk", 100)
	hooks["Think/kh2sora_mob"](); check.eq(a.shadow, false); check.eq(b.shadow, true)
	a.shadow = true; now = now + 0.3; hooks["Think/kh2sora_mob"](); check.eq(a.shadow, false)
end)

check.run("without a build: a stand-in at its place for each, one line a kind", function()
	clear()
	local a, b, c = mob("soldier", 50), mob("soldier", 80), mob("neoshadow", 120)
	now = now + 0.02; frame = frame + 1
	for _, e in ipairs({ a, b, c }) do KH2Sora.BossDraw(e) end
	check.eq(#made, 3); check.eq(made[2].path, "models/player/kleiner.mdl"); check.eq(made[2].drawn, 1); check.eq(made[2].pos.x, 80); check.eq(a.drawn, 0)
	check.eq(#logs, 2, table.concat(logs, " | "))
end)
