"""Timeless River's voice: builder/costume/voice.py (the clips), gmod/sounddata.py costume_voice (gen/sounds.lua), and the miner that must not see its bank.
Made-up banks; with GMODSORA_BAKE = a bake with costumes and its .work, the real bank's numbers are read (nothing is decoded).

Run from the repo root: <kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_costume_voice.py
"""
import json
import os
import struct
import sys
import tempfile
import unittest
import wave
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path[:0] = [BUILDER, HERE, os.path.join(BUILDER, "sorabuild", "sounds", "mine")]
import mine_sounds  # noqa: E402
from costume import roster, voice  # noqa: E402
from gmod import sounddata  # noqa: E402

NORMAL, WI = "voice/us/battle/hb0_sora.win32.scd", "voice/us/battle/wi0_sora.win32.scd"


def scd(sounds, codecs, vols):
    """sounds = the audio stream of each sound (None = no such sound)"""
    ns, na, hs = len(sounds), len(codecs), 0x30
    osnd, otrk = hs + 0x20, hs + 0x20 + 4 * ns
    oaud = otrk + 4
    d, tail = bytearray(oaud + 4 * na), b""
    d[:8] = b"SEDBSSCF"
    struct.pack_into("<I", d, 8, 3)
    struct.pack_into("<H", d, 0x0E, hs)
    struct.pack_into("<HHHHII", d, hs, ns, 1, na, 0, otrk, oaud)
    for i, a in enumerate(sounds):
        if a is not None:
            struct.pack_into("<I", d, osnd + 4 * i, len(d) + len(tail))
            tail += struct.pack("<BBBBHHf4x", 1, 0, 0, 0, 0, 0, vols[i]) + struct.pack("<HH", 0, a)
    for i, codec in enumerate(codecs):
        struct.pack_into("<I", d, oaud + 4 * i, len(d) + len(tail))
        tail += struct.pack("<IIIIIIIHH", 0, 1, 22050, codec, 0, 0, 0, 0, 0)
    return bytes(d) + tail


def vsb(clips):
    """clips = [bytes | None]"""
    head, body = b"", b""
    for c in clips:
        head += struct.pack("<II", 0xFFFFFFFF if c is None else len(body), len(c or b""))
        body += c or b""
    return b"IopVoice" + struct.pack("<II", 0, len(clips)) + head + body


