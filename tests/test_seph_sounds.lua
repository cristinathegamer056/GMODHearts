-- Sephiroth's voice, sounds and song on a build of the player's own (Sephiroth plan Task 13). Opt-in: KH2SORA_SEPH_GEN = a build's lua/kh2sora/gen/boss_sephiroth.lua
-- (PC or PS2, never git), with its sounds.lua beside it or in KH2SORA_SEPH_SOUNDS; KH2SORA_SEPH_SOUNDS2 = the other source's. Without the first: SKIP.
-- The times are FOOTAGE, found by KH2's own clips: the HD version (P3) and the PS2 (P2), seconds in D-BOSS-300.
local check = require("lib.check")
local F, Sim = require("lib.seph_fix"), require("lib.axel_sim")
local function core(n) return require("kh2sora.core." .. n) end
local BossSnd, BossDraw, BossFinish, BossObj, BossRun, BossGen, Music = core("bosssnd"), core("bossdraw"), core("bossfinish"), core("bossobj"), core("bossrun"), core("bossgen"), core("music")

check.run("his song is 188, for walking and fighting alike (DATA ard/hb01.ard)", function()
	local set = Music.boss({ tracks = { ["188"] = {} } }, BossGen.SONGS.sephiroth)
	check.eq(set.name, "One-Winged Angel"); check.eq(set.field .. set.battle, "188188"); check.eq(Music.boss({ tracks = {} }, BossGen.SONGS.sephiroth), nil)
end)

local def = F.real()
if not def then print("SKIP Sephiroth's sounds: KH2SORA_SEPH_GEN is not set") return end
local REAL = os.getenv("KH2SORA_SEPH_GEN")
local raw = dofile(REAL)
local snd = dofile(os.getenv("KH2SORA_SEPH_SOUNDS") or (REAL:gsub("boss_sephiroth%.lua$", "sounds.lua")))
local sec = assert(snd.boss and snd.boss.sephiroth, "this build has no sounds of his")
local M = BossSnd.motions(sec, "sephiroth", def.captures)

