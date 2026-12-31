-- cl_bosssnd.lua (plan 5 Task 7) under small GMod stubs, with the real cl_sound.lua and cores: which of a boss's sounds each client
-- plays, where and when. The ids are KH2's (DATA, the brief), the clips made up.
local check = require("lib.check")
local N = require("kh2sora.core.bossfxnet")
local U = require("kh2sora.core.units")
local OP = N.OP

local now, cv, hooks, logs, ents_, players, played, missing = 100, {}, {}, {}, {}, {}, {}, {}
local LERP = 0.1
-- a hold's times are the server's; it is shown and heard on the boss's drawn time
local function convar(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetInt = function() return tonumber(cv[n]) or 0 end, GetString = function() return tostring(cv[n] or "") end }
end
_G.CLIENT = true
_G.GetConVar, _G.CreateClientConVar = convar, convar
_G.CHAN_AUTO, _G.CHAN_WEAPON, _G.CHAN_VOICE = 0, 1, 2
_G.CurTime, _G.UnPredictedCurTime = function() return now end, function() return now end
local V = { Distance = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end }
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ vec = true, x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.EyePos = function() return Vector(0, 0, 0) end
_G.isvector = function(v) return type(v) == "table" and v.vec == true end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.net = { Receive = function() end }
_G.file = { Exists = function(p) return not missing[p] end }
local me -- the local player
_G.LocalPlayer = function() return me end
_G.table.Count = function(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end
_G.Entity = function(i) return ents_[i] end
_G.player = { GetAll = function() return players end }
local function bosses()
	local t = {}
	for _, e in pairs(ents_) do if e.kh2sora_boss and not e.removed then t[#t + 1] = e end end
	return t
end
-- what is heard: { on = entity | nil, at = place | nil, path, t, vol, chan, faded = s, stopped }
local function hear(o) o.t = now; played[#played + 1] = o; return o end
_G.sound = { Play = function(path, pos, lev, _, vol) hear({ at = pos, path = path, vol = vol, level = lev }) end }
_G.CreateSound = function(ent, path)
	local h, lev
	return { SetSoundLevel = function(_, l) lev = l end, PlayEx = function(_, vol) h = hear({ on = ent, path = path, vol = vol, level = lev }) end,
		FadeOut = function(_, s) h.faded, h.fadedAt = s, now end, Stop = function() if h then h.stopped = true end end, IsPlaying = function() return true end }
end
local function entity(i)
	local e = { i = i, pos = Vector(100 * i, 0, 0), nw2 = {}, nw = {} }
	function e:EntIndex() return self.i end
	function e:GetPos() return self.pos end
	function e:IsDormant() return self.dorm == true end
	function e:IsPlayer() return self.sora ~= nil end
	function e:Alive() return not self.dead end
	function e:EmitSound(path, lev, _, vol, chan) hear({ on = self, path = path, vol = vol, chan = chan, level = lev }) end
	function e:StopSound(path)
		for k = #played, 1, -1 do if played[k].on == self and played[k].path == path then played[k].stopped = true return end end
	end
	for _, k in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
		e["GetNW2" .. k] = function(s, n, d) local v = s.nw2[n]; if v == nil then return d end return v end
	end
	ents_[i] = e
	return e
end
local function boss(i, name)
	local e = entity(i)
	e.kh2sora_boss = true
	e.nw = { BossName = name or "roxas", MSlot = 0, MSet = 1, MStart = 1, MF0 = 0, MSpeed = 1, MBlend = 0 }
	for n in pairs(e.nw) do e["Get" .. n] = function(s) return s.nw[n] end end
	e.space = Vector(1000, 2000, 10)
	for _, k in ipairs({ "x", "y", "z" }) do e["GetRing" .. k:upper()] = function(s) return s.space and s.space[k] or 0 end end
	e.GetRingR = function(s) return s.space and 500 or 0 end
	return e -- (in BossList below: his entity's Initialize)
end
local function fighter(i)
	local p = entity(i)
	p.sora = true
	players[#players + 1] = p
	return p
end
local function hold(p, slot, len, t0) -- sv_boss.lua holdSend
	p.nw2.kh2sora_capseq, p.nw2.kh2sora_caplen, p.nw2.kh2sora_capt, p.nw2.kh2sora_cap = "roxas_cap" .. slot, len, t0 - LERP, slot
end
local function free(p) p.nw2.kh2sora_capseq, p.nw2.kh2sora_caplen, p.nw2.kh2sora_capt, p.nw2.kh2sora_cap = "", 0, 0, 0 end

local SE = "se/se393.win32.scd#"
local VO = "voice/us/battle/n_roxas.win32.scd#"
local function gen(o)
	local files, se, voice = {}, {}, {}
	for _, c in ipairs({ 17, 18, 33, 39, 48, 56, 58, 60, 63, 74, 81, 82, 84 }) do
		se[393000 + c] = SE .. c
		files[SE .. c] = { file = "kh2sora/se" .. c .. ".wav", vol = 0.5, dur = c == 33 and 3 or 1, loop = c == 63 or nil }
	end
	for _, c in ipairs({ 1, 9, 20, 22, 29 }) do
		voice[c] = VO .. c
		files[VO .. c] = { file = "kh2sora/v" .. c .. ".wav", vol = 0.6, dur = 1.2 }
	end
	files["se/se500.win32.scd#5"] = { file = "kh2sora/hit5.wav", vol = 1, dur = 1 }
	files["se/se705.win32.scd#26"] = { file = "kh2sora/land.wav", vol = 1, dur = 1 }
	files.sora5 = { file = "kh2sora/sora5.wav", vol = 1, dur = 1 }
	local t = { files = files, motions = {}, hit = { [5] = "se/se500.win32.scd#5" }, step = { [26] = "se/se705.win32.scd#26" },
		vtbl = { [5] = { pri = 1, choices = { { key = "sora5", w = 0 } } } },
		boss = { roxas = { se = se, voice = voice, trig = {
			roxas_1 = { { 14, "se", 393017 } }, roxas_5 = { { 0, "se", 393018 }, { 10, "se", 393018 } }, roxas_131 = { { 0, "voice", 1 } },
			roxas_202 = { { 0, "voice", 29 }, { 30, "voice", 20 }, { 40, "voice", 22 }, { 50, "se", 393037 } },
			roxas_cap253 = { { 1, "se", 393081 }, { 120, "row", 5 } }, roxas_cap254 = { { 1, "se", 393082 }, { 20, "step", 26 } },
		}, len = { roxas_1 = { 76, 0 }, roxas_5 = { 36, 36 }, roxas_131 = { 58, 58 }, roxas_202 = { 170, 170 },
			roxas_cap253 = { 210, 210 }, roxas_cap254 = { 200, 200 } } } } }
	if o.gen then o.gen(t) end
	return t
end
local function row(se, o)
	local r = { se = se, loop = false, total = 90, bound = false, bone = 0, flags = 0, off = { 0, 0, 0 }, scale = { 1, 1, 1 }, delay = 0 }
	for k, v in pairs(o or {}) do r[k] = v end
	return r
end
local EL
local CAPS = { [253] = { len = 210, loop_top = 210, ft = { { 14, 120, { 5 } }, { 8, 1, { 393, 81 } }, { 1, 126, { 66 } }, { 1, 126, { 69 } } } }, -- (DATA)
	[254] = { len = 200, loop_top = 200, ft = { { 1, 10, { 76 } } } } }
local function load(o)
	o = o or {}
	me = nil
	now, hooks, logs, ents_, players, played, missing = 100, {}, {}, {}, {}, {}, {}
	cv = { kh2sora_feature_bosses = 1, kh2sora_feature_sound = 1, kh2sora_feature_fx = 0, kh2sora_debug_sound = 1, kh2sora_snd_voice = 1, kh2sora_snd_gain = 1 }
	EL = { [5] = row(393048, { loop = true, total = 30, tail = 6, bound = true, bone = 120, flags = 0x281, delay = 1 }),
		[14] = row(393033, { loop = true, total = 120 }), [16] = row(393063, { loop = true, total = 44, tail = 44 }),
		[18] = row(393060, { bound = true, bone = 120, flags = 1, delay = 30 }),
		[19] = row(393061, { loop = true, bound = true, bone = 96, flags = 0x10AA1, delay = 1 }), [20] = row(393062, { bound = true, bone = 107, delay = 1 }),
		[38] = row(393051), [39] = row(393039, { loop = true, total = 32 }), [6] = row(-1),
		[70] = row(393058, { bound = true, bone = 0x4000, flags = 3, delay = 1 }),
		[71] = row(393060, { bound = true, bone = 0x4000, flags = 3, off = { 0, 0, 918 }, delay = 1, total = 120 }),
		[66] = row(393056, { bound = true, bone = 0x4000, flags = 0x65, delay = 1, total = 100, fade = 0 }), -- (DATA: the capture effects with a sound)
		[69] = row(393058, { bound = true, bone = 0, flags = 0x20001, delay = 1, total = 60, off = { 0, -18, 198 } }),
		[76] = row(393074, { bound = true, bone = 0x4000, flags = 7, delay = 1 }) }
	local G = gen(o)
	_G.KH2Sora = {
		Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, IsSora = function(e) return e.sora == true end, Anim = function() end,
		GenLoad = { read = function(_, rel) if rel == "kh2sora/gen/sounds.lua" and not o.nogen then return G, nil, "own" end end },
		BossDrawn = function(e) if e.look then return false, e.look end return true end, BossDrawnTime = function() return now - LERP end, BossList = bosses, BossAll = function() return KH2Sora.BossList() end,
		BossHolder = function(p) for _, k in ipairs({ "kh2sora_boss", "kh2sora_mob" }) do if IsValid(p.nw2[k]) then return p.nw2[k] end end end,
		BossFxTable = function() return not o.nofx and { el = EL } or nil, { captures = CAPS } end, DrawYaw = function() return 0 end,
		BossPlace = function(e) return e.pos, e.yaw or 0 end,
	}
	local shown = {} -- cl_boss.lua's (tests/test_cl_boss.lua): the hold drawn now, the last one until all of the next one's values are here
	KH2Sora.BossHold = function(p)
		local n = p.nw2
		if p:GetNW2Int("kh2sora_cap", 0) <= 0 or p.dead then shown[p] = nil; return nil end
		if (n.kh2sora_capt or 0) > 0 and (n.kh2sora_caplen or 0) > 0 and (n.kh2sora_capseq or ""):match("_cap(%d+)$") == tostring(n.kh2sora_cap) then
			shown[p] = { slot = n.kh2sora_cap, seq = n.kh2sora_capseq, len = n.kh2sora_caplen, t0 = n.kh2sora_capt, boss = n.kh2sora_boss }
		end
		return shown[p]
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_sound.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_bosssnd.lua"))()
end
local function run(to, fps) -- the drawn time goes on to `to`
	while now - LERP < to - 1e-6 do
		now = math.min(now + 1 / (fps or 60), to + LERP)
		hooks["Think/kh2sora_bosssnd"]()
	end
end
local function at(t) now = t + LERP; hooks["Think/kh2sora_bosssnd"]() end
local function send(e, ...) KH2Sora.BossSndEvents(e, { ... }) end
local function rec(op, handle, t, f)
	local r = { op = OP[op], handle = handle, t = t }
	for k, v in pairs(f or {}) do r[k] = v end
	return r
end
local function names(from)
	local t = {}
	for i = (from or 0) + 1, #played do t[#t + 1] = played[i].path:match("kh2sora/(.+)%.wav") end
	return table.concat(t, " ")
end
local function count(s)
	local n = 0
	for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end
	return n
end

check.run("his script's 393084 plays cue 84 at its place, at its time, on each client, also out of sight; a late one does not", function()
	load()
	local e = boss(1)
	at(10)
	check.eq(count("SOUND boss roxas se=13 voice=5 motions=6"), 1)
	send(e, rec("se", 0, 11, { id = 393084, x = 100, y = -50, z = 200 }))
	run(10.98); check.eq(names(), "")
	run(11.02); check.eq(names(), "se84")
	local k = U.KHCM_PER_UNIT
	check.near(played[1].at.x, 1000 + 200 / k, 1e-6); check.near(played[1].at.y, 2000 - 100 / k, 1e-6); check.near(played[1].at.z, 10 + 50 / k, 1e-6)
	check.eq(played[1].vol, 0.5)
	e.dorm = true
	send(e, rec("se", 0, 12, { id = 393084, x = 0, y = 0, z = 0 }), rec("voice", 0, 12, { cue = 9, prio = 5 }))
	run(12.1); check.eq(names(), "se84 se84", "out of sight: the sound has its place, the voice has not")
	send(e, rec("se", 0, 12.2, { id = 393084, x = 0, y = 0, z = 0 }))
	at(14); check.eq(#played, 2, "1.8 s late")
	check.eq(count("SND boss ent=1 src=script id=393084 key=" .. SE .. "84"), 2)
end)

check.run("he came later: a looped cue of what ran already is heard from now on, once; one that is no loop is not; it ends as ever", function()
	load()
	local asks = {}
	KH2Sora.BossFxAsk = function(e) asks[#asks + 1] = e end
	local e = boss(1)
	at(40); at(40.1)
	check.eq(#asks, 1, "asked once"); check.eq(asks[1], e)
	send(e, rec("start", 3, 40.1, { id = 16 })); run(40.2); check.eq(names(), "se63")
	KH2Sora.BossSndEvents(e, { rec("start", 3, 40.1, { id = 16 }), rec("start", 4, 10, { id = 16 }), rec("start", 5, 10, { id = 38 }), rec("start", 6, 10, { id = 14 }) }, true)
	run(40.3); check.eq(names(1), "se63", "the one it has is not begun again; no loop: silent")
	send(e, rec("start", 7, 10, { id = 16 })); run(40.4); check.eq(#played, 2, "not told later but only late: as before")
end)

check.run("a hit's own sound (its element's) at the struck fighter, once each, also with kh2sora_feature_fx 0", function()
	load()

	local e = boss(1)
	local p = fighter(11); p.pos = Vector(500, 0, 0)
	at(10)
	local r = rec("hit", -1, 11, { id = 39, ent = 11, x = 1, y = 2, z = 40, yaw = 0 })
	send(e, r); run(10.9); check.eq(names(), "")
	run(11.2); check.eq(names(), "se39"); check.eq(played[1].at.x, 501); check.eq(played[1].at.z, 40)
	p.dorm = true; send(e, rec("hit", -2, 12, { id = 39, ent = 11, x = 1, y = 2, z = 40, yaw = 0 })); run(12.2); check.eq(#played, 1, "out of sight")
end)

check.run("the blow that ends the fight is heard, though he is gone by then; nothing else of his is", function()
	for _, how in ipairs({ "told", "untold" }) do
		load()
		local e, p = boss(1), fighter(11); p.pos = Vector(500, 0, 0); at(10)
		send(e, rec("hit", -1, 10.1, { id = 39, ent = 11, x = 1, y = 2, z = 40, yaw = 0 }), rec("bind", 3, 10.1, { id = 70 }))
		if how == "told" then KH2Sora.BossSndDrop(e) end
		e.removed = true; run(10.3); check.eq(names(), "se39", how); check.eq(played[1].at.x, 501)
		run(13); check.eq(#played, 1)
	end
end)

check.run("a hit left behind: a sound that plays already goes on to its end, then nothing of it is kept; the switch takes it at once", function()
	local function plays() -- a looping one, so that it can be told whether somebody still looks after it (39 repeats while its effect lives)
		local h; for _, x in ipairs(played) do if x.path:find("se63", 1, true) then h = (h or 0) + 1 end end
		return h or 0
	end
	local function start()
		load()
		EL[39] = row(393063, { total = 180 }) -- 3 s, its clip 1 s
		local e, p = boss(1), fighter(11); p.pos = Vector(500, 0, 0); at(10)
		send(e, rec("hit", -1, 10.1, { id = 39, ent = 11, x = 1, y = 2, z = 40, yaw = 0 }))
		run(10.5); check.eq(plays(), 1)
		KH2Sora.BossSndDrop(e); e.removed = true
		return p
	end
	start(); run(12.5); check.eq(plays(), 3, "it goes on without him")
	run(20); check.eq(plays(), 3, "and ends with its effect")
	-- let go: nobody asks for the struck fighter any more
	local e, n, p = nil, 0, start()
	run(20)
	local Pl = require("kh2sora.core.bossfxplay")
	local real = Pl.sweep
	Pl.sweep = function(...) n = n + 1; return real(...) end
	run(21); Pl.sweep = real; check.eq(n, 0, "nothing left to work at")
	start(); run(10.6); cv.kh2sora_feature_sound = 0; run(10.7); cv.kh2sora_feature_sound = 1; run(14); check.eq(plays(), 1, "off: gone, also after it is on again")
	-- one still to start when the switch goes off
	load(); e, p = boss(1), fighter(11); p.pos = Vector(500, 0, 0); at(10)
	send(e, rec("hit", -1, 10.3, { id = 39, ent = 11, x = 1, y = 2, z = 40, yaw = 0 }))
	run(10.1); KH2Sora.BossSndDrop(e); e.removed = true; run(10.15)
	cv.kh2sora_feature_sound = 0; run(10.2); cv.kh2sora_feature_sound = 1; run(11); check.eq(#played, 0, "nor what was still to come")
end)

-- the user, 2026-12-28: "I noticed the heartless doesn't have sound to them". They were begun, 18 dB under the music (tests/live/mobs2, run "sound")
check.run("an ordinary enemy's sounds come as loud as KH2 has them beside Sora's own: on it, at a place, faded and ended as one; a boss's stay", function()
	local B = require("kh2sora.core.bosssnd")
	load()
	local e = boss(1); e.pos = Vector(100, 0, 0)
	_G.EyePos = function() return Vector(0, 0, 0) end
	at(10)
	local function both() send(e, rec("bind", 1, now, { id = 18 }), rec("se", 0, now, { id = 393084, x = 0, y = 0, z = 0 })); run(now + 0.6) end
	both(); check.eq(#played, 2); for _, p in ipairs(played) do check.eq(p.level, 75, "a boss: as he was"); check.eq(p.vol, 0.5) end
	KH2Sora.BossSndDrop(e); e.removed = true; ents_[1] = nil
	load(); me = fighter(7); e = boss(2); e.kh2sora_mob = true; e.pos = Vector(100, 0, 0); e.space = nil; at(20)
	both()
	local sum, flat = { se60 = 0, se84 = 0 }, 0
	for _, p in ipairs(played) do
		local k = p.path:match("kh2sora/(.+)%.wav")
		if p.on == me then sum[k] = sum[k] + p.vol; flat = flat + 1 -- (the player's own: full from both sides)
		else check.eq(p.level, B.ENEMY_LEVEL); check.eq(k == "se60", p.on == e); sum[k] = sum[k] + p.vol * B.source(p.level, 100) end
	end
	check.near(sum.se60, 0.5, 1e-6, "on it"); check.near(sum.se84, 0.5, 1e-6, "at a place"); check.eq(flat, 2)
	KH2Sora.BossSndDrop(e)
	for _, p in ipairs(played) do if p.path:find("se60", 1, true) then check.eq(p.faded ~= nil, true, "both of it end") end end
	_G.EyePos = function() return Vector(5000, 0, 0) end
	load(); e = boss(3); e.kh2sora_mob = true; e.pos = Vector(100, 0, 0); e.space = nil; at(30); both()
	for _, p in ipairs(played) do check.eq(p.on ~= nil, true, "over 35.5 m: nothing at a place is begun") end
	me = nil
	_G.EyePos = function() return Vector(0, 0, 0) end
end)

-- KH2 has ONE distance rule for all (EXE, called for effects by EXE and for lines by EXE): the four of the four-boss update use it; Roxas, Axel and
-- Sephiroth stay as the user approved them
check.run("Saix, Xaldin, Xigbar and Larxene are as loud as KH2 has them, their lines too; the three old bosses are played as before", function()
	local B = require("kh2sora.core.bosssnd")
	local function fight(name, x, o)
		o = o or {}
		load({ gen = function(t) t.boss[name] = t.boss.roxas; t.boss.roxas.trig[name .. "_1"] = t.boss.roxas.trig.roxas_1; t.boss.roxas.len[name .. "_1"] = { 76, 0 } end })
		cv.kh2sora_snd_gain = o.gain or 1
		me = fighter(7); local e = boss(2, o.of or name); e.pos = Vector(x, 0, 0); e.space = nil; me.nw2.kh2sora_boss = e
		at(20)
		send(e, rec("bind", 1, now, { id = 18 }), rec("se", 0, now, { id = 393084, x = 0, y = 0, z = 0 }), rec("voice", 0, now, { cue = 9, prio = 5 })); run(now + 0.6)
		local sum = {}
		for _, p in ipairs(played) do
			local k = p.path:match("kh2sora/(.+)%.wav")
			sum[k] = (sum[k] or 0) + (p.on == me and p.vol or p.vol * B.source(p.level, x))
		end
		return sum, e
	end
	for _, name in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do
		for _, x in ipairs({ 100, 600, 1000 }) do
			local s = fight(name, x)
			local k = B.reach(x * 2.54)
			check.near(s.se60, 0.5 * k, 1e-6, name .. " an effect on him, " .. x); check.near(s.v9, 0.6 * k, 1e-6, name .. " his line, " .. x)
		end
	end
	check.near(fight("saix", 100, { of = "saix_claymore" }).se60, 0.5, 1e-6, "what his script makes")
	local s = fight("xaldin", 100, { gain = 0.5 }); check.near(s.se60, 0.25, 1e-6, "the player's own volume"); check.near(s.v9, 0.3, 1e-6)
	s = fight("xaldin", 100, { gain = 0 }); check.eq(s.se60, 0); check.eq(s.v9, 0)
	-- a new line ends both halves of the one before
	local _, e = fight("larxene", 100)
	local n = #played
	send(e, rec("voice", 0, now, { cue = 20, prio = 5 })); run(now + 0.2)
	for i = 1, n do if played[i].path:find("v9", 1, true) then check.eq(played[i].stopped, true, "v9 " .. i) end end
	check.eq(#played > n, true)
	n = #played
	KH2Sora.BossSndDrop(e); for i = 1, n do if played[i].path:find("v20", 1, true) then check.eq(played[i].stopped, true, "gone") end end
	for _, name in ipairs({ "roxas", "axel", "sephiroth" }) do
		fight(name, 100); check.eq(#played, 3, name)
		for _, p in ipairs(played) do check.eq(p.on ~= me, true); check.eq(p.level, 75); check.eq(p.vol, p.path:find("v9", 1, true) and 0.6 or 0.5) end
	end
	me = nil
end)

check.run("what KH2 plays as loud from everywhere (bit 4 of its entry) does so for the four too, for who is in the fight", function()
	local B = require("kh2sora.core.bosssnd")
	for _, k in ipairs({ "voice/us/battle/n_sniper.win32.scd#36", "se/se322.win32.scd#24", "se/se266.win32.scd#63", "se/se320.win32.scd#50", "se/se392.win32.scd#52" }) do
		local l, v, flat = B.foe(k, 0.4, 1200, true, true); check.eq(v, 0, k); check.eq(flat, 0.4)
		l, v, flat = B.foe(k, 0.4, 1200, true, false); check.near(v * B.source(l, 1200) + flat, 0.4 * B.reach(1200 * 2.54), 1e-6, "who only passes by")
	end
	local l, v, flat = B.foe("voice/us/battle/n_sniper.win32.scd#24", 0.4, 1200, true, true)
	check.near(v * B.source(l, 1200) + flat, 0.4 * B.reach(1200 * 2.54), 1e-6)
	check.eq(B.fixed("se/se322.win32.scd#24"), false, "mix(), the old bosses' rule, does not know them")
end)

-- the user on Sephiroth's film: the fire's sound. FOOTAGE (PS2, six of his fire walls at different distances): as loud each time, within 1 dB; ours went down with the distance
local function loud(o) -- his se84 at a place, se60 on him, his line 9, his se48; what each was played with: { level, vol }
	local B = require("kh2sora.core.bosssnd")
	local was = { B.FIXED, B.GAIN, B.LEVEL }
	local bank, line = "se/se393.win32.scd", VO:match("^(.-)#")
	B.FIXED = { [bank] = { [84] = true, [60] = true }, [line] = { [9] = true } }
	B.GAIN, B.LEVEL = { [bank] = 1.68 }, { [bank] = 95, [line] = 85 }
	load()
	cv.kh2sora_snd_gain = o.gain or 1
	local e = boss(1) -- (his ring: 500 u round 1000, 2000, 10)
	me = fighter(7); me.pos = o.pos or Vector(9000, 9000, 10)
	me.GetNW2Entity = function(_, k) return k == "kh2sora_boss" and o.fights and e or nil end
	KH2Sora.BossScene = function(p) return p == me and o.scene and 12 or nil end
	KH2Sora.TownArenaHides = function(b) return b == e and o.hides == true end
	e.dorm = o.far == true
	at(10)
	send(e, rec("se", 0, 11, { id = 393084, x = 100, y = -50, z = 200 }), rec("bind", 1, 11, { id = 18 }), rec("bind", 2, 11, { id = 5 }), rec("voice", 0, 11, { cue = 9, prio = 5 }))
	run(11.6)
	local h = {}
	for _, p in ipairs(played) do h[p.path:match("kh2sora/(.+)%.wav")] = { p.level, p.vol } end
	B.FIXED, B.GAIN, B.LEVEL = was[1], was[2], was[3]
	KH2Sora.TownArenaHides, me = nil, nil
	return h
end
check.run("a sound KH2 plays as loud from everywhere (its SCD entry's bit 4) has no distance for a fighter, in the winner's scene and at the ring; for all others his sounds go down as any", function()
	for n, o in pairs({ fighter = { fights = true }, scene = { scene = true }, ["at the ring"] = { pos = Vector(1000, 2600, 10) } }) do
		local h = loud(o)
		for _, k in ipairs({ "se84", "se60", "v9" }) do check.eq(h[k][1], 0, n .. " " .. k) end
		check.eq(h.se48[1], 95, n .. ": not one of them")
	end
	for n, o in pairs({ far = {}, ["high over it"] = { pos = Vector(1000, 2000, 3000) }, ["he is not even sent"] = { far = true } }) do
		local h = loud(o)
		check.eq(h.se84[1], 75, n); check.eq(h.se84[2], 0.5, n .. ": his own volume")
		if not o.far then for _, k in ipairs({ "se60", "v9", "se48" }) do check.eq(h[k][1], 75, n .. " " .. k) end end
	end
	check.eq(next(loud({ hides = true })), nil, "he fights in Twilight Town's hidden arena, I am not there: nothing of his")
	local B = require("kh2sora.core.bosssnd") -- DATA se363, voice sephiroth: these entries have the bit
	check.eq(B.fixed("se/se363.win32.scd#19"), true, "a pillar of fire"); check.eq(B.fixed("se/se363.win32.scd#60"), true); check.eq(B.fixed("se/se363.win32.scd#18"), false)
	check.eq(B.fixed("voice/us/battle/sephiroth.win32.scd#11"), true, "his line to it"); check.eq(B.fixed("voice/us/battle/sephiroth.win32.scd#1"), false)
	check.eq(B.fixed("se/se393.win32.scd#84"), false, "Roxas' and Axel's: as they were tried"); check.eq(B.fixed(nil), false)
end)
check.run("the held fighter's own such sound, and what is left of a boss who is gone: the same for who is in it and who is not", function()
	local B = require("kh2sora.core.bosssnd")
	local was = B.FIXED
	B.FIXED = { ["se/se393.win32.scd"] = { [81] = true, [60] = true } }
	for n, o in pairs({ fighter = { true, 0 }, builder = { false, 75 }, hides = { true, nil, true } }) do
		load()
		local e, p = boss(1), fighter(11)
		me = o[1] and p or fighter(12); if me ~= p then me.pos = Vector(9000, 9000, 10) end
		KH2Sora.TownArenaHides = function() return o[3] == true end
		at(10)
		p.nw2.kh2sora_boss = e; hold(p, 253, 210, now)
		run(10.5); check.eq(played[1] and played[1].level, o[2], n)
		KH2Sora.TownArenaHides = nil
	end
	B.FIXED, me = was, nil
end)
-- (user on the clip beside KH2: "Yes, like KH2": the fire is played at 0.672)
check.run("his effects against his lines: the fixed ones 1.68 times, as Source plays such a sound weaker; all others keep KH2's own differences; the player's volume counts after the cut at full", function()
	local B, S = require("kh2sora.core.bosssnd"), "se/se363.win32.scd#"
	local l, v = B.mix(S .. "19", 75, 0.4, 1, true); check.eq(l, 0); check.near(v, 0.672, 1e-9, "the fire, as the user approved it")
	l, v = B.mix(S .. "60", 75, 1, 1, true); check.eq(l, 0); check.eq(v, 1, "not over full")
	for _, vol in ipairs({ 0.3, 0.6, 0.7, 0.8, 1 }) do l, v = B.mix(S .. "20", 75, vol, 1, true); check.eq(l, B.LEVEL["se/se363.win32.scd"]); check.near(v, vol, 1e-9) end
	l, v = B.mix("voice/us/battle/sephiroth.win32.scd#11", 75, 0.82, 1, true); check.eq(l, 0); check.near(v, 0.82, 1e-9, "a line: its own")
	l, v = B.mix("voice/us/battle/sephiroth.win32.scd#1", 75, 0.43, 1, true); check.eq(l, 85); check.near(v, 0.43, 1e-9)
	for _, k in ipairs({ S .. "19", S .. "20", "voice/us/battle/sephiroth.win32.scd#11" }) do l, v = B.mix(k, 75, 0.4, 1, false); check.eq(l, 75, k); check.eq(v, 0.4, k) end
	l, v = B.mix("se/se393.win32.scd#84", 75, 0.5, 1, true); check.eq(l, 75); check.eq(v, 0.5, "Roxas', Axel's: as they were tried")
	_, v = B.mix(S .. "60", 75, 0.5, 0.5, true); check.near(v, 0.5, 1e-9, "own volume 1, kh2sora_snd_gain 0.5: half of full"); _, v = B.mix(S .. "19", 75, 0, 0, true); check.eq(v, 0)
	local h, half = loud({ fights = true }), loud({ fights = true, gain = 0.5 })
	for _, k in ipairs({ "se84", "se60", "v9", "se48" }) do check.near(half[k][2], h[k][2] / 2, 1e-9, k) end
	check.near(h.se84[2], 0.84, 1e-9); check.near(h.v9[2], 0.6, 1e-9); check.near(h.se48[2], 0.5, 1e-9)
end)

check.run("obj_voice(9, 5) = cue 9 on him; the death motion's own voice does not cut it; kh2sora_snd_voice 0: no voice", function()
	load()
	local e = boss(1)
	at(10)
	send(e, rec("voice", 0, 11, { cue = 9, prio = 5 }))
	e.nw.MSlot, e.nw.MStart = 131, 11.05
	run(11.5)
	check.eq(names(), "v9"); check.eq(played[1].on, e); check.eq(played[1].chan, CHAN_VOICE); check.eq(played[1].stopped, nil)
	cv.kh2sora_snd_voice = 0
	send(e, rec("voice", 0, 13, { cue = 9, prio = 5 }))
	run(13.1); check.eq(#played, 1)
end)

check.run("his voice cues 20 / 22 are heard (his 202, 204, 210), each ends the line before it", function()
	load({ gen = function(t)
		local T = t.boss.roxas.trig
		T.roxas_202, T.roxas_131, T.roxas_5 = { { 0, "voice", 29 } }, { { 0, "voice", 20 } }, { { 0, "voice", 22 } }
	end })
	local e = boss(1)
	at(10)
	e.nw.MSlot, e.nw.MStart = 202, 10.05
	run(10.5); check.eq(names(), "v29"); check.eq(played[1].stopped, nil)
	e.nw.MSlot, e.nw.MStart = 131, 10.55; run(11)
	e.nw.MSlot, e.nw.MStart = 5, 11.05; run(12); check.eq(names(), "v29 v20 v22")
	check.eq(played[1].stopped, true); check.eq(played[2].stopped, true); check.eq(played[3].stopped, nil)
end)

-- KH2 footage, 40 long combos: 17, 11, 14, 16 are heard, 10 and 12 are not (parity sheet, attack 2). Triggers and clip lengths: DATA
check.run("the long combo says four lines, not six; the stagger's cry still cuts the last one", function()
	local LEN = { [17] = 0.491, [10] = 0.279, [11] = 0.341, [12] = 0.327, [14] = 0.379, [16] = 0.403, [0] = 0.37 }
	for _, step in ipairs({ 60, 30, 144 }) do
		load({ gen = function(t)
			for c, s in pairs(LEN) do
				t.boss.roxas.voice[c] = VO .. c
				t.files[VO .. c] = { file = "kh2sora/v" .. c .. ".wav", vol = 0.6, dur = s }
			end
			t.boss.roxas.trig.roxas_202 = { { 27, "voice", 17 }, { 58, "voice", 10 }, { 78, "voice", 11 }, { 95, "voice", 12 }, { 119, "voice", 14 }, { 203, "voice", 16 } }
			t.boss.roxas.len.roxas_202 = { 266, 266 }
			t.boss.roxas.trig.roxas_131 = { { 0, "voice", 0 } }
		end })
		local e = boss(1)
		at(10)
		e.nw.MSlot, e.nw.MStart = 202, 10.05
		run(10.05 + 212 / 60, step); check.eq(names(), "v17 v11 v14 v16", step)
		e.nw.MSlot, e.nw.MStart = 131, 10.05 + 213 / 60
		run(14, step); check.eq(names(), "v17 v11 v14 v16 v0", step); check.eq(played[4].stopped, true)
	end
end)

check.run("a build that says so (the PS2 disc's Sephiroth): each line of the motion cuts the one before it, as the EXE's own test has it", function()
	for _, cuts in ipairs({ false, true }) do
		load({ gen = function(t)
			for c, s in pairs({ [6] = 0.41, [8] = 0.45, [9] = 0.41 }) do
				t.boss.roxas.voice[c] = VO .. c
				t.files[VO .. c] = { file = "kh2sora/v" .. c .. ".wav", vol = 0.6, dur = s }
			end
			t.boss.roxas.cuts = cuts or nil
			t.boss.roxas.trig.roxas_202 = { { 20, "voice", 6 }, { 40, "voice", 8 }, { 56, "voice", 9 }, { 85, "voice", 6 }, { 121, "voice", 8 } }
		end })
		local e = boss(1)
		at(10)
		e.nw.MSlot, e.nw.MStart = 202, 10.05
		run(13); check.eq(names(), cuts and "v6 v8 v9 v6 v8" or "v6 v9 v6 v8", tostring(cuts))
		send(e, rec("voice", 0, 13.1, { cue = 9, prio = 5 }))
		e.nw.MStart = 13.0
		run(13.5); check.eq(names():match("%S+$"), "v9", "a higher one still holds")
	end
end)

-- Data Axel's storm (tests/test_bosssnd.lua): the script's 23 and the record of 205 come together, the blend's 5 GFR first
check.run("the storm: 23, then 17 twice, not four times, and no 12; 22 in the run-up", function()
	local LEN = { [23] = 1.843, [17] = 0.45, [12] = 0.6, [22] = 0.623 }
	for _, fps in ipairs({ 20, 30, 60, 144 }) do
		load({ gen = function(t)
			for c, s in pairs(LEN) do
				t.boss.roxas.voice[c] = VO .. c
				t.files[VO .. c] = { file = "kh2sora/v" .. c .. ".wav", vol = 0.6, dur = s }
			end
			t.boss.roxas.trig.roxas_205 = { { 105, "voice", 17 }, { 121, "voice", 17 }, { 142, "voice", 17 }, { 158, "voice", 17 }, { 177, "voice", 12 } }
			t.boss.roxas.trig.roxas_216 = { { 20, "voice", 22 } }
			t.boss.roxas.len.roxas_205, t.boss.roxas.len.roxas_216 = { 228, 228 }, { 176, 176 }
		end })
		local e = boss(1)
		at(10)
		send(e, rec("voice", 0, 11, { cue = 23, prio = 0 }))
		e.nw.MSlot, e.nw.MStart, e.nw.MSpeed, e.nw.MBlend = 205, 11, 0, 8
		run(11.05, fps)
		e.nw.MStart, e.nw.MSpeed = 11 + 5 / 60, 1
		run(11 + 230 / 60, fps)
		check.eq(names(), "v23 v17 v17", fps)
		check.near(played[2].t - LERP, 11 + 126 / 60, 1.01 / fps); check.near(played[3].t - LERP, 11 + 163 / 60, 1.01 / fps)
		e.nw.MSlot, e.nw.MStart, e.nw.MBlend = 216, 11 + 233 / 60, 0
		run(15.5, fps); check.eq(names(), "v23 v17 v17 v22", fps)
	end
end)

check.run("an effect that stays for minutes makes its sound once, a looping element too (his floor: 10, 11, 7)", function()
	load()
	EL[10], EL[11] = row(393017, { total = 240 }), row(393018, { loop = true, total = 120, tail = 90 })
	local e = boss(1)
	at(10)
	send(e, rec("start", 1, 11, { id = 10 }), rec("start", 2, 11, { id = 11 }))
	run(131, 20); check.eq(names(), "se17 se18", "two minutes")
	send(e, rec("loop_end", 2, 132, {})); run(136, 20); check.eq(#played, 2, "nor when it goes out")
end)

check.run("se393 cues 37 / 51 / 61 / 62 and a voice cue without a clip are silent without an error; that cue ends the line before it", function()
	load({ gen = function(t)
		t.boss.roxas.trig.roxas_202 = { { 0, "voice", 29 } }
		t.boss.roxas.trig.roxas_131 = { { 0, "voice", 99 }, { 10, "se", 393037 } }
	end })
	local e = boss(1)
	at(10)
	e.nw.MSlot, e.nw.MStart = 202, 10.05
	run(10.5); check.eq(names(), "v29"); check.eq(played[1].stopped, nil)
	e.nw.MSlot, e.nw.MStart = 131, 10.55
	run(12); check.eq(names(), "v29"); check.eq(played[1].stopped, true, "KH2 gives the voice slot to that cue")
	send(e, rec("bind", 1, 12, { id = 19 }), rec("bind", 2, 12, { id = 20 }), rec("start", 3, 12, { id = 38 }))
	run(13); check.eq(#played, 1)
	for _, id in ipairs({ 393037, 393061, 393062, 393051 }) do check.eq(count("id=" .. id .. " key=none"), 1, id) end
end)

check.run("his motion: a sound still on is not started again; the next motion fades it", function()
	load()
	local e = boss(1)
	at(10)
	e.nw.MSlot, e.nw.MStart = 5, 10.05
	run(10.5); check.eq(names(), "se18", "10 GFR later the 1 s clip still sounds (EXE)"); check.eq(played[1].on, e)
	check.eq(played[1].faded, nil)
	e.nw.MSlot, e.nw.MStart = 1, 10.55
	run(10.6); check.near(played[1].faded, 10 / 240, 1e-9)
	run(12.5); check.eq(names(), "se18 se17 se17", "the walk's loop")
end)

check.run("an effect's sound starts with its first picture, by the record's time, once; it fades when the effect is over", function()
	load()
	local e = boss(1)
	at(10)
	send(e, rec("bind", 1, 11, { id = 18 }), rec("bind", 2, 11, { id = 6 }))
	run(11.45); check.eq(#played, 0)
	run(11.55); check.eq(names(), "se60"); check.near(played[1].t - LERP, 11.5, 0.02); check.eq(played[1].on, e, "tied to his bone: it moves with him")
	send(e, rec("kill", 1, 11.8))
	run(12); check.near(played[1].faded, 0.5, 1e-9, "EXE"); check.near(played[1].fadedAt - LERP, 11.8, 0.02)
	send(e, rec("bind", 3, 12.5, { id = 18 }), rec("kill", 3, 12.9))
	run(14); check.eq(#played, 1, "gone before its delay had run")
	send(e, rec("bind", 4, 15, { id = 18 }))
	at(15.6); check.eq(#played, 2, "the message 0.6 s late: counted from the record, 0.1 s after its picture")
	send(e, rec("bind", 5, 16, { id = 18 }))
	at(17.1); check.eq(#played, 2, "0.6 s after its first picture: not any more")
	send(e, rec("bind", 6, 18, { id = 5 }))
	run(20); check.eq(names(2), "se48", "a looping effect's sound: once")
end)

check.run("effects at a point sound there; a start on both calls at once is heard once; tied at its start: from that spot", function()
	load()
	local e = boss(1)
	at(10)
	send(e, rec("start_pos", 1, 11, { id = 14, x = 0, y = 0, z = 254 }), rec("start_pos", 2, 11, { id = 14, x = 0, y = 0, z = -254 }))
	run(11.1); check.eq(names(), "se33 se33", "two light columns")
	check.near(played[1].at.x, 1100, 1e-6); check.near(played[2].at.x, 900, 1e-6)
	send(e, rec("start", 3, 12, { id = 39 }), rec("limit", 4, 12, { id = 39 }))
	run(12.1); check.eq(names(2), "se39", "element 39 (effect_start + limit_start)")
	e.pos, e.yaw = Vector(0, 0, 0), 0
	send(e, rec("bind", 5, 13, { id = 71 }))
	run(13.1); check.eq(names(3), "se60"); check.eq(played[4].on, nil)
	check.near(math.abs(played[4].at.x), 918 / U.KHCM_PER_UNIT, 1e-3, "9 m from him"); check.near(played[4].at.y, 0, 1e-3)
	send(e, rec("start_pos", 6, 14, { id = 16, x = 0, y = 0, z = 0 }))
	run(16.5); check.eq(names(4), "se63 se63 se63", "a looping cue goes on while the effect lives")
	send(e, rec("kill", 6, 16.6))
	run(19); check.eq(#played, 7)
	e.space = nil
	send(e, rec("start_pos", 7, 20, { id = 14, x = 0, y = 0, z = 0 }))
	run(20.1); check.eq(played[8].on, e, "no ring (yet): at him")
end)

check.run("review: an effect's sound and his motion's are the same sound at one place when he slides: both ask where he is drawn", function()
	load()
	local e = boss(1); at(10)
	KH2Sora.BossPlace = function() return Vector(5000, 0, 0), 0 end -- (the entity's own is the engine's late one)
	send(e, rec("bind", 1, 10.5, { id = 5 }))
	at(10.5 + 1.5 / 60); check.eq(#played, 1)
	send(e, rec("se", 0, 10.5 + 1 / 60, { id = 393048, x = nil }))
	e.space = nil
	at(10.5 + 2 / 60); check.eq(#played, 1, "heard already: " .. names())
end)

check.run("held in 253: cue 81 at frame 1 on the held fighter, on 4 clients with their own frame rates, once each", function()
	for c, fps in ipairs({ 30, 60, 144, 300 }) do
		load()
		boss(1)
		local ps = { fighter(11), fighter(12), fighter(13), fighter(14) }
		at(10)
		local p = ps[3]
		p.nw2 = { kh2sora_cap = 253, kh2sora_capseq = "roxas_cap253", kh2sora_caplen = 210, kh2sora_capt = now - LERP }
		run(10.7, fps); check.eq(names(), "se81", "client " .. c); check.eq(played[1].on, p, "at him only")
		check.near(played[1].t - LERP - p.nw2.kh2sora_capt, 1 / 60, 1 / fps + 1e-6)
		p.nw2.kh2sora_cap, p.nw2.kh2sora_capseq, p.nw2.kh2sora_capt = 254, "roxas_cap254", now - LERP
		run(11.3, fps); check.eq(names(), "se81 se82 se74 land"); check.near(played[1].faded, 10 / 240, 1e-9)
		p.nw2.kh2sora_cap, p.nw2.kh2sora_capseq = 0, ""
		run(11.4, fps); check.near(played[2].faded, 10 / 240, 1e-9, "let go")
	end
end)

check.run("somebody who comes in the middle of it hears no old sounds, only what comes", function()
	load()
	local e, p = boss(1), fighter(11)
	e.nw.MSlot, e.nw.MStart = 202, 9
	p.nw2 = { kh2sora_cap = 253, kh2sora_capseq = "roxas_cap253", kh2sora_caplen = 210, kh2sora_capt = 9 }
	e.dorm, p.dorm = true, true
	at(10); run(10.2)
	send(e, rec("bind", 1, 10.1, { id = 18 }))
	e.dorm, p.dorm = false, false
	run(10.3); check.eq(names(), "", "GFR 78 of both")
	run(12); check.eq(names(), "se60 sora5 se56", "the effect's own time comes; Sora's voice at 120, element 66 at 126")
	load()
	e = boss(1); e.nw.MSlot, e.nw.MStart = 131, 5
	at(10); run(12); check.eq(#played, 0, "joined")
end)

check.run("the capture effects' sounds: 66 (253, frame 126) and 76 (254, frame 10) near the held one, 69 on his own client only", function()
	for c = 11, 14 do
		load()
		boss(1)
		for i = 11, 14 do fighter(i) end
		me = ents_[c]
		at(10)
		local p, t0 = ents_[13], now
		hold(p, 253, 210, t0)
		run(t0 - LERP + 126.5 / 60, 240); check.eq(names(), "se81 sora5", "not before frame 126 + its delay")
		run(t0 - LERP + 128 / 60, 240)
		check.eq(names(2), c == 13 and "se56 se58" or "se56", "client " .. c); check.eq(played[3].on, p); check.near(played[3].t - t0, 127 / 60, 0.01)
		p.pos = Vector(777, 0, 0)
		local n, t1 = #played, now
		hold(p, 254, 200, t1)
		run(t1 - LERP + 3 / 60, 240)
		check.near(played[3].faded, 0.5, 1e-9, "66 (fade 0) ends with its motion: an effect's sound, 120 / 240 s")
		if c == 13 then check.eq(played[4].faded, nil, "69 is not tied: it plays out") end
		check.near(played[1].faded or 10 / 240, 10 / 240, 1e-9)
		run(t1 - LERP + 12 / 60, 240)
		check.eq(names(n), "se82 se74"); check.eq(played[n + 2].on, nil); check.eq(played[n + 2].at.x, 777, "76: from the spot it started at")
	end
end)

check.run("a hitch over frame 126 of a hold: 66 is heard on every client, once; more than 0.5 s after it is not", function()
	for c = 11, 14 do
		load(); boss(1)
		for i = 11, 14 do fighter(i) end
		me = ents_[c]
		at(10); local t0 = now; hold(ents_[13], 253, 210, t0)
		run(t0 - LERP + 90 / 60); local n = #played
		at(t0 - LERP + 130 / 60)
		check.eq(names(n), c == 13 and "sora5 se56 se58" or "sora5 se56", "client " .. c)
		run(t0 - LERP + 150 / 60); check.eq(#played, n + (c == 13 and 3 or 2), "once")
	end
	load(); boss(1); local p = fighter(11); at(10); local t0 = now; hold(p, 253, 210, t0)
	run(t0 - LERP + 90 / 60); local n = #played; at(t0 - LERP + 160 / 60); check.eq(#played, n)
end)

check.run("half of a hold's values here: nothing starts and nothing ends; started right once they are complete", function()
	load({ gen = function(t) t.files[SE .. 81].dur = 3.7 end })
	boss(1)
	local p = fighter(11)
	for _, k in ipairs({ "kh2sora_capt", "kh2sora_caplen", "kh2sora_capseq" }) do
		at(10); hold(p, 253, 210, now); p.nw2[k] = nil
		at(10.05); check.eq(#played, 0, k)
	end
	at(10.1); hold(p, 253, 210, now); run(10.2); check.eq(names(), "se81")
	hold(p, 254, 200, now); p.nw2.kh2sora_capseq = "roxas_cap253" -- the next one's name is not here yet
	run(10.25); check.eq(names(), "se81"); check.eq(played[1].faded, nil, "the last one goes on")
	p.nw2.kh2sora_capseq = "roxas_cap254"
	run(10.3); check.eq(names(), "se81 se82"); check.near(played[1].faded, 10 / 240, 1e-9)
end)

check.run("an effect that stays where it began sounds from there: the time of its start is asked for, not now", function()
	load()
	local e = boss(1); at(10)
	KH2Sora.BossPlace = function(_, t) return Vector(t < 11.2 and 5 or 500, 0, 0), 0 end
	EL[71].off = { 0, 0, 0 }
	send(e, rec("bind", 1, 11, { id = 71 }), rec("bind", 2, 11.3, { id = 71 }))
	at(11.4); check.eq(names(), "se60 se60"); check.eq(played[1].at.x, 5); check.eq(played[2].at.x, 500)
end)

check.run("let go: 66's sound fades as an effect's, not as the motion's; he dies or his boss goes: at once the same", function()
	for _, how in ipairs({ "free", "dies", "boss gone", "leaves" }) do
		load()
		local e, p = boss(1), fighter(11)
		p.nw2.kh2sora_boss = e
		at(10); hold(p, 253, 210, now); run(10 + 130 / 60)
		check.eq(names(), "se81 sora5 se56"); check.eq(played[3].faded, nil)
		if how == "free" then free(p) elseif how == "dies" then p.dead = true elseif how == "leaves" then p.removed = true; players = {} else e.removed = true end
		run(10 + 132 / 60); check.near(played[3].faded, 0.5, 1e-9, how)
	end
end)

check.run("held by an ordinary enemy: the capture's sounds end at once when it goes, as a boss's", function()
	load()
	local m, p = boss(1), fighter(11)
	boss(2) -- (somebody else is still here: else all ends anyway)
	m.kh2sora_mob = true
	p.nw2.kh2sora_mob = m
	at(10); hold(p, 253, 210, now); run(10 + 130 / 60)
	check.eq(names(), "se81 sora5 se56"); check.eq(played[3].faded, nil)
	m.removed = true
	run(10 + 132 / 60); check.near(played[3].faded, 0.5, 1e-9)
end)

check.run("a hold that ends, or a fighter who goes, stops the capture's long cues; also when it ends out of sight", function()
	for _, how in ipairs({ "leaves", "out of sight", "out of sight, seen again" }) do
		load({ gen = function(t) t.files[SE .. 81].dur = 3.7 end })
		boss(1)
		local p = fighter(11)
		at(10); hold(p, 253, 210, now); run(10.5); check.eq(names(), "se81")
		if how == "leaves" then
			p.removed = true; players = {}; run(10.52)
		else
			p.dorm = true; run(10.6); check.eq(played[1].faded, nil, "still held: it goes on")
			if how == "out of sight" then free(p); run(10.65) else p.dorm = nil; run(10.65); check.eq(played[1].faded, nil, "seen again, the same hold"); free(p); run(10.7) end
		end
		check.near(played[1].faded or 0, 10 / 240, 1e-9, how); check.eq(#played, 1)
	end
end)

check.run("D-BOSS-607: the sound of his arrival or farewell has no place: on this player alone, full, and it can go out; a build without it is silent", function()
	load({ gen = function(t) t.boss.roxas.se[7315041] = "se/se7315.win32.scd#41"; t.files["se/se7315.win32.scd#41"] = { file = "kh2sora/scene.wav", vol = 0.9, dur = 9 } end })
	local e = boss(1); me = fighter(11); at(10)
	check.eq(KH2Sora.BossSceneSound(e, 7315041), true); check.eq(names(), "scene"); check.eq(played[1].on, me); check.eq(played[1].at, nil); check.near(played[1].vol, 0.9, 1e-6)
	run(12); check.eq(played[1].faded, nil); KH2Sora.BossSceneSound(); check.near(played[1].faded, 0.5, 1e-9); KH2Sora.BossSceneSound()
	check.eq(KH2Sora.BossSceneSound(e, 7315051), true, "none in this build: asked once"); check.eq(#played, 1)
	cv.kh2sora_feature_sound = 0; check.eq(KH2Sora.BossSceneSound(e, 7315041), true); check.eq(#played, 1); cv.kh2sora_feature_sound = 1
	-- the last turn was a friend's, held by another one who fights where this player is not (Twilight Town's arena): his own scene is heard all the same
	local m, p = boss(3), fighter(12); p.nw2.kh2sora_boss = m; KH2Sora.TownArenaHides = function(x) return x == m end; hold(p, 253, 210, now); run(12.5)
	local n = #played; KH2Sora.BossSceneSound(e, 7315041); check.eq(#played, n + 1); check.eq(played[n + 1].path:find("scene", 1, true) ~= nil, true); KH2Sora.BossSceneSound()
	KH2Sora.TownArenaHides, m.removed, p.alive = nil, true, false; n = #played
	local f = boss(2); f.look = "wait"; check.eq(KH2Sora.BossSceneSound(f, 7315041), false, "not known here yet: ask again"); f.look = nil; check.eq(KH2Sora.BossSceneSound(f, 7315041), true); check.eq(#played, n + 1)
end)

check.run("no boss: no player is asked for anything; the last one gone ends what a held fighter still sounds", function()
	load()
	local asked = 0
	for i = 11, 14 do
		local p = fighter(i)
		local get = p.GetNW2Int
		p.GetNW2Int = function(...) asked = asked + 1 return get(...) end
	end
	at(10); run(10.5); check.eq(asked, 0)
	local e = boss(1); run(10.6); check.eq(asked > 0, true)
	hold(players[3], 253, 210, now); run(11); check.eq(names(), "se81")
	run(10.6 + 128 / 60); local n = #played; check.eq(names(), "se81 sora5 se56")
	e.removed = true; run(now - LERP + 0.02); check.near(played[n].faded, 0.5, 1e-9)
	asked = 0; run(now - LERP + 0.5); check.eq(asked, 0)
end)

check.run("his voice stops when he goes and with the switch", function()
	for _, how in ipairs({ "gone", "off" }) do
		load()
		local e = boss(1); at(10)
		send(e, rec("voice", 0, 11, { cue = 9, prio = 5 })); run(11.1); check.eq(names(), "v9")
		if how == "gone" then KH2Sora.BossSndDrop(e); e.removed = true else cv.kh2sora_feature_sound = 0 end
		run(11.2); check.eq(played[1].stopped, true, how)
	end
end)

check.run("what falls due while he, or the held one, is out of sight is not heard then nor later", function()
	load()
	local e, p = boss(1), fighter(11)
	at(10)
	e.nw.MSlot, e.nw.MStart = 1, 10.05 -- the walk: 393017 at GFR 14, then every 76
	hold(p, 253, 210, now); run(10.1); check.eq(names(), "se81")
	e.dorm, p.dorm = true, true
	run(10 + 130 / 60); check.eq(names(), "se81", "17 at 14 and 90, Sora's voice at 120, 66 at 126")
	e.dorm, p.dorm = nil, nil
	run(12.3); check.eq(names(), "se81"); run(12.95); check.eq(names(), "se81 se17", "the walk's third round")
	load(); boss(1); p = fighter(11); at(10); run(10.1)
	p.dorm = true; run(10.2); hold(p, 253, 210, now); run(10.4); check.eq(#played, 0, "a hold that begins out of sight")
	free(p); run(10.5); p.dorm = nil; hold(p, 254, 200, now - 0.3); run(10.52); check.eq(#played, 0, "one he is seen in again, 0.3 s old")
end)

check.run("a sound of his motion that the script plays there at the same moment is heard once", function()
	load()
	local e = boss(1)
	e.space = Vector(100, 0, 0) -- (his place)
	at(10)
	e.nw.MSlot, e.nw.MStart = 1, 11 - 14 / 60
	send(e, rec("se", 0, 11, { id = 393017, x = 0, y = 0, z = 0 }))
	run(11.1); check.eq(names(), "se17")
end)

check.run("the finish scene: an effect's sound waits through the freeze with its picture", function()
	load()
	local e = boss(1); at(10)
	EL[0] = row(-1, { loop = true, total = 240, bound = true, bone = 120, flags = 581, delay = 1 })
	send(e, rec("bind", 1, 11, { id = 18 }), rec("death", 2, 11.25, { id = 0 })) -- 18: 30 GFR of delay, 15 of them left at the scene's start
	run(11.25 + 103 / 60); check.eq(#played, 0, "frozen until GFR 104")
	run(11.25 + 118 / 60); check.eq(#played, 0); run(11.25 + 120.5 / 60); check.eq(names(), "se60")
end)

check.run("a blended motion's first sound comes when the blend is over (his 202, blend 8, cue 29)", function()
	load()
	local e = boss(1); at(10)
	e.nw.MSlot, e.nw.MStart, e.nw.MSpeed, e.nw.MBlend = 202, 11, 0, 8
	run(11.05)
	e.nw.MStart, e.nw.MSpeed = 11.1, 1
	run(11.09); check.eq(#played, 0); run(11.13); check.eq(names(), "v29"); check.near(played[1].t - LERP, 11.1, 0.02)
end)

check.run("a hit's sound: an se at the fighter, 500005 = se500 cue 5 (his Keyblades have no bank)", function()
	load()
	local e = boss(1)
	at(10)
	send(e, rec("se", 0, 11, { id = 500005, x = 0, y = 0, z = 0 }), rec("se", 0, 11, { id = 500006, x = 0, y = 0, z = 0 }))
	run(11.1); check.eq(names(), "hit5"); check.eq(played[1].at.x, 1000)
end)

check.run("on another object: element 70 sounds at that fighter; an unknown one nowhere", function()
	load()
	local e, p = boss(1), fighter(12)
	at(10)
	send(e, rec("bind_other", 1, 11, { id = 70, ent = 12 }), rec("bind_other", 2, 11, { id = 70, ent = 0 }))
	run(11.1); check.eq(#played, 1); check.eq(played[1].on, p)
end)

check.run("two bosses keep their sounds apart; one that goes takes his with him", function()
	load()
	local a, b = boss(1), boss(2)
	at(10)
	send(a, rec("bind", 1, 11, { id = 5 })); send(b, rec("bind", 1, 11, { id = 5 }))
	run(11.1); check.eq(#played, 2); check.eq(played[1].on ~= played[2].on, true)
	a.removed = true
	run(11.2)
	for _, h in ipairs(played) do check.eq(h.faded ~= nil, h.on == a) end
end)

check.run("an older build has no boss.roxas: one line, no sound, no error; no clips at all: cl_sound.lua has said it", function()
	load({ gen = function(t) t.boss = nil end })
	local e = boss(1)
	fighter(11).nw2 = { kh2sora_cap = 253, kh2sora_capseq = "roxas_cap253", kh2sora_caplen = 210, kh2sora_capt = 100 }
	send(e, rec("voice", 0, 100, { cue = 9, prio = 5 }))
	at(100); run(103)
	check.eq(#played, 0); check.eq(count("SOUND boss roxas: none in this build (run Setup)"), 1)
	load({ nogen = true })
	send(boss(1), rec("voice", 0, 100, { cue = 9, prio = 5 }))
	at(100); run(101); check.eq(#played, 0); check.eq(count("SOUND boss"), 0); check.eq(count("SOUND off"), 1)
	load({ nofx = true })
	e = boss(1); at(10)
	send(e, rec("bind", 1, 11, { id = 5 }), rec("voice", 0, 11, { cue = 9, prio = 5 }))
	run(11.1); check.eq(names(), "v9", "a gen table without the elements: the rest plays")
end)

check.run("a switch off, a stand-in, the test boss: silent", function()
	for _, n in ipairs({ "kh2sora_feature_bosses", "kh2sora_feature_sound" }) do
		load(); local e = boss(1); at(10)
		send(e, rec("bind", 1, 11, { id = 5 })); run(11.1); check.eq(#played, 1)
		cv[n] = 0
		send(e, rec("voice", 0, 11.2, { cue = 9, prio = 5 })); run(11.5)
		check.eq(#played, 1, n); check.eq(played[1].stopped, true, n)
	end
	for _, look in ipairs({ "standin", "stock" }) do
		load(); local e = boss(1); e.look = look; at(10)
		send(e, rec("voice", 0, 11, { cue = 9, prio = 5 })); run(12); check.eq(#played, 0, look)
	end
	load(); local e = boss(1); e.look = "wait"; at(10)
	send(e, rec("voice", 0, 11, { cue = 9, prio = 5 })); run(10.9); e.look = nil; run(11.1)
	check.eq(names(), "v9", "his name comes a moment later")
end)

check.run("Data Axel plan Task 19: each message goes on to the map's darkness, with the sounds off too", function()
	load()
	local e, got = boss(1), 0
	KH2Sora.BossDimEvents = function(ent, recs) check.eq(ent, e); got = got + #recs end
	local l = rec("light", 1, 11, { r = 80, g = 80, b = 80, n = 60, out = false })
	send(e, l); cv.kh2sora_feature_sound = 0; send(e, l); check.eq(got, 2)
	cv.kh2sora_feature_sound = 1; at(10.9); send(e, l); run(12); check.eq(#played, 0, "it is no sound"); check.eq(#logs > 0 and count("rror"), 0)
end)

check.run("D-BOSS-55: a weapon of his has his cues; its motions' sounds come as the server's", function()
	load(); local e = boss(1, "roxas_light"); e.kh2sora_boss, e.kh2sora_ally = nil, true
	KH2Sora.BossList = function(a) return a and { e } or {} end; at(10)
	send(e, rec("se", 0, 11, { id = 393081, x = 0, y = 0, z = 0 })); run(11.2)
	check.eq(names(), "se81")
end)

check.run("D-BOSS-542: a sound of the four with several pitches: one take for a whole sound, the same for every player, another one at another time; the published bosses' as before", function()
	local real, calls = math.random, 0
	local function takes(name, t, o) -- -> the takes of its rounds, one after the other
		load({ gen = function(g)
			local f = g.files[SE .. "63"]; f.variants = { "kh2sora/se63_v1.wav", "kh2sora/se63_v2.wav", "kh2sora/se63_v3.wav" }
			g.boss[name] = g.boss.roxas
		end })
		EL[16] = row(393063, { loop = true, total = 240, bound = o and o.bound or false, bone = 0 })
		local e = boss(1, name); if o and o.far then fighter(3); me = fighter(4) end
		at(t - 0.5); send(e, rec("start", 1, t, { id = 16 })); run(t + 3.5, o and o.fps)
		local l = {}
		for _, p in ipairs(played) do l[#l + 1] = p.path:match("se63_?v?(%d?)") end
		return l
	end
	math.random = function(n) calls = calls + 1; return n and calls % n + 1 or 0.5 end
	local ok, err = pcall(function()
		for _, bound in ipairs({ false, true }) do
			local seen, n = {}, 0
			for k = 0, 39 do
				local t = 11 + k * 1.37
				local a, b = takes("larxene", t, { bound = bound }), takes("larxene", t, { bound = bound, fps = 25, far = true })
				check.eq(#a >= 3, true, "rounds " .. #a)
				for i = 1, #a do check.eq(a[i], a[1], "one pitch from its start to its end") end
				check.eq(b[1], a[1], "the same for another player")
				seen[a[1]] = (seen[a[1]] or 0) + 1
			end
			for _, c in pairs(seen) do n = n + 1; check.eq(c >= 4, true, "each take now and then") end
			check.eq(n, 4)
		end
		check.eq(calls, 0)
		local l = takes("roxas", 11); check.eq(calls >= 3, true, "his as before: a throw for each round"); check.eq(l[1] ~= l[2], true)
	end)
	math.random = real
	if not ok then error(err, 0) end
end)

check.run("the files are sent to the clients and loaded after cl_boss and cl_sound", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	for _, n in ipairs({ "core/bosssnd", "core/ring", "cl_bosssnd" }) do
		check.eq(init:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n)
	end
	local i = init:find('include("kh2sora/cl_bosssnd.lua")', 1, true)
	check.eq(i > init:find('include("kh2sora/cl_sound.lua")', 1, true) and i > init:find('include("kh2sora/cl_boss.lua")', 1, true), true)
end)

check.run("Task 15, fix round 1: 8 fighters at the wall: his columns (47, no sound) take no place in the sound list; the floor's loop is never pushed out", function()
	load(); EL[11], EL[47] = row(393018, { loop = true, total = 120, tail = 90 }), row(-1, { total = 140 })
	local G = KH2Sora.GenLoad.read(nil, "kh2sora/gen/sounds.lua"); G.boss.axel = G.boss.roxas
	local e, f = boss(1, "axel"), fighter(2); at(10)
	local Play = require("kh2sora.core.bossfxplay"); local step, new, starts, q = Play.step, Play.new, {}, nil
	Play.step = function(q_, r, el) q = q_; if r.id then starts[r.id] = (starts[r.id] or 0) + 1 end return step(q_, r, el) end
	local ok, err = pcall(function()
		send(e, rec("start", 1, 11, { id = 11 }))
		for k = 0, 9 do
			local l = {}
			for i = 1, 8 do l[#l + 1] = rec("start", 100 + k * 8 + i, 11.5 + k / 2, { id = 47 }); l[#l + 1] = rec("set_pos", 100 + k * 8 + i, 11.5 + k / 2, { x = 0, y = 0, z = 0 }) end
			for i = 1, 40 do l[#l + 1] = rec("hit", -(k * 40 + i), 11.5 + k / 2, { id = 38, ent = 2, x = 0, y = 0, z = 0, yaw = 0 }) end
			send(e, unpack(l))
		end
		run(16.2)
	end)
	Play.step = step
	if not ok then error(err, 0) end
	check.eq(starts[47], nil); check.eq(starts[38], 400); check.eq(#q.live, 64); check.eq(Play.map(q, 1) ~= nil, true, "the floor")
	-- a column that had a sound would be heard
	load(); EL[47] = row(393018, { total = 140 }); G = KH2Sora.GenLoad.read(nil, "kh2sora/gen/sounds.lua"); G.boss.axel = G.boss.roxas
	e = boss(1, "axel"); at(10); send(e, rec("start", 1, 11, { id = 47 })); run(12); check.eq(names(), "se18")
end)
