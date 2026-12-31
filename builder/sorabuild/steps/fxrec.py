"""GMODHEARTS step fxrec: record KH2's own effect elements for the Keyblade (trail, hit spark, guard spark, wall spark) and
the Drive forms (formfx job: drive-in / revert, Valor / Wisdom / Final entry, swing and shot effects; formfx2: Master / Limit /
Anti and Sora's ground abilities).

Not a copy of Dusklight's steps/fxrec.py (that one is a sorabuild Step for all 82 files and needs `sb`); this keeps the same
idea in a small standalone module: Dusklight's recorder (builder/sorabuild/fxrec/recordall.py, COPIED_FROM.txt) run with the
kit's prebuilt tools/fxrec_boot/fxrec_boot.exe over ONLY these files and a keep list (KEEP below, each id source-tagged):

  W_EX010.a.us        (Kingdom Key effect set; kbhit: and every other Keyblade's, W_EX010_<set>.a.us)  elements 0, 1, 2, 3, 10   (the Keyblade appears (EXE, Kairi) / hit spark / hit / wall spark "hit_guard" / trail "kiseki")
  00effect.bar:system (shared system effects)   elements 11, 12, 13   (guard / reflect family, see our notes)
  P_EX100.a.us        (Sora)                    0 (Aerial Recovery), 1..13 (drive-in), 15..27 (revert), 110 / 111 (Quick Run)
  P_EX100_BTLF.a.us   (Valor, prefix valor)     0..26, 100..102     P_EX100_MAGF.a.us (Wisdom) 0..12, 20..43, 100..102, 110..112
  P_EX100_ULTF.a.us   (Final, prefix final)     0..12, 20..64, 100..102
  (formfx2) P_EX100.a.us + 30..32 (Guard Break A314), 53..56 (Flash Step A318); P_EX100_TRIF.a.us (Master, prefix master) 0..12,
  20..32, 100..102; P_EX100_KH1F.a.us (Limit, prefix limit) 0..12, 20..58, 100..102; P_EX100_HTLF.a.us (Anti) 0..27, 100..102
  (formfx3) P_EX100.a.us + 14, 33..52 (the other ground / air abilities and Sora's own hit sparks) = its whole PAX table now
  magic/<SPELL>_<n>.mag (prefix <spell>_<n>)    every PAX element (magic task 3), cast-glow tails (MAG_TAILS)
  <obj>.a.us          (plan 5 Task 3: a boss, builder/boss/roster.py; Roxas = B_EX390, prefix bex390) his row's keep, a loop-end tail of each of
                      its loops (BOSS_TAIL_AT); his weapons' files (W_EX010_ROXAS_LIGHT / _DARK, prefixes rxkbl / rxkbd): HAND_KEEP

Needs the PC KH2 exe (Steam or Epic; fxrec loads it headless). Without one the step returns SKIPPED ("skipped: no KH2 PC exe") and
writes nothing. The KH2 install is only read. A PS2-disc build (--ps2) has none and does not need one: builder/gmod/ppprec.py plays
the same keep list from the disc's own effect files and writes the same two files.
Output: <out>/kh2_fx.bin + <out>/kh2_fx.json (PHF2 as fxrec/phf2write.py writes it, only the keep list); the recorder's own
work files are in <out>/rec (finished files are kept, a rerun with the same code / exe / keep list skips them).
Run: python -I steps/fxrec.py --kit <kit> --kh2 <extract> --exe <KH2 exe> --out <dir> [--bash <bash.exe>]
Exit 0 always (done, skipped or failed: effects are optional, a failed recording is one WARNING line that names the cause). An
earlier kh2_fx.bin + .json is replaced only by a finished recording: a failed one keeps the effects that worked. A recording in which only optional
files failed (keep_json: the Keyblades, the bosses) is a finished one: it replaces the earlier one, and their effects are gone until they can be recorded.
"""
import argparse
import collections
import hashlib
import json
import locale
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FXREC = os.path.normpath(os.path.join(HERE, "..", "fxrec"))
sys.path.append(os.path.normpath(os.path.join(HERE, "..", "..")))   # builder/
from boss import roster  # noqa: E402

