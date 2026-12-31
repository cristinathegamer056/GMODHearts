"""Group 'bakes': the C# model / pose / motion / hit bakers (sorabake, partybake, gobake) + the python slot merges.

Everything is rebuilt from the player's KH2 extract (ctx.kh2). Tools live in tools/sorabuild/cs/<tool>/ (built by step cs_build into
work/cs/<tool>/), python helpers in tools/sorabuild/bakes/, our own Keyblade alt lists in tools/sorabuild/ours/kb/.
Merge order (strict, each merge appends slots to the previous result): base bake -> s133 limits -> s149 knock -> s150 duck.
Sora also gets the chest bake (chestkh2: KH2's chest-open motions, slots 1600 / 1604) after s149.
"""
import importlib.util
import json
import os
import shutil
import sys
import time

import sb
from sb import Step

if os.path.dirname(sb.HERE) not in sys.path:
    sys.path.append(os.path.dirname(sb.HERE))   # builder/
from boss import roster  # noqa: E402
from costume import roster as costumes  # noqa: E402
from deck import roster as deck  # noqa: E402
from gesture import roster as gesture  # noqa: E402

CS_TOOLS = ["sorabake", "partybake"]   # (GmodSora) gobake dropped: step floating poses the Game Over motion with sorabake
BK = os.path.join(sb.HERE, "bakes")


# ---------------------------------------------------------------- tools
def _cs_build(ctx):
    if ctx.kit:  # (s168) friend kit: prebuilt tools, no .NET SDK
        for t in CS_TOOLS:
            sb.take_kit_tool(ctx, t, ctx.workp("cs/%s/x" % t)[:-2])
        return
    ctx.need(os.path.join(ctx.dotnet), os.path.join(ctx.openkh, "OpenKh.Kh2.dll"))
    env = {"DOTNET_ROOT": os.path.dirname(ctx.dotnet), "DOTNET_CLI_TELEMETRY_OPTOUT": "1", "DOTNET_NOLOGO": "1",
           "DOTNET_CLI_HOME": ctx.workp("cs-home/x")[:-2]}
    for t in CS_TOOLS:
        src = ctx.workp("cs-src/%s/x" % t)[:-2]
        if os.path.isdir(src):
            shutil.rmtree(src)
        shutil.copytree(os.path.join(sb.HERE, "cs", t), src)   # build outside the repo: no obj/ in git
        shutil.copytree(os.path.join(sb.HERE, "cs", "shared"), os.path.join(os.path.dirname(src), "shared"), dirs_exist_ok=True)   # ../shared/WinTrig.cs
        outd = ctx.workp("cs/%s/x" % t)[:-2]
        ctx.run([ctx.dotnet, "build", "-c", "Release", "-o", outd, "-p:OpenKhDir=" + ctx.openkh.replace("\\", "/")], cwd=src, env=env)
        ctx.need(os.path.join(outd, t + sb.EXE))


def exe(ctx, t):
    return os.path.join(ctx.work, "cs", t, t + sb.EXE)


OURS_KB = os.path.join(sb.HERE, "ours", "kb")


def kenv(ctx, env=None):
    # (s215 review 2) SORABAKE_OURS_KB = where an alt entry "ours:<file>.skkb" lives: its own var (never inside the
    # comma-separated alt list: a comma in the install path would split it). Every tool run gets it (sb.run drops
    # SORABAKE_* of the shell, so only this step env carries it).
    e = {"SORABAKE_KH2": ctx.kh2, "SORABAKE_OURS_KB": OURS_KB.replace("\\", "/")}
    e.update(env or {})
    return e


def run_tool(ctx, tool, cmd, outs, env=None, extra=(), cwd=None):
    """tool <cmd> <tmp of every out> <extra...>; outs = final paths; each is committed (atomic rename) after a clean exit."""
    tmps = [o + ".tmp" for o in outs]
    for o in outs:
        os.makedirs(os.path.dirname(o), exist_ok=True)
    ctx.run([exe(ctx, tool)] + list(cmd if isinstance(cmd, (list, tuple)) else [cmd]) + tmps + list(extra),
            cwd=cwd or os.path.dirname(outs[0]), env=kenv(ctx, env))
    for t, o in zip(tmps, outs):
        ctx.need(t)
        ctx.commit(t, o)


def alts(ctx):
    """(s214) an entry "<id>=ours:<file>.skkb" = OUR OWN Keyblade model in tools/sorabuild/ours/kb (+ its .png). (s215) The
    list goes to sorabake as written; sorabake finds the file in SORABAKE_OURS_KB (kenv). Checked here: every ours: file and
    its .png exist, ids 1..63. sorabake reads a .skkb value as our own format (no KH2 data), any other value as a KH2 mdlx name."""
    r = {}
    for k, f in (("A1", "alt_main.txt"), ("A2", "alt_valor_left.txt")):
        with open(os.path.join(OURS_KB, f), encoding="utf-8") as fh:
            lst = fh.read().strip()
        for it in lst.split(","):
            aid, _, val = it.partition("=")
            if not aid.isdigit() or not 1 <= int(aid) <= 63 or not val:
                raise SystemExit("sorabuild: %s: entry %r is not <id 1..63>=<name>" % (f, it))
            if val.startswith("ours:"):
                pth = os.path.join(OURS_KB, val[5:])
                if not pth.lower().endswith(".skkb") or not os.path.isfile(pth) or not os.path.isfile(pth[:-5] + ".png"):
                    raise SystemExit("sorabuild: %s names %s, which is missing in %s (or its .png)" % (f, val, OURS_KB))
        r[k] = lst
    return r


def wd(ctx, name):
    d = os.path.join(ctx.work, "bakes", name)
    os.makedirs(d, exist_ok=True)
    return d


def pymerge(ctx, kind, live, add, out):
    ctx.py(os.path.join(BK, "mergebake.py"), kind, live, add, out + ".tmp")
    ctx.commit(out + ".tmp", out)


# ---------------------------------------------------------------- KH2's own motion poses (config pose = kh2)
# kh2mot.exe (tools/sorabuild/fxrec/fxrec_mot.c) runs the player's KH2 exe headless on each body's model + motions (Sora P_EX100
# and the Drive Forms' P_EX100_*) and writes work/kh2mot/<model>.skkm: the body bone matrices of every motion whose
# ConstraintActivations change a constraint (OpenKH's Kh2AnimEmu ignores them; Sora 18 of 89, Valor 7, Wisdom 4, Limit 11,
# Master 4, Final 3, Anti 0). sorabake (SORABAKE_KH2MOT) takes those motions' body poses from it for the pose and hit bakes;
# every other motion stays the emulator's (byte-identical). pose = emu (default): nothing runs, no file.
# Not covered: Final's "old" generation (SORABAKE_FPSFIX=0 frame counts), the carved team-Limit msets (partybake), Roxas, Mickey.
CLANG_DEFAULT = "clang"


def _kh2_obj(ctx, name):
    for part in ("kh2_sixth", "kh2_first"):   # sorabake's ObjFile order
        p = os.path.join(ctx.kh2, part, "original", "obj", name)
        if os.path.isfile(p):
            return p
    raise SystemExit("[sorabuild] kh2mot: %s is not in the KH2 extract %s" % (name, ctx.kh2))


def _kh2mot_tag(ctx):
    if ctx.pose_mode == "emu":
        return "emu"
    return "kh2 src=%s exe=%s" % (sb.src_hash("kh2mot")[:16], ctx.cfg.get("kh2exe", ""))


KH2MOT_MODELS = ["P_EX100", "P_EX100_BTLF", "P_EX100_MAGF", "P_EX100_KH1F", "P_EX100_TRIF", "P_EX100_ULTF", "P_EX100_HTLF"]


def kh2mot_env(ctx, model="P_EX100"):
    return {"SORABAKE_KH2MOT": ctx.workp("kh2mot/%s.skkm" % model)} if ctx.pose_mode == "kh2" else {}


def _kh2mot(ctx):
    marker = ctx.workp("kh2mot_mode.txt")
    if ctx.pose_mode == "emu":
        for m in KH2MOT_MODELS:
            if os.path.exists(ctx.workp("kh2mot/%s.skkm" % m)):
                os.remove(ctx.workp("kh2mot/%s.skkm" % m))
        open(marker, "w").write(_kh2mot_tag(ctx) + "\n")
        return
    kh2exe = ctx.cfg.get("kh2exe", "")
    if not (kh2exe and os.path.isfile(kh2exe)):
        raise SystemExit("[sorabuild] config pose = kh2 needs 'kh2exe' (the KH2 FM exe, Steam or Epic)")
    exe = _kh2mot_exe(ctx, ctx.workp("kh2mot/build/x")[:-2])
    for m in KH2MOT_MODELS:
        out = ctx.workp("kh2mot/%s.skkm" % m)
        ctx.run([exe, kh2exe, _kh2_obj(ctx, m + ".mdlx"), _kh2_obj(ctx, m + ".mset"), out + ".tmp"])
        ctx.need(out + ".tmp")
        ctx.commit(out + ".tmp", out)
    open(marker, "w").write(_kh2mot_tag(ctx) + "\n")


