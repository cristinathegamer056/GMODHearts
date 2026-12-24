-- Data Axel's voice and sounds on a build of the player's own (Data Axel plan Task 19). Opt-in: KH2SORA_AXEL_GEN = a build's lua/kh2sora/gen/boss_axel.lua (PC or
-- PS2, never git), with its sounds.lua beside it or in KH2SORA_AXEL_SOUNDS; KH2SORA_AXEL_SOUNDS2 = the other disc's sounds.lua. Without the first: SKIP.
-- The times are FOOTAGE (three fights of KH2, found by their own clips): GFR after the line his script begins with.
local check = require("lib.check")
local Sim = require("lib.axel_sim")
local BossSnd, BossDraw = require("kh2sora.core.bosssnd"), require("kh2sora.core.bossdraw")

check.run("his song is 151, for walking and fighting alike (DATA ard/tt20.ard)", function()
	local Music, song = require("kh2sora.core.music"), require("kh2sora.core.bossgen").SONGS.axel
	local set = Music.boss({ tracks = { ["151"] = {} } }, song)
	check.eq(set.name, "The 13th Struggle"); check.eq(set.field .. set.battle, "151151"); check.eq(Music.boss({ tracks = {} }, song), nil)
end)

local REAL = os.getenv("KH2SORA_AXEL_GEN")
if not REAL or REAL == "" then print("SKIP Data Axel's sounds: KH2SORA_AXEL_GEN is not set") return end
local raw = dofile(REAL)
local def = assert(require("kh2sora.core.bossgen").def("axel", raw))
local snd = dofile(os.getenv("KH2SORA_AXEL_SOUNDS") or (REAL:gsub("boss_axel%.lua$", "sounds.lua")))
local sec = assert(snd.boss and snd.boss.axel, "this build has no sounds of his")
local ALL = { [444] = true, [490] = true, [443] = true }
-- named somewhere and without a clip, each with its reason
local SILENT = { voice20 = "motion 215 names it, no act of his starts 215, and KH2's bank has no audio for it" }

