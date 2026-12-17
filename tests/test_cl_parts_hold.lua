-- cl_parts.lua 1.0.1: the extra parts stay on another player's Sora after he was out of sight, and lost ones are made anew
local check = require("lib.check")
local hooks, made, logs, players, keyblade = {}, {}, {}, {}, nil
local nop = function() end
_G.NULL = { gone = true }
_G.IsValid = function(e) return e ~= nil and e.gone ~= true end
_G.RENDERGROUP_OPAQUE, _G.EF_BONEMERGE = 7, 1
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.hook = { Add = function(n, id, f) hooks[n] = hooks[n] or {} hooks[n][id] = f end }
_G.timer = { Simple = nop }
_G.render = { GetRenderTarget = function() return nil end }
_G.player = { GetAll = function() return players end }
_G.file = { Exists = function() return true end }
_G.util = { IsValidModel = function() return true end }
_G.LocalPlayer = function() return nil end
_G.SysTime, _G.CurTime, _G.FrameNumber = os.clock, os.clock, function() return 1 end
_G.GetConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end
_G.CreateClientConVar = _G.GetConVar
_G.ErrorNoHalt = function(m) error(m, 0) end
string.GetFileFromFilename = function(p) return p end
table.Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
_G.ClientsideModel = function(path)
	local c = { path = path, fx = 0, drawn = 0, sets = 0 }
	c.GetModel = function() return path end
	c.SetParent = function(_, p) c.sets = c.sets + 1 c.parent = IsValid(p) and p or nil end
	c.GetParent = function() return c.says or c.parent or NULL end
	c.AddEffects = function(_, e) c.fx = e end
	c.LookupSequence, c.LookupBone = function() return 1 end, nop
	c.DrawModel = function() c.drawn = c.drawn + 1 end
	for _, n in ipairs({ "SetNoDraw", "SetPos", "SetAngles", "SetPlaybackRate", "SetCycle", "ResetSequence", "InvalidateBoneCache", "ManipulateBoneScale" }) do c[n] = nop end
	c.Remove = function() c.gone = true end
	made[#made + 1] = c
	return c
end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, GenLoad = { when = nop, get = nop },
	AnimActive = function(p) return p.sora end, Anim = nop, KbOn = function() return keyblade ~= nil end, HeldKeyblade = function() return keyblade end, KbFallback = nop }
dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
local function ply(i)
	local p = { sora = true }
	p.EntIndex, p.GetPos, p.GetAngles, p.LookupBone = function() return i end, function() return Vector(0, 0, 0) end, function() return Angle(0, 0, 0) end, nop
	p.Alive, p.GetSequence, p.GetCycle, p.GetSequenceName = function() return true end, function() return 1 end, function() return 0 end, function() return "idle" end
	p.ManipulateBoneScale, p.GetRagdollEntity = nop, function() return NULL end
	return p
end
local function think() hooks.Think.kh2sora_parts() end
local function draw(p) hooks.PostPlayerDraw.kh2sora_parts(p, 1) end
local function seen(p, s) hooks.NotifyShouldTransmit.kh2sora_parts(p, s) end
local function fresh(kb) if players[1] then players[1].gone = true think() end keyblade, made, logs = kb, {}, {} local p = ply(2) players = { p } think() draw(p) return p end
local function allOn(p) for _, c in ipairs(made) do if not c.gone and (c.parent ~= p or c.fx ~= 1) then return false end end return true end

check.run("in sight all the time: nothing is put on again", function()
	local p = fresh()
	check.eq(#made, 4) check.eq(allOn(p), true)
	for _ = 1, 5 do think() draw(p) end
	for _, c in ipairs(made) do check.eq(c.sets, 1) end
end)
check.run("parts the engine took off are on him again at the next draw", function()
	local p = fresh()
	for _, c in ipairs(made) do c.parent, c.fx = nil, 0 end
	draw(p)
	check.eq(allOn(p), true) check.eq(logs[#logs], "PARTS rehold ply=2 n=4")
end)
check.run("back in sight: put on again though the engine still names him as the parent, once", function()
	local p = fresh()
	for _, c in ipairs(made) do c.parent, c.says = nil, p end
	seen(p, false) draw(p) check.eq(made[1].parent, nil, "leaving: nothing yet")
	seen(p, true) draw(p) check.eq(allOn(p), true)
	local n = made[1].sets
	draw(p) check.eq(made[1].sets, n)
end)
check.run("another Keyblade than the Kingdom Key too", function()
	local p = fresh("10")
	check.eq(#made, 5)
	made[5].parent = nil
	draw(p) check.eq(made[5].parent, p)
end)
check.run("a part that is gone: all of his are made anew, once", function()
	local p = fresh()
	made[2].gone = true
	think() check.eq(#made, 8) check.eq(made[1].gone, true, "no leftovers")
	draw(p) check.eq(made[6].drawn, 1)
	think() check.eq(#made, 8)
end)
check.run("his death ragdoll keeps the parts too", function()
	local p = fresh()
	local rag = ply(9)
	rag.GetPhysicsObjectCount, rag.IsDormant = function() return 0 end, function(s) return s.dorm end
	p.Alive, p.GetRagdollEntity = function() return false end, function() return rag end
	made = {}
	think()
	check.eq(#made, 3, "no Keyblade") check.eq(allOn(rag), true)
	rag.dorm = true
	for _, c in ipairs(made) do c.parent = nil end
	think() check.eq(made[1].parent, nil, "out of sight: not yet")
	rag.dorm = false
	seen(rag, true) think() check.eq(allOn(rag), true)
	local n = made[1].sets
	think() check.eq(made[1].sets, n)
end)
check.run("somebody who is not Sora: no error", function()
	seen({}, true)
	check.eq(true, true)
end)