SKIPPED = "skipped: no KH2 PC exe"
SKIPPED_EXE = "skipped: unsupported KH2 exe"
SKIPPED_BOOT = "skipped: no fxrec_boot.exe in the kit"
FAILED = "failed"
NOT_EXTRACTED = ("HD asset missing", "NOT IN KH2 EXTRACT", "not found under")   # phf2write.py / recordall.py: a file the extract lacks
LEFT_OUT = r"recordall: WARNING (\S+) \(\S+\) could not be recorded: left out"   # recordall.py
# the KH2 FM exes fxrec has an address table for (same pins as fxrec/recordall.py EXE_SHA1 and tools/Build-KH2.ps1): Steam, Epic
EXE_SHA1 = ("2548F1191FE6587A34947952763CE6BB4F3B5C1A", "F9758C7782C4DD03C5BF8A4BCCE9D897CB21CD62")
BOOT_REL = os.path.join("tools", "fxrec_boot", "fxrec_boot.exe")

# keep list = what the Keyblade effects read. EXE re / DATA references: our notes
# formfx job (Drive form effects): KH2's own Drive effects, the element ids each form's motions start (frame trigger 1
# "effect_caster", param = element id; DATA sounds_recipe.json actors 0 / 10 / 11 / 14 = P_EX100*.mset) plus the ones KH2's
# code starts (no motion trigger). Element ids present in each .a.us: DATA (its PAX element table, formfx report).
SORA_AERIALREC = [0]                     # A212 slot 162 @0 (DATA recipe actor 0; fx plan, Aerial Recovery)
SORA_DRIVE_CHANGE = list(range(1, 14))   # A120 CHANGEFORM slot 210 @0: sora.1 sphere + .2..13 limb glows (DATA recipe actor 0)
SORA_DRIVE_REVERT = list(range(15, 28))  # revert: no motion starts them; sora.15 carries se000 #115 (DATA recipe effects);
#                                          .15..27 as one set = Kairi sora_form.h FX_REVERT (GUESS-light)
SORA_QUICKRUN = [110, 111]               # base Quick Run LV2 / LV3: effect id level + 0x6C (EXE, wisdom research 6)
FORM_ENTRY = list(range(1, 13)) + [100, 101, 102]   # every form's A121 slot 215 @0 (DATA recipe actors 10 / 11 / 14)
VALOR_KEEP = [0] + FORM_ENTRY + list(range(13, 27))  # .0 = B212 slot 162 @0 (Valor's Aerial Recovery, DATA); .13..26 = the
#                                          B303 / B304 / B332 / B333 swing effects (slots 620 / 616 / 732 / 736, DATA recipe actor 10)
WISDOM_KEEP = [0] + FORM_ENTRY + list(range(20, 25)) + list(range(25, 44)) + [110, 111, 112]
#   .0 = slot 162 @0 (DATA); .20 bullet, .21..24 end / hit bursts (the `wisd` script starts them: GUESS-light, wisdom research 4);
#   .25..43 shot flashes (C300 / C303 / C330 slots 604 / 616 / 724, DATA recipe actor 11); .110..112 Quick Run LV2 / 3 / MAX
#   (EXE, wisdom research 6)
FINAL_KEEP = [0] + FORM_ENTRY + list(range(20, 65))
#   .0 carries se999 #1 like every form's .0 (DATA recipe effects; no motion starts it in Final: E212 starts .64); .20..63 the
#   E300 / E302 / E303 / E330 / E331 / E332 swing effects (DATA recipe actor 14; .41 has no motion trigger, se999 #31 DATA recipe
#   effects; Kairi sora_ffx.h binds it to bone 0); .64 = E212 slot 160 @0 (DATA)
# formfx2 job: every element of the three later forms' PAX tables, and Sora's two ground abilities that start effects
SORA_GROUND = [30, 31, 32, 53, 54, 55, 56]   # Guard Break A314 slot 660: .31 @24, .30 @28, .32 @30; Flash Step A318 slot 676: .53 @8,
#                                          .54..56 @18 (DATA recipe actor 0). Slapshot A311 / Dodge Slash A312 / Slide Dash A313
#                                          (slots 648 / 652 / 656) start none (DATA). The moves' deflect (atkp 161 / 162, the
#                                          Guard's own rows, DATA atkp) has no effect of its own: system 11 (EXE)
# formfx3 job: the other abilities' motion effects (frame trigger 1, DATA recipe actor 0) and Sora's own hit sparks. With these every
# element of P_EX100.a.us (57, DATA PAX) is recorded. Abilities that start none (DATA): Upper Slash A310 slot 644, Horizontal Slash
# A342 slot 772, Aerial Sweep / Dive / Spiral slots 764 / 784 / 768, and A311..A313 above.
SORA_GROUND2 = [44, 45, 46, 47, 48,   # Explosion slot 664: .44..47 @0, .48 @34
                33, 34,               # Finishing Leap slot 668: .33 @2, .34 @28
                49, 50,               # Vicinity Break slot 680: .49 / .50 @14
                40, 41,               # Counterguard slot 684: .40 / .41 @18
                39]                   # Retaliating Slash slot 688: .39 @0
