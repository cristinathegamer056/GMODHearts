"""Group fx, trimmed for GmodSora (builder/sorabuild/COPIED_FROM.txt): only step fx_trigjson.

GmodSora builds no fx.bin / sfx.bin. fx_trigjson stays because sounds_mine (steps/sounds.py) reads its trig_*.json:
the sound miner runs the sfx tools of fx/ on silent wavs to learn which KH2 sounds they ask for. The rest of the
Dusklight fx chain (fx_base .. sfx_final, sfx_extra_se500) is left out.

Original docstring (Dusklight Hearts):
Group fx: data/fx/fx.bin, data/sfx/sfx.bin, data/sfx/extra/se/se000/025.wav.

Both packs are ONE full bake plus a chain of appends; the ORDER of the chain is the element / sound order of the live
files (multiplayer sends pack indexes), so the dependencies below are the exact install order of the mod's history
(recon/S153_FI_HELPER_FX.md sections 1 and 2).  The running pack of each chain lives in work/fxchain/fx.bin and
work/fxchain/sfx.bin; every step reads it, writes <name>.new and renames it over (atomic, no backups, no size guards).

Inputs: the PHH 0.4.8 cache (ctx.fxcache), KH2 extract (ctx.kh2, for PRIZE.mdlx, the F_TT010 skateboard SCD, se500.win32.scd and
the four sorabake trig JSONs) and the baked summon motions forms/{peterpan,tink,genie}[call]_motion.bin that the bakes
group puts into ctx.out (needed by fxsfx_sumdata only).  Tools: tools/sorabuild/fx/*.py (paths come in as arguments or SB_* env).
"""
import os
import shutil
import sys
import sb
from sb import Step

FXD = "fx"  # tools dir below ctx.tools
CHAIN_FX = "fxchain/fx.bin"
CHAIN_SFX = "fxchain/sfx.bin"
TRIG = ["W_EX010_RX", "W_EX200", "P_EX110", "P_EX200"]
PARTY_TRIG = ["W_EH000", "W_HE000", "W_MU000", "W_AL000", "W_CA000"]  # (s223 rikufx: the stand-ins' weapon msets, fx_party's trail windows)
TRIG = TRIG + PARTY_TRIG
SUMMON_MOTIONS = ["peterpan", "tink", "genie"]
CAP32 = (1 << 32) - 1


def T(ctx, name):
    return os.path.join(ctx.tools, FXD, name)


def envs(ctx):
    """The paths every tool of the group needs (the tools read these SB_* variables)."""
    return {
        "SB_FXCACHE": ctx.fxcache,
        "SB_FXDIR": ctx.fxdir(),  # (s161) kh2_fx.bin / kh2_fx.json: work/fxrec/out ("fx": "fxrec") or the PHH cache
        "SB_KH2": ctx.kh2,
        "SB_TRIGDIR": ctx.workp("fxtrig/x")[:-2],
        "SB_EXTRA": ctx.workp("fxextra/x")[:-2],
        "SB_SUMDATA": ctx.workp("fxsumdata/x")[:-2],
        **ctx.snd_env(),  # (s156) "sounds": "recipe" -> SB_SNDROOT = work/sounds (sndsrc.py)
    }


def disk(ctx):
    free = shutil.disk_usage(ctx.work).free / 2**30
    ctx.log("free disk on the work drive: %.1f GiB" % free)


def cur_fx(ctx):
    return ctx.workp(CHAIN_FX)


def cur_sfx(ctx):
    return ctx.workp(CHAIN_SFX)


def swap(ctx, new, cur):
    """new pack -> running pack (atomic); the size check of the 4 GiB uint32 offset cap."""
    ctx.need(new)
    if os.path.getsize(new) > CAP32:
        raise SystemExit("[sorabuild] %s: %s passes the uint32 cap" % (ctx.step, new))
    os.replace(new, cur)
    ctx.log("%s now %d B" % (os.path.basename(cur), os.path.getsize(cur)))
    disk(ctx)


def tmpdir(ctx, name):
    d = ctx.workp("fxtmp/%s/x" % name)[:-1]
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d, exist_ok=True)
    return d


# ------------------------------------------------------------------------------------------------- bake inputs
def trigjson(ctx):
    """The four trig_*.json (mset frame / range triggers): built by a small C# tool (= sorabake `trigjson`)."""
    src = ctx.workp("fxtrigjson_src/x")[:-1]
    build = ctx.workp("fxtrigjson_build/x")[:-1]
    if not sb.take_kit_tool(ctx, "trigjson", build):  # (s168) friend kit: prebuilt, else build it here
        shutil.rmtree(src, ignore_errors=True)
        os.makedirs(src)
        for f in ("trigjson.csproj", "Program.cs"):
            ctx.copy(os.path.join(ctx.tools, FXD, "trigjson", f), os.path.join(src, f))
        ctx.run([ctx.dotnet, "build", "-c", "Release", "-o", build, "-p:OpenKhDir=" + ctx.openkh,
                 os.path.join(src, "trigjson.csproj")], cwd=src)
    exe = os.path.join(build, "trigjson" + sb.EXE)
    for n in TRIG:
        ctx.run([exe, ctx.kh2, n, ctx.workp("fxtrig/trig_%s.json" % n)])
    shutil.rmtree(src, ignore_errors=True)


STEPS = [
    # bake inputs nobody scripted before
    Step("fx_trigjson", trigjson, work_outputs=["fxtrig/trig_%s.json" % n for n in TRIG]),
]
