-- cl_bossmood.lua (Sephiroth plan Task 19) under small stubs, with the real cores and the real cl_limit.lua and cl_bossdim.lua: off = nothing; whose fight; the end; the entrance's places.
local check = require("lib.check")
local OP, U = require("kh2sora.core.bossfxnet").OP, require("kh2sora.core.units")

local now, cv, made, me, hp, scene, down, hooks, broken, logs
_G.CLIENT = true
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.gone end
_G.LocalPlayer = function() return me end
_G.UnPredictedCurTime = function() return now end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.CreateClientConVar = function(n, d, save) made[n] = { d, save }; if cv[n] == nil then cv[n] = d end return { GetBool = function() return tonumber(cv[n]) ~= 0 end, GetString = function() return cv[n] end } end
_G.GetConVar = function() return nil end
_G.CreateMaterial = function() return {} end
_G.BLEND_ZERO, _G.BLEND_SRC_COLOR, _G.BLENDFUNC_ADD, _G.IN_USE = 0, 1, 2, 32
_G.Color, _G.Vector = function(...) return { ... } end, function(...) return { ... } end
_G.render = { OverrideBlend = function() end }
_G.cam = { Start2D = function() if broken then error("no screen") end end, End2D = function() end }
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.surface = { SetMaterial = function() end, SetDrawColor = function() end, DrawTexturedRect = function() end }

local bones
local function boss(name) return { GetBossName = function() return name end, GetBossHpMax = function() return 3000 end } end
local function fresh(t)
	now, cv, made, hooks, hp, scene, down, bones, broken, logs = 100, t or {}, {}, {}, 3000, nil, 0, {}, false, {}
	me = { intro = 0, GetNW2Float = function(s, k, d) check.eq(k, "kh2sora_introt"); return s.intro or d end }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, BossOf = function(p) return IsValid(p.boss) and p.boss or nil end, BossDrawnTime = function() return now end, BossHpDrawn = function() return hp end,
		BossScene = function() return scene end, DownT0 = function() return down end,
		BossBone = function(_, n) local b = bones[n]; return b and { GetTranslation = function() return b end } or nil end,
		BossPlace = function() return { x = 0, y = 0, z = 0 }, 90 end, FX = { bone_basis = function(_, kh2) check.eq(kh2, false, "the bone's own axes"); return bones.axes end } }
	dofile("addon/kh2sora/lua/kh2sora/cl_limit.lua")
	dofile("addon/kh2sora/lua/kh2sora/cl_bossdim.lua")
	dofile("addon/kh2sora/lua/kh2sora/cl_bossmood.lua")
end
local function low(b) me.boss = b; KH2Sora.BossMoodRoom(); KH2Sora.BossMoodSong(); hp = 100; KH2Sora.BossMoodRoom(); now = now + 5 end

check.run("every one of them is off at the start, and saved", function()
	fresh()
	check.eq(made.kh2sora_boss_feathers[1], "0"); check.eq(made.kh2sora_boss_mood[1], "0"); check.eq(made.kh2sora_boss_entrance[1], "kh2")
	for _, m in pairs(made) do check.eq(m[2], true) end
	local b = boss("sephiroth"); low(b)
	check.eq(KH2Sora.BossMoodSong(), 1); check.eq(KH2Sora.BossMoodRoom(), 1); check.eq(KH2Sora.MapDim(), nil)
	me.intro = now; check.eq(KH2Sora.BossMoodFeathers(b, now, nil), nil); check.eq(KH2Sora.BossEntrance(b, 10, 242), nil)
end)

check.run("the last of his HP: the song comes up to the player's own volume, the room goes down, over KH2's own lights; healed: back again", function()
	fresh({ kh2sora_boss_mood = "1" })
	local b = boss("sephiroth"); me.boss = b
	check.near(KH2Sora.BossMoodSong(), 1 / 1.15, 1e-9); check.eq(KH2Sora.BossMoodRoom(), 1); check.eq(KH2Sora.MapDim(), nil, "nothing to draw")
	low(b); check.eq(KH2Sora.BossMoodSong(), 1); check.near(KH2Sora.BossMoodRoom(), 0.85, 1e-9); check.near((KH2Sora.MapDim()), 0.85, 1e-9)
	KH2Sora.BossDimEvents(b, { { op = OP.light, handle = 1, t = now, r = 96, g = 96, b = 96, n = 30, out = false } }); now = now + 1
	check.near((KH2Sora.MapDim()), 0.75 * 0.85, 1e-9, "his last phase and ours")
	hp = 2000; KH2Sora.BossMoodSong(); now = now + 5; check.near(KH2Sora.BossMoodSong(), 1 / 1.15, 1e-9); check.near((KH2Sora.MapDim()), 0.75, 1e-9)
end)

check.run("one without the other", function()
	fresh({ kh2sora_boss_mood = "2" }); low(boss("sephiroth")); check.eq(KH2Sora.BossMoodSong(), 1); check.eq(KH2Sora.BossMoodRoom(), 1); hp = 3000; KH2Sora.BossMoodSong(); now = now + 5; check.eq(KH2Sora.BossMoodSong() < 0.9, true)
	fresh({ kh2sora_boss_mood = "3" }); me.boss = boss("sephiroth"); check.eq(KH2Sora.BossMoodSong(), 1); low(me.boss); check.near(KH2Sora.BossMoodRoom(), 0.85, 1e-9); check.eq(KH2Sora.BossMoodSong(), 1)
end)

