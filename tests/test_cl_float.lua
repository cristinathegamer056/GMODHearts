-- cl_float.lua (D-BOSS-89 to 91) under small GMod stubs: what is drawn, the hidden ragdoll, and whose picture the dead player sees.
local check = require("lib.check")
local hooks, logs, now, frame, models, me = {}, {}, 100, 0, {}, nil
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__unm = function(a) return Vector(-a.x, -a.y, -a.z) end
function V:DistToSqr(b) return (self.x - b.x) ^ 2 + (self.y - b.y) ^ 2 + (self.z - b.z) ^ 2 end
_G.Angle = function(p, y, r) return { p = p or 0, y = y or 0, r = r or 0 } end
_G.LerpVector = function(k, a, b) return Vector(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k) end
_G.LerpAngle = function(k, a, b) return Angle(0, a.y + (b.y - a.y) * k, 0) end
_G.CLIENT, _G.SERVER = true, false
_G.CurTime, _G.RealTime, _G.FrameNumber = function() return now end, function() return now end, function() return frame end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.CreateClientConVar = function(n, d, keep, info) if n == "kh2sora_float" then check.eq(d, "1"); check.eq(keep and info, true) end end
_G.GetConVar = function() return nil end
_G.GetConVarNumber = function(n) return n == "sensitivity" and 1 or 0.022 end
_G.OBS_MODE_NONE, _G.OBS_MODE_DEATHCAM, _G.RENDERGROUP_OPAQUE, _G.EF_BONEMERGE, _G.MASK_SOLID_BRUSHONLY = 0, 1, 7, 1, 2
_G.ErrorNoHalt = function(s) error(s) end
local floorZ, water = 0, false
_G.util = { TraceHull = function() return { Fraction = 1, StartSolid = false } end,
	TraceLine = function(t)
		local a, b = t.start.z, t.endpos.z
		return { Fraction = a > floorZ and b < floorZ and (a - floorZ) / (a - b) or 1, StartSolid = false }
	end, PointContents = function() return water and 32 or 0 end }