# ---------------------------------------------------------------- KH2's own motion poses for Dusklight Hearts (always)
# Output sora_kh2mot.skkm = kh2mot.exe on Sora's P_EX100 (the same tool and file step kh2mot writes for config pose = kh2, but
# built whatever config pose is: the mod grafts it at run time, src/guard.cpp / abilpose.cpp / tpledge.cpp). One run writes
# every motion whose constraint switches change (dusk/kh2mot_list.txt, 18); the step checks each listed slot is in it.
DUSK = os.path.join(sb.HERE, "dusk")


def _kh2mot_exe(ctx, d):
    """kh2mot.exe in work dir d: the kit's prebuilt one, else built with clang (same as step kh2mot)"""
    exe = os.path.join(d, "kh2mot.exe")
    if not sb.take_kit_tool(ctx, "kh2mot", d):
        clang = ctx.cfg.get("clang") or shutil.which("clang") or CLANG_DEFAULT
        if not os.path.isfile(clang) and not shutil.which(clang):
            raise SystemExit("[sorabuild] kh2mot needs clang (MSYS2 UCRT64: pacman -S mingw-w64-ucrt-x86_64-clang) - config 'clang'")
        os.makedirs(d, exist_ok=True)
        ctx.run(sb.kh2mot_cmd(clang, exe), env={"PATH": os.path.dirname(clang) + os.pathsep + os.environ.get("PATH", "")})
    ctx.need(exe)
    return exe


def _dusk_kh2mot(ctx):
    kh2exe = ctx.cfg.get("kh2exe", "")
    if not (kh2exe and os.path.isfile(kh2exe)):
        raise SystemExit("[sorabuild] dusk_kh2mot needs 'kh2exe' (the KH2 FM exe, Steam or Epic)")
    exe = _kh2mot_exe(ctx, ctx.workp("dusk_kh2mot/build/x")[:-2])
    out = ctx.outp("sora_kh2mot.skkm")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    ctx.run([exe, kh2exe, _kh2_obj(ctx, "P_EX100.mdlx"), _kh2_obj(ctx, "P_EX100.mset"), out + ".tmp"])
    ctx.need(out + ".tmp")
    spec = importlib.util.spec_from_file_location("cmp_skkm", os.path.join(DUSK, "cmp_skkm.py"))
    cmp_skkm = importlib.util.module_from_spec(spec)   # (no sys.path change: steps run in threads)
    spec.loader.exec_module(cmp_skkm)
    try:
        _bones, mots, _data = cmp_skkm.load(out + ".tmp")
    except cmp_skkm.Bad as e:
        raise SystemExit("[sorabuild] dusk_kh2mot: %s" % e)
    miss = [s for s in cmp_skkm.read_slots(os.path.join(DUSK, "kh2mot_list.txt")) if s not in mots]
    if miss:
        raise SystemExit("[sorabuild] dusk_kh2mot: kh2mot.exe wrote no slot %s (dusk/kh2mot_list.txt)" % " ".join(map(str, miss)))
    ctx.commit(out + ".tmp", out)


def _kh2mot_stale(ctx):
    try:
        return open(ctx.workp("kh2mot_mode.txt")).read().strip() != _kh2mot_tag(ctx)
    except OSError:
        return True


# ---------------------------------------------------------------- Sora (actor 0)
SORA_ALT = {"SORABAKE_KB_ID": "1", "SORABAKE_MERGE": "1"}


def _sora_model(ctx):
    env = dict(SORA_ALT, SORABAKE_KB_ALT=alts(ctx)["A1"])
    run_tool(ctx, "sorabake", "model", [ctx.outp("sora_model.bin")], env)


def _sora_base(ctx):
    d = wd(ctx, "sora_base")
    run_tool(ctx, "sorabake", "bake", [os.path.join(d, "motion.bin"), os.path.join(d, "params.h")])
    run_tool(ctx, "sorabake", "pose", [os.path.join(d, "pose.bin")], kh2mot_env(ctx))


def _sora_hits(ctx):
    d = wd(ctx, "sora_hits")
    base, fb = os.path.join(d, "base.bin"), os.path.join(d, "fbody.bin")
    run_tool(ctx, "sorabake", "hitbake", [base], kh2mot_env(ctx))
    run_tool(ctx, "sorabake", "hitbake", [fb], dict(kh2mot_env(ctx), SORABAKE_HIT_FBODY="1"))
    out = ctx.outp("sora_hits.bin")
    # s106: every slot of the base bake + slots 664 668 684 788 from the FBODY bake
    # + Trinity's own hits (step trinity)
    ctx.py(os.path.join(BK, "merge_hits.py"), base, fb, out + ".tmp", os.path.join(wd(ctx, "trinity"), "sora_hits.bin"))
    ctx.commit(out + ".tmp", out)


def limit_set(ctx, d, bar, base, who, hits=False):
    """Carve a Limit bar's motions of one participant into plain msets (mkmset.py) and bake them with partybake. hits: his weapon's hit windows too.
    who: list of (name, bodyname, weaponname, body model, weapon model, weapon joint, prty, slots...)"""
    for (n, body, wbar, model, weapon, wj, prty) in who:
        O = os.path.join(ctx.kh2, "kh2_sixth", "original", "obj")
        ms, mw = os.path.join(d, "%s_%s.mset" % (bar, n)), os.path.join(d, "%s_%s_w.mset" % (bar, n))
        ctx.py(os.path.join(BK, "mkmset.py"), bar, str(base), body, wbar, ms, mw, os.path.join(O, weapon + ".mset"),
               env={"SORABAKE_KH2": ctx.kh2})
        env = {"PARTYBAKE_MODEL": model, "PARTYBAKE_WEAPON": weapon, "PARTYBAKE_WJOINT": wj, "PARTYBAKE_PRTY": prty,
               "PARTYBAKE_MSET": ms, "PARTYBAKE_KBMSET": mw}
        run_tool(ctx, "partybake", "bake", [os.path.join(d, "%s_motion.bin" % n), os.path.join(d, "%s_params.h" % n)], env)
        run_tool(ctx, "partybake", "pose", [os.path.join(d, "%s_pose.bin" % n)], env)
        if hits:
            run_tool(ctx, "partybake", "hitbake", [os.path.join(d, "%s_hits.bin" % n)], env)


def _lim133(ctx):    # s133: Comet (Donald) + Whirli-Goof (Sora, Goofy)
    d = wd(ctx, "s133")
    limit_set(ctx, d, "goofy", 1200, [("sora", "0010", "0011", "P_EX100", "W_EX010", "178", "1"),
                                      ("goofy", "0030", "0031", "P_EX030", "W_EX030", "101", "20")])
    limit_set(ctx, d, "donald", 1300, [("donald", "0020", "0021", "P_EX020", "W_EX020", "131", "17")])


def _knock149(ctx):  # s149: Knocksmash (goofy2.bar) slots 1400.. (Sora, Goofy)
    d = wd(ctx, "s149")
    limit_set(ctx, d, "goofy2", 1400, [("sora", "0010", "0011", "P_EX100", "W_EX010", "178", "1"),
                                       ("goofy", "0030", "0031", "P_EX030", "W_EX030", "101", "20")])


def _duck150(ctx):   # s150: Duck Flare (donald2.bar) slots 1500.. (Donald)
    d = wd(ctx, "s150")
    limit_set(ctx, d, "donald2", 1500, [("donald", "0020", "0021", "P_EX020", "W_EX020", "131", "17")])


def _trinity(ctx):
    """Trinity Limit alone (our notes T3): Sora's one motion of trinity_zz.bar, slot 1700 = a870 of builder/gmod/slots.json.
    It switches no constraint (kh2mot.exe on the carved set, 2026-12-29: at most 0.06 cm from KH2's own pose), so the plain bake is KH2's"""
    limit_set(ctx, wd(ctx, "trinity"), "trinity_zz", 1700, [("sora", "0010", "0011", "P_EX100", "W_EX010", "178", "1")], hits=True)


def _chest(ctx):  # (chestkh2) Sora's KH2 chest-open motions (F_EX030 / F_EX040 .mset AZ10 / AZ50 '0010') at slots 1600 / 1604
    d = wd(ctx, "chest")
    ms, mw = os.path.join(d, "chest_sora.mset"), os.path.join(d, "chest_sora_w.mset")
    ctx.py(os.path.join(BK, "chestmset.py"), "1600", ms, mw, env={"SORABAKE_KH2": ctx.kh2})
    env = {"PARTYBAKE_MODEL": "P_EX100", "PARTYBAKE_WEAPON": "W_EX010", "PARTYBAKE_WJOINT": "178", "PARTYBAKE_PRTY": "1",
           "PARTYBAKE_MSET": ms, "PARTYBAKE_KBMSET": mw}
    run_tool(ctx, "partybake", "bake", [os.path.join(d, "sora_motion.bin"), os.path.join(d, "sora_params.h")], env)
    run_tool(ctx, "partybake", "pose", [os.path.join(d, "sora_pose.bin")], env)


