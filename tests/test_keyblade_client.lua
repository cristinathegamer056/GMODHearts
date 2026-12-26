-- keyblades task 8: the client half under GMod stubs (no game): cl_sound.lua's per-Keyblade clips (hit, whoosh, wall clank; PS2
-- takes; a build without them) and cl_parts.lua's held Keyblade model (change, missing model, feature 0).
local check = require("lib.check")

local KBS = { ["524"] = {
	[10] = { file = "kb/524_10.wav", vol = 0.5 },
	[35] = { file = "kb/524_35.wav", vol = 0.5, variants = { "kb/524_35_v1.wav", "kb/gone.wav" } } } }
local DATA = {
	files = { ["se/se500.win32.scd#35"] = { file = "kk35.wav" }, ["se/se500.win32.scd#10"] = { file = "kk10.wav" },
		["se/se500.win32.scd#11"] = { file = "kk11.wav" } },
	hit = { [10] = "se/se500.win32.scd#10", [11] = "se/se500.win32.scd#11" },
	effects = { wall = "se/se500.win32.scd#10" },
	motions = { a300 = { len = 40, trig = { { f = 0, kind = "se", key = "se/se500.win32.scd#35" } } } },
}
local ROW = { m0 = { set = "m0", bank = 524 }, c0 = { set = "c0", bank = 517 }, ["00"] = { set = "00", bank = 500 } }
local cvs = { kh2sora_feature_sound = 1, kh2sora_snd_gain = 1 }
local hooks, recv, logs, reads, now = {}, nil, {}, {}, 0
local missing, made, msg = {}, {}, {}
local function cv(n)
	return { GetBool = function() return (cvs[n] or 0) ~= 0 end, GetFloat = function() return cvs[n] or 0 end,
		GetInt = function() return cvs[n] or 0 end, GetString = function() return tostring(cvs[n] or "") end }
end
_G.CLIENT, _G.SERVER = true, false
_G.GetConVar, _G.CreateClientConVar = cv, cv
_G.CHAN_AUTO, _G.CHAN_WEAPON, _G.CHAN_VOICE, _G.RENDERGROUP_OPAQUE, _G.EF_BONEMERGE = 0, 1, 2, 7, 1
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.net = { Receive = function(_, fn) recv = fn end, ReadUInt = function() return table.remove(msg, 1) end,
	ReadEntity = function() return table.remove(msg, 1) end, ReadVector = function() return table.remove(msg, 1) end }
