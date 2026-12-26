-- cl_standin.lua under small GMod stubs (no game): the ERROR model's own shadow stays off while a stand-in is drawn.
-- Seen in game (genload_standin.live, t4): GMod turned a player's shadow on again at his respawn, so the one
-- DrawShadow(false) at the stand-in's creation was not enough.
local check = require("lib.check")

local hooks, world = {}, {}
local function cv(v) return { GetBool = function() return v == "1" end, GetString = function() return v end } end
_G.GetConVar = function(n) return cv(n == "kh2sora_feature_standin" and "1" or "") end
_G.hook = { Add = function(ev, _, fn) hooks[ev] = fn end }
_G.IsValid = function(e) return type(e) == "table" and not e.gone end
_G.CurTime = function() return 0 end
_G.RENDERGROUP_OPAQUE = 7
_G.Angle = function(p, y, r) return { p, y, r } end
_G.file = { Exists = function(p) return p == "models/player/kleiner.mdl" end }
_G.player = { GetAll = function() return world end }
local removed = 0
_G.ClientsideModel = function()
	local c = {}
	for _, m in ipairs({ "SetNoDraw", "ResetSequence", "SetCycle", "SetPos", "SetAngles", "SetupBones", "DrawModel" }) do
		c[m] = function() end
	end
	c.LookupSequence = function() return 1 end
	c.SequenceDuration = function() return 1 end
	c.Remove = function(s) s.gone = true; removed = removed + 1 end
	return c
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = { Log = function() end, IsSora = function(p) return p.sora end }
dofile("addon/kh2sora/lua/kh2sora/cl_standin.lua")

local function newPly()
	local p = { sora = true, alive = true, shadow = true }
	p.GetModel = function() return "models/kh2sora/sora_body.mdl" end
	p.DrawShadow = function(s, on) s.shadow = on end
	p.GetVelocity = function() return { Length2D = function() return 0 end } end
	p.IsOnGround = function() return true end
	p.Alive = function(s) return s.alive end
	p.GetPos = function() return { 0, 0, 0 } end
	p.EyeAngles = function() return { y = 0 } end
	p.GetRagdollEntity = function() return nil end
	return p
end

check.run("the ERROR shadow stays off after GMod turns it on again (respawn)", function()
	local p = newPly()
	world = { p }
	check.eq(hooks.PrePlayerDraw(p), true, "his own body is not drawn")
	check.eq(p.shadow, false, "off with the first stand-in frame")
	p.alive = false
	hooks.Think(); hooks.PrePlayerDraw(p)
	p.alive, p.shadow = true, true -- the respawn
	hooks.Think(); hooks.PrePlayerDraw(p)
	check.eq(p.shadow, false, "off again")
end)

check.run("leaving Sora gives him his shadow back and removes the stand-in", function()
	local p = newPly()
	world = { p }
	hooks.PrePlayerDraw(p)
	local n = removed
	p.sora = false
	hooks.Think()
	check.eq(p.shadow, true)
	check.eq(removed, n + 1)
	check.eq(hooks.PrePlayerDraw(p), nil, "GMod draws him")
	check.eq(p.shadow, true)
end)

check.run("Twilight Town: the stand-in is drawn in his ground's colour (cl_townsky.lua), and the light goes off again", function()
	local p, lit, seen = newPly(), false, nil
	world = { p }
	local make = _G.ClientsideModel
	_G.ClientsideModel = function() local c = make() c.DrawModel = function() seen = lit end return c end
	KH2Sora.TownLight, KH2Sora.TownUnlight = function(e) check.eq(e, p) lit = true return true end, function() lit = false end
	check.eq(hooks.PrePlayerDraw(p), true) check.eq(seen, true) check.eq(lit, false)
	lit, _G.ClientsideModel = true, function() return nil end -- cl_townsky.lua's own hook came first
	world = { newPly() } p = world[1]
	check.eq(hooks.PrePlayerDraw(p), true) check.eq(lit, false, "no stand-in could be made")
	KH2Sora.TownLight, KH2Sora.TownUnlight, _G.ClientsideModel = nil, nil, make
end)
