-- Tests for core/bstance.lua: KH2's battle mode (field <-> battle stance) and the battle idle / walk / run variants.
-- KH2 values: Params bstance* rows (EXE, read by Dusklight's helper stance, 2026-12-04).
local check = require("lib.check")
local BS = require("kh2sora.core.bstance")
local Params = require("kh2sora.core.params")

local function P(k) return Params[k].value end

check.run("bstance: rows (EXE) 1200 cm / 45 / 120 / grace 30", function()
	check.eq(P("bstanceRange"), 1200)
	check.eq(P("bstanceEnter"), 45)
	check.eq(P("bstanceLeave"), 120)
	check.eq(P("bstanceGrace"), 30)
end)

check.run("bstance: want = usable and an enemy strictly inside 1200 cm", function()
	check.eq(BS.want(true, 0), true)
	check.eq(BS.want(true, 1199.9), true)
	check.eq(BS.want(true, 1200), false, "dist >= 1200 = skip")
	check.eq(BS.want(true, nil), false, "no enemy")
	check.eq(BS.want(false, 10), false, "not usable")
end)

check.run("bstance: no grace -> battle after 45 frames, field 120 frames after the last enemy", function()
	local s = { mode = 0, timer = 0, grace = 0 }
	BS.step(s, false) -- field wanted while field: timer refilled to 45
	check.eq(s.timer, 45)
	local n = 0
	repeat
		n = n + 1
	until BS.step(s, true) or n > 500
	check.eq(n, 45, "frames of 'want battle' to the switch")
	check.eq(s.mode, 1)
	check.eq(s.timer, 120)
	n = 0
	repeat
		n = n + 1
	until BS.step(s, false) or n > 500
	check.eq(n, 120, "frames of 'want field' to the switch back")
	check.eq(s.mode, 0)
end)

check.run("bstance: a short lapse in battle refills the timer (hysteresis)", function()
	local s = { mode = 1, timer = 120, grace = 0 }
	for _ = 1, 100 do BS.step(s, false) end
	check.eq(s.mode, 1)
	BS.step(s, true)
	check.eq(s.timer, 120)
	for _ = 1, 119 do BS.step(s, false) end
	check.eq(s.mode, 1)
	check.eq(BS.step(s, false), true)
end)

check.run("bstance: during the grace a change is immediate", function()
	local s = BS.new()
	check.eq(s.grace, 30)
	check.eq(BS.step(s, true), true)
	check.eq(s.mode, 1)
	check.eq(s.grace, 29)
end)

check.run("bstance: advance(n) = n single frames", function()
	local a, b = { mode = 0, timer = 45, grace = 0 }, { mode = 0, timer = 45, grace = 0 }
	local ch = false
	for _ = 1, 23 do ch = BS.advance(a, true, 2) or ch end
	for _ = 1, 46 do BS.step(b, true) end
	check.eq(a.mode, b.mode)
	check.eq(a.mode, 1)
	check.eq(ch, true)
	check.eq(BS.advance(a, true, 0), false)
end)

check.run("bstance: motion variants idle 2 / walk 7 / run 11 <-> 0 / 4 / 8", function()
	check.eq(BS.motion("idle", true), "bidle")
	check.eq(BS.motion("walk", true), "bwalk")
	check.eq(BS.motion("run", true), "brun")
	-- empty hands: KH2's variant 2 (slots 6 / 10), no battle stance
	check.eq(BS.motion("walk", false, true), "nwalk"); check.eq(BS.motion("run", true, true), "nrun")
	check.eq(BS.motion("idle", true, true), "idle"); check.eq(BS.motion("a300", false, true), "a300")
	check.eq(BS.set("nrun"), "empty"); check.eq(BS.set("run"), "field"); check.eq(BS.set("bidle"), "battle")
	check.eq(BS.motion("idle", false), "idle")
	check.eq(BS.motion("jump", true), "jump", "only the loops have variants")
	check.eq(BS.motion("a300", true), "a300")
	check.eq(BS.is_battle("bwalk"), true)
	check.eq(BS.is_battle("walk"), false)
end)

check.run("bstance: walk / run phase across variants keeps the planted foot", function()
	-- foot phases walk 41/64, bwalk 59/72, run 26/40, brun 21/32
	check.near(BS.map_phase("walk", "bwalk", 41 / 64), 59 / 72, 1e-9)
	check.near(BS.map_phase("brun", "run", 21 / 32), 26 / 40, 1e-9)
	local q = BS.map_phase("walk", "bwalk", 0.9)
	check.eq(q >= 0 and q < 1, true)
end)

-- project decision: battle mode "enemy" = hostile only. An NPC / NextBot hostile to the player (Disposition D_HT; a
-- NextBot with no Disposition counts as hostile: GUESS-light), a player only as a candidate (duel / kh2sora_pvp).
check.run("bstance: is_enemy = hostile NPC / NextBot, candidate player; friendly / neutral never", function()
	check.eq(BS.is_enemy("npc", true), true, "hostile citizen / combine")
	check.eq(BS.is_enemy("npc", false), false, "neutral or friendly citizen")
	check.eq(BS.is_enemy("npc", nil), false, "unknown disposition")
	check.eq(BS.is_enemy("nextbot", true), true)
	check.eq(BS.is_enemy("nextbot", false), false)
	check.eq(BS.is_enemy("nextbot", nil), true, "a NextBot without Disposition")
	check.eq(BS.is_enemy("player", nil), true, "a duel / pvp candidate")
	check.eq(BS.is_enemy("prop", true), false)
end)