_G.IsValid = function(e) return e ~= nil and e ~= false and e.gone ~= true end
_G.isvector = function(v) return v == "pos" end
_G.CurTime, _G.RealTime = function() return now end, function() return now end
_G.LocalPlayer = function() return nil end
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.file = { Exists = function(p) return not missing[(p:gsub("^sound/", ""))] end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
table.Count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
_G.ClientsideModel = function(path)
	local c = setmetatable({ path = path }, { __index = function() return function() end end })
	c.GetModel = function(s) return s.path end
	c.Remove = function(s) s.gone = true end
	made[#made + 1] = c
	return c
end
local played = {}
_G.sound = { Play = function(p, _, _, _, vol) played[#played + 1] = p .. "@" .. vol end }
local on, held, picks = false, "00", {}
_G.KH2Sora = { LookOf = function() return "sora" end, LookModels = function() end, HasFile = function() return false end, HideBody = function() end,
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function(e) return e.sora == true end, Anim = function(p) return picks[p] end,
	AnimActive = function(p) return p.active end,
	KbOn = function() return on end, HeldKeyblade = function() return on and held or "00" end,
	HeldRow = function() return ROW[held] end,
	KbFallback = function(why, set) logs[#logs + 1] = "KB fallback " .. why .. " " .. set end,
	GenLoad = { when = function() end, read = function(_, rel)
		reads[#reads + 1] = rel
		if rel == "kh2sora/gen/sounds.lua" then return DATA, "own", "own" end
		if rel == "kh2sora/gen/kbsounds.lua" then return KBS, "own", "own" end
	end },
}
missing["kb/gone.wav"] = true
local ply = { sora = true, EntIndex = function() return 1 end, IsDormant = function() return false end, IsPlayer = function() return true end,
	GetModeGFR = function() return 0 end, GetKS_mseq = function(s) return s.mseq end, Alive = function() return true end,
	GetPos = function() end, GetAngles = function() end, LookupBone = function() end,
	EmitSound = function(_, p, _, _, vol) played[#played + 1] = p .. "@" .. vol end }
_G.player = { GetAll = function() return { ply } end }
dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")

local mseq = 1
local function whoosh() -- one a300 from its frame 0
	for _, m in ipairs({ "idle", "a300" }) do
		now, mseq = now + 1 / 60, mseq + 1
		ply.mseq, picks[ply] = mseq, { mode = m == "idle" and "idle" or "attack", base = m, frame = 0, mseq = mseq }
		hooks["Think/kh2sora_sound"]()
	end
end
local function hit(n) msg = { 1, ply, "pos", n }; recv() end
local function got() local s = table.concat(played, " "); played = {}; return s end
local function readKb() for _, r in ipairs(reads) do if r:find("kb") then return true end end return false end

check.run("test_keyblade_client_sound_off", function()
	on, held = false, "m0"
	whoosh(); hit(10); KH2Sora.Sound.play_effect("pos", "wall", nil, ply)
	check.eq(got(), "kk35.wav@1 kk10.wav@1 kk10.wav@1"); check.eq(readKb(), false, "no gen/kbsounds.lua read")
end)

check.run("test_keyblade_client_sound_bank", function()
	on, held = true, "m0"
	local rnd = math.random
	math.random = function(n) check.eq(n, 2, "the missing take is left out"); return 2 end
	whoosh()
	math.random = rnd
	hit(10); hit(11); KH2Sora.Sound.play_effect("pos", "wall", nil, ply); KH2Sora.Sound.play_effect("pos", "wall")
	check.eq(got(), "kb/524_35_v1.wav@0.5 kb/524_10.wav@0.5 kk11.wav@1 kb/524_10.wav@0.5 kk10.wav@1")
	held = "00"
	hit(10); check.eq(got(), "kk10.wav@1")
end)

check.run("test_keyblade_client_sound_missing", function()
	on, held, logs = true, "c0", {}
	hit(10); hit(10)
	check.eq(got(), "kk10.wav@1 kk10.wav@1", "no bank 517 here: the Kingdom Key's")
	check.eq(logs[1], "KB fallback nosounds c0"); check.eq(#logs, 1)
end)

dofile("addon/kh2sora/lua/kh2sora/cl_parts.lua")
local think = hooks["Think/kh2sora_parts"]
local KK = "models/kh2sora/keyblade_kingdomkey.mdl"
local function model() local e = KH2Sora.PartEnt(ply, "keyblade"); return e and e:GetModel() end

check.run("test_keyblade_client_parts", function()
	on, held, ply.active = false, "m0", true
	think()
	check.eq(model(), KK, "feature 0"); check.eq(#made, 4); check.eq(KH2Sora.DrawnKb(ply), "00")
	on, logs = true, {}
	think(); think()
	check.eq(model(), "models/kh2sora/kb/m0_sora_r.mdl"); check.eq(KH2Sora.DrawnKb(ply), "m0")
	check.eq(KH2Sora.PartEnt(ply, "keyblade_kk"):GetModel(), KK)
	check.eq(#logs, 1); check.eq(logs[1], "PARTS kb ply=1 set=m0 mesh=models/kh2sora/kb/m0_sora_r.mdl")
	local old = KH2Sora.PartEnt(ply, "keyblade")
	held = "00"; think()
	check.eq(old.gone, true); check.eq(model(), KK)
	missing["models/kh2sora/kb/c0_sora_r.mdl"] = true
	held, logs = "c0", {}; think()
	check.eq(model(), KK); check.eq(logs[1], "KB fallback nomodel c0"); check.eq(KH2Sora.DrawnKb(ply), "00", "the trail is the Kingdom Key's too")
	held = "m0"; think()
	old = KH2Sora.PartEnt(ply, "keyblade")
	on = false; think()
	check.eq(old.gone, true); check.eq(model(), KK)
	on = true; think()
	old = KH2Sora.PartEnt(ply, "keyblade")
	ply.active = false; think()
	check.eq(old.gone, true, "removed with the parts")
end)

-- anti task 6: Anti Form has no Keyblade at all (also with a held one), and a hit of bank 503 plays from his own table only
check.run("anti_no_keyblade_drawn", function()
	on, held, ply.active, logs = true, "m0", true, {}
	cvs.kh2sora_feature_drive, ply.GetKS_form = 1, function() return 6 end
	local k = { list = {}, parts = {} }
	local n0 = #made
	KH2Sora.FormEnsure(ply, k)
	check.eq(k.form.kb_r, nil); check.eq(k.form.kb_l, nil); check.eq(k.form.body:GetModel(), "models/kh2sora/anti_body.mdl")
	for i = n0 + 1, #made do check.eq(made[i].path:find("/kb/", 1, true), nil, made[i].path) end
	local line = {}
	for _, l in ipairs(logs) do if l:find("PARTS form") then line[#line + 1] = l end; check.eq(l:find("KB fallback", 1, true), nil, l) end
	check.eq(table.concat(line, "|"), "PARTS form ply=1 form=anti body=1 kb_l=none")
	ply.GetKS_form = function() return 1 end
	KH2Sora.FormEnsure(ply, k)
	check.eq(k.form.kb_r ~= nil, true, "Valor keeps his")
	cvs.kh2sora_feature_drive, ply.GetKS_form = 0, nil
end)

check.run("anti_hit_sound_bank", function()
	on, held = false, "00"; got()
	local read = KH2Sora.GenLoad.read
	KH2Sora.GenLoad.read = function(g, rel)
		if rel == "kh2sora/gen/anti_sounds.lua" then
			return { files = { ["se/se503.win32.scd#14"] = { file = "anti14.wav" } }, hit = { [3014] = "se/se503.win32.scd#14" }, motions = {} }, "own", "own"
		end
		return read(g, rel)
	end
	hit(3014); hit(3099); hit(10); hit(65535)
	check.eq(got(), "anti14.wav@1 kk10.wav@1")
	KH2Sora.GenLoad.read = read
end)
