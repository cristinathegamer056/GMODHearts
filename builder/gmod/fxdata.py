"""KH2 Keyblade effects for the Lua side (fx plan Task 2): the fxrec recording -> gen/fx.lua + VTF sources.

Input  <bake>/fx/kh2_fx.bin (+ .json)   PHF2 v4 as fxrec/phf2write.py writes it (Setup records it, steps/fxrec.py): KH2's own
                                        effect runtime, one 60 Hz frame per entry, textured triangle batches. Format and the
                                        reader are Dusklight's builder/sorabuild/fx/fxbake.py (the DDS decoder is a copy).
       <kh2>/<pkg>/original/obj/W_EX010.a.us   the user's own effect set (read only), for element 10's samples / colour keys
Output <out>/lua/kh2sora/gen/fx.lua     return { frameHz = 60, elements = { hit, hit_finish, hit_guard, kiseki, sys11, sys12, sys13, aerialrec, sys0..sys4 } }
                                        (unchanged by the formfx job: byte-identical for the same recording)
       <out>/materials/kh2sora/fx/fx<N>.vtf   (sources: <work>/materialsrc/kh2sora/fx/fx<N>.tga + .txt;
                                        fx<N>_<s><t> = a pack texture used with other clamps (s, t 0 / 1) than the Keyblade elements' fx<N>,
                                        or with more than one clamp setting in the packs; ..w = no smaller copies: WHOLE)
       <out>/data_static/kh2sora/fx/<pack>.dat   (formfx) the Drive form effects, packs drive / valor / wisdom / final / master / limit / anti / ground / air,
                                        format builder/gmod/fxpack.py, read by core/fxpack.lua
       <out>/lua/kh2sora/gen/fxdrive.lua  (formfx) the index of those packs, I below

  Drive form effects (formfx job; the recording = builder/sorabuild/steps/fxrec.py KEEP). Element names are the recording's
  own "<prefix>.<KH2 element id>" (sora = P_EX100.a.us, valor = P_EX100_BTLF, wisdom = P_EX100_MAGF, final = P_EX100_ULTF,
  master = P_EX100_TRIF, limit = P_EX100_KH1F, anti = P_EX100_HTLF).
  A decoded element (core/fxpack.lua) has gen/fx.lua's element shape plus
      bone      the recording's bone word (the words: DATA PAX entry +6; what each one means: below): < 0x4000 = a KH2 body bone index
                (P_EX100 skeleton), but a hit spark's 0 = no bone (PAX flags 0): it goes at the hit point;
                0x4000 (16384) = the actor root;
                0x4003 (16387) = the Keyblade tip (EXE: the weapon's collision row type 15): sora.33 (Finishing Leap), sora.44
                (Explosion), limit.20 .21 .22 .36 .38 .55 .56, wisdom.25-43, each spell's cast glow .0~<f> and .1;
                0x4005 / 0x4006 = the right / left Keyblade hand (178 / 86: Kairi sora_form.h, GUESS);
                0x4009 (16393) = Sora's collision row type 9, 105 cm over his root (EXE): cure .3 / .4; 0x4004 (16388) = the left Keyblade's tip (EXE): blizzard .7.
                core/fxdrive.lua bone_name gives each its place (0x4004: his origin)
      loop      true when KH2 plays it as a loop (kh2_fx.json "loops" > 0): KH2's code ends it (entry loops end with A121: Kairi GUESS)
      recorded  the recorded frame count, only when the frames were cut at FORM_FRAME_CAP (a 600-frame loop recording)
  I = { frameHz = 60,
        change = {"sora.1", ...}   drive-in set: A120 (slot 210) frame 0 effect triggers sora.1..13 (DATA recipe actor 0)
        revert = {"sora.15", ...}  revert set sora.15..27 (no motion starts them; Kairi sora_form.h FX_REVERT, GUESS-light)
        quickrun = {"sora.110", "sora.111"}   base Quick Run LV2 / LV3 (EXE)
        packs = { drive = { file = "data_static/kh2sora/fx/drive.dat", elements = n, bytes = n }, valor = ..., wisdom, final }
        pack_of = { ["sora.1"] = "drive", ["valor.13"] = "valor", ... }   every packed element -> its pack
        triggers = { [seq] = { {gfr, elem}, ... } }   base Sora's own effect_caster rows for the drive elements (A120 = "drivein": slots.json names slot 210 since the drive merge)
        ground = { a314 = {"sora.30", ...}, a315 = ..., a316, a318, a319, a320, a321 = ... }   (formfx2 / formfx3) base Sora's
                  ground abilities (stages A / B / C, Retaliating Slash a321 too), pack "ground"
        air = { a343 = {"sora.35", ...}, a346 = {"sora.51", "sora.52"} }   (formfx3) Aerial Finish / Magnet Burst, pack "air"
        bodyhit = { [atkp EffectOnHit] = elem }   (formfx3) the hit spark of an ability's BODY volume (gen/bodyvol.lua), not a Keyblade hit
        forms = { valor = { elements = {...}, entry = {...}, aerialrec = "valor.0", triggers = { [seq] = { {gfr, elem}, ... } } },
                  wisdom = ..., final = ..., master, limit, anti = ... } }
                  (formfx2) anti / limit .hit = { [atkp EffectOnHit] = elem } their own hit sparks (DATA PAX key words);
                  limit .code = { charge, shot, trail, catch, arcanum = { .. } } started by KH2's code (Kairi GUESS-light)
        boss = { roxas = { pack = "bex390",   (plan 5 Task 3) a boss's effects, one pack: his own file and his Keyblades'
                  el = { [id] = "bex390.<id>" }, kb = { light = { [id] = "rxkbl.<id>" }, dark = { [id] = "rxkbd.<id>" } },
                  born = { [id] = {"bex400.<id>~0", frames} }   a loop whose end comes with its start (roster `ended`)
                  kbtail = { light = { [id] = "rxkbl.<id>~<at>" }, .. },   their loop ends, as tail
                  kbribbon = { light = { [id] = as ribbon }, .. }, kbhit = { light = { [EffectOnHit] = id }, .. },   of their own files
                  tail = { [id] = "bex390.<id>~<at>" }   a loop's end as recorded: loop_end sent at frame <at>, the frames before are empty
                  screen = {id, ..}   his elements that only bend the picture behind them: not drawn (D-FX-12), in none of the others
                  hit = { [n] = id }   what a struck one shows by the row's atkp EffectOnHit n (boss_hits); hit_off = when he takes no hurt; hit_floor / hit_wall = where a shot meets the map; hit_body = on the
                      struck player's body
                  layer = { [id] = n }   his elements that ask for a layer of the picture (boss_layers)
                  kin = { claymore = { el, tail, cap, ribbon, screen, layer, hit, .. } }   the same of what his script makes, from ITS effect file (roster KIN; ids are that file's
                      own: Saix's claymore has a 5, and so has he), in his pack
                  cap = { [slot] = { {gfr, id}, .. } } } }   frame trigger 1 of his capture motions (DATA roxas.json captures)
                  ribbon = { [id] = { tex, blend, color = {r, g, b}, tail = { {r, g, b}, .. }, samples, segs, a = {bone, x, y, z}, b = .., on = { {first, last GFR}, .. } or nil } }
                      a Keyblade ribbon (boss_ribbons), drawn from the live bones (core/bossribbon.lua): the recorder has none
                      several one after the other in one element: on = one for each. + look = { {GFR, r, g, b, a}, .. }, a tail's {r, g, b, a} (ribbon_program)
                  An element that draws nothing is in none of them (one log line names them)
        kb = { [set] = { el = { [id] = "w_ex010_<set>.<id>" },   (kbhit) every Keyblade but the Kingdom Key (gen/fx.lua hit, ..), "n0" = Ultima
                  Weapon (forms.KEYBLADES): 0 appears, 1 hit, 2 finisher, 3 wall; each Keyblade's in a pack of its own, "kb_<set>"
                  trail = T } }   its trail's look, as gen/fx.lua kiseki
      Only the recorded elements are listed. entry = the A121 (slot 215) frame-0 set .1..12 + .100..102 (DATA recipe, every form);
      aerialrec = the form's Aerial Recovery element (valor / wisdom .0 at slot 162, final .64 at slot 160: DATA recipe).
      triggers = the recipe's effect_caster rows (frame trigger 1, DATA P_EX100*.mset via sounds_recipe.json) of that form's
      actor, keyed by the slots.json sequence name of the slot ("a304" = slot 620) or "s<slot>" for a slot slots.json lacks
      (215 entry, 210 drive-in, 160 Final's E212); gfr = the motion frame (GFR). No <bake>/sounds/sounds_recipe.json = no triggers.
      No drive / form element in the recording = no fxdrive.lua and no packs (one log line).

  E = { frames = { { batches = { { tex = "fx3", blend = 0|1, flags = int, verts = { x,y,z, ox,oy, u,v, r,g,b,a, ... } } } } } }
      x,y,z   KH2 cm in the Sora frame (+x left, +y up, +z forward, as gen/blade.lua): an unbound element's recorded point p
              (KH2 effect space, y DOWN) becomes (-p.x, -p.y, p.z); a bound one (PAX flag bit 0 set, bit 2 clear; `bound = true`
              on the element) (p.x, -p.y, -p.z). Dusklight core/kh2fx.cpp place(). DATA fxrec + PUBLIC (kh2fx.hpp)
      ox, oy  the camera-space offset of a billboard (batch flags bit 0), camera right and UP in KH2 cm (the recording's y is
              DOWN: oy = -off.y). Its forward part is not written (0 for 92% of the offset vertices), but for an UPRIGHT part (flags
              bit 2): there oy = the forward part, and E.up = {x,y,z} the axis it turns about (place(), D-BOSS-85)
      u, v    texture coordinates as recorded; r,g,b,a 0..255: r,g,b KH2's own (half), a x 1.992188, clamped
      blend   0 additive (dest ONE), 1 alpha (dest INVSRCALPHA); a batch with any other blend is dropped (fxbake: blend 2)
      push    cm the batch counts further from the camera in depth, - = nearer; its picture stays (kbhit, gmod/fxpush.py); absent = 0;
              {x, y, z} = shifted so along the owner's axes
      flags   PHF2 batch flags: 1 offsets (billboard), 2 sorted, 4 upright, 8 ribbon
  T = kiseki = { tex, blend, color = {r,g,b[,strength]}, samples = 8, segs = M, keys = {...}, tail = {{r,g,b,strength}, ..} }
      element 10 is a ribbon KH2 builds from the blade's motion at run time: the recording has no shape, so only its first frame
      (texture, blend, vertex colour) is read, as fxbake does. segs = M = the ribbon mesh's segment count (recording: 6 vertices per
      segment; cross-checked with the DPX header word 0 = 2M+2 of W_EX010.a.us; GUESS-light, not traced in the exe); samples = the PPP command byte +0xE of
      pppRyjDrawShipolyBone (8; DATA W_EX010.a.us); keys = the raw parameter words and key lists of element 10's pppColAccele / pppColMove / pppColor
      commands (`colAccele` / `colMove` / `color`: params = u32 words, lists = { { {time, w1, w2}, ... } }; time 0x1000 = 1.0,
      a value word = two s16 (GUESS); our notes section 1.2). Without W_EX010.a.us: samples / keys are left out.
  frameHz = 60: fxrec records with frame time 1.0, so a KH2 30 Hz step is already held for two recorded frames (research B, EXE
      EXE); every recorded frame is kept and played at 60 per second (see the task report for the check on `hit`).
"""
import json
import math
import os
import re
import shutil
import struct
import zlib

from boss import roster, scenes   # (builder/ is on sys.path: this package is found there)

from . import combatdata, fxpack, fxpush, plainvtf, textures
from .forms import KEYBLADES

FRAME_HZ = 60
UPRIGHT, RIBBON = 4, 8   # PHF2 batch flags
# element name in the PHF2 file -> key in fx.lua (research B / plan: hit = W_EX010 1, hit_finish = 2, hit_guard = 3, kiseki = 10,
# sys11 / 12 / 13 = 00effect.bar system 11 / 12 / 13)
ELEMENTS = {"kbappear": "w_ex010.0",   # the Keyblade appears (EXE), bound to the weapon's bone 2
            "hit": "w_ex010.1", "hit_finish": "w_ex010.2", "hit_guard": "w_ex010.3", "kiseki": "w_ex010.10",
            "sys11": "system.11", "sys12": "system.12", "sys13": "system.13", "aerialrec": "sora.0",
            # items task 1: element 0 = any item used (EXE), 1..4 = Potion / Hi-Potion / Ether / Elixir (DATA 03system item +6)
            "sys0": "system.0", "sys1": "system.1", "sys2": "system.2", "sys3": "system.3", "sys4": "system.4"}