check.run("only his fighters, only a boss with a row; it goes with the fight, but stays for his end scene and the game over; the next fight begins anew", function()
	fresh({ kh2sora_boss_mood = "1" })
	check.eq(KH2Sora.BossMoodSong(), 1, "a watcher, or no fight"); check.eq(KH2Sora.BossMoodRoom(), 1)
	for _, n in ipairs({ "roxas", "axel" }) do low(boss(n)); check.eq(KH2Sora.BossMoodSong(), 1, n); check.eq(KH2Sora.BossMoodRoom(), 1, n); hp = 3000 end
	local b = boss("sephiroth"); low(b); check.near(KH2Sora.BossMoodRoom(), 0.85, 1e-9)
	me.boss, scene, hp = nil, 20, 0; check.near(KH2Sora.BossMoodRoom(), 0.85, 1e-9, "beaten"); scene = nil; check.eq(KH2Sora.BossMoodRoom(), 1); check.eq(KH2Sora.BossMoodSong(), 1)
	me.boss = b; low(b); me.boss, down = nil, now; check.near(KH2Sora.BossMoodRoom(), 0.85, 1e-9, "Sora is beaten"); b.gone = true; check.eq(KH2Sora.BossMoodRoom(), 1, "he is gone")
	down, hp = 0, 100; me.boss = boss("sephiroth"); check.eq(KH2Sora.BossMoodRoom(), 1, "a new fight: from the beginning, over time")
end)

check.run("the paint fails: one line, not one a picture", function()
	fresh({ kh2sora_boss_mood = "1" }); low(boss("sephiroth")); broken = true
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_limit_dim"]
	pre(false, false, false); pre(false, false, false); check.eq(#logs, 1); check.eq(KH2Sora.BossMoodSong(), 1, "the song has nothing to do with it")
end)

check.run("feathers: a fighter's, at his start scene and at his end; not a watcher's; not for the others", function()
	fresh({ kh2sora_boss_feathers = "1" })
	local b = boss("sephiroth"); me.boss, me.intro = b, 100
	local id, t0 = KH2Sora.BossMoodFeathers(b, 100.01, nil); check.eq(id, 1); check.eq(t0, 100); check.eq(KH2Sora.BossMoodFeathers(b, 100.02, nil), nil)
	me.boss, me.intro, scene = nil, 0, 1; id, t0 = KH2Sora.BossMoodFeathers(b, 160, 160); check.eq(id, 1); check.near(t0, 160 - 36 / 60, 1e-9)
	fresh({ kh2sora_boss_feathers = "1" }); me.intro = 100
	check.eq(KH2Sora.BossMoodFeathers(boss("sephiroth"), 100, nil), nil, "a watcher"); check.eq(KH2Sora.BossMoodFeathers(boss("sephiroth"), 160, 160), nil)
	local r = boss("roxas"); me.boss = r; check.eq(KH2Sora.BossMoodFeathers(r, 100, nil), nil)
end)

check.run("the entrance: made of his sword and his head as they are drawn now; without one of them KH2's own shot", function()
	fresh({ kh2sora_boss_entrance = "own" })
	local b, cm = boss("sephiroth"), U.khcm_to_u
	check.eq(KH2Sora.BossEntrance(b, 0, 242), nil, "not drawn yet")
	bones = { b382 = { x = 5, y = 10, z = 70 }, b230 = { x = 0, y = 4, z = 71 }, axes = { x = { x = 0.6, y = 0, z = -0.8 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0.8, y = 0, z = 0.6 } } }
	local v = KH2Sora.BossEntrance(b, 0, 242)
	check.near(v.eye.x, 5 + 0.6 * cm(368), 1e-6); check.near(v.eye.y, 10 + cm(25), 1e-6, "before the blade: he looks along yaw 90"); check.near(v.eye.z, 70 - 0.8 * cm(368) + cm(20), 1e-6)
	check.near(v.look.x, 5, 1e-9); check.eq(v.roll, 0); check.eq(v.fov > 40 and v.fov < 80, true)
	v = KH2Sora.BossEntrance(b, 242, 242); check.near(v.look.z, 71, 1e-9); check.near(v.eye.y, 4 + cm(95), 1e-6); check.near(v.eye.x, 0, 1e-6)
	check.eq(KH2Sora.BossEntrance(boss("axel"), 0, 242), nil); cv.kh2sora_boss_entrance = "kh2"; check.eq(KH2Sora.BossEntrance(b, 0, 242), nil)
	cv.kh2sora_boss_entrance = "own"; KH2Sora.FX = nil; check.eq(KH2Sora.BossEntrance(b, 0, 242), nil, "no effects at all in this build")
end)

check.run("the files are sent to the clients and loaded after cl_boss and before cl_music", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	for _, n in ipairs({ "core/bossmood", "cl_bossmood" }) do check.eq(init:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n) end
	local i = init:find('include("kh2sora/cl_bossmood.lua")', 1, true)
	check.eq(i ~= nil and i > init:find('include("kh2sora/cl_boss.lua")', 1, true) and i < init:find('include("kh2sora/cl_music.lua")', 1, true), true)
end)
