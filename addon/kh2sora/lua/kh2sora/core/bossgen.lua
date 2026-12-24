-- A boss's gen table -> the def sv_boss.lua registers (plan 3 Task 3). Pure: no GMod globals (tests/test_bossgen.lua).
-- Under GMod: include("kh2sora/core/bossgen.lua"); LuaJIT: require("kh2sora.core.bossgen").
-- The gen table is builder/gmod/bossdata.py's lua/kh2sora/gen/boss_<name>.lua (KH2-derived, git-ignored; its fields
-- and their DATA tags are listed there). The def has core/bosstest.lua's shape:
--   BossGen.def(name, t) -> def | nil, why   def = { name, label, model, bdx, tables = { enmp = {[row id] = sheet}, lv,
--     atkp, cmd }, motions, motion_sets, missing_slots, motions_exact = true, scaleparts, captures, reactions }
--   Plan 5 Task 1: fx = the gen's fx as it is (fx.el[element id] = {loop, total, tail, bone, off, se, ..}: fields in
--   builder/boss/paxlife.py). His script waits on effects by these lifetimes, so a gen without fx.el is refused.
--   Story / Data pick their enmp row in the script (set_sheet, rows 213 / 242 for Roxas: DATA 00battle).
--   Plan 4 Task 1: btl_bits (his battle bits obj+0x6C8: 2 for Roxas, EXE via EXE; an old gen 0) and
--   patn = { [bit] = { [kind + 1] = new kind } } (DATA 00battle patn; 255 = keep is left out) with patn_order = the bits
--   in file order (EXE walks the rows in that order; core/bossobj.lua BossObj.patn_rewrite).
local Actor
if include then Actor = include("kh2sora/core/actor.lua") else Actor = require("kh2sora.core.actor") end
local BossGen = {}