def merge_chain(ctx, kind, base, adds, out):
    """base + each add in order -> out (intermediate results in work)"""
    cur = base
    for i, a in enumerate(adds):
        dst = out if i == len(adds) - 1 else ctx.workp("bakes/merge_tmp/%s/%s_%d_%s" % (ctx.step, os.path.basename(out), i, kind))
        pymerge(ctx, kind, cur, a, dst)
        cur = dst


def _sora_mp(ctx):
    for kind, nm in (("motion", "sora_motion.bin"), ("pose", "sora_pose.bin")):
        merge_chain(ctx, kind, os.path.join(wd(ctx, "sora_base"), nm.split("_")[1]),
                    [os.path.join(wd(ctx, "s133"), "sora_%s.bin" % kind), os.path.join(wd(ctx, "s149"), "sora_%s.bin" % kind),
                     os.path.join(wd(ctx, "chest"), "sora_%s.bin" % kind), os.path.join(wd(ctx, "trinity"), "sora_%s.bin" % kind)],
                    ctx.outp(nm))
    # the temp merge files are 80 MB each: drop them
    shutil.rmtree(os.path.join(ctx.work, "bakes", "merge_tmp", ctx.step), ignore_errors=True)   # (s168) per step: steps run in parallel


# ---------------------------------------------------------------- Donald / Goofy (party)
PARTY = {"donald": ("P_EX020", "W_EX020", "131", "17"), "goofy": ("P_EX030", "W_EX030", "101", "20"),
         # (s217 / s220 stand-ins, Debug Menu "Party 1 / 2"; recon/s217/S217_HELPER_RIKU.md, recon/s220/S220_HELPER_MEMBERS.md):
         # body, weapon, the hand bone the weapon hangs on (found geometrically + by render), prty row = objentry moveset
         "riku": ("P_EH000", "W_EH000", "53", "35"),
         # (s220) objentry rows 70 / 68 / 67 / 736: P_HE000 moveset 24, P_MU000 25, P_AL000 23, P_CA000_HUMAN 36 (its mset = P_CA000)
         "auron": ("P_HE000", "W_HE000", "146", "24"), "mulan": ("P_MU000", "W_MU000", "112", "25"),
         "aladdin": ("P_AL000", "W_AL000", "165", "23"), "sparrow": ("P_CA000_HUMAN", "W_CA000_HUMAN", "205", "36"),
         # (s223) Cloud: no W_ object (the sword = bone 239's subtree of his body model), no prty row (objentry moveset 0)
         "cloud": ("N_HB550_BTL", "-", "239", "0")}
# (s220) a member whose body / weapon mset is not <model>.mset / <weapon>.mset (kh2_sixth obj names)
PARTY_MSETS = {"sparrow": ("P_CA000", "W_CA000")}
# (s223 cloud, recon/s223/S223_HELPER_CLOUD.md) an N_ object with the weapon inside the body model (PARTY weapon "-", the 3rd field =
# the weapon's root bone): its obj folder, the collision groups of the hit windows it keeps, and the slot map that copies its motions
# to the player-layout slots the party driver plays (bakes/remap_mset.py; source k:slot = file k of the list, 0 = <model>.mset).
# Cloud = N_HB550_BTL (objentry row 1095, the 1000 Heartless helper of hb16 spawn groups b_43 / b_48), kh2_fifth only. His battle
# mset has no walk / run; his town mset N_HB550_RTN (the same model, byte-identical) has the walk R10A (slot 1, 168 cm / 72 frames).
#   0 battle idle = BTL 00A, 2 field idle = RTN R00A, 4 / 7 walk = RTN R10A, 8 / 11 run = R10A too (GUESS: KH2 has no run of his),
#   604 attack1 (A300) = BTL 50A (3 hits), 608 attack2 (A301) = BTL 51A (lunge slash). Hit groups 5 6 7 10 11 = his 16xx atkp rows
#   (the four HB helpers' one block 1641-1689; groups 1 / 2 = the 11xx Hades Cup rows, left out).
PARTY_NOBJ = {"cloud": dict(objdir="kh2_fifth", hitgroups="5,6,7,10,11", msets=("N_HB550_BTL", "N_HB550_RTN"),
                            remap="0=0,2=1:0,4=1:1,7=1:1,8=1:1,11=1:1,604=201,608=202")}


def party_env(who, ctx=None):
    m, w, j, p = PARTY[who]
    e = {"PARTYBAKE_MODEL": m, "PARTYBAKE_WEAPON": w, "PARTYBAKE_WJOINT": j, "PARTYBAKE_PRTY": p}
    if who in PARTY_MSETS and ctx is not None:
        O = os.path.join(ctx.kh2, "kh2_sixth", "original", "obj")
        body, weapon = PARTY_MSETS[who]
        if body:
            e["PARTYBAKE_MSET"] = os.path.join(O, body + ".mset").replace("\\", "/")
        if weapon:
            e["PARTYBAKE_KBMSET"] = os.path.join(O, weapon + ".mset").replace("\\", "/")
    return e


def _party(who, adds):
    def run(ctx):
        d = wd(ctx, "party_" + who)
        env = party_env(who)
        run_tool(ctx, "partybake", "model", [ctx.outp("party/%s_model.bin" % who)], env)
        run_tool(ctx, "partybake", "hitbake", [ctx.outp("party/%s_hits.bin" % who)], env)
        run_tool(ctx, "partybake", "bake", [os.path.join(d, "motion.bin"), os.path.join(d, "params.h")], env)   # PARTYBAKE_SEEK default 1
        run_tool(ctx, "partybake", "pose", [os.path.join(d, "pose.bin")], env)
        for kind in ("motion", "pose"):
            merge_chain(ctx, kind, os.path.join(d, kind + ".bin"),
                        [os.path.join(wd(ctx, s), "%s_%s.bin" % (who, kind)) for s in adds], ctx.outp("party/%s_%s.bin" % (who, kind)))
        shutil.rmtree(os.path.join(ctx.work, "bakes", "merge_tmp", ctx.step), ignore_errors=True)   # (s168) per step: steps run in parallel
        if who == "goofy":   # the thrown shield: W_EX030 mset slot 804
            run_tool(ctx, "partybake", "wpose", [ctx.outp("party/goofy_weapon_flight.bin")], env, extra=["804"])
    return run


def _member(who):
    """(s220) a stand-in member (no Limit merges, no thrown weapon): model, hits, motion, pose straight from partybake (the s220
    tool: 60 fps motions at their real length, Params() bounds-checked, so its run exits clean)"""
    def run(ctx):
        d = wd(ctx, "party_" + who)
        env = party_env(who, ctx)
        if who in PARTY_NOBJ:   # (s223) an N_ object: its own obj folder, in-model weapon, remapped mset
            n = PARTY_NOBJ[who]
            O = os.path.join(ctx.kh2, n["objdir"], "original", "obj")
            ms = os.path.join(d, who + ".mset")
            ctx.py(os.path.join(BK, "remap_mset.py"), ms + ".tmp", n["remap"], *[os.path.join(O, m + ".mset") for m in n["msets"]])
            ctx.commit(ms + ".tmp", ms)
            env.update({"PARTYBAKE_OBJDIR": O.replace("\\", "/"), "PARTYBAKE_MSET": ms.replace("\\", "/"),
                        "PARTYBAKE_WROOT": PARTY[who][2], "PARTYBAKE_HITGROUPS": n["hitgroups"]})
        run_tool(ctx, "partybake", "model", [ctx.outp("party/%s_model.bin" % who)], env)
        run_tool(ctx, "partybake", "hitbake", [ctx.outp("party/%s_hits.bin" % who)], env)
        run_tool(ctx, "partybake", "bake", [ctx.outp("party/%s_motion.bin" % who), os.path.join(d, "params.h")], env)
        run_tool(ctx, "partybake", "pose", [ctx.outp("party/%s_pose.bin" % who)], env)
    return run


MEMBERS = ["riku", "auron", "mulan", "aladdin", "sparrow", "cloud"]