-- a whole fight as cl_bosssnd.lua hears it: { { f, "v6" | "x8" (lost), motion | nil (his script) } .. }; from the start scene on, his defeat too
local played, lives = {}, {}
local function listen(seed, damage)
	local s, st, v, out, nth, begun, rec = Sim.new(def, { seed = seed, mode = "story", press = { [664] = true }, damage = damage }), BossSnd.track(), {}, {}, 0, nil, nil
	local on = {} -- handle -> { element, its start }
	local function say(cue, prio, f, at)
		local f0 = snd.files[sec.voice[cue] or ""]
		local ok = BossSnd.voice(v, s.f / 60, prio, f0 and f0.dur or 0, f and not sec.cuts and nth or nil, f, at, begun)
		out[#out + 1] = { s.f, (ok and "v" or "x") .. cue, f and s.boss.motion.slot or nil }
	end
	local function script(evs)
		for _, e in ipairs(evs) do
			if e[1] == "voice" then say(e[2], e[3] or 0, nil, s.f / 60); played["voice" .. e[2]] = "his script" elseif e[1] == "se" then played["se" .. e[2]] = "his script" end
			if e[1] == "fx_bind" then on[e.handle] = { e.id, s.f } elseif e[1] == "fx_loop_end_kill" and on[e.handle] then lives[on[e.handle][1]] = math.max(lives[on[e.handle][1]] or 0, s.f - on[e.handle][2]); on[e.handle] = nil end
		end
	end
	for _ = 1, 30000 do
		local state = s:step()
		script(s.events or {})
		rec = BossDraw.anchor(def, rec, BossDraw.now(s.boss), s.f / 60) or rec
		local evs = rec and BossSnd.motion(st, "sephiroth", rec, s.f / 60, M) or {}
		for i, e in ipairs(evs) do
			if e == BossSnd.CUT then nth, begun = nth + 1, evs.at[i] elseif e.kind == "voice" then say(e.id, e.prio or 0, e.f, evs.at[i]) end
		end
		if state ~= "on" then
			check.eq(state, "won")
			BossFinish.start(s.run, s.f / 60, { BossObj = BossObj, BossRun = BossRun })
			script(BossObj.drain(s.run.boss))
			break
		end
	end
	return out
end
local FIGHTS = {}
for seed = 1, 6 do FIGHTS[seed] = listen(seed, seed % 2 == 0 and 8 or 20) end

check.run("every sound and line his motions, captures, effects, script and attack rows name has a clip", function()
	local named, n = {}, 0
	for k, v in pairs(played) do named[k] = v end
	for name, rows in pairs(sec.trig) do for _, r in ipairs(rows) do named[r[2] .. r[3]] = name end end
	for id, e in pairs(raw.fx.el) do if (e.se or -1) > 0 then named["se" .. e.se] = "effect " .. id end end
	for id, r in pairs(raw.atkp) do check.eq(r.sound, -1, "row " .. id .. " has no sound of its own (DATA)") end
	for _, c in ipairs({ 24, 28, 29, 32 }) do named["voice" .. c] = named["voice" .. c] or "his script" end -- (DATA his script; 28 needs a long walk)
	for k, where in pairs(named) do
		local kind, id = k:match("^(%a+)(%d+)$"); id = tonumber(id); n = n + 1
		local key = kind == "se" and sec.se[id] or kind == "voice" and sec.voice[id] or kind == "step" and snd.step[id] or kind == "swing" and ("se/se500.win32.scd#%d"):format(id)
		check.eq(key and snd.files[key] ~= nil and (snd.files[key].dur or kind == "step") and true or false, true, k .. " (" .. where .. ")")
	end
	print(("REAL %d ids named, all with a clip"):format(n))
end)

check.run("24 as the start scene begins, the Flash's 15 about 224 GFR later (FOOTAGE: 224 and 228), 29 once, 32 with the last blow", function()
	for i, l in ipairs(FIGHTS) do
		check.eq(l[1][2] .. " " .. l[1][1], "v24 1", i); check.eq(l[2][2], "v15"); check.near(l[2][1] - l[1][1], 224, 6)
		local n = {}
		for _, e in ipairs(l) do n[e[2]] = (n[e[2]] or 0) + 1 end
		check.eq((n.v29 or 0) .. "/" .. (n.v18 or 0) .. "/" .. (n.v32 or 0), "1/1/1", "fight " .. i); check.eq(l[#l][2], "v32")
	end
end)

check.run("his combo: on the PC 6, 9, 6, 8 (FOOTAGE HD: 0, 36, 66, 102 GFR; 7 of 7); on the disc 8 at 21 as well (FOOTAGE PS2: 18 of 18)", function()
	local seen = 0
	for _, l in ipairs(FIGHTS) do
		for i, e in ipairs(l) do
			if e[3] == 201 and e[2] == "v6" and l[i + 4] and l[i + 4][3] == 201 and l[i + 4][1] - e[1] < 110 then
				local t = {}
				for k = i, i + 4 do t[#t + 1] = l[k][2] end
				seen = seen + 1
				check.eq(table.concat(t, " "), sec.cuts and "v6 v8 v9 v6 v8" or "v6 x8 v9 v6 v8")
				check.near(l[i + 1][1] - e[1], 20, 1); check.near(l[i + 2][1] - e[1], 36, 1); check.near(l[i + 3][1] - e[1], 65, 1); check.near(l[i + 4][1] - e[1], 101, 1)
			end
		end
	end
	check.eq(seen > 0, true, "no whole combo")
end)

check.run("Meteor's sound (element 36) is longer than the effect lives and goes out: it never begins again", function()
	check.eq(raw.fx.el[36].se, 363027)
	local f = snd.files[sec.se[363027]]
	check.eq(f.loop, nil); check.eq((lives[36] or 0) > 700, true, "no Meteor in these fights")
	check.eq(f.dur > lives[36] / 60 + BossSnd.FX_FADE, true, f.dur .. " s, " .. lives[36] .. " GFR")
end)

local OTHER = os.getenv("KH2SORA_SEPH_SOUNDS2")
if not OTHER or OTHER == "" then print("SKIP PC against PS2: KH2SORA_SEPH_SOUNDS2 is not set") return end
check.run("PC and PS2: the same ids, the same motions' triggers", function()
	local b = dofile(OTHER).boss.sephiroth
	local function flat(t)
		local o = {}
		for k in pairs(t.se) do o[#o + 1] = "se" .. k end
		for k in pairs(t.voice) do o[#o + 1] = "v" .. k end
		for n, rows in pairs(t.trig) do for i, r in ipairs(rows) do o[#o + 1] = n .. "." .. i .. "=" .. table.concat(r, ",") end end
		table.sort(o)
		return table.concat(o, "\n")
	end
	check.eq(flat(b) == flat(sec), true); check.eq((b.cuts or false) ~= (sec.cuts or false), true, "one of them is the disc's")
end)
