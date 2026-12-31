#!/usr/bin/env python3
"""Mine the recipe's "sounds" and "scd_sha256" sections from the player's own KH2 SCD files (s182; replaces PHH's table).

  python -E -P mine_sounds.py --kh2 <KH2 extract> --tables <json with "actors" + "motions"> --sbwork <sorabuild work dir>
         (or --trigdir <dir of trig_*.json> --sumdata <dir of the baked summon motions> instead of --sbwork)
         --work <scratch dir> --out <sounds.json> [--effects effects.json] [--misc misc.json] [--keep]

What a sound record is (all from the SCD, see kh2snd.py): key "<bank path>#<sound index>" -> file "<bank>/<NNN>.wav",
rate / channels / codec of the sound's first track's audio stream, volume = the sound entry's f32 volume rounded to 2
decimals, scd = where the bank is in the extract, stream = that audio index, subsong = its vgmstream subsong number.

WHICH sounds (the selection) = exactly what OUR sfx tools ask for, the same way gen_recipe.py's --trace did it, but with
KH2's full sound list instead of PHH's table:
  1. every playable sound of every KH2 se/ + voice/us/battle/ bank (~25.5k) goes into a scratch sounds tree laid out like
     work/sounds (mined/kh2_sounds.kh.json with --tables' actors, our effects + system, bdx/motions.kh.json, a 16-frame
     silent wav per sound);
  2. the sfx.bin chain of steps/fx.py runs on it with SB_WAVTRACE (sfxpack, sfxadd_s98, sfxadd_s107, sfxroxas, sfxmickey,
     chickfx --no-fx, stitchfx --no-fx, sumsfx, ksse, dfse, sfxparty2 (s220), kbhitse (s247), kbswingse (s249); sfxskate reads no recipe sound and is skipped); it needs the
     trig_*.json (fx_trigjson) and the baked summon motions (fxsumdata) of a sorabuild work dir (--sbwork, read only);
  3. selection = the traced wavs + LVUP_WAV (sfx_lvup_wav reads it directly) + the RUNTIME_EFFECTS sounds (the GMod
     runtime plays them itself: the Guard spark's sound), minus the sounds our tools bring themselves
     (sfxpack EXTRA: se500 #10 comes from step sfx_extra_se500) and KEEP_OUT (gaps of the old table kept for identity; empty since s182).
--tables: the "actors" / "motions" sections (mine_actors.py's fragment, or sounds/dev/recipe_reference.json).
"loop": only on system sounds whose SCD sound has the loop attribute (bit 0): OUR rule, see LOOP_ONLY_SYSTEM.
Order of "sounds": the order the tools first ask for them (dict order is not read by any consumer).
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kh2snd  # noqa: E402
import mine_effects  # noqa: E402
import mine_misc  # noqa: E402
sys.path.append(os.path.normpath(os.path.join(HERE, "..", "..", "..")))   # builder/
from boss import roster, scenes  # noqa: E402
from costume import roster as wardrobe  # noqa: E402

TOOLS = os.path.normpath(os.path.join(HERE, "..", ".."))
FX = os.path.join(TOOLS, "fx")
BANK_DIRS = ["se", "voice/us/battle"]
# The costumes' own voice (builder/costume/voice.py): fetched after this runs, so it lies here only from the second run of a kept folder on, and it may be
# damaged (it is optional). Never looked at: the recipe is the same with and without it
OTHERS = {v + ".win32.scd" for v in wardrobe.VOICE.values()}

# OUR constants -------------------------------------------------------------------------------------------------------
LVUP_WAV = "se/se000/025.wav"            # steps/fx.py sfx_lvup_wav reads it directly (not through sndsrc): always in
# Sounds a tool brings by its own decode and so never a recipe sound. Empty since fx task 6 M4: se500 #10 (sfxpack EXTRA, step
# sfx_extra_se500) is also the GMod wall clank, so it is a recipe sound now (RUNTIME_KEYS); the tool keeps its own copy.
TOOL_EXTRA = set()
# Sounds a tool asks for that the frozen recipe never had (the old PHH table lacked them, so the tool skipped the trigger).
# A line here leaves the sound out (old-table identity); without it the vanilla sound plays. (s182, our call: match vanilla
# KH2) se000 #306 was dropped from here: Roxas' run (P_EX110 slot 8 R002, frame 28 play_sound 0/306, sfxroxas.py) now plays it,
# as in vanilla (Sora's run plays se000 #301 there).
KEEP_OUT = set()
# KH2 flags 6 of the selected sounds as looping (se000 #9 / #135 / #153 / #169, se999 #45 / #50), but the runtime only
# stops a looping sound for the system "danger" beep; the other five play once (the frozen recipe: loop on se000 #9 only).
LOOP_ONLY_SYSTEM = True
# The GMod runtime plays these effect rows' sounds itself (no sfx tool asks for them, so the trace never selects them):
# the Guard spark's sound, gen/sounds.lua "effects" (builder/gmod/sounddata.py; fx plan task 5 fix round 1). DATA: the
# rows of 00effect.bar system 11 / 12 / 13 (mine_effects.py), se000 #108 / #107 on the PC.
# wisdom task 9: Quick Run's effect rows sora.110 / wisdom.110 (DATA 00effect.bar: both se999 #18), played by cl_shots.lua.
# Items task 1: 0..4 = the item effects' sounds, se000 #100..#104.
RUNTIME_EFFECTS = ("system.11", "system.12", "system.13", "system.0", "system.1", "system.2", "system.3", "system.4",
                   "sora.110", "wisdom.110",
                   # s9: effects of Valor's and Master's swings (DATA P_EX100_BTLF / _TRIF.mset effect casters), motion sounds there
                   "valor.15", "valor.17", "master.20", "master.29", "master.31",
                   # anti task 6: his entry, Aerial Recovery and attack effects (DATA P_EX100_HTLF.mset effect casters), motion sounds there
                   "anti.0", "anti.100", "anti.17", "anti.20", "anti.21")
# Actors whose hit sounds no sfx tool asks for: Anti Form (DATA 00battle atkp +0x1c 503000..503015, his own bank; gen/anti_sounds.lua hit)
RUNTIME_HITS = ("15",)
# Actors whose voice rows no sfx tool asks for in full: Roxas, the skin (DATA 00battle vtbl character 14; gen/sounds.lua roxas_vtbl)
RUNTIME_VOICES = ("20",)
# The motion of Trinity Limit alone (actor, the name of its row there: mine_actors.py LIMIT_BARS), for the same reason
RUNTIME_TRINITY = ("40", "trinity_zz.252")
# Sound keys the GMod runtime plays itself, selected whether or not a tool asks (fx task 6 M4): the Keyblade wall rebound's clank,
# se500 #10 "wall_hit" (EXE; PS2 SFX mono, gen/sounds.lua effects.wall).
# And what the effects of the Heartless and Nobodies play from the bank for everything (DATA the sound of elements 0, 1, 2 of their .a.us, by which
# builder/boss/bossbake.py names them): 105 / 111 one comes, 106 / 112 one leaves, 109, 110 (Large Body) / 113 one is beaten
RUNTIME_KEYS = ("se/se500.win32.scd#10",) + tuple("se/se000.win32.scd#%d" % n for n in (105, 106, 109, 110, 111, 112, 113)) + \
    tuple("se/se%d.win32.scd#%d" % (scenes.BANK, c) for two in scenes.CUES.values() for c in two)   # (D-BOSS-607)
# The bosses' own banks (builder/boss/roster.py), every playable sound: no sfx tool knows them (plan 5 Task 7; DATA B_EX390.a.us types 31 / 34: Roxas,
# 67 + 22 on the PC). builder/gmod/sounddata.py boss_section. "loop" is kept on them (se393 #63). SE_BANK: object -> the bank number of its .a.us (type 31)
# Heartless and Nobodies (builder/boss/mobs.py) the same way; they have no voice bank
SE_BANK = {"B_EX390": 393, "B_EX110_LV99": 262, "N_HB630": 363, "M_EX020": 201, "M_EX990": 214, "M_EX010": 200, "M_EX420": 236,
           "M_EX050": 202, "M_EX520": 205, "M_EX780": 288, "M_EX660": 252, "M_EX760": 282, "M_EX880": 255, "M_EX910": 268, "M_EX930": 269,
           "B_EX160_LV99": 322, "B_EX130_LV99": 266, "B_EX140_LV99": 320, "B_EX400": 392}
# TRACK_BANKS: the PC banks whose sounds are played by their tracks (../scdtracks.py), where that is more than their first clip (its needs): several clips at once, KH2's
# dice, a random pitch, a late start. Sephiroth's, Roxas', Axel's, se000, the one for all (a boss's defeat, Sora's, spells), and the enemies'
# (all of boss/mobs.py: nearly every sound of theirs has a random pitch); Saix's, Xaldin's, Xigbar's and Larxene's. LONG: {an endless sound with a
# start of its own: s}, made so long that it outlasts its effect: the client could only begin it again from the start. DATA Sephiroth's script, run offline:
# Meteor's (his element 36) lives 763 GFR in every run, + 0.5 s to go out. Roxas' (his element 16, a beam): left over in his files, only acts whose motion 212
# he has not got begin it (DATA B_EX390.bdx, .mset), so its length is ours
TRACK_BANKS = tuple("se/se%s.win32.scd" % n for n in ("363", "393", "262", "000", "201", "214", "200", "236", "202", "205", "288", "252", "282", "255", "268", "269",
                                                               "322", "266", "320", "392", "3315"))
# ENDLESS_DICE: the endless ones of the four new bosses with a random pitch (command 9; one for the whole sound: its loop, commands 0xD to 0xE, has no new
# key on). Takes as long as the clip, still endless: the client starts the same take again (D-BOSS-542). Not in it: the enemies' se236 22 and se282 32
ENDLESS_DICE = ("se/se320.win32.scd#25", "se/se392.win32.scd#36")
LONG = {"se/se363.win32.scd#27": 14, "se/se393.win32.scd#63": 6}
RUNTIME_BANKS = ()
for _b in roster.BOSSES.values():
    if _b.obj in SE_BANK:
        RUNTIME_BANKS += ("se/se%d.win32.scd" % SE_BANK[_b.obj],)
    RUNTIME_BANKS += ("voice/us/battle/%s.win32.scd" % _b.voice,)


def all_banks(kh2, cache=None):
    """every sound bank rel: the PC .win32.scd files of the extract; on PS2 the banks of the bank map (ps2_banks.json)"""
    if getattr(cache, "is_ps2", False):
        return cache.all_banks()
    rels = set()
    for pk in os.listdir(kh2):
        for sub in ("original", "remastered"):
            for bd in BANK_DIRS:
                p = os.path.join(kh2, pk, sub, bd)
                if os.path.isdir(p):
                    rels.update(bd + "/" + f for f in os.listdir(p) if f.endswith(".win32.scd"))
    return sorted(rels - OTHERS)


def full_table(kh2, cache):
    snd = {}
    for rel in all_banks(kh2, cache):
        _, scd = cache.get(rel)
        if scd is None:  # PS2: an unproven bank (logged by the cache); never on the PC (the bank was just listed)
            continue
        for i in range(len(scd.snd_offs)):
            if not scd.snd_offs[i]:  # no sound entry (PC: sound_record says None too; PS2: not usable)
                continue
            r = kh2snd.sound_record(cache, "%s#%d" % (rel, i))
            if r:
                snd["%s#%d" % (rel, i)] = r
    return snd


def silent_wav(ch, rate, frames=16):
    data = b"\0" * (2 * ch * frames)
    return (b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " +
            struct.pack("<IHHIIHH", 16, 1, ch, rate, rate * 2 * ch, 2 * ch, 16) + b"data" + struct.pack("<I", len(data)) + data)


def write_json(p, o):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(o, f, separators=(",", ":"))


def trace(work, full, tables, effects, system, trigdir, sumdata, kh2):
    """run the sfx chain on the full table; returns the traced wav paths in first-request order"""
    if os.path.isdir(work):
        shutil.rmtree(work)
    root = os.path.join(work, "sounds")
    t0 = time.time()
    write_json(os.path.join(root, "mined", "kh2_sounds.kh.json"),
               {"sounds": {k: {f: v[f] for f in ("file", "rate", "channels", "volume")} for k, v in full.items()},
                "actors": tables["actors"], "effects": effects, "system": system})
    write_json(os.path.join(root, "bdx", "motions.kh.json"), {"files": tables["motions"]})
    blobs = {}
    for v in full.values():
        p = os.path.join(root, "kh2_sfx", v["file"])
        os.makedirs(os.path.dirname(p), exist_ok=True)
        b = blobs.get((v["channels"], v["rate"])) or blobs.setdefault((v["channels"], v["rate"]), silent_wav(v["channels"], v["rate"]))
        with open(p, "wb") as f:
            f.write(b)
    print("trace tree: %d silent wavs (%.0f s)" % (len(full), time.time() - t0), flush=True)
    # inputs the chain needs besides the sounds (stand-ins where the sfx side never looks at them)
    fxdir = os.path.join(work, "fxdir")
    write_json(os.path.join(fxdir, "kh2_fx.json"), {"effects": {"hb040.%d" % e: {"bone": 0} for e in (1, 4, 6, 7, 9, 13)}})
    extra = os.path.join(work, "extra")
    os.makedirs(os.path.join(extra, "se", "se500"))
    with open(os.path.join(extra, "se", "se500", "010.wav"), "wb") as f:
        f.write(silent_wav(2, 48008))
    for sub, src in (("fxtrig", trigdir), ("fxsumdata", sumdata)):
        if not os.path.isdir(src):
            raise SystemExit("%s: no such dir (the %s input: sorabuild fx_trigjson / the summon motion bakes)" % (src, sub))
        shutil.copytree(src, os.path.join(work, sub))  # a copy: the tools never touch the inputs
    tr = os.path.join(work, "wavtrace.txt")
    env = dict(os.environ, SB_SNDROOT=root, SB_WAVTRACE=tr, SB_FXCACHE=fxdir, SB_FXDIR=fxdir, SB_KH2=kh2, SB_EXTRA=extra,
               SB_TRIGDIR=os.path.join(work, "fxtrig"), SB_SUMDATA=os.path.join(work, "fxsumdata"))
    open(tr, "w").close()
    ch = os.path.join(work, "chain")
    os.makedirs(ch)
    cur = os.path.join(ch, "sfx.bin")
    n = [0]

    def run(script, *args, out_dir=None):
        t = time.time()
        r = subprocess.run([sys.executable, "-E", "-P", os.path.join(FX, script)] + list(args), env=env,
                           capture_output=True, text=True)
        if r.returncode:
            raise SystemExit("%s failed:\n%s\n%s" % (script, r.stdout[-2000:], r.stderr[-2000:]))
        lines = sum(1 for _ in open(tr, encoding="utf-8"))
        print("  %-14s ok (%.1f s), wav requests %d -> %d" % (script, time.time() - t, n[0], lines), flush=True)
        n[0] = lines

    def tmp(name):
        d = os.path.join(work, "tmp", name)
        os.makedirs(d, exist_ok=True)
        return d

    run("sfxpack.py", "--cache", fxdir, "--out", cur)
    for script, extra_args in (("sfxadd_s98.py", []), ("sfxadd_s107.py", []),
                               ("sfxroxas.py", [env["SB_TRIGDIR"]]), ("sfxmickey.py", [env["SB_TRIGDIR"]])):
        run(script, cur, cur + ".new", *extra_args)
        os.replace(cur + ".new", cur)
    d = tmp("chick")
    run("chickfx.py", "--no-fx", "--sfx-in", cur, "--fx-in", cur, "--out", d, "--header", os.path.join(d, "h.h"))
    os.replace(os.path.join(d, "sfx.bin"), cur)
    d = tmp("stitch")
    run("stitchfx.py", "--no-fx", "--sfx-in", cur, "--fx-in", cur, "--out", d, "--fx", "6,7,9", "--header", os.path.join(d, "h.h"))
    os.replace(os.path.join(d, "sfx.bin"), cur)
    for script, name in (("sumsfx.py", "sum"), ("ksse.py", "ksse"), ("dfse.py", "dfse")):
        d = tmp(name)
        run(script, "build", "--sfx-in", cur, "--out", d)
        os.replace(os.path.join(d, "sfx.bin"), cur)
    run("sfxparty2.py", cur, cur + ".new")  # (s220 riku2: the party stand-ins' voices / steps / swings / hits)
    os.replace(cur + ".new", cur)
    run("kbhitse.py", cur, cur + ".new")  # (s247 kbse: every KH2 Keyblade's bank at the hit table's se500 cues; reads SB_KH2's a.us)
    os.replace(cur + ".new", cur)
    run("kbswingse.py", cur, cur + ".new")  # (s249 kbswing: every KH2 Keyblade's bank at the whoosh cues + cue 10; reads SB_KH2's a.us + msets)
    os.replace(cur + ".new", cur)
    seen, order = set(), []
    for ln in open(tr, encoding="utf-8"):
        ln = ln.strip()
        if ln and ln not in seen:
            seen.add(ln)
            order.append(ln)
    return order


def runtime_wavs(effects, full):
    """the wav paths of the RUNTIME_EFFECTS rows' first sound (what sounddata.py plays), once each, in row order; a row
    that is missing, has no sound, or names a sound not in the table gives nothing"""
    out = []
    for name in RUNTIME_EFFECTS:
        snds = (effects.get(name) or {}).get("sounds") or []
        r = full.get(snds[0]) if snds else None
        if r and r["file"] not in out:
            out.append(r["file"])
    return out


def hit_wavs(actors, full):
    """the wav paths of the RUNTIME_HITS actors' hit sounds (the first one of each atkp row, what sounddata.py plays), once each, by name"""
    out = set()
    for a in RUNTIME_HITS:
        for h in (actors.get(a) or {}).get("hits", {}).values():
            r = full.get(h["sounds"][0]) if h.get("sounds") else None
            if r:
                out.add(r["file"])
    return sorted(out)