SORA_AIR = [35, 36, 37, 38,           # Aerial Finish slot 776: .35 @18, .36 @32, .37 @48, .38 @80
            51, 52]                   # Magnet Burst slot 788: .51 @10, .52 @60
SORA_BODYHIT = [14, 42, 43]   # Sora's own hit sparks (PAX key word 1 + mask 1 / 2 / 4, DATA P_EX100.a.us; picked by atkp EffectOnHit
#                               1 / 2 / 3, EXE): the hits of the abilities' body volumes, not the Keyblade's
MASTER_KEEP = [0] + FORM_ENTRY + list(range(20, 33))   # .0 = slot 162 @0; .20 / .21 D334 slot 736 @20 / @200; .22 / .23 / .24 = D330 /
#                                          D331 / D332 slots 724 / 728 / 740; .25..32 = D333 slot 732 (DATA recipe actor 13)
LIMIT_KEEP = [0] + FORM_ENTRY + list(range(20, 59))
#   .0 = slot 162 @0; .21 / .22 K436 / K437, .26..31 K401 / K402, .33 K423, .38 / .39 slot 616, .40..43 K400 / K410 / K420 / K430,
#   .44 / .45 slot 732, .47..58 slot 620 Zantetsuken (DATA recipe actor 12); .24 / .37 / .46 = the set's own hit sparks, .25 another
#   hit record (PAX key words +8 / +0xC, DATA); .20 charge, .23 shot, .32 Raid trail, .34 catch = KH2's code (Kairi sora_limfx.h,
#   GUESS-light); .35 / .36 (bound to a hand / the Keyblade tip, DATA PAX) no known starter (GUESS: code)
ANTI_KEEP = [0] + FORM_ENTRY + list(range(13, 28))
#   .0 = F212 slot 160 @0; .17 F310, .18..20 F333, .21 F332, .22 F331, .23 F304, .24..26 F303, .27 F311 = slots 644 / 736 / 732 / 724 /
#   616 / 620 / 692 (DATA recipe actor 15); .13..16 = Anti's own hit sparks (PAX key words, DATA; picked by EXE)
# plan 5 Task 3: the bosses: their own files' elements are in their rows (roster.py keep, loops, tail_late), their weapons' files' here, by prefix
BOSS_TAIL_AT = 60   # ours: the GFR loop_end is sent at (as builder/boss/paxlife.py LOOP_END_AT)
HAND_KEEP = {"rxkbl": list(range(3, 8)) + list(range(10, 18)),    # DATA PAX W_EX010_ROXAS_LIGHT.a.us
             "rxkbd": list(range(3, 8)) + list(range(10, 15))}    # DATA PAX W_EX010_ROXAS_DARK.a.us
