-- cl_sound.lua's motion trigger loop under small GMod stubs (no game). our notes: a swing's instance must come from
-- the values DRAWN (pick.mseq), not the live KS_swing NetworkVar: with kh2sora_feature_drawclock 1 the local Sora draws
-- one tick behind, so at a chained swing start the live counter was already new while the drawn motion was still the
-- old swing, and the old swing's frame-0 triggers fired a second time.
local check = require("lib.check")

-- ---------------------------------------------------------------- stubs
local A300, A301 = "se/se500.win32.scd#35", "se/se500.win32.scd#36"
local IDLE_SE = "se/se705.win32.scd#1"
local DATA = {
	files = {
		[A300] = { file = "kh2sora/a300.wav" },
		[A301] = { file = "kh2sora/a301.wav" },
		[IDLE_SE] = { file = "kh2sora/idle.wav" },
		["se/se000.win32.scd#9"] = { file = "kh2sora/se/se000/009.wav" }, -- HUD H1 task 6: the ui table's danger
	},
	hit = { [4] = A300 },
	ui = { danger = "se/se000.win32.scd#9", drive_bar = "se/se000.win32.scd#32" }, -- drive_bar has no clip here
	motions = {
		a300 = { len = 40, trig = { { f = 0, kind = "se", key = A300 } } },
		a301 = { len = 40, trig = { { f = 0, kind = "se", key = A301 } } },
		idle = { len = 60, trig = { { f = 0, kind = "se", key = IDLE_SE } } },
	},
}

local cvars = { kh2sora_feature_sound = 1, kh2sora_debug_sound = 0, kh2sora_feature_guard = 0, kh2sora_snd_voice = 1,
	kh2sora_snd_gain = 1 }
local function cv(n)
	return {
		GetBool = function() return (cvars[n] or 0) ~= 0 end,
		GetFloat = function() return cvars[n] or 0 end,
		GetInt = function() return cvars[n] or 0 end,
	}
