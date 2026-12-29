"""addon core/fxbind.lua against the player's own KH2 files: the PAX flags' bits 1 (only at the start) and 2 (his place, not his turn)"""
import os
import re
import struct
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "sorabuild", "sounds", "mine"))
import kh2snd  # noqa: E402
sys.path.append(os.path.join(HERE, ".."))
import devpaths  # noqa: E402

BAKE = devpaths.BAKE
KH2 = BAKE + ".work/kh2/"
OBJ = {"sora": "", "valor": "_BTLF", "wisdom": "_MAGF", "limit": "_KH1F", "master": "_TRIF", "final": "_ULTF", "anti": "_HTLF"}


def table(src, name):
    body = re.search(r"local %s = \{(.*?)\n\}" % name, src, re.S).group(1)
    return {k: {int(i) for i in v.split()} for k, v in re.findall(r'(\w+) = "([\d ]+)"', body)}


class FxBind(unittest.TestCase):
    @unittest.skipUnless(os.path.isfile(KH2 + "kh2_fifth/original/magic/REFLECT_1.mag"), "no KH2 extract (GMODSORA_BAKE)")
    def test_lists(self):
        with open(os.path.join(ROOT, "addon/kh2sora/lua/kh2sora/core/fxbind.lua"), encoding="utf-8") as f:
            src = f.read()
        start, pos = table(src, "START"), table(src, "POS")
        views = set(re.findall(r'\["(\w+\.\d+)"\] = [\d./ ]+,', re.search(r"local VIEW = \{(.*?)\n\}", src, re.S).group(1)))
        full = {tuple(x) for x in re.findall(r'\["(\w+)\.(\d+)"\] = true', src)}
        offs = {a: tuple(float(x) for x in b.split(",")) for a, b in re.findall(r'\["(\w+\.\d+)"\] = \{ ([-\d., ]+) \}', src)}
        ends = {k: dict((int(a), int(b or 0)) for a, b in re.findall(r"(\d+):?(\d*)", v))
                for k, v in re.findall(r'(\w+) = "([\d: ]+)"', re.search(r"local ENDS = \{(.*?)\n\}", src, re.S).group(1))}
        turn = {k: {int(a) for a in re.findall(r"(\d+):[\d:]+", v)} for k, v in re.findall(r'(\w+) = "([\d: ]+)"', re.search(r"local TURN = \{(.*?)\n\}", src, re.S).group(1))}
        files = [(n, f"kh2_sixth/original/obj/P_EX100{s}.a.us") for n, s in OBJ.items()]
        files += [(n.lower(), f"kh2_fifth/original/magic/{n}_{lv}.mag") for n in ("FIRE", "BLIZZARD", "THUNDER", "CURE", "MAGNET", "REFLECT") for lv in (1, 2, 3)]
        view = set()
        for name, rel in files:
            flags, want, end, fade = {}, {}, {}, {}
            for _, ident, e in kh2snd.pax_elements(KH2 + rel):
                f = struct.unpack_from("<I", e, 0x10)[0]
                if ident not in flags:
                    off = tuple(round(x, 3) + 0.0 for x in struct.unpack_from("<3f", e, 0x1C))
                    root = struct.unpack_from("<H", e, 6)[0] == 0x4000
                    if f & 5 == 5 and any((off[0], off[2]) if root else off):
                        want[f"{name}.{ident}"] = off
                    if f & 0xE0 == 0x60:  # ends with the motion that started it, over byte +5 frames
                        end[ident] = e[5]
                if ident not in flags and f & 0x20000:   # hangs on the camera
                    view.add(f"{name}.{ident}")
                flags.setdefault(ident, f)
                fade.setdefault(ident, e[5])
            if name in turn:  # a form's lasting light: of its start (A121: elements 1 to 12, 100 to 102), no end with a motion, gone at once with the body
                for i in turn[name]:
                    self.assertTrue(i in range(1, 13) or i in (100, 101, 102), (name, i))
                    self.assertEqual((flags[i] & 0x2E0, fade[i]), (0x240, 0), (name, i))
            if name in OBJ:  # finalfx: the offsets the bone lays out, and what ends with its motion
                self.assertEqual({k: v for k, v in offs.items() if k.split(".")[0] == name}, want, rel)
                self.assertEqual(ends.get(name, {}), end, rel)
            own = {int(i) for s, i in full if s == f"{name}_{rel[-5]}"}
            tied = {i: f for i, f in flags.items() if f & 1}
            self.assertEqual(start.get(name, set()), {i for i, f in tied.items() if f & 2}, rel)
            self.assertEqual(pos.get(name, set()) - own, {i for i, f in tied.items() if f & 4 and not f & 2}, rel)
        self.assertEqual(views, view)


if __name__ == "__main__":
    unittest.main()