# D-BOSS-55: his script ends these loops of theirs itself: 11 / 12 on a flight of 20 GFR (L39097), 13 / 14 on a throw of up to 40 (L38087)
#   5 = the glitter: their own scripts end it when they hide (DATA W_EX010_ROXAS_*.mdlx), at any time; one round is 40
HAND_TAILS = dict.fromkeys(("rxkbl", "rxkbd"), {5: 40, 11: 20, 12: 20, 13: 40, 14: 40})
BOSS_FILES = {}   # KEEP key -> (name with its package, prefix, element ids): each boss's file, then his weapons', in the roster's order
BOSS_TAILS = {}   # "<prefix>.<id>" -> [GFR loop_end is sent at]
GAPS = []         # what a row needs and nobody wrote down here: one WARNING line each (log_gaps)
for _n, _b in roster.BOSSES.items():
    if not _b.keep:
        continue   # nothing of him is recorded: his weapons' effects alone would be of no use (gmod/fxdata.py boss_sets)
    BOSS_FILES[_b.obj + ".a.us"] = ("%s/original/obj/%s.a.us" % (_b.pkg, _b.obj), _b.fx, list(_b.keep))
    BOSS_TAILS.update({"%s.%d" % (_b.fx, _i): [_b.tail_late.get(_i, BOSS_TAIL_AT)] for _i in _b.loops})
    for _h, _m in _b.hands.items():
        _p = _b.fx_hands.get(_h)
        if not HAND_KEEP.get(_p):
            GAPS.append("boss %s: the effects of his %s weapon (%s) are not recorded: no HAND_KEEP[%r] in steps/fxrec.py" % (_n, _h, _m, _p))
            continue
        BOSS_FILES[_m + ".a.us"] = ("%s/original/obj/%s.a.us" % (roster.HANDS_PKG, _m), _p, HAND_KEEP[_p])
        if _p not in HAND_TAILS:
            GAPS.append("boss %s: the loops of his %s weapon (%s) are recorded without an end: no HAND_TAILS[%r] in steps/fxrec.py" % (_n, _h, _m, _p))
        BOSS_TAILS.update({"%s.%d" % (_p, _i): [_at] for _i, _at in HAND_TAILS.get(_p, {}).items()})
    for _o in _b.kin.values():   # what his script makes (Saix's claymore)
        _k = roster.KIN[_o]
        BOSS_FILES[_o + ".a.us"] = ("%s/original/obj/%s.a.us" % (_b.pkg, _o), _k.fx, list(_k.keep))
        BOSS_TAILS.update({"%s.%d" % (_k.fx, _i): [BOSS_TAIL_AT] for _i in _k.loops})
# kbhit: Sora's Keyblades (= gmod/forms.py KEYBLADES, as the files write them). Each file has the same five elements: 0 appears, 1 hit, 2 finisher,
# 3 wall, 10 trail (DATA their PAX tables)
KB_SETS = ("30", "10", "20", "40", "50", "60", "70", "80", "90", "A0", "B0", "C0", "D0", "E0", "F0", "G0", "H0", "J0", "K0", "M0", "N0", "P0", "R0")
KB_KEEP = [0, 1, 2, 3, 10]
KEEP = {"W_EX010.a.us": KB_KEEP, "00effect.bar:system": [0, 1, 2, 3, 4, 11, 12, 13],   # 0..4 = items (EXE; DATA 03system item +6)
        "P_EX100.a.us": sorted(SORA_AERIALREC + SORA_DRIVE_CHANGE + SORA_DRIVE_REVERT + SORA_GROUND + SORA_GROUND2 + SORA_AIR
                               + SORA_BODYHIT + SORA_QUICKRUN),
        "P_EX100_BTLF.a.us": sorted(VALOR_KEEP), "P_EX100_MAGF.a.us": sorted(WISDOM_KEEP), "P_EX100_ULTF.a.us": sorted(FINAL_KEEP),
        "P_EX100_TRIF.a.us": sorted(MASTER_KEEP), "P_EX100_KH1F.a.us": sorted(LIMIT_KEEP), "P_EX100_HTLF.a.us": sorted(ANTI_KEEP)}
