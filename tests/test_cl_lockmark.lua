-- cl_lockmark.lua's HUDPaint under small stubs: no mark while a boss is attached to the local player (KH2: nobody is a target then, EXE),
-- also not one on somebody else he still has locked.
local check = require("lib.check")
local hooks, drawn, grip = {}, 0, false
_G.GetConVar = function(n) return { GetBool = function() return n == "kh2sora_feature_lockon" end } end
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.NULL = { removed = true }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.FrameTime, _G.ScrW, _G.ScrH = function() return 1 / 60 end, function() return 1280 end, function() return 720 end
_G.surface = { SetDrawColor = function() end, DrawLine = function() drawn = drawn + 1 end }
local pos = { ToScreen = function() return { x = 10, y = 10, visible = true } end }
local npc = { OBBCenter = function() end, LocalToWorld = function() return pos end }
local me = { GetLockTarget = function() return npc end, GetAutoTarget = function() return NULL end }
_G.LocalPlayer = function() return me end
_G.KH2Sora = { IsSora = function() return true end, LockWeapon = function() return true end, BossGrip = function() return grip end, Log = function() end }
dofile("addon/kh2sora/lua/kh2sora/cl_lockmark.lua")
local function paint() drawn = 0; hooks["HUDPaint/kh2sora_lockmark"](); return drawn end

check.run("no mark in a boss's grip; back after it", function()
	check.eq(paint() > 0, true); grip = true; check.eq(paint(), 0); grip = false; check.eq(paint() > 0, true)
end)

-- FOUND Xig9: FOOTAGE ps_3900 45.5 to 49 s: in Xigbar's scope and the shots round it no mark, as no bar
check.run("no mark in Xigbar's scope", function()
	local on, b = true, {}
	KH2Sora.BossOf, KH2Sora.XigbarNoBar = function() return b end, function(e) check.eq(e, b) return on end
	check.eq(paint(), 0); on = false; check.eq(paint() > 0, true); on, b = true, nil; check.eq(paint() > 0, true, "no boss")
	KH2Sora.BossOf, KH2Sora.XigbarNoBar = nil, nil
end)

-- FOOTAGE (Story and Data Roxas, PS4, 1080p): the lock's mark is 66 x 58 px whatever the distance, the art at HUD size 134 x 116; the yellow one 46 of 86
check.run("KH2's own marks: half the HUD's size, round", function()
	local HudSeq = require("kh2sora.core.hudseq")
	local f0, q0, k = HudSeq.frame, HudSeq.quads, KH2Sora
	HudSeq.frame = function() return 0 end
	local got
	k.HudOn = function() return true end
	k.Hud = { mark = true, data = {} }
	k.HudDraw = { part = function(seq, ag, f, x, y, unit) got = { seq, x, y, unit, k.HudDraw.ux } end }
	paint()
	check.eq(got[1], "mark"); check.eq(got[2], 10)
	check.near(got[4], 720 / 416 / 2, 1e-9); check.near(got[5], got[4], 1e-9); check.eq(k.HudDraw.ux, nil, "nothing left set")
	HudSeq.frame, HudSeq.quads, k.HudOn, k.Hud, k.HudDraw = f0, q0, nil, nil, nil
end)

check.run("a boss's mark is on his lock-on part's bone, wherever that is now", function()
	local b, at = { kh2sora_boss = true }, nil
	local was = me.GetLockTarget
	me.GetLockTarget = function() return b end
	KH2Sora.BossMarkPos = function(e) check.eq(e, b); return { ToScreen = function() at = "bone"; return { x = 10, y = 10, visible = true } end } end
	KH2Sora.BossCenter = function() error("not the one height") end
	paint(); check.eq(at, "bone")
	KH2Sora.BossMarkPos, KH2Sora.BossCenter, me.GetLockTarget = nil, nil, was
	check.eq(paint() > 0, true, "an NPC as before")
end)
