-- cl_parts.lua 1.0.1: the extra parts stay on another player's Sora after he was out of sight, and lost ones are made anew
local check = require("lib.check")
local hooks, made, logs, players, keyblade = {}, {}, {}, {}, nil
local nop = function() end
_G.NULL = { gone = true }
_G.IsValid = function(e) return e ~= nil and e.gone ~= true end
_G.RENDERGROUP_OPAQUE, _G.EF_BONEMERGE = 7, 1
_G.Lerp = function(t, a, b) return a + (b - a) * t end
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
	c.LookupSequence = function(_, n) c.asked = n return (not path:find("sora_moves") or n:find("^idle") or n:find("^run") or n:find("^brun") or n:find("^fall")) and 1 or -1 end
	c.SequenceDuration = function() return 0.5 end
	c.LookupBone = function(_, n) return path:find("roxas/%w+_[om]") and ({ rx00 = 5, rx01 = HAIR and 6, b141 = 1, b068 = 0 })[n] or nil end
	c.GetBoneParent = function(_, b) if c.drawn == 0 and not c.setups then return -1 end return b == 6 and 1 or b == 1 and 0 or b == 5 and 0 or -1 end -- rx00 = jacket (chest), rx01 = hair (head); a new model knows no parents yet (seen on g3)
	c.AddCallback = function(_, n, f) c.cb = f end
	c.SetupBones = function() c.setups = (c.setups or 0) + 1 if SETUPS then SETUPS[#SETUPS + 1] = c end end
	c.GetBoneMatrix = function() return c.m and c.m.copy and c.m.copy() or c.m end
	c.SetBoneMatrix = function(_, b, m) c.put = m c.puts = c.puts or {} c.puts[b] = m end
	c.DrawModel = function() c.drawn = c.drawn + 1 end
	for _, n in ipairs({ "SetNoDraw", "SetPos", "SetAngles", "SetPlaybackRate", "SetCycle", "InvalidateBoneCache", "ManipulateBoneScale" }) do c[n] = nop end
	c.GetPos, c.GetAngles = function() return Vector(0, 0, 0) end, function() return Angle(0, 0, 0) end
	c.ResetSequence = function() c.played = c.asked end
	c.Remove = function() c.gone = true end
	-- the engine keeps a picture's bones: whoever asks first has them set up, from where his Sora stands then and the cycle there is then
	c.SetCycle = function(_, v) c.cyc = v end
	c.InvalidateBoneCache = function() c.kept = nil end
	c.GetBonePosition = function() c.kept = c.kept or { at = c.parent and c.parent.at, cyc = c.cyc } return c.kept.at end
	c.DrawModel = function() c.drawn = c.drawn + 1 c.GetBonePosition() c.drawnAt, c.drawnCyc = c.kept.at, c.kept.cyc end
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
-- user, 2026-12-23: no Keyblade in his hand in Overtaker at times. The arena's shadows ask for its bones (core/arenashadow.lua BLADE) before he is put where he
-- is drawn: held in a capture that is metres away, and the engine drew the Keyblade with those bones
check.run("the Keyblade is where he is drawn, in this picture's pose, whoever asked for its bones before: the Kingdom Key, another one, as Roxas, both draws", function()
	for _, c in ipairs({ { nil, "sora", 4 }, { "10", "sora", 5 }, { nil, "roxas", 4 }, { "10", "roxas", 6 } }) do
		if players[1] then players[1].gone = true think() end
		keyblade, made = c[1], {}
		local p = ply(2) p.char, p.at, p.cyc = c[2], "his place", 0
		p.GetCycle = function() return p.cyc end
		players = { p } think() draw(p)
		local kb = KH2Sora.PartEnt(p, "keyblade")
		check.eq(kb, made[c[3]], tostring(c[1]) .. " " .. c[2])
		for _ = 1, 2 do -- (his picture for the shadow, then he himself)
			for _, m in ipairs(made) do m.kept = nil end
			p.cyc = p.cyc + 0.1
			p.at = "his place" kb.GetBonePosition()
			p.at = "up the wall" draw(p)
			check.eq(kb.drawnAt, "up the wall") check.near(kb.drawnCyc, p.cyc, 1e-9, "not the last picture's pose")
			local n = kb.drawn draw(p) check.eq(kb.drawn, n + 1) check.eq(kb.drawnAt, "up the wall")
		end
	end
end)
-- KH2's bone scale on his own body: the arena's shadows ask for his hips before this picture's is set (cl_arenashadow.lua take), and the engine keeps the bones
check.run("his body is drawn with this picture's bone scale, whoever asked for his bones before; set up again only when the scale has changed", function()
	local when, nw = KH2Sora.GenLoad.when, KH2Sora.Anim
	KH2Sora.GenLoad.when = function(_, rel, a, b) local f = type(a) == "function" and a or b if rel:find("gen/scalekeys") then f({ hop = { b009 = { 1, 1, 1, 1, 2, 1, 1, 3, 1, 1, 3, 1 } } }) end end
	for _, h in pairs(hooks) do h.kh2sora_parts = nil end
	dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
	keyblade, made = nil, {}
	local p, pick = ply(6), { seq = "hop", base = "hop", frame = 0, cycle = 0 }
	KH2Sora.Anim = function() return pick end
	p.LookupBone = function(_, b) return b == "b009" and 9 or nil end
	p.scale, p.setups = 1, 0
	p.ManipulateBoneScale = function(_, id, v) check.eq(id, 9) p.scale = v.y end
	p.InvalidateBoneCache = function() p.kept = nil end
	p.SetupBones = function() if not p.kept then p.kept, p.setups = p.scale, p.setups + 1 end end
	players = { p } think()
	local function picture() -- the hips for the shadow, his picture for it, then he himself -> the scale he is drawn with, how often his bones were set up
		p.kept, p.setups = nil, 0
		p:SetupBones()
		local got = {}
		for i = 1, 2 do hooks.PrePlayerDraw.kh2sora_parts(p, 1) p:SetupBones() got[i] = p.kept end
		check.eq(got[1], got[2])
		return got[1], p.setups
	end
	local s, n = picture() check.eq(s, 1)
	pick.frame = 1 s, n = picture() check.eq(s, 2, "this picture's") check.eq(n, 2, "once more")
	pick.frame = 1.5 s, n = picture() check.near(s, 2.5, 1e-9) check.eq(n, 2)
	pick.frame = 2 picture() pick.frame = 3 s, n = picture() check.eq(s, 3) check.eq(n, 1, "the same scale: his bones are kept")
	pick.base = "idle" s, n = picture() check.eq(s, 1, "a motion without") check.eq(n, 2)
	s, n = picture() check.eq(n, 1)
	pick.base = "hop" pick.frame = 2 s, n = picture() check.eq(s, 3) check.eq(n, 2)
	KH2Sora.GenLoad.when, KH2Sora.Anim, p.gone = when, nw, true
	think() players = {}
	for _, h in pairs(hooks) do h.kh2sora_parts = nil end
	dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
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

check.run("Roxas hovers (the white of his jacket through his back): his battle run's jacket, base and form", function()
	local real, was, now, name = _G.GetConVar, CurTime, 10, "idle"
	_G.GetConVar = function(n) return { GetBool = function() return true end, GetFloat = function() return 0 end, GetString = function() return n:find("keyblade") and "r0" or "" end } end
	KH2Sora.GenLoad.read = function() return nil end
	for _, h in pairs(hooks) do h.kh2sora_parts = nil end
	dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
	_G.CurTime = function() return now end
	for i = #made, 1, -1 do made[i] = nil end
	HAIR = true -- (a hair bone beside the jacket's)
	local p = ply(31)
	p.char, p.form = "roxas", 0
	p.GetKS_form, p.GetSequenceName = function(s) return s.form end, function() return name end
	p.GetRenderAngles = p.GetRenderAngles or function() return Angle(0, 0, 0) end
	players = { p }; think(); draw(p)
	local function find(s) for _, c in ipairs(made) do if not c.gone and c.path:find(s, 1, true) then return c end end end
	local swing, moves = find("sora_own"), find("sora_moves")
	local function count(f) local a, b = swing.drawn, moves.drawn; f(); return (swing.drawn - a) .. (moves.drawn - b) end
	name = "hover_b16"; check.eq(count(function() draw(p) end), "01", "not physics")
	check.eq(moves.played, "brun_b16", "the battle run's, blended as his body"); local lo, hi = 1, 0
	for _ = 1, 200 do now = now + 0.02; draw(p); lo, hi = math.min(lo, moves.cyc), math.max(hi, moves.cyc) end
	check.eq(lo > 16.9 / 32 and lo < 17.3 / 32, true, "it sways slowly between its good frames"); check.eq(hi < 23.1 / 32 and hi > 22.7 / 32, true)
	check.eq(find("sora_body").played, "hover_b16", "his body hovers")
	-- user, 2026-12-24: he liked the picture with swinging hair; the fall's hangs into his face as he bends
	local num
	function num(v)
		local m, z = { t = v }, setmetatable({}, { __add = function(a) return a end, __sub = function(a) return a end, __mul = function(a) return a end, __index = { AngleEx = function() return 0 end } })
		m.GetForward, m.GetUp, m.GetTranslation = function() return z end, function() return z end, function() return m.t end
		m.SetTranslation, m.SetAngles, m.copy = function(_, x) m.t = x end, function() end, function() return num(v) end -- (each bone its own)
		return m
	end
	_G.LerpVector = function(f, a, b) return a + (b - a) * f end
	local function hair() swing.m, moves.m, moves.puts = num(8), num(0), nil; draw(p); moves.cb(moves); return moves.puts and moves.puts[6] and moves.puts[6].t, moves.puts and moves.puts[5] end
	now = now + 1; hair(); local v, coat = hair(); check.eq(v, 8, "the hair swings"); check.eq(coat, nil, "the jacket is the battle run's")
	name = "a160"; now = now + 8 / 60; v = hair(); check.eq(v > 0 and v < 8, true, "KH2's own fall in the Aerial Dodge: faded over"); now = now + 1; check.eq(hair(), nil)
	name = "hover_b16"; now = now + 8 / 60; v = hair(); check.eq(v > 0 and v < 8, true, "and back, faded"); now = now + 1; check.eq(hair(), 8)
	-- review: into a move he lacks his hair goes on swinging from the first picture, the jacket fades from the fall's
	local function out() swing.m, moves.m, swing.puts = num(8), num(0), nil; draw(p); swing.cb(swing); return swing.puts[6].t, swing.puts[5].t end
	name = "roll_b8"; local h1, j1 = out(); check.eq(h1, 8, "the hair where it swung"); check.eq(j1, 0, "the jacket from the fall's place")
	now = now + 4 / 60; h1, j1 = out(); check.eq(h1, 8); check.eq(math.abs(j1 - 4) < 1e-6, true, "half way")
	now = now + 1; draw(p)
	name = "a160"; draw(p); now = now + 1; draw(p) -- (its hair is the fall's: that one does fade)
	name = "roll_b8"; h1, j1 = out(); check.eq(h1, 0); check.eq(j1, 0)
	now = now + 1; draw(p); name = "hover_b16"; draw(p); now = now + 1; draw(p)
	name = "a160"; draw(p); now = now + 8 / 60; draw(p); name = "roll_b8"; h1 = out(); check.eq(math.abs(h1 - 4) < 1e-6, true, "left half way between the two")
	now = now + 1; draw(p)
	-- his own fall into the hover: the jacket's motion goes on where it was
	local cyc = 0.3; p.GetCycle = function() return cyc end
	name = "fall"; draw(p); now = now + 1; draw(p); check.eq(moves.cyc, 0.3)
	name = "a160"; draw(p); check.eq(moves.played, "fall"); check.eq(math.abs(moves.cyc - 0.3) < 1e-6, true, "no jump"); now = now + 0.1; draw(p); check.eq(math.abs(moves.cyc - 0.5) < 1e-6, true, "0.1 s of 0.5")
	name = "roll"; check.eq(count(function() draw(p) end), "10", "a roll: physics")
	-- Final Form
	p.form = 5; think()
	swing, moves = find("final_own"), nil
	for _, c in ipairs(made) do if not c.gone and c.path:find("sora_moves", 1, true) and c.parent == find("final_body") then moves = c end end
	check.eq(moves ~= nil, true, "his own motions on the form's body")
	local pick = { form = 5, seq = "hover_b16", base = "hover", cycle = 0.5, frame = 0 }
	KH2Sora.Anim = function() return pick end
	local function form() return count(function() check.eq(hooks.PrePlayerDraw.kh2sora_parts(p, 1), true, "the form is drawn") end) end
	check.eq(form(), "01"); check.eq(moves.played, "brun_b16"); check.eq(find("final_body").played, "hover_b16")
	pick.seq, pick.base = "idle", "idle"; check.eq(form(), "10", "on the ground: physics, as before"); check.eq(moves.played, "brun_b16", "the one not drawn is left alone")
	pick.seq, pick.base = "fall_b8", "fall"; check.eq(form(), "01", "its fall too"); check.eq(moves.played, "fall_b8")
	-- seen live, one picture of the landing: his hair a column up to where his head had been. What hangs on the body is set up after the body itself
	for _, to in ipairs({ "land", "hover_b16", "land" }) do
		now = now + 1; form()
		SETUPS, pick.seq, pick.base = {}, to, to:gsub("_b%d+$", "")
		form()
		local body, others = find("final_body"), 0
		for _, c in ipairs(SETUPS) do if c ~= body then others = others + 1 end end
		check.eq(others > 0, true, to .. ": the other model's bones are asked for"); check.eq(SETUPS[1], body, to .. ": the body first")
		check.eq(body.played, to)
		SETUPS = nil
	end
	p.form, players, p.gone = 0, {}, true; think()
	_G.GetConVar, _G.CurTime, KH2Sora.Anim, HAIR = real, was, nil, nil
end)
check.run("the hem of Roxas' jacket (it stands out as he stands, goes through him in Final's idle and the roll)", function()
	local Hem = require("kh2sora.core.hem")
	local real, was, now, name = _G.GetConVar, CurTime, 10, "idle"
	_G.GetConVar = function(n) return { GetBool = function() return true end, GetFloat = function() return 0 end, GetString = function() return n:find("keyblade") and "r0" or "" end } end
	KH2Sora.GenLoad.read = function() return nil end
	for _, h in pairs(hooks) do h.kh2sora_parts = nil end
	local inc = _G.include
	_G.include = function(f) return f:find("core/hem.lua", 1, true) and Hem or inc(f) end
	dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
	_G.include = inc
	_G.CurTime = function() return now end
	for i = #made, 1, -1 do made[i] = nil end
	-- every model with the bones: the joints as a standing body, the hem straight down from the chest
	local ids, at = {}, {}
	for k, n in pairs(Hem.JOINTS) do ids[n] = k end
	local J = { chest = { 0, 5, 0 }, back = { 0, 0, 0 }, hips = { 0, -5.5, 0 }, hipR = { 3, -5.7, 0 }, kneeR = { 3, -11.7, 0 }, hipL = { -3, -5.7, 0 }, kneeL = { -3, -11.7, 0 }, low = { 0, -4.4, 0 }, belly = { 0, 1.6, 0 } }
	local function vm(m) return { m = m, Unpack = function(s) return unpack(s.m) end, SetUnpacked = function(s, ...) s.m = { ... } end, GetForward = function(s) return { s.m[1], s.m[5], s.m[9] } end,
		GetUp = function(s) return { s.m[3], s.m[7], s.m[11] } end, GetTranslation = function(s) return { s.m[4], s.m[8], s.m[12] } end, SetTranslation = nop,
		SetAngles = function(s) s:SetScale(1) end, -- (may forget the size: the worst case)
		SetScale = function(s, v) for i = 1, 3 do local l = math.sqrt(s.m[i] ^ 2 + s.m[i + 4] ^ 2 + s.m[i + 8] ^ 2); for k = i, i + 8, 4 do s.m[k] = s.m[k] / l * v end end end } end
	_G.Vector = function(x) return x end
	_G.LerpVector = function() return { AngleEx = function() return 0 end } end
	local make = _G.ClientsideModel
	_G.ClientsideModel = function(f, g)
		local c = make(f, g)
		c.bones, c.set = {}, {}
		local n = 10
		n = n + 1; c.bones.rx20 = n; c[n] = { 1, 0, 0, 0, 0, 1, 0, 9, 0, 0, 1, 0, 0, 0, 0, 1 } -- hair
		for b, k in pairs(ids) do local p = J[k]; n = n + 1; c.bones[b] = n; local s = k == "hips" and -1 or 1; c[n] = { 1, 0, 0, p[1], 0, s, 0, p[2], 0, 0, s, p[3], 0, 0, 0, 1 } end -- (the hips' joint is upside down: DATA)
		for i, b in ipairs(Hem.BONES) do n = n + 1; c.bones[b[1]] = n; c[n] = { 1, 0, 0, i - 5, 0, 0, -1, 4, 0, 1, 0, 1, 0, 0, 0, 1 } end -- (z = straight down, through the belly)
		for i, b in ipairs(Hem.FRONT) do n = n + 1; c.bones[b[1]] = n; c[n] = { 1, 0, 0, i, 0, 0, -1, 1.6, 0, 1, 0, -2, 0, 0, 0, 1 } end -- (in him)
		n = n + 1; c.bones[Hem.SIGN] = n; c[n] = { 0.001, -0.999, 0.05, 0, 0.182, -0.049, -0.982, 4.238, 0.983, 0.01, 0.182, 2.768, 0, 0, 0, 1 } -- (as he stands, on the chest 5 up)
		c.LookupBone = function(_, b) return c.bones[b] end
		c.GetBoneMatrix = function(_, b) return vm({ unpack(c.set[b] or c[b]) }) end
		c.SetBoneMatrix = function(_, b, m) c.set[b] = { unpack(m.m) } end
		c.GetBoneParent = function() return -1 end
		return c
	end
	local p = ply(41)
	p.char, p.form = "roxas", 0
	p.GetKS_form, p.GetSequenceName, p.GetRenderAngles = function(s) return s.form end, function() return name end, function() return Angle(0, 0, 0) end
	players = { p }; think(); draw(p)
	local function find(s) for _, c in ipairs(made) do if not c.gone and c.cb and c.path:find(s, 1, true) then return c end end end
	local function built(c) c.set = {}; c.cb(c); local m = c.set[c.bones.rx43]; return m and { m[3], m[7], m[11] } or nil end
	local function rested(c) for _ = 1, 40 do now = now + 1 / 60; built(c) end return built(c) end -- (it is lifted out of him over some pictures)
	local swing, moves = find("sora_own"), find("sora_moves")
	-- a player of another size (review): the same picture, all of it larger or smaller
	local function at(c, s) -- the hem's bones, all twelve numbers, with every bone of c `s` times as large
		local was = {}
		for _, b in pairs(c.bones) do was[b] = c[b]; local m = { unpack(c[b]) }; for i = 1, 12 do m[i] = m[i] * s end c[b] = m end
		if c.path:find("_own", 1, true) then -- the physics' own bones: at their place, but as large as ever (seen on g3)
			for n, b in pairs(c.bones) do if n:find("^rx") then for i = 1, 12 do if i % 4 ~= 0 then c[b][i] = was[b][i] end end end end
		end
		c.set = {}; c.cb(c)
		local out = {}
		for _, b in ipairs(Hem.BONES) do local m = c.set[c.bones[b[1]]]; for i = 1, 12 do out[#out + 1] = m[i] end end
		for _, b in ipairs(Hem.FRONT) do local m = c.set[c.bones[b[1]]]; for i = 1, 12 do out[#out + 1] = m[i] end end
		do local m = c.set[c.bones[Hem.SIGN]]; for i = 1, 12 do out[#out + 1] = m[i] end end
		for b, m in pairs(was) do c[b] = m end
		return out
	end
	local function sizes(c, l) local one = at(c, 1); for _, s in ipairs({ 2, 0.5 }) do local o = at(c, s); for i = 1, #one do check.eq(math.abs(o[i] - one[i] * s) < 1e-3, true, l .. " size " .. s .. ", number " .. i .. ": " .. o[i] .. " for " .. one[i] * s) end end end
	now = now + 1; draw(p); sizes(moves, "his idle"); name = "roll"; draw(p); now = now + 1; draw(p); sizes(swing, "the roll")
	name = "run"; draw(p); now = now + 1; draw(p); name = "roll_b8"; draw(p); now = now + 3 / 60; draw(p); sizes(swing, "from the run into the roll"); now = now + 1; draw(p)
	-- seen on g3: the engine's jigglebones know no size. A player at half size had hair twice too large in every move with physics (1.2.0 too)
	for _, b in pairs(Hem.JOINTS) do for i = 1, 12 do swing[swing.bones[b]][i] = swing[swing.bones[b]][i] * 0.5 end end
	swing.set = {}; swing.cb(swing); local hm = swing.set[swing.bones.rx20]; check.eq(hm ~= nil and math.abs(Hem.size(hm) - 0.5) < 1e-6, true, "his hair has his size")
	for _, b in pairs(Hem.JOINTS) do for i = 1, 12 do swing[swing.bones[b]][i] = swing[swing.bones[b]][i] * 2 end end
	name = "idle"; draw(p); now = now + 1; draw(p)
	now = now + 1; draw(p); local v = built(moves); check.eq(v ~= nil and v[3] < -0.05 or v ~= nil and v[3] > 0.05, true, "his idle: turned by the difference of the two bodies")
	name = "run"; draw(p); local w = built(moves); check.eq(w ~= nil, true, "into a run: not at once"); now = now + 1; draw(p); draw(p); check.eq(built(moves), nil, "his run: KH2's as before")
	name = "roll"; draw(p); now = now + 1; draw(p); v = rested(swing); check.eq(v ~= nil and math.sqrt(v[1] ^ 2 + v[3] ^ 2) > 0.2, true, "the roll: out of his belly")
	-- seen live: a patch of his shirt through the jacket in the first pictures of a roll. The mix of the two moves is kept out of him as well
	name = "run"; draw(p); now = now + 1; draw(p); name = "roll_b8"; draw(p); now = now + 1 / 60; draw(p); CLEARED = 0
	local clear = Hem.clear; Hem.clear = function(...) CLEARED = CLEARED + 1 return clear(...) end
	built(swing); check.eq(CLEARED, 9, "once a picture, after the fade"); now = now + 1; draw(p); CLEARED = 0; built(swing); check.eq(CLEARED, 9); Hem.clear, CLEARED = clear, nil
	-- review: the same after a SHORT move of his own: the memory was old, so all of the lift came in one picture (up to 119 degrees)
	local function deg(x, y) return math.deg(math.acos(math.max(-1, math.min(1, x[1] * y[1] + x[2] * y[2] + x[3] * y[3])))) end
	name = "roll"; draw(p); local up = rested(swing)
	name = "run"; draw(p); for _ = 1, 18 do now = now + 1 / 60; draw(p); built(moves) end
	name = "roll"; now = now + 1 / 60; draw(p); local clean = Hem.clear; Hem.clear = function(o, _, m) for i = 1, 12 do o[i] = m[i] end return o end
	local low = built(swing); Hem.clear = clean; local first = built(swing)
	check.eq(deg(up, low) > 24, true, "the lift is large there: " .. deg(up, low)); check.eq(deg(first, low) <= 12.1, true, "the first picture of the next roll: " .. deg(first, low))
	now = now + 1 / 60; draw(p); local second = built(swing); check.eq(deg(second, first) <= 24.1 and deg(second, low) > deg(first, low), true, "and on from there")
	name = "hover"; draw(p); now = now + 1; draw(p); check.eq(built(moves), nil, "the hover the user likes: untouched")
	-- user, 2026-12-24: the trousers go through the bottom of the black shirt, hovering and walking. Its front edge hangs on the low back joint in every move
	local function front(c, l)
		c.set = {}; c.cb(c)
		for _, f in ipairs(Hem.FRONT) do
			local m, home = c.set[c.bones[f[1]]], Hem.mul({}, c[c.bones[Hem.JOINTS.low]], f[2])
			for i = 4, 12, 4 do check.eq(m ~= nil and math.abs(m[i] - home[i]) < 1e-6, true, l .. " " .. f[1]) end
		end
		local m, was = c.set[c.bones[Hem.SIGN]], c[c.bones[Hem.SIGN]]; check.eq(m ~= nil and m[11] > was[11] + 0.02, true, l .. ": the Nobody sign is lifted off the shirt")
	end
	front(moves, "hover"); for _, n in ipairs({ "run", "idle" }) do name = n; draw(p); now = now + 1; draw(p); front(moves, n) end
	name = "roll"; draw(p); now = now + 1; draw(p); front(swing, "roll"); name = "hover"; draw(p); now = now + 1; draw(p)
	-- a Drive Form standing
	p.form = 5; think(); swing = find("final_own")
	local pick = { form = 5, seq = "idle", base = "idle", cycle = 0, frame = 0 }
	KH2Sora.Anim = function() return pick end
	hooks.PrePlayerDraw.kh2sora_parts(p, 1); v = rested(swing); check.eq(v ~= nil and math.sqrt(v[1] ^ 2 + v[3] ^ 2) > 0.2, true, "Final's idle too")
	-- a build without the bones: as before
	p.form, players, p.gone = 0, {}, true; think()
	_G.ClientsideModel = make
	_G.GetConVar, _G.CurTime, KH2Sora.Anim = real, was, nil
end)
check.run("a form without its body: told as missing only when the file is missing", function()
	local real, exists, make = _G.GetConVar, _G.file.Exists, _G.ClientsideModel
	_G.GetConVar = function() return { GetBool = function() return true end, GetFloat = function() return 0 end, GetString = function() return "" end } end
	KH2Sora.GenLoad.read = function() return nil end
	for i, case in ipairs({ { "form_nomodel", false }, { "form_broken", true } }) do
		for _, h in pairs(hooks) do h.kh2sora_parts = nil end
		dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
		local told = {}
		KH2Sora.TellOnce = function(k, s) told[#told + 1] = k; check.eq(type(s), "string") end
		local p = ply(20 + i); p.form = 0; p.GetKS_form = function(s) return s.form end
		players = { p }; think(); check.eq(#told, 0, "normal Sora")
		_G.file.Exists = function(f) return case[2] or not f:find("wisdom_body", 1, true) end
		_G.ClientsideModel = function(f, g) if f:find("wisdom_body", 1, true) then return nil end return make(f, g) end
		p.form = 2; think()
		check.eq(table.concat(told, " "), case[1])
		_G.file.Exists, _G.ClientsideModel = exists, make
		p.form, players, p.gone = 0, {}, true; think()
	end
	_G.GetConVar, KH2Sora.TellOnce = real, nil
end)
