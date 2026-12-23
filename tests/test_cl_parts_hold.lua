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
	c.LookupSequence = function(_, n) return (not path:find("sora_moves") or n:find("^idle") or n:find("^run")) and 1 or -1 end
	c.LookupBone = function(_, n) return path:find("roxas/sora_[om]") and n == "rx00" and 5 or nil end
	c.AddCallback = function(_, n, f) c.cb = f end
	c.SetupBones = function() c.setups = (c.setups or 0) + 1 end
	c.GetBoneMatrix = function() return c.m end
	c.SetBoneMatrix = function(_, b, m) c.put = m end
	c.DrawModel = function() c.drawn = c.drawn + 1 end
	for _, n in ipairs({ "SetNoDraw", "SetPos", "SetAngles", "SetPlaybackRate", "SetCycle", "ResetSequence", "InvalidateBoneCache", "ManipulateBoneScale" }) do c[n] = nop end
	c.GetPos, c.GetAngles = function() return Vector(0, 0, 0) end, function() return Angle(0, 0, 0) end
	c.Remove = function() c.gone = true end
	made[#made + 1] = c
	return c
end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, GenLoad = { when = nop, get = nop },
	AnimActive = function(p) return p.sora end, Anim = nop, KbOn = function() return keyblade ~= nil end, HeldKeyblade = function() return keyblade end, KbFallback = nop,
	CharacterOf = function(p) return p.char or "sora" end, HasFile = function() return true end, HideBody = function(e, on) e.hiddenBody = on end }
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
check.run("Roxas: his parts in the places of the hair and coat, Sora's body not drawn; and back", function()
	local p = ply(3)
	p.char, players = "roxas", { p }
	think(); draw(p)
	check.eq(#made, 5); check.eq(made[5].path, "models/kh2sora/roxas/sora_moves.mdl"); check.eq(made[1].path, "models/kh2sora/roxas/sora_body.mdl"); check.eq(made[4].path, "models/kh2sora/keyblade_kingdomkey.mdl")
	check.eq(p.hiddenBody, true); check.eq(KH2Sora.PartEnt(p, "skin"), made[1]); check.eq(KH2Sora.PartEnt(p, "fingers"), made[2])
	p.char = "sora"
	think()
	check.eq(#made, 9, "made anew"); check.eq(made[1].gone, true); check.eq(made[5].gone, true); check.eq(made[6].path, "models/kh2sora/sora_fingers.mdl")
	check.eq(p.hiddenBody, false); check.eq(KH2Sora.PartEnt(p, "skin"), nil)
	p.gone = true; think()
	players, made, logs = {}, {}, {}
end)
check.run("Roxas: KH2's own hair and clothes where he has the move, physics elsewhere, faded over the move's blend", function()
	for i = #made, 1, -1 do made[i] = nil end
	local now, was, p, name = 10, CurTime, ply(4), "idle"
	_G.CurTime = function() return now end
	_G.LerpVector = function(f, a, b) return a + (b - a) * f end
	p.GetSequenceName = function() return name end
	p.char, players = "roxas", { p }
	think(); draw(p)
	local swing, moves = made[3], made[5]
	local function drawn() local a, b = swing.drawn, moves.drawn; draw(p); return (swing.drawn - a) .. (moves.drawn - b) end
	check.eq(drawn(), "01", "idle: KH2's own"); check.eq(swing.setups, nil, "no fade at the start")
	name = "roll_b8"; check.eq(drawn(), "10", "he has no roll: physics"); check.eq(moves.setups, 1, "the old one's bones for the fade")
	local function num(v) -- a matrix with a number in the place of each vector
		local m = { t = v }
		m.GetForward, m.GetUp, m.GetTranslation = function() return setmetatable({}, { __add = function(a) return a end, __sub = function(a) return a end, __mul = function(a) return a end, __index = { AngleEx = function() return 0 end } }) end, nil, function() return m.t end
		m.GetUp = m.GetForward
		m.SetTranslation, m.SetAngles = function(_, x) m.t = x end, function() end
		return m
	end
	now = 10 + 4 / 60; swing.m, moves.m = num(8), num(0); draw(p); swing.cb(swing); check.eq(math.abs(swing.put.t - 4) < 1e-6, true, "half way after 4 of 8 frames")
	moves.put = nil; moves.cb(moves); check.eq(moves.put, nil, "the one not drawn is left alone")
	now = 11; swing.put = nil; draw(p); swing.cb(swing); check.eq(swing.put, nil, "the fade is over")
	name = "run"; check.eq(drawn(), "01"); now = now + 3 / 60; swing.m, moves.m = num(8), num(0); draw(p); moves.put = nil; moves.cb(moves); check.eq(math.abs(moves.put.t - 4) < 1e-6, true, "six frames at a cut too")
	now = now + 1; name = "idle"; draw(p); check.eq(drawn(), "01"); moves.put = nil; moves.cb(moves); check.eq(moves.put, nil, "from one of his own to another: the model's own blend")
	KH2Sora.HasFile = function(f) return not f:find("sora_moves") end
	p.char = "sora"; think(); p.char = "roxas"; think(); draw(p)
	check.eq(made[#made].path, "models/kh2sora/keyblade_kingdomkey.mdl", "an older build: physics only"); check.eq(made[#made - 1].drawn, 1)
	KH2Sora.HasFile = function() return true end
	_G.CurTime = was
end)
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

check.run("D-BOSS-89: he floats: no parts on the hidden ragdoll, also when it had them already; how he looked last", function()
	local p = fresh()
	think() draw(p)
	local look = KH2Sora.DeathLook(p)
	check.eq(#look.mdls, 3, "all but the Keyblade") check.eq(look.mdls[1]:find("fingers", 1, true) ~= nil, true) check.eq(look.name ~= nil, true) check.eq(look.skin, nil)
	local rag = ply(9)
	rag.GetPhysicsObjectCount, rag.IsDormant = function() return 0 end, function() return false end
	p.Alive, p.GetRagdollEntity = function() return false end, function() return rag end
	made = {}
	local floats = true
	KH2Sora.FloatOf = function() return floats and {} or nil end
	think() check.eq(#made, 0)
	floats = false think() check.eq(#made, 3, "not on this screen: the ragdoll as ever")
	floats = true think()
	for _, c in ipairs(made) do check.eq(c.gone == true, true) end
	KH2Sora.FloatOf = nil
	local new = KH2Sora.DeathLook(ply(12)) check.eq(#new.mdls, 3, "one never drawn here: Sora's own parts") check.eq(new.char, "sora")
	local char, has = KH2Sora.CharacterOf, KH2Sora.HasFile
	KH2Sora.CharacterOf, KH2Sora.HasFile = function() return "roxas" end, function() return true end
	new = KH2Sora.DeathLook(ply(13))
	check.eq(new.char, "roxas") check.eq(new.mdls[1], "models/kh2sora/roxas/sora_body.mdl") check.eq(new.skin, new.mdls[1]) check.eq(#new.mdls, 3) check.eq(new.mdls[3]:find("_own", 1, true) ~= nil, true) check.eq(new.moves, "models/kh2sora/roxas/sora_moves.mdl")
	KH2Sora.CharacterOf, KH2Sora.HasFile = char, has
end)

-- D-FX-26: the first Drive reads its models from the disk in one frame: what is made ready before is what the Drive then makes, all of it
for _, who in ipairs({ { "sora", 4 }, { "sora", 5 }, { "roxas", 5 } }) do
	check.run("ready before a fight: the same models as the Drive makes, " .. who[1] .. " " .. who[2], function()
		local real = _G.GetConVar
		_G.GetConVar = function(n) return { GetBool = function() return true end, GetFloat = function() return 0 end, GetString = function() return n:find("keyblade") and "r0" or "" end } end
		KH2Sora.GenLoad.read = function() return nil end
		for _, h in pairs(hooks) do h.kh2sora_parts = nil end
		dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua") -- (the Drive on)
		keyblade = "m0"
		for i = #made, 1, -1 do made[i] = nil end
		local p = ply(7)
		p.char, p.form = who[1], 0
		p.GetKS_form = function(s) return s.form end
		players = { p }; think()
		local n = #made
		local need = KH2Sora.FormNeeds(p, who[2])
		check.eq(#made, n, "asking makes nothing")
		p.form = who[2]; think()
		local got = {}
		for i = n + 1, #made do got[#got + 1] = made[i].path end
		check.eq(#got >= 5, true); check.eq(table.concat(need, "\n"), table.concat(got, "\n"))
		n = #made
		KH2Sora.FormWarm(need[1]); check.eq(#made, n + 1); check.eq(made[n + 1].gone, true, "given back at once")
		check.eq(KH2Sora.FormNeeds(ply(8), who[2]), nil, "nobody with parts here")
		p.form, players, keyblade = 0, {}, nil
		p.gone = true; think()
		_G.GetConVar = real
	end)
end