def voice_wavs(actors, full):
    """the wav paths of every clip in the RUNTIME_VOICES actors' voice rows, once each, by name; a silent choice or a clip KH2 has not got
    gives nothing"""
    return sorted({full[c["sound"]]["file"] for a in RUNTIME_VOICES for row in (actors.get(a) or {}).get("vtbl", {}).values()
                   for c in row["choices"] if c.get("sound") in full})


def trinity_wavs(actors, full):
    """the wav paths of what Sora's Trinity motion plays (RUNTIME_TRINITY), once each, by frame; a clip KH2 has not got gives nothing. The other
    Keyblades' own swings at the same cues: kbswingse.py asks for them already"""
    actor, name = RUNTIME_TRINITY
    out = []
    for s in (actors.get(actor) or {}).get("slots", {}).values():
        for t in s["triggers"] if s["name"] == name else ():
            for k in list(t.get("sounds") or ()) + [c.get("sound") for c in t.get("choices") or ()]:
                if k in full and full[k]["file"] not in out:
                    out.append(full[k]["file"])
    return out


def bank_gaps():
    """one line for each boss whose bank number nobody wrote down"""
    return ["WARNING boss %s: his own sound effects are left out: no SE_BANK[%r] in mine_sounds.py" % (n, b.obj) for n, b in roster.BOSSES.items() if b.obj not in SE_BANK]


