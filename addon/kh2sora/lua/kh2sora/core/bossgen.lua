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
-- Saix, Xaldin, Xigbar and Larxene have their rows in files of their own (core/bossown.lua): added to the tables below at the end of this file.
local Actor, BossOwn, Ending
if include then Actor, BossOwn, Ending = include("kh2sora/core/actor.lua"), include("kh2sora/core/bossown.lua"), include("kh2sora/core/bossending.lua")
else Actor, BossOwn, Ending = require("kh2sora.core.actor"), require("kh2sora.core.bossown"), require("kh2sora.core.bossending") end
local BossGen = {}

-- the bosses a build can have, in the menu's order (builder/gmod/compile.py BOSSES); every other table here is by these names, and a boss
-- without a row in one has nothing of it
BossGen.LIST = { "roxas", "axel", "sephiroth" }
BossGen.FEATURE = { axel = "kh2sora_feature_axel", sephiroth = "kh2sora_feature_sephiroth" } -- the switch of one boss (autorun/kh2sora_init.lua); no row = always there
BossGen.MODES = { axel = { data = true }, sephiroth = { story = true } } -- the fights he has (def.modes); no row = Story and Data
-- a boss KH2 has only once: his one fight has no word before his name and is for everybody (a Story fight else only with the debug tools)
BossGen.ONLY = { sephiroth = "story" }
-- a fight whose level is KH2's own, not the host's: by boss and mode. Sephiroth: DATA ard/us/hb01.ard, program 0x4B, BattleLevel 80
BossGen.LEVEL = { sephiroth = { story = 80 } }
-- whose level and armour Sora has in it (kh2sora_sora_level | .._data, core/bosshits.lua ARMOUR), where that is not the mode's own: ours, GUESS as a fair fight
BossGen.SORA = { sephiroth = { story = "data" } }
function BossGen.level(name, mode) return BossGen.LEVEL[name] and BossGen.LEVEL[name][mode] or nil end
function BossGen.sora(name, mode) return BossGen.SORA[name] and BossGen.SORA[name][mode] or mode end
-- what the menu and the chat call a fight: "Data Axel", "Sephiroth"
function BossGen.fight_label(name, mode, label)
	if BossGen.ONLY[name] == mode then return label end
	return (mode == "data" and "Data " or "Story ") .. label
