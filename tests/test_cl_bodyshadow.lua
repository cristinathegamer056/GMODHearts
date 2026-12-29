-- cl_bodyshadow.lua with the real cl_parts.lua's rules for whom he plays, under GMod stubs: who casts, with what, and that GMod's own comes back on every way out (D-FX-60)
local check = require("lib.check")
local Body = require("kh2sora.core.bodyshadow")

check.run("who casts", function()
	local function who(t)
		local c = { on = true, alive = true, look = true }
		for k, v in pairs(t or {}) do c[k] = v end
		return Body.who(c)
	end
	check.eq(who(), "ours"); check.eq(who({ form = "valor" }), "ours"); check.eq(who({ form = "anti" }), "none", "KH2 gives Anti Form none")
	for _, k in ipairs({ "standin", "arena", "town", "foreign", "dormant", "nodraw", "first" }) do check.eq(who({ [k] = true }), nil, k) end
	for _, k in ipairs({ "on", "alive", "look" }) do check.eq(who({ [k] = false }), nil, k) end
	check.eq(who({ form = "anti", arena = true }), nil)
end)

-- ------------------------------------------------------------------ the glue
local hooks, made, logs, players, me, setting, refuse = {}, {}, {}, {}, nil, true, nil
_G.NULL = { gone = true }
_G.IsValid = function(e) return e ~= nil and e.gone ~= true end
_G.RENDERGROUP_OPAQUE, _G.EF_BONEMERGE, _G.EF_NOSHADOW = 7, 1, 16
_G.Vector, _G.Angle = function(x, y, z) return { x, y, z } end, function(p, y, r) return { p, y, r } end
_G.hook = { Add = function(n, id, f) hooks[n] = f end }
_G.player = { GetAll = function() return players end }
_G.LocalPlayer = function() return me end
_G.SysTime, _G.RealTime = os.clock, os.clock
_G.CreateClientConVar = function() return { GetBool = function() return setting end } end
_G.GetConVar = function() return nil end
local errors = {}
_G.ErrorNoHalt = function(m) errors[#errors + 1] = m end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local function entity(e)
	e.fx, e.casts, e.size = e.fx or {}, e.casts or false, 1
	function e:DrawShadow(on) self.fx[EF_NOSHADOW] = not on or nil end
	function e:CreateShadow() self.casts = self.fx[EF_NOSHADOW] == nil end
	function e:DestroyShadow() self.casts, self.taken = false, true end
	function e:IsEffectActive(n) return self.fx[n] == true end
	function e:AddEffects(n) self.fx[n] = true end
	function e:GetPos() return self.pos end
	function e:SetPos(p) self.pos = p end
	function e:GetAngles() return self.ang end
	function e:SetAngles(a) self.ang = a end
	function e:GetModelScale() return self.size end
	function e:SetModelScale(n) self.size = n end
	return e
end
_G.ClientsideModel = function(path)
	if refuse and path:find(refuse, 1, true) then return NULL end
	local c = entity({ path = path, skin = 0 })
	for _, n in ipairs({ "SetPlaybackRate", "InvalidateBoneCache", "MarkShadowAsDirty" }) do c[n] = function() end end
	function c:SetParent(p) self.parent = p end
	function c:SetCycle(v) self.cycle = v end
	function c:GetSkin() return self.skin end
	function c:SetSkin(n) self.skin = n end
	function c:GetSequence() return 1 end
	function c:GetModel() return self.path end
	function c:GetModelBounds() return { -10, -10, 0 }, { 10, 10, 60 } end
	function c:GetSequenceInfo() return { bbmin = { -12, -5, 0 }, bbmax = { 5, 5, 66 } } end
	function c:SetupBones() end
	function c:GetHitBoxCount() return 1 end
	function c:GetHitBoxBone() return 3 end
	function c:GetHitBoxBounds() return { -1, -50, -7 }, { 1, 8, 7 } end
	function c:GetBoneMatrix() return setmetatable({}, { __mul = function(_, v) return { v[1] + 20, v[2], v[3] + 30 } end }) end -- (his hand)
	function c:WorldToLocal(v) return v end
	function c:SetRenderBounds(a, b) self.box = { a, b } end
	function c:LookupBone(n) return tonumber(n) end
	function c:ManipulateBoneAngles(i, a) self.bent = self.bent or {} self.bent[i] = a end
	function c:Remove() self.gone = true end
	made[#made + 1] = c
	return c
end
local kind = "keyblade"
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, AnimActive = function(p) return p.sora end,
	Anim = function(p) return p.pick end, ShadowLook = function(p) return p.look end, FormSeq = function(c, p) c.seq = p.seq end, WeaponKind = function() return kind end }
dofile("addon/kh2sora/lua/kh2sora/cl_bodyshadow.lua")
local function sora(i, look)
	local p = entity({ sora = true, alive = true, seen = true, casts = true, pos = { 9, 9, 9 }, ang = "turned" })
	p.pick = { seq = "run", cycle = 0.25, draw_org = { 1, 2, 3 } }
	p.look = look or { body = "roxas_body", parts = { "own", "kb" }, skins = { 0, 0 }, blades = { false, true } }
	function p:EntIndex() return i end
	function p:Alive() return self.alive end
	function p:IsDormant() return self.dormant == true end
	function p:GetNoDraw() return false end
	function p:ShouldDrawLocalPlayer() return self.seen end
	function p:GetRenderAngles() return self.ang end
	function p:HasBoneManipulations() return self.posed ~= nil end
	function p:GetBoneCount() return 3 end
	function p:GetBoneName(b) return tostring(b) end
	function p:GetManipulateBoneAngles(b) return self.posed[b] end
	return p
end
local function live() local n, c = 0, 0 for _, m in ipairs(made) do if not m.gone then n = n + 1 if m.casts then c = c + 1 end end end return n, c end
local function start(...) made, logs, players = {}, {}, { ... } me = players[1] end
local function frame() hooks.PreRender() end

check.run("Roxas: his body, hair and Keyblade cast one shadow where he is drawn, GMod's own is off; nothing of it is ever drawn", function()
	local p = sora(1)
	start(p); frame()
	check.eq(#made, 3); check.eq(p.casts, false)
	local b = made[1]
	check.eq(b.path, "roxas_body"); check.eq(b.parent, nil, "a root of its own"); check.eq(made[2].parent, b); check.eq(made[3].parent, b); check.eq(b.pos[1], 1); check.eq(b.pos[2], 2); check.eq(math.abs(b.pos[3] - 3) < 0.02, true); check.eq(b.ang, "turned")
	for _, c in ipairs(made) do check.eq(c.casts, true, c.path); check.eq(type(c.RenderOverride), "function"); check.eq(c.seq, "run"); check.eq(c.cycle, 0.25) end
	for _ = 1, 5 do frame() end
	check.eq(#made, 3, "made once"); check.eq(#logs, 1)
	p:DrawShadow(true) p:CreateShadow() -- the server's word on his effects, a respawn
	frame(); check.eq(p.casts, false, "off again in the next picture")
	-- seen in the game (2026-12-28): a Keyblade's shadow that was taken away never came back on the same model: so a new one each time it is drawn again
	p.look.parts[2] = nil
	frame(); check.eq(live(), 2, "the Keyblade is put away"); check.eq(made[3].gone, true)
	p.look.parts[2] = "kb"
	frame(); local n, c = live(); check.eq(n, 3); check.eq(c, 3); check.eq(made[#made].path, "kb"); check.eq(made[#made].parent.gone, nil)
	for _, m in ipairs(made) do check.eq(m.taken, nil, "none of ours is ever switched off and on") end
end)

check.run("the engine measures the room again only for one that moved: a new room moves the undrawn root by a hair, the same room does not", function()
	local p = sora(1)
	start(p); frame()
	local b, hand = made[1], 20
	made[3].GetBoneMatrix = function() return setmetatable({}, { __mul = function(_, v) return { v[1] + hand, v[2], v[3] + 30 } end }) end
	local at = b.pos[3]
	frame(); check.eq(b.pos[3], at, "nothing new"); hand = 20.5; frame(); check.eq(b.pos[3], at, "within the step of 4")
	hand = 40; frame(); check.eq(b.pos[3] ~= at, true); check.eq(math.abs(b.pos[3] - at) < 0.02, true); check.eq(b.box[2][1], 44)
	at = b.pos[3]; frame(); check.eq(b.pos[3], at, "and stays there")
end)

check.run("the shadow's room holds the whole Keyblade as it is held, and his move; without a Keyblade the move alone", function()
	local p = sora(1)
	start(p); frame()
	local b = made[1].box
	check.eq(table.concat(b[1], " ") .. " / " .. table.concat(b[2], " "), "-12 -52 0 / 24 12 68")
	p.look.parts[2] = nil; frame()
	b = made[#made - 1].box
	check.eq(table.concat(b[1], " ") .. " / " .. table.concat(b[2], " "), "-12 -12 0 / 12 12 68", "and the move's own box was not changed")
end)

check.run("Roxas' jacket and hair hang in the shadow as on the drawn model, not by springs of their own", function()
	local M = {}; M.__index = M; M.__mul = function(a, b) return setmetatable({ a[1] + b[1] }, M) end -- (a place on a line stands for a matrix)
	function M:GetInverse() return setmetatable({ -self[1] }, M) end
	local function at(x) return setmetatable({ x }, M) end
	local names = { [3] = "b068", [7] = "rx00", [8] = "rx01" }
	local function bones(c, set)
		c.m, c.put = set, {}
		function c:LookupBone(n) for i, s in pairs(names) do if s == n then return i end end end
		function c:GetBoneName(i) return names[i] end
		function c:GetBoneParent(i) return ({ [7] = 3, [8] = 7, [3] = -1 })[i] end
		function c:GetBoneMatrix(i) return self.m[i] end
		function c:SetBoneMatrix(i, v) self.put[i] = v[1] end
	end
	local real, cb = _G.ClientsideModel, {}
	_G.ClientsideModel = function(path)
		local c = real(path)
		if path == "own" then bones(c, { [3] = at(50), [7] = at(90), [8] = at(99) }); c.AddCallback = function(_, n, f) cb[#cb + 1] = f end end
		return c
	end
	local p, moves, swing = sora(1), {}, {}
	bones(moves, { [3] = at(10), [7] = at(12), [8] = at(15) }); bones(swing, { [3] = at(20), [7] = at(21), [8] = at(27) })
	p.look.from = { moves }; start(p); frame(); check.eq(#cb, 1)
	local c = made[2]; cb[1](c); check.eq(c.put[7], 52); check.eq(c.put[8], 55); check.eq(c.put[3], nil, "Sora's own bones: the body's")
	p.look.from[1] = swing; frame(); cb[1](c); check.eq(c.put[7], 51); check.eq(c.put[8], 57)
	c.put, swing.m = {}, {}; cb[1](c); check.eq(next(c.put), nil, "not drawn yet: left alone"); swing.gone = true; cb[1](c)
	_G.ClientsideModel = real
end)

check.run("another look: other models, the old ones gone", function()
	local p = sora(1)
	start(p); frame()
	p.look = { body = "valor_body", parts = { "valor_hair" }, skins = { 2 }, blades = { false, true }, form = "valor" }
	frame()
	check.eq(#made, 5); check.eq(live(), 2); check.eq(made[4].path, "valor_body"); check.eq(made[5].skin, 2); check.eq(p.casts, false)
	p.look = { body = "anti_body", parts = {}, skins = {}, blades = { false, true }, form = "anti" }
	frame(); check.eq(live(), 0); check.eq(p.casts, false, "Anti: none at all")
	made[#made + 1] = nil
end)

check.run("every way out gives GMod's own back and leaves nothing", function()
	local ways = {
		dead = function(p) p.alive = false end, class = function(p) p.sora = false end, setting = function() setting = false end, first = function(p) p.seen = false end,
		arena = function() KH2Sora.ArenaDraw = true end, town = function() KH2Sora.TownLight = true end, sight = function(p) p.dormant = true end, parts = function(p) p.look = nil end,
		standin = function() KH2Sora.StandIn = function() return true end end,
	}
	for name, out in pairs(ways) do
		local p = sora(1)
		start(p); frame(); check.eq(live(), 3, name)
		out(p); frame()
		check.eq(live(), 0, name); check.eq(p.casts, true, name .. ": GMod's own is back"); check.eq(p.fx[EF_NOSHADOW], nil, name)
		setting, KH2Sora.ArenaDraw, KH2Sora.TownLight, KH2Sora.StandIn = true, nil, nil, nil
	end
	local p = sora(1)
	start(p); frame(); hooks.EntityRemoved(p); p.gone = true; players = {}; frame()
	check.eq(live(), 0, "he left")
end)

check.run("a model that is lost is made anew; one the engine does not make: GMod's own, asked once; a mistake: his alone", function()
	local p = sora(1)
	start(p); frame(); made[2].gone = true; frame()
	check.eq(live(), 3); check.eq(#made, 6)
	refuse = "nokb"
	local q = sora(2, { body = "b", parts = { "own", "nokb" }, skins = { 0, 0 }, blades = { false, true } })
	start(q); for _ = 1, 4 do frame() end
	check.eq(#made, 2, "tried once"); check.eq(live(), 0); check.eq(q.casts, true)
	refuse = nil
	local r, s = sora(3), sora(4)
	r.GetRenderAngles = function() error("odd") end
	start(r, s); for _ = 1, 3 do frame() end
	check.eq(#errors, 1); check.eq(r.casts, true); check.eq(s.casts, false); check.eq(live(), 3)
end)

check.run("three players; somebody else took a shadow away: it stays away; a gun's pose goes along and back", function()
	local a, b, c = sora(1), sora(2), sora(3)
	c:DrawShadow(false) c:DestroyShadow()
	start(a, b, c); frame()
	check.eq(live(), 6); check.eq(c.casts, false); c.alive = false; frame(); check.eq(c.casts, false, "not ours to give back")
	kind, a.posed = "gun", { [0] = "x", "y", "z" }
	frame(); check.eq(made[1].bent[1], "y"); check.eq(made[4].bent, nil)
	kind = "keyblade"
	frame(); check.eq(made[1].bent[1][1], 0); made[1].bent = nil; frame(); check.eq(made[1].bent, nil, "once")
end)