def bank_wavs(full):
    """the wav paths of the RUNTIME_BANKS' sounds, by bank and cue; a bank this KH2 source has not got gives nothing"""
    out = []
    for b in RUNTIME_BANKS:
        out += [full[k]["file"] for k in sorted((k for k in full if k.split("#")[0] == b), key=lambda k: int(k.split("#")[1]))]
    return out


def blade_cues():
    """the se500 cues a blade thrown in a boss's capture hits with (roster blade_se)"""
    return sorted({n for b in roster.BOSSES.values() for n in b.blade_se})


def blade_wavs(order, full):
    """the wav paths of blade_cues() in the Kingdom Key's bank and in every bank the tools took its hit cue 12 from (kbhitse.py: the other
    Keyblades'), by bank: KH2 plays them from the bank of the Keyblade that flies (EXE). A bank without the cue gives nothing"""
    banks = {500} | {int(m.group(1)) for m in (re.match(r"se/se(5\d\d)/012\.wav$", f) for f in order) if m}
    keys = ["se/se%d.win32.scd#%d" % (b, n) for b in sorted(banks) for n in blade_cues()]
    return [full[k]["file"] for k in keys if k in full]


def sound_keys(o):
    """every recipe sound key ('se/se500.win32.scd#7', 'voice/...#3') a mined section names (strings anywhere in it)"""
    if isinstance(o, str):
        return {o} if "#" in o and o.split("#")[0].endswith(".win32.scd") else set()
    if isinstance(o, dict):
        return set().union(*(sound_keys(v) for v in o.values())) if o else set()
    if isinstance(o, list):
        return set().union(*(sound_keys(v) for v in o)) if o else set()
    return set()


