"""Drive forms in the converter (GMODHearts drive task 2): the form list, the KH2 motion variant pick, gen/forms.lua.

A form's mset (Valor: P_EX100_BTLF.mset, Build-KH2 step form_valor -> out/forms/valor_*.bin) holds fewer slots than
Sora's P_EX100.mset. KH2 plays a motion id m with variant v (slot s = m * 4 + v) by trying the variants of the KH2 row
for v in order and taking the first slot the mset has (EXE, via Dusklight kh2keyblade.hpp:41-45). The form
models carry the base slots.json names (sequence names follow slot numbers: Valor's 616 is `a303` as base's 616 is),
each with the slot this pick gives; a name with no slot in the form is left out (the Lua draws idle, project decision).
Master (P_EX100_TRIF.mset, master task 3): its ground default D332 is KH2 motion 185, slot 740, so `a334` (names follow motion
numbers, core/attack.lua motion_id); base Sora has no slot 740. `a160` = the Aerial Dodge, slot 810 (Sora and Master).

gen/forms.lua = { valor = { seq = { [name] = { frames = n, loop = n } }, hjump = <slot> }, keyblades = {{set, item, name}, ...} }:
frames / loop = the SKRM header's GFR length and loop frame (DATA P_EX100_BTLF.mset via sorabake); base rows are not in it.

Keyblades (drive task 3, spec decision 7): valor_model.bin carries two weapon chains, each with alt ids 1..24 (sorabake group attr
bits 24..29): chain 1 (bones 228..239, W_EX010_BTLF_R on b178), chain 2 (240..251, W_EX010_BTLF_L on b086). Keyblades task 10:
the form's Keyblade models are the shared ones (kbshared.form_plans: one animation model per hand, mesh-only blades made from
the base bake), not read from this chain geometry any more; only the chains' motion is. chain_alts = its alt ids (tests).
keyblades = the left-hand models built but the Kingdom Key, KEYBLADES order (Kairi KB_TAB order = alt id order, research R6).
"""
import os
import re

from . import combatdata

# paths relative to <bake>/out; body = params/body_<body>.json (ptya / turn_lock of the form, DATA 00battle.bin)
FORMS = {
    "valor": {"model": "forms/valor_model.bin", "pose": "forms/valor_pose.bin", "motion": "forms/valor_motion.bin",
              "hits": ("forms/valor_hits_r.bin", "forms/valor_hits_l.bin"), "body": "valor",
              # drive task 3: sounds_recipe.json / kh2_sounds.kh.json actor "10" = valor (DATA recipe, char 1)
              "actor": "10"},
    # master task 3: P_EX100_TRIF (Build-KH2 step form_master). body_win: its right hit file also holds the BODY mset's windows
    # (SORABAKE_HIT_FBODY: D334, pad[0] = radius / 2), read as blade window field r (combatdata.build_blade); actor "13" = master
    "master": {"model": "forms/master_model.bin", "pose": "forms/master_pose.bin", "motion": "forms/master_motion.bin",
               "hits": ("forms/master_hits_r.bin", "forms/master_hits_l.bin"), "body": "master", "actor": "13",
               "body_win": True},
    # wisdom task 3: P_EX100_MAGF (Build-KH2 step form_wisdom). One Keyblade chain and no hit file: it shoots (shoots = the combat
    # table gets its ranges 41 / 42, shot list, tips and shot rows). optional = its failure is a WARNING, the convert goes on
    "wisdom": {"model": "forms/wisdom_model.bin", "pose": "forms/wisdom_pose.bin", "motion": "forms/wisdom_motion.bin",
               "hits": (), "body": "wisdom", "actor": "11", "chains": ("r",), "shoots": True, "optional": True},
    # limit task 4: P_EX100_KH1F (Build-KH2 step form_limit). One Keyblade chain, one hit file (K304's window is the
    # body's; its ellipsoid comes from the body model: msetraw.body_shapes). mset = the raw ranges the bake does not keep (msetraw.py: follow-up / reaction windows), its atkp rows
    # also say which hits use the Magic stat. optional = its failure is a WARNING, the convert goes on
    "limit": {"model": "forms/limit_model.bin", "pose": "forms/limit_pose.bin", "motion": "forms/limit_motion.bin",
              "hits": ("forms/limit_hits.bin",), "body": "limit", "actor": "12", "chains": ("r",), "body_win": True,
              "mset": "P_EX100_KH1F", "optional": True},
    # final task 2: P_EX100_ULTF (Build-KH2 step form_final). Both chains, body_win as Master (E303). optional as Wisdom
    "final": {"model": "forms/final_model.bin", "pose": "forms/final_pose.bin", "motion": "forms/final_motion.bin",
              "hits": ("forms/final_hits_r.bin", "forms/final_hits_l.bin"), "body": "final", "actor": "14",
              "body_win": True, "optional": True},
    # anti task 2: P_EX100_HTLF (Build-KH2 step form_anti). No Keyblade (chains ()), but its model keeps the 12 bones of one unused chain
    # (spare_chains: bakes.py nomesh). bodyvol = its own claw / kick shapes and windows -> gen/anti_bodyvol.lua. slots = names only he
    # has: KH2 motions 161 (F310, ptya Id 12) and 173 (F311, Id 11, the dash on Square; base Sora's slot 692 is Guard). optional as Wisdom
    "anti": {"model": "forms/anti_model.bin", "pose": "forms/anti_pose.bin", "motion": "forms/anti_motion.bin",
             "hits": (), "body": "anti", "actor": "15", "chains": (), "spare_chains": 1, "optional": True,
             "bodyvol": "forms/anti_bodyvol.json", "mset": "P_EX100_HTLF", "slots": {"a310": 644, "a322": 692}},
}