end
-- his own ring (def.ring, cm), whatever kh2sora_boss_ring says; no row = that setting. Axel: DATA map/tt20.map, the wall of his room (wish: KH2's size always)
-- Sephiroth: DATA map/hb01.map, the farthest point of the open floor from its middle (-200, 550) is 1522
BossGen.RING = { axel = 700, sephiroth = 1525 }
-- how far from the middle of his room a fighter's middle goes (cm; BossGen.stop); no row = to the ring's edge. Axel's room: 32 upright faces 696.6 cm from the middle
-- (DATA map/tt20.map type 6, flags 0x172), and KH2 keeps the player's body, a ball of r 90 (DATA P_EX100.mdlx row 0, every form's the same; EXE,
-- EXE), wholly inside the faces with flag 0x10 (EXE, the player's kind 0: EXE): 606.6 at a side's middle, 609.6 in a corner.
-- His own body is as wide (DATA B_EX110_LV99.mdlx row 0, r 90) and meets the same faces, but not while his script has set his flag 0 (obj+0x120 bit 0: no map
-- collision, EXE; DATA: from his jump out to his coming back): core/ring.lua Ring.world move. The ring (700) stays what it was for the rest:
-- his dives, his places, who joins, who is kept out
-- Roxas' room: the glass has a wall of 32 upright faces 1245.6 cm from the middle (DATA map/eh21.map type 6; user, 2026-12-23: "Like KH2"), so 1156 of 1270: 114 cm
-- before the edge. A host's own ring (kh2sora_boss_ring) keeps those 114 cm whatever its size: neither the body nor the wall grows with the room. ROOM = KH2's own size
-- Sephiroth's is not round (EDGE below): this is the largest circle in it, 1165, for a server whose build has not his room
BossGen.STOP = { axel = 607, roxas = 1156, sephiroth = 1075 }
BossGen.ROOM = { roxas = 1270 }
BossGen.STOP_MIN = 390 -- cm (ours): never nearer to the middle than this: the start scene's places lie up to 389.1 out. The smallest ring a host can set, 508, gives 394
-- how far he may go while his script has him out of the map's collision (flag 0; EXE: KH2 has no limit): Axel leaps through his flames (748)
-- to 1004 .. 1025 before it puts him at 700, unseen, for the way in the wall. Ours: a map may end there
-- Sephiroth: his script puts him over the cliff for his meteors, 1787 from the middle, without that flag (core/ring.lua Ring.world: beyond the walls he is free anyway)
BossGen.LEAP = { axel = 1100, sephiroth = 1900 }
-- .. and he himself stops there on his own steps, leaps and pushes: both bosses' bodies are r 90 too (DATA B_EX390.mdlx, B_EX110_LV99.mdlx row 0) and their mover's kind, 1, meets
-- the same faces (EXE: 1 + bit 3 of objentry +0x48; EXE: bit 0x20 of their flags 0x172). Not while he hangs on a held Sora, nor where his
-- script puts him, nor with his flag 0, which Roxas' script never sets. No row = he goes to the ring's edge
BossGen.STOP_SELF = { axel = true, roxas = true, sephiroth = true }
-- r = the fight's ring, cm -> how far his fighters go, cm | nil
function BossGen.stop(name, r)
	local s, room = BossGen.STOP[name], BossGen.ROOM[name]
	if not (s and room) then return s end
	return math.max(r - (room - s), math.min(BossGen.STOP_MIN, r))
end
-- where the player's camera stops in his room (cm from the middle); no row = nowhere. Axel's: a mesh for the camera alone, 32 sides, corners at 680
-- (DATA map/tt20.map type 11; EXE), the eye 5 before it (EXE). Roxas' room has no upright face in it (DATA map/eh21.map)
-- Sephiroth: the farthest place of his room's mesh for the camera, less 5 (DATA map/hb01.map type 11): its true line, 72 distances, comes with his edge (cl_camera.lua)
BossGen.CAMERA = { axel = 675, sephiroth = 2835 }
BossGen.LABELS = { roxas = "Roxas", axel = "Axel", sephiroth = "Sephiroth" } -- the spawn menu's names (ours)
-- his song (plan 3 Task 6, spec rule 11): the track number his fight's room plays, field and battle the same (a fight
-- changes nothing). Roxas: DATA ard/eh21.ard spawn script "btl", programs 0x41 (Story, spawn b_40) and 0x63 (Data,
-- b_80, BattleLevel 99): "Bgm 66 66" (both spawn B_EX390, objentry 0x951) = 066 The Other Promise. No other area file
-- spawns objentry 0x951 (fix wave A2 scan of every ard/us/*.ard). eh21 = his stained glass platform (D-BOSS-11)
-- Axel: 151 (DATA ard/tt20.ard). Sephiroth: 188 One-Winged Angel (DATA ard/hb01.ard, evt program 0x4B "Bgm 188 188")
BossGen.SONGS = { roxas = "066", axel = "151", sephiroth = "188" }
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
-- Sephiroth: DATA ard/us/hb01.ard b_60: he (-325, 1533), Sora (-325, 783), so both ahead of the middle (-200, 550); x = so far to the right of that line both of them are
BossGen.START = { axel = { 165, 185 }, roxas = { 170, 180 }, sephiroth = { 983, -233, x = -125 } }
-- a room that is not round: its edge is 72 distances from its middle (builder/arena/depthsbake.py -> gen/arena.lua, sv_ring.lua RingRoom), and a body stops so far before it, cm: the
-- fighters' ball r 90 (as in the other rooms), his own r 150 (DATA N_HB630.mdlx, the row of type 0)
BossGen.EDGE = { sephiroth = { fighter = 90, self = 150 } }
-- places of KH2's room in his script's work memory: address -> x right, y down, z ahead, cm, from the room's middle (Ring.turned -> the fight's own space).
-- DATA N_HB630.bdx: W16 (-750, -600, 2250) where he calls the meteors, W32 (-150, 0, 350) where he comes down again
BossGen.ROOM_POS = { sephiroth = { [16] = { -550, -600, 1700 }, [32] = { 50, 0, -200 } } }

-- the burning floor (core/bossfloor.lua, cl_bossfx.lua). DATA his script: word = the work word that holds the fire's record; loops = the elements that play while it
-- burns, the disc first. step = KH2 HP a GFR: the file's 0.2, which KH2 halves at 60 steps a second (EXE)
BossGen.FLOOR = { axel = { word = 404, step = 0.1, loops = { 11, 12 } } }

-- the threads of his script that do something for "the player", each run once per fighter (core/bossparty.lua). DATA his script: entry -> size = bytes of the
-- record it is started with, own = its attack meets only its own fighter. 13653 = the fire columns' watcher (a column itself hits everybody), 1964 = the
-- landing ring of the high dive (it strikes "the player" when its edge passes him)
-- Sephiroth: 5513 = Heartless Angel from its halo on: 60 frames later it strikes "the player", takes all his HP but 1 and starts his MP Charge (decided, 2026-12-26: everybody)
BossGen.EACH = { axel = { [13653] = { size = 76 }, [1964] = { size = 68, own = true } }, sephiroth = { [5513] = { size = 64, own = true } } }
-- his script asks for a fighter's HP and gets it (core/bossrun.lua o.hp). No row = it hears 0, as Axel's floor must: ours takes the HP itself (core/bossfloor.lua)
BossGen.FIGHTER_HP = { sephiroth = true }
-- of an effect that EACH starts for every fighter in turn each viewer has the nearest n of a round drawn (ours, D-BOSS-180; it hits with all).
-- 47 = the fire column at the wall
BossGen.FEW = { axel = { [47] = 3 } }
-- the elements that come many at once and are drawn from shared meshes (core/fxshare.lua): Sephiroth's meteors (33 the stone, 34 the blast) and fire pillars (4)
BossGen.SHARE = { sephiroth = { [4] = true, [33] = true, [34] = true } }
-- the elements the lists of a client never let go for want of room (core/bossfxplay.lua keep): his burning floor -> { [element] = true } | nil
function BossGen.lasting(name)
	local out
	for _, id in ipairs(BossGen.FLOOR[name] and BossGen.FLOOR[name].loops or {}) do out = out or {}; out[id] = true end
	return out
end
-- the live threads his script may have at once (ours); no row = BdxVM.MAX_CTX. Axel: his own 16, eight watchers, four columns for each fighter at the wall
-- Sephiroth: his own 37 with ten orbs in the air (counted offline), and up to four for each held fighter
BossGen.MAX_CTX = { axel = 160, sephiroth = 160 }
-- the attack rows of his script that the map stops (core/bossrun.lua attack_map). KH2: each row whose Flags have bit 0 (EXE); ours only where a script asks for it, a line of
-- the map a frame each. Sephiroth: DATA 00battle atkp +0x12: his orbs, thrown back ones too, and the meteors
BossGen.BG_ROWS = { sephiroth = { [1170] = true, [1635] = true, [1636] = true } }
-- the pull of a boss's attack (core/pull.lua). DATA his script: speed (cm a GFR), near, rate, reach; slot = the motion that leads to it, at = how many frames after that begins the pull does, len = how
-- long it lasts (both counted in his script run offline: tests/test_pull.lua REAL). A cut one ends when the server says so
BossGen.PULL = { sephiroth = { slot = 207, at = 35, len = 359, speed = 6, near = 250, rate = 0.01, reach = 2000 } }
BossGen.AIM_UP = { sephiroth = 70 } -- cm over a fighter's feet: where his script's targets on him are (EXE: the collision row of type 3; DATA P_EX100.mdlx row 3: ph 70). No row = his feet (ours, as Roxas' and Axel's fights were made)

-- the chain of reaction commands that puts his fire out, one fighter's from the first to the end (core/bosschain.lua). DATA his script: 444 begins it, group 20
-- is Overtaker's row (490), on in the motions of a blow 16, 18, 20, 21 (B_EX110_LV99.mset range 4), acts = what follows 490 and 443
BossGen.CHAIN = { axel = { first = 444, group = 20, blows = { [16] = true, [18] = true, [20] = true, [21] = true },
	acts = { rc_run_up = true, rc_clear_light = true } } }

-- his weapons that fight for the player who won his reaction command (core/bossally.lua; gen `ally`). DATA B_EX390.bdx (the same bytes on PC and
-- disc): entry = the thread that leads them (L35823), off = "give them back" (L30901), word = where it keeps their record (W16400; +64 =
-- on); part = the object number he looks himself up by (4014, DATA 00objentry B_EX390)
BossGen.ALLY = { roxas = { entry = 35823, off = 30901, word = 16400 } }
BossGen.PART = { roxas = 4014 }
-- his own object's number (DATA 00objentry): what his script finds and counts by it (obj_search_by_entry, obj_count_entry); no row = nobody asks
BossGen.ENTRY = {}
-- the objects his script makes that are no row of the build (gen `kin`): def.kin (core/bosskin.lua) by the object's number. Larxene makes herself
BossGen.KIN = {}
BossGen.LANDS = {} -- his class lands him out of motion range 30 (D-BOSS-369); no row = the older three, as they were made
-- the mission's gauge, { max, value, halve } (core/bdxcall/org.lua; DATA his mission file); no row = none
BossGen.GAUGE = {}

-- The Flash with several players (decided, 2026-12-26: everybody in its way gets their own Block; core/bossrun.lua). DATA his script:
-- OWN_WORDS: the work words of his script that are one fighter's each (core/bdxvm.lua): 72 = "Block was pressed". With it his reaction and hit triggers run for the fighter they are about
BossGen.OWN_WORDS = { sephiroth = { 72 } }
-- RC_ALL: the reaction commands offered to every fighter in reach, not only to the one he aims at: 664 = Block
BossGen.RC_ALL = { sephiroth = { [664] = true } }
-- BLOCKED: what a friend who blocked as well gets, for himself, while the blow that came first decides what he does: row = the blow, word = his own, cap = Sora's motion
-- blows = the row of the 13 that follow: those after a Block meet only who blocked (each other one has 13 of his own)
BossGen.BLOCKED = { sephiroth = { row = 1353, word = 72, cap = 253, blows = 1354 } }
-- HELD_MET: his blows meet one who is held where nothing can hit him (range 27), as KH2's do: no harm, but his script hears of it (EXE runs trigger 15 before the refusal), and
-- that is how a Block bounces him; and his script's attacks hit again after their row's Interval. No row = such a one is passed over, an attack hits once: Roxas' and Axel's fights were made so
BossGen.HELD_MET = { sephiroth = true }
-- WHITE_OVER: the white of his holds lies over the HUD too (FOOTAGE: Final Mix PS3 and the PS2's; Roxas' and Axel's were made under it)
-- Saix' Magna Storm (sx_ap 443.97 to 444.10 s), Xigbar's storm (ps_4140 8.6 to 9.3 s): FOOTAGE
-- Sora's effects and spells lie among his by how far they are, in one list as KH2 has it (cl_bossfx.lua oneList; D-BOSS-570). The published bosses' fights keep two
BossGen.ONE_LIST = { saix = true, xaldin = true, xigbar = true, larxene = true }
-- D-BOSS-657: who is beaten by one of these while others still fight comes down to the floor and goes on seeing the arena (sv_boss.lua BossLies, cl_arena.lua)
BossGen.LOOKS_ON = { saix = true, xaldin = true, xigbar = true, larxene = true }
BossGen.WHITE_OVER = { sephiroth = true, saix = true, xigbar = true }

-- a boss whose light on the map (cl_bossdim.lua) stays for his end scene and the game over, as in KH2, where the map's colour is a task of its own (EXE): Sephiroth's
-- last phase is dark to its end (his act "dead" takes 30 GFR to put it out; that the end scene's freeze does not stop that: GUESS), Axel's storm goes out in 30 GFR too when its act
-- ends, whatever ends it (DATA his script L9506). No row = gone with the fight
BossGen.LIGHT_STAYS = { sephiroth = true, axel = true }
-- a boss after whose start scene the HUD is made anew: its pieces come in as KH2's (cl_hud.lua, cl_cmenu.lua). FOOTAGE: all three (D-BOSS-280). No row = it is simply there again
BossGen.HUD_ANEW = { sephiroth = true, axel = true, roxas = true }
-- a boss whose HP bar goes while he cannot be locked on to, as KH2's (cl_bosshud.lua isAway, D-BOSS-582). No row = it stays then (decided, 2026-12-23: D-BOSS-170)
BossGen.BAR_GOES = {}
-- the feeling extras (core/bossmood.lua; the user, 2026-12-26; each off until a player chooses it): feathers = the element of his warps (DATA N_HB630.bdx: obj_effect_start_bind 1), sword =
-- the bone at its hilt, reach = how far along that bone's x its last ball is, cm, face = the bone of his head (DATA N_HB630.mdlx, collision rows of 382 and 230). No row = none of it
BossGen.FEELING = { sephiroth = { feathers = 1, sword = "b382", reach = 368, face = "b230" } }

-- ours, not KH2 (the user's idea, 2026-12-26; host's switch kh2sora_boss_visit; core/bossvisit.lua, core/bossrun.lua): who hides far away from him gets a visit. at = the acts in which his main
-- thread chooses what comes next, act = what it is then: Sephiroth's launcher, which appears 2 to 3 m beside its target (DATA his script L4255, L12403). pause = the acts in which nobody's
-- time runs: in his start nobody can move yet, in the other three he goes away himself (Meteor: 1787 cm from the middle). No row = never
BossGen.VISIT = { sephiroth = { act = "atk_upper", at = { mode_battle_boss = true }, pause = { battle_start = true, atk_split_flash = true, atk_hless_angel = true, atk_meteor = true } } }

local function ally(name, t)
	local c, hands = BossGen.ALLY[name], nil
	for h, r in pairs(c and type(t.ally) == "table" and t.ally or {}) do
		if type(r) == "table" and type(r.ai) == "string" and r.ai ~= "" and type(r.motions) == "table" then hands = hands or {}; hands[h] = r end
	end
	return hands and { hands = hands, entry = c.entry, off = c.off, word = c.word } or nil
end

-- the objects that his script makes and that have a script of their own (gen `kin`: Saix's claymore) -> def.kin (core/bosskin.lua) | nil. None of them is he: their HP are their own
local function kin(name, t)
	local out
	for n, r in pairs(type(t.kin) == "table" and t.kin or {}) do
		out = out or {}
		out[r.id] = { name = name .. "_" .. n, ai = r.ai, motions = r.motions, captures = r.captures, reactions = r.reactions, hurt = r.hurt, groups0 = r.groups0, el = r.el, sheet = "own",
			scaleparts = r.scaleparts } -- (the parts its script switches: without them the first one it hides hid the whole claymore, seen in the game)
	end
	for id, r in pairs(BossGen.KIN[name] or {}) do out = out or {}; out[id] = out[id] or r end
	return out
end
-- GFR his script is ahead of KH2's scene when that begins (def.lead). FOOTAGE: 5 to 10 in seven starts of KH2's own (Saix AP 10, DM 4; Xigbar PS 10; Larxene AP 8, CR 5, 6 and 5): it runs already
-- while the event is loaded. Told by his first lines, by his dark at 314 and by the white at the scene's 80
BossGen.LEAD = 8
-- The four new bosses (def.body, D-BOSS-546): KH2 tests an attack on his five balls of type 2 (EXE; DATA P_EX100.mdlx rows 4 to 8: head r 16, hands, hips, chest
-- r 18), posed. Over his 97 body motions (DATA P_EX100.mset) the lowest begins 33 cm up and the highest ends at 148 (medians): foot, head = 30 inside those, for the column's own BODY_R
BossGen.BALLS = { foot = 63, head = 118 }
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
	local g, gauge = BossGen.GAUGE[name], nil
	if g then gauge = { max = g.max, value = g.value, halve = g.halve } end
	local first = type(sp) == "table" and type(sp.models) == "table" and sp.models[1] or ("boss/" .. name)
	local def = {
		stop = BossGen.STOP[name], stop_self = BossGen.STOP_SELF[name], leap = BossGen.LEAP[name], -- (in KH2's own room; the glue asks BossGen.stop for this fight's)
		room_pos = BossGen.ROOM_POS[name],
		seb = type(t.sounds) == "table" and t.sounds.seb or nil, -- his own sound bank (DATA the seb of his .a.fm)
		name = name, label = BossGen.LABELS[name] or name, model = "models/kh2sora/" .. first .. ".mdl", bdx = t.ai,
		tables = { enmp = enmp, lv = t.lv or {}, atkp = t.atkp or {}, cmd = t.cmd or {}, gauge = gauge },
		motions = t.motions, motion_sets = t.motion_sets or {}, missing_slots = t.missing_slots or {},
		motions_exact = true, scaleparts = sp,
		target_height = Actor.target_up(name), -- where he is aimed at (KH cm over his place)
		captures = t.captures or {}, reactions = t.reactions or {}, -- plan 3 Task 5 (core/bossrun.lua reaction commands)
		groups0 = t.groups0, -- the collision groups on by default, a bit each (DATA: the word at +4 of his mdlx's collision table); nil = group 0
		btl_bits = #order > 0 and tonumber(t.btl_bits) or 0, patn = patn, patn_order = order, -- plan 4 Task 1
		hurt = type(t.hurt) == "table" and t.hurt or {}, -- the balls he is hit on (core/bossbody.lua); none in an old gen: the hull
		guards = type(t.guards) == "table" and t.guards or nil, -- what guards on his body (type 13 rows: BossObj.guards); an enemy's alone
		fx = t.fx, -- plan 5 Task 1
		reflect = BossGen.REFLECT[name], kin = kin(name, t),
		ally = weapons, entry = BossGen.ENTRY[name], part = BossGen.PART[name], lands = BossGen.LANDS[name], -- D-BOSS-55; nil in a build from before
		no_hurting = BossGen.ALLY[name] ~= nil and not weapons or nil, -- such an old build: nobody names a fighter's motion, so none is ever "in a hurt motion"
		clash_rows = BossGen.CLASH_ROWS[name],
		clash_slot = BossGen.CLASH_SLOTS[name], -- final fix wave item 4 (EXE)
		rc_slots = BossGen.RC_SLOTS[name], the_end = BossGen.THE_END[name],
		floor = BossGen.FLOOR[name],
		chain = BossGen.CHAIN[name],
		start = start, start_at = start and BossGen.START[name] or nil, -- (Data Axel plan Task 20; core/bossintro.lua)
		arrive = start and Ending.ready(t.arrive) and t.arrive or nil, leave = start and Ending.ready(t.leave) and t.leave or nil, -- D-BOSS-604
		each = BossGen.EACH[name], max_ctx = BossGen.MAX_CTX[name], bg_rows = BossGen.BG_ROWS[name], aim_up = BossGen.AIM_UP[name], fighter_hp = BossGen.FIGHTER_HP[name],
		own_words = BossGen.OWN_WORDS[name], rc_all = BossGen.RC_ALL[name], blocked = BossGen.BLOCKED[name], held_met = BossGen.HELD_MET[name], pull = BossGen.PULL[name], visit = BossGen.VISIT[name],
		modes = BossGen.MODES[name], ring = BossGen.RING[name], -- (nil: both fights; the host's ring)
	}
	local own = BossOwn.of(name)
	for _, n in ipairs(BossGen.LIST) do def.stands = def.stands or n == name or nil end -- (BossObj.stand, D-BOSS-472; the small enemies: as they were)
	def.lead = own and start and BossGen.LEAD or nil -- (the older three begin as they always did)
	def.body = own and BossGen.BALLS or nil -- (D-BOSS-546)
	if own and own.def then own.def(def, t) end
	return def
end

for _, name in ipairs(BossOwn.LIST) do
	table.insert(BossGen.LIST, name)
	for key, v in pairs(BossOwn.of(name).gen or {}) do
		BossGen[key] = BossGen[key] or {}
		BossGen[key][name] = v
	end
end

return BossGen