KEEP.update({k: ids for k, (_name, _pre, ids) in BOSS_FILES.items()})
KEEP.update({"W_EX010_%s.a.us" % s: KB_KEEP for s in KB_SETS})
# magic task 3 (magic research M5): the 18 spell effect files magic/<SPELL>_<tier>.mag (Lv1 / 2 / 3 = Fire / Fira / Firaga ...;
# the tiers differ in PAX only). EVERY element of each file's PAX element table is recorded (one heavy run; Magnet / Reflect too,
# so magic stage 2 needs no second run). The ids the spell scripts start (DATA BDX, M5) are a subset; the rest (hit sparks the
# attack rows start, Final-form variants) cost only recording time, the GMod pack picks what it ships (builder/gmod/fxdata.py).
MAG_FIRE = list(range(0, 13))      # DATA PAX FIRE_n.mag ids 0..12; scripts: 1, 2 ground ring, 5 air ring, 6 / 7, 8-12 Final (DATA BDX)
MAG_BLIZZARD = list(range(0, 8))   # DATA PAX BLIZZARD_n.mag ids 0..7; scripts: 1, 2 shard, 7 (DATA BDX)
MAG_THUNDER = list(range(0, 5))    # DATA PAX THUNDER_n.mag ids 0..4 (id 4 is listed twice in the table); scripts: 1, 2 / 3 bolt, burst (DATA BDX)
MAG_CURE = list(range(0, 5))       # DATA PAX CURE_n.mag ids 0..4; scripts: 1..4 (DATA BDX)
MAG_MAGNET = list(range(0, 7))     # DATA PAX MAGNET_n.mag ids 0..6; scripts: 2 appear, 3 sphere, 4 end (DATA BDX)
MAG_REFLECT = list(range(0, 17))   # DATA PAX REFLECT_n.mag ids 0..16; scripts: 0 barrier, 1 flash, 4 / 5 / 6 bursts (DATA BDX)
MAG_SPELLS = {"FIRE": MAG_FIRE, "BLIZZARD": MAG_BLIZZARD, "THUNDER": MAG_THUNDER, "CURE": MAG_CURE, "MAGNET": MAG_MAGNET,
              "REFLECT": MAG_REFLECT}
# element 0 = the cast glow at the Keyblade tip, a loop KH2 ends at the cast (GUESS-light: Dusklight fxbake "<spell>_1.0~<f>",
# no exe trace here); one loop-end tail per cast frame (trigger 17) of the spell's motions (DATA P_EX100.mset, magic research M3):
# Fire A362 22 / A363 28 / A371 28; Blizzard A360 16 / A361 40 / A370 36; Thunder A364 18 / A365 34 / A372 30;
# Cure A364 18 / A372 30; Magnet A365 34 / A372 30. Reflect: cast frame 0 and its script has no loop end (loopend.py) = no tail.
MAG_TAILS = {"fire": [22, 28], "blizzard": [16, 36, 40], "thunder": [18, 30, 34], "cure": [18, 30], "magnet": [30, 34]}
for _sp, _ids in MAG_SPELLS.items():
    for _lv in (1, 2, 3):
        KEEP["%s_%d.mag" % (_sp, _lv)] = list(_ids)