KISEKI = "kiseki"
# formfx job: the Drive form effects. Ids and tags: builder/sorabuild/steps/fxrec.py KEEP (the recording's keep list)
DRIVE_SETS = {"change": list(range(1, 14)), "revert": list(range(15, 28)), "quickrun": [110, 111]}   # sora.<id>
# formfx2 / formfx3 jobs: base Sora's abilities that start effects ({slots.json name of the move: sora.<id>}; the names not in
# slots.json yet = core/combo.lua motion_name of the KH2 motion id, as the abilities B / C plans name them). Their frames are in
# index.triggers, keyed "s<slot>" until slots.json names the slot. Start none (DATA recipe actor 0): A310 Upper Slash, A311 Slapshot,
# A312 Dodge Slash, A313 Slide Dash, A340 / A341 / A345 Aerial Sweep / Spiral / Dive, A342 Horizontal Slash.
# Two packs: Aerial Finish is on by default (kh2sora_feature_airfinish) and the ground abilities are not, so a Sora without them
# reads only the small air pack.
GROUND_SETS = {"a314": [30, 31, 32],          # Guard Break, slot 660
               "a315": [44, 45, 46, 47, 48],  # Explosion, slot 664
               "a316": [33, 34],              # Finishing Leap, slot 668
               "a318": [53, 54, 55, 56],      # Flash Step, slot 676
               "a319": [49, 50],              # Vicinity Break, slot 680
               "a320": [40, 41],              # Counterguard, slot 684 (KH2's own name A317)
               "a321": [39]}                  # Retaliating Slash, slot 688 (KH2's own name A344)
AIR_SETS = {"a343": [35, 36, 37, 38],         # Aerial Finish, slot 776
            "a346": [51, 52]}                 # Magnet Burst, slot 788
# atkp EffectOnHit n -> Sora's own hit spark (PAX key word 1 + mask 1 << (n - 1), DATA P_EX100.a.us; EXE takes the attack
# OWNER's set). Used by (DATA atkp): 2 = Explosion 911 / 912, Counterguard 1581, Vicinity Break 1869, Magnet Burst 1901; 3 = Finishing
# Leap 854; 1 = Magnet Burst 1903. That a body volume's owner is Sora's own set, not the Keyblade's = GUESS-light (they are
# P_EX100.mdlx collision rows). The sparks go in the pack of the abilities that use them: .42 / .43 ground, .14 air
BODY_HIT = {1: 14, 2: 42, 3: 43}
GROUND_HITS, AIR_HITS = (42, 43), (14,)
FORM_PREFIXES = ("valor", "wisdom", "final", "master", "limit", "anti")
FORM_ACTORS = {"valor": "10", "wisdom": "11", "final": "14", "master": "13", "limit": "12", "anti": "15"}   # sounds_recipe.json actor ids (DATA recipe "name")
SORA_ACTOR_ID = "0"
FORM_ENTRY = list(range(1, 13)) + [100, 101, 102]   # A121 slot 215 @0 (DATA recipe actors 10 / 11 / 14)
# slot 162 @0; Final's E212 and Anti's F212 slot 160 @0 (DATA recipe)
FORM_AERIALREC = {"valor": 0, "wisdom": 0, "final": 64, "master": 0, "limit": 0, "anti": 0}
# a form's own hit sparks: atkp EffectOnHit n -> element. KH2 takes the attack owner's set's record with key word 1 and mask
# 1 << (n - 1) (EXE, fx research 1.2; key words +8 / +0xC of the PAX entry: DATA P_EX100_HTLF / _KH1F.a.us). Anti has no
# Keyblade: every hit uses these. limit.25 = a Limit shot on a wall or an invulnerable target (core/fxpick.lua hit_spark). Limit: hits whose owner is Sora's body, not the Keyblade (which rows those are: GUESS).
FORM_HIT = {"anti": {1: 13, 2: 16, 3: 14, 4: 15}, "limit": {1: 24, 2: 37, 3: 46}}
# started by KH2's code, no motion trigger: what each one is = Kairi sora_limfx.h:15-17 (GUESS-light)
# arcanum = Ars Arcanum's blade glows, right hand .35 and Keyblade tip .36 (one key, a list)
FORM_CODE = {"limit": {"charge": 20, "shot": 23, "trail": 32, "catch": 34, "arcanum": [35, 36]}}
# wisdom task 9: his bullet, its ends by SubId / 256 (core/shots.lua burst: GUESS-light), the Quick Run effect by ability level (EXE
# EXE: id = level + 0x6C; LV1 has none, base Sora's are `quickrun` above). cl_shots.lua asks for them: KH2Sora.FX.code
FORM_CODE["wisdom"] = {"shot": 20, "end0": 21, "end3": 22, "end5": 24, "qrun2": 110, "qrun3": 111, "qrun4": 112}
# frames kept of one drive / form element: the 600-frame loop recordings (fxrec --frames 600) would make the files huge.
# 160 = A120 CHANGEFORM's length (DATA sora_motion.bin slot 210, driveforms research 3): the drive-in loops (sora.2..13) cannot
# outlive the motion that starts them (Kairi: gone at the body swap). The form entry loops (A121, 6 GFR) get the same cap = GUESS
# (KH2's code ends them; Kairi fades them 15 frames after A121, sora_form.h:331). A one-shot (kh2_fx.json loops 0) is never cut:
# Master's D334 spin (master.20) is longer (formfx2).
FORM_FRAME_CAP = 160
# magic task 3: the spell effects (recording: builder/sorabuild/steps/fxrec.py MAG_*; names "<spell>_<tier>.<id>", the cast-glow
# loop-end tails "<spell>_<tier>.0~<cast frame>"). Fire / Blizzard / Thunder / Cure = stage 1 (magic design
# decision 1 A), Magnet / Reflect = stage 2.
MAGIC_SPELLS = ("fire", "blizzard", "thunder", "cure", "magnet", "reflect")
# the spell's cast motions (KH2 motion id = magc slot / 4) -> cast frame (trigger 17): DATA 00battle magc + P_EX100.mset (magic
# research M3). Cure has no finisher motion (slot 264 absent, DATA magc). The glow tail recorded at that frame plays on that motion.
MAGIC_MOTIONS = {"fire": {56: 22, 57: 28, 58: 28}, "blizzard": {59: 16, 60: 40, 61: 36}, "thunder": {62: 18, 63: 34, 64: 30},
                 "cure": {65: 18, 67: 30}, "magnet": {68: 34, 70: 30}, "reflect": {71: 0, 72: 0, 73: 0}}
# Fire 6..12, Blizzard 7 and Reflect 12..16 = the casting forms' (formmagic; DATA the scripts)
# not shipped: Reflect 7..11 = no drawing the script starts (DATA reflect script: the forms' are 12 / 13 for 0 / 1, the bursts + 10)
# Magnet 5 / 6 are started by no line of its script either (DATA magnet script)
MAGIC_SKIP = {"magnet": {5, 6}, "reflect": set(range(7, 12))}
MAGIC_NO_GLOW = ("reflect",)   # its MAGIC_START starts no element (-1) and element 0 is the barrier (DATA reflect script)
MAGIC_LIFE = {"magnet": {3: {1: 302, 2: 340, 3: 378}}}   # frames kept of a loop the script ends: grow + hold + shrink (DATA magi m[17..19]), the longest form's (Master; base 167 / 190 / 213)
MAGIC_GLOW = 0   # element 0 = the cast glow loop (GUESS-light, Dusklight fxbake): only its tails ship, the raw 600-frame loop does not
# plan 5 Task 3: a boss's effects (recording: builder/sorabuild/steps/fxrec.py): pack = his own recording prefix too, roster row fx; fx_hands / hands
# = the prefixes / objects of his weapons
BOSSES = roster.BOSSES
# D-BOSS-664: KH2 has no smaller copies of its effect pictures (DATA: each .dds of the recording has the one). In a small copy the points at an edge take from the
# other side of the picture: from afar the black tip of Saix's pillars came out white, cut straight, with red lines. Their pictures are files of their own
# (fx<N>_<s><t>w), without copies; the published bosses' and enemies' stay as they are
WHOLE = ("saix", "xaldin", "xigbar", "larxene")
BOSS_ROUNDS = 2   # ours: rounds (DPD total time) kept of a boss's loop, FORM_FRAME_CAP at least: his script ends a loop when it likes, so
# the client goes round in it; the first round is the start, the second the steady one
# the recordings whose loops turn_of() looks at (D-BOSS-520), None = all of them. Of the published bosses and enemies only those loops that were measured to
# come nearer to KH2 so (D-BOSS-522: KH2's next 300 frames against the ones shown, both builds); the others stay as they are
TURNS = {"bex130": None, "bex140": None, "bex160": None, "bex220": None, "bex400": None,
         "bex390": {2, 3, 16, 17, 39, *range(45, 53), 62, 63}, "bex110": {41, 42}, "nhb630": {23, 24, 26, 27, 30, 31, 32},
         "mex420": {8, 10}, "mex050": {7, 10}, "mex760": {17}, "mex930": {13, 14}}
LOOK, ALIEN = 8, 200.0
# kbhit: the other Keyblades (recording: steps/fxrec.py KB_SETS): set -> its recording prefix. DATA W_EX010_<set>.a.us: every file has the same
# five elements with the same key words: 1 = EffectOnHit 1, 2 = EffectOnHit 2, 3 = a wall, 0 and 10 by the exe
KB = {st: "w_ex010_" + st for st, _item, _name in KEYBLADES if st != "00"}
KB_IDS, KB_TRAIL = (1, 2, 3, 0), 10
KB_PACK = "kb_"
RIBBON_FLAG = 0x10000   # PAX flags: the effect gets two points of its owner's bones (EXE)
TRIG_EFFECT = 1   # mset frame trigger 1 "effect_caster" [element id] (DATA)
RECIPE_REL = os.path.join("sounds", "sounds_recipe.json")
SLOTS_JSON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slots.json")
SRC_NAME = "kh2_fx.bin"
PKG_ORDER = ["kh2_first", "kh2_second", "kh2_third", "kh2_fourth", "kh2_fifth", "kh2_sixth"]   # later packages override (phf2write.kh2_path)
SORA_WEAPON_SET = "obj/W_EX010.a.us"
PPP_SHIPOLY_BONE = 0xC8   # command id (table index + 1) of pppRyjDrawShipolyBone in element 10's table (DATA W_EX010.a.us + EXE name table, fx-research-B 1.2)
PPP_SCREEN = 160   # pppKeShpDtt (gmod/ppp.py SCREEN_COPY)
SHIPOLY_SAMPLES = 0xE   # .. byte +0xE of it (kiseki_pax)
SHIPOLY_BONE_PARAMS = 0x14   # its parameter block size in bytes (DATA W_EX010.a.us, fx-research-B 1.2: "20-byte parameter block")
KEY_COMMANDS = {0x1F: "colAccele", 0x27: "colMove", 0x2B: "color"}   # ids (index + 1) of pppColAccele, pppColMove, pppColor: DATA W_EX010.a.us dpd 4 command table + EXE names (fx-research-B 1.2)
KEY_END = 0xFFFFF000     # key-list terminator word: DATA W_EX010.a.us (every list ends with it, fx-research-B 1.2)
COLOR_SCALE = 1.992188   # KH2 vertex colour x 1.992188, not cut before the picture (EXE: the vertex shader at file EXE and eight more, "mul o1, r1, 1.992188"; D-FX-19)
# D3D destination blend of a recorded batch: 2 = ONE (additive), 6 = INVSRCALPHA (alpha), others dropped: DATA PHF2 recording (fxbake.py)
BLEND_ONE, BLEND_INVSRCALPHA = 2, 6
BLEND_ZERO, BLEND_SRCALPHA, OP_ADD, OP_REVSUB = 1, 5, 1, 3   # the other D3D11 numbers a boss's batches have (PUBLIC d3d11.h)
Z_ALWAYS = 8     # D3D11 depth test of a batch (its word 9, state +0x264): 2 = LESS, the usual one, 8 = ALWAYS (PUBLIC d3d11.h)
OVER = 16        # pack batch flag: drawn over everything (cl_fx.lua)
FRONT = 32       # .. only the triangles that face the eye (the PC port culls the back of a solid draw: its cull state, batch word 7, is 3 = BACK)
# (64 = the second draw an older build had for what is over full brightness: the client leaves it out; 128: fxpack)
NO_PICTURE = 0.5   # u and v of every corner of a draw without a picture (KH2 gives it the point 2048 of 4096)
PPP_FLAGS = 202  # pppRyjMngFlag: its key byte 6 = the layer an effect asks for (EXE -> effect +0xC0)
TAKES = 2   # pack blend: picture - source x alpha (cl_fx.lua)
SOLID = 3   # .. covers and writes depth: a solid shape
MASK = 4    # .. writes depth only, no colour (fxpush.Mask)

HEAD = struct.Struct("<4sIIIII")
TEXENT = struct.Struct("<II")
EFFENT = struct.Struct("<32sIIIIIhHI")
BATCH = struct.Struct("<HBB4B4B4Bf4f4f3f3f3f9fII")
VERT = struct.Struct("<3f3f2fHH4H")


def numbers(vs):
    """a batch's vertices; a triangle with a corner that is no number (DATA w_ex010_j0.2, flat particles: KH2's card draws nothing of it) becomes
    nothing: all 0, seen by nobody. It keeps its place, so that the corners are as many as in the file's own play (fxpush.split)"""
    if any(x != x for x in (v[0] + v[1] + v[2] + v[3] + v[4] + v[5] for v in vs)):
        for k in range(0, len(vs), 3):
            if any(c != c for v in vs[k:k + 3] for c in v[:6]):
                vs[k:k + 3] = [(0.0,) * 6 + v[6:13] + (0,) for v in vs[k:k + 3]]
    return vs


