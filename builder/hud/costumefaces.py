"""KH2's HP-gauge portraits of Sora's world costumes, his and each Drive Form's (costume/roster.py), from the costumes' own effect archives (entry 'face').

  bake(kh2, <hud bake folder>) -> <hud>/costume/<key>.json + <key>_<n>.png     run by hudbake.py, after everything else of the HUD
      {v, key, sheets{face, face_valor ..}, seqs{the same}}, shaped as in hud.json; bodies with the same pixels share one picture
Optional as a whole and one by one: a body without its files shows normal Sora's portrait of that form (addon .. cl_hud.lua).
"""
import hashlib
import json
import os

from costume import roster

DIR = "costume"
OBJ = "kh2_sixth/original/obj/"


def _hd():
    """{archive's name: its HD picture} from the list of the costumes' files"""
    with open(os.path.join(os.path.dirname(os.path.abspath(roster.__file__)), "kh2_costumes.json"), encoding="utf-8") as f:
        return {r[0].split("/")[-2]: r[0] for r in json.load(f)["files"] if r[0].endswith(".dds")}


def files(key):
    """{"face" | "face_<form>": (archive, HD picture)}"""
    hd = _hd()
    out = {}
    for body, s in roster.BODIES.items():
        a = "P_EX100_%s%s.a.us" % (key.upper(), s)
        out["face" if body == "sora" else "face_" + body] = (OBJ + a, hd[a])
    return out


def bake(kh2, out, ps2=False, faces=None):
    """-> {key: how many portraits}; one line for the whole"""
    from hud import hudbake   # (it runs this; the build starts it as a program)
    done = {}
    for key in roster.KEYS:
        sheets, seqs, owner = {}, {}, {}
        for name, (rel, hd) in files(key).items():
            if not os.path.isfile(os.path.join(kh2, rel)):
                continue
            os.makedirs(os.path.join(out, DIR), exist_ok=True)
            tmp = os.path.join(out, DIR, "new.png")
            try:
                try:
                    row, seq = hudbake._actor_face(kh2, rel, hd, tmp, name, ps2, faces)
                except (OSError, ValueError, KeyError):
                    if not faces:
                        raise
                    row, seq = hudbake._actor_face(kh2, rel, hd, tmp, name, ps2)   # the player's PC copy does not fit: the disc's own
                with open(tmp, "rb") as f:
                    sha = hashlib.sha256(f.read()).hexdigest()
                if sha not in owner:
                    owner[sha] = "%s_%d.png" % (key, len(owner))
                    os.replace(tmp, os.path.join(out, DIR, owner[sha]))
            except (OSError, ValueError, KeyError) as e:
                print(f"hud: {key} {name}: no portrait in {rel} ({type(e).__name__}): Sora's is shown")
                continue
            finally:
                if os.path.isfile(tmp):
                    os.remove(tmp)
            row.pop("hd_missing", None)
            sheets[name], seqs[name] = dict(row, file=f"{DIR}/{owner[sha]}"), seq
        if sheets:
            done[key] = len(sheets)
            with open(os.path.join(out, DIR, key + ".json"), "w", encoding="utf-8", newline="\n") as f:
                json.dump({"v": 1, "key": key, "sheets": sheets, "seqs": seqs}, f, indent=0, sort_keys=True)
    if done:
        print("hud: costume portraits " + ", ".join(f"{k} {n}" for k, n in done.items()))
    return done