end
local hooks = {}
local now = 0
_G.GetConVar = cv
_G.CreateClientConVar = function(n) return cv(n) end
_G.CHAN_AUTO, _G.CHAN_WEAPON, _G.CHAN_VOICE = 0, 1, 2
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
local recv = {}
_G.net = { Receive = function(n, fn) recv[n] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.isvector = function() return false end
_G.CurTime = function() return now end
_G.LocalPlayer = function() return nil end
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
local played2d = {}
_G.surface = { PlaySound = function(p) played2d[#played2d + 1] = p end }
local picks = {}
_G.KH2Sora = {
	Log = function() end,
	IsSora = function(e) return e.sora == true end,
	Anim = function(ply) return picks[ply] end,
}

local played = {}
local ply = {
	sora = true,
	swing = 0,
	mseq = 0,
	gfr = 0,
	EntIndex = function() return 1 end,
	IsPlayer = function() return true end,
	IsDormant = function() return false end,
	GetModeGFR = function(s) return s.gfr end,
	GetKS_swing = function(s) return s.swing end,
	GetKS_mseq = function(s) return s.mseq end,
	EmitSound = function(_, path) played[#played + 1] = path end,
}
_G.player = { GetAll = function() return { ply } end }

_G.KH2Sora.GenLoad = require("lib.genload_stub")() -- release task 1: cl_sound reads through GenLoad
dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")
local think = hooks["Think/kh2sora_sound"]
assert(think, "cl_sound.lua added no Think hook")

-- one client frame: the drawn pick (mode, motion, frame, drawn mseq) and the live NetworkVars (swing, mseq)
local function frame(mode, base, f, drawn_mseq, live_swing, live_mseq)
	now = now + 1 / 60
	picks[ply] = { mode = mode, base = base, frame = f, mseq = drawn_mseq }
	ply.swing, ply.mseq, ply.gfr = live_swing, live_mseq or drawn_mseq or 0, f
	think()
end

local function count(path)
	local n = 0
	for _, p in ipairs(played) do
		if p == path then n = n + 1 end
	end
	return n
end

check.run("C-1: a chained swing seen one tick early on the live KS_swing does not refire the old swing", function()
	played = {}
	frame("idle", "idle", 0, 1, 0)
	frame("idle", "idle", 1, 1, 0)
	-- swing 1 starts (drawn and live agree)
	frame("attack", "a300", 0, 2, 1)
	frame("attack", "a300", 1, 2, 1)
	frame("attack", "a300", 20, 2, 1)
	-- the chained swing 2 started on the live tick: KS_swing / KS_mseq already new, the drawn pick still a300 (drawclock)
	frame("attack", "a300", 22, 2, 2, 3)
	-- next frame the drawn pick reaches the new swing
	frame("attack", "a301", 0, 3, 2)
	frame("attack", "a301", 2, 3, 2)
	check.eq(count("kh2sora/a300.wav"), 1, "a300 whoosh plays once")
	check.eq(count("kh2sora/a301.wav"), 1, "a301 whoosh plays once")
end)

check.run("a restart of the same swing motion (a new drawn mseq) still fires its frame-0 trigger", function()
	played = {}
	frame("idle", "idle", 0, 10, 2)
	frame("attack", "a300", 0, 11, 3)
	frame("attack", "a300", 20, 11, 3)
	frame("attack", "a300", 0, 12, 4)
	check.eq(count("kh2sora/a300.wav"), 2, "two a300 swings, two whooshes")
end)

check.run("a server without KS_mseq (pick.mseq nil): the swing counter still keys a chained swing", function()
	played = {}
	ply.GetKS_mseq = nil
	frame("idle", "idle", 0, nil, 5)
	frame("attack", "a300", 0, nil, 6)
	frame("attack", "a300", 1, nil, 6)
	frame("attack", "a300", 1, nil, 7) -- a new swing at the same frame: only the counter tells
	check.eq(count("kh2sora/a300.wav"), 2, "the counter change is a new instance")
end)

check.run("HUD H1 task 6: Sound.play_ui plays the ui row 2D; nothing for a missing clip, a missing name or feature 0", function()
	played2d = {}
	think()
	check.eq(KH2Sora.Sound.play_ui("danger"), "se/se000.win32.scd#9", "danger key")
	check.eq(played2d[1], "kh2sora/se/se000/009.wav", "2D path")
	check.eq(KH2Sora.Sound.play_ui("drive_bar"), nil, "no clip for drive_bar")
	check.eq(KH2Sora.Sound.play_ui("nope"), nil, "unknown name")
	cvars.kh2sora_feature_sound = 0
	check.eq(KH2Sora.Sound.play_ui("danger"), nil, "feature 0")
	cvars.kh2sora_feature_sound = 1
	check.eq(#played2d, 1, "only the one play")
end)

check.run("a clip of the disc without a length (KH2's own empty sound: Data Axel's cues 0 to 3 there) is no clip; one whose length nobody measured is", function()
	local k = "se/se262.win32.scd#0"
	DATA.files[k] = { file = "kh2sora/se/se262/000.wav", dur = 0 }
	check.eq(KH2Sora.Sound.clip(k), nil)
	DATA.files[k].dur = nil; check.eq(KH2Sora.Sound.clip(k), "kh2sora/se/se262/000.wav")
	DATA.files[k] = nil
end)

check.run("hud2: Sound.loop_ui keeps a ui sound going (2D) until stop_ui", function()
	local log = {}
	_G.CreateSound = function(_, path)
		log[#log + 1] = "new " .. path
		return { SetSoundLevel = function(_, l) log[#log + 1] = "level " .. l end, PlayEx = function() log[#log + 1] = "play" end,
			Stop = function() log[#log + 1] = "stop" end, IsPlaying = function() return log[#log] ~= "stop" end }
	end
	local me = {}
	table.Count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
	_G.LocalPlayer = function() return me end
	DATA.files["se/se000.win32.scd#9"].dur = 0.5
	local S = KH2Sora.Sound
	S.loop_ui("danger"); S.loop_ui("danger")
	check.eq(table.concat(log, ","), "new kh2sora/se/se000/009.wav,level 0,play", "started once")
	now = now + 0.6; S.loop_ui("danger")
	check.eq(log[#log], "play", "again when the clip is over"); check.eq(#log, 5, "stop + play")
	S.stop_ui("danger"); check.eq(log[#log], "stop", "stopped"); S.stop_ui("danger"); check.eq(#log, 6, "once")
	S.loop_ui("nope"); S.loop_ui("drive_bar"); check.eq(#log, 6, "no clip")
	S.loop_ui("danger"); check.eq(log[#log], "play", "a new low")
	cvars.kh2sora_feature_sound = 0
	S.loop_ui("danger"); check.eq(log[#log], "stop", "feature 0 stops it")
	cvars.kh2sora_feature_sound = 1
	S.loop_ui("danger"); check.eq(log[#log], "play", "low again")
	hooks["ShutDown/kh2sora_sound"](); check.eq(log[#log], "stop", "disconnect / map change stops it")
	local n = #log; hooks["ShutDown/kh2sora_sound"](); check.eq(#log, n, "nothing running: nothing to stop")
	-- HM12: a disconnect removes the local player without a ShutDown; the order of the two does not matter
	local gone = hooks["EntityRemoved/kh2sora_sound"]
	local lines, Log0, dbg0 = {}, KH2Sora.Log, cvars.kh2sora_debug_sound
	KH2Sora.Log = function(f, ...) lines[#lines + 1] = f:format(...) end
	cvars.kh2sora_debug_sound = 1
	S.loop_ui("danger"); n = #log
	cvars.kh2sora_debug_sound = 0 -- GMod puts replicated ConVars back to their defaults before the entities go
	gone({}); check.eq(#log, n, "another entity goes: it plays on")
	gone(me); check.eq(log[#log], "stop", "the local player goes: stopped"); check.eq(#log, n + 1, "one stop")
	check.eq(lines[#lines], "SND ui stop danger why=removed playing=false left=0", "a logged loop logs its stop")
	KH2Sora.Log, cvars.kh2sora_debug_sound = Log0, dbg0
	gone(me); hooks["ShutDown/kh2sora_sound"](); S.stop_ui("danger"); check.eq(#log, n + 1, "no second stop")
	_G.LocalPlayer = function() return nil end
	S.loop_ui("danger"); check.eq(#log, n + 1, "no player: no new loop")
end)

check.run("iframehit: KIND_HIT_SE plays the hit SE and asks for no spark; kind 1 does both", function()
	local SndEvent = require("kh2sora.core.sndevent")
	local sparks, heard = 0, 0
	local isv = isvector
	_G.isvector = function() return true end
	_G.sound = { Play = function() heard = heard + 1 end }
	KH2Sora.FX = { on_hit = function() sparks = sparks + 1 end }
	local ended = 0 -- limit: a refused hit ends the drawn shot too
	KH2Sora.LimitDrawnHit = function() ended = ended + 1 end
	for _, c in ipairs({ { SndEvent.KIND_HIT, 1, 1 }, { SndEvent.KIND_HIT_SE, 0, 1 } }) do
		sparks, heard = 0, 0
		local q = { c[1], 4 }
		net.ReadUInt = function() return table.remove(q, 1) end
		net.ReadEntity, net.ReadVector = function() return ply end, function() return {} end
		recv.kh2sora_snd()
		check.eq(sparks, c[2], "sparks, kind " .. c[1]); check.eq(heard, c[3], "sounds, kind " .. c[1])
	end
	check.eq(ended, 2); KH2Sora.LimitDrawnHit = nil
	-- on a boss: the spark goes where his drawn body says (cl_boss.lua); not drawn here: the server's place
	for _, own in ipairs({ true, false }) do
		local q, v, got, asked = { 5, 4, 65, 3, own and 1 or 0 }, { "server", "rel" }, nil, nil
		net.ReadUInt = function() return table.remove(q, 1) end
		net.ReadVector = function() return table.remove(v, 1) end
		KH2Sora.FX = { on_hit = function(e, p, n, yaw, left) got = { e, p, n, yaw, left } end }
		KH2Sora.BossOf = function(p) return p == ply and "boss" or nil end
		KH2Sora.BossContact = function(b, rel, ball) asked = { b, rel, ball }; return own and "drawn" or nil end
		heard = 0
		recv.kh2sora_snd()
		check.eq(asked[1], "boss"); check.eq(asked[2], "rel"); check.eq(asked[3], 3, "the ball")
		check.eq(got[1], ply); check.eq(got[2], own and "drawn" or "server"); check.eq(got[3], 4); check.eq(got[4], 90); check.eq(got[5], own, "whose hand, last in the message"); check.eq(heard, 1)
	end
	KH2Sora.BossOf, KH2Sora.BossContact = nil, nil
	-- finalair: the spark's word comes last; a server of an older version does not send it
	for _, c in ipairs({ { SndEvent.spark_out(2, true, 5), "2 true 5" }, { 0, "nil nil nil" }, { nil, "nil nil nil" }, { SndEvent.spark_out(1, false, 5), "nil nil nil", 3 } }) do
		local q, got = { SndEvent.KIND_HIT, 4, 0, 0, c[1] }, nil
		net.ReadUInt = function() return table.remove(q, 1) end
		net.ReadVector = function() return {} end
		net.BytesLeft = c[3] and function() return 1, c[3] end or nil -- (fewer bits than the word: not it)
		KH2Sora.FX = { on_hit = function(_, _, _, _, _, eoh, body, form) got = tostring(eoh) .. " " .. tostring(body) .. " " .. tostring(form) end }
		recv.kh2sora_snd()
		check.eq(got, c[2])
	end
	net.BytesLeft = nil
	KH2Sora.FX, _G.isvector = nil, isv
end)

-- s9 (wish: Explosion's sound): an effect's own sound never shares the whooshes' channel, where the next whoosh cuts it
check.run("test_cl_sound_effect_channel", function()
	local old, chans = ply.EmitSound, {}
	ply.EmitSound = function(_, path, _, _, _, chan) chans[path] = chan end
	DATA.motions.a315 = { len = 88, trig = { { f = 6, kind = "se", fx = true, key = IDLE_SE }, { f = 18, kind = "se", key = A300 } } }
	frame("idle", "idle", 10, 900, 0); frame("attack", "a315", 0, 901, 0); frame("attack", "a315", 20, 901, 0)
	check.eq(chans["kh2sora/idle.wav"], CHAN_AUTO, "the blast"); check.eq(chans["kh2sora/a300.wav"], CHAN_WEAPON, "the whoosh")
	ply.EmitSound, DATA.motions.a315 = old, nil
end)

-- magic task 9: a spell's voice from the server (KIND_VOICE) and the elements' own sounds
check.run("test_cl_sound_magic", function()
	local recv, q = nil, {}
	_G.net = { Receive = function(_, fn) recv = fn end, ReadUInt = function() return table.remove(q, 1) end,
		ReadEntity = function() return table.remove(q, 1) end, ReadVector = function() return table.remove(q, 1) end }
	DATA.vtbl = { [7] = { pri = 1, choices = { { key = A300, w = 0 } } } }
	DATA.magic = { ["fire_1.2"] = { key = A301, wait = 6 } }
	dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")
	function ply:IsPlayer() return true end
	local SE = require("kh2sora.core.sndevent")
	played = {}
	q = { SE.KIND_VOICE, ply, { x = 0, y = 0, z = 0 }, 7 }; recv()
	check.eq(played[1], "kh2sora/a300.wav", "row 7"); q = { SE.KIND_VOICE, ply, {}, 99 }; recv(); check.eq(#played, 1, "a row this build lacks")
	local S = KH2Sora.Sound
	check.eq(S.spell_sound("fire_1.2"), 6); check.eq(S.spell_sound("fire_1.1"), nil)
	check.eq(S.play_spell(ply, "fire_1.2"), A301); check.eq(played[2], "kh2sora/a301.wav"); check.eq(S.play_spell(ply, "x"), nil)
	cvars.kh2sora_feature_sound = 0; q = { SE.KIND_VOICE, ply, {}, 7 }; recv(); check.eq(#played, 2, "sounds off")
	check.eq(S.spell_sound("fire_1.2"), nil); cvars.kh2sora_feature_sound = 1
end)
-- costumes plan Task 8: in Timeless River's clothes he speaks with that world's clips; which line, its chance and priority stay
check.run("the voice of Timeless River: his own lines there, else the normal clip; Roxas keeps his", function()
	local N = "voice/us/battle/hb0_sora.win32.scd#"
	for k in pairs(package.loaded) do if k:find("core.snd", 1, true) then package.loaded[k] = nil end end
	DATA.files[N .. 1], DATA.files[N .. 2] = { file = "kh2sora/v1.wav", vol = 0.5 }, { file = "kh2sora/v2.wav", vol = 0.5 }
	DATA.files["rx#1"] = { file = "kh2sora/rx1.wav" }
	DATA.vtbl = { [1] = { pri = 1, choices = { { key = N .. 1, w = 100 } } }, [2] = { pri = 2, choices = { { key = N .. 2, w = 100 } } } }
	DATA.roxas_vtbl = { [1] = { pri = 1, choices = { { key = "rx#1", w = 100 } } } }
	DATA.costume = { wi = { files = { [N .. 1] = { file = "kh2sora/wi/001.wav", vol = 0.72 }, [N .. 2] = { file = "kh2sora/wi/002.wav", vol = 1 } } } }
	local was = file.Exists
	file.Exists = function(p, w) if p == "sound/kh2sora/wi/002.wav" then return false end return was(p, w) end
	local vols = {}
	local function speaker(look, who)
		local p = { sora = true, look = look, who = who, EntIndex = function() return 7 end, IsPlayer = function() return true end, IsDormant = function() return false end }
		p.EmitSound = function(_, path, _, _, vol) played[#played + 1] = path; vols[#vols + 1] = vol end
		return p
	end
	KH2Sora.CostumeOf = function(p) return p.look or "none" end
	KH2Sora.CharacterOf = function(p) return p.who or "sora" end
	dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")
	local function say(p, n) played = {}; now = now + 100; local k = KH2Sora.Sound.play_voice(p, n); return played[1], k end
	check.eq(say(speaker(), 1), "kh2sora/v1.wav")
	local path, key = say(speaker("wi"), 1)
	check.eq(path, "kh2sora/wi/001.wav"); check.eq(key, N .. 1, "the same line"); check.eq(vols[#vols], 0.72, "with its own file's volume")
	check.eq(say(speaker("wi"), 2), "kh2sora/v2.wav", "a clip this PC lacks: the normal one")
	check.eq(say(speaker("nm"), 1), "kh2sora/v1.wav")
	check.eq(say(speaker("none", "roxas"), 1), "kh2sora/rx1.wav")
	DATA.costume = nil; dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua"); check.eq(say(speaker("wi"), 1), "kh2sora/v1.wav", "a build without them")
	file.Exists = was
end)
-- the user, 2026-12-28 (as Roxas): "when sora quick runs, makes a grunt sound twice". Roxas has no row 36 (Quick Run, pri 0), so his row 7 speaks for it: with row 36's
-- priority, else it cuts the roll's shout (row 7, pri 1) 10 GFR after that began (EXE: a playing voice of a higher priority stays)
check.run("a Quick Run out of a roll: one shout, as Sora and as Roxas; from a stand his shout is heard", function()
	local S = "voice/us/battle/hb0_sora.win32.scd#"
	DATA.files[S .. 9], DATA.files["rx#28"] = { file = "kh2sora/v9.wav", dur = 0.429 }, { file = "kh2sora/rx28.wav", dur = 0.239 }
	DATA.vtbl = { [7] = { pri = 1, choices = { { key = S .. 9, w = 0 } } }, [36] = { pri = 0, choices = { { key = S .. 9, w = 0 } } } }
	DATA.roxas_vtbl = { [7] = { pri = 1, choices = { { key = "rx#28", w = 0 } } } }
	KH2Sora.CostumeOf, KH2Sora.CharacterOf = nil, function(p) return p.who end
	dofile("addon/kh2sora/lua/kh2sora/cl_sound.lua")
	for who, clip in pairs({ sora = "kh2sora/v9.wav", roxas = "kh2sora/rx28.wav" }) do
		local p = { sora = true, who = who, EntIndex = function() return 7 end, IsPlayer = function() return true end, IsDormant = function() return false end,
			EmitSound = function(_, path) played[#played + 1] = path end }
		played, now = {}, now + 100
		KH2Sora.Sound.play_voice(p, 7); check.eq(played[1], clip, who .. ": the roll")
		now = now + 10 / 60; KH2Sora.Sound.play_voice(p, 36); check.eq(#played, 1, who .. ": no second shout")
		now = now + 100; KH2Sora.Sound.play_voice(p, 36); check.eq(played[2], clip, who .. ": a Quick Run without a roll")
		now = now + 10 / 60; KH2Sora.Sound.play_voice(p, 7); check.eq(#played, 3, who .. ": a higher row still wins")
	end
end)