# ---------------------------------------------------------------- Drive Forms (valor wisdom limit master final anti)
# one dict per form: body mdlx/mset name, main weapon mset (mdlx W_EX010 on joint 178), optional left weapon mset (W_EX010_30 on joint 86), prty/ptya row, plrp
FORMS = {
    "valor":  dict(model="P_EX100_BTLF", kb="W_EX010_BTLF_R", kb2="W_EX010_BTLF_L", prty=2),
    "wisdom": dict(model="P_EX100_MAGF", kb="W_EX010_MAGF", kb2=None, prty=3, plrp="0x82"),
    "limit":  dict(model="P_EX100_KH1F", kb="W_EX010_KH1F", kb2=None, prty=66, plrp="0x83"),
    "master": dict(model="P_EX100_TRIF", kb="W_EX010_TRIF_R", kb2="W_EX010_TRIF_L", prty=4, plrp="0x84"),
    "final":  dict(model="P_EX100_ULTF", kb="W_EX010_ULTF_R", kb2="W_EX010_ULTF_L", prty=5, plrp="0x85"),
    "anti":   dict(model="P_EX100_HTLF", kb="W_EX010", kb2=None, prty=6, plrp="0x86", nomesh=True),
}


def form_env(f, left=False, model=False, ctx=None):
    d = FORMS[f]
    e = {"SORABAKE_MODEL": d["model"], "SORABAKE_PRTY": d["prty"], "SORABAKE_PTYA": d["prty"], "SORABAKE_FORM": f}
    if d.get("plrp"):
        e["SORABAKE_PLRP"] = d["plrp"]
    if d.get("nomesh"):
        e["SORABAKE_KB_NOMESH"] = "1"
    else:
        if left:
            e.update(SORABAKE_KB_MDLX="W_EX010_30", SORABAKE_KB_MSET=d["kb2"], SORABAKE_KB_JOINT="86")
        else:
            e.update(SORABAKE_KB_MDLX="W_EX010", SORABAKE_KB_MSET=d["kb"], SORABAKE_KB_JOINT="178")
        if d["kb2"] and not left:
            e.update(SORABAKE_KB2_MDLX="W_EX010_30", SORABAKE_KB2_MSET=d["kb2"], SORABAKE_KB2_JOINT="86")
    if model and not d.get("nomesh"):
        a = alts(ctx)
        e.update(SORABAKE_KB_ID="1", SORABAKE_MERGE="1", SORABAKE_KB_ALT=a["A1"])
        if d["kb2"]:
            e.update(SORABAKE_KB2_ID="2", SORABAKE_KB2_ALT=a["A2"])
    return e


def _form(f, hits):
    """hits: None | 'single' (hitbake) | 'lr' (hitbake right + left blade) | 'body' (bodyhits) |
    'lr_fbody' (GMODHearts master task 2: 'lr', the right file also takes the BODY mset's attack windows (SORABAKE_HIT_FBODY, Master's
    D334 group 3). SORABAKE_HIT_RADIUS stays off in both runs, so a window's pad[0] > 0 means "body window": build_blade reads it so)"""
    def run(ctx):
        d = wd(ctx, "form_" + f)
        o = lambda k: ctx.outp("forms/%s_%s.bin" % (f, k))
        run_tool(ctx, "sorabake", "bake", [o("motion"), os.path.join(d, "params.h")], form_env(f))
        run_tool(ctx, "sorabake", "model", [o("model")], form_env(f, model=True, ctx=ctx))
        km = kh2mot_env(ctx, FORMS[f]["model"])   # (config pose = kh2) this body's constraint-switching motions from KH2's own code
        run_tool(ctx, "sorabake", "pose", [o("pose")], dict(form_env(f), **km))
        if hits == "single":
            # limit: SORABAKE_HIT_BODY=1 also takes the body mset's own damaging windows (Zantetsuken K304, s89)
            run_tool(ctx, "sorabake", "hitbake", [o("hits")], dict(form_env(f), SORABAKE_HIT_BODY="1", **km))
        elif hits == "lr":
            run_tool(ctx, "sorabake", "hitbake", [o("hits_r")], dict(form_env(f), **km))
            run_tool(ctx, "sorabake", "hitbake", [o("hits_l")], dict(form_env(f, left=True), **km))
        elif hits == "lr_fbody":
            run_tool(ctx, "sorabake", "hitbake", [o("hits_r")], dict(form_env(f), SORABAKE_HIT_FBODY="1", **km))
            run_tool(ctx, "sorabake", "hitbake", [o("hits_l")], dict(form_env(f, left=True), **km))
        elif hits == "body":
            run_tool(ctx, "sorabake", "bodyhits", [o("hits_r"), o("hits_l")], dict(form_env(f), **km))
    return run


BODYVOL_PY = os.path.join(os.path.dirname(sb.HERE), "gmod", "bodyvol.py")   # stdlib only


def _form_anti(ctx):
    """GMODHearts anti task 1b: Anti Form hits with his body, not a Keyblade: model / pose / motion as every form, then the attack shapes
    and windows of his own .mdlx / .mset (bodyvol.py --raw; not the copied "body" mode: it joins two spheres into a line and skips range 33)"""
    _form("anti", None)(ctx)
    out = ctx.outp("forms/anti_bodyvol.json")
    ctx.py(BODYVOL_PY, "--raw", ctx.kh2, out + ".tmp", FORMS["anti"]["model"], cwd=os.path.dirname(out))
    ctx.need(out + ".tmp")
    ctx.commit(out + ".tmp", out)


def form_outputs(f, hits):
    r = ["forms/%s_%s.bin" % (f, k) for k in ("model", "pose", "motion")]
    if hits == "single":
        r.append("forms/%s_hits.bin" % f)
    elif hits:
        r += ["forms/%s_hits_%s.bin" % (f, k) for k in "lr"]
    return r


# ---------------------------------------------------------------- Roxas, Mickey, game over, skate
def _generic(name, tool_env, kind_hits=True, pose_slots=(), motion=True):
    def run(ctx):
        d = wd(ctx, name)
        o = lambda k: ctx.outp("forms/%s_%s.bin" % (name, k))
        run_tool(ctx, "sorabake", "bake", [o("motion"), os.path.join(d, "params.h")], tool_env)
        run_tool(ctx, "sorabake", "model", [o("model")], tool_env)
        run_tool(ctx, "sorabake", "hitbake", [o("hits")], tool_env)
        run_tool(ctx, "sorabake", "pose", [o("pose")], tool_env, extra=list(pose_slots))
    return run


ROXAS = {"SORABAKE_MODEL": "P_EX110", "SORABAKE_KB_MDLX": "W_EX010", "SORABAKE_KB_MSET": "W_EX010_RX", "SORABAKE_KB_JOINT": "172",
         "SORABAKE_FORM": "roxas", "SORABAKE_PRTY": "1", "SORABAKE_PTYA": "9"}
MICKEY = {"SORABAKE_MODEL": "P_EX200", "SORABAKE_KB_MDLX": "W_EX200", "SORABAKE_KB_MSET": "W_EX200", "SORABAKE_KB_JOINT": "169",
          "SORABAKE_FORM": "mickey", "SORABAKE_PRTY": "28", "SORABAKE_PTYA": "28"}


# the slots of builder/gmod/roxas.py MOVES (test_gmod_roxas)
ROXAS_MOVES = ("0 2 4 6 7 8 10 11 14 18 22 24 27 30 34 38 42 46 50 54 58 62 66 70 74 78 162 164 168 172 604 608 612 616 "
               "692 724 728 736").split()


def _form_roxas(ctx):
    """GMODHearts Roxas skin: his mesh and textures (P_EX110, the player's own file) and the poses of his own motions, for his hair and clothes only; his
    body plays Sora's motions (builder/gmod/roxas.py)"""
    run_tool(ctx, "sorabake", "model", [ctx.outp("forms/roxas_model.bin")], ROXAS)
    run_tool(ctx, "sorabake", "pose", [ctx.outp("forms/roxas_pose.bin")], ROXAS, extra=ROXAS_MOVES)
    _constraints(ctx, "skin roxas", ctx.outp("forms/roxas_pose.bin"), dict(ROXAS, SORABAKE_MSET="%s/kh2_first/original/obj/P_EX110.mset" % ctx.kh2.replace("\\", "/")))




# ---------------------------------------------------------------- summons: chicken stitch peterpan tink genie
# model: obj name (kh2_sixth/kh2_first) or ('fifth', name); kbj: the dead weapon chain's parent bone; call: slots of the summon mset that
# become Sora-side call motions (flattened first, baked on Sora's own skeleton); body: pose slots of the summon body (None = all)
SUMMONS = {
    "chicken":  dict(model="P_EX350", kbj=None, call="252 253", body=None),
    "stitch":   dict(model=("fifth", "N_HB040_BTL"), kbj="0", call="252 253 254 255 256 257", body="0 201 202 205 206 231 241 242", flat2=True),
    "peterpan": dict(model="P_EX330", kbj=None, call="252 253 255 256", body=None),
    "tink":     dict(model="P_EX340", kbj="1", call="252", body="231 232"),
    "genie":    dict(model="P_AL010", kbj="1", call="252 253 255 257 259 261 263 265 267", body=None, genie=True),
}