def ps2_left_out(cache, sounds, tables, effects, system, log=print):
    """project decision: every sound the mined sections name that the PS2 path leaves out (unproven bank, id >= max_id, excluded
    id) is listed in the build log (the cache logs each one); one summary line"""
    for k in sorted(sound_keys([tables, effects, system]) - set(sounds)):
        kh2snd.sound_record(cache, k)
    if cache.unused:
        log("ps2: banks not used (unproven / unmapped): %s" % ", ".join(sorted(cache.unused)))
    log("ps2: %d sound references left out (unproven bank / id >= max_id / excluded id)%s" % (
        len(cache.left), "".join("\n  %s (%s)" % (k, v) for k, v in sorted(cache.left.items()))))


def mine(kh2, tables, effects, system, trigdir, sumdata, work, keep=False, cache=None, log=print):
    """-> (sounds, scd_sha256): the two recipe sections. tables = {"actors", "motions"}; trigdir = dir with trig_*.json
    (fx_trigjson); sumdata = dir with <peterpan|tink|genie>/<key>[call]_motion.bin (the summon bakes); work = scratch (wiped)."""
    t0 = time.time()
    cache = cache or kh2snd.open_cache(kh2)
    full = full_table(kh2, cache)
    log("KH2 sounds: %d playable in %d banks (%.0f s)" % (len(full), len(cache.c), time.time() - t0))
    # PS2 (Task 6 fix round 1, project decision): the sounds the PS2 path drops at bank level are offered to the tools as silent
    # phantoms, so a sound only a tool asks for is listed (left out below), never silently missing
    phantoms = cache.phantoms() if getattr(cache, "is_ps2", False) else {}
    if phantoms:
        cache.bank_summary()
    offered = dict(full, **{k: dict(r) for k, (_, r) in phantoms.items()}) if phantoms else full
    order = trace(work, offered, tables, effects, system, trigdir, sumdata, kh2)
    by_file = {v["file"]: k for k, v in offered.items()}
    if LVUP_WAV not in order:
        order.append(LVUP_WAV)
    for f in runtime_wavs(effects, offered) + hit_wavs(tables["actors"], offered) + voice_wavs(tables["actors"], offered):
        if f not in order:
            order.append(f)
    for k in RUNTIME_KEYS:
        if k in offered and offered[k]["file"] not in order:
            order.append(offered[k]["file"])
    # plan 3 Task 7: every "system" row is played by the runtime itself (cl_sound.lua play_ui), traced or not: boss_finish
    # (se000 #23, mine_misc.py) had a row but no clip
    for v in system.values():
        k = v.get("sound")
        if k in offered and offered[k]["file"] not in order:
            order.append(offered[k]["file"])
    for ln in bank_gaps():
        log(ln)
    for f in bank_wavs(offered) + blade_wavs(order, offered) + trinity_wavs(tables["actors"], offered):
        if f not in order:
            order.append(f)
    unknown = [f for f in order if f not in by_file]
    if unknown:
        raise SystemExit("traced wavs that are no KH2 sound: %s" % unknown[:10])
    sys_keys = {v["sound"] for v in system.values()}
    sounds = {}
    for f in order:
        k = by_file[f]
        if k in phantoms:
            cache.leave_out(k, phantoms[k][0])
            continue
        if k in TOOL_EXTRA or k in KEEP_OUT:
            continue
        r = dict(full[k])
        loop = r.pop("_loop_flag") and (k in sys_keys or not LOOP_ONLY_SYSTEM or k.split("#")[0] in RUNTIME_BANKS)
        e = {x: r[x] for x in ("file", "rate", "channels", "volume")}
        if k in LONG:
            e["long"] = LONG[k]
        elif loop:
            e["loop"] = True
        e.update({x: r[x] for x in ("scd", "stream", "subsong", "codec")})
        bank, _, i = k.partition("#")
        if bank in TRACK_BANKS and e["codec"] == "adpcm":
            import scdtracks
            if k in LONG or k in ENDLESS_DICE or scdtracks.needs(cache.get(bank)[1].d, int(i)):
                e.update(codec="scdtracks", rate=scdtracks.RATE)
        sounds[k] = e
    sha = {}
    if getattr(cache, "is_ps2", False):
        # project decision: the gate is per source, each PS2 source (SEB / VSB / .a.us + the WDs) against kit/kh2_files_ps2.json
        for rel in sorted({s for k in sounds for s in cache.sources(k.split("#")[0])}):
            sha[rel] = cache.listed_sha(rel)
        ps2_left_out(cache, sounds, tables, effects, system, log)
    else:
        for rel in sorted({e["scd"] for e in sounds.values()}):
            with open(os.path.join(kh2, rel), "rb") as f:
                sha[rel] = hashlib.sha256(f.read()).hexdigest()
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return sounds, sha


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kh2", required=True)
    ap.add_argument("--tables", required=True, help='json with "actors" and "motions" (helper A fragment or the recipe)')
    ap.add_argument("--sbwork", help="sorabuild work dir with fxtrig/ and fxsumdata/ (read only)")
    ap.add_argument("--trigdir", help="dir with trig_*.json (else <sbwork>/fxtrig)")
    ap.add_argument("--sumdata", help="dir with the baked summon motions (else <sbwork>/fxsumdata)")
    ap.add_argument("--work", required=True, help="scratch dir (wiped)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--effects", help="mine_effects.py output (else mined here)")
    ap.add_argument("--misc", help="mine_misc.py output (system; else mined here)")
    ap.add_argument("--keep", action="store_true", help="keep the scratch tree")
    a = ap.parse_args()
    trigdir = a.trigdir or (a.sbwork and os.path.join(a.sbwork, "fxtrig"))
    sumdata = a.sumdata or (a.sbwork and os.path.join(a.sbwork, "fxsumdata"))
    if not trigdir or not sumdata:
        ap.error("give --sbwork or both --trigdir and --sumdata")
    t0 = time.time()
    cache = kh2snd.open_cache(a.kh2)
    tables = json.load(open(a.tables, encoding="utf-8"))
    effects = json.load(open(a.effects, encoding="utf-8"))["effects"] if a.effects else mine_effects.mine(a.kh2, cache)[0]
    system = json.load(open(a.misc, encoding="utf-8"))["system"] if a.misc else mine_misc.mine_system(cache)
    sounds, sha = mine(a.kh2, tables, effects, system, trigdir, sumdata, a.work, a.keep, cache,
                       log=lambda m: print(m, flush=True))
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"sounds": sounds, "scd_sha256": sha}, f, indent=0, separators=(",", ":"))
        f.write("\n")
    nc = {"adpcm": 0, "vorbis": 0}
    for v in sounds.values():
        nc[v["codec"]] = nc.get(v["codec"], 0) + 1
    print("sounds: %d (%s), %d SCDs -> %s (%.0f s)" % (len(sounds), nc, len(sha), a.out, time.time() - t0))


if __name__ == "__main__":
    main()
