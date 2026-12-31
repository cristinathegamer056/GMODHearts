"""The bosses the builder knows, one row each: what is a boss's own (his files, sheets, weapons, effects). The code is the same for all of them:
builder/boss/bossbake.py (tables), sorabuild/steps/bakes.py (body), sorabuild/steps/fxrec.py (recorded effects), builder/gmod/* (the convert).
A new boss = a row here, his files in kh2_bosses.json (pickboss.py MORE) + sorabuild/kit/kh2_files_ps2.json, his sound bank in mine_sounds.py SE_BANK and his name in
tools/Build-KH2.ps1 $Bosses.
Heartless and Nobodies (builder/boss/mobs.py) are rows of BOSSES too, behind the bosses: every tool makes them the same way. names() = the bosses alone, MOBS = the others.

  python -I builder/boss/roster.py --files|--extras <name>     his files in <Out>\\out\\boss\\<name>, one a line (tools/Build-KH2.ps1)

  obj, pkg    his object obj/<obj>.mdlx / .mset / .a.us and the package of the PC game that holds it (the PS2 list puts it there too)
  set2, hook  his second motion set: its own file, and the entry of <obj>.mset with the same motions, which his script hooks. None, None = one set
  hands       {hand: object} weapons that are objects of their own, with motions and effects of their own; {} = they are parts of his body
  ally_ids    {hand: object id} the numbers his script makes them with when they fight for Sora (D-BOSS-55)
  sheets      {mode: 00battle enmp row}
  voice       voice/us/battle/<voice>.win32.scd
  mission     his mission: the cameras of the start scene and of the scene when he is beaten
  fx          the recording prefix of his effect file <obj>.a.us, and the name of his pack; fx_hands {hand: prefix} of his weapons' files
  keep        the elements of <obj>.a.us that are recorded; loops = those of them that loop: an end of each is recorded too
  tail_late   {element: GFR} loops let go later than at paxlife.LOOP_END_AT (60)
  blade       {capture slot: inner entry of the Keyblade's own motion}: his script puts Sora into <obj>.mset's nested entries; each holds Sora's half
              and the blade's. {} = the blade stays in Sora's hand
  start       the event of his start scene (its name's stem) | None
  capture_roots  the capture slots in which Sora's own way matters (gen captures[slot].root)
  played      elements whose frames our own player (gmod/ppp.py) makes in a PC build too, on the recording's pictures (gmod/ppprec.py own): trails whose
              ages the recorder loses, so that they would stick to him (D-BOSS-106). Only for those gmod/fxtrail.py's rule does not take: it finds by
              itself every trail that is equal to its recording but for lost ages (0); here: ages guessed wrong, places a little off
  whole       elements with a ribbon of the kind the recorder cannot place (PPP 241, key byte 9 = 2; ppp.LEFT_OUT): a recording has scraps of it or
              nothing. Our player draws them in both builds (gmod/ppprec.py whole)
  atkp        attack rows his script names where no scan sees it: the number goes through another thread's memory
  keyhalf     {capture slot: inner entry of the Keyblade's own motion} like `blade`, for a Keyblade that stays in Sora's hand: its trail, its guard (a
              window of a type 2 row: what meets it sparks) and its swing sounds (gen captures[slot].key)
  blade_se    the cues of the Keyblade's own sound bank that the rows of a blade Sora throws in his captures name (atkp sound 500000 + n)
  mset        his motion file obj/<mset>.mset where its name is not the object's (DATA 00objentry: the Data version of a character moves by the first one's); () = it is
  kin         {name: object} things his script makes that have a script, motions and captures of their own (Saix's claymore): <name>.json "kin". KIN: their numbers
  ended       loops his script ends in the breath it starts them (effect_loop_end right after the start): each program runs once from its begin, which
              the loop end after 60 frames does not show. Recorded a second time so, "<element>~0" (gmod/fxdata.py play_ended, D-BOSS-507)
  lit         parts that KH2 draws twice as light as their picture (D-BOSS-477)
  switched    the parts of his body that are shown and hidden by their number (gmod/skrg.py Group.part; 0 = all that has none): a bodygroup each in his models
              (gen scaleparts.parts). () = the model has none of them, also where the .mdlx has such numbers (Roxas, Axel, Sephiroth)
  ways        bones of his that his script asks for the way they point (obj_apply_bone_matrix): their place and x axis in every motion go with the gen (motions[slot].bones)
  holds       False = no half of Sora's lies in his own motions (Saix: they are in his claymore's), so none is asked for and none is missing
"""
import collections
import os
import sys

