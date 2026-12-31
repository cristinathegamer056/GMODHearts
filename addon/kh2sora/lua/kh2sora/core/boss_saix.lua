-- Data Saix's own numbers (core/bossown.lua says what goes where), and:
--   own.moon(dir) -> x, y, z            where his script's moon is in this fight (boss space, cm)
--   own.prog(bytes, dir) -> bytes | nil  his script with it (def.prog, core/bossrun.lua); nil: not his script as we know it, it stays as it is
-- His claymore is gen `kin` "claymore" (object 2556): def.kin comes from his build. His script: DATA B_EX160_LV99.bdx, the same bytes on PC and disc; L = an address in it
local Ring
if include then Ring = include("kh2sora/core/ring.lua") else Ring = require("kh2sora.core.ring") end
local BERSERK = 493 -- DATA 03system cmd: Berserk, the claymore that lies there (its mdlx: group 4, 300 cm)
local Own = {
	gen = {
		ENTRY = 2502, PART = 4006,                 -- DATA 00objentry B_EX160_LV99: its number, and the part number (word at +0x4C) that his claymore's script looks him up by
		GAUGE = { max = 100, value = 100 },        -- DATA msn/us/EH15_MS104.bar `ms_b`: the berserk gauge, start 100, max 100 (his script empties it as the fight begins)
		FEATURE = "kh2sora_feature_saix", MODES = { data = true }, LABELS = "Saix",
		TIP = "When Saix's gauge is full he goes berserk and takes almost no damage. Go to his claymore when it lies there and press Berserk, then Eclipse and Magna Storm.",
		SONGS = "185",                             -- DATA ard/eh15.ard program 0x66: The 13th Dilemma
		AIM_UP = 70,                               -- as Sephiroth's (core/bossgen.lua AIM_UP)
		LANDS = true, FIGHTER_HP = true,
		-- his room, cm from its middle, KH2's (0, 400). DATA map/eh15.map type 6: the farthest corner 1870.2, the nearest wall 1096.0; less a fighter's r 90 = STOP
		RING = 1875, STOP = 1006, STOP_SELF = true,
		EDGE = { fighter = 90, self = 130 },       -- DATA P_EX100.mdlx and B_EX160_LV99.mdlx, collision row 0
		CAMERA = 2409,                             -- DATA map/eh15.map type 11: 2414.6, less 5
		START = { 0, 350 },                        -- DATA ard/us/eh15.ard b_80: he (0, 400), Sora (0, 50)
		-- whoever stands at a claymore may take it (D-BOSS-401). KH2: "the player", the only one
		RC_ALL = { [BERSERK] = true },
		MAX_CTX = 160,                             -- (ours, as Axel's and Sephiroth's: his threads and his fire's, a hold's for each claymore)
		LIGHT_STAYS = true, BAR_GOES = true, HUD_ANEW = true,       -- as the others' (core/bossgen.lua; the first GUESS for him, the second FOOTAGE sx_ap 159.35 s)
	},
	-- DATA B_EX160_LV99.mdlx collision: type 1 (ph 100, y -20, r 60, h 90), type 3 (bone 96, r 40, h 80); 00objentry +0x50 = 1000. up: GUESS-light, as the others' (core/actor.lua): DATA
	-- pose.bin, 128 cm over his place when he stands (124 to 132), 73 to 320 in his other motions.
	-- The claymore: DATA B_EX220_LV99.mdlx: three balls of r 50 along bone 2 (x 4, 81, 165), one body for them here (D-BOSS-405); target bone 2, 66 along it, r 20: 72 cm over its place
	-- in motion 0; 00objentry +0x50 = 10000
	actor = {
		saix = { swept = true, ph = 120, r = 60, h = 90, w = 1000, target = { up = 128, r = 40, h = 80, bone = "b096", x = 0 } },
		saix_claymore = { ph = 87, r = 50, h = 131, w = 10000, target = { up = 72, r = 20, h = 20, bone = "b002", x = 66 } },
	},
}

-- L8607: before a change of mind he looks to the moon, from where he stands: KH2's (-35000, 0, 50000), written into the script. The room lies as the fight does, its middle at KH2's (0, 400)
local MOON, MIDDLE = { -35000, 0, 50000 }, 400
function Own.moon(dir) return Ring.turned(dir, MOON[1], MOON[2], MOON[3] - MIDDLE) end

local function f32(v) -- a float's four bytes
	if v == 0 then return "\0\0\0\0" end
	local s = v < 0 and 128 or 0
	local m, e = math.frexp(math.abs(v))
	m = math.floor((m * 2 - 1) * 2 ^ 23 + 0.5)
	e = e + 126
	if m >= 2 ^ 23 then m, e = 0, e + 1 end
	return string.char(m % 256, math.floor(m / 256) % 256, math.floor(m / 65536) + e % 2 * 128, s + math.floor(e / 2))
end
-- the three numbers as they stand there: each behind its own "push float" (the word 0x0010) and apart from the next by it
local PUSH = "\16\0"
local FROM = PUSH .. f32(MOON[1]) .. PUSH .. f32(MOON[2]) .. PUSH .. f32(MOON[3])
function Own.prog(bytes, dir)
	local at = bytes:find(FROM, 1, true)
	if not at or bytes:find(FROM, at + 1, true) then return nil end
	local x, y, z = Own.moon(dir)
	local to = PUSH .. f32(x) .. PUSH .. f32(y) .. PUSH .. f32(z)
	return bytes:sub(1, at - 1) .. to .. bytes:sub(at + #to)
end

function Own.def(def)
	def.ring_less = 1096 -- cm: a map without room for all of RING: up to the nearest wall of his room (above; D-BOSS-400)
	def.prog = Own.prog
	def.walled = true -- (Eclipse and Magna Storm carry Sora through the air: KH2's mover keeps him 90 cm off the room's wall there as on the floor; sv_boss.lua heldStep)
	def.hit_dir = true -- (L1213: he turns to the blow by the record's own way)
	-- one claymore, one hand: of two who press Berserk at it in the same frame the first has it (D-BOSS-401; KH2 has one player). run = the claymore's (core/bosskin.lua)
	def.refuse = function(run, _, cmd) return cmd == BERSERK and run.boss.attach ~= nil and "taken" or nil end
	-- bone 379, his claymore's shaft in his hand, where his script asks for it (L372: 170 along it, L625: 130 along it): { the motion's frame, left, up, ahead } cm, the same on PC and disc.
	-- DATA B_EX160_LV99.mset, its second set: 206 and 213 throw the blue fire, 214 ends in the big wave
	def.points = { [379] = {
		[206] = { { 30, 35.5, 63.4, 167.2 }, { 62, -6, 55.9, 194.8 } },
		[213] = { { 17, 3.9, 69.9, 181.1 }, { 20, 12.1, 67, 180.7 }, { 23, 20, 69.6, 179.7 }, { 26, 34.8, 81.4, 177 } },
		[214] = { { 28, -10.4, 34.9, 224.4 } },
	} }
end

return Own