local M = BossSnd.motions(sec, "axel", def.captures)
-- a whole fight as cl_bosssnd.lua hears it: { { f, "v23" | "x10" (lost), motion } .. }, and every sound id the script itself plays
local function listen(seed, damage, each)
	local s, st, v, out, nth, begun, rec = Sim.new(def, { seed = seed, press = ALL, damage = damage }), BossSnd.track(), {}, {}, 0, nil, nil
	local function say(cue, prio, f, at)
		local f0 = snd.files[sec.voice[cue] or ""]
		local ok = BossSnd.voice(v, s.f / 60, prio, f0 and f0.dur or 0, f and nth, f, at, begun)
		if f0 then out[#out + 1] = { s.f, (ok and "v" or "x") .. cue, s.boss.motion.slot } end
	end
	for _ = 1, 30000 do
		if s:step() ~= "on" then break end
		local t = s.f / 60
		for _, e in ipairs(s.events or {}) do
			if each then each(e) end
			if e[1] == "voice" then say(e[2], e[3] or 0, nil, t) end
		end
		rec = BossDraw.anchor(def, rec, BossDraw.now(s.boss), t) or rec
		local evs = rec and BossSnd.motion(st, "axel", rec, t, M) or {}
		for i, e in ipairs(evs) do
			if e == BossSnd.CUT then nth, begun = nth + 1, evs.at[i] elseif e.kind == "voice" then say(e.id, e.prio or 0, e.f, evs.at[i]) end
		end
	end
	return out
end
local FIGHTS, played = {}, {}
for seed = 1, 6 do
	FIGHTS[seed] = listen(seed, seed % 2 == 0 and 8 or 40, function(e) if (e[1] == "se" or e[1] == "voice") and e[2] > 0 then played[e[1] .. e[2]] = "his script" end end)
end
-- the lines from the one that starts with `first` on, as "<GFR after it><v|x><cue>"
local function after(first, len)
	local got = {}
	for _, l in ipairs(FIGHTS) do
		for i, e in ipairs(l) do
			if e[2] == first then
				local t = {}
				for k = i + 1, #l do if l[k][1] - e[1] <= len then t[#t + 1] = (l[k][1] - e[1]) .. l[k][2] end end
				got[#got + 1] = table.concat(t, " ")
			end
		end
	end
	return got
end

check.run("every sound and line his motions, effects, script and attack rows name has a clip, or stands on the silent list", function()
	local named = {}
	for k, v in pairs(played) do named[k] = v end
	for name, rows in pairs(sec.trig) do for _, r in ipairs(rows) do named[r[2] .. r[3]] = name end end
	for id, e in pairs(raw.fx.el) do if (e.se or -1) > 0 then named["se" .. e.se] = "effect " .. id end end
	for id, r in pairs(raw.atkp) do if (r.sound or -1) >= 0 then named["hit" .. r.sound - 500000] = "row " .. id end end
	local n = 0
	for k, where in pairs(named) do
		local kind, id = k:match("^(%a+)(%d+)$"); id = tonumber(id); n = n + 1
		local key
		if kind == "se" then key = sec.se[id] or id >= 500000 and snd.hit[id - 500000] elseif kind == "voice" then key = sec.voice[id] elseif kind == "hit" then key = snd.hit[id]
		elseif kind == "row" then key = snd.vtbl[id] and snd.vtbl[id].choices[1].key elseif kind == "step" then key = snd.step[id] end
		check.eq(key and snd.files[key] ~= nil or false, SILENT[k] == nil, k .. " (" .. where .. ")")
	end
	for k in pairs(SILENT) do check.eq(named[k] ~= nil, true, k .. " is not named any more") end
	check.eq(named.hit14 ~= nil, true, "Burst Frontier's blade"); print(("REAL %d ids named, %d silent"):format(n, 1))
end)

check.run("nothing of his loops: the burning floor (22, 23, 24) makes no steady noise", function()
	for _, set in ipairs({ sec.se, sec.voice }) do for id, key in pairs(set) do check.eq(snd.files[key].loop, nil, id) end end
	local at = {}; for id, e in pairs(raw.fx.el) do at[e.se or -1] = id end
	check.eq(at[262022] .. " " .. at[262023] .. " " .. at[262024], "7 10 11")
end)

check.run("the storm: 23, 17 at 126 and 163, 22 at 252, 25 at 324; three more of his lines are lost (FOOTAGE: 126.4, 163.6, 252.2, 324.4; 7 of 7)", function()
	local got = after("v23", 330)
	check.eq(#got > 3, true, #got .. " storms")
	local WANT = { { 110, "x17" }, { 126, "v17" }, { 147, "x17" }, { 163, "v17" }, { 182, "x12" }, { 252, "v22" }, { 324, "v25" } }
	for _, l in ipairs(got) do
		local i = 0
		for t, what in l:gmatch("(%d+)(%a%d+)") do
			i = i + 1
			check.eq(what, WANT[i] and WANT[i][2], l); check.near(tonumber(t), WANT[i][1], 1, l)
		end
		check.eq(i, #WANT, l)
	end
end)

check.run("the slice with a word before it: 27, then 12 at 48 or 49, and 10 is lost (FOOTAGE: 47.4 to 48.0, 5 of 5)", function()
	local n = 0
	for _, l in ipairs(after("v27", 60)) do
		if l:find("12", 1, true) then n = n + 1; check.eq(l:find("2[34]x10") ~= nil and l:find("4[89]v12") ~= nil, true, l) end
	end
	check.eq(n > 0, true, "none seen")
end)

local OTHER = os.getenv("KH2SORA_AXEL_SOUNDS2")
if not OTHER or OTHER == "" then print("SKIP PC against PS2: KH2SORA_AXEL_SOUNDS2 is not set") return end
check.run("PC and PS2: the same ids, the same motions' triggers", function()
	local b = dofile(OTHER).boss.axel
	local function flat(t) -- without the clips' own keys
		local o = {}
		for k in pairs(t.se) do o[#o + 1] = "se" .. k end
		for k in pairs(t.voice) do o[#o + 1] = "v" .. k end
		for n, rows in pairs(t.trig) do for i, r in ipairs(rows) do o[#o + 1] = n .. "." .. i .. "=" .. table.concat(r, ",") end end
		table.sort(o)
		return table.concat(o, "\n")
	end
	check.eq(flat(b) == flat(sec), true)
end)