def _summon(name):
    def run(ctx):
        c = SUMMONS[name]
        d = wd(ctx, "summon_" + name)
        o = lambda k: ctx.outp("forms/%s_%s.bin" % (name, k))
        if isinstance(c["model"], tuple):
            base = os.path.join(ctx.kh2, "kh2_fifth", "original", "obj", c["model"][1])
            mdl, mset = base + ".mdlx", base + ".mset"
        else:
            mdl, mset = c["model"], os.path.join(ctx.kh2, "kh2_sixth", "original", "obj", c["model"] + ".mset")
        env = {"SORABAKE_MODEL": mdl, "SORABAKE_KB_NOMESH": "1", "SORABAKE_FORM": name}
        if c["kbj"]:
            env["SORABAKE_KB_JOINT"] = c["kbj"]
        if isinstance(c["model"], tuple):
            env["SORABAKE_MSET"] = mset
        pose_slots = c["body"].split() if c["body"] else []
        model_out = o("model") if not c.get("genie") else os.path.join(d, "model_raw.bin")
        run_tool(ctx, "sorabake", "bake", [o("motion"), os.path.join(d, "params.h")], env)
        run_tool(ctx, "sorabake", "model", [model_out], env)
        run_tool(ctx, "sorabake", "hitbake", [o("hits")], env)
        run_tool(ctx, "sorabake", "pose", [o("pose")], env, extra=pose_slots)
        if c.get("genie"):
            out = o("model")
            ctx.py(os.path.join(BK, "genie_alt.py"), model_out, out + ".tmp")
            ctx.commit(out + ".tmp", out)
        flat = os.path.join(d, "flat.mset")
        ctx.py(os.path.join(BK, "flatten_summon_mset2.py" if c.get("flat2") else "flatten_summon_mset.py"), mset, flat, *c["call"].split())
        cenv = {"SORABAKE_MSET": flat, "SORABAKE_FORM": name + "call"}
        cf = lambda k: ctx.outp("forms/%scall_%s.bin" % (name, k))
        run_tool(ctx, "sorabake", "bake", [cf("motion"), os.path.join(d, "params_call.h")], cenv)
        run_tool(ctx, "sorabake", "pose", [cf("pose")], cenv, extra=c["call"].split())
    return run


def summon_outputs(n):
    return ["forms/%s_%s.bin" % (n, k) for k in ("model", "pose", "motion", "hits")] + ["forms/%scall_%s.bin" % (n, k) for k in ("pose", "motion")]


# ---------------------------------------------------------------- GMODHearts: Sora's world costumes (builder/costume/roster.py): one step each, optional
def _costume(key):
    def run(ctx):
        for body, out in zip(costumes.BODIES, costumes.outputs(key)):
            run_tool(ctx, "sorabake", "model", [ctx.outp(out)], costumes.body_env(key, body))
    return run


def _costume_kb(world):
    """his Keyblades in a world's colours: the base Sora model's step (_sora_model) with their other copies; only the Keyblades are used of it"""
    def run(ctx):
        run_tool(ctx, "sorabake", "model", [ctx.outp(p) for p in costumes.kb_outputs(world)], dict(SORA_ALT, **costumes.kb_env(world, alts(ctx)["A1"])))
    return run


def _costume_voice(key):
    def run(ctx):
        ctx.py(os.path.join(ctx.tools, "..", "costume", "voice.py"), "--kh2", ctx.kh2, "--out", os.path.dirname(ctx.outp(costumes.voice_outputs(key)[0])), "--key", key,
               *(["--vgmstream", ctx.cfg["vgmstream"]] if ctx.cfg.get("vgmstream") else []))
    return run


# ---------------------------------------------------------------- (s263) looks: another KH2 character's mesh rebound on Sora's skeleton
# (sorabake SORABAKE_REBIND, map files bakes/rebind_<id>.txt): base body only (no Drive Form files: a missing form file = that
# form stays Normal); the base Sora model env (Keyblade + alts) with the body mdlx swapped. Plays Sora's own sora_pose.bin.
LOOKS = {"rx": ("P_EX110", "rebind_rx.txt"),                                   # KH2 Roxas (his joints = Sora's: no warp)
         "ka": ("kh2_fifth/original/obj/N_EX560.mdlx", "rebind_ka.txt")}       # KH2 Kairi, pink dress (stretched to Sora's size)


def _looks(ctx):
    for o, (mdl, mp) in LOOKS.items():
        env = dict(SORA_ALT, SORABAKE_KB_ALT=alts(ctx)["A1"], SORABAKE_MSET="P_EX100",
                   SORABAKE_REBIND=os.path.join(BK, mp).replace("\\", "/"))
        env["SORABAKE_MODEL"] = os.path.join(ctx.kh2, mdl).replace("\\", "/") if "/" in mdl else mdl
        if "/" in mdl:
            ctx.need(env["SORABAKE_MODEL"])
        run_tool(ctx, "sorabake", "model", [ctx.outp("outfits/%s_sora_model.bin" % o)], env)


# ---------------------------------------------------------------- (s263) Green Tunic: base Sora's own model, body textures 0 + 1
# recoloured by bakes/tunic.py (numpy + Pillow of the kit python, IEEE basic float ops only). Base body only, as the looks.
def _tunic(ctx):
    src, rag, out = ctx.outp("sora_model.bin"), ctx.outp("ragmap/sora.bin"), ctx.outp("outfits/gt_sora_model.bin")
    ctx.need(src, rag)
    ctx.py(os.path.join(BK, "tunic.py"), src, rag, out + ".tmp")
    ctx.need(out + ".tmp")
    ctx.commit(out + ".tmp", out)


def _final(part):
    """Final Form exists in three generations that are ALL live: the old files (fps x2 bake, SORABAKE_FPSFIX=0), *_s91 (fps fix, the
    default of the merged tool) and the *_s92 hit files (INTERVAL + RADIUS + FBODY knobs); runtime/sora.c ffps_path() picks them.
    (s168) one step per generation (form_final = model + old, form_final_s91, form_final_s92): they run in parallel."""
    def run(ctx):
        d = wd(ctx, "form_final")
        o = lambda k: ctx.outp("forms/final_%s.bin" % k)
        if part == "old":
            old = dict(form_env("final"), SORABAKE_FPSFIX="0")
            run_tool(ctx, "sorabake", "model", [o("model")], form_env("final", model=True, ctx=ctx))
            run_tool(ctx, "sorabake", "bake", [o("motion"), os.path.join(d, "params_old.h")], old)
            run_tool(ctx, "sorabake", "pose", [o("pose")], old)
            run_tool(ctx, "sorabake", "hitbake", [o("hits_r")], old)
            run_tool(ctx, "sorabake", "hitbake", [o("hits_l")], dict(form_env("final", left=True), SORABAKE_FPSFIX="0"))
        elif part == "s91":
            new = form_env("final")
            km = kh2mot_env(ctx, FORMS["final"]["model"])   # (config pose = kh2; not the "old" generation: its x2 frame counts)
            run_tool(ctx, "sorabake", "bake", [o("motion_s91"), os.path.join(d, "params_s91.h")], new)
            run_tool(ctx, "sorabake", "pose", [o("pose_s91")], dict(new, **km))
            run_tool(ctx, "sorabake", "hitbake", [o("hits_r_s91")], dict(new, **km))
            run_tool(ctx, "sorabake", "hitbake", [o("hits_l_s91")], dict(form_env("final", left=True), **km))
        else:
            new = form_env("final")
            km = kh2mot_env(ctx, FORMS["final"]["model"])
            k92 = {"SORABAKE_HIT_INTERVAL": "1", "SORABAKE_HIT_RADIUS": "1", "SORABAKE_HIT_FBODY": "1"}
            run_tool(ctx, "sorabake", "hitbake", [o("hits_r_s92")], dict(new, **k92, **km))
            k92l = {"SORABAKE_HIT_INTERVAL": "1", "SORABAKE_HIT_RADIUS": "1"}   # the left blade file has NO FBODY (the body windows live in the right file only)
            run_tool(ctx, "sorabake", "hitbake", [o("hits_l_s92")], dict(form_env("final", left=True), **k92l, **km))
    return run