# keep-list key -> (name in the KH2 extract below <pkg>/original/, recording prefix in files82.txt). A name with its package
# ("<pkg>/original/..", plan 5 Task 3) is a file files82.txt does not have: record_list() puts it behind that list
FILES = {"W_EX010.a.us": ("obj/W_EX010.a.us", "w_ex010"), "00effect.bar:system": ("00effect.bar", "system"),
         "P_EX100.a.us": ("obj/P_EX100.a.us", "sora"), "P_EX100_BTLF.a.us": ("obj/P_EX100_BTLF.a.us", "valor"),
         "P_EX100_MAGF.a.us": ("obj/P_EX100_MAGF.a.us", "wisdom"), "P_EX100_ULTF.a.us": ("obj/P_EX100_ULTF.a.us", "final"),
         "P_EX100_TRIF.a.us": ("obj/P_EX100_TRIF.a.us", "master"), "P_EX100_KH1F.a.us": ("obj/P_EX100_KH1F.a.us", "limit"),
         "P_EX100_HTLF.a.us": ("obj/P_EX100_HTLF.a.us", "anti")}
FILES.update({"%s_%d.mag" % (sp, lv): ("magic/%s_%d.mag" % (sp, lv), "%s_%d" % (sp.lower(), lv)) for sp in MAG_SPELLS for lv in (1, 2, 3)})
FILES.update({k: (name, pre) for k, (name, pre, _ids) in BOSS_FILES.items()})
FILES.update({"W_EX010_%s.a.us" % s: ("obj/W_EX010_%s.a.us" % s, "w_ex010_" + s.lower()) for s in KB_SETS})
IN_PKG = "/original/"
ONLY = (r"^(obj/W_EX010(_(" + "|".join(KB_SETS) + r"))?\.a\.us|obj/P_EX100(_BTLF|_MAGF|_ULTF|_TRIF|_KH1F|_HTLF)?\.a\.us|00effect\.bar"
        + "".join("|obj/" + re.escape(k) for k in BOSS_FILES)
        + r"|magic/(FIRE|BLIZZARD|THUNDER|CURE|MAGNET|REFLECT)_[123]\.mag)$")

def keep_list():
    """the recordings Setup keeps: {file: [element ids]} (a copy)"""
    return {k: list(v) for k, v in KEEP.items()}


def keep_json():
    """the keep list in the shape recordall.py --keep reads (recording prefix -> ids; tails "<prefix>.<id>" -> [frames]: the
    spells' cast-glow loop-end tails, MAG_TAILS, and those of the bosses' loops). optional = files that may fail alone (recordall.py
    sort_out, gmod/ppprec.py record): the Keyblades but the Kingdom Key, whose sparks the addon then shows, and the bosses' (no effects of his then)"""
    tails = {"%s_%d.0" % (sp, lv): list(ats) for sp, ats in MAG_TAILS.items() for lv in (1, 2, 3)}
    tails.update({k: list(ats) for k, ats in BOSS_TAILS.items()})
    return {"elements": {FILES[k][1]: list(v) for k, v in KEEP.items()}, "tails": tails,
            "optional": ["w_ex010_" + s.lower() for s in KB_SETS] + [pre for _name, pre, _ids in BOSS_FILES.values()]}


def log_gaps(log):
    for g in GAPS:
        log("WARNING kh2sora build: fx: " + g)


def extract_files():
    """{recording prefix: the file's name below <any package>/original} of every kept file (what recordall / ppprec look up)"""
    return {pre: name.split(IN_PKG, 1)[-1] for name, pre in FILES.values()}


def record_list():
    """the recorder's file list: files82.txt as it is (the sound miner reads that file too, and the texture numbers of the older
    effects follow its order), then the files of FILES that it lacks"""
    with open(os.path.join(FXREC, "files82.txt"), encoding="utf-8") as f:
        return f.read() + "".join("%s %s\n" % (name.split(IN_PKG, 1)[1], pre) for name, pre in FILES.values() if IN_PKG in name)


def have_pc_exe(exe):
    return bool(exe) and os.path.isfile(exe)


def exe_sha1(path):
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 22), b""):
            h.update(b)
    return h.hexdigest().upper()


