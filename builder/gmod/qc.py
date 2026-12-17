"""QC text for one studiomdl model: reference mesh + the six motion sequences, each in three cross-fade variants."""

LOOP = {"idle", "walk", "run", "bidle", "bwalk", "brun", "nwalk", "nrun"}   # DATA KH2 notes §29: field idle / walk / run
                                 # (and s7: their battle variants, mset slots 0 / 4 / 8) loop whole; jump, fall,
                                 # land loop from a later frame (8 / 12 / -), which a Source sequence cannot: compiled to
                                 # play once, the Lua glue drives the cycle and wraps to the loop frame (Task 13). Phase 2: roll, flinch_*, airflinch_*,
                                 # blow_*, guard / reflect (guard plan task 2), and phase 3's a300-a304 / a330-a333 (Ref 29) too are once-through (blow_f loops from GFR 8, blow_b from 6: core/animpick.lua)
# KH2's cross-fades in GFR (EXE: <= 2 = a cut; EXE 8, EXE 16; core/animpick.lua).
# Source fades a sequence change over min(old fade-out, new fade-in) (CSequenceTransitioner), so every sequence fades out
# over the longest and the new motion's variant sets the length: "<name>" = a cut (snap), "<name>_b8" / "<name>_b16".
BLENDS = (8, 16)
FADEOUT = max(BLENDS) / 60.0


def text(modelname, ref_smd, seqs, keep=(), cdmaterials="models/kh2sora/", surfaceprop="flesh", phys=None,
         attachments=()):
    """seqs = [(name, smd path)] in order; the first one is the model's default (idle). keep = bone names marked
    $bonemerge: studiomdl drops a bone with no vertices of its own (e.g. palm 178 once the fingers are a part) unless so.
    attachments = [(name, bone, x, y, z)] -> $attachment lines (offset in the bone's frame, no rotation)"""
    out = [f'$modelname "{modelname}"', f'$cdmaterials "{cdmaterials}"', f'$surfaceprop "{surfaceprop}"',
           '$illumposition 0 0 32', f'$body "body" "{ref_smd}"']
    out += [f'$bonemerge "{b}"' for b in keep]
    out += [f'$attachment "{n}" "{b}" {x:g} {y:g} {z:g} rotate 0 0 0' for n, b, x, y, z in attachments]
    if phys is not None:      # the $collisionjoints block (phys.qc_block), verbatim
        out.append(phys.rstrip("\n"))
    for name, path in seqs:
        out.append(f'$animation "a_{name}" "{path}" fps 60{" loop" if name in LOOP else ""}')
    for name, _ in seqs:
        out.append(f'$sequence "{name}" "a_{name}" snap fadeout {FADEOUT:.6f}')
    for b in BLENDS:
        for name, _ in seqs:
            out.append(f'$sequence "{name}_b{b}" "a_{name}" fadein {b / 60.0:.6f} fadeout {FADEOUT:.6f}')
    return "\n".join(out) + "\n"