# ---------------------------------------------------------------- GMODHearts plan 3 (Organization XIII bosses): a boss of his own
# who there is: builder/boss/roster.py. Step boss_<name>: his AI bytes + tables (builder/boss/bossbake.py -> boss/<name>/<name>.json, ai.bdx; contract
# builder/gmod/bossdata.py) and his body (sorabake: model, skel, motion + pose of set 1 = <obj>.mset, or the row's `mset`; motion_2 + pose_2 of the hooked set 2 =
# <set2>.mset: its slots that differ from set 1; only a boss who has one). Built last by Build-KH2 ($Bosses): a failure is one WARNING line and
# costs only that boss. Boss objects outside kh2_sixth / kh2_first: sorabake (prebuilt in the kit) searches only those two but takes a full path
# (the boss spike's ACTOR_PKG): the row's pkg
BOSSES = roster.BOSSES
# plan 4 Task 7: capture_pose.bin = his capture entries (the motions his script puts the player into: Roxas DATA B_EX390.mset
# 252..256 AR10 / AR11 / AR12 / AR22 / AR20, nested BARs) on Sora's own skeleton, for Sora's models (builder/gmod/bosscap.py).
# Fix round 1 (M2): an extra, not a step output. If it fails, one "WARNING boss <name>: capture motions not baked" line and
# the boss is kept (Sora's models then get no capture sequence; the held fighter keeps his own motion, sh_anim.lua)
# D-BOSS-55: ally_<hand>_*.bin = the weapons of his own (Roxas: two Keyblades) as models of their own (they fight for Sora after The End), the same kind of extra
CONPOSES = os.path.join(os.path.dirname(sb.HERE), "gmod", "conposes.py")
BOSS_PY = os.path.join(os.path.dirname(sb.HERE), "boss")
DECK = os.path.join(os.path.dirname(sb.HERE), "deck")


def boss_outputs(name):
    return ["boss/%s/%s" % (name, f) for f in roster.outputs(name)]


def _constraints(ctx, who, pose, env):
    """D-BOSS-48: the motions of this pose bake that switch a constraint (ConstraintActivations: The End lets Sora's left hand go of the
    Keyblade; Roxas' own 140, 208, 210), posed again as KH2 does (builder/gmod/conposes.py into). OpenKH's motion code takes every constraint
    as always on. PC and disc builds alike: sorabake only, no KH2 exe. Not possible = one WARNING, the plain bake stays"""
    try:
        ctx.py(CONPOSES, "--sorabake", exe(ctx, "sorabake"), "--into", pose, "--mset", env["SORABAKE_MSET"], env=kenv(ctx, env))
    except (Exception, SystemExit) as e:
        ctx.log("WARNING %s: %s: constraint switches not posed (%s): those motions keep the plain bake's arms" % (who, os.path.basename(pose), e))


def _floating(ctx):
    """D-BOSS-89: KH2's Game Over motion of Sora, DATA obj/GAMEOVER.mset slot 252, entry 2 = "0010" (228 bones = his own body P_EX100): flattened as a
    boss's capture entries, posed on Sora's skeleton (no SORABAKE_MODEL = P_EX100). builder/gmod/floating.py makes the sequence of it"""
    src = os.path.join(ctx.kh2, "kh2_fifth", "original", "obj", "GAMEOVER.mset")
    ctx.need(src)
    flat, out = os.path.join(wd(ctx, "floating"), "flat.mset"), ctx.outp("floating_pose.bin")
    ctx.py(os.path.join(BK, "flatten_summon_mset.py"), src, flat, "252:2")
    env = {"SORABAKE_MSET": flat, "SORABAKE_FORM": "floating"}
    run_tool(ctx, "sorabake", "pose", [out], env, extra=["252"])
    _constraints(ctx, "floating", out, env)
    # the Roxas skin: KH2 has a Game Over motion of his own there (entry 14 = "0140": 229 bones = P_EX110, DATA). Only his hair and clothes are taken
    # of it (builder/gmod/roxas.py). An extra: without it one WARNING, they swing by physics as before
    rx, flat = ctx.outp("floating_roxas_pose.bin"), os.path.join(wd(ctx, "floating"), "flat_roxas.mset")
    if os.path.exists(rx):
        os.remove(rx)   # never an older bake's
    try:
        ctx.py(os.path.join(BK, "flatten_summon_mset.py"), src, flat, "252:14")
        env = dict(ROXAS, SORABAKE_MSET=flat, SORABAKE_FORM="floatingroxas")
        run_tool(ctx, "sorabake", "pose", [rx], env, extra=["252"])
        _constraints(ctx, "floating roxas", rx, env)
    except (Exception, SystemExit) as e:
        for f in (rx, rx + ".tmp"):
            if os.path.exists(f):
                os.remove(f)
        ctx.log("WARNING floating: Roxas' own motion not baked (%s): his hair and clothes do not move with it" % e)


def _leap(ctx):
    """D-TOWN-22: KH2's two motions with which Sora gets onto the tram of Tram Common, DATA obj/F_TT000.mset slots 252 (AX70) and 253 (AX71), entry 2 = "0010" (his own
    228 bones), flattened and posed as `floating`; the Keyblade's own half is 252's entry 6 ("0011"; 253 has none: its idle grip). builder/gmod/leap.py makes the
    sequences. Run only when the town's part of the build has fetched the file (tools/Build-KH2.ps1)"""
    src, w = os.path.join(ctx.kh2, "kh2_first", "original", "obj", "F_TT000.mset"), wd(ctx, "leap")
    ctx.need(src)
    kb = os.path.join(w, "blade.mset")
    ctx.py(os.path.join(BK, "flatten_summon_mset.py"), src, kb, "--into", os.path.join(ctx.kh2, "kh2_sixth", "original", "obj", "W_EX010.mset"), "252:6")

    def pose(flat, out, form, base, *entries):
        ctx.py(os.path.join(BK, "flatten_summon_mset.py"), src, flat, *entries)
        env = dict(base, SORABAKE_MSET=flat, SORABAKE_KB_MSET=kb, SORABAKE_FORM=form)
        run_tool(ctx, "sorabake", "pose", [out], env, extra=["252", "253"])
        _constraints(ctx, "leap", out, env)
    pose(os.path.join(w, "flat.mset"), ctx.outp("leap_pose.bin"), "leap", {}, "252:2", "253:2")
    # the Roxas skin: his own motions there (entry 14 = "0140"); only his hair and clothes are taken of them. An extra, as in `floating`
    rx = ctx.outp("leap_roxas_pose.bin")
    if os.path.exists(rx):
        os.remove(rx)   # never an older bake's
    try:
        pose(os.path.join(w, "flat_roxas.mset"), rx, "leaproxas", ROXAS, "252:14", "253:14")
    except (Exception, SystemExit) as e:
        for f in (rx, rx + ".tmp"):
            if os.path.exists(f):
                os.remove(f)
        ctx.log("WARNING leap: Roxas' own motions not baked (%s): his hair and clothes swing by physics in them" % e)


def _board(ctx):
    """KH2's skateboard (builder/deck): the 14 motions with Sora on it, flattened and posed as `floating` (his hands are empty: the Keyblade's bones keep its idle grip,
    builder/gmod/board.py makes nothing of them); the board's own 14 and its rest pose; what they say of sounds and his face. Without these there is no board.
    Each on its own, one line for what fails: the mesh and picture of each deck whose file is there (deck/pickdecks.py), Roxas' own motions, the sounds"""
    kh2, o = ctx.kh2.replace("\\", "/"), lambda k: ctx.outp("board/" + k)
    own, w = "%s/%s" % (kh2, deck.mset(deck.MSET)), wd(ctx, "board")
    ctx.need(own, "%s/%s" % (kh2, deck.mdlx("roxas")))
    os.makedirs(os.path.dirname(o("pose.bin")), exist_ok=True)
    for x in [os.path.basename(x) for x in deck.outputs() + deck.extras()]:   # never an older bake's
        for p in (o(x), o(x) + ".tmp"):
            if os.path.exists(p):
                os.remove(p)
    t = o("triggers.json")
    ctx.py(os.path.join(DECK, "motions.py"), "--mset", own, "--out", t + ".tmp")
    ctx.commit(t + ".tmp", t)

    def riders(src, entry, out, form, base):
        flat = os.path.join(w, form + ".mset")
        ctx.py(os.path.join(BK, "flatten_summon_mset.py"), src, flat, *["%d:%d" % (s, entry) for s in deck.SLOT.values()])
        env = dict(base, SORABAKE_MSET=flat, SORABAKE_FORM=form)
        run_tool(ctx, "sorabake", "pose", [out], env, extra=[str(s) for s in deck.SLOT.values()])
        _constraints(ctx, "board", out, env)

    def one(what, do, *outs):
        try:
            do()
        except (Exception, SystemExit) as e:
            for x in outs:
                for p in (o(x), o(x) + ".tmp"):
                    if os.path.exists(p):
                        os.remove(p)
            ctx.log("WARNING board: %s not baked (%s)" % (what, e))
    riders(own, 2, o("pose.bin"), "board", {})
    # KB_JOINT, KB_NOMESH: sorabake hangs W_EX010 on a hand bone of the body; the board has 8 bones (as _allies)
    env = {"SORABAKE_MODEL": "%s/%s" % (kh2, deck.mdlx("roxas")), "SORABAKE_MSET": own, "SORABAKE_KB_NOMESH": "1", "SORABAKE_KB_JOINT": "0", "SORABAKE_FORM": "boardown"}
    run_tool(ctx, "sorabake", "pose", [o("board_pose.bin")], env, extra=[str(deck.PARKED[1])] + [str(s - deck.OWN) for s in deck.SLOT.values()])
    run_tool(ctx, "sorabake", ["skel", env["SORABAKE_MODEL"]], [o("skel.txt")], env)
    for k in deck.DECKS:
        p = "%s/%s" % (kh2, deck.mdlx(k))
        if os.path.isfile(p):
            one("the deck " + k, lambda: run_tool(ctx, "sorabake", "model", [o(k + "_model.bin")], dict(env, SORABAKE_MODEL=p)), k + "_model.bin")   # noqa: B023 (called at once)
    one("Roxas' own motions", lambda: riders("%s/%s" % (kh2, deck.mset(deck.MSET_ROXAS)), 2, o("roxas_pose.bin"), "boardroxas", ROXAS), "roxas_pose.bin")
    if ctx.cfg.get("ps2_sfx") is not False:   # (-NoPS2Sfx)
        one("its sounds", lambda: ctx.py(os.path.join(DECK, "sounds.py"), "--kh2", ctx.kh2, "--out", os.path.dirname(t), "--triggers", t,
                                         *(["--ps2"] if ctx.cfg.get("source") == "ps2" else [])), "sounds.json")