def cmdline(py, kit, kh2, exe, out, keepf, bash=None, jobs=1):
    """the recordall.py command line: the kit's fxrec_boot.exe, only the kept files (<out>/files.txt = record_list()), the keep list"""
    c = [py, "-I", os.path.join(FXREC, "recordall.py"), "--list", os.path.join(out, "files.txt"), "--kh2", kh2, "--exe", exe,
         "--out", os.path.join(out, "rec"), "--jobs", str(jobs), "--build", os.path.join(kit, BOOT_REL),
         "--only", ONLY, "--keep", keepf]
    if bash:
        c += ["--sh", bash]
    wine = os.path.join(kit, "wine", "wine.sh")   # only a Linux kit has it (tools/deck/mklinuxkit.py): fxrec_boot.exe is a Windows program
    if os.path.isfile(wine):
        # fxrec/runfile.sh splits this word at spaces (that file stays as it is: its text is in every recording's signature). Such a kit's wine.sh is
        # named alone: tools/deck/player/build.py has its folder on the PATH
        c += ["--wine", wine if re.fullmatch(r"[\w/.+@:,\\-]+", wine) else "wine.sh"]
    return c


class Ran:
    """what run() needs of a finished recorder: its exit code and its last output lines"""
    def __init__(self, returncode, tail=()):
        self.returncode, self.tail = returncode, list(tail)


def say(msg):
    """print for any path: a letter stdout cannot show (redirected = the ANSI code page, strict) becomes "?", never an error"""
    enc = getattr(sys.stdout, "encoding", None) or "utf-8"
    print(str(msg).encode(enc, "replace").decode(enc), flush=True)


def run_tail(cmd, keep=60):
    """run `cmd`, show its output as it comes and keep the last lines (failed_because reads the cause from them). The recorder's
    scripts write a pipe in the ANSI code page (python without -X utf8), so it is read as that"""
    tail = collections.deque(maxlen=keep)
    with subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding=locale.getencoding(),
                          errors="replace") as p:
        for ln in p.stdout:
            say(ln.rstrip("\r\n"))
            if ln.strip():
                tail.append(ln.strip())
    return Ran(p.returncode, tail)


def failed_because(r):
    """one line: why the recorder stopped, from its output (phf2write.py "HD asset missing: <file>/<page>", recordall.py "FILE ...
    NOT IN KH2 EXTRACT"), with what to do about a file the KH2 extract lacks; else its last line, else the exit code. An optional file that was
    left out is not why it stopped: no word of it"""
    tail = list(getattr(r, "tail", ()))
    out = [m.group(1) for m in (re.match(LEFT_OUT, ln) for ln in tail) if m]
    lost = [" ".join(ln.split()) for ln in tail if any(m in ln for m in NOT_EXTRACTED) and not any(re.search(r"\s%s(/|\s)" % re.escape(f), ln) for f in out)]
    if lost:
        return "%s: the KH2 extract lacks it, run Build-KH2 to extract KH2's files again" % "; ".join(lost)
    return "%s (exit %d)" % (tail[-1], r.returncode) if tail else "exit %d" % r.returncode


class NotRestored(RuntimeError):
    """swap_in failed and the earlier files could not be put back"""


def swap_in(out, names):
    """<out>/<name>.new -> <out>/<name> for every name or for none: an OSError (a locked file) puts the earlier files back and is
    raised again; NotRestored when even that fails (the earlier files are then <name>.old)"""
    at = lambda n, ext="": os.path.join(out, n + ext)  # noqa: E731
    aside, put = [], []
    try:
        for n in names:
            if os.path.isfile(at(n)):
                os.replace(at(n), at(n, ".old"))
                aside.append(n)
        for n in names:
            os.replace(at(n, ".new"), at(n))
            put.append(n)
    except OSError as e:
        try:
            for n in put:
                os.remove(at(n))
            for n in aside:
                os.replace(at(n, ".old"), at(n))
        except OSError as e2:
            raise NotRestored("%s; then %s" % (e, e2))
        raise
    for n in aside:
        try:
            os.remove(at(n, ".old"))
        except OSError:
            pass   # only a leftover copy


