"""Split Sora's 228-bone skeleton into Source models of <= max_bones each (Source: 128 bones per model).

The body owns the core skeleton (root, spine, legs, arms, palms incl. bone 178 = the Keyblade's, head). Each extra
part owns whole subtrees (fingers, hair, coat pieces) and carries its ancestor chain as SHARED bones (same names as
the body's), which bonemerge drives from the body; the part's own sequence animates its owned bones.
Part roots below are bone indices of P_EX100 (DATA skel.txt, Task 6 bake: parents / bind positions):
  86 / 178  left / right palm (+x = left; 178 carries W_EX010): their children are the 5 finger chains each
  141       head top joint: its 11 children are the hair spikes (bind 151..160 cm, around the head)
  68        chest: children other than 74 / 166 (shoulders) and 136 (neck) = coat, hood and sleeve cloth bones
The pelvis's cloth bones (children of 3 other than the thighs 10 / 39) stay in the body: their triangles join leg bones.
A triangle that joins a part's bone to a body bone that is not its ancestor (coat <-> shoulder 75 / 167) makes that body
bone (and its chain) SHARED too: plan(..., tri_bones=...) adds them; bonemerge copies any bone that matches by name.
"""
from dataclasses import dataclass, field

BODY_KEEP = {68: (74, 166, 136)}
PARTS = [
    ("fingers", [("kids", 86), ("kids", 178)]),
    ("hair", [("kids", 141)]),
    ("coat", [("kids", 68)]),
]
KEYBLADE_BONE = 178   # DATA Task 6 bake (sorabake SORABAKE_KB_JOINT default): W_EX010 hangs on Sora's bone 178


@dataclass
class Part:
    name: str
    bones: list                                   # owned: this model's sequences animate them
    shared: list = field(default_factory=list)    # ancestors owned by the body (bonemerged)

    @property
    def all(self):
        return sorted(self.bones + self.shared)


def plan(skel, max_bones=128, tri_bones=None):
    """parts[0] = body. tri_bones (bone tuples of each mesh triangle) = also share the body bones a part's triangles use"""
    n = len(skel.parents)
    owner = [None] * n
    parts = []
    for name, roots in PARTS:
        owned = []
        for kind, r in roots:
            if r >= n:
                raise ValueError(f"split: part {name} root {r} not in a {n}-bone skeleton")
            for c in skel.children(r):
                if c in BODY_KEEP.get(r, ()):
                    continue
                for b in skel.subtree(c):
                    if owner[b] is None:
                        owner[b] = name
                        owned.append(b)
        parts.append(Part(name, sorted(owned)))
    body = Part("body", [b for b in range(n) if owner[b] is None])
    bset = set(body.bones)
    for p in parts:
        sh = set()
        for b in p.bones:
            sh.update(a for a in skel.ancestors(b) if owner[a] is None)
        p.shared = sorted(sh)
    if tri_bones is not None:
        tmp = [body] + parts
        for bs, i in zip(tri_bones, assign(tmp, tri_bones, extend=True)):
            p = tmp[i]
            if i == 0:
                continue
            for b in bs:
                if owner[b] is None and b not in p.shared:
                    p.shared = sorted(set(p.shared) | {b} | {a for a in skel.ancestors(b)})
    for p in parts:
        sh = set(p.shared)
        if not sh <= bset:
            raise ValueError(f"split: part {p.name} hangs below another part")
    out = [body] + [p for p in parts if p.bones]
    if KEYBLADE_BONE < n and KEYBLADE_BONE not in bset:
        raise ValueError(f"split: bone {KEYBLADE_BONE} (Keyblade) must stay in the body")
    for p in out:
        if len(p.all) > max_bones:
            raise ValueError(f"split: {p.name} has {len(p.all)} bones (max {max_bones})")
    return out


def assign(parts, tri_bones, extend=False):
    """part index per triangle: the one part whose bones (owned + shared) hold every bone the triangle uses, preferring
    the part that OWNS them (a body-only triangle goes to the body). -1 = no part holds it (reported by the caller).
    extend=True (plan's own pass): a triangle no part holds goes to the extra part owning one of its bones."""
    owner = {}
    for i, p in enumerate(parts):
        for b in p.bones:
            owner[b] = i
    sets = [set(p.all) for p in parts]
    out = []
    for bs in tri_bones:
        own = {owner.get(b, -1) for b in bs}
        cand = [i for i in sorted(own) if i >= 0 and set(bs) <= sets[i]]
        if not cand:
            cand = [i for i in range(len(parts)) if set(bs) <= sets[i]]
        if not cand and extend:   # the extra part that owns a bone of it (its body bones get shared)
            cand = [i for i in sorted(own) if i > 0]
        out.append(max(cand) if cand else -1)   # max: an extra part over the body when both hold it
    return out