class Phf2:
    """PHF2 v4 reader (fxbake.Phf2; the kh2_fx.bin is small here, so it is read whole)"""

    def __init__(self, path):
        with open(path, "rb") as f:
            self.raw = f.read()
        try:
            magic, ver, nt, ne, tt, et = HEAD.unpack_from(self.raw, 0)
            if magic != b"PHF2" or ver != 4:
                raise ValueError("not a PHF2 v4 file")
            self.textures = [TEXENT.unpack_from(self.raw, tt + 8 * i) for i in range(nt)]
            self.effects = {}
            for i in range(ne):
                nm, off, _ps, _us, nf, _fl, bone, pf, _r = EFFENT.unpack_from(self.raw, et + EFFENT.size * i)
                self.effects[nm.split(b"\0", 1)[0].decode()] = (off, nf, bone, pf)
            self.added = {}   # {number: picture} of add()
            self.own = {}   # {name: body} played by us instead (ppprec.own: a boss's `played`, fxtrail.repair)
            # a picture several files bring along (each Keyblade's copy of a common one) counts as its first
            first, self.same = {}, {}
            for i in range(nt):
                b = self.texture(i)
                if b and first.setdefault(b, i) != i:
                    self.same[i] = first[b]
        except (struct.error, ValueError) as e:
            raise ValueError(f"{path}: {e}")

    def texture(self, i):
        off, size = self.textures[i]
        return self.added[i] if off is None else self.raw[off:off + size]

    def add(self, blob):
        """the number of one more picture (a DDS), which the recording does not have"""
        i = len(self.textures)
        self.textures.append((None, len(blob)))
        self.added[i] = blob
        return i

    def _bytes(self, name, count):
        """the unpacked bytes of each frame; count > 0 = only the first `count` frames"""
        off, nf, _bone, _pf = self.effects[name]
        raw, off = (self.own[name], 0) if name in self.own else (self.raw, off)
        table = struct.unpack_from(f"<{nf + 1}I", raw, off)
        base = off + 4 * (nf + 1)
        for i in range(min(nf, count) if count else nf):
            yield zlib.decompress(raw[base + table[i]:base + table[i + 1]])

    def clamps(self, name, count=0):
        """{(texture index, (clamp u, clamp v))} of an element's batches that have vertices, as clamp_flags reads them"""
        out = set()
        for d in self._bytes(name, count):
            q = 4
            for _ in range(struct.unpack_from("<I", d, 0)[0]):
                b = BATCH.unpack_from(d, q)
                q += BATCH.size + VERT.size * b[43]
                if b[0] < 0xFFFE and b[43]:
                    out.add((self.same.get(b[0], b[0]), (bool(b[12]), bool(b[13]))))
        return out

    def frames(self, name, count=0):
        """[[(batch tuple, [vertex tuple])]] per frame; count > 0 = only the first `count` frames"""
        out = []
        for d in self._bytes(name, count):
            (nb,) = struct.unpack_from("<I", d, 0)
            q, fr = 4, []
            for _ in range(nb):
                b = BATCH.unpack_from(d, q)
                q += BATCH.size
                if b[0] in self.same:
                    b = (self.same[b[0]],) + b[1:]
                nv = b[43]
                fr.append((b, numbers([VERT.unpack_from(d, q + k * VERT.size) for k in range(nv)])))
                q += VERT.size * nv
            out.append(fr)
        return out


# ---- DDS -> BGRA8 (fxbake.decode_dxt5 / dds_bgra; DXT5 and uncompressed 32-bit, the textures are small)
def _c565(c):
    return ((c >> 11) & 31) * 255 // 31, ((c >> 5) & 63) * 255 // 63, (c & 31) * 255 // 31