-- the bosses a build can have, in the menu's order (builder/gmod/compile.py BOSSES); every other table here is by these names, and a boss
-- without a row in one has nothing of it
BossGen.LIST = { "roxas", "axel" }
BossGen.FEATURE = { axel = "kh2sora_feature_axel" } -- the switch of one boss (autorun/kh2sora_init.lua); no row = always there
BossGen.MODES = { axel = { data = true } } -- the fights he has (def.modes); no row = Story and Data
-- his own ring (def.ring, cm), whatever kh2sora_boss_ring says; no row = that setting. Axel: DATA map/tt20.map, the wall of his room (wish: KH2's size always)
BossGen.RING = { axel = 700 }
-- how far from the middle of his room a fighter's middle goes (cm; BossGen.stop); no row = to the ring's edge. Axel's room: 32 upright faces 696.6 cm from the middle
-- (DATA map/tt20.map type 6, flags 0x172), and KH2 keeps the player's body, a ball of r 90 (DATA P_EX100.mdlx row 0, every form's the same; EXE,
-- EXE), wholly inside the faces with flag 0x10 (EXE, the player's kind 0: EXE): 606.6 at a side's middle, 609.6 in a corner.
-- His own body is as wide (DATA B_EX110_LV99.mdlx row 0, r 90) and meets the same faces, but not while his script has set his flag 0 (obj+0x120 bit 0: no map
-- collision, EXE; DATA: from his jump out to his coming back): core/ring.lua Ring.world move. The ring (700) stays what it was for the rest:
-- his dives, his places, who joins, who is kept out
-- Roxas' room: the glass has a wall of 32 upright faces 1245.6 cm from the middle (DATA map/eh21.map type 6; user, 2026-12-23: "Like KH2"), so 1156 of 1270: 114 cm
-- before the edge. A host's own ring (kh2sora_boss_ring) keeps those 114 cm whatever its size: neither the body nor the wall grows with the room. ROOM = KH2's own size
BossGen.STOP = { axel = 607, roxas = 1156 }
BossGen.ROOM = { roxas = 1270 }
BossGen.STOP_MIN = 390 -- cm (ours): never nearer to the middle than this: the start scene's places lie up to 389.1 out. The smallest ring a host can set, 508, gives 394
-- how far he may go while his script has him out of the map's collision (flag 0; EXE: KH2 has no limit): Axel leaps through his flames (748)
-- to 1004 .. 1025 before it puts him at 700, unseen, for the way in the wall. Ours: a map may end there
BossGen.LEAP = { axel = 1100 }
-- .. and he himself stops there on his own steps, leaps and pushes: both bosses' bodies are r 90 too (DATA B_EX390.mdlx, B_EX110_LV99.mdlx row 0) and their mover's kind, 1, meets
-- the same faces (EXE: 1 + bit 3 of objentry +0x48; EXE: bit 0x20 of their flags 0x172). Not while he hangs on a held Sora, nor where his
-- script puts him, nor with his flag 0, which Roxas' script never sets. No row = he goes to the ring's edge
BossGen.STOP_SELF = { axel = true, roxas = true }
-- r = the fight's ring, cm -> how far his fighters go, cm | nil
function BossGen.stop(name, r)
	local s, room = BossGen.STOP[name], BossGen.ROOM[name]
	if not (s and room) then return s end
	return math.max(r - (room - s), math.min(BossGen.STOP_MIN, r))
end
-- where the player's camera stops in his room (cm from the middle); no row = nowhere. Axel's: a mesh for the camera alone, 32 sides, corners at 680
-- (DATA map/tt20.map type 11; EXE), the eye 5 before it (EXE). Roxas' room has no upright face in it (DATA map/eh21.map)
BossGen.CAMERA = { axel = 675 }
BossGen.LABELS = { roxas = "Roxas", axel = "Axel" } -- the spawn menu's names (ours)
-- his song (plan 3 Task 6, spec rule 11): the track number his fight's room plays, field and battle the same (a fight
-- changes nothing). Roxas: DATA ard/eh21.ard spawn script "btl", programs 0x41 (Story, spawn b_40) and 0x63 (Data,
-- b_80, BattleLevel 99): "Bgm 66 66" (both spawn B_EX390, objentry 0x951) = 066 The Other Promise. No other area file
-- spawns objentry 0x951 (fix wave A2 scan of every ard/us/*.ard). eh21 = his stained glass platform (D-BOSS-11)
-- Axel: 151 (DATA ard/tt20.ard)
BossGen.SONGS = { roxas = "066", axel = "151" }
-- the clash motion whose player hits skip the reaction (final fix wave item 4): EXE tests obj+0x180 == 0xF1
-- (241) after EXE, which is true only for the object named 'B_EX390' (string at EXE) = Roxas
BossGen.CLASH_SLOTS = { roxas = 241 }
-- ours (many players): the motions of a reaction command in which a hit by somebody not involved starts no reaction (core/bossrun.lua hit_skips):
-- The End, Reversal, its follow-up; the_end = the one in which rule 7's pick is not involved. By name: Axel's 242 is his Clear Light
BossGen.RC_SLOTS = { roxas = { [242] = true, [246] = true, [247] = true } }
BossGen.THE_END = { roxas = 242 }
-- the blows only the one he held gets (decided, 2026-12-22; D-BOSS-95), attack rows: 1836 ends the lost clash (motion 241 from GFR 200), 1910 the
-- missed Reversal (246, GFR 118 to 126) (DATA B_EX390.mset range 10)
BossGen.CLASH_ROWS = { roxas = { [1836] = true, [1910] = true } }
-- what his attack row does to him when it is stopped, the two columns the gen does not carry (D-BOSS-37): push = atkp
-- ReflectHitBack (+0x16; below 0 = 50, EXE), act = ReflectAction (+0x18, an act's name). DATA 00battle atkp
-- 1820 / 1821 (every SubId): the charge that ends atk_tate. ReflectedMotion and RefactSelf come from the gen's rows
-- Axel: 1982, both blows of his slice (DATA 00battle atkp)
BossGen.REFLECT = { roxas = { [1820] = { push = -1, act = "mode_revenge" }, [1821] = { push = -1, act = "mode_revenge" } },
	axel = { [1982] = { push = -1, act = "mode_revenge" } } }

-- where the start scene has them, cm from the room's middle on the line through it: he on one side, Sora on the other, face to face (DATA TT20_MS603_RE.bar, EH21_MS101.bar
-- and their rooms' spawns; the shots of re_13 are made for the 350 cm between them). Only with the scene in the build (gen `start`): else he begins in the middle, as before
BossGen.START = { axel = { 165, 185 }, roxas = { 170, 180 } }

-- the burning floor (core/bossfloor.lua, cl_bossfx.lua). DATA his script: word = the work word that holds the fire's record; loops = the elements that play while it
-- burns, the disc first. step = KH2 HP a GFR: the file's 0.2, which KH2 halves at 60 steps a second (EXE)
BossGen.FLOOR = { axel = { word = 404, step = 0.1, loops = { 11, 12 } } }

-- the threads of his script that do something for "the player", each run once per fighter (core/bossparty.lua). DATA his script: entry -> size = bytes of the
-- record it is started with, own = its attack meets only its own fighter. 13653 = the fire columns' watcher (a column itself hits everybody), 1964 = the
-- landing ring of the high dive (it strikes "the player" when its edge passes him)
BossGen.EACH = { axel = { [13653] = { size = 76 }, [1964] = { size = 68, own = true } } }
-- of an effect that EACH starts for every fighter in turn each viewer has the nearest n of a round drawn (ours, D-BOSS-180; it hits with all).
-- 47 = the fire column at the wall
BossGen.FEW = { axel = { [47] = 3 } }
-- the elements the lists of a client never let go for want of room (core/bossfxplay.lua keep): his burning floor -> { [element] = true } | nil
function BossGen.lasting(name)
	local out
	for _, id in ipairs(BossGen.FLOOR[name] and BossGen.FLOOR[name].loops or {}) do out = out or {}; out[id] = true end
	return out
end
-- the live threads his script may have at once (ours); no row = BdxVM.MAX_CTX. Axel: his own 16, eight watchers, four columns for each fighter at the wall
BossGen.MAX_CTX = { axel = 160 }

-- the chain of reaction commands that puts his fire out, one fighter's from the first to the end (core/bosschain.lua). DATA his script: 444 begins it, group 20
-- is Overtaker's row (490), on in the motions of a blow 16, 18, 20, 21 (B_EX110_LV99.mset range 4), acts = what follows 490 and 443
BossGen.CHAIN = { axel = { first = 444, group = 20, blows = { [16] = true, [18] = true, [20] = true, [21] = true },
	acts = { rc_run_up = true, rc_clear_light = true } } }

-- his weapons that fight for the player who won his reaction command (core/bossally.lua; gen `ally`). DATA B_EX390.bdx (the same bytes on PC and
-- disc): entry = the thread that leads them (L35823), off = "give them back" (L30901), word = where it keeps their record (W16400; +64 =
-- on); part = the object number he looks himself up by (4014, DATA 00objentry B_EX390)
BossGen.ALLY = { roxas = { entry = 35823, off = 30901, word = 16400 } }
BossGen.PART = { roxas = 4014 }

local function ally(name, t)
	local c, hands = BossGen.ALLY[name], nil
	for h, r in pairs(c and type(t.ally) == "table" and t.ally or {}) do
		if type(r) == "table" and type(r.ai) == "string" and r.ai ~= "" and type(r.motions) == "table" then hands = hands or {}; hands[h] = r end
	end
	return hands and { hands = hands, entry = c.entry, off = c.off, word = c.word } or nil
end

function BossGen.def(name, t)
	if type(t) ~= "table" then return nil, "no table" end
	if t.v ~= 1 then return nil, "version " .. tostring(t.v) end
	if type(t.ai) ~= "string" or t.ai == "" then return nil, "no ai script" end
	if type(t.motions) ~= "table" then return nil, "no motions" end
	if type(t.fx) ~= "table" or type(t.fx.el) ~= "table" then
		return nil, "no effect table (run Build-KH2 + Convert-Sora)"
	end
	local enmp = {}
	for _, s in pairs(t.sheets or {}) do
		if type(s) == "table" and s.id then enmp[s.id] = s end
	end
	local patn, order = {}, {}
	for _, r in ipairs(type(t.patn) == "table" and t.patn or {}) do
		local b, map = r[1], r[2]
		if type(b) == "number" and type(map) == "table" then
			local m = {}
			for i, v in ipairs(map) do if v ~= 255 then m[i] = v end end
			patn[b] = m
			order[#order + 1] = b
		end
	end
	local sp, weapons = t.scaleparts, ally(name, t)
	local start = type(t.start) == "table" and type(t.start.shots) == "table" and tonumber(t.start.len) and t.start or nil
	local first = type(sp) == "table" and type(sp.models) == "table" and sp.models[1] or ("boss/" .. name)
	return {
		stop = BossGen.STOP[name], stop_self = BossGen.STOP_SELF[name], leap = BossGen.LEAP[name], -- (in KH2's own room; the glue asks BossGen.stop for this fight's)
		name = name, label = BossGen.LABELS[name] or name, model = "models/kh2sora/" .. first .. ".mdl", bdx = t.ai,
		tables = { enmp = enmp, lv = t.lv or {}, atkp = t.atkp or {}, cmd = t.cmd or {} },
		motions = t.motions, motion_sets = t.motion_sets or {}, missing_slots = t.missing_slots or {},
		motions_exact = true, scaleparts = sp,
		target_height = Actor.target_up(name), -- where he is aimed at (KH cm over his place)
		captures = t.captures or {}, reactions = t.reactions or {}, -- plan 3 Task 5 (core/bossrun.lua reaction commands)
		groups0 = t.groups0, -- the collision groups on by default, a bit each (DATA: the word at +4 of his mdlx's collision table); nil = group 0
		btl_bits = #order > 0 and tonumber(t.btl_bits) or 0, patn = patn, patn_order = order, -- plan 4 Task 1
		hurt = type(t.hurt) == "table" and t.hurt or {}, -- the balls he is hit on (core/bossbody.lua); none in an old gen: the hull
		fx = t.fx, -- plan 5 Task 1
		reflect = BossGen.REFLECT[name],
		ally = weapons, part = BossGen.PART[name], -- D-BOSS-55; nil in a build from before
		no_hurting = BossGen.ALLY[name] ~= nil and not weapons or nil, -- such an old build: nobody names a fighter's motion, so none is ever "in a hurt motion"
		clash_rows = BossGen.CLASH_ROWS[name],
		clash_slot = BossGen.CLASH_SLOTS[name], -- final fix wave item 4 (EXE)
		rc_slots = BossGen.RC_SLOTS[name], the_end = BossGen.THE_END[name],
		floor = BossGen.FLOOR[name],
		chain = BossGen.CHAIN[name],
		start = start, start_at = start and BossGen.START[name] or nil, -- (Data Axel plan Task 20; core/bossintro.lua)
		each = BossGen.EACH[name], max_ctx = BossGen.MAX_CTX[name],
		modes = BossGen.MODES[name], ring = BossGen.RING[name], -- (nil: both fights; the host's ring)
	}
end

return BossGen
