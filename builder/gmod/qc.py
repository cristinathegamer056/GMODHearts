"""QC text for one studiomdl model: reference mesh + the six motion sequences, each in three cross-fade variants."""
from deck import roster as deck   # (builder/ is on sys.path)
from gesture import roster as gesture

LOOP = {"idle", "walk", "run", "bidle", "bwalk", "brun", "nwalk", "nrun", "floating", *deck.WHOLE, *gesture.LOOPS}   # DATA KH2 notes §29: field idle / walk / run
                                 # (and s7: their battle variants, mset slots 0 / 4 / 8) loop whole; jump, fall,
                                 # land loop from a later frame (8 / 12 / -), which a Source sequence cannot: compiled to
                                 # play once, the Lua glue drives the cycle and wraps to the loop frame (Task 13). Phase 2: roll, flinch_*, airflinch_*,
                                 # blow_*, guard / reflect (guard plan task 2), and phase 3's a300-a304 / a330-a333 (Ref 29) too are once-through (blow_f loops from GFR 8, blow_b from 6: core/animpick.lua)
# KH2's cross-fades in GFR (EXE: <= 2 = a cut; EXE 8, EXE 16; core/animpick.lua).
# Source fades a sequence change over min(old fade-out, new fade-in) (CSequenceTransitioner), so every sequence fades out
# over the longest and the new motion's variant sets the length: "<name>" = a cut (snap), "<name>_b8" / "<name>_b16".
BLENDS = (8, 16)
QUICK = 4                 # only for the names a model asks it for ("<name>_b4"): the skateboard's (EXE)
FADEOUT = max(BLENDS) / 60.0


def text(modelname, ref_smd, seqs, keep=(), cdmaterials="models/kh2sora/", surfaceprop="flesh", phys=None,
         attachments=(), bodygroups=(), sectionframes=None, quick=(), body_off=False):
    """seqs = [(name, smd path)] in order; the first one is the model's default (idle). keep = bone names marked
    $bonemerge: studiomdl drops a bone with no vertices of its own (e.g. palm 178 once the fingers are a part) unless so.
    attachments = [(name, bone, x, y, z)] -> $attachment lines (offset in the bone's frame, no rotation).
    bodygroups = [(name, smd)] -> `$bodygroup name { studio smd; blank }` (0 = shown, 1 = off; plan 3 Task 2: a part KH2 scales to zero).
    body_off: the body is such a bodygroup itself, the first one ("body", number 0): it can go too.
    sectionframes = (n, min) -> `$sectionframes n min`: animations over `min` frames are cut in sections of n (studiomdl stores a
    bone that stands still through a section as half floats: 0.5 unit steps past 512 units; plan 3 Task 2, Roxas' p242 root at
    1077 units). quick = names that get QUICK too. GMod's studiomdl wants both numbers ("Line .. is incomplete" with one)"""
    out = [f'$modelname "{modelname}"', f'$cdmaterials "{cdmaterials}"', f'$surfaceprop "{surfaceprop}"',
           '$illumposition 0 0 32', f'$bodygroup "body"\n{{\n\tstudio "{ref_smd}"\n\tblank\n}}' if body_off else f'$body "body" "{ref_smd}"']
    out += [f'$bodygroup "{n}"\n{{\n\tstudio "{p}"\n\tblank\n}}' for n, p in bodygroups]
    out += [f'$bonemerge "{b}"' for b in keep]
    if sectionframes is not None:
        out.append(f"$sectionframes {int(sectionframes[0])} {int(sectionframes[1])}")
    out += [f'$attachment "{n}" "{b}" {x:g} {y:g} {z:g} rotate 0 0 0' for n, b, x, y, z in attachments]
    if phys is not None:      # the $collisionjoints block (phys.qc_block), verbatim
        out.append(phys.rstrip("\n"))
    for name, path in seqs:
        out.append(f'$animation "a_{name}" "{path}" fps {30 if name.startswith(gesture.PREFIX) else 60}{" loop" if name in LOOP else ""}')   # (gestures.py halved)
    for name, _ in seqs:
        out.append(f'$sequence "{name}" "a_{name}" snap fadeout {FADEOUT:.6f}')
    for b in (QUICK, *BLENDS):
        for name, _ in seqs:
            if b == QUICK and name not in quick:
                continue
            out.append(f'$sequence "{name}_b{b}" "a_{name}" fadein {b / 60.0:.6f} fadeout {FADEOUT:.6f}')
    return "\n".join(out) + "\n"