def _gestures(ctx):
    """The gestures (builder/gesture): KH2's cutscene motions whose files are there (gesture/pickgestures.py), joined to one motion set and posed as `floating`, on Sora's
    own skeleton; his hands are empty (builder/gmod/gestures.py makes nothing of the Keyblade's bones)"""
    pose, heads = ctx.outp("gestures/pose.bin"), ctx.outp("gestures/motions.json")
    flat = os.path.join(wd(ctx, "gestures"), "flat.mset")
    os.makedirs(os.path.dirname(pose), exist_ok=True)
    for p in (pose, heads):   # never an older bake's
        if os.path.exists(p):
            os.remove(p)
    ctx.py(os.path.join(os.path.dirname(sb.HERE), "gesture", "join.py"), "--kh2", ctx.kh2, "--mset", flat, "--out", heads + ".tmp")
    with open(heads + ".tmp", encoding="ascii") as f:
        slots = [str(r["slot"]) for r in json.load(f)["motions"].values()]
    env = {"SORABAKE_MSET": flat, "SORABAKE_FORM": "gestures"}
    run_tool(ctx, "sorabake", "pose", [pose], env, extra=slots)
    _constraints(ctx, "gestures", pose, env)
    ctx.commit(heads + ".tmp", heads)


def _allies(ctx, name, rows, o):
    """the mesh, skeleton and poses of a boss's own weapons (<name>.json "ally": {hand: {model, motions}}), each from its own .mdlx / .mset"""
    for h, r in sorted(rows.items(), reverse=True):   # light, dark
        base = "%s/%s/original/obj/%s" % (ctx.kh2.replace("\\", "/"), roster.HANDS_PKG, r["model"])
        files = ["ally_%s_%s" % (h, f) for f in roster.ALLY_FILES]
        for f in files:
            if os.path.exists(o(f)):
                os.remove(o(f))   # never an older bake's
        # KB_JOINT: sorabake hangs W_EX010 on a hand bone of the body (178 of Sora's); these have 12 bones
        env = {"SORABAKE_MODEL": base + ".mdlx", "SORABAKE_MSET": base + ".mset", "SORABAKE_KB_NOMESH": "1", "SORABAKE_KB_JOINT": "0",
               "SORABAKE_FORM": "boss%sally%s" % (name, h)}
        try:
            run_tool(ctx, "sorabake", "model", [o(files[0])], env)
            run_tool(ctx, "sorabake", "pose", [o(files[1])], env, extra=sorted(r["motions"], key=int))
            run_tool(ctx, "sorabake", ["skel", env["SORABAKE_MODEL"]], [o(files[2])], env)
        except (Exception, SystemExit) as e:
            for f in files:
                for p in (o(f), o(f) + ".tmp"):
                    if os.path.exists(p):
                        os.remove(p)
            ctx.log("WARNING boss %s: his %s Keyblade not baked (%s): it does not fight for Sora after The End" % (name, h, e))


def _kin(ctx, name, rows, o):
    """the objects that his script makes and that have motions of their own (<name>.json "kin"; Saix's claymore), each from its own .mdlx / .mset: roots, poses, body, and Sora's
    halves in those motions on Sora's skeleton, as a boss's own. He is not there without them: they fight as he does"""
    b = BOSSES[name]
    for n, r in sorted(rows.items()):
        base = "%s/%s/original/obj/" % (ctx.kh2.replace("\\", "/"), b.pkg)
        env = {"SORABAKE_MODEL": base + r["model"] + ".mdlx", "SORABAKE_MSET": base + roster.KIN[r["model"]].mset + ".mset", "SORABAKE_KB_NOMESH": "1", "SORABAKE_KB_JOINT": "0",
               "SORABAKE_FORM": "boss%skin%s" % (name, n)}
        motion, pose, model, skel, cap, way = (o("kin_%s_%s" % (n, f)) for f in roster.KIN_FILES)
        run_tool(ctx, "sorabake", "bake", [motion, os.path.join(wd(ctx, "boss_" + name), "params_%s.h" % n)], env)
        run_tool(ctx, "sorabake", "pose", [pose], env, extra=sorted(r["motions"], key=int))
        run_tool(ctx, "sorabake", "model", [model], env)
        run_tool(ctx, "sorabake", ["skel", env["SORABAKE_MODEL"]], [skel], env)
        slots = sorted(r["captures"], key=int)
        flat = os.path.join(wd(ctx, "boss_" + name), "capture_%s.mset" % n)
        ctx.py(os.path.join(BK, "flatten_summon_mset.py"), env["SORABAKE_MSET"], flat, *slots)
        env = {"SORABAKE_MSET": flat, "SORABAKE_FORM": "boss%skin%scap" % (name, n)}
        run_tool(ctx, "sorabake", "pose", [cap], env, extra=slots)
        _constraints(ctx, "boss %s %s" % (name, n), cap, env)
        run_tool(ctx, "sorabake", "bake", [way, os.path.join(wd(ctx, "boss_" + name), "params_cap_%s.h" % n)], env)


