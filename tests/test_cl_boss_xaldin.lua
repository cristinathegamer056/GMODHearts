-- cl_boss.lua with cl_boss_xaldin.lua: his lances drawn as they are seen, one by one, and Sora hidden in his own leap. Made-up gen table (no KH2 data).
local check = require("lib.check")
local Ring = require("lib.bossring")
local now, hooks, cv = 100, {}, { cl_interp = 0.1, cl_interp_ratio = 2, cl_updaterate = 0 }
_G.CreateClientConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end
_G.GetConVar = function(n) return cv[n] and { GetBool = function() return cv[n] ~= 0 end, GetFloat = function() return cv[n] end, GetInt = function() return cv[n] end, GetString = function() return "" .. cv[n] end } or nil end
_G.CurTime, _G.RealTime = function() return now end, function() return now end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
local V = {}; V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
V.DistToSqr = function(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function() end }
_G.game = { SinglePlayer = function() return true end }
_G.file = { Exists = function() return true end }
local blend, seen, colour = 1, {}, true
_G.render = { SetBlend = function(a) blend = a end, OverrideDepthEnable = function() end, OverrideColorWriteEnable = function(on, w) colour = not on or w end }
local function model(path)
	local m = { path = path, bg = {} }
	local function nop() end
	for _, n in ipairs({ "SetPlaybackRate", "SetCycle", "ManipulateBoneScale", "SetupBones", "InvalidateBoneCache", "SetNoDraw", "AddEffects", "SetPos", "SetAngles", "DrawShadow", "SetRenderBounds", "SetRenderOrigin", "SetRenderAngles" }) do m[n] = nop end
	function m:GetModel() return self.path end
	function m:LookupSequence() return 1 end
	function m:LookupBone() end
	function m:SetSequence(i) self.seq = i end
	function m:GetSequence() return self.seq end
	function m:SequenceDuration() return 1 end
	function m:SetParent(p) self.parent = p end
	function m:SetBodygroup(g, v) self.bg[g] = v end
	function m:GetPos() return Vector() end
	function m:GetAngles() return Angle(0, 0, 0) end
	function m:EntIndex() return 90 end
	function m:Remove() self.removed = true end
	function m:DrawModel() if colour then -- what is seen of it: each part that is on, how much
		for g = 0, path:find("_2") and 6 or 0 do if (self.bg[g] or 0) == 0 then seen[#seen + 1] = { path:find("_2") and g + 1 or 0, blend } end end
	end end
	return m
end
_G.ClientsideModel = model
local A, B = "boss/xaldin", "boss/xaldin_2"
local parts = { { { model = A, bodygroup = 0 }, { model = B, bodygroup = 0 } } }
for i = 2, 7 do parts[i] = { { model = B, bodygroup = i - 1 } } end
local GEN = { v = 1, name = "xaldin", motion_sets = {}, motions = { [1] = { len = 60, loop_top = 0 }, [215] = { len = 60, loop_top = 60, ft = { { 26, 10, { 2, 20 } }, { 26, 40, { 1, 0 } } } } },
	captures = { [252] = { len = 24, loop_top = 24, ft = { { 23, 16, { 8 } } } } }, scaleparts = { models = { A, B }, groups = {}, events = {}, soft = {}, sets = {}, parts = parts } }
_G.KH2Sora = { Log = function() end, GenLoad = { read = function(_, rel) if rel == "kh2sora/gen/boss_xaldin.lua" then return GEN, "mine", "own" end return nil, "missing" end } }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()

local function boss(slot, start)
	local e = model("models/kh2sora/boss/xaldin.mdl")
	e.nw = { BossName = "xaldin", MSlot = slot, MSet = 1, MStart = start, MF0 = 0, MSpeed = 1 }
	for n in pairs(e.nw) do e["Get" .. n] = function(s) return s.nw[n] end end
	return Ring.give(e)
end
local function look(e, t) now, seen = t + 0.015, {}; KH2Sora.BossDraw(e); if KH2Sora.BossFaded then KH2Sora.BossFaded() end
	local o = {} for _, s in ipairs(seen) do o[#o + 1] = ("%d:%.2f"):format(s[1], s[2]) end table.sort(o) return table.concat(o, " ") end
local ALL = "0:1.00 1:1.00 2:1.00 3:1.00 4:1.00 5:1.00 6:1.00 7:1.00"

check.run("all of him, each part once; then one lance fades alone; then he is gone and the other lances are not", function()
	local e = boss(1, 100); check.eq(look(e, 100.5), ALL)
	e.nw.MSlot, e.nw.MStart = 215, 101
	check.eq(look(e, 101 + 5 / 60), ALL)
	check.eq(look(e, 101 + 20 / 60), "0:1.00 1:1.00 2:0.50 3:1.00 4:1.00 5:1.00 6:1.00 7:1.00")
	check.eq(look(e, 101 + 35 / 60), "0:1.00 1:1.00 3:1.00 4:1.00 5:1.00 6:1.00 7:1.00")
	check.eq(look(e, 101 + 50 / 60), "3:1.00 4:1.00 5:1.00 6:1.00 7:1.00", "his own model has nothing to show")
end)
check.run("drawn later, after a wall of fire: still only the part that fades", function()
	KH2Sora.BossWallBehind = function() return true end
	local e = boss(1, 200); look(e, 200.5); e.nw.MSlot, e.nw.MStart = 215, 201
	check.eq(look(e, 201 + 20 / 60), "0:1.00 1:1.00 2:0.50 3:1.00 4:1.00 5:1.00 6:1.00 7:1.00")
	check.eq(look(e, 201 + 5 / 60 + 10), "3:1.00 4:1.00 5:1.00 6:1.00 7:1.00")
	KH2Sora.BossWallBehind = nil
end)
check.run("Sora is gone from the middle of his leap's fade; nobody else, no other hold", function()
	local f, b = hooks["PrePlayerDraw/kh2sora_boss_xaldin"], boss(1, 300)
	local p = { cap = 252, GetNW2Int = function(s, _, d) return s.cap or d end }
	local slot, name = 252, "xaldin"
	b.GetBossName = function() return name end
	KH2Sora.BossHold = function() return { boss = b, slot = slot, t0 = 300, len = 24 } end
	now = 300.1; check.eq(f(p), nil); now = 300 + 23 / 60 + 0.05; check.eq(f(p), true)
	p.cap = 0; check.eq(f(p), nil); p.cap = 252; name = "roxas"; check.eq(f(p), nil); name = "xaldin"; slot = 7; check.eq(f(p), nil)
	slot = 252; KH2Sora.PartsOf = p; check.eq(f(p), nil)
end)
