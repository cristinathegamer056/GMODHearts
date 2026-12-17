"""One animation model per (body, hand) + mesh-only Keyblades (keyblades task 2, spec approach A; project decision).

Every W_EX010 set hangs on the same 12-bone chain with the same motions (research R7: the chain animation is byte-identical
between blades), so the sequences are built once per (body, hand):
  kb/anim_<body>_<hand>   the hand bone + the 12 chain bones + every sequence of that body, and one invisible-size triangle
                          (STUB, GUESS-light: a model with no mesh at all was not tried)
and each blade is a mesh with one reference pose. Two ways to join them (FORM = the one kept; the other stays for `--kb-spike`):
  merge     kb/<set>: the 12 chain bones only (no hand bone). Drawn bonemerged onto an undrawn anim_<body>_<hand> entity, itself
            bonemerged onto the body: one mesh serves every body and hand. Bonemerge goes by bone name, so every animation
            model names its chain kb00..kb11 in this form, the left hand too.
  include   kb/<set>_<body>_<hand>: hand bone + chain, `$includemodel` of the animation model: one mdl per body and hand.
Alt ids in the bake's sora_model.bin (chain 1, bones 228..239): builder/sorabuild/ours/kb/alt_main.txt + the default id 1.
"""
import os

from . import forms, qc

FORM = "include"   # MEASURED (research section 11): include 0.000 u off in every motion; merge up to 1.2 u in each 8-frame fade
FORM_KINDS = ("merge", "include")
STUB = 0.01   # units: the side of the animation model's one triangle
ALT_MAIN = os.path.join(forms.SORABUILD, "ours", "kb", "alt_main.txt")
KK_ALT = 1    # DATA bakes.py SORA_ALT SORABAKE_KB_ID = 1 (W_EX010)
# (body, hand) -> the chain: root = the hand bone, first = the chain's first bone in that body's bake (forms.CHAINS)
BODIES = {"sora": ("r",), **{n: f.get("chains", ("r", "l")) for n, f in forms.FORMS.items()}}   # Wisdom, Limit: one


def chain_of(body, hand):
    if hand not in BODIES[body]:
        raise KeyError(f"{body} has no Keyblade in hand {hand!r}")
    return forms.CHAINS[hand]


def _need_form(form):
    if form not in FORM_KINDS:
        raise ValueError(f"kbshared: form {form!r} is not one of {FORM_KINDS}")


def anim_plan(body, hand, form=None):
    """the animation model of one body and hand: {model, body, hand, root, first, prefix, alt, set}"""
    form = form or FORM
    _need_form(form)
    c = chain_of(body, hand)
    return {"model": f"kb/anim_{body}_{hand}", "body": body, "hand": hand, "root": c["root"], "first": c["first"],
            "prefix": "kb" if form == "merge" else c["prefix"], "alt": KK_ALT, "set": "00"}


def form_plans(body, hand, sets):
    """a Drive form's Keyblades in one hand (keyblades task 10): (its animation model, the mesh models of `sets`)"""
    return anim_plan(body, hand), [mesh_plan(st, body=body, hand=hand) for st in sets]


def chain_view(ref_k, seq_s, first):
    """a form body's poses as the base bake's bone numbers: bones 0..227 + the 12 chain bones from `first` (its right or left
    Keyblade chain) as 228..239 -> (ref, seq_s). The base bake's blade meshes then skin into that body's own pose (a vertex is
    stored relative to its bone; both chains have the same 12 bones: test_gmod_convert test_valor_blades_same_mesh)"""
    n = forms.CHAINS["r"]["first"]
    idx = list(range(n)) + list(range(first, first + forms.CHAIN_LEN))
    return ref_k[idx], {name: ms[:, idx] for name, ms in seq_s.items()}


def main_alts():
    """{set: alt id} of the bake's main chain (all 24)"""
    with open(ALT_MAIN, encoding="utf-8") as f:
        return {s: i for i, s in forms.parse_alts(f.read(), {KK_ALT: "W_EX010"}).items()}


def mesh_plan(st, form=None, body="sora", hand="r"):
    """one blade's mesh model: {model, form, set, alt, root (None = no hand bone), first, prefix, include (None | mdl path)}.
    The mesh is always read from the base bake's main chain (first = 228), whatever body / hand it is for"""
    form = form or FORM
    _need_form(form)
    out = {"form": form, "set": st, "alt": main_alts()[st], "first": forms.CHAINS["r"]["first"]}
    if form == "merge":
        return dict(out, model=f"kb/{st}", root=None, prefix="kb", include=None)
    a = anim_plan(body, hand, form)
    return dict(out, model=f"kb/{st}_{body}_{hand}", root=a["root"], prefix=a["prefix"], include=f"kh2sora/{a['model']}.mdl")


def mesh_plans(form=None):
    """the 24 blades in forms.KEYBLADES order"""
    return [mesh_plan(st, form) for st, _, _ in forms.KEYBLADES]


def base_plans():
    """what Convert builds for base Sora (keyblades task 4): ([animation models], [24 mesh models])"""
    return [anim_plan("sora", "r")], mesh_plans()


def bone_names(p):
    """a plan's bone names, hand bone first when it has one"""
    chain = [f"{p['prefix']}{i:02d}" for i in range(forms.CHAIN_LEN)]
    return chain if p["root"] is None else [f"b{p['root']:03d}"] + chain


def mesh_qc(p, ref_smd, cdmaterials="models/kh2sora/"):
    out = [f'$modelname "kh2sora/{p["model"]}.mdl"', f'$cdmaterials "{cdmaterials}"', '$surfaceprop "flesh"',
           '$illumposition 0 0 32', f'$body "body" "{ref_smd}"']
    out += [f'$bonemerge "{b}"' for b in bone_names(p)]
    if p["include"]:
        out.append(f'$includemodel "{p["include"]}"')
    out.append(f'$sequence "reference" "{ref_smd}"')
    return "\n".join(out) + "\n"


def anim_qc(p, ref_smd, seqs):
    return qc.text(f"kh2sora/{p['model']}.mdl", ref_smd, seqs, keep=bone_names(p))


def texture_stems(st, tex):
    """{the bake's texture index: "kb_<set>_t<n>"}, n = 0.. in index order: names that do not depend on the body's bake"""
    return {t: f"kb_{st}_t{i}" for i, t in enumerate(sorted(set(tex)))}
