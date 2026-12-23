"""KH2's Game Over motion as a sequence of Sora's own models: he floats where he died (D-BOSS-89; addon core/floating.lua).

DATA obj/GAMEOVER.mset (kh2_fifth; PC and PS2 disc the same bytes): its slot 252 ("AK10", a nested BAR) holds one motion a skeleton, "0010" = Sora's
228 bones, 300 GFR, a loop. Build-KH2 step `floating` (builder/sorabuild/steps/bakes.py) poses it -> out/floating_pose.bin, an SKRP like
sora_pose.bin with that slot alone. His hands are empty there (PUBLIC, a recorded Game Over screen), so the Keyblade's bones, for which the file has
nothing, are held still on his palm.

Optional: a bake without the file, posed on another skeleton or without the slot = one WARNING line and no sequence; a dead Sora then falls as GMod's
ragdoll, as before. The Drive forms need none: a form is gone at his death. The Roxas skin plays Sora's sequences.
"""
import os
import struct

import numpy as np

from . import skrp

POSE, SLOT, NAME = "floating_pose.bin", 252, "floating"
ROXAS_POSE, ROXAS_NAME = "floating_roxas_pose.bin", "floating_rx"   # his own motion there (229 bones, "0140"); the name is only for his face
N_BODY, PALM = 228, 178   # Sora's body bones; the bone the Keyblade hangs on (sorabake)
# DATA their range triggers 23: picture script 87 all through, Roxas' own motion 10 (builder/gmod/face.py; cl_float.lua asks for his row)
FACE = {NAME: [(0, 300, 87)], ROXAS_NAME: [(0, 300, 10)]}


def path(bake):
    return os.path.join(bake, "out", POSE)


def sequences(bake, n_bones, log=print, n_body=N_BODY, palm=PALM):
    """{NAME: (poses, n_bones, 4, 4) column-form model matrices} | {}"""
    p, why = path(bake), None
    if not os.path.isfile(p):
        why = f"no {p} (a bake from before D-BOSS-89: run Build-KH2 again)"
    else:
        try:
            pose = skrp.Pose(p)
            if pose.n_bones != n_bones:
                why = f"{p} has {pose.n_bones} bones, Sora's pose {n_bones}"
            elif SLOT not in pose.dir:
                why = f"{p} lacks slot {SLOT}"
            else:
                fr = np.array(pose.slot(SLOT))
                fr[:, n_body:] = fr[:, palm][:, None] @ (np.linalg.inv(fr[0, palm]) @ fr[0, n_body:])[None]
        except (ValueError, struct.error, IndexError, np.linalg.LinAlgError) as e:   # cut off or damaged: never the whole convert
            why = f"{p} cannot be read ({e}; run Build-KH2 again)"
    if why:
        log(f"WARNING floating: {why}: a dead Sora falls as a ragdoll")
        return {}
    log(f"floating: sequence {NAME} ({len(fr)} poses)")
    return {NAME: fr}


def faces(bake):
    """{sequence: [(a, b, script)]} for the face table; none without the sequence"""
    return dict(FACE) if os.path.isfile(path(bake)) else {}


def roxas_pose(bake, n_bones, log=print):
    """(poses, his bones, 4, 4) of Roxas' own Game Over motion for his hair and clothes (compile.roxas_moves) | None: a bake without it (one line),
    a damaged file or another skeleton (one WARNING)"""
    p = os.path.join(bake, "out", ROXAS_POSE)
    if not os.path.isfile(p):
        log(f"roxas: no {p}: his hair and clothes only swing while he floats (run Setup again)")
        return None
    try:
        pose = skrp.Pose(p)
        if pose.n_bones >= n_bones and SLOT in pose.dir:
            return np.array(pose.slot(SLOT))
        why = f"{pose.n_bones} bones, slots {sorted(pose.dir)}"
    except (ValueError, struct.error, IndexError) as e:
        why = str(e)
    log(f"WARNING roxas: {p} is not his floating motion ({why}): his hair and clothes only swing there")
    return None