def _boss(name):
    def run(ctx):
        import json
        b = BOSSES[name]
        o = lambda k: ctx.outp("boss/%s/%s" % (name, k))   # noqa: E731
        base = "%s/%s/original/obj/" % (ctx.kh2.replace("\\", "/"), b.pkg)
        js, bdx = o(name + ".json"), o("ai.bdx")
        os.makedirs(os.path.dirname(js), exist_ok=True)
        w = wd(ctx, "boss_" + name)
        longer = os.path.join(w, "scenes.mset")   # his motions and those of his arrival and farewell (boss/scenes.py), when he has them
        ctx.py(os.path.join(BOSS_PY, "bossbake.py"), "--boss", name, "--kh2", ctx.kh2, "--pkg", b.pkg, "--json", js + ".tmp", "--bdx", bdx + ".tmp", "--mset", longer)
        ctx.commit(js + ".tmp", js)
        ctx.commit(bdx + ".tmp", bdx)
        with open(js, encoding="utf-8") as f:
            t = json.load(f)
        slots1 = sorted(int(s) for s in t["motions"])
        env = {"SORABAKE_MODEL": base + b.obj + ".mdlx", "SORABAKE_MSET": longer if os.path.isfile(longer) else base + roster.mset(b) + ".mset",
               "SORABAKE_KB_NOMESH": "1", "SORABAKE_FORM": "boss" + name}
        if roster.is_mob(name):
            env["SORABAKE_KB_JOINT"] = "0"   # sorabake hangs W_EX010 on a hand bone of the body (178 of Sora's): a Shadow has 74 (as _allies)
        run_tool(ctx, "sorabake", "bake", [o("motion.bin"), os.path.join(w, "params.h")], env)
        run_tool(ctx, "sorabake", "model", [o("model.bin")], env)
        run_tool(ctx, "sorabake", "pose", [o("pose.bin")], env, extra=[str(s) for s in slots1])
        _constraints(ctx, "boss " + name, o("pose.bin"), env)
        run_tool(ctx, "sorabake", ["skel", env["SORABAKE_MODEL"]], [o("skel.txt")], env)
        if b.set2:
            slots2 = sorted(int(s) for s, r in t["motion_sets"][str(b.hook)].items() if not r.get("same"))
            env2 = dict(env, SORABAKE_MSET=base + b.set2 + ".mset")
            run_tool(ctx, "sorabake", "bake", [o("motion_2.bin"), os.path.join(w, "params_2.h")], env2)
            run_tool(ctx, "sorabake", "pose", [o("pose_2.bin")], env2, extra=[str(s) for s in slots2])
            _constraints(ctx, "boss " + name, o("pose_2.bin"), env2)
        _kin(ctx, name, t.get("kin", {}), o)
        # plan 4 Task 7: the capture entries, flattened as the summons' call motions (the first non-empty inner motion: "0010",
        # the one with the triggers; GUESS-light, as builder/boss/bossbake.py capture_rows), then posed on Sora's skeleton: no
        # SORABAKE_MODEL = sorabake's own P_EX100 (as sora_pose.bin); no kh2mot graft (its slots are Sora's own mset's), _constraints instead
        caps = sorted(int(s) for s in t.get("captures", {}))
        flat, cap = os.path.join(w, "capture.mset"), o("capture_pose.bin")
        for f in (cap, o("capture_motion.bin")):
            if os.path.exists(f):
                os.remove(f)   # never an older bake's next to this one
        if not caps and (roster.is_mob(name) or not b.holds):
            _allies(ctx, name, t.get("ally", {}), o)
            return   # nobody holds Sora (the Shadow), or only what he makes does (Saix); the flattener would take 252 and 253
        try:
            ctx.py(os.path.join(BK, "flatten_summon_mset.py"), env["SORABAKE_MSET"], flat, *[str(s) for s in caps])
            env3 = {"SORABAKE_MSET": flat, "SORABAKE_FORM": "boss" + name + "cap"}
            half = {**b.blade, **b.keyhalf}
            if half:   # the Keyblade's own half of them (Axel: Sora throws it), in a copy of its motion file: sorabake needs its idle too
                kb = os.path.join(w, "capture_blade.mset")
                ctx.py(os.path.join(BK, "flatten_summon_mset.py"), env["SORABAKE_MSET"], kb, "--into",
                       "%s/kh2_sixth/original/obj/W_EX010.mset" % ctx.kh2.replace("\\", "/"), *["%d:%d" % x for x in sorted(half.items())])
                env3["SORABAKE_KB_MSET"] = kb
            run_tool(ctx, "sorabake", "pose", [cap], env3, extra=[str(s) for s in caps])
            _constraints(ctx, "boss " + name, cap, env3)
            if roster.chain(b) or b.capture_roots:   # where Sora's root goes in them
                run_tool(ctx, "sorabake", "bake", [o("capture_motion.bin"), os.path.join(w, "params_cap.h")], env3)
        except (Exception, SystemExit) as e:   # M2: costs only the capture motions
            if roster.chain(b):
                raise   # nobody could beat him without them: no such boss in this build
            for f in (cap, cap + ".tmp") + ((o("capture_motion.bin"), o("capture_motion.bin") + ".tmp") if roster.is_mob(name) else ()):
                if os.path.exists(f):
                    os.remove(f)
            ctx.log("WARNING %s %s: capture motions not baked (%s): Sora's models get no capture sequence" % ("enemy" if roster.is_mob(name) else "boss", name, e))
        _allies(ctx, name, t.get("ally", {}), o)
    return run


# (GmodSora) steps dusk_kh2mot and gameover are dropped (no skkm in GMod; the Game Over motion: step floating; builder/sorabuild/COPIED_FROM.txt).
# Dusklight Hearts keeps only the steps its targets need (builder/README.md). The three summon steps stay because the fx/sfx
# chain (fxsfx_sumdata, sounds_mine) reads their motions; their forms/*.bin outputs are not targets.
KEEP_SUMMONS = ("genie", "peterpan", "tink")

STEPS = [
    Step("cs_build", _cs_build, work_outputs=["cs/%s/%s%s" % (t, t, sb.EXE) for t in CS_TOOLS]),
    Step("sora_model", _sora_model, outputs=["sora_model.bin"], deps=["cs_build"]),
    Step("kh2mot", _kh2mot, work_outputs=["kh2mot_mode.txt"]),
    Step("sora_base", _sora_base, work_outputs=["bakes/sora_base/motion.bin", "bakes/sora_base/pose.bin"], deps=["cs_build", "kh2mot"]),
    Step("sora_hits", _sora_hits, outputs=["sora_hits.bin"], deps=["cs_build", "kh2mot", "trinity"]),
    Step("lim133", _lim133, work_outputs=["bakes/s133/%s_%s.bin" % (n, k) for n in ("sora", "goofy", "donald") for k in ("motion", "pose")],
         deps=["cs_build"]),
    Step("knock149", _knock149, work_outputs=["bakes/s149/%s_%s.bin" % (n, k) for n in ("sora", "goofy") for k in ("motion", "pose")],
         deps=["cs_build", "lim133"]),
    Step("chest", _chest, work_outputs=["bakes/chest/sora_motion.bin", "bakes/chest/sora_pose.bin"], deps=["cs_build"]),
    Step("trinity", _trinity, work_outputs=["bakes/trinity/sora_%s.bin" % k for k in ("motion", "pose", "hits")], deps=["cs_build"]),
    Step("sora_mp", _sora_mp, outputs=["sora_motion.bin", "sora_pose.bin"], deps=["sora_base", "lim133", "knock149", "chest", "trinity"]),
    # GMODHearts drive task 1: Valor Form (body P_EX100_BTLF, two Keyblade chains; outputs forms/valor_*.bin)
    Step("form_valor", _form("valor", "lr"), outputs=form_outputs("valor", "lr"), deps=["cs_build", "kh2mot"]),
    # GMODHearts master task 2: Master Form (body P_EX100_TRIF, two Keyblade chains, D334's body windows in hits_r)
    Step("form_master", _form("master", "lr_fbody"), outputs=form_outputs("master", "lr_fbody"), deps=["cs_build", "kh2mot"]),
    # GMODHearts wisdom task 1: Wisdom Form (body P_EX100_MAGF, one Keyblade chain, no hit window: it shoots)
    Step("form_wisdom", _form("wisdom", None), outputs=form_outputs("wisdom", None), deps=["cs_build", "kh2mot"]),
    # GMODHearts limit task 1: Limit Form (body P_EX100_KH1F, one Keyblade chain; hits also holds K304's body window)
    Step("form_limit", _form("limit", "single"), outputs=form_outputs("limit", "single"), deps=["cs_build", "kh2mot"]),
    # GMODHearts final task 1: Final Form (body P_EX100_ULTF, two Keyblade chains, E303's body windows in hits_r) at 60 / fps. The copied
    # _final(part) (three Dusklight generations, one with x2 frame counts) stays unregistered
    Step("form_final", _form("final", "lr_fbody"), outputs=form_outputs("final", "lr_fbody"), deps=["cs_build", "kh2mot"]),
    # GMODHearts anti task 1b: Anti Form (body P_EX100_HTLF, an unused Keyblade chain without a mesh, his own hit shapes)
    Step("form_anti", _form_anti, outputs=form_outputs("anti", None) + ["forms/anti_bodyvol.json"], deps=["cs_build", "kh2mot"]),
    Step("form_roxas", _form_roxas, outputs=["forms/roxas_model.bin", "forms/roxas_pose.bin"], deps=["cs_build"]),
    # D-BOSS-89: KH2's Game Over motion (Sora floats where he died)
    Step("floating", _floating, outputs=["floating_pose.bin"], deps=["cs_build"]),
    # D-TOWN-22: onto the tram of Tram Common; only when the town has fetched its file
    Step("leap", _leap, outputs=["leap_pose.bin"], deps=["cs_build"]),
    # KH2's skateboard (builder/deck)
    Step("board", _board, outputs=deck.outputs(), deps=["cs_build"]),
    # the gestures (builder/gesture)
    Step("gestures", _gestures, outputs=gesture.OUTPUTS, deps=["cs_build"]),
    # GMODHearts plan 3 Task 1: the bosses (builder/boss/roster.py: AI bytes, motion sets, tables, body)
] + [Step(("mob_" if roster.is_mob(n) else "boss_") + n, _boss(n), outputs=boss_outputs(n), deps=["cs_build"]) for n in BOSSES   # (mob_: tools/Setup.ps1 says "Data <name> ready" for boss_)
] + [Step("costume_" + k, _costume(k), outputs=costumes.outputs(k), deps=["cs_build"]) for k in costumes.KEYS
] + [Step("costume_kb_" + w, _costume_kb(w), outputs=costumes.kb_outputs(w), deps=["cs_build"]) for w in costumes.WORLDS
] + [Step("costume_voice_" + k, _costume_voice(k), outputs=costumes.voice_outputs(k), deps=["cs_build"]) for k in costumes.VOICE
] + [Step("summon_" + n, _summon(n), outputs=summon_outputs(n), deps=["cs_build"]) for n in KEEP_SUMMONS]
next(st for st in STEPS if st.name == "kh2mot").stale = _kh2mot_stale   # (config pose / kh2mot sources / exe changed: re-run + its dependents)