class Base(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = t.name
        self.kh2, self.out = os.path.join(self.d, "kh2"), os.path.join(self.d, "out")

    def put(self, rel, data):
        p = os.path.join(self.kh2, "kh2_sixth", "original", *rel.split("/"))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(data)


class Clips(Base):
    def run_it(self):
        self.asked = []

        def vorbis(vgm, src, sub, dst):
            self.asked.append((vgm, os.path.basename(src), sub, os.path.basename(dst)))
            open(dst, "wb").close()

        def vag(vgm, kh2, items, vagdir):
            for src, slot, dst, _rel in items:
                self.asked.append((vgm, src, slot, os.path.basename(dst)))
                open(dst, "wb").close()
        with mock.patch.object(voice.build_sounds, "decode_vorbis", vorbis), mock.patch.object(voice.build_sounds, "decode_ps2vag", vag):
            voice.build(self.kh2, self.out, "wi", "vgm")
        with open(os.path.join(self.out, "voice_wi.json"), encoding="utf-8") as f:
            return json.load(f)

    def test_paired_by_the_sounds_number(self):
        """the same sound numbers, another order of streams: the number means the line, the stream does not; each with its own file's volume"""
        self.put(WI, scd([2, None, 0, 1], [6, 6, 6], [.72, 0, 1.0, .9]))
        t = self.run_it()
        self.assertEqual(self.asked, [("vgm", "wi0_sora.win32.scd", 3, "voice_wi_000.wav"), ("vgm", "wi0_sora.win32.scd", 1, "voice_wi_002.wav"), ("vgm", "wi0_sora.win32.scd", 2, "voice_wi_003.wav")])
        self.assertEqual(t, {"v": 1, "key": "wi", "vol": {"0": .72, "2": 1.0, "3": .9}})

    def test_disc(self):
        self.put("voice/us/battle/wi0_sora.vsb", vsb([b"VAGp" + b"\0" * 60, None, b"VAGp" + b"\0" * 60]))
        t = self.run_it()
        self.assertEqual(self.asked, [("vgm", "kh2_sixth/original/voice/us/battle/wi0_sora.vsb", 0, "voice_wi_000.wav"), ("vgm", "kh2_sixth/original/voice/us/battle/wi0_sora.vsb", 2, "voice_wi_002.wav")])
        self.assertEqual(t["vol"], {"0": 1.0, "2": 1.0})

    def test_no_bank_or_a_broken_one_fails(self):
        with self.assertRaises((SystemExit, ValueError, OSError)):
            self.run_it()
        self.put(WI, b"nothing at all" * 9)
        with self.assertRaises((SystemExit, ValueError, OSError)):
            self.run_it()
        self.assertFalse(os.path.exists(os.path.join(self.out, "voice_wi.json")))

    def test_an_old_clip_goes(self):
        os.makedirs(self.out)
        open(os.path.join(self.out, "voice_wi_033.wav"), "wb").close()
        self.put(WI, scd([0], [6], [.5]))
        self.run_it()
        self.assertEqual(sorted(os.listdir(self.out)), ["voice_wi.json", "voice_wi_000.wav"])


class Miner(Base):
    def test_never_sees_the_optional_bank(self):
        """it lies in the extract from the second run of a kept folder on: the recipe must not depend on it, a broken one must not stop the build"""
        self.put(NORMAL, scd([0], [6], [.5]))
        a = mine_sounds.full_table(self.kh2, mine_sounds.kh2snd.open_cache(self.kh2))
        for data in (scd([0, 0], [6], [.5, .5]), b"broken"):
            self.put(WI, data)
            self.assertEqual(mine_sounds.full_table(self.kh2, mine_sounds.kh2snd.open_cache(self.kh2)), a)
        self.assertEqual(list(a), [NORMAL + "#0"])


class Table(Base):
    def files(self):
        return {NORMAL + "#0": {"file": "x"}, NORMAL + "#5": {"file": "x"}, "voice/us/battle/tt0_roxas.win32.scd#0": {"file": "x"}, "se/se000.win32.scd#0": {"file": "x"}}

    def bake(self, vol, wavs):
        d = os.path.join(self.d, "bake", "out", "outfits")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "voice_wi.json"), "w", encoding="utf-8") as f:
            json.dump({"v": 1, "key": "wi", "vol": vol}, f)
        for n in wavs:
            with wave.open(os.path.join(d, "voice_wi_%03d.wav" % n), "wb") as w:
                w.setparams((1, 2, 22050, 0, "NONE", ""))
                w.writeframes(b"\0\0" * 2205)
        return os.path.join(self.d, "bake")

    def test_only_what_he_says_and_has(self):
        b = self.bake({"0": .72, "5": .9, "7": 1.0}, (0, 7))
        t = sounddata.costume_voice(b, "wi", self.files())
        self.assertEqual(t, {NORMAL + "#0": {"file": "kh2sora/wi/000.wav", "src": "out/outfits/voice_wi_000.wav", "vol": .72, "dur": .1}}, "not 5: no clip; not 7: no motion of his says it")

    def test_a_disc_builds_clips_carry_their_level(self):
        b = self.bake({"0": 1.0}, (0,))
        self.assertEqual(sounddata.costume_voice(b, "wi", self.files())[NORMAL + "#0"]["vol"], 1.0)

    def test_none(self):
        self.assertEqual(sounddata.costume_voice(self.d, "wi", self.files()), {})
        self.assertEqual(sounddata.costume_voice(self.d, "nm", self.files()), {})

    def test_a_broken_clip_costs_only_its_line(self):
        """through the converter's own step: a clip that is no wav, one without a sample, one whose head says 0 samples a second"""
        import types
        from gmod import compile as c
        b = self.bake({"0": .72, "5": .9, "6": 1.0, "7": 1.0}, (0, 7))
        d = os.path.join(b, "out", "outfits")
        with open(os.path.join(d, "voice_wi_005.wav"), "wb") as f:
            f.write(b"RIFF broken")
        with wave.open(os.path.join(d, "voice_wi_006.wav"), "wb") as w:
            w.setparams((1, 2, 22050, 0, "NONE", ""))
        with open(os.path.join(d, "voice_wi_007.wav"), "r+b") as f:
            f.seek(24)
            f.write(b"\0\0\0\0")
        os.makedirs(os.path.join(b, "sounds"))
        for n in ("sounds_recipe.json", "kh2_sounds.kh.json"):
            with open(os.path.join(b, "sounds", n), "w") as f:
                f.write("{}")
        with open(os.path.join(d, "x.wav"), "wb") as f, open(os.path.join(d, "voice_wi_000.wav"), "rb") as g:
            f.write(g.read())
        normal = {"file": "kh2sora/x.wav", "src": "out/outfits/x.wav", "vol": 1}
        sd = {"files": {f"{NORMAL}#{n}": dict(normal) for n in (0, 5, 6, 7)}, "motions": {}, "vtbl": {}}
        gen, out, said = os.path.join(self.d, "gen"), os.path.join(self.d, "addon"), []
        os.makedirs(gen)
        with mock.patch.object(c.sounddata, "build_sounds", lambda *a, **k: sd), mock.patch.object(c, "log", said.append), mock.patch.object(c, "boss_sounds", lambda b: {}):
            c.write_sounds(b, {}, gen, out, worn=["wi"])
        self.assertEqual(sorted(os.listdir(os.path.join(out, "sound", "kh2sora", "wi"))), ["000.wav"])
        self.assertTrue(os.path.isfile(os.path.join(out, "sound", "kh2sora", "x.wav")))
        with open(os.path.join(gen, "sounds.lua"), encoding="ascii") as f:
            t = f.read()
        self.assertIn("kh2sora/wi/000.wav", t)
        self.assertNotIn("kh2sora/wi/005.wav", t)
        bad = [x for x in said if "WARNING" in x]
        self.assertEqual(len(bad), 1, said)
        self.assertIn("5", bad[0])
        self.assertIn("6", bad[0])
        self.assertIn("7", bad[0])


@unittest.skipUnless(os.path.isfile(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "out", "outfits", "wi_sora_model.bin")), "no bake with costumes (GMODSORA_BAKE)")
class Real(unittest.TestCase):
    def test_numbers(self):
        kh2 = os.path.normpath(os.environ["GMODSORA_BAKE"]) + ".work/kh2"
        src, rows = voice.clips(kh2, roster.VOICE["wi"])
        self.assertGreaterEqual(len(rows), 29)
        self.assertEqual(len({r[0] for r in rows}), len(rows))
        if src.endswith(".scd"):
            self.assertTrue(all(.72 <= r[2] <= 1.0 for r in rows), rows)


if __name__ == "__main__":
    unittest.main()
