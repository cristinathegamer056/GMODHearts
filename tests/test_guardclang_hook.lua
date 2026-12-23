-- cl_sound.lua's Guard clang fallback (sndfix2, kh2sora_feature_guardclang) under small GMod stubs (no game): it plays
-- the Guard spark's row sys11 for a BlockSeq rise only when cl_fx.lua will not (KH2Sora.FX.guard_plays false or no
-- cl_fx.lua), never twice, never with the feature 0, never for a first sight or a dormant Sora. Made-up keys only.
local check = require("lib.check")

local SYS11 = "se/se000.win32.scd#1"
local SYS13 = "se/se000.win32.scd#2"
local DATA = {
	files = { [SYS11] = { file = "kh2sora/sys11.wav" }, [SYS13] = { file = "kh2sora/sys13.wav" } },
	motions = { reflect = { len = 70, trig = {} } },
	effects = { sys11 = SYS11, sys13 = SYS13 },
}

local cvars = { kh2sora_feature_sound = 1, kh2sora_debug_sound = 0, kh2sora_feature_guard = 1, kh2sora_snd_voice = 1,
	kh2sora_snd_gain = 1, kh2sora_feature_guardclang = 0 }
local function cv(n)
	return {
		GetBool = function() return (cvars[n] or 0) ~= 0 end,
		GetFloat = function() return cvars[n] or 0 end,
		GetInt = function() return cvars[n] or 0 end,
	}
end
local hooks = {}
local logs = {}
local played = {}
_G.GetConVar = cv
_G.CreateClientConVar = function(n) return cv(n) end
_G.cvars = { AddChangeCallback = function() end }
_G.CHAN_AUTO, _G.CHAN_WEAPON, _G.CHAN_VOICE = 0, 1, 2
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.net = { Receive = function() end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.isvector = function(v) return type(v) == "table" and v.isvec == true end
_G.Vector = function(x, y, z) return { isvec = true, x = x, y = y, z = z } end
_G.CurTime = function() return 0 end
_G.LocalPlayer = function() return nil end
_G.sound = { Play = function(path, pos) played[#played + 1] = { path = path, pos = pos } end }
_G.file = {
	Read = function() return nil end,
	Exists = function(p, where)
		if where == "LUA" then return p == "kh2sora/gen/sounds.lua" end
		return true
	end,
}
_G.include = function(p)
	if p == "kh2sora/gen/sounds.lua" then return DATA end
	return require((p:gsub("%.lua$", ""):gsub("/", ".")))
end
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	IsSora = function(e) return e.sora == true end,
	Anim = function() return nil end,
}

local ply = {
	sora = true, seq = 0, dorm = false,
	EntIndex = function() return 1 end,
	IsDormant = function(s) return s.dorm end,
	GetModeGFR = function() return 0 end,
	GetBlockSeq = function(s) return s.seq end,
	GetBlockDir = function() return { x = 1, y = 0, z = 0 } end,
	spark = 0,
	GetSparkSeq = function(s) return s.spark end,
	GetSparkDir = function() return { x = -1, y = 0, z = 0 } end,
	GetPos = function() return { x = 0, y = 0, z = 0 } end,
	GetAngles = function() return { y = 0 } end,
}
_G.player = { GetAll = function() return { ply } end }

_G.KH2Sora.GenLoad = require("lib.genload_stub")() -- release task 1: cl_sound reads through GenLoad
dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")
local think = hooks["Think/kh2sora_guardclang"]
assert(think, "cl_sound.lua added no Guard clang Think hook")

local function block()
	ply.seq = ply.seq + 1
	think()
end

check.run("feature 0 (default): no clang from cl_sound, exactly main", function()
	played = {}
	KH2Sora.FX = nil
	think()
	block()
	block()
	check.eq(#played, 0)
end)

check.run("cl_fx will not play it (fx off / no gen/fx.lua): one clang per block, sys11 at the guard spot", function()
	cvars.kh2sora_feature_guardclang = 1
	KH2Sora.FX = { guard_plays = function() return false end }
	played = {}
	think() -- first sight: nothing
	check.eq(#played, 0, "first sight")
	block()
	check.eq(#played, 1, "one block, one clang")
	check.eq(played[1].path, "kh2sora/sys11.wav")
	check.eq(played[1].pos.x < 0, true, "towards the attacker (-BlockDir)")
	think()
	check.eq(#played, 1, "no rise, no clang")
	block()
	check.eq(#played, 2)
end)

check.run("cl_fx.lua not loaded: the fallback plays", function()
	KH2Sora.FX = nil
	played = {}
	block()
	check.eq(#played, 1)
end)

check.run("cl_fx plays it: the fallback stays silent (never twice)", function()
	KH2Sora.FX = { guard_plays = function() return true end }
	played = {}
	block()
	block()
	check.eq(#played, 0)
end)

-- guesses2-ghidra 10: a spark-only deflect (atkp 162, SparkSeq) is not silent with fx off either
check.run("a spark-only deflect: sys13 at its own spot, same rules", function()
	KH2Sora.FX = { guard_plays = function() return false end }
	think()
	played = {}
	ply.spark = ply.spark + 1
	think()
	check.eq(#played, 1, "one")
	check.eq(played[1].path, "kh2sora/sys13.wav")
	check.eq(played[1].pos.x > 0, true, "SparkDir, not BlockDir")
	think()
	check.eq(#played, 1, "no rise")
	KH2Sora.FX = { guard_plays = function() return true end }
	ply.spark = ply.spark + 1
	think()
	check.eq(#played, 1, "cl_fx plays it")
	KH2Sora.FX = nil
	cvars.kh2sora_feature_guardclang = 0
	ply.spark = ply.spark + 1
	think()
	check.eq(#played, 1, "feature 0: silent")
	cvars.kh2sora_feature_guardclang = 1
	think()
end)

check.run("dormant: no clang, and the return to view is a first sight", function()
	KH2Sora.FX = { guard_plays = function() return false end }
	played = {}
	ply.dorm = true
	block()
	ply.dorm = false
	block() -- the first sight after dormancy: remembered, not played
	check.eq(#played, 0)
	block()
	check.eq(#played, 1)
end)

check.run("the Reflect log line reports the sys11 key, not 'no KH2 SE'", function()
	local all = table.concat(logs, "\n")
	check.eq(all:find("SOUND reflect = guard spark sys11 key=" .. SYS11, 1, true) ~= nil, true, all)
	check.eq(all:find("motion=reflect", 1, true), nil, all)
end)