# drive task 3: the two weapon chains of a form model. root = the hand bone the chain hangs on (DATA bakes.py form_env
# SORABAKE_KB_JOINT 178 / SORABAKE_KB2_JOINT 86), first = the chain's first bone (12 bones each, DATA valor_model.bin n_bones 252),
# prefix = the bone names in the Keyblade models (kb00..kb11 as keyblade_kingdomkey; kc00..kc11 for the left chain),
# weapon = the recipe's trail_hands weapon index (0 = W_EX010_BTLF_R, 1 = _L; DATA kh2_sounds.kh.json, matches the hit windows)
CHAINS = {"r": {"root": 178, "first": 228, "prefix": "kb", "weapon": 0},
          "l": {"root": 86, "first": 240, "prefix": "kc", "weapon": 1}}
CHAIN_LEN = 12

# KH2 Sora Keyblades (set, item id, name) in Kairi's KB_TAB order (= sorabake alt id order): names, not data.
# DATA 03system item / went -> 00objentry (via Kairi sora_kb.h:71-95, "VERIFIED"); research R6
KEYBLADES = [
    ("00", 0x29, "Kingdom Key"), ("30", 0x1e0, "Star Seeker"), ("10", 0x2a, "Oathkeeper"), ("20", 0x2b, "Oblivion"),
    ("40", 0x1e1, "Hidden Dragon"), ("50", 0x1e4, "Hero's Crest"), ("60", 0x1e5, "Monochrome"),
    ("70", 0x1e6, "Follow the Wind"), ("80", 0x1e7, "Circle of Life"), ("90", 0x1e8, "Photon Debugger"),
    ("a0", 0x1e9, "Gull Wing"), ("b0", 0x1ea, "Rumbling Rose"), ("c0", 0x1eb, "Guardian Soul"), ("d0", 0x1ec, "Wishing Lamp"),
    ("e0", 0x1ed, "Decisive Pumpkin"), ("f0", 0x1ee, "Sleeping Lion"), ("g0", 0x1ef, "Sweet Memories"),
    ("h0", 0x1f0, "Mysterious Abyss"), ("j0", 0x1f1, "Fatal Crest"), ("k0", 0x1f2, "Bond of Flame"), ("m0", 0x1f3, "Fenrir"),
    ("n0", 0x1f4, "Ultima Weapon"), ("p0", 0x21f, "Two Become One"), ("r0", 0x220, "Winner's Proof"),
]

SORABUILD = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sorabuild"))
ALT_LEFT = os.path.join(SORABUILD, "ours", "kb", "alt_valor_left.txt")
BAKES_PY = os.path.join(SORABUILD, "steps", "bakes.py")


def set_code(mdlx):
    """W_EX010 -> "00", W_EX010_A0 -> "a0" (lower case, project decision)"""
    m = re.fullmatch(r"W_EX010(?:_([0-9A-Za-z]{2}))?", mdlx)
    if not m:
        raise SystemExit(f"convert: Keyblade {mdlx!r} is not a KH2 W_EX010 set")
    return (m.group(1) or "00").lower()


