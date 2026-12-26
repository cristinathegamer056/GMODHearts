"""Sora's world costumes: the one list for the builder (the game's: addon .. core/costume.lua; builder/tests/test_costume_pick.py compares them).

DATA: P_EX100_<COSTUME><form>.mdlx has normal Sora's skeleton and no .mset of its own (00objentry names the normal body's), so a costume is only
another mesh and other pictures. The 24 Keyblades have a copy with other pictures for NM, TR and WI (W_EX010_.._NM ..); Christmas Town takes Halloween
Town's (03system went).
"""
import os
import re

KEYS = ("nm", "xm", "tr", "wi")
NAMES = {"nm": "Halloween Town", "xm": "Christmas Town", "tr": "Space Paranoids", "wi": "Timeless River"}
KB = {"nm": "nm", "xm": "nm", "tr": "tr", "wi": "wi"}   # whose Keyblade colours
FACE = {"nm": 0, "xm": 3, "tr": 2, "wi": 0}   # DATA: which of the costume's textures has the face (the TEXA blocks' own number; Anti has none)
FUR = {"xm": 2}   # DATA: the texture of its fur, on see-through cards in all seven bodies (costumes.py fur_normals)
VOICE = {"wi": "voice/us/battle/wi0_sora"}   # DATA: the one costume with a voice bank of its own
GREY = ("wi",)   # its Sora's effects have no colour (addon .. core/costume.lua GREY)
WORLDS = ("nm", "tr", "wi")
BODIES = {"sora": "", "valor": "_BTLF", "wisdom": "_MAGF", "limit": "_KH1F", "master": "_TRIF", "final": "_ULTF", "anti": "_HTLF"}
_BODY = re.compile(r"^P_EX100_(NM|XM|TR|WI)(_[A-Z0-9]{4})?\.")
_KB = re.compile(r"^W_EX010(?:_[A-Z]?[0-9]+)?_(NM|TR|WI)\.")


def outputs(key):
    """step costume_<key>, below out/"""
    return ["outfits/%s_%s_model.bin" % (key, b) for b in BODIES]


def voice_outputs(key):
    """step costume_voice_<key>, below out/ (its clips lie beside it: voice_<key>_<n>.wav)"""
    return ["outfits/voice_%s.json" % key]


def kb_outputs(world):
    """step costume_kb_<world>, below out/"""
    return ["outfits/kb_%s_model.bin" % world]


def body_env(key, body):
    """sorabake model's environment: the costume's mesh and pictures on the normal body's skeleton, no Keyblade mesh"""
    return {"SORABAKE_KB_ID": "1", "SORABAKE_MERGE": "1", "SORABAKE_KB_NOMESH": "1", "SORABAKE_MODEL": "P_EX100_%s%s" % (key.upper(), BODIES[body]),
            "SORABAKE_MSET": "P_EX100" + BODIES[body]}


def kb_env(world, alts):
    """what the base Sora model's step needs beside its own: all his Keyblades in that world's colours, under the same numbers (alts = "<id>=<name>,..")"""
    w = "_" + world.upper()
    return {"SORABAKE_KB_MDLX": "W_EX010" + w, "SORABAKE_KB_ALT": ",".join(a if "=ours:" in a else a + w for a in alts.split(","))}


def group(rel):
    """a listed file -> what is lost without it: a costume's key, "kb_<world>" or "voice" """
    for part in rel.split("/"):
        m = _BODY.match(part)
        if m:
            return m.group(1).lower()
        m = _KB.match(part)
        if m:
            return "kb_" + m.group(1).lower()
    if "/voice/" in "/" + rel:
        return "voice"
    raise ValueError("no costume's file: %s" % os.path.basename(rel))


def label(g):
    """group() in plain words"""
    return NAMES[g] if g in NAMES else "Timeless River's voice" if g == "voice" else "the Keyblades of " + " and ".join(NAMES[k] for k in KEYS if KB[k] == g[3:])
