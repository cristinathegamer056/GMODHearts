"""Who gets the PC version's sharper pictures: the one list for fetching (pickhd.py), its file list (mklist.py) and the converter (gmod/hdtex.py).

DATA <pkg>/remastered/obj/<obj>.mdlx/-<n>.dds: one file for each picture of the model and for each strip of moving eyes / mouths, in the model's own order; the same
layout as the small picture inside the .mdlx, 2 to 8 times the size. Colours are those of the PC version (decided, 2026-12-26: Wisdom's blue gloves, Limit without the blue
belt). Not here (our choice, "the best ones"): Halloween Town, Timeless River, the world Keyblades. Sora's crown: another layout, stays small.

  Pic(n, place, half)    file number; place = (x, y, w, h) in the small picture's points: the file holds only that part of it (DATA Space Paranoids: the picture is a
                         page of the PS2's memory with other things on it); half = its see-through goes to 128, not 255 (DATA P_EX100_TR*, F_TT010_TR);
                         closed = boxes (u0, v0, u1, v1) in the small picture's points: what is a hole there and solid in the small picture takes the small one's colour
  Face(tex, eyes, mouth) the picture with the face, and the files with its strips: all three or none
"""
from collections import namedtuple

from boss import roster as bosses
from costume import roster as wardrobe
from deck import roster as decks
from gmod import forms

Pic = namedtuple("Pic", "n place half closed", defaults=(None, False, ()))
Face = namedtuple("Face", "tex eyes mouth")
Row = namedtuple("Row", "pkg obj pics face", defaults=(None,))


def _body(obj, pics, face):   # Anti Form has no moving face
    return Row("kh2_sixth", obj, pics, None if obj.endswith("_HTLF") else face)


# Space Paranoids, Limit Form: the soles of his shoes (yellow) and a belt (blue). In the PC version all seven suits have the same holes for the glow (DATA: the see-through of
# P_EX100_TR*.mdlx/-0.dds), his soles and belt too, where the small picture is solid; and his glow alone is not one colour but rings of white, yellow, red and blue (DATA -1.dds,
# the same as in the small picture): so the PC version itself has patches of them there. Ours: as in the small picture (D-HD-2)
LIMIT_CLOSED = ((0, 147, 37, 250), (36, 238, 122, 247))

WHO = {}
for _b, _s in wardrobe.BODIES.items():
    WHO[_b] = _body("P_EX100" + _s, {0: Pic(0), 1: Pic(1)}, Face(1, 2, 3))
    WHO["xm_" + _b] = _body("P_EX100_XM" + _s, {i: Pic(i) for i in range(4)}, Face(3, 4, 5))
    WHO["tr_" + _b] = _body("P_EX100_TR" + _s, {0: Pic(0, half=True, closed=LIMIT_CLOSED if _b == "limit" else ()), 2: Pic(2, (0, 64, 256, 128), True)}, Face(2, 3, 4))   # (1: the round glow, costumeglow.py makes 16 points of it)
WHO["roxas"] = Row("kh2_first", "P_EX110", {0: Pic(0), 1: Pic(1)}, Face(1, 2, 3))
WHO["boss_axel"] = Row(bosses.BOSSES["axel"].pkg, bosses.BOSSES["axel"].obj, {0: Pic(0), 1: Pic(1), 2: Pic(4), 3: Pic(5)}, Face(1, 2, 3))   # 3: the chakrams
WHO["boss_sephiroth"] = Row(bosses.BOSSES["sephiroth"].pkg, bosses.BOSSES["sephiroth"].obj, {0: Pic(0), 1: Pic(3), 2: Pic(4)}, Face(0, 1, 2))   # 0: face, hair, armour; 2: the wing
# Saix, Xaldin, Xigbar, Larxene: in the model's own order, the two strips behind the picture with the face (DATA: each file held against the small picture). One picture, the
# same in all four (the coat's chain and clasps), was drawn anew for the PC version: the same things in the same places
for _n, _p, _f in (("saix", (0, 1, 2, 3, 6, 7, 8, 9), Face(3, 4, 5)), ("xaldin", (0, 1, 4, 5), Face(1, 2, 3)),
                   ("xigbar", (0, 1, 2, 3, 6, 7), Face(3, 4, 5)), ("larxene", (0, 1, 4, 5), Face(1, 2, 3))):
    WHO["boss_" + _n] = Row(bosses.BOSSES[_n].pkg, bosses.BOSSES[_n].obj, {i: Pic(n) for i, n in enumerate(_p)}, _f)
WHO["boss_saix_claymore"] = Row(bosses.BOSSES["saix"].pkg, bosses.BOSSES["saix"].kin["claymore"], {0: Pic(0), 1: Pic(1)})
WHO["boss_roxas"] = Row(bosses.BOSSES["roxas"].pkg, bosses.BOSSES["roxas"].obj, {i: Pic(i) for i in range(5)})   # 3, 4: his Keyblades
for _h, _o in bosses.BOSSES["roxas"].hands.items():
    WHO["boss_roxas_" + _h] = Row(bosses.HANDS_PKG, _o, {0: Pic(0)})
# Heartless and Nobodies: the pictures of their models in their own order (DATA). No face of theirs moves by strips of eyes and mouth; the Dusk's strip (-1: the glitter of its zipper,
# one of 8 pictures in a row) is not played (D-MOB-22)
for _n, _p in (("shadow", 1), ("dusk", 1), ("soldier", 4), ("neoshadow", 2), ("largebody", 3), ("hookbat", 1), ("knocker", 3), ("thruster", 2), ("knight", 2),
               ("creeper", 1), ("samurai", 2), ("dancer", 2)):
    WHO["boss_" + _n] = Row(bosses.BOSSES[_n].pkg, bosses.BOSSES[_n].obj, {i: Pic(i) for i in range(_p)})
for _d, _o in decks.DECKS.items():
    WHO["deck_" + _d] = Row(decks.PKG.get(_d, "kh2_fifth"), _o, {0: Pic(0, half=_d == "tr")})
for _k, _, _ in forms.KEYBLADES:
    WHO["kb_" + _k] = Row("kh2_first", "W_EX010", {0: Pic(0)}) if _k == "00" else Row("kh2_sixth", "W_EX010_" + _k.upper(), {0: Pic(0)})


def path(row, n):
    return "%s/remastered/obj/%s.mdlx/-%d.dds" % (row.pkg, row.obj, n)


def files(who):
    row = WHO[who]
    return [path(row, p.n) for p in row.pics.values()] + ([path(row, row.face.eyes), path(row, row.face.mouth)] if row.face else [])