sys.path.insert(0, os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")))
from boss import mobs  # noqa: E402

Row = collections.namedtuple("Row", "obj pkg set2 hook hands ally_ids sheets voice mission fx fx_hands keep loops tail_late blade start capture_roots atkp blade_se played whole keyhalf mset kin switched holds ways lit ended", defaults=((), (), (), (), (), {}, (), {}, (), True, (), (), ()))
# of an object in a row's `kin`: its number and its motion file (DATA 00objentry); of its own effect file: the recording's prefix, what is recorded, the loops; its `switched`
# parts; the slots of Sora's halves in ITS motions in which he moves
Kin = collections.namedtuple("Kin", "id mset fx keep loops switched capture_roots", defaults=(None, (), (), (), ()))

HANDS_PKG = "kh2_sixth"   # the package of the PC game that holds the weapons' objects (DATA kh2pick probe: W_EX010_ROXAS_*)

# ---------------------------------------------------------------- Roxas: the elements of B_EX390.a.us (plan 5 Task 3, research 2026-12-22 sections 1.3 / 2)
_ROXAS_GEN = [1, 3, 4, 14, 15, 16] + list(range(19, 37)) + [39, 43] + list(range(53, 64)) + [67, 68, 70, 71] + list(range(77, 83)) + [84]
#   = roxas.json fx.ids: what his motions' frame trigger 1 (DATA B_EX390.mset) and his script's literal starts (DATA his BDX) name
_ROXAS_DEATH = [0]                        # the boss class's death burst (EXE)
_ROXAS_SCRIPT = list(range(1, 14)) + [17, 19, 20, 37, 38] + list(range(44, 53))   # ids his script computes (L1761 batches, DATA BDX)
_ROXAS_CAPTURE = [66, 69, 72, 73, 74, 75, 76]   # frame trigger 1 of his capture motions 252..256 (DATA roxas.json captures)
_ROXAS_HIT = [18, 40, 41, 42, 64, 65, 83]
#   what the struck one shows (EXE): the first element whose PAX key has bit (atkp EffectOnHit - 1) in
#   the high word and 1 in the low one (4: the struck one takes no hurt): 18 / 40 / 64 / 65 / 83 = EffectOnHit 1 to 5; 41 and 42 have the 4 and
#   another bit (DATA)

# ---------------------------------------------------------------- Data Axel: B_EX110_LV99.a.us (Data Axel plan Task 14)
_AXEL = [i for i in range(68) if i not in (55, 56)]   # DATA PAX: all 68 elements; 55 / 56 sit on two bones of Roxas' body, for his halves of the captures
#   12 is only heat haze (gmod/fxsmear.py), so it is not in his pack. What his hits show: 3, 5, 46, and on the struck body 6 (the player's) or
#   51 (any other's) (EXE)

BOSSES = {
    "roxas": Row(
        obj="B_EX390",                    # PUBLIC (OpenKH obj list): Roxas (FM); DATA ard/us/eh21.ard (the stained glass platform,
                                          # our notes D-BOSS-11) spawns him for Story (b_40) and Data (b_80)
        pkg="kh2_fifth",                  # DATA kh2pick probe of the Epic install
        set2="B_EX390_2", hook=161,       # DATA: B_EX390.mset entry 161 = set 2; the script's motion_hook(obj, 161) (EXE)
        hands={"light": "W_EX010_ROXAS_LIGHT", "dark": "W_EX010_ROXAS_DARK"},   # PUBLIC names (Oathkeeper / Oblivion)
        ally_ids={"light": 2386, "dark": 2387},   # his script L35769: sysobj_appear 2386 / 2387 (DATA 00objentry)
        sheets={"story": 213, "data": 242},   # DATA: btlobj_set_sheet 213 / 242 (spike dry run, unit arg 2 != 1 / == 1)
        voice="n_roxas",                  # DATA: his .a.us names it in a type-34 entry
        mission="msn/us/EH21_MS101.bar",  # DATA: Roxas' mission; its re_deadboss is the "-0a" one
        fx="bex390", fx_hands={"light": "rxkbl", "dark": "rxkbd"},
        keep=sorted(set(_ROXAS_HIT + _ROXAS_GEN + _ROXAS_DEATH + _ROXAS_SCRIPT + _ROXAS_CAPTURE)),
        loops=list(range(0, 18)) + [19, 20, 21, 37, 38, 39] + list(range(44, 53)) + [62, 63, 77, 78],   # DATA his PAX's DPD flags bit 0
        # Element 21 (motion 206's trigger at GFR 2): his script ends it itself (DATA his BDX L12729, effect_loop_end_kill on the handle its
        # trigger 16 kept) after 206 (up to 380 GFR) and 300 GFR more of motion 216, so at GFR 678 of its life; no motion change does (its flags
        # 0x83 lack 0x20, EXE). Let go before GFR 278 it plays its first round out, to GFR 387; from there on it always takes 109
        # GFR, and from 400 on it also looks as at 678 (our player, builder/gmod/ppp.py). Cut short (the act's end L17410 calls loop_end_kill
        # too) before 278, KH2's goes on to 387, ours ends after the same 109 (our notes plan 5 Task 3)
        tail_late={21: 400},
        blade={}, start="re_13"),            # DATA EH21_MS101.bar part "13a"
    # Data Axel. Only his Data fight (user 2026-12-23); the Story one is another object, B_EX110
    "axel": Row(
        obj="B_EX110_LV99",               # DATA 00objentry 0x9C4; ard/us/tt20.ard b_80 spawns him
        pkg="kh2_fifth",                  # DATA kh2pick probe of the Epic install
        set2=None, hook=None,             # DATA: one motion set; its nested entries 252 / 254 / 255 are Sora's halves of his reaction commands
        hands={}, ally_ids={},            # DATA: his chakrams are bones and meshes of his body
        sheets={"data": 245},             # DATA: btlobj_set_sheet 245
        voice="n_axel_re",                # DATA: his .a.us names it in a type-34 entry
        mission="msn/us/TT20_MS603_RE.bar",
        fx="bex110", fx_hands={},
        keep=_AXEL,
        loops=[0, 11, 12, 14] + list(range(39, 45)) + [48, 49, 50, 54],   # DATA his PAX's DPD flags bit 0
        tail_late={},
        blade={252: 7, 254: 7, 255: 7},   # DATA his .mset: entry 7 = "0011" of each inner file (12 bones, the Keyblade's)
        start="re_13",                    # DATA TT20_MS603_RE.bar part "3a"
        capture_roots=(252, 254, 255),   # all three move him: up in his leap, up the wall into Clear Light's ball, back from Axel (D-BOSS-101, 107)
        played=(23, 24, 25),              # DATA: flames that trail behind his hands and chakrams (PPP command 241)
        atkp=(1989,),                     # DATA his script L1543: the flat dive's trail of fire
        blade_se=(14,)),                  # DATA 00battle atkp 2033 / 2034 (Burst Frontier): 500014
    # Sephiroth. KH2 has him once: level 80, no Data fight. Its characters of a world are N_ (as Leon, Cloud); the engine goes by the type (3 = boss)
    "sephiroth": Row(
        obj="N_HB630",                    # DATA 00objentry 0x8B6; ard/us/hb01.ard b_60 spawns him
        pkg="kh2_sixth",                  # DATA the names in the PC packages' .hed files
        set2=None, hook=None,             # DATA: one motion set; its nested entries 252 to 254 are Sora's halves (Block, the blow stopped, held)
        hands={}, ally_ids={},            # DATA: his sword is a bone and a mesh of his body
        sheets={"story": 140},            # DATA: btlobj_set_sheet 140
        voice="sephiroth",                # DATA: his .a.us names it in a type-34 entry
        mission="msn/us/HB01_MS601.bar",
        fx="nhb630", fx_hands={},
        keep=list(range(64)),             # DATA PAX: all 64 elements
        whole=(44,),                      # DATA: three trails of light behind him in the Flash's dash (motion 204, GFR 44)
        loops=[0, 2] + list(range(23, 34)) + [35, 36, 50],   # DATA his PAX's DPD flags bit 0
        tail_late={},
        blade={},
        keyhalf={252: 7, 253: 7},         # DATA entry 7 = "0011": atkp 1719 (type 2, RefactSelf 2: the deflect that only sparks) all through both, 253: the
                                          # trail GFR 0 to 44 and six swings; 254 (he is struck) has none
        start="re_hb01_ms601",            # DATA HB01_MS601.bar, its first event
        capture_roots=(253,)),            # DATA: half a turn, GFR 40 to 60; the other two do not move him
    # Data Saix, Xaldin, Xigbar, Larxene (four members plan). Only their Data fights: the Story ones are other objects (B_EX160, B_EX130, B_EX140; Larxene's Absent
    # Silhouette is B_EX400 too, sheet 215). DATA their .mdlx, .mset, .a.us and missions, the numbers of their sheets out of their scripts (btlobj_set_sheet)
    "saix": Row(
        obj="B_EX160_LV99", mset="B_EX160",   # DATA 00objentry 2502
        pkg="kh2_fifth",
        set2="B_EX160_2", hook=161,       # DATA: entry 161 of his motions = set 2, what he does in his rage
        hands={}, ally_ids={},            # DATA: the claymore he holds is a bone and a mesh of his body
        kin={"claymore": "B_EX220_LV99"},   # the one he throws, or leaves for Sora to take: an object with a script of its own; Sora's halves of its commands are in ITS motions
        sheets={"data": 253},
        voice="n_berserker",
        mission="msn/us/EH15_MS104.bar",
        fx="bex160", fx_hands={},
        keep=list(range(26)),             # DATA PAX: all of them, here and below
        loops=[0] + list(range(9, 16)) + [19, 23, 24, 25],   # DATA his PAX's DPD flags bit 0
        tail_late={}, blade={}, start="re_13",
        switched=(1, 2, 3, 4, 5),         # DATA his script: 1 / 2 = his face, calm / in his rage, 3 = the claymore, 4 / 5 = its two looks
        holds=False),
    "xaldin": Row(
        obj="B_EX130_LV99", mset="B_EX130",   # DATA 00objentry 2507
        pkg="kh2_fifth",
        set2=None, hook=None,
        hands={}, ally_ids={},            # DATA: his six lances are bones and meshes of his body
        sheets={"data": 246},
        voice="n_dragoon",
        mission="msn/us/BB15_MS203_RE.bar",
        fx="bex130", fx_hands={},
        keep=list(range(143)),
        loops=list(range(8)) + [101] + list(range(123, 130)) + [138, 142],
        tail_late={},
        blade={252: 7, 253: 7, 254: 7, 255: 6},   # DATA his .mset: that entry = "0011" of each inner file. 253's hits with atkp parts 7 and 2
        start="re_13",
        switched=(1, 2, 3, 4, 5, 6, 7),   # DATA frame triggers 26 / 27 of 204, 214 to 219: 1 = his body, the others a lance each
        capture_roots=(252, 253)),        # DATA: 252 goes 400 up, 253 up 49 and down to 300 under its start, once round; 254 and 255 have no way (254 stands 200 up by its pose)
    "xigbar": Row(
        obj="B_EX140_LV99", mset="B_EX140",   # DATA 00objentry 2501
        pkg="kh2_fifth",
        set2=None, hook=None,
        hands={}, ally_ids={},            # DATA: his two guns are bones and meshes of his body
        sheets={"data": 252},
        voice="n_sniper",
        mission="msn/us/EH10_MS102.bar",
        fx="bex140", fx_hands={},
        keep=[i for i in range(108) if not (1 <= i <= 16 or 26 <= i <= 33 or 75 <= i <= 78 or i in (64, 65, 89))],   # DATA PAX: those numbers are not there
        loops=[0, 17, 34, 36] + list(range(66, 75)) + [82, 87] + list(range(99, 104)) + [106],
        tail_late={}, blade={},
        keyhalf={252: 7, 254: 7, 255: 7, 256: 7},   # DATA: trails and the Keyblade's own sounds (500036, 500043); 253 has neither
        start="re_13",
        switched=tuple(range(19)),        # DATA his script: 0 = his body, gone in his other self; 1, 3, 5, 7 to 12 = one hand and its gun, the rest = the other
        lit=tuple(range(5, 19)),          # the blades and the spike of his guns: DATA mdlx, their corners alone have colour alpha 130, all others 128; how much: FOOTAGE
        ways=(235, 240),                  # DATA his script L221 to L579: the muzzles; a shot leaves along their x axis
        capture_roots=(254, 255, 256)),   # DATA: each turned round from its start (yaw 3.1), some 20 cm off
    "larxene": Row(
        obj="B_EX400",                    # DATA 00objentry 2402
        pkg="kh2_fifth",
        set2="B_EX400_RAW", hook=161,     # DATA: entry 161 = that file, byte for byte; its motions are raw ones, a matrix a frame
        hands={}, ally_ids={},            # DATA: her knives are meshes of her body
        sheets={"data": 216},
        voice="n_larxene",
        mission="msn/us/HB33_FM_LAR.bar",
        fx="bex400", fx_hands={},
        keep=list(range(56)),
        loops=[0] + list(range(25, 37)) + [38, 39, 46, 47, 49],
        tail_late={}, blade={},
        keyhalf={252: 7},
        ended=tuple(range(26, 37)),       # DATA her script L20952 (rc_throw_hit, Merge): obj_effect_start_bind 26 to 36, effect_loop_end
        start="re_13",
        capture_roots=(252,)),
}

KIN = {   # the claymore that Saix throws. DATA its PAX: nine elements, 9 and 11 are loops (DPD flags bit 0); its script: 1 / 2 = its two looks, 0 = the rest; its .mset
    "B_EX220_LV99": Kin(2556, "B_EX220", fx="bex220", keep=(1, *range(5, 13)), loops=(9, 11), switched=(0, 1, 2), capture_roots=(253, 254))}

MOBS = tuple(mobs.ROWS)
BOSSES.update({_n: Row(**dict(mobs.COMMON, **_r)) for _n, _r in mobs.ROWS.items()})
for _n in ("saix", "xaldin", "xigbar", "larxene"):   # they came after the enemies: what is numbered in this order (steps/fxrec.py record_list: the effects' pictures) leaves the
    BOSSES[_n] = BOSSES.pop(_n)                       # older ones their numbers

FILES = ["ai.bdx", "model.bin", "skel.txt", "motion.bin", "pose.bin"]
SET2_FILES = ["motion_2.bin", "pose_2.bin"]
CAPTURE_FILES = ["capture_pose.bin", "capture_motion.bin"]   # Sora's halves of his reaction commands: poses, and where their roots go
ALLY_FILES = ["model.bin", "pose.bin", "skel.txt"]
KIN_FILES = ["motion.bin", "pose.bin", "model.bin", "skel.txt"] + CAPTURE_FILES     # of each object in a row's `kin`: where its roots go, its poses, its body, Sora's halves in its motions


def names():
    """the bosses: who has a fight, a page, a line of his own in Setup"""
    return tuple(n for n in BOSSES if n not in MOBS)


def mset(row):
    """the name of his motion file"""
    return row.mset or row.obj


def kin(name):
    """{<boss>_<kin>: the Kin} of a boss: the names of their models, their capture sequences and their sounds"""
    return {"%s_%s" % (name, n): KIN[o] for n, o in BOSSES[name].kin.items()}


def lit(name):
    """the parts of the body `name` that are twice as light as their picture"""
    return BOSSES[name].lit if name in BOSSES else ()


def switched(name):
    """the switched parts of the body `name`: a boss, or what one of them makes ("saix_claymore")"""
    if name in BOSSES:
        return tuple(BOSSES[name].switched)
    return next((tuple(k.switched) for b in BOSSES if BOSSES[b].kin for n, k in kin(b).items() if n == name), ())


def is_mob(name):
    """a Heartless or a Nobody, no boss"""
    return name in MOBS


def name_of(row):
    """the name of a row of BOSSES; KeyError for any other"""
    for n, r in BOSSES.items():
        if r is row:
            return n
    raise KeyError("not a row of the roster: %s" % row.obj)


# the same for Sora's own files. DATA P_EX100_HTLF.a.us 17: the smoky bands of Anti Form's F310 (motion 161, GFR 24), half of them of that kind
SORA_WHOLE = {"obj/P_EX100_HTLF.a.us": (17,)}


def whole(rel):
    """the elements of the effect file `rel` that our player draws whatever the recorder caught (a boss's row, SORA_WHOLE); () for any other file"""
    return next((r.whole for r in BOSSES.values() if rel == "obj/%s.a.us" % r.obj), SORA_WHOLE.get(rel, ()))


def chain(row):
    """does the fight hang on Sora's halves of his reaction commands (a thrown blade that must hit, a path he must take)? Then a build without
    their files has no such boss: he could not be beaten in it. Never so with a Heartless or a Nobody"""
    return bool(row.blade or row.capture_roots) and not any(BOSSES.get(n) is row for n in MOBS)


def outputs(name):
    """the files of out/boss/<name> that he cannot do without"""
    return [name + ".json"] + FILES + (SET2_FILES if BOSSES[name].set2 else []) + (CAPTURE_FILES if chain(BOSSES[name]) else []) \
        + ["kin_%s_%s" % (n, f) for n in BOSSES[name].kin for f in KIN_FILES]


def extras(name):
    """the files that cost only themselves when they are not there: his capture motions on Sora's skeleton (plan 4 Task 7), his weapons as models
    of their own (D-BOSS-55)"""
    if is_mob(name):
        return CAPTURE_FILES[:2 if BOSSES[name].capture_roots else 1] if mobs.CAPTURES[name] else []
    return ([] if chain(BOSSES[name]) or not BOSSES[name].holds else CAPTURE_FILES[:1]) + ["ally_%s_%s" % (h, f) for h in BOSSES[name].hands for f in ALLY_FILES]


def main(argv):
    ask = {"--files": outputs, "--extras": extras}
    if len(argv) != 2 or argv[0] not in ask or argv[1] not in BOSSES:
        print("usage: roster.py --files|--extras %s" % "|".join(BOSSES), file=sys.stderr)
        return 2
    print("\n".join(ask[argv[0]](argv[1])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