def parse_alts(text, defaults):
    """"<id>=<mdlx>,..." (+ {id: mdlx} defaults) -> {id: set}; an ours: file (no KH2 set) stops the convert"""
    out = {i: set_code(v) for i, v in defaults.items()}
    for it in text.strip().split(","):
        aid, _, val = it.partition("=")
        if not aid.strip().isdigit() or not val:
            raise SystemExit(f"convert: alt list entry {it!r} is not <id>=<mdlx>")
        out[int(aid)] = set_code(val.strip())
    return out


def chain_alts(hand):
    """{alt id: set} of a weapon chain in the bake: "l" = alt_valor_left.txt + the bake's chain-2 default (bakes.py form_env);
    "r" = {1: "00"} (Valor's chain 1 model: the Kingdom Key only, stage 1)"""
    if hand == "r":
        return {1: "00"}
    with open(BAKES_PY, encoding="utf-8") as f:
        src = f.read()
    i = re.search(r'SORABAKE_KB2_ID="(\d+)"', src)
    m = re.search(r'SORABAKE_KB2_MDLX="(W_EX010\w*)"', src)
    if not (i and m):
        raise SystemExit(f"convert: no SORABAKE_KB2_ID / SORABAKE_KB2_MDLX in {BAKES_PY}")
    with open(ALT_LEFT, encoding="utf-8") as f:
        return parse_alts(f.read(), {int(i.group(1)): m.group(1)})


def n_chains(name):
    """how many weapon chains the form's model carries (FORMS chains; default both hands)"""
    return len(FORMS[name].get("chains", ("r", "l")))


def keyblade_rows(sets):
    """gen/forms.lua keyblades: the given sets as {set, item, name} in KEYBLADES order (unknown sets left out)"""
    have = set(sets)
    return [{"set": s, "item": i, "name": n} for s, i, n in KEYBLADES if s in have]

# KH2 variant fallback rows: variant v -> the variants tried in order (EXE via Dusklight kh2keyblade.hpp:41-45)
VARIANT_ROWS = {0: (0, 1, 3, 2), 1: (1, 0, 2, 3), 2: (2, 3, 1, 0), 3: (3, 2, 0, 1)}


def form_files(name):
    """bake-relative paths of every file a form needs (out/... and params/body_<body>.json)"""
    f = FORMS[name]
    return ([os.path.join("out", f[k]) for k in ("model", "pose", "motion")] + [os.path.join("out", h) for h in f["hits"]]
            + ([os.path.join("out", f["bodyvol"])] if f.get("bodyvol") else []) + [os.path.join("params", f"body_{f['body']}.json")])


def available(bake):
    """the forms whose bake files all exist, in FORMS order"""
    return [n for n in FORMS if all(os.path.isfile(os.path.join(bake, p)) for p in form_files(n))]


def pick_slots(names_to_slot, present):
    """{name: base slot} -> {name: form slot}: for slot s = m * 4 + v the first of m * 4 + VARIANT_ROWS[v] in `present`;
    a name with none is left out; the cast motions too: only Wisdom, Master and Final have them (formmagic)"""
    out = {}
    for name, s in names_to_slot.items():
        m, v = divmod(int(s), 4)
        for w in VARIANT_ROWS[v]:
            if m * 4 + w in present:
                out[name] = m * 4 + w
                break
    return out


def split_present(names_to_slot, present):
    """(the names whose own slot is present, [missing names in slots.json order]): the base model's rule (no pick)"""
    kept = {n: s for n, s in names_to_slot.items() if s in present}
    return kept, [n for n in names_to_slot if n not in kept]


def form_row(skrm, picked):
    """skrm = combatdata.skrm_slots(<form motion>), picked = pick_slots(...) -> {seq = {name: {frames, loop}}, hjump?}"""
    row = {"seq": {n: {"frames": skrm[s]["frames"], "loop": skrm[s]["loop"]} for n, s in picked.items() if s in skrm}}
    if "hjump" in picked:
        row["hjump"] = picked["hjump"]
    return row


def write_lua(tbl, path):
    combatdata.write_lua(tbl, path, "form -> seq[name] {frames, loop} (GFR, the form mset's slot picked by the KH2 variant "
                                    "rows, EXE); hjump = the form's High Jump slot. DATA <form>.mset")
