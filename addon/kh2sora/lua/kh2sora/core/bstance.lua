-- KH2's battle mode (s7 combo-smooth): Sora stands, walks and runs in the BATTLE variants of idle / walk / run (mset
-- slots 0 / 4 / 8: "bidle" / "bwalk" / "brun") while an enemy is near, the field ones (2 / 7 / 11) otherwise. Pure.
-- Under GMod: local BStance = include("kh2sora/core/bstance.lua").
--
-- KH2 (Params bstance*, EXE per frame, EXE area load; Dusklight core/bstance.cpp is the port read):
--   want = player usable && an enemy within bstanceRange (1200 cm) on the ground plane
--   grace -= 1 while > 0; mode != want: the switch is immediate in the grace, else after the timer runs out;
--   while mode == want the timer is refilled: bstanceEnter (45) in the field, bstanceLeave (120) in battle.
-- Why it matters (pose bake, s7): every ground swing starts and ends on the battle idle's pose; the field idle is 28 cm
-- (mean over the body bones, max 72) away, so a swing out of / back to the field idle pops at both ends.
--
-- API
--   BStance.new() -> { mode = 0 | 1, timer, grace }           (area load: field, timer 0, grace 30)
--   BStance.want(usable, nearest_cm) -> bool                   nearest_cm nil = no enemy
--   BStance.step(s, want) -> changed                           one GFR
--   BStance.advance(s, want, n) -> changed                     n GFR with the same wish
--   BStance.motion(name, battle, empty) -> the motion to play   idle / walk / run -> bidle / bwalk / brun in battle; with empty
--     hands (no Keyblade out) walk / run -> nwalk / nrun, KH2's variant 2 (slots 6 / 10; 7 / 11 = variant 3, the Keyblade in
--     hand; DATA P_EX100.mset, row EXE). Idle has one field variant (slot 2) for both
--   BStance.set(name) -> "battle" | "empty" | "field"
--   BStance.is_battle(name) -> bool
--   BStance.is_enemy(kind, hostile) -> bool                    project decision: hostile NPC / NextBot, duel / pvp player
--   BStance.map_phase(from, to, p) -> phase in `to`            the planted foot kept across variants (walk / run)
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local floor = math.floor

local BStance = {}

local function P(k) return Params[k].value end

BStance.FIELD, BStance.BATTLE = 0, 1

function BStance.new()
	return { mode = BStance.FIELD, timer = 0, grace = P("bstanceGrace") }
end

function BStance.want(usable, nearest_cm)
	return usable and nearest_cm ~= nil and nearest_cm >= 0 and nearest_cm < P("bstanceRange") or false
end

function BStance.step(s, want)
	local wm = want and BStance.BATTLE or BStance.FIELD
	if s.grace > 0 then s.grace = s.grace - 1 end
	local changed = false
	if s.mode ~= wm then
		-- the exe tests the grace first: during it the timer is not touched
		if s.grace > 0 then
			s.mode, changed = wm, true
		else
			s.timer = s.timer - 1
			if s.timer <= 0 then s.mode, changed = wm, true end
		end
		if s.mode ~= wm then return false end
	end
	s.timer = wm == BStance.BATTLE and P("bstanceLeave") or P("bstanceEnter")
	return changed
end

function BStance.advance(s, want, n)
	local changed = false
	for _ = 1, n or 0 do
		if BStance.step(s, want) then changed = true end
	end
	return changed
end

local TO_BATTLE = { idle = "bidle", walk = "bwalk", run = "brun" }
local TO_EMPTY = { walk = "nwalk", run = "nrun" }
local IS_EMPTY = { nwalk = true, nrun = true }
local IS_BATTLE = { bidle = true, bwalk = true, brun = true }

function BStance.motion(name, battle, empty)
	if empty then return TO_EMPTY[name] or name end
	if battle and TO_BATTLE[name] then return TO_BATTLE[name] end
	return name
end

-- project decision: who counts as an enemy. kind = sh_target's candidate kind; hostile = Disposition D_HT toward the player
-- (nil = unknown). NPC: hostile only. NextBot: hostile, or no Disposition at all (GUESS-light: most NextBots chase the
-- player). Player: a candidate already is a duel opponent / kh2sora_pvp target. Friendly / neutral never.
function BStance.is_enemy(kind, hostile)
	if kind == "npc" then return hostile == true end
	if kind == "nextbot" then return hostile ~= false end
	return kind == "player"
end

function BStance.set(name)
	return IS_BATTLE[name] and "battle" or IS_EMPTY[name] and "empty" or "field"
end

function BStance.is_battle(name)
	return IS_BATTLE[name] == true
end

-- left foot (bone 16) forward-most frame / length: DATA pose bake (sora_pose.bin slots 7 / 4 / 11 / 8), re-measured s7; 6 / 10 s9
local FOOT = { walk = 41 / 64, bwalk = 59 / 72, run = 26 / 40, brun = 21 / 32, nwalk = 42 / 64, nrun = 26 / 40 }

function BStance.map_phase(from, to, p)
	local q = p - (FOOT[from] or 0) + (FOOT[to] or 0)
	return q - floor(q)
end

return BStance