_G.CONTENTS_WATER, _G.MATERIAL_QUADS, _G.CreateMaterial = 32, 7, function(n) return n end
_G.bit = _G.bit or require("bit")
local net = { n = 0, dark = 0, z = {} } -- the shadow drawn
_G.render = { SetMaterial = function(m) net.mat = m end }
_G.mesh = { Begin = function(_, n) net.quads, net.open, net.v = n, true, 0 end, Position = function(v) net.last = v; net.z[#net.z + 1] = v.z end,
	Color = function(r, g, b, a) check.eq(r + g + b, 0); net.dark = math.max(net.dark, a); if a > 100 then net.at = net.last end end, TexCoord = function() end,
	AdvanceVertex = function() net.v = net.v + 1 end, End = function() net.open = false; check.eq(net.v, net.quads * 4) end }
_G.LocalPlayer = function() return me end
_G.EyePos, _G.EyeAngles = function() return Vector(-120, 0, 60) end, function() return Angle(10, 0, 0) end
local gm = { calls = 0 }
function gm:CalcView(_, origin, angles, fov) self.calls = self.calls + 1; return self.own or { origin = origin, angles = angles, fov = fov } end
_G.gmod = { GetGamemode = function() return gm end }
local BODY, seqs = "models/kh2sora/sora_body.mdl", { floating = 7, floating_b16 = 8, run = 3 }
local function thing(model)
	local c = { model = model, drawn = 0, set = {} }
	function c:SetNoDraw(b) self.nodraw = b end
	function c:GetNoDraw() return self.nodraw == true end
	function c:SetPlaybackRate() end
	function c:SetCycle(v) self.cycle = v end
	function c:SetSkin(n) self.skin = n end
	function c:LookupSequence(n) return seqs[n] or -1 end
	function c:ResetSequence(id) self.seq = id; self.set[#self.set + 1] = id end
	function c:GetSequence() return self.seq end
	function c:SetParent(p) self.parent = p end
	function c:AddEffects() end
	function c:SetPos(v) self.pos = v end
	function c:GetPos() return self.pos or Vector() end
	function c:SetAngles(v) self.ang = v end
	function c:GetAngles() return self.ang or Angle() end
	function c:InvalidateBoneCache() end
	function c:SetupBones() self.bones = true end
	function c:LookupBone(n) return n end
	function c:GetBoneMatrix() return { GetTranslation = function() return self.pos or Vector() end } end
	function c:DrawModel() self.drawn = self.drawn + 1 end
	function c:GetModel() return self.model end
	function c:DrawShadow(b) self.shadow = b end
	function c:Remove() self.removed = true end
	return c
end
local refuse
_G.ClientsideModel = function(m) if refuse and m:find(refuse, 1, true) then return nil end; local c = thing(m); models[#models + 1] = c; return c end
local look = { mdls = { "models/kh2sora/sora_hair.mdl", "models/kh2sora/sora_coat.mdl" }, name = "run", cycle = 0.4, char = "sora" }
local char = "sora"
local missing = {}
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function() return true end, HasFile = function(p) return not missing[p] end,
	DeathLook = function() local o = {}; for k, v in pairs(look) do o[k] = v end; return o end, LookOf = function() return char end, HideBody = function(c) c.hidden = true end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
local function load() assert(loadfile("addon/kh2sora/lua/kh2sora/cl_float.lua"))() end
load()
local function player()
	local p = { alive = true, mode = OBS_MODE_NONE, rag = nil }
	function p:Alive() return self.alive end
	function p:GetObserverMode() return self.mode end
	function p:GetViewEntity() return self.eye or self end
	function p:GetRagdollEntity() return self.rag end
	return p
end
local function float(p, o)
	local e = thing(BODY)
	e.pos, e.ang = Vector(0, 0, 18), Angle(0, 0, 0)
	local nw = { Ply = p, From = Vector(0, 0, 0), T0 = now, FromYaw = 0, Cut = false }
	for k, v in pairs(o or {}) do nw[k] = v end
	for k in pairs(nw) do e["Get" .. k] = function() return nw[k] end end
	KH2Sora.FloatAdd(e)
	return e
end
local function step(dt) now, frame = now + (dt or 1 / 60), frame + 1; hooks["Think/kh2sora_float"]() end
local function calc(origin) return gm.CalcView(gm, me, origin or Vector(1, 2, 3), Angle(4, 5, 0), 90) end
local function scene(o) -- he lives, dies, floats
	models = {}
	me = player(); step()
	me.alive, me.rag = false, thing("rag")
	local e = float(me, o)
	step()
	return e
end

check.run("drawn: body and parts, one frame of his last pose, then the motion with the longest fade; he rises; his ragdoll is hidden", function()
	local e = scene()
	check.eq(#models, 3); check.eq(models[2].parent, models[1]); check.eq(me.rag.nodraw, true); check.eq(me.rag.removed, nil)
	KH2Sora.FloatDraw(e)
	check.eq(models[1].seq, 3, "run, as he was"); check.eq(models[1].cycle, 0.4); check.eq(models[1].pos.z < 1, true)
	step(0.25); KH2Sora.FloatDraw(e)
	for i = 1, 3 do check.eq(models[i].seq, 8, "floating_b16"); check.eq(models[i].drawn, 2) end
	check.eq(models[1].pos.z > 5 and models[1].pos.z < 17, true, "on the way: " .. models[1].pos.z)
	step(2); KH2Sora.FloatDraw(e)
	check.eq(models[1].pos.z, 18); check.eq(#models[1].set, 2, "no new start"); check.near(models[1].cycle, (now - e:GetT0()) * 60 / 300, 1e-6)
	local fl = KH2Sora.FloatOf(me)
	check.eq(fl.body, models[1]); check.eq(fl.pick.base, "floating"); check.eq(fl.skin, nil)
	me.alive = true; check.eq(KH2Sora.FloatOf(me), nil, "alive again before the entity goes"); local n = models[1].drawn; KH2Sora.FloatDraw(e); check.eq(models[1].drawn, n)
	KH2Sora.FloatGone(e); check.eq(models[1].removed and models[3].removed, true)
end)

check.run("after a boss's white, and for one who comes into sight later: at once in the motion", function()
	local e = scene({ Cut = true }); KH2Sora.FloatDraw(e); check.eq(models[1].seq, 7); check.eq(models[1].pos.z, 18); KH2Sora.FloatGone(e)
	e = scene({ T0 = now - 30 }); KH2Sora.FloatDraw(e); check.eq(models[1].seq, 7); check.eq(models[1].pos.z, 18); KH2Sora.FloatGone(e)
end)

check.run("Roxas: his parts on Sora's body, which is not drawn", function()
	local was = look
	look = { mdls = { "models/kh2sora/roxas/sora_body.mdl", "models/kh2sora/roxas/sora_own.mdl" }, skin = "models/kh2sora/roxas/sora_body.mdl", char = "sora" }
	local e = scene(); KH2Sora.FloatDraw(e)
	check.eq(models[1].hidden, true); check.eq(models[1].drawn, 0); check.eq(models[2].drawn, 1); check.eq(KH2Sora.FloatOf(me).skin, models[2])
	KH2Sora.FloatGone(e); look = was
end)

check.run("this PC's build has no such motion, or no Sora: his ragdoll shows, GMod's own view", function()
	logs = {}
	seqs.floating = nil
	local e = scene(); KH2Sora.FloatDraw(e); step()
	check.eq(e.shadow, nil); check.eq(me.rag.nodraw, nil); check.eq(KH2Sora.FloatOf(me), nil); check.eq(#logs, 1); check.eq(calc().origin.x, 1); check.eq(models[1].removed, true)
	seqs.floating = 7; KH2Sora.FloatGone(e)
	missing[BODY] = true
	e = scene(); check.eq(#models, 0); check.eq(me.rag.nodraw, nil); KH2Sora.FloatGone(e)
	missing[BODY] = nil
end)

check.run("a part the engine took: all of him anew", function()
	local e = scene(); KH2Sora.FloatDraw(e)
	models[2].removed = true
	step(); check.eq(#models, 6); check.eq(models[1].removed, true); KH2Sora.FloatDraw(e); check.eq(models[4].drawn, 1)
	KH2Sora.FloatGone(e)
end)

check.run("his view: from his last picture round to him, turned by the mouse; asked twice in a frame = the same picture", function()
	local e = scene()
	local v = calc()
	check.near(v.origin.x, -120, 1); check.near(v.origin.z, 60, 1, "where he looked from")
	check.eq(hooks["InputMouseApply/kh2sora_float"](nil, 0, 0), true)
	for _ = 1, 60 do step(); v = calc() end
	local y0 = v.angles.y
	check.near(math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2 + (v.origin.z - 35) ^ 2), 165, 1)
	hooks["InputMouseApply/kh2sora_float"](nil, 1000, 0)
	step(); v = calc(); check.near((y0 - v.angles.y) % 360, 22, 1e-3, "mouse right looks right")
	local again = calc(); check.eq(again.angles.y, v.angles.y); check.eq(again.origin.x, v.origin.x)
	KH2Sora.FloatGone(e)
end)

check.run("anybody else's view stays: the gamemode's own, spectating, a view entity; back from it with a cut; alive: never", function()
	local e = scene()
	calc()
	gm.own = { origin = Vector(900, 0, 0), angles = Angle(0, 0, 0), fov = 50 }
	step(); check.eq(calc().origin.x, 900); check.eq(hooks["InputMouseApply/kh2sora_float"](nil, 5, 5), nil, "nor the mouse"); gm.own = nil
	for _, how in ipairs({ "chase", "roam" }) do me.mode = how == "chase" and 5 or 6; step(); check.eq(calc().origin.x, 1, how) end
	me.mode = OBS_MODE_DEATHCAM
	step(1); local v = calc(); check.near(math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2 + (v.origin.z - 35) ^ 2), 165, 1, "back: there at once")
	me.eye = thing("camera"); step(); check.eq(calc().origin.x, 1); me.eye = nil
	step(); check.eq(gm.CalcView(gm, player(), Vector(7, 0, 0), Angle(), 90).origin.x, 7, "another player's")
	me.alive = true; step(); check.eq(calc().origin.x, 1)
	KH2Sora.FloatGone(e)
end)

check.run("one wrapper however often: loaded again, or the gamemode's function set anew", function()
	local e = scene()
	gm.calls = 0; calc(); check.eq(gm.calls, 1)
	load(); KH2Sora.FloatAdd(e); step(); gm.calls = 0; calc(); check.eq(gm.calls, 1, "loaded again")
	local fresh = 0
	gm.CalcView = function(_, _, o, a, f) fresh = fresh + 1; return { origin = o, angles = a, fov = f } end
	step(); local v = calc(); check.eq(fresh, 1); check.eq(v.origin.x ~= 1, true, "still his view")
	KH2Sora.FloatGone(e)
end)

check.run("three float at once: each its own", function()
	me = player(); step()
	local ps, es = { me, player(), player() }, {}
	for i, p in ipairs(ps) do p.alive, p.rag = false, thing("rag"); es[i] = float(p) end
	step()
	for i, p in ipairs(ps) do check.eq(KH2Sora.FloatOf(p).ent, es[i]); check.eq(p.rag.nodraw, true) end
	for _, e in ipairs(es) do KH2Sora.FloatGone(e) end
end)

check.run("he floats no more while he is dead (a map cleanup): his ragdoll shows again; in his next life it stays hidden", function()
	local e = scene(); check.eq(me.rag.nodraw, true)
	KH2Sora.FloatGone(e); step(); check.eq(me.rag.nodraw, false)
	e = scene(); KH2Sora.FloatGone(e); me.alive = true; step(); check.eq(me.rag.nodraw, true)
end)

check.run("an error in his drawing: said once, his ragdoll shows, no body left", function()
	local said = 0
	local real = ErrorNoHalt
	_G.ErrorNoHalt = function() said = said + 1 end
	for _ = 1, 2 do
		local e = scene()
		models[2].DrawModel = function() error("bad model") end
		KH2Sora.FloatDraw(e); step(); KH2Sora.FloatDraw(e); step()
		check.eq(me.rag.nodraw, false); check.eq(KH2Sora.FloatOf(me), nil); for _, c in ipairs(models) do check.eq(c.removed, true) end
		KH2Sora.FloatGone(e)
	end
	_G.ErrorNoHalt = real
	check.eq(said, 1)
end)

check.run("he died in a motion only a Drive Form has: at once in the floating one, no frame of idle", function()
	local was = look.name
	look.name = "a334"
	local e = scene(); KH2Sora.FloatDraw(e); check.eq(models[1].seq, 7); step(); KH2Sora.FloatDraw(e); check.eq(#models[1].set, 1)
	KH2Sora.FloatGone(e); look.name = was
end)

check.run("another character while he lies there, or his name comes late: made anew", function()
	local e = scene(); KH2Sora.FloatDraw(e)
	char, look.char = "roxas", "roxas"
	step(); check.eq(models[1].removed, true); check.eq(#models, 6); step(); check.eq(#models, 6)
	KH2Sora.FloatGone(e); char, look.char = "sora", "sora"
end)

check.run("a costume, and another one while he floats: four parts of it, one body, once", function()
	local was, W = look.mdls, "models/kh2sora/costume/%s/sora_%s.mdl"
	local function wear(k) char, look.char, look.mdls, look.skin = k, k, {}, W:format(k, "body"); for i, part in ipairs({ "body", "fingers", "hair", "coat" }) do look.mdls[i] = W:format(k, part) end end
	wear("wi")
	local e = scene(); KH2Sora.FloatDraw(e)
	check.eq(#models, 5); check.eq(KH2Sora.FloatOf(me).skin, models[2]); check.eq(models[1].hidden, true, "his own body")
	wear("nm"); step(); step(); check.eq(#models, 10)
	for i = 1, 10 do check.eq(models[i].removed == true, i <= 5, tostring(i)) end
	char, look.char, look.mdls, look.skin = "sora", "sora", was, nil
	step(); for i = 6, 10 do check.eq(models[i].removed, true) end
	KH2Sora.FloatGone(e)
end)

check.run("Sora floats in a Drive Form's clothes: his parts wear them, not the hidden body; one refused: normal Sora, undressed", function()
	local was = look.mdls
	KH2Sora.OutfitDress = function(c, l) c.dressed = l end
	local function worn() local o = {}; for i, m in ipairs(models) do if not m.removed then o[#o + 1] = m.dressed or "-" end end; return table.concat(o, " ") end
	char, look.char, look.skin, look.plain, look.mdls = "valor", "valor", BODY, was, { BODY }; for i, part in ipairs({ "fingers", "hair", "coat" }) do look.mdls[i + 1] = "models/kh2sora/sora_" .. part .. ".mdl" end
	local e = scene(); KH2Sora.FloatDraw(e); check.eq(worn(), "- valor valor valor valor"); check.eq(models[1].hidden, true); KH2Sora.FloatGone(e)
	refuse = "sora_fingers"; e = scene(); KH2Sora.FloatDraw(e); check.eq(worn(), "- - -"); KH2Sora.FloatGone(e)
	refuse, char, look.char, look.mdls, look.skin, look.plain, KH2Sora.OutfitDress = nil, "sora", "sora", was, nil, nil, nil
end)

check.run("Roxas floats in a Drive Form's clothes: a skin of his parts, not of the hidden body; another one meanwhile", function()
	local was, skins = look.mdls, function() local o = {}; for i, m in ipairs(models) do o[i] = m.skin or 0 end; return table.concat(o, " ") end
	look.mdls, look.skin = { "models/kh2sora/roxas/sora_body.mdl", "models/kh2sora/roxas/sora_own.mdl" }, "models/kh2sora/roxas/sora_body.mdl"
	char, look.char = "roxas", "roxas"
	local n = 1; KH2Sora.OutfitSkin = function() return n end
	local e = scene(); KH2Sora.FloatDraw(e); check.eq(skins(), "0 1 1")
	n = 6; step(); check.eq(skins(), "0 6 6"); check.eq(#models, 3); n = 0; step(); check.eq(skins(), "0 0 0")
	KH2Sora.FloatGone(e); char, look.char, look.mdls, look.skin, KH2Sora.OutfitSkin = "sora", "sora", was, nil, nil
end)

check.run("one of a costume's models is refused while he floats: all of normal Sora", function()
	local was, W = look.mdls, "models/kh2sora/costume/wi/sora_%s.mdl"
	char, look.char, look.skin, look.plain = "wi", "wi", W:format("body"), was
	look.mdls = {}; for i, part in ipairs({ "body", "fingers", "hair", "coat" }) do look.mdls[i] = W:format(part) end
	refuse = "wi/sora_hair"
	local e = scene(); KH2Sora.FloatDraw(e)
	local left = {}; for _, m in ipairs(models) do if not m.removed then left[#left + 1] = m.model end end
	check.eq(table.concat(left, " "), BODY .. " " .. table.concat(was, " ")); check.eq(models[1].hidden, nil, "his own body is drawn"); check.eq(KH2Sora.FloatOf(me).skin, nil)
	refuse, char, look.char, look.mdls, look.skin, look.plain = nil, "sora", "sora", was, nil, nil
	KH2Sora.FloatGone(e)
end)

check.run("an addon puts its own CalcView round ours between two deaths: still his view, and the mouse turns it", function()
	local e = scene(); calc(); KH2Sora.FloatGone(e)
	local inner = gm.CalcView
	gm.CalcView = function(self, ...) return inner(self, ...) end
	e = scene()
	local v = calc()
	for _ = 1, 60 do step(); v = calc() end
	check.near(math.sqrt(v.origin.x ^ 2 + v.origin.y ^ 2 + (v.origin.z - 35) ^ 2), 165, 1, "he got there")
	local y0 = v.angles.y
	check.eq(hooks["InputMouseApply/kh2sora_float"](nil, 1000, 0), true); step(); v = calc()
	check.near((y0 - v.angles.y) % 360, 22, 1e-3)
	KH2Sora.FloatGone(e)
end)

check.run("his shadow: soft, on the floor under him; none high in the air, in water, or on a PC that cannot show him", function()
	local function look_at() net = { dark = 0, z = {} }; local e = scene({ Cut = true }); KH2Sora.FloatDraw(e); step(); KH2Sora.FloatDraw(e); KH2Sora.FloatGone(e) return net end
	local n = look_at()
	check.eq(n.quads > 4, true); check.eq(n.open, false); check.eq(n.dark > 60 and n.dark <= 115, true, "dark " .. n.dark)
	for _, z in ipairs(n.z) do check.near(z, 0.4, 1e-6) end
	check.eq(math.abs(n.at and n.at.x or 0) < 20, true)
	local near = n.dark
	floorZ = -60; n = look_at(); check.eq(n.dark > 0 and n.dark < near, true, "lighter from higher up")
	floorZ = -300; check.eq(look_at().quads, nil); floorZ = 0
	water = true; check.eq(look_at().quads, nil); water = false
	seqs.floating = nil; check.eq(look_at().quads, nil); seqs.floating = 7
end)

check.run("Roxas: hair and clothes by KH2's own Game Over motion of him, his face too; a build from before it: physics", function()
	local was = look
	local MOVES = "models/kh2sora/roxas/sora_moves.mdl"
	look = { mdls = { "models/kh2sora/roxas/sora_body.mdl", "models/kh2sora/roxas/sora_fingers.mdl", "models/kh2sora/roxas/sora_own.mdl" },
		skin = "models/kh2sora/roxas/sora_body.mdl", moves = MOVES, name = "run", cycle = 0, char = "sora" }
	local function has(path) for _, m in ipairs(models) do if m.model == path and not m.removed then return m end end end
	local OWN = look.mdls[3]
	local e = scene(); KH2Sora.FloatDraw(e); step(); KH2Sora.FloatDraw(e)
	check.eq(has(OWN), nil, "not the one with physics"); local m, fl = has(MOVES), KH2Sora.FloatOf(me)
	check.eq(fl.pick.base, "floating_rx"); check.eq(#fl.list, 4)
	check.eq(m.parent, fl.body); check.eq(m.seq, 8); check.eq(m.drawn, 2); check.near(m.cycle, fl.body.cycle, 1e-9, "in step with his body")
	KH2Sora.FloatGone(e); check.eq(has(MOVES), nil)
	local make = ClientsideModel
	local function without(gone)
		_G.ClientsideModel = function(p) local c = make(p); if p == MOVES then c.LookupSequence = function(_, n) return not gone[n] and seqs[n] or -1 end end return c end
	end
	without({ run = true }); e = scene(); KH2Sora.FloatDraw(e); check.eq(has(MOVES).seq, 7, "KH2 has not that last move for him: straight to the floating one"); KH2Sora.FloatGone(e)
	without({ floating = true, floating_b16 = true }); e = scene(); KH2Sora.FloatDraw(e)
	check.eq(has(MOVES), nil); check.eq(has(OWN).drawn, 1); check.eq(KH2Sora.FloatOf(me).pick.base, "floating"); KH2Sora.FloatGone(e)
	_G.ClientsideModel = make
	look.mdls, look.skin = {}, nil
	e = scene(); KH2Sora.FloatDraw(e); check.eq(#KH2Sora.FloatOf(me).list, 1); KH2Sora.FloatGone(e)
	for _, c in ipairs(models) do check.eq(c.removed, true, "no parts listed: nothing is left behind, " .. c.model) end
	look = was
end)

check.run("D-BOSS-657: he comes down from where he was beaten, in the motion from the first picture on; and no body where a scene shows one Sora", function()
	local e = scene({ Cut = true, From = Vector(0, 0, 318), Fall = 2 }); KH2Sora.FloatDraw(e); check.eq(models[1].seq, 7); check.eq(models[1].pos.z > 300, true)
	step(1); KH2Sora.FloatDraw(e); check.near(models[1].pos.z, 168, 5); step(1.1); KH2Sora.FloatDraw(e); check.eq(models[1].pos.z, 18); KH2Sora.FloatGone(e)
end)

check.run("D-BOSS-688: the arena is gone: from there down to the map's ground in half a second, his shadow with him; before: as he was", function()
	net = { dark = 0, z = {} }; local e = scene({ Cut = true, RestBy = 17.5, Rest = 0 }); KH2Sora.FloatDraw(e); check.eq(models[1].pos.z, 18)
	local t = CurTime(); e.GetRest = function() return t end; local high = net.dark; net = { dark = 0, z = {} }; KH2Sora.FloatDraw(e); check.eq(models[1].pos.z, 18); step(0.25); KH2Sora.FloatDraw(e); check.near(models[1].pos.z, 18 - 8.75, 0.5)
	step(0.3); KH2Sora.FloatDraw(e); check.near(models[1].pos.z, 0.5, 1e-6); check.eq(high > 0 and net.dark > high, true, "his shadow darker: " .. high .. ", " .. net.dark); step(9); KH2Sora.FloatDraw(e); check.near(models[1].pos.z, 0.5, 1e-6); KH2Sora.FloatGone(e)
end)

-- ------------------------------------------------------------------ cl_follow.lua (D-BOSS-689)
local follow = { all = {}, boss = nil, drawn = {}, scene = nil, z = nil }
local function followOn()
	_G.player = { GetAll = function() return follow.all end }
	_G.input, _G.gui = { LookupBinding = function() return "SPACE" end }, nil
	_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
	_G.surface = setmetatable({ GetTextSize = function(s) return #s * 9, 18 end, DrawText = function(s) follow.drawn[#follow.drawn + 1] = s end }, { __index = function() return function() end end })
	gm.IsSandboxDerived = true
	KH2Sora.BossFallen = function(p) return p == me and follow.boss and not follow.boss.removed and follow.boss or nil end
	KH2Sora.BossBody = function(p, b) return p.fights == b end
	KH2Sora.BossScene = function(p) return p == follow.scene and 10 or nil end
	KH2Sora.DownT0 = function(p) return p.down or 0 end
	KH2Sora.BossPlace = function(b) return b.pos, 0 end
	KH2Sora.BossRoomEye = function(b, look, eye) check.eq(b, follow.boss); return Vector(math.max(-900, math.min(900, eye.x)), math.max(-900, math.min(900, eye.y)), eye.z) end
	local before = {}
	for k in pairs(hooks) do before[k] = true end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_follow.lua"))()
	for k in pairs(hooks) do check.eq(before[k] or k == "HUDPaint/kh2sora_follow", true, "a hook of his keys or his command: " .. k) end
end
local function friend(x, y)
	local p = player()
	p.at = Vector(x, y, 0)
	function p:GetPos() return self.at end
	function p:IsDormant() return self.dormant == true end
	p.fights = follow.boss
	follow.all[#follow.all + 1] = p
	return p
end
local function line() follow.drawn = {}; hooks["HUDPaint/kh2sora_follow"](); return follow.drawn[1] end
local function watch(o) -- he has been beaten: his body comes down in 1 s
	follow.boss, follow.all, follow.scene = { pos = Vector(0, 0, 0) }, {}, nil
	local e = scene(o or { Cut = true, From = Vector(0, 0, 118), Fall = 1 })
	function me:GetPos() return Vector(0, 0, 0) end
	follow.all[1] = me
	return e
end
local function go(s) local v; for _ = 1, math.floor(s * 60 + 0.5) do step(); v = calc() end return v end
local function apart(a, b) return math.sqrt(a:DistToSqr(b)) end

check.run("D-BOSS-689: his body comes down, then his view goes softly behind a friend who fights, the boss before him; with the line how to go back; alive again: nothing of it in the same picture", function()
	followOn()
	local e = watch(); friend(700, 0)
	local v = go(1.3); check.near(apart(v.origin, Vector(0, 0, 35)), 165, 2, "his own view at first"); check.eq(line(), nil)
	local last = v
	for _ = 1, 150 do step(); v = calc(); check.eq(apart(v.origin, last.origin) < 25, true, "no jump"); last = v end
	check.eq(v.origin.x > 850 and v.origin.x <= 900, true, "behind him, inside the room: " .. v.origin.x); check.near(math.abs(v.angles.y % 360), 180, 1); check.eq(v.drawviewer, false)
	check.eq(calc().origin.x, v.origin.x, "asked twice in a picture")
	KH2Sora.InputDevice = "pad"; check.eq(line(), "Watching the fight. Press any button to go back."); KH2Sora.InputDevice = "keyboard"; check.eq(line(), "Watching the fight. Click or press Space to go back.")
	KH2Sora.OwnCovered = function() return true end; check.eq(line(), nil, "a menu"); KH2Sora.OwnCovered = nil
	KH2Sora.BossIntroHides = function() return true end; check.eq(line(), nil, "a scene on this screen"); KH2Sora.BossIntroHides = nil
	gm.IsSandboxDerived = nil; check.eq(line(), nil, "rounds: he cannot go back"); gm.IsSandboxDerived = true
	check.eq(line() ~= nil, true)
	me.alive = true; check.eq(calc().origin.x, 1); check.eq(line(), nil); check.eq(hooks["InputMouseApply/kh2sora_float"](nil, 5, 5), nil); KH2Sora.FloatGone(e)
end)

check.run("D-BOSS-689: that friend is beaten or leaves: softly to the next; the last one too: it stands still while the boss is there, without the line; the boss gone: his own view", function()
	local e = watch(); local a, b = friend(300, 0), friend(-600, 0)
	local v = go(4); check.eq(v.origin.x > 400, true, "the nearest")
	a.down = CurTime(); local last = v
	for _ = 1, 150 do step(); v = calc(); check.eq(apart(v.origin, last.origin) < 40, true); last = v end
	check.eq(v.origin.x < -700, true, "the next"); check.eq(line() ~= nil, true)
	b.alive = false; v = go(1); check.eq(apart(v.origin, last.origin) < 1, true, "nobody left"); check.eq(line(), nil)
	follow.boss.removed = true; v = go(0.1); check.near(apart(v.origin, Vector(0, 0, 35)), 165, 2); check.eq(line(), nil); KH2Sora.FloatGone(e)
end)

check.run("D-BOSS-689: they have won: he still looks at that friend, no line over the scene; one who is no fighter, or out of this client's sight: not followed", function()
	local e = watch(); local a = friend(300, 0); go(4); check.eq(line() ~= nil, true)
	a.fights, follow.scene = nil, a; local v = go(0.5); check.eq(v.origin.x > 400, true); check.eq(line(), nil); KH2Sora.FloatGone(e)
	e = watch(); friend(300, 0).fights = nil; friend(200, 0).dormant = true; v = go(4); check.near(apart(v.origin, Vector(0, 0, 35)), 165, 2); check.eq(line(), nil); KH2Sora.FloatGone(e)
end)

check.run("D-BOSS-689: a ragdoll by his own choice looks on too; spectating or a camera tool wins; a boss of before, or alone: as it was", function()
	local e = watch(); KH2Sora.FloatGone(e); e.removed = true; friend(300, 0)
	local v = go(4); check.eq(v.origin.x > 400, true); check.eq(line() ~= nil, true)
	me.mode = 6; step(); check.eq(calc().origin.x, 1); step(); step(); step(); check.eq(line(), nil); me.mode = OBS_MODE_NONE
	me.eye = thing("camera"); step(); check.eq(calc().origin.x, 1); me.eye = nil
	e = watch(); friend(300, 0); follow.boss = nil; v = go(4); check.near(apart(v.origin, Vector(0, 0, 35)), 165, 2); check.eq(line(), nil); KH2Sora.FloatGone(e)
end)
