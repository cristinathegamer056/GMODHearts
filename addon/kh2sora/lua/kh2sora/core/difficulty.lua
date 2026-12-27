-- KH2's difficulty: what it does to a hit between a player and an enemy. Pure. One function for every hit on an enemy, one for every hit by one; whose
-- setting it is (kh2sora_enemy_difficulty: Heartless and Nobodies; kh2sora_boss_difficulty: every boss) is the caller's business.
-- Under GMod: include("kh2sora/core/difficulty.lua"); LuaJIT: require.
--   Difficulty.LIST                   { { label, taken, dealt } .. }, KH2's order; a setting's number counts from 0 (Beginner) to 3 (Critical)
--   Difficulty.STANDARD = 1           plain numbers; also for a value that is none of the four
--   Difficulty.clean(v) -> 0..3
--   Difficulty.on_player(kh2, d) -> kh2    an enemy's hit on a player     Difficulty.on_enemy(kh2, d) -> kh2    a player's hit on an enemy
-- EXE, the word EXE (0..3), taken = the victim is on the player's side (obj+0x6C8 bit 2), dealt = only the attacker is:
--   taken 50 / 100 / 200 / 200 %, dealt 150 / 100 / 100 / 125 %; (n x percent + 99) / 100 in whole numbers, so never less than 1.
-- Where in the sum: after Power x stat x resistances (rounded up), before Anti Form's 1.5, the element Boosts and Combo Boost.
-- What it does not touch there: atkp Type 5 (a part of the HP) and Type 6 (a fixed loss) jump over it; no hit at all: HP that a script takes itself.
-- Nor drops: no other function that reads the word asks for them (EXE: Sora's AP, HP, MP and EXP on
-- Critical; ours leaves Sora alone).
-- Critical's 400 is ours (decided, 2026-12-26; D-MOB-3): KH2's is 200 there, on a Sora who has gained half the HP, at the end 60 and not 120 (DATA plrp 20, bons 20 x +5, on
-- Critical +2 each: EXE). Ours has all his HP, so it is 200 x 120 / 60: he stands as many hits as there.
local Difficulty = {}

Difficulty.LIST = {
	{ label = "Beginner", taken = 50, dealt = 150 },
	{ label = "Standard", taken = 100, dealt = 100 },
	{ label = "Proud", taken = 200, dealt = 100 },
	{ label = "Critical", taken = 400, dealt = 125 },
}
Difficulty.STANDARD = 1

function Difficulty.clean(v)
	v = tonumber(v)
	return v and Difficulty.LIST[v + 1] and v or Difficulty.STANDARD
end
local function scale(n, d, key)
	local pc = Difficulty.LIST[Difficulty.clean(d) + 1][key]
	if pc == 100 or not n or n <= 0 then return n end
	return math.floor((n * pc + 99) / 100)
end
function Difficulty.on_player(n, d) return scale(n, d, "taken") end
function Difficulty.on_enemy(n, d) return scale(n, d, "dealt") end

return Difficulty
