"""Group gmod (GmodSora, ours, not copied from Dusklight): extra outputs the Garry's Mod conversion reads.

  gmod_skel   <out>/skel.txt = `sorabake skel P_EX100 <file>`: every bone of Sora's body model (idx, parent, depth, kids,
              influences, bind world position in KH2 cm), read from the player's own P_EX100.mdlx.
              First line "# P_EX100: <n> bones. ...", then one line per bone.
  gmod_bodyvol <out>/sora_bodyvol.json = builder/gmod/bodyvol.py over `sorabake colrows` + `sorabake bodywins` (ground
              abilities stage B): P_EX100.mdlx's collision rows (attack shapes) and P_EX100.mset's own range-10 hit windows.
"""
import os

import sb
from sb import Step

SKEL_MODEL = "P_EX100"   # Sora's body model (DATA kh2_sixth/original/obj/P_EX100.mdlx)


def _skel(ctx):
    exe = os.path.join(ctx.work, "cs", "sorabake", "sorabake" + sb.EXE)   # put there by step cs_build (the kit's prebuilt tool)
    out = ctx.outp("skel.txt")
    ctx.run([exe, "skel", SKEL_MODEL, out + ".tmp"], cwd=os.path.dirname(out), env={"SORABAKE_KH2": ctx.kh2})
    ctx.need(out + ".tmp")
    with open(out + ".tmp", encoding="utf-8") as f:
        head = f.readline()
    if not head.startswith("# %s: " % SKEL_MODEL):
        raise SystemExit("[sorabuild] gmod_skel: unexpected first line %r" % head)
    ctx.commit(out + ".tmp", out)


BODYVOL_PY = os.path.join(os.path.dirname(sb.HERE), "gmod", "bodyvol.py")   # builder/gmod/bodyvol.py (stdlib only)


def _bodyvol(ctx):
    exe = os.path.join(ctx.work, "cs", "sorabake", "sorabake" + sb.EXE)   # put there by step cs_build (the kit's prebuilt tool)
    out = ctx.outp("sora_bodyvol.json")
    ctx.py(BODYVOL_PY, exe, out + ".tmp", SKEL_MODEL, cwd=os.path.dirname(out), env={"SORABAKE_KH2": ctx.kh2})
    ctx.need(out + ".tmp")
    ctx.commit(out + ".tmp", out)


STEPS = [Step("gmod_skel", _skel, outputs=["skel.txt"], deps=["cs_build"]),
         Step("gmod_bodyvol", _bodyvol, outputs=["sora_bodyvol.json"], deps=["cs_build"])]