def swap_or_warn(out, log, make, files):
    """make() leaves <out>/kh2_fx.bin.new + .json.new; both are then swapped in. FAILED (one WARNING line, an earlier recording stays as it
    was) or "ok" """
    names = ("kh2_fx.bin", "kh2_fx.json")
    try:
        make([os.path.join(out, n + ".new") for n in names])
        swap_in(out, names)
    except (OSError, RuntimeError, ValueError) as e:
        for n in names:
            if os.path.isfile(os.path.join(out, n + ".new")):
                os.remove(os.path.join(out, n + ".new"))
        state = "No earlier recording: KH2's effects are left out"
        if isinstance(e, NotRestored):
            state = "The earlier recording could not be put back: it is %s" % " / ".join(n + ".old" for n in names)
        elif os.path.isfile(os.path.join(out, names[0])):
            state = "The earlier recording is kept"
        log("WARNING kh2sora build: fx recording failed: %s. %s%s" % (e, state, files))
        return FAILED
    return "ok"


def run_ps2(kh2, out, log=say, record=None):
    """a PS2-disc build: the disc's effect files played by our own player. "ok" or FAILED, as run()"""
    if record is None:
        sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..")))
        from gmod import ppprec   # (needs numpy, which a PC recording does not)
        record = ppprec.record
    log_gaps(log)
    os.makedirs(out, exist_ok=True)
    return swap_or_warn(out, log, lambda new: record(kh2, *new, extract_files(), keep_json(), log=log), "")


def run(kit, kh2, exe, out, py=None, bash=None, runner=run_tail, log=say, sha1=exe_sha1):
    """record. Effects are optional: this never stops Setup. Returns
    SKIPPED / SKIPPED_EXE / SKIPPED_BOOT (one log line, nothing written), FAILED (one WARNING line, an earlier kh2_fx.bin + .json
    stays as it was), or "ok" with <out>/kh2_fx.bin + .json written"""
    if not have_pc_exe(exe):
        log("kh2sora build: fx skipped (needs the KH2 PC exe)")
        return SKIPPED
    if sha1(exe) not in EXE_SHA1:
        log("kh2sora build: fx skipped (the KH2 exe is not the Steam or Epic release)")
        return SKIPPED_EXE
    if not os.path.isfile(os.path.join(kit, BOOT_REL)):
        log("kh2sora build: fx skipped (the kit has no %s)" % BOOT_REL)
        return SKIPPED_BOOT
    log_gaps(log)
    py = py or os.path.join(kit, "python", "python.exe")
    os.makedirs(out, exist_ok=True)
    keepf = os.path.join(out, "keep.json")
    with open(keepf, "w", encoding="utf-8", newline="\n") as f:
        json.dump(keep_json(), f)
    with open(os.path.join(out, "files.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(record_list())

    def make(new):
        r = runner(cmdline(py, kit, kh2, exe, out, keepf, bash))
        if r.returncode:
            raise RuntimeError(failed_because(r))
        for n in new:   # both complete beside the old ones first, then swapped in
            shutil.copyfile(os.path.join(out, "rec", "out", os.path.basename(n)[:-len(".new")]), n)
    return swap_or_warn(out, log, make, " (recorder files: %s)" % os.path.join(out, "rec"))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--kit", required=True)
    ap.add_argument("--kh2", required=True, help="the KH2 extract (<Bake>.work\\kh2), read only")
    ap.add_argument("--exe", default="", help="KH2 PC exe; empty / missing = skipped (PS2 build)")
    ap.add_argument("--ps2", action="store_true", help="the extract is a PS2 disc's: no exe, our own player")
    ap.add_argument("--out", required=True)
    ap.add_argument("--bash", default=None)
    a = ap.parse_args(argv)
    say(run_ps2(a.kh2, a.out) if a.ps2 else run(a.kit, a.kh2, a.exe, a.out, bash=a.bash))
    return 0


if __name__ == "__main__":
    sys.exit(main())
