-- sv_float.lua + entities/kh2sora_float.lua (D-BOSS-89) under small GMod stubs: when a dead Sora floats, and that GMod's death stays as it is.
local check = require("lib.check")
local hooks, logs, cv, made, now = {}, {}, { kh2sora_feature_float = 1 }, {}, 100
_G.SERVER, _G.CLIENT = true, false
_G.CurTime = function() return now end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.AddCSLuaFile = function() end
_G.GetConVar = function(n) return cv[n] ~= nil and { GetBool = function() return cv[n] ~= 0 end } or nil end
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.MASK_SOLID, _G.MOVETYPE_NONE, _G.SOLID_NONE, _G.RENDERGROUP_OPAQUE = 1, 0, 0, 7
local gm = { IsSandboxDerived = true }
_G.gmod = { GetGamemode = function() return gm end }
local asked = {}
_G.util = { TraceLine = function(t) -- a floor at z 0
	asked[#asked + 1] = t
	if t.endpos.z >= 0 or t.start.z <= 0 then return { Fraction = 1, StartSolid = false } end
	return { Fraction = t.start.z / (t.start.z - t.endpos.z), StartSolid = false }
end }
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(p) return p.sora end }
_G.ENT = {}
assert(loadfile("addon/kh2sora/lua/entities/kh2sora_float.lua"))()
local ENT = _G.ENT
_G.ents = { Create = function(class)
	check.eq(class, "kh2sora_float")
	local e = { nw = {} }
	for k, f in pairs(ENT) do e[k] = f end
	function e:NetworkVar(_, _, n)
		self["Set" .. n] = function(s, v) s.nw[n] = v end
		self["Get" .. n] = function(s) return s.nw[n] end
	end
	for _, n in ipairs({ "Model", "Pos", "Angles", "MoveType", "Solid" }) do e["Set" .. n] = function(s, v) s[n] = v end end
	function e:DrawShadow(b) self.shadow = b end
	function e:NextThink(t) self.next = t end
	function e:Spawn() self:Initialize() end
	function e:Remove() self.removed = true end
	e:SetupDataTables()
	made[#made + 1] = e
	return e
end }
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_float.lua"))()
local function sora(o)
	local p = { sora = true, alive = true, yaw = 90, pos = Vector(5, 6, 0), info = "1", motion = 40, rag = nil, corpse = "hl2mp_ragdoll" }
	for k, v in pairs(o or {}) do p[k] = v end
	function p:GetPos() return self.pos end
	function p:GetYaw() return self.yaw end
	function p:Alive() return self.alive end
	function p:EntIndex() return 1 end
	function p:GetModel() return "models/kh2sora/sora_body.mdl" end
	function p:GetInfo(n) check.eq(n, "kh2sora_float"); return self.info end
	function p:LookupSequence(n) check.eq(n, "floating"); return self.motion end
	function p:GetRagdollEntity() return self.rag end
	function p:IsPlayer() return true end
	function p:IsNPC() return false end
	return p
end
-- GMod's order: DoPlayerDeath (hooks, then the gamemode's own: the ragdoll), PlayerDeath, PostPlayerDeath (our reset has turned him by then)
local function die(p)
	p.alive = false
	local r = hooks["DoPlayerDeath/kh2sora_float"](p); check.eq(r, nil, "the gamemode goes on")
	p.rag = p.corpse and { GetClass = function() return p.corpse end, IsMarkedForDeletion = function(s) return s.going == true end } or nil
	if p.taken then p.rag.going = true end -- a corpse addon in PlayerDeath: Remove() counts at the end of the tick
	p.yaw = 0
	check.eq(hooks["PostPlayerDeath/kh2sora_float"](p), nil)
	return made[#made]
end
local function count() local n = 0; for _, e in ipairs(made) do if not e.removed then n = n + 1 end end; return n end
local function has(pat) for _, l in ipairs(logs) do if l:find(pat) then return true end end return false end

check.run("a death: one body, over the floor, with where he stood; his ragdoll is left alone; gone with the next life", function()
	local p = sora()
	local e = die(p)
	check.eq(count(), 1); check.eq(e.Model, "models/kh2sora/sora_body.mdl"); check.near(e.Pos.z, 45 / 2.54, 1e-6); check.eq(e.Angles.y, 90, "his facing from before the reset")
	check.eq(e.nw.Ply, p); check.eq(e.nw.From, p.pos); check.eq(e.nw.FromYaw, 90); check.eq(e.nw.T0, 100); check.eq(e.nw.Cut, false)
	check.eq(e.Solid, SOLID_NONE); check.eq(e.MoveType, MOVETYPE_NONE); check.eq(e.removed, nil)
	check.eq(p.rag.removed, nil); check.eq(e.shadow, false, "no shadow of an error model on a PC without a build")
	check.eq(asked[1].filter(p), false, "no actor is a wall"); check.eq(asked[1].filter(p.rag), false)
	check.eq(e:Think(), true); check.eq(e.removed, nil)
	p.alive = true; hooks["PlayerSpawn/kh2sora_float"](p); check.eq(count(), 0)
end)

check.run("the ragdoll as before: his own setting, the server's switch, no Sora, a silent kill, a gamemode's corpse, a build without the motion", function()
	local n = #made
	die(sora({ info = "0" }))
	cv.kh2sora_feature_float = 0; die(sora()); cv.kh2sora_feature_float = 1
	die(sora({ sora = false })); die(sora({ corpse = false })); die(sora({ corpse = "prop_ragdoll" })); die(sora({ taken = true }))
	local p = sora(); p.alive = false; p.rag = { GetClass = function() return "hl2mp_ragdoll" end }
	hooks["PostPlayerDeath/kh2sora_float"](p) -- KillSilent: no DoPlayerDeath, the last life's ragdoll may still be there
	logs = {}
	die(sora({ motion = -1 })); die(sora({ motion = -1 }))
	check.eq(#made, n); check.eq(#logs, 1, "said once"); check.eq(has("^FLOAT no motion on .*sora_body.*run Setup again"), true)
	local bot = sora({ info = "" }); die(bot); check.eq(#made, n + 1, "a bot floats")
	hooks["PlayerDisconnected/kh2sora_float"](bot)
end)

check.run("beaten by a boss: at once, where he hung", function()
	local p = sora({ pos = Vector(0, 0, 200) })
	p.kh2sora_dying = true
	local e = die(p)
	check.eq(e.nw.Cut, true); check.eq(e.Pos.z, 200)
	hooks["PlayerDisconnected/kh2sora_float"](p); check.eq(count(), 0, "he left")
end)

check.run("every other way: no Sora any more, alive again, killed twice, not made by us", function()
	local p = sora()
	local e = die(p); p.sora = false; e:Think(); check.eq(e.removed, true)
	p.sora = true; e = die(p); p.alive = true; e:Think(); check.eq(e.removed, true)
	e = die(p); local e2 = die(p); check.eq(e.removed, true); check.eq(e2.removed, nil); check.eq(count(), 1)
	local own = ents.Create("kh2sora_float"); own:Spawn(); check.eq(own.removed, true, "spawned by hand")
	local real = ents.Create
	ents.Create = function() error("no more entities") end
	check.eq(pcall(die, p), true); check.eq(has("^FLOAT ERROR .*no more entities"), true); check.eq(count(), 0)
	ents.Create = real
end)

check.run("three die in one tick: one body each, each goes with its own", function()
	local ps = { sora(), sora({ pos = Vector(100, 0, 0) }), sora({ pos = Vector(200, 0, 0) }) }
	for _, p in ipairs(ps) do die(p) end
	check.eq(count(), 3)
	ps[2].alive = true; hooks["PlayerSpawn/kh2sora_float"](ps[2]); check.eq(count(), 2)
	for _, p in ipairs(ps) do hooks["PlayerDisconnected/kh2sora_float"](p) end
	check.eq(count(), 0)
end)

check.run("a corpse addon takes his ragdoll a moment later: he floats no more", function()
	local p = sora()
	local e = die(p); check.eq(e:Think(), true); check.eq(e.next, now, "looked at each tick")
	p.rag.going = true; e:Think(); check.eq(e.removed, true)
	e = die(p); p.rag.removed = true; e:Think(); check.eq(e.removed, true)
end)

check.run("a map cleanup while he is dead: he is there again, at once, at the same place and point of the motion; not for one who lives, left or went another way", function()
	local cleanup = hooks["PostCleanupMap/kh2sora_float"]
	local p, q, r = sora(), sora({ pos = Vector(100, 0, 0) }), sora({ pos = Vector(200, 0, 0) })
	local e = die(p); die(q); die(r)
	q.alive = true; hooks["PlayerSpawn/kh2sora_float"](q)
	r.rag.going = true; made[#made]:Think() -- a corpse addon took it
	now = 130
	e.removed, p.rag.removed = true, true
	cleanup()
	check.eq(count(), 1); local e2 = made[#made]
	check.eq(e2 ~= e, true); check.eq(e2.Pos, e.Pos); check.eq(e2.Angles.y, e.Angles.y); check.eq(e2.nw.T0, 100); check.eq(e2.nw.Cut, true, "no second way there"); check.eq(e2.nw.Ply, p)
	check.eq(e2:Think(), true, "without a ragdoll"); check.eq(e2.removed, nil)
	e2.removed = true; cleanup(); check.eq(count(), 1, "and again")
	p.alive = true; hooks["PlayerSpawn/kh2sora_float"](p); check.eq(count(), 0); cleanup(); check.eq(count(), 0)
	e = die(p); p.rag.removed = true; cleanup(); check.eq(e:Think(), true, "the cleanup kept him, only the ragdoll went"); check.eq(count(), 1)
	hooks["PlayerDisconnected/kh2sora_float"](p); cleanup(); check.eq(count(), 0)
end)

check.run("a gamemode of rounds cleans up the map for the next one: who died in the last one and watches does not float in it", function()
	local cleanup = hooks["PostCleanupMap/kh2sora_float"]
	for _, mode in ipairs({ {}, { IsSandboxDerived = false } }) do
		gm = mode
		local p = sora()
		local e = die(p); check.eq(count(), 1, "he floats there too, till then")
		e.removed, p.rag.removed = true, true; cleanup(); check.eq(count(), 0)
		gm = { IsSandboxDerived = true }; cleanup(); check.eq(count(), 0, "nor later")
		gm = mode; e = die(p); p.rag.removed = true; cleanup(); e:Think(); check.eq(count(), 0, "the cleanup kept him: he goes with his ragdoll")
	end
	gm = { IsSandboxDerived = true }
end)

check.run("D-BOSS-657: beaten by a boss while others fight on: down to the floor in his own time; alone, or dead another way: where he hung", function()
	KH2Sora.BossLies = function(p) return p.low end
	local p = sora({ pos = Vector(0, 0, 200), low = 0 })
	p.kh2sora_dying = true
	local e = die(p)
	check.near(e.Pos.z, 45 / 2.54, 1e-6); check.eq(e.nw.From.z, 200); check.eq(e.nw.Cut, true); check.near(e.nw.Fall, (200 - 45 / 2.54) / 150, 1e-6)
	hooks["PlayerDisconnected/kh2sora_float"](p)
	p = sora({ pos = Vector(0, 0, 200) }); p.kh2sora_dying = true; e = die(p); check.eq(e.Pos.z, 200); check.eq(e.nw.Fall, 0); hooks["PlayerDisconnected/kh2sora_float"](p)
	p = sora({ pos = Vector(0, 0, 200), low = 0 }); e = die(p); check.eq(e.Pos.z, 200, "no boss's blow"); hooks["PlayerDisconnected/kh2sora_float"](p)
	KH2Sora.BossLies = nil
end)

check.run("D-BOSS-688: once that boss and his arena are gone he comes down to the ground of the map; not before, not one who hangs where he was struck", function()
	local boss = {}
	KH2Sora.BossLies = function(p) return p.low end
	KH2Sora.BossFallen = function(p) return p.by and not boss.removed and boss or nil end
	local p, q, r = sora({ pos = Vector(0, 0, 200), low = 0, by = true }), sora({ pos = Vector(90, 0, 200), low = 0, by = true }), sora({ pos = Vector(0, 90, 200) })
	p.kh2sora_dying, q.kh2sora_dying, r.kh2sora_dying = true, true, true
	local e, f, g = die(p), die(q), die(r)
	for _, x in ipairs({ e, f, g }) do x:Think(); check.eq(x.nw.Rest, 0, "the others fight on") end
	check.near(e.nw.RestBy, 45 / 2.54, 1e-6); check.eq(g.nw.RestBy, 0)
	now = now + 20; boss.removed = true
	e:Think(); f:Think(); g:Think(); check.eq(e.nw.Rest, now); check.eq(f.nw.Rest, now); check.eq(g.nw.Rest, 0); check.near(e.Pos.z, 45 / 2.54, 1e-6, "his place stays: the way is the clients'")
	local t = now; now = now + 5; e:Think(); check.eq(e.nw.Rest, t, "once")
	e.removed = true; hooks["PostCleanupMap/kh2sora_float"](); check.eq(made[#made].nw.Rest, t, "after a map cleanup he lies there still"); check.near(made[#made].nw.RestBy, 45 / 2.54, 1e-6)
	for _, x in ipairs({ p, q, r }) do hooks["PlayerDisconnected/kh2sora_float"](x) end
	KH2Sora.BossLies, KH2Sora.BossFallen = nil, nil
end)
