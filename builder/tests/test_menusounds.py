"""builder/menusounds.py: KH2's three menu sounds for Setup's window, from the player's own game (the real files only when this PC has them)"""
import array
import os
import shutil
import sys
import tempfile
import unittest
import wave
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import devpaths  # noqa: E402
import menusounds  # noqa: E402

KH2 = os.environ.get("KH2_DIR", "")
ISO = os.environ.get("KH2_ISO", "")


def wav(path):
    with wave.open(path, "rb") as w:
        a = array.array("h")
        a.frombytes(w.readframes(w.getnframes()))
        return w.getparams()[:3], a


def fake(volume=1000):
    pcm = array.array("h", [volume, -volume] * 50).tobytes()
    return {i: (2, 48000, pcm) for i in menusounds.SOUNDS.values()}


class MenuSounds(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.out = os.path.join(self.d, "out")
        os.mkdir(self.out)
        self.game = os.path.join(self.d, "game.iso")
        open(self.game, "w").close()

    def take(self, **k):
        return menusounds.take(None, self.game, "kit", self.out, **k)

    def test_three_quiet_wavs(self):
        with mock.patch.object(menusounds, "from_disc", return_value=fake()):
            self.assertTrue(self.take())
        self.assertEqual(sorted(f for f in os.listdir(self.out) if f.endswith(".wav")), ["cancel.wav", "cursor.wav", "decide.wav"])
        par, a = wav(os.path.join(self.out, "cursor.wav"))
        self.assertEqual(par, (2, 2, 48000))
        self.assertEqual(list(a[:2]), [round(1000 * menusounds.VOLUME), -round(1000 * menusounds.VOLUME)])
        self.assertLess(menusounds.VOLUME, 0.7)

    def test_the_same_game_is_read_once(self):
        with mock.patch.object(menusounds, "from_disc", return_value=fake()) as m:
            self.take()
            self.take()
            self.assertEqual(m.call_count, 1)
            os.remove(os.path.join(self.out, "cancel.wav"))
            self.take()
            self.assertEqual(m.call_count, 2)
            with open(self.game, "w") as f:
                f.write("another disc")
            self.take()
            self.assertEqual(m.call_count, 3)

    def test_a_failure_leaves_no_sound_of_another_game(self):
        with mock.patch.object(menusounds, "from_disc", return_value=fake()):
            self.take()
        with open(self.game, "w") as f:
            f.write("another disc")
        with mock.patch.object(menusounds, "from_disc", side_effect=OSError("no")):
            self.assertRaises(OSError, self.take)
        self.assertEqual([f for f in os.listdir(self.out) if f.endswith(".wav")], [])

    def test_the_exit_code(self):
        self.assertEqual(menusounds.main(["--iso", self.game, "--kit", "kit", "--out", self.out]), 1)   # an empty file is no disc

    def real(self, kh2, iso, bake):
        kit, raw = devpaths.KIT, {}
        if not os.path.isdir(kit):
            self.skipTest("no kit")
        got = menusounds.from_pc(kh2, kit, self.out) if kh2 else menusounds.from_disc(iso)
        self.assertEqual(sorted(got), [1, 2, 4])
        for i, (ch, rate, pcm) in got.items():
            with wave.open(os.path.join(bake, "sounds", "se", "se000", "%03d.wav" % i), "rb") as w:
                self.assertEqual((ch, rate, pcm), (w.getnchannels(), w.getframerate(), w.readframes(w.getnframes())), i)
        self.assertEqual(os.listdir(self.out), [])   # the bank itself does not stay

    @unittest.skipUnless(KH2 and os.environ.get("GMODSORA_BAKE"), "KH2_DIR and GMODSORA_BAKE: a PC game and its build")
    def test_real_pc(self):
        self.real(KH2, None, os.environ["GMODSORA_BAKE"])

    @unittest.skipUnless(ISO and os.environ.get("GMODSORA_BAKE_PS2"), "KH2_ISO and GMODSORA_BAKE_PS2: a disc image and its build")
    def test_real_disc(self):
        self.real(None, ISO, os.environ["GMODSORA_BAKE_PS2"])


if __name__ == "__main__":
    unittest.main()
