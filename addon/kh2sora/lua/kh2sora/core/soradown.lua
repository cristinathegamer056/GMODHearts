-- Sora beaten by a boss (D-BOSS-80 to 84): KH2's game over event on real time. Pure: no GMod globals. Under GMod:
-- include("kh2sora/core/soradown.lua"). Glue: sh_soradown.lua, sv_soradown.lua, cl_soradown.lua.
-- KH2: at 0 HP the player's class (EXE) lets go of a hold and puts him into motion 54, blend 0 (EXE): his blow from the
-- front, on the spot, no push, no fall. The handler EXE plays system sound 19, fades the music in 4 s, takes the commands and runs
-- 00battle.bin's event "re_gameover-0a" (DATA; Roxas' mission EH21_MS101 has none of its own): camera on him, frame 4 the whole game at 0.1,
-- frame 11 the fade to white over 50 frames, which is not slowed. One event frame = 2 GFR. Under the full white the Game Over screen.
-- Real time: PUBLIC, five deaths (Data Critical 91.2 / 232.25 / 275.2 / 380.5 s, Story level 1 13.3 s), all alike: white from 2.12 to 2.25 s
-- after the blow, full 1.6 s later, the screen at 4.2 s. So the event's return to normal speed (frame 20) never comes.
--   SoraDown.scale(g) -> the game's speed g GFR after the blow; .game(g) -> GFR of game time run by then (its sum)
--   SoraDown.WHITE -> for WhiteFade.at; .BACK = GFR from the white back to the picture (ours)
--   SoraDown.deadly(dmg, hp) -> bool
--   SoraDown.press(mem, down, g) -> bool   once a command: a respawn button newly pressed from WAIT on (one held since before: let go first). mem = his own table, {} at the blow
--   the boss who beat the last one runs on this time too, but one whole frame at a time:
--   SoraDown.frames(g) -> how many of his frames have begun by g; .at(n) -> the g his n-th frame is complete; .part(g) -> 0..1 of the last one
local SoraDown = {}

SoraDown.SLOW_AT = 8      -- DATA event frame 4
SoraDown.SLOW = 0.1       -- DATA
SoraDown.WHITE = { from = 132, full = 232 } -- PUBLIC (start), DATA (100 GFR long)
SoraDown.DIE = 240        -- ours: GMod's death comes under the full white
SoraDown.END = 252        -- PUBLIC: KH2's Game Over screen (core/bossrun.lua GAMEOVER)
SoraDown.BACK = 37        -- ours, as after a beaten boss (core/bossfinish.lua)
SoraDown.WAIT = SoraDown.WHITE.full -- ours: he may go on from the full white (KH2 has no skip at all)
SoraDown.LIMIT = 6        -- s, ours: whatever happens, no longer than this
SoraDown.ANIM = "blow_f"  -- DATA P_EX100.mset motion 54 (slot 218) = A210's body (slot 66), 28 GFR, loops from 8

local max, min, floor, ceil = math.max, math.min, math.floor, math.ceil
local EPS = 1e-6

function SoraDown.scale(g) return g < SoraDown.SLOW_AT and 1 or SoraDown.SLOW end
function SoraDown.game(g)
	return max(0, min(g, SoraDown.SLOW_AT)) + max(0, g - SoraDown.SLOW_AT) * SoraDown.SLOW
end

function SoraDown.deadly(dmg, hp) return dmg > 0 and dmg >= hp end

function SoraDown.press(mem, down, g)
	local fresh = down and mem.down == false
	mem.down = down
	return fresh and g >= SoraDown.WAIT
end

function SoraDown.frames(g) return ceil(SoraDown.game(g) - EPS) end
function SoraDown.at(n)
	if n <= SoraDown.SLOW_AT then return n end
	return SoraDown.SLOW_AT + floor((n - SoraDown.SLOW_AT) / SoraDown.SLOW + 0.5)
end
function SoraDown.part(g)
	local t = SoraDown.game(g)
	return 1 - (ceil(t - EPS) - t)
end

return SoraDown