def decode_dxt5(data, w, h):
    out = bytearray(w * h * 4)
    q = 0
    for by in range(0, h, 4):
        for bx in range(0, w, 4):
            a0, a1 = data[q], data[q + 1]
            abits = int.from_bytes(data[q + 2:q + 8], "little")
            c0, c1 = struct.unpack_from("<HH", data, q + 8)
            cbits = struct.unpack_from("<I", data, q + 12)[0]
            q += 16
            p0, p1 = _c565(c0), _c565(c1)
            if c0 > c1:
                pal = [p0, p1, tuple((2 * p0[i] + p1[i]) // 3 for i in range(3)), tuple((p0[i] + 2 * p1[i]) // 3 for i in range(3))]
            else:
                pal = [p0, p1, tuple((p0[i] + p1[i]) // 2 for i in range(3)), (0, 0, 0)]
            if a0 > a1:
                apal = [a0, a1] + [((7 - i) * a0 + i * a1) // 7 for i in range(1, 7)]
            else:
                apal = [a0, a1] + [((5 - i) * a0 + i * a1) // 5 for i in range(1, 5)] + [0, 255]
            for py in range(4):
                for px in range(4):
                    x, y = bx + px, by + py
                    if x >= w or y >= h:
                        continue
                    i = py * 4 + px
                    c = pal[(cbits >> (2 * i)) & 3]
                    o = (y * w + x) * 4
                    out[o], out[o + 1], out[o + 2], out[o + 3] = c[2], c[1], c[0], apal[(abits >> (3 * i)) & 7]   # BGRA
    return bytes(out)


def dds_bgra(blob):
    if blob[:4] != b"DDS ":
        raise ValueError("not a DDS")
    hgt, wid = struct.unpack_from("<II", blob, 12)
    fourcc = blob[84:88]
    bpp = struct.unpack_from("<I", blob, 88)[0]
    body = blob[128:]
    if fourcc == b"DXT5":
        return wid, hgt, decode_dxt5(body, wid, hgt)
    if fourcc == b"\0\0\0\0" and bpp == 32:
        rm, gm, bm, am = struct.unpack_from("<IIII", blob, 92)
        out = bytearray(wid * hgt * 4)

        def shift(m):
            return (m & -m).bit_length() - 1 if m else 0

        sr, sg, sb, sa = shift(rm), shift(gm), shift(bm), shift(am)
        for i in range(wid * hgt):
            px = struct.unpack_from("<I", body, i * 4)[0]
            out[i * 4] = (px & bm) >> sb & 255
            out[i * 4 + 1] = (px & gm) >> sg & 255
            out[i * 4 + 2] = (px & rm) >> sr & 255
            out[i * 4 + 3] = (px & am) >> sa & 255 if am else 255
        return wid, hgt, bytes(out)
    raise ValueError(f"unsupported DDS {fourcc!r} {bpp} bpp")


# ---- W_EX010.a.us: element 10's samples and colour keys (DATA; layout from our notes 1.2, checked on the file)
def kh2_effect_file(kh2):
    """<kh2>/<pkg>/original/obj/W_EX010.a.us, the last package that has it (phf2write.kh2_path); None when absent"""
    hit = None
    for p in PKG_ORDER:
        c = os.path.join(kh2, p, "original", *SORA_WEAPON_SET.split("/"))
        if os.path.isfile(c):
            hit = c
    return hit


def pax_of(raw):
    """offset of the PAX in a file (a BAR with a type 0x12 entry, or the PAX itself); None when there is none"""
    base = 0
    if raw[:4] == b"BAR\x01":
        found = [struct.unpack_from("<I", raw, 0x18 + 0x10 * i)[0] for i in range(struct.unpack_from("<I", raw, 4)[0])
                 if struct.unpack_from("<H", raw, 0x10 + 0x10 * i)[0] == 0x12]
        if not found:
            return None
        base = found[0]
    return base if raw[base:base + 4] == b"PAX_" else None


def command_table(dpx):
    """the command table whose entry list holds pppRyjDrawShipolyBone (id 0xC8, parameter size 0x14; DATA): (offset, [(id, size, a, b)]).
    Table = u32 size, u16 0, u16 n, then n x (u32 id, u16 size, u16 flags, u32 a, u32 b); a / b are offsets from a block base that
    puts the first entry's data right behind the entries. None unless exactly one table matches"""
    found = []
    for o in range(0, len(dpx) - 8, 4):
        _x, z, n = struct.unpack_from("<IHH", dpx, o)
        if z != 0 or not 1 <= n <= 40 or o + 8 + 16 * n > len(dpx):
            continue
        ents, ok = [], True
        for i in range(n):
            cid, sz, _fl, a, b = struct.unpack_from("<IHHII", dpx, o + 8 + 16 * i)
            if not (cid < 0x100 and sz < 0x400 and a < b < 0x10000):
                ok = False
                break
            ents.append((cid, sz, a, b))
        if ok and any(e[0] == PPP_SHIPOLY_BONE and e[1] == SHIPOLY_BONE_PARAMS for e in ents):
            found.append((o, ents))
    return found[0] if len(found) == 1 else None


def kiseki_pax(raw):
    """{"segs_word": DPX word 0 (= 2M+2: GUESS-light, fits the recording), "samples": int, "keys": {...}} from W_EX010.a.us bytes; None when its layout is not as read"""
    base = pax_of(raw)
    if base is None:
        return None
    n = struct.unpack_from("<I", raw, base + 8)[0]
    dpx_at = base + struct.unpack_from("<I", raw, base + 12)[0]
    if not any(struct.unpack_from("<H", raw, base + 0x10 + 0x50 * i + 2)[0] == 10 for i in range(n)):
        return None   # no element id 10
    dpx = raw[dpx_at:]
    t = command_table(dpx)
    if t is None:
        return None
    o, ents = t
    data0 = o + 8 + 16 * len(ents) - ents[0][2]   # offsets are relative to a base where entry 0's data follows the entries
    out = {"segs_word": struct.unpack_from("<I", dpx, 0)[0], "keys": {}}
    for cid, sz, a, b in ents:
        p0, p1 = data0 + a, data0 + b
        if cid == PPP_SHIPOLY_BONE:
            out["samples"] = dpx[p0 + 0xE]   # parameter block byte +0xE (samples)
        elif cid in KEY_COMMANDS:
            words = list(struct.unpack_from(f"<{(p1 - p0 - sz) // 4}I", dpx, p0 + sz))
            lists, cur = [], []
            for w in words + [KEY_END]:
                if w == KEY_END:
                    if cur:
                        lists.append([cur[i:i + 3] for i in range(0, len(cur), 3)])
                    cur = []
                else:
                    cur.append(w)
            out["keys"][KEY_COMMANDS[cid]] = {"params": list(struct.unpack_from(f"<{sz // 4}I", dpx, p0)), "lists": lists}
    return out if len(out["keys"]) == len(KEY_COMMANDS) and "samples" in out else None


# ---- the Lua tables
def num(x, nd):
    s = f"{x:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def colour(c):
    """an alpha as GMod has it: 255 = full, more is cut"""
    return min(255, int(round(c / 32767.5 * COLOR_SCALE * 255)))


def half(c):
    """a colour as KH2 has it: its own byte, 128 = full, up to 255 = 2 x full. The element, trail or ribbon says `half`: its material brings COLOR_SCALE
    (cl_fx.lua). Without `half` (an older build): 255 = full, more was cut"""
    return max(0, min(255, int(round(c / 32767.5 * 255))))


def rgba(q):
    """a PHF2 vertex's colour as `half` has it"""
    return half(q[10]), half(q[11]), half(q[12]), colour(q[13])


def convert_batch(b, vs, bound, tex_name):
    """(blend, flags, flat vertex Raw) of one PHF2 batch; None when its blend is not additive / alpha (dropped, as fxbake)"""
    en, dst = b[3], b[6]
    blend = 0 if dst == BLEND_ONE else (1 if dst == BLEND_INVSRCALPHA else 2)   # D3D: 2 ONE, 6 INVSRCALPHA, 1 ZERO
    if not en or blend == 2:
        return None
    flat = []
    for p in vs:
        x, y, z, ox, oy, u, v = place(p, bound, own_axis(b))
        flat += [num(x, 3), num(y, 3), num(z, 3), num(ox, 3), num(oy, 3), num(u, 5), num(v, 5), *[str(c) for c in rgba(p)]]
    return blend, b[2], combatdata.Raw("{" + ",".join(flat) + "}")


PUSH = 44        # behind a batch's 44 numbers: how much further from the camera it counts in depth, cm (- = nearer; near)


MASKING = (OP_ADD, BLEND_ZERO, BLEND_ONE)    # ours, of a fxpush.Mask: a blend that shows nothing (no recording has it)


def near(frames, push, bound, name="", log=print):
    """raw PHF2 frames, every batch cut where KH2's push changes and with it as one number more (fxpush.split); push = fxpush's runs | None. A part that is
    only depth gets the blend MASKING. A shift
    along the owner's axes turns as place() turns the points: [x, y, z]"""
    if not push:
        return frames
    s = 1 if bound else -1
    along = lambda z: [s * z[0], -z[1], -s * z[2]] if isinstance(z, tuple) else z   # noqa: E731

    def cut(b, z):
        if isinstance(z, fxpush.Mask):
            b, z = b[:4] + MASKING + b[7:], z.push
        return b + (along(z),) if z else b
    return [[(cut(b, z), vs) for b, vs, z in fr] for fr in fxpush.split(frames, push, name, log)]


def push_of(b):
    return b[PUSH:PUSH + 1]


def json_rows(bake):
    """{name: row} of <bake>/fx/kh2_fx.json; {} when missing / unreadable"""
    try:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), encoding="utf-8") as f:
            return dict(json.load(f).get("effects", {}))
    except (OSError, ValueError, AttributeError):
        return {}


DISC_PLAYER = "ppprec.py"         # kh2_fx.json "_meta.source" of a PS2-disc build: our own player's, not a recording


def json_source(bake):
    """the file name of the program that wrote <bake>/fx/kh2_fx.json; "" when missing / unreadable"""
    try:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), encoding="utf-8") as f:
            return str(json.load(f)["_meta"]["source"]).rpartition("/")[2]
    except (OSError, ValueError, TypeError, KeyError):
        return ""


def element_table(frames, bound, tex_name):
    out = []
    for fr in frames:
        bs = []
        for b, vs in fr:
            c = convert_batch(b, vs, bound, tex_name)
            if c is None:
                continue
            t = {"blend": c[0], "flags": c[1], "verts": c[2]}
            if b[0] < 0xFFFE:
                t["tex"] = tex_name(b[0])
            for z in push_of(b):
                t["push"] = z
            bs.append(t)
        out.append({"batches": bs})
    up = own_up(frames, bound)
    return {"frames": out, "half": True, "up": list(up)} if up else {"frames": out, "half": True}


def kiseki_table(src, name, tex_name, pax, log):
    fr = src.frames(name, 2)
    first = next((b for f in fr for b in f if b[1]), None)
    if first is None:
        log("fx: kiseki (%s) has no vertices in its first frames: left out" % name)
        return None
    b, vs = first
    blend = 0 if b[6] == BLEND_ONE else (1 if b[6] == BLEND_INVSRCALPHA else 2)
    t = {"blend": blend if b[3] and blend != 2 else 0, "color": list(rgba(vs[0])[:3]), "half": True}
    if b[0] < 0xFFFE:
        t["tex"] = tex_name(b[0])
    segs = len(vs) // 6 if len(vs) % 6 == 0 else None
    if pax is not None:
        t["samples"] = pax["samples"]
        t["keys"] = pax["keys"]
        w = pax["segs_word"]
        if w >= 2 and w % 2 == 0 and segs is not None and (w - 2) // 2 != segs:
            log("WARNING fx: kiseki segs %d (recording: 6 vertices per segment) != DPX header %d = 2M+2 (M %d): keeping the recording's"
                % (segs, w, (w - 2) // 2))
        if segs is None and w >= 2 and w % 2 == 0:
            segs = (w - 2) // 2
    if segs is not None:
        t["segs"] = segs
    return t


def kiseki_program(t, src, name, raw, log):
    """the strength (color's 4th value, only where it is not 255) and the end (tail) of a Keyblade's trail, from its own programs (ribbon_program)"""
    from . import ppp
    try:
        p = ribbon_program(ppp.Pax(raw), KB_TRAIL, ribbon_batches(src.frames(name)))
        if not p or len(p["look"]) != 1:
            raise Unlike("it changes while its window is open")
    except Exception as e:    # noqa: BLE001    (a build without it draws it as before)
        log("WARNING fx: %s: the trail has full strength and no end of its own (%s: %s)" % (name, type(e).__name__, e))
        return t
    a = p["look"][0][4]
    if a != 255:
        t["color"] = [*t["color"], a]
    if p.get("tail"):
        t["tail"] = p["tail"]
    return t


def clamp_flags(frames_of):
    """texture index -> {(clamp u, clamp v)} over every batch that uses it (frames_of = [frames per element]). More than one setting:
    the Keyblade elements (gen/fx.lua) get one clamped VTF and a log line (write_textures), the packs one VTF per setting
    (build_drive tex_name)"""
    use = {}
    for frames in frames_of:
        for fr in frames:
            for b, vs in fr:
                if b[0] < 0xFFFE and vs:
                    use.setdefault(b[0], set()).add((bool(b[12]), bool(b[13])))
    return use


def write_textures(src, used, clamps, work, log, extra=None):
    """fx<N>.tga + .txt per used texture; extra = {name: (texture index, clamps set)} more files (formfx: the Drive form
    textures, fx<N>_<s><t> when the Keyblade elements use fx<N> with other clamps)"""
    d = os.path.join(work, "materialsrc", "kh2sora", "fx")
    if os.path.isdir(d):
        shutil.rmtree(d)
    os.makedirs(d)
    names = []
    for nm, (i, cl) in sorted((extra or {}).items()):
        w, h, bgra = dds_bgra(src.texture(i))
        cs, ct = any(c[0] for c in cl), any(c[1] for c in cl)
        if len(cl) > 1:
            log("fx: texture %s is used with %s: written with clamps=%d clampt=%d" % (nm, sorted(cl), cs, ct))
        with open(os.path.join(d, nm + ".tga"), "wb") as f:
            f.write(textures.tga(w, h, bgra))
        with open(os.path.join(d, nm + ".txt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vtex_txt(cs, ct, nm.endswith("w")))
        names.append(os.path.join(d, nm + ".txt"))
    for i in sorted(used):
        w, h, bgra = dds_bgra(src.texture(i))
        cs = any(c[0] for c in clamps.get(i, ()))
        ct = any(c[1] for c in clamps.get(i, ()))
        if len(clamps.get(i, ())) > 1:
            log("fx: texture fx%d is used with %s: written with clamps=%d clampt=%d" % (i, sorted(clamps[i]), cs, ct))
        with open(os.path.join(d, f"fx{i}.tga"), "wb") as f:
            f.write(textures.tga(w, h, bgra))
        with open(os.path.join(d, f"fx{i}.txt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vtex_txt(cs, ct))
        names.append(os.path.join(d, f"fx{i}.txt"))
    return names


def clear_output(out):
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    for n in ("fx.lua", "fxdrive.lua", "fxsmear.lua"):
        if os.path.isfile(os.path.join(gen, n)):
            os.remove(os.path.join(gen, n))
    shutil.rmtree(os.path.join(gen, "fx"), ignore_errors=True)   # formfx: an older layout's per-element files
    shutil.rmtree(os.path.join(out, "data_static", "kh2sora", "fx"), ignore_errors=True)   # formfx: the Drive form packs
    shutil.rmtree(os.path.join(out, "materials", "kh2sora", "fx"), ignore_errors=True)


# ---- formfx job: the Drive form effects
def drive_names(effects):
    """{set: [names]} of DRIVE_SETS that the recording holds, in id order"""
    return {k: ["sora.%d" % i for i in ids if "sora.%d" % i in effects] for k, ids in DRIVE_SETS.items()}


def ability_names(effects, sets):
    """{move: [names]} of `sets` (GROUND_SETS / AIR_SETS) that the recording holds"""
    out = {k: ["sora.%d" % i for i in ids if "sora.%d" % i in effects] for k, ids in sets.items()}
    return {k: v for k, v in out.items() if v}


def form_names(effects, form):
    """the recording's elements of one form, in id order"""
    pre = form + "."
    return sorted((n for n in effects if n.startswith(pre) and n[len(pre):].isdigit()), key=lambda n: int(n[len(pre):]))


def json_loops(bake):
    """{name: loops} from <bake>/fx/kh2_fx.json (phf2write); {} when missing / unreadable"""
    try:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), encoding="utf-8") as f:
            return {k: int(v.get("loops") or 0) for k, v in json.load(f).get("effects", {}).items()}
    except (OSError, ValueError, AttributeError):
        return {}


def seq_names():
    """slot -> slots.json sequence name (the first name of a slot, file order)"""
    with open(SLOTS_JSON, encoding="utf-8") as f:
        names = json.load(f)
    out = {}
    for n, sl in names.items():
        out.setdefault(int(sl), n)
    return out


def recipe_triggers(recipe, actor, keep, log, elsewhere=()):
    """{seq: [[gfr, elem], ...]} of one recipe actor's effect_caster rows whose element is in `keep` (a row for an element the
    recording lacks is logged once and left out; `elsewhere` = those another file has, gen/fx.lua: left out, no line); None when the actor is not in the recipe"""
    a = (recipe.get("actors") or {}).get(actor)
    if not isinstance(a, dict):
        return None
    names, out, miss = seq_names(), {}, set()
    for sl in sorted(a.get("slots", {}), key=int):
        for t in a["slots"][sl].get("triggers", []):
            if t.get("type") != "effect_caster" or "fx" not in t:
                continue
            e = t["fx"]
            if e not in keep:
                if e not in elsewhere:
                    miss.add(e)
                continue
            out.setdefault(names.get(int(sl), "s%d" % int(sl)), []).append([int(t.get("frame", 0)), e])
    if miss:
        log("fx: recipe actor %s starts %s, not in the recording: left out" % (actor, " ".join(sorted(miss))))
    return out


def read_recipe(bake, log):
    p = os.path.join(bake, RECIPE_REL)
    if not os.path.isfile(p):
        log("fx: no %s: the Drive form effects get no motion triggers" % p)
        return None
    try:
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError) as e:
        log("WARNING fx: %s unreadable (%s): no motion triggers" % (p, e))
        return None


def drive_frames(src, name, cap):
    """(raw PHF2 frames, cut at `cap`; bound flag; bone; recorded frame count or 0) of one drive / form element"""
    _off, nf, bone, pf = src.effects[name]
    return src.frames(name, cap if cap and nf > cap else 0), bool(pf & 1) and not pf & 4, bone, (nf if cap and nf > cap else 0)


def boss_batches(b):
    """how a boss's batch is drawn: [(textured, pack blend, colour kept)], one draw after the other, each the sum KH2's own blend gives
    (EXE the GS ALPHA byte -> D3D op, source, dest, as recorded); None = no such draw in GMod.
      s x a + d (0x48) = blend 0; s x a + d (1 - a) (0x44) = 1; d - s x a (0x41 / 0x42) = TAKES
      d (1 - a) (0x46: only darkens) = blend 1 with a black source
      s x a alone (dest ZERO) = the picture blacked out by a plain opaque black, then blend 0. The same sum but where triangles of
      ONE batch lie over each other (KH2: the last one, here: all added): B_EX390 37's dome is black, so it has none"""
    kind = tuple(b[4:7])
    return {(OP_ADD, BLEND_SRCALPHA, BLEND_ONE): [(True, 0, True)],
            (OP_ADD, BLEND_SRCALPHA, BLEND_INVSRCALPHA): [(True, 1, True)],
            (OP_ADD, BLEND_ZERO, BLEND_INVSRCALPHA): [(True, 1, False)],
            (OP_REVSUB, BLEND_SRCALPHA, BLEND_ONE): [(True, TAKES, True)],
            (OP_ADD, BLEND_SRCALPHA, BLEND_ZERO): [(False, 1, False), (True, 0, True)],
            MASKING: [(False, MASK, True)]}.get(kind)


def boss_frames(frames, bound, tex_name, name, log):
    """pack_frames for a boss's element: every blend KH2 gives it (boss_batches), not only the destination's (Sora's packs). A draw without
    a picture has none (the recorder names the page the draw before it used: Roxas' white sky 36 / 43 took a black point of it and
    was not seen), and one whose depth test is off says so (OVER: the light of his dashes 5, of his spin 59, and 69)"""
    out, lost = [], {}
    for fr in frames:
        ds = []
        for b, vs in fr:
            if not b[3]:
                continue
            draws = boss_batches(b)
            if draws is None:
                lost[tuple(b[3:7])] = lost.get(tuple(b[3:7]), 0) + 1
                continue
            rows = batch_rows(b, vs, bound)
            plain = all(q[6] == NO_PICTURE == q[7] for q in vs)
            tex = tex_name(b[0], bool(b[12]), bool(b[13])) if b[0] < 0xFFFE and not plain else None
            flags = b[2] | (OVER if b[9] == Z_ALWAYS else 0)
            for textured, blend, keep in draws:
                got = rows if keep else [r[:7] + (0, 0, 0, r[10] if textured else 255) + r[11:] for r in rows]
                if any(fxpack.visible(got[k:k + 3], blend) for k in range(0, len(got) // 3 * 3, 3)):
                    ds.append((tex if textured else None, blend, flags, got, *push_of(b)))
        out.append(ds)
    for kind, n in sorted(lost.items()):
        log("WARNING fx: %s: a blend with no GMod draw %s, %d batches left out" % (name, kind, n))
    return out


def own_axis(b):
    """the axis an UPRIGHT batch (flag 4) turns about: its owner's second one, in KH2's effect space (the batch's words 33 to 41 are the owner's
    axes with his size); None = no such batch. Not always the world's: Final's flying Keyblades, his 16 / 17 / 42 and sora.32 lie on their side"""
    if not b[2] & UPRIGHT:
        return None
    n = math.sqrt(sum(c * c for c in b[36:39]))
    return tuple(c / n for c in b[36:39]) if n else (0.0, 1.0, 0.0)


def own_up(frames, bound):
    """that axis of a whole element as the packs have it, pointing up (DATA: each element has one); None = it has no such part"""
    for fr in frames:
        for b, vs in fr:
            a = own_axis(b) if vs else None
            if a:
                return (-a[0], a[1], a[2]) if bound else (a[0], a[1], -a[2])   # its second axis points down, as KH2's y
    return None


def place(q, bound, axis=None):
    """a PHF2 vertex's x, y, z, ox, oy, u, v as the packs have them (convert_batch's transform).
    axis (own_axis) = an UPRIGHT part: it turns to the camera about that axis, so what the offset has along it belongs to the point, whoever looks.
    The recorder cannot tell the two apart (fxsolve.py: both turn alike in all its cameras) and splits them as it falls: 384 - 319 cm in one
    step, -142 + 207 in the next. The number that frees is the offset's FORWARD part (D-BOSS-85): a disc on the floor has its size to the front
    and back only there. core/fxplay.lua turned() draws it"""
    p, oy = q[:3], -q[4]
    if axis:
        p, oy = [c + a * q[4] for c, a in zip(p, axis)], q[5]
    x, y, z = (p[0], -p[1], -p[2]) if bound else (-p[0], -p[1], p[2])
    return x, y, z, q[3], oy, q[6], q[7]


FLAT = 1.0      # cm, ours: a billboard no deeper than that counts as flat


def batch_rows(b, vs, bound):
    """a PHF2 batch's vertices for fxpack: [(x, y, z, ox, oy, u, v, r, g, b, a[, age[, forward]])]. age = how many 60 Hz frames ago its owner stood where the
    point hangs (it stays there when the owner goes on); left out when the whole batch goes with him.
    forward = a plain billboard's own size along the view, cm, + = away from the camera (the Drive's ball: 160; D-BOSS-87); left out under FLAT"""
    if b[2] & RIBBON and len(vs) % 6 == 0 and vs:
        rows = ribbon_rows(vs, bound)
    else:
        axis = own_axis(b)
        rows = [place(q, bound, axis) + rgba(q) + (q[8],) for q in vs]
        if b[2] & 1 and not axis and max([abs(q[5]) for q in vs] + [0]) >= FLAT:
            return [r + (q[5],) for r, q in zip(rows, vs)]
    return rows if any(r[11] for r in rows) else [r[:11] for r in rows]


def ribbon_rows(vs, bound):
    """a RIBBON batch (flag 8, pppEiDrawShipoly EXE): lines of points along a way, two or more quads across a segment, each quad 0 1 2 2 1 3
    with 0 / 2 on the one line, 1 / 3 on the next. Its offset is the way there x the width, in SPACE, turned by 90 degrees on the screen of whoever
    looks (fxsolve.py W = R J). So the rows keep the line's point, ox = the width across (signed), oy = 0, and core/fxplay.lua FX.widen turns it live.
    The solver rounds: one line's points are made one again. It knows an age only where a line falls on a whole frame (KH2 lays them evenly
    between its notes): the others lie evenly between those"""
    out, lines, at, strips = [], [], [], []       # lines: [point, age]; at: a segment's two lines; strips: [first line, last line]
    size = lambda v: math.sqrt(v[3] * v[3] + v[4] * v[4] + v[5] * v[5])
    for k in range(0, len(vs), 6):
        q = vs[k:k + 6]
        if k == 0 or q[0][6:8] != vs[k - 4][6:8] or q[1][6:8] != vs[k - 1][6:8]:            # not the next one across: another segment
            near = lines and math.dist(lines[-1][0], q[0][:3]) <= 0.05 + 1e-4 * math.sqrt(sum(c * c for c in q[0][:3]))
            if not near:
                strips.append([len(lines), 0])
                lines.append([q[0][:3], 0])
            lines.append([q[1][:3], 0])
            strips[-1][1] = len(lines) - 1
            edge = q[0][3:6], q[1][3:6]
        pair = len(lines) - 2, len(lines) - 1
        for i, v in enumerate(q):
            e = i in (1, 4, 5)
            lines[pair[e]][1] = max(lines[pair[e]][1], v[8])
            at.append((pair[e], math.copysign(size(v), sum(a * c for a, c in zip(v[3:6], edge[e])) or 1)))
    for first, last in strips:
        known = [j for j in range(first + 1, last + 1) if lines[j][1]]
        if known:
            a, step = lines[first][1], (lines[known[-1]][1] - lines[first][1]) / (known[-1] - first)
            for j in range(first, last + 1):
                lines[j][1] = a + step * (j - first)
    for (j, w), v in zip(at, vs):
        out.append((*place((*lines[j][0], 0, 0, 0, 0, 0), bound)[:3], w, 0, v[6], v[7], *rgba(v), lines[j][1]))
    return out


SORA_BLENDS = {(OP_ADD, BLEND_SRCALPHA, BLEND_ONE): 0, (OP_ADD, BLEND_SRCALPHA, BLEND_INVSRCALPHA): 1,
               (OP_REVSUB, BLEND_SRCALPHA, BLEND_ONE): TAKES, (OP_ADD, BLEND_SRCALPHA, BLEND_ZERO): SOLID, MASKING: MASK}   # (op, source, dest) as recorded


def pack_frames(frames, bound, tex_name, name="", log=print):
    """raw PHF2 frames -> fxpack.encode_element's frames: [[(tex name, blend, flags, [11 floats])]] of Sora's, the forms', the Limits' and the
    spells' elements (D-FX-19). KH2's own blend (SORA_BLENDS); a draw without a picture has none (boss_frames); OVER, FRONT; KH2's
    own colours (half)"""
    out, lost = [], {}
    for fr in frames:
        ds = []
        for b, vs in fr:
            if not b[3]:
                continue
            blend = SORA_BLENDS.get(tuple(b[4:7]))
            if blend is None:
                lost[tuple(b[3:7])] = lost.get(tuple(b[3:7]), 0) + 1
                continue
            rows = batch_rows(b, vs, bound)
            plain = bool(vs) and all(q[6] == NO_PICTURE == q[7] for q in vs)
            tex = tex_name(b[0], bool(b[12]), bool(b[13])) if b[0] < 0xFFFE and not plain else None
            flags = b[2] | (FRONT if blend == SOLID else 0)
            if b[9] == Z_ALWAYS and any(fxpack.visible(rows[k:k + 3], blend) for k in range(0, len(rows) // 3 * 3, 3)):
                flags |= OVER
            ds.append((tex, blend, flags, rows, *push_of(b)))
        out.append(ds)
    for kind, n in sorted(lost.items()):
        log("WARNING fx: %s: a blend with no GMod draw %s, %d batches left out" % (name, kind, n))
    return out


def pack_path(out, pack):
    return os.path.join(out, "data_static", "kh2sora", "fx", "%s.dat" % pack)


def magic_names(effects):
    """{spell: {tier: [recorded names]}} of MAGIC_SPELLS, id order (tails after their base id); the cast-glow loop itself and
    MAGIC_SKIP ids left out"""
    out = {}
    for sp in MAGIC_SPELLS:
        for lv in (1, 2, 3):
            pre = "%s_%d." % (sp, lv)
            got = []
            for n in effects:
                if not n.startswith(pre):
                    continue
                rest = n[len(pre):]
                base, _, tail = rest.partition("~")
                if not base.isdigit() or (tail and not tail.isdigit()):
                    continue
                i = int(base)
                if i in MAGIC_SKIP.get(sp, ()) or (i == MAGIC_GLOW and not tail and sp not in MAGIC_NO_GLOW):
                    continue
                got.append(((i, int(tail) if tail else -1), n))
            if got:
                out.setdefault(sp, {})[lv] = [n for _k, n in sorted(got)]
    return out


def magic_life(n):
    """the frames kept of a looping spell element (MAGIC_LIFE), None = no rule of its own"""
    sp, _, rest = n.partition("_")
    lv, _, i = rest.partition(".")
    return MAGIC_LIFE.get(sp, {}).get(int(i) if i.isdigit() else -1, {}).get(int(lv) if lv.isdigit() else 0)


def magic_index(names, packed):
    """gen/fxdrive.lua `magic`: {spell: {tier: {elements = [...], glow = {[motion id] = tail name}}}} over the packed names"""
    out = {}
    for sp, tiers in names.items():
        for lv, ns in tiers.items():
            ns = [n for n in ns if n in packed]
            el = [n for n in ns if "~" not in n]
            glow = {}
            for mid, f in sorted(MAGIC_MOTIONS[sp].items()):
                t = "%s_%d.%d~%d" % (sp, lv, MAGIC_GLOW, f)
                if t in ns:
                    glow[mid] = t
            if not el and not glow:
                continue
            d = {"elements": el}
            if glow:
                d["glow"] = glow
            out.setdefault(sp, {})[lv] = d
    return out


def id_names(effects, prefix):
    """{element id: recorded name} of one file, id order"""
    pat = re.compile(re.escape(prefix) + r"\.(\d+)$")
    return dict(sorted((int(m.group(1)), n) for n in effects for m in [pat.match(n)] if m))


def boss_tails(effects, prefix):
    """{element id: its loop-end tail "<prefix>.<id>~<at>"} of one file, id order"""
    pat = re.compile(re.escape(prefix) + r"\.(\d+)~\d+$")
    return dict(sorted((int(m.group(1)), n) for n in effects for m in [pat.match(n)] if m))


def boss_sets(effects):
    """{boss: {pack, el, tail, kb, kbtail, kin}} of BOSSES that the recording holds. kin = {what his script makes: {el, tail}}: of its own file"""
    out = {}
    for b, d in BOSSES.items():
        el = id_names(effects, d.fx)
        if el:
            out[b] = {"pack": d.fx, "el": el, "tail": boss_tails(effects, d.fx),
                      "kb": {k: id_names(effects, pre) for k, pre in d.fx_hands.items()},
                      "kbtail": {k: boss_tails(effects, pre) for k, pre in d.fx_hands.items()},
                      "kin": {k: {"el": id_names(effects, roster.KIN[o].fx), "tail": boss_tails(effects, roster.KIN[o].fx)} for k, o in d.kin.items()}}
    return out


def play_ours(src, kh2, bosses, log):
    """the elements of a boss's row (`played`), and their loop ends, get our player's frames; one it cannot make keeps the recording's, a WARNING each"""
    from . import ppp, ppprec
    for b, d in bosses.items():
        names = [(i, n) for t in (d["el"], d["tail"]) for i, n in t.items() if i in BOSSES[b].played]
        if not names:
            continue
        why = ""
        try:                      # (whatever it is: his trails only, the build goes on)
            aus = in_extract(kh2, boss_file(b) + ".a.us")
            pax = ppp.Pax(aus) if aus is not None else None
        except Exception as e:    # noqa: BLE001
            pax, why = None, " (%s: %s)" % (type(e).__name__, e)
        if pax is None:
            log("WARNING fx: %s: no %s.a.us to play in the KH2 extract%s: %s stay as in the recording, the trails stick to him" % (b, boss_file(b), why, ", ".join(n for _i, n in names)))
            continue
        for i, n in names:
            try:
                src.own[n] = ppprec.own(src, n, pax, i, int(n.partition("~")[2]) if "~" in n else None)
            except Exception as e:   # noqa: BLE001
                log("WARNING fx: %s: %s stays as in the recording, its trail sticks to him (%s: %s)" % (b, n, type(e).__name__, e))


def play_ended(src, kh2, bosses, log):
    """a row's `ended`: d["born"] = {element id: "<name>~0"}, those elements played by our player with loop_end at once, on the recording's pictures.
    One it cannot make keeps the loop end the recording has, a WARNING each"""
    from . import ppp, ppprec
    for b, d in bosses.items():
        names = [(i, d["el"][i]) for i in BOSSES[b].ended if i in d["el"]]
        if not names:
            continue
        pax, why = None, ""
        try:                      # (whatever it is: these only, the build goes on)
            aus = in_extract(kh2, boss_file(b) + ".a.us")
            pax = ppp.Pax(aus) if aus is not None else None
        except Exception as e:    # noqa: BLE001
            why = " (%s: %s)" % (type(e).__name__, e)
        if pax is None:
            log("WARNING fx: %s: no %s.a.us to play in the KH2 extract%s: %s end as a loop that has run" % (b, boss_file(b), why, ", ".join(n for _i, n in names)))
            continue
        for i, n in names:
            try:
                body, frames, _raw, _cut = ppprec.own(src, n, pax, i, make=lambda numbers, i=i: ppprec.one(pax, numbers, i, 0, widths=True))
                off, _nf, bone, pf = src.effects[n]
                src.effects[n + "~0"], src.own[n + "~0"] = (off, frames, bone, pf), body
                d.setdefault("born", {})[i] = n + "~0"
            except Exception as e:   # noqa: BLE001
                log("WARNING fx: %s: %s ends as a loop that has run (%s: %s)" % (b, n, type(e).__name__, e))


def play_whole(src, kh2, rows, log):
    """a PC recording: the elements the recorder cannot catch whole (boss/roster.py whole), and their loop ends, get our player's frames. rows = json_rows();
    one it cannot make keeps the recording's, a WARNING each"""
    from . import ppp, ppprec
    paxes = {}
    for n in src.effects:
        rel, (ident, _, tail) = (rows.get(n) or {}).get("file"), n.rpartition(".")[2].partition("~")
        if not rel or not ident.isdigit() or int(ident) not in roster.whole(rel):
            continue
        try:                      # (whatever it is: this one's ribbon only, the build goes on)
            if rel not in paxes:
                raw = in_extract(kh2, rel) if kh2 else None
                if raw is None:
                    raise ValueError("no %s in the KH2 extract" % rel)
                paxes[rel] = ppp.Pax(raw)
            src.own[n] = ppprec.whole(src, n, paxes[rel], int(ident), int(tail) if tail else None)
        except Exception as e:    # noqa: BLE001
            log("WARNING fx: %s stays as in the recording, a ribbon of it is missing (%s: %s)" % (n, type(e).__name__, e))


def boss_file(boss, hand=None):
    """the KH2 file (without its ending) of a boss, or of his weapon in `hand`, or of what his script makes (`hand` = its name in the row's kin)"""
    b = BOSSES[boss]
    return "obj/" + (b.hands[hand] if hand in b.hands else b.kin[hand] if hand else b.obj)


def boss_own(d, hand=None):
    """({element id: name}, {element id: its loop end}) of one boss_sets() entry: his own file's, or that of `hand` (boss_file)"""
    if hand in d["kin"]:
        return d["kin"][hand]["el"], d["kin"][hand]["tail"]
    return (d["kb"][hand], d["kbtail"][hand]) if hand else (d["el"], d["tail"])


def boss_names(d):
    """the recorded names of one boss_sets() entry, each once"""
    return [n for t in (d["el"], d["tail"], d.get("born", {}), *d["kb"].values(), *d["kbtail"].values(), *(t for k in d["kin"].values() for t in k.values())) for n in t.values()]


def boss_json(bake, boss):
    """<bake>/out/boss/<boss>/<boss>.json; {} when missing / unreadable (builder/gmod/bossdata.py says so)"""
    try:
        with open(os.path.join(bake, "out", "boss", boss, boss + ".json"), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def boss_caps(table, d, totals=False):
    """{recorded name: frames kept} of his own loops whose total time the table has; totals: {name: that time}"""
    out = {}
    for el, rows in [(d["el"], (table.get("fx") or {}).get("el") or {})] + [(k["el"], ((table.get("kin") or {}).get(n) or {}).get("el") or {}) for n, k in d["kin"].items()]:
        out.update({n: rows[str(i)]["total"] if totals else max(FORM_FRAME_CAP, BOSS_ROUNDS * rows[str(i)]["total"]) for i, n in el.items() if str(i) in rows})
    return out


def in_extract(kh2, rel):
    """the bytes of <kh2>/<the last package that has it>/original/<rel> (phf2write.kh2_path); None when absent"""
    hit = None
    for p in PKG_ORDER if kh2 else ():
        c = os.path.join(kh2, p, "original", *rel.split("/"))
        if os.path.isfile(c):
            hit = c
    if hit is None:
        return None
    with open(hit, "rb") as f:
        return f.read()


def ribbon_batches(frames):
    """[the ribbon's batch or None] for each frame of an effect with a pppRyjDrawShipolyBone, out of the recording. An effect can hold more than its
    ribbon (DATA M_EX930.a.us 4, 5, 6: rings and another trail; the ribbon of 5 only from GFR 37 on): the ribbon is then the batch whose points all
    lie in one place without a width (the recorder has no bones), the longest of them where a young trail does too"""
    def flat(b):
        return bool(b[1]) and all(abs(x) < 1e-6 for v in b[1] for x in v[:6])
    if max((len(f) for f in frames), default=0) > 1:
        size = max((len(b[1]) for f in frames for b in f if flat(b)), default=0)
        return [next((b for b in f if len(b[1]) == size and flat(b)), None) for f in frames]
    return [f[0] if f and f[0][1] else None for f in frames]


def ribbon_times(at):
    """when the ribbon of ribbon_batches() is there: [[first, last] GFR], None = as long as the effect; to the recording's end = 99999 (it may go
    round)"""
    on = []
    for g, b in enumerate(at):
        if b and on and on[-1][1] == g - 1:
            on[-1][1] = g
        elif b:
            on.append([g, g])
    if on and on[-1][1] == len(at) - 1:
        on[-1][1] = 99999
    whole = len(on) == 1 and on[0][0] <= 1 and on[0][1] >= len(at) - 3
    return None if whole or not on else on


class Unlike(ValueError):
    """a ribbon's program is not what the recording draws"""


BAND_ALPHA = 128         # a ribbon's own alpha at its newest end, 0 at the oldest (EXE, the float at EXE)


def ribbon_program(pax, i, at, tail_at=0):
    """{on, look, tail} of an element's ribbon by its own PPP programs. The recording's band has alpha 0 (EXE writes it by its length), so
    the strength is the program's (gmod/ppp.py; EXE hands the program's r g b a to the drawing of the model, EXE sums them up:
    a sum under 0 counts as 255); its frames and colours must be the recording's (at = ribbon_batches()), else Unlike.
      look   [[GFR, r, g, b, a]] at each change: r g b as `half` has it, a as colour() has it but not cut (KH2's picture has the factor on the
             product with the ribbon's own fade, so it can be over 255). The band's own corner starts at BAND_ALPHA,
             so 128 = 255: full at the blade, fading evenly to its end. a 0 = unseen; its ring goes on
      on     only where several programs draw one ribbon after the other: [[first GFR, last]] of each one's drawn frames. Each program has a ring of
             samples of its own (EXE fills it as the program first draws), so each starts from nothing. One program that is unseen for
             a while (B_EX170 7) keeps its ring and is one piece
      tail   a loop's (tail_at = the frame its recorded end has loop_end at, 0 = none recorded): [[r, g, b, a]], one for each step (2 GFR) after
             loop_end while it is seen
    None: several at once, which one row cannot say"""
    from . import ppp
    effect = pax.effect(i)
    strength = lambda c: int(round(BAND_ALPHA / 255 * c[3] / ppp.TO_COLOUR * COLOR_SCALE * 255))   # noqa: E731
    byte = lambda x: min(255, x * 2)   # noqa: E731    a white corner x the particle's colour, 128 = 1.0, as the recorder has it (cut at 1.0)
    pl = ppp.Player(effect, element=pax.element(i))
    for _ in at:
        if pl.frame() is None:
            break
    on, seen, called = {}, {}, {}
    for g, prog, c in pl.blades:
        if g < len(at):
            called[g] = c
            if c[3]:
                seen.setdefault(g, []).append(c)
                on.setdefault(prog, [g, g])[1] = g
    on = sorted(on.values())
    if any(b[0] <= a[1] for a, b in zip(on, on[1:])):
        return None
    rec = {g: rgba(b[1][0])[:3] for g, b in enumerate(at) if b}
    if not rec or set(rec) != set(seen) or any(max(abs(byte(x) - y) for x, y in zip(seen[g][0], c)) > 1 for g, c in rec.items()):
        raise Unlike("its program is not what the recording draws")
    look = []
    if len(on) > 1:
        for g, c in sorted(rec.items()):
            now = [*c, strength(seen[g][0])]
            if not look or look[-1][1:] != now or any(g == a for a, _ in on):
                look.append([g, *now])
        return {"on": on, "look": look}
    for g in range(min(rec), len(at)):      # (one program: also when it is unseen, and after its end)
        now = [*rec[g], strength(called[g])] if g in rec else [*look[-1][1:4], 0]
        if not look or look[-1][1:] != now:
            look.append([g, *now])
    if not effect.flags & 1:
        return {"look": look}
    if look[-1][0] >= len(at) // 2:
        raise Unlike("its loop changes from round to round")
    pl, tail, end = ppp.Player(effect, element=pax.element(i)), [], tail_at or len(at) // 4 * 2
    for _ in range(end):
        pl.frame()
    pl.loop_end()
    while len(tail) < 300 and pl.frame() is not None and pl.frame() is not None:    # (frames end, end + 1: the first still has the loop's look)
        c = next((c for g, _p, c in reversed(pl.blades) if g == pl.calls), None)
        if c is None or not c[3]:
            break
        tail.append([*map(byte, c[:3]), strength(c)])
    return {"look": look, "tail": tail}


def boss_ribbons(src, kh2, boss, d, tex_name, log, hand=None):
    """{element id: row} of a boss's Keyblade ribbons (PAX flag 0x10000, pppRyjDrawShipolyBone): what core/bossribbon.lua needs to draw
    them from his live bones. The look is the recording's (its shape is one point with alpha 0: the recorder has no bones):
      tex, blend, color   its first drawn frame; segs = vertices / 6 of it
      tail                the colours after loop_end, one for each step (2 GFR); with their strength when they are the program's (ribbon_program)
      look                its colour and strength at each change (ribbon_program)
      samples             PPP command 200's key byte +0xE
      a, b                the inner / outer point in its bone's own axes, KH cm (EXE): x = k x L, k = the PAX row's +0x44 /
                          +0x48, bones +0x40 / +0x42, L = that joint's +0x1C in the .mdlx; + the row's off (a) / rot (b) when +0x4C is set
      on                  when it is there: each of several one after the other in one element (ribbon_program), or a mob's that is
                          shorter than its effect (ribbon_times)
    hand = "light" / "dark": that Keyblade's own file instead (D-BOSS-55)"""
    from . import kbtrail, ppp
    file, els, tails = (boss_file(boss, hand), *boss_own(d, hand))
    aus, mdlx = in_extract(kh2, file + ".a.us"), in_extract(kh2, file + ".mdlx")
    if aus is None or mdlx is None:
        if els:
            log("WARNING fx: %s: no ribbons: no %s.a.us / .mdlx in the KH2 extract" % (boss, file))
        return {}
    pax, out = ppp.Pax(aus), {}
    for i, n in els.items():
        if i not in pax.elements or not struct.unpack_from("<I", pax.element(i), 0x10)[0] & RIBBON_FLAG:
            continue
        keys = next((c.keys for g in pax.effect(i).programs for c in g.commands if c.id == PPP_SHIPOLY_BONE), None)
        at = ribbon_batches(src.frames(n))
        look = next((b for b in at if b), None)
        draws = boss_batches(look[0]) if look else None
        if not keys or not draws:
            log("WARNING fx: %s: no ribbon %d: %s" % (boss, i, "no drawn frame in the recording" if keys else "no PPP command 200 in it"))
            continue
        own, several = {}, sum(any(c.id == PPP_SHIPOLY_BONE for c in g.commands) for g in pax.effect(i).programs) > 1
        try:
            own = ribbon_program(pax, i, at, int(tails[i].partition("~")[2]) if i in tails else 0) or {}
        except Unlike as e:
            if several:
                log("WARNING fx: %s: no ribbon %d: its pieces are not where the recording draws them" % (boss, i))
                continue
            log("WARNING fx: %s: ribbon %d keeps its first colour: %s" % (boss, i, e))
        (b, vs), tail = look, []
        rgb = lambda v: list(rgba(v)[:3])   # noqa: E731
        if i in tails:
            last = rgb(vs[0])
            for f in src.frames(tails[i])[int(tails[i].partition("~")[2]):]:
                if f and f[0][1] and rgb(f[0][1][0]) != last:
                    last = rgb(f[0][1][0])
                    tail.append(last)
        head = pax.element(i)
        off, rot = struct.unpack_from("<3f", head, 0x1C), struct.unpack_from("<3f", head, 0x28)
        ba, bb, k0, k1, moved = struct.unpack_from("<HHffI", head, 0x40)
        ends = []
        for bone, k, add in ((ba, k0, off), (bb, k1, rot)):
            x, y, z = add if moved else (0.0, 0.0, 0.0)
            ends.append({"bone": bone, "x": round(k * kbtrail.joint_len(mdlx, bone) + x, 4), "y": round(y, 4), "z": round(z, 4)})
        out[i] = {"tex": tex_name(b[0], bool(b[12]), bool(b[13])) if b[0] < 0xFFFE else None, "blend": draws[-1][1], "color": rgb(vs[0]), "half": True, "tail": tail,
                  "samples": keys[0][1][SHIPOLY_SAMPLES], "segs": len(vs) // 6, "a": ends[0], "b": ends[1]}
        if own.get("tail") and tail and [t[:3] for t in own["tail"]] != tail:
            log("WARNING fx: %s: ribbon %d keeps its recorded end: its program's is another" % (boss, i))
            del own["tail"]
        out[i].update(own)
        if "on" not in own and roster.is_mob(boss) and ribbon_times(at):
            out[i]["on"] = ribbon_times(at)
    return out


def two_rounds(frames, want):
    """a boss loop's frames, `want` = BOSS_ROUNDS of its rounds. The client goes round in the last round it gets (core/bossfxplay.lua
    loop_frame), and the recorder stops at 600 frames: where they are fewer, the recorded part of the second round goes round, so that
    nothing of the first (B_EX390 21: its dark disc, to GFR 378) comes back"""
    steady = frames[want // BOSS_ROUNDS:]
    return frames + [steady[k % len(steady)] for k in range(want - len(frames))] if steady else frames


def turns_in(name):
    """turn_of() looks at this recorded element (TURNS)"""
    pre, _, i = name.partition(".")
    return pre in TURNS and (TURNS[pre] is None or int(i) in TURNS[pre])


def turn_of(frames, total):
    """D-BOSS-520: how many frames a kept loop (boss_caps) goes round in, where that fits clearly better than its `total`; None = its total.
    KH2 starts each program of a loop anew when that program is over, so what is seen comes again after other times than the element's total
    (Xaldin's lances: 200, total 180), and parts of it turn on and never come again just so. Compared: the last LOOK kept frames with those one round before: how far
    the light lies from where it was, cm, and 60 x how much of it has changed (ours); other corners than before count ALIEN"""
    import numpy as np
    n = len(frames)
    if total < LOOK or n < 2 * total:
        return None

    def look(fr):
        v = np.array([q[:6] + q[10:14] for _b, vs in fr for q in vs], float).reshape(-1, 10)
        return [(b[0], b[3:7], len(vs)) for b, vs in fr if vs], v[:, :3] + v[:, 3:6], v[:, 9] * v[:, 6:9].max(1, initial=0) / 65535

    def seam(a, b):
        if a[0] != b[0]:
            return ALIEN
        both = max(a[2].sum(), b[2].sum(), 1.0)
        return ((np.minimum(a[2], b[2]) * np.linalg.norm(a[1] - b[1], axis=1)).sum() + 60 * np.abs(a[2] - b[2]).sum()) / both

    seen = [look(f) for f in frames]
    off = lambda p: sum(seam(seen[n - 1 - k], seen[n - 1 - k - p]) for k in range(LOOK)) / LOOK   # noqa: E731
    now = off(total)
    best, p = min(((off(p), p) for p in range(total, n - LOOK - 20)), default=(now, total))
    return p if now > 1 and best < min(0.6 * now, ALIEN / 2) else None   # (ALIEN / 2: mostly other pieces are no fit)


def boss_screen(kh2, boss, d, packed, hand=None):
    """[element id] of his that only bend the picture behind them (PPP command pppKeShpDtt), which neither build draws (D-FX-12):
    recorded, nothing in them, and not lost"""
    from . import ppp
    aus = in_extract(kh2, boss_file(boss, hand) + ".a.us")
    pax = ppp.Pax(aus) if aus is not None else None
    return [i for i, n in boss_own(d, hand)[0].items() if pax and n not in packed and i in pax.elements and PPP_SCREEN in pax.effect(i).uses]


def boss_layers(kh2, boss, d, hand=None):
    """{element id: n} of his that ask for a layer (PPP_FLAGS). EXE: odd n = behind all others, 1 the
    farthest (his clouds 37), then 3 (the white sky 36 / 43); even n = in front of all, 2 the nearest; the rest far to near"""
    from . import ppp
    aus, out = in_extract(kh2, boss_file(boss, hand) + ".a.us"), {}
    pax = ppp.Pax(aus) if aus is not None else None
    for i in boss_own(d, hand)[0] if pax else ():
        if i in pax.elements:
            n = next((c.keys[0][1][6] for g in pax.effect(i).programs for c in g.commands if c.id == PPP_FLAGS), 0)
            if n:
                out[i] = n
    return out


BG_SPARKS = ("xaldin", "xigbar")   # D-BOSS-567: whose shots show where they meet the map (the other two new ones' files have no such keys; Roxas and Sephiroth have them and are out: as they were)


def boss_hits(kh2, boss, d, low=1, hand=None):
    """{atkp EffectOnHit n: element id} of what his hits show (EXE: the first PAX row whose 64-bit key
    +8 has bit (n - 1) of its high word and `low`: 1 = he is hurt, 4 = he takes no hurt (EXE);
    0x400 = what burns on the struck player's own body, bound to it, an earlier one let go; 0x800 = the same for anybody else, not exported: a boss here
    hits only players (Axel: 51); EXE).
    0x100, 2 = a shot met the map: a floor, anything else (EXE).
    0x10 = two attacks met and this one's owner has it (EXE; the Large Body's belly: 11).
    hand: of what that Keyblade of his hits (its own file: attack_set_obj_pax)"""
    from . import ppp
    aus, out = in_extract(kh2, boss_file(boss, hand) + ".a.us"), {}
    pax = ppp.Pax(aus) if aus is not None else None
    for i in pax.elements if pax else ():   # (the file's order)
        lo, hi = struct.unpack_from("<2I", pax.element(i), 8)
        for n in range(1, 33) if lo & low else ():
            if hi >> (n - 1) & 1:
                out.setdefault(n, i)
    return out


def boss_index(d, table, packed, effects, turn=None):
    """gen/fxdrive.lua boss.<name> over the packed names; effects = the recording's ({name: (.., its frames, ..)}); turn = {name: turn_of()}"""
    kept = lambda t: {i: n for i, n in t.items() if n in packed}   # noqa: E731
    out = {"pack": d["pack"], "el": kept(d["el"]), "tail": kept(d["tail"]), "kb": {k: kept(t) for k, t in d["kb"].items()}}
    born = kept(d.get("born", {}))
    if born:
        out["born"] = {i: [n, effects[n][1]] for i, n in born.items()}
    round_ = lambda el: {i: turn[n] for i, n in el.items() if n in (turn or {})}   # noqa: E731
    if round_(out["el"]):
        out["turn"] = round_(out["el"])
    tails = {k: kept(t) for k, t in d["kbtail"].items() if kept(t)}
    if tails:
        out["kbtail"] = tails
    started = lambda t: {int(s): rows for s, m in (t.get("captures") or {}).items() for rows in [[[r[1], r[2][0]] for r in m.get("ft", []) if r[0] == TRIG_EFFECT]] if rows}   # noqa: E731
    caps = started(table)
    if caps:
        out["cap"] = caps
    for k, t in d["kin"].items():
        r = {"el": kept(t["el"]), "tail": kept(t["tail"]), "turn": round_(kept(t["el"])), "cap": started((table.get("kin") or {}).get(k) or {})}
        out.setdefault("kin", {})[k] = {n: v for n, v in r.items() if v}
    return out


def kb_names(effects):
    """{set: [recorded names of KB_IDS]} of the Keyblades the recording holds"""
    out = {st: ["%s.%d" % (pre, i) for i in KB_IDS if "%s.%d" % (pre, i) in effects] for st, pre in KB.items()}
    return {st: v for st, v in out.items() if v}


KB_FAR = 1e6     # KH cm (10 km): a corner further out, or without a number, has no place
KB_PAGES = 16    # a picture that slid further than so many pages


def kb_frames(frames):
    """raw PHF2 frames of a Keyblade's element without what the packs cannot hold: triangles that are nowhere (the size of a model in Fatal
    Crest's finisher runs over), and whole pages of a picture that is repeated and slid far (Gull Wing's appearing: 512 pages; it looks the
    same there, and the packs have one step size for a whole element)"""
    out = []
    for fr in frames:
        bs = []
        for b, vs in fr:
            keep = []
            for k in range(0, len(vs) // 3 * 3, 3):
                if all(abs(c) <= KB_FAR for v in vs[k:k + 3] for c in v[:8]):
                    keep += vs[k:k + 3]
            off = [0, 0]
            for i in (0, 1):
                c = [v[6 + i] for v in keep]
                if not b[12 + i] and c and max(map(abs, c)) > KB_PAGES:
                    off[i] = math.floor(min(c))
            bs.append((b, [v[:6] + (v[6] - off[0], v[7] - off[1]) + v[8:] for v in keep] if any(off) else keep))
        out.append(bs)
    return out


def kb_index(src, kh2, names, packed, tex_name, log):
    """gen/fxdrive.lua `kb` over the packed names"""
    out = {}
    for st, ns in names.items():
        row = {"el": {int(n.rpartition(".")[2]): n for n in ns if n in packed}}
        n = "%s.%d" % (KB[st], KB_TRAIL)
        if n in src.effects:
            raw = in_extract(kh2, "obj/W_EX010_%s.a.us" % st.upper())
            clamps = next(iter(sorted(c for _i, c in src.clamps(n, 2))), (False, False))
            t = kiseki_table(src, n, lambda i, c=clamps: tex_name(i, *c), kiseki_pax(raw) if raw else None, log)
            if t is not None:
                row["trail"] = kiseki_program(t, src, n, raw, log) if raw else t
        out[st] = row
    return out


def round_off(src, kh2, rows, cap, log):
    """the lasting lights that can be closed to a round without a seam (gmod/fxround.py): src and cap (frames kept) get it -> ({element: frames of a round}, {element:
    its pushes}). One that cannot be made stays as it is, the client's own way round in it (core/fxbind.lua turn), a WARNING"""
    from . import face, fxround, ppp
    turns, push = {}, {}
    for n, frames in fxround.ROUND.items():
        if n not in cap:
            continue
        try:                      # (whatever it is: only this light has its seam then)
            rel = (rows.get(n) or {}).get("file") or "obj/%s.a.us" % face.MODELS[n.partition(".")[0]]
            raw = in_extract(kh2, rel)
            if raw is None:
                raise ValueError("no %s in the KH2 extract" % rel)
            cap[n], push[n] = fxround.take(src, n, ppp.Pax(raw), int(n.rpartition(".")[2]), frames)
            turns[n] = frames
        except Exception as e:    # noqa: BLE001
            log("WARNING fx: %s: its light does not go round without a seam (%s: %s)" % (n, type(e).__name__, e))
    if turns:
        log("fx: rounds without a seam: %s" % ", ".join("%s %d of %d frames" % (n, k, cap[n]) for n, k in turns.items()))
    return turns, push


def build_drive(src, bake, out, base_clamps, log, kh2=None):
    """the Drive form packs + the gen/fxdrive.lua index. base_clamps = {texture index: (clamp s, clamp t)} the Keyblade elements
    already decided (their VTFs stay as they were); a drive batch using one with other clamps gets its own VTF fx<N>_<s><t>.
    Returns (index table or None, {VTF name: (texture index, clamps set)} of the textures the packs use)"""
    loops = json_loops(bake)
    sets = drive_names(src.effects)
    forms = {f: form_names(src.effects, f) for f in FORM_PREFIXES}
    mnames = magic_names(src.effects)
    bosses = boss_sets(src.effects)
    btables = {b: boss_json(bake, b) for b in bosses}
    play_ours(src, kh2, bosses, log)
    play_ended(src, kh2, bosses, log)
    rows = json_rows(bake)
    rows.update({t: rows[n] for d in bosses.values() for i, t in d.get("born", {}).items() for n in [d["el"][i]] if n in rows})
    if json_source(bake) != DISC_PLAYER:   # (a disc build's are whole already: gmod/ppprec.py record)
        play_whole(src, kh2, json_rows(bake), log)
    ground, air = ability_names(src.effects, GROUND_SETS), ability_names(src.effects, AIR_SETS)
    hits = {n: "sora.%d" % i for n, i in BODY_HIT.items() if "sora.%d" % i in src.effects}
    kbs = kb_names(src.effects)
    if not any(sets.values()) and not any(forms.values()) and not ground and not air and not hits:
        log("fx: no Drive form effects in the recording (sora.1.., %s) and no ability effects (sora.14, .30-.56): none drawn" % " / ".join(FORM_PREFIXES))
        if not mnames and not bosses and not kbs:
            return None, {}
    if not mnames:
        log("fx: no spell effects in the recording (fire_1.. / blizzard / thunder / cure): magic draws none")
    recipe = read_recipe(bake, log)
    packs = {}
    if any(sets.values()):
        packs["drive"] = sorted({n for v in sets.values() for n in v}, key=lambda n: int(n.split(".")[1]))
    for f in FORM_PREFIXES:
        if forms[f]:
            packs[f] = forms[f]
    for pk, moves, ids in (("ground", ground, GROUND_HITS), ("air", air, AIR_HITS)):
        names = [n for k in sorted(moves) for n in moves[k]] + ["sora.%d" % i for i in ids if "sora.%d" % i in src.effects]
        if names:
            packs[pk] = names
    if mnames:
        packs["magic"] = [n for sp in MAGIC_SPELLS for lv in (1, 2, 3) for n in mnames.get(sp, {}).get(lv, [])]
    caps, totals, rounds = {}, {}, {}
    for b, d in bosses.items():
        packs[d["pack"]] = boss_names(d)
        caps.update(boss_caps(btables[b], d))
        totals.update(boss_caps(btables[b], d, True))
    bpacks = {d["pack"] for d in bosses.values()}
    whole = {d["pack"] for b, d in bosses.items() if b in WHOLE}
    packs.update({KB_PACK + st: names for st, names in kbs.items()})
    coming = [b for b in bosses if str(scenes.FX) in (btables[b].get("fx") or {}).get("el", {})]
    from . import scenefx
    cube_push = scenefx.add(src, kh2, log) if coming and kh2 else None   # (played by us in both builds, one for all of them)
    if cube_push is not None:
        packs[scenes.FX_PACK] = [scenes.FX_NAME]
        loops[scenes.FX_NAME] = 0
        bpacks.add(scenes.FX_PACK)
        whole.add(scenes.FX_PACK)
    cap = {n: (caps.get(n) or magic_life(n) or FORM_FRAME_CAP) if loops.get(n, 1) else 0 for names in packs.values() for n in names}
    if kh2 and json_source(bake) != DISC_PLAYER:   # (a disc build's frames are our player's already)
        from . import fxtrail
        fxtrail.repair(src, kh2, rows, list(cap), log=log)
    turns, turn_push = round_off(src, kh2, rows, cap, log) if kh2 else ({}, {})
    dclamps = {}   # (one element's vertices in memory at a time: a boss's take 10 GB as Python numbers)
    for n in cap:
        for i, c in src.clamps(n, cap[n]):
            dclamps.setdefault(i, set()).add(c)
    for st in kbs:
        n = "%s.%d" % (KB[st], KB_TRAIL)
        for i, c in src.clamps(n, 2) if n in src.effects else ():
            dclamps.setdefault(i, set()).add(c)
    used = {}

    def tex_name(i, cs, ct):
        """fx<N> when texture N has one use: the Keyblade elements' with these clamps, or (not theirs) the same clamps in every pack
        batch; else fx<N>_<s><t>, its own VTF with this batch's clamps (the Keyblade VTFs stay as they were; formfx2: a pack
        texture used wrapped and clamped gets both, a wrapped batch's u / v run to about 2: DATA recording)"""
        if base_clamps[i] != (cs, ct) if i in base_clamps else len(dclamps.get(i, ())) > 1:
            nm, cl = "fx%d_%d%d" % (i, cs, ct), {(cs, ct)}
        else:
            nm, cl = "fx%d" % i, dclamps.get(i, set()) if i not in base_clamps else {base_clamps[i]}
        used[nm] = (i, cl)
        return nm

    def whole_name(i, cs, ct):
        nm = "fx%d_%d%dw" % (i, cs, ct)
        used[nm] = (i, {(cs, ct)})
        return nm

    d = os.path.join(out, "data_static", "kh2sora", "fx")
    os.makedirs(d, exist_ok=True)
    index = {k: v for k, v in sets.items()}
    for k, v in (("ground", ground), ("air", air), ("bodyhit", hits)):
        if v:
            index[k] = v
    index["packs"] = {}
    index["pack_of"] = {}
    err = {"err_pos": 0.0, "err_off": 0.0, "err_uv": 0.0}
    total = 0
    push = fxpush.pushes(kh2, rows, {n: min(src.effects[n][1], cap[n] or 1 << 30) for n in cap}, log=log) if kh2 else {}
    push.update(turn_push)
    if cube_push:
        push[scenes.FX_NAME] = cube_push
    for pk, names in packs.items():
        payloads, nv = [], 0
        for n in names:
            frames, bound, bone, rec = drive_frames(src, n, cap[n])
            frames = near(frames, push.get(n), bound, n, log)
            if n in caps and loops.get(n):
                frames = two_rounds(frames, caps[n])
                turn = turn_of(frames, totals.get(n, 0)) if turns_in(n) else None
                if turn:
                    rounds[n] = turn
            if pk.startswith(KB_PACK):
                frames = kb_frames(frames)
            packed = (boss_frames if pk in bpacks else pack_frames)(frames, bound, whole_name if pk in whole else tex_name, n, log)
            p, st = fxpack.encode_element(packed, bound, bone, bool(loops.get(n)), rec, None, up=own_up(frames, bound), half=True)
            if (pk == "magic" or pk in bpacks) and not st["verts"]:
                log("fx: %s %s draws nothing (every triangle alpha 0 / additive black): left out" % (pk, n))
                continue
            payloads.append((n, p))
            nv += st["verts"]
            for k in err:
                err[k] = max(err[k], st[k])
            index["pack_of"][n] = pk
        size = fxpack.write_pack(pack_path(out, pk), payloads)
        total += size
        index["packs"][pk] = {"file": "data_static/kh2sora/fx/%s.dat" % pk, "elements": len(payloads), "bytes": size}
        log("fxpack: %s %d elements, %d vertices, %d bytes -> %s" % (pk, len(payloads), nv, size, pack_path(out, pk)))
    log("fxpack: %d bytes in all; max err pos %.4f cm, off %.4f cm, uv %.6f" % (total, err["err_pos"], err["err_off"], err["err_uv"]))
    if recipe is not None:
        tr = recipe_triggers(recipe, SORA_ACTOR_ID, set(index["pack_of"]), log, set(ELEMENTS.values()) & set(src.effects))
        if tr:
            index["triggers"] = tr
    fdesc = {}
    for f in FORM_PREFIXES:
        el = forms[f]
        if not el:
            continue
        fd = {"elements": list(el), "entry": ["%s.%d" % (f, i) for i in FORM_ENTRY if "%s.%d" % (f, i) in el]}
        ar = "%s.%d" % (f, FORM_AERIALREC[f])
        if ar in el:
            fd["aerialrec"] = ar
        for k, ids in (("hit", FORM_HIT.get(f)), ("code", FORM_CODE.get(f))):
            got = {}
            for n, i in (ids or {}).items():
                names = ["%s.%d" % (f, j) for j in (i if isinstance(i, list) else [i]) if "%s.%d" % (f, j) in el]
                if names:
                    got[n] = names if isinstance(i, list) else names[0]
            if got:
                fd[k] = got
        if recipe is not None:
            tr = recipe_triggers(recipe, FORM_ACTORS[f], set(el), log)
            if tr is not None:
                fd["triggers"] = tr
        its = {n: k for n, k in turns.items() if n in el}
        if its:
            fd["round"] = its
        fdesc[f] = fd
    if fdesc:
        index["forms"] = fdesc
    if mnames:
        packed = {n for n, pk in index["pack_of"].items() if pk == "magic"}
        index["magic"] = magic_index(mnames, packed)
        index["magic_motions"] = {sp: sorted(MAGIC_MOTIONS[sp]) for sp in MAGIC_SPELLS}
        log("kh2sora: FX magic %s, %d bytes" % (" ".join("%s:%d" % (sp, sum(len(t["elements"]) + len(set(t.get("glow", {}).values()))
                                                                          for t in index["magic"].get(sp, {}).values()))
                                                         for sp in MAGIC_SPELLS), index["packs"]["magic"]["bytes"]))
    if bosses:
        index["boss"] = {b: boss_index(d, btables[b], index["pack_of"], src.effects, rounds) for b, d in bosses.items()}
        for b, d in bosses.items():
            pic = whole_name if b in WHOLE else tex_name
            ribbons = boss_ribbons(src, kh2, b, d, pic, log)
            hands = lambda f: {h: t for h in d["kb"] for t in [f(h)] if t}   # noqa: E731
            screen = boss_screen(kh2, b, d, index["pack_of"])
            for k, v in (("ribbon", ribbons), ("screen", screen), ("layer", boss_layers(kh2, b, d)),
                         ("hit", boss_hits(kh2, b, d)), ("hit_off", boss_hits(kh2, b, d, 4)), ("hit_body", boss_hits(kh2, b, d, 0x400)),
                         ("hit_guard", boss_hits(kh2, b, d, 0x10)),
                         *((n, boss_hits(kh2, b, d, low)) for n, low in (("hit_floor", 0x100), ("hit_wall", 2)) if b in BG_SPARKS),
                         ("kbribbon", hands(lambda h: boss_ribbons(src, kh2, b, d, pic, log, h))),
                         ("kbhit", hands(lambda h: boss_hits(kh2, b, d, 1, h)))):
                if v:
                    index["boss"][b][k] = v
            for h in d["kin"]:   # the same of what his script makes, from its own file
                for k, v in (("ribbon", boss_ribbons(src, kh2, b, d, pic, log, h)), ("screen", boss_screen(kh2, b, d, index["pack_of"], h)), ("layer", boss_layers(kh2, b, d, h)),
                             *((n, boss_hits(kh2, b, d, low, h)) for n, low in (("hit", 1), ("hit_off", 4), ("hit_body", 0x400), ("hit_guard", 0x10)))):
                    if v:
                        index["boss"][b]["kin"][h][k] = v
        for b in coming if scenes.FX_NAME in index["pack_of"] else ():
            index["boss"][b]["el"][scenes.FX] = scenes.FX_NAME
        for pk in sorted(bpacks):
            log("kh2sora: FX pack %s elements=%d bytes=%d" % (pk, index["packs"][pk]["elements"], index["packs"][pk]["bytes"]))
    if kbs:
        index["kb"] = kb_index(src, kh2, kbs, index["pack_of"], tex_name, log)
        log("kh2sora: FX keyblades=%d elements=%d bytes=%d" % (len(kbs), sum(len(r["el"]) for r in index["kb"].values()),
                                                                 sum(index["packs"][KB_PACK + st]["bytes"] for st in kbs)))
    index["frameHz"] = FRAME_HZ
    return index, used


def build(bake, out, work, kh2=None, vtfs=False, log=print):
    """<bake>/fx/kh2_fx.bin -> <out>/lua/kh2sora/gen/fx.lua, <work>/materialsrc/kh2sora/fx/fx<N>.tga|txt and, with `vtfs`,
    <out>/materials/kh2sora/fx/fx<N>.vtf (plainvtf.py). `kh2` = the KH2 extract (<bake>.work/kh2), for
    W_EX010.a.us. Drive form effects (formfx): <out>/data_static/kh2sora/fx/<pack>.dat + <out>/lua/kh2sora/gen/fxdrive.lua.
    Returns "ok", or "no fx" (nothing written, an earlier fx.lua / VTFs removed) when there is no usable recording.
    Effects are optional: this never raises for a missing / unreadable recording"""
    clear_output(out)
    path = os.path.join(bake, "fx", SRC_NAME)
    if not os.path.isfile(path):
        log(f"kh2sora build: fx: no {path}: no Keyblade effects (Setup records them from the KH2 PC install)")
        return "no fx"
    try:
        src = Phf2(path)
    except (ValueError, struct.error, zlib.error, OSError) as e:
        log(f"WARNING kh2sora build: fx: cannot read {path} ({e}): no Keyblade effects")
        return "no fx"
    present = {k: n for k, n in ELEMENTS.items() if n in src.effects}
    for k, n in ELEMENTS.items():
        if k not in present:
            log(f"fx: {k} ({n}) is not in the recording: left out")
    if not present:
        log("WARNING kh2sora build: fx: the recording holds none of the Keyblade elements: no Keyblade effects")
        return "no fx"
    pax, kraw = None, None
    pfile = kh2_effect_file(kh2) if kh2 else None
    if pfile:
        with open(pfile, "rb") as f:
            kraw = f.read()
        pax = kiseki_pax(kraw)
        if pax is None:
            log(f"WARNING fx: {pfile}: element 10's command table is not as read (fx-research-B 1.2): kiseki gets no samples / keys")
    else:
        log("fx: no W_EX010.a.us in the KH2 extract: kiseki gets no samples / keys (only what the recording shows)")
    used = set()

    def tex_name(i):
        used.add(i)
        return f"fx{i}"

    elements, all_frames = {}, []
    push = fxpush.pushes(kh2, json_rows(bake), {n: src.effects[n][1] for n in present.values()}, log=log) if kh2 else {}
    for k, n in present.items():
        if k == KISEKI:
            t = kiseki_table(src, n, tex_name, pax, log)
            if t is not None:
                elements[k] = kiseki_program(t, src, n, kraw, log) if kraw else t
                all_frames.append(src.frames(n, 2))
            continue
        _off, _nf, _bone, pf = src.effects[n]
        frames = src.frames(n)
        all_frames.append(frames)
        elements[k] = element_table(near(frames, push.get(n), bool(pf & 1) and not pf & 4, n, log), bool(pf & 1) and not pf & 4, tex_name)
        if pf & 1 and not pf & 4:
            elements[k]["bound"] = True
    if not elements:
        return "no fx"
    from . import prizefx
    for n, (k, more, runs) in prizefx.add(src, kh2, log).items() if kh2 else ():
        _off, _nf, _bone, pf = src.effects[n]
        frames, bound = src.frames(n), bool(pf & 1) and not pf & 4
        all_frames.append(frames)
        elements[k] = dict(element_table(near(frames, runs, bound, n, log), bound, tex_name), **more)
        if bound:
            elements[k]["bound"] = True
    # textures of the kept batches only (tex_name ran for every written batch)
    clamps = clamp_flags(all_frames)
    for i in used:
        clamps.setdefault(i, set())
    base_clamps = {i: (any(c[0] for c in clamps[i]), any(c[1] for c in clamps[i])) for i in used}
    index, dtex = build_drive(src, bake, out, base_clamps, log, kh2)
    extra = {nm: v for nm, v in dtex.items() if not (nm == "fx%d" % v[0] and v[0] in used)}
    txts = write_textures(src, used, clamps, work, log, extra)
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    os.makedirs(gen, exist_ok=True)
    combatdata.write_lua({"frameHz": FRAME_HZ, "elements": elements}, os.path.join(gen, "fx.lua"),
                         "KH2 Keyblade effects (fxrec recording): elements[name].frames[i].batches[j] {tex, blend, flags, verts "
                         "x,y,z,ox,oy,u,v,r,g,b,a ...} KH cm, Sora frame; kiseki {tex, blend, color, samples, segs, keys}; "
                         "frameHz 60. DATA kh2_fx.bin + W_EX010.a.us; builder/gmod/fxdata.py")
    nv = sum(len(b["verts"].split(",")) // 11 for e in elements.values() for f in e.get("frames", ()) for b in f["batches"])
    log("fx: %d elements (%s), %d vertices, %d textures -> %s" % (len(elements), " ".join(sorted(elements)), nv, len(used), os.path.join(gen, "fx.lua")))
    if index is not None:
        combatdata.write_lua(index, os.path.join(gen, "fxdrive.lua"),
                             "KH2 Drive form effects index (formfx): the elements are in data_static packs (core/fxpack.lua reads them). "
                             "DATA kh2_fx.bin + sounds_recipe.json; builder/gmod/fxdata.py")
        log("kh2sora: FX drive change=%d revert=%d quickrun=%d packs=%s" % (
            len(index["change"]), len(index["revert"]), len(index["quickrun"]),
            ",".join("%s:%d" % (k, v["elements"]) for k, v in sorted(index["packs"].items()))))
        from . import fxsmear
        fxsmear.build(out, kh2, log)
    if vtfs and txts:
        outdir = os.path.join(out, "materials", "kh2sora", "fx")
        os.makedirs(outdir, exist_ok=True)
        for t in txts:
            plainvtf.make(t, outdir)
    return "ok"
