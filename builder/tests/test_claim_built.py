"""compile.claim_built: <game>/models/kh2sora is only removed when a stopped convert of ours left it (relkit review I2 / minors)"""
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from gmod import compile as gc  # noqa: E402


def put(p, text="x"):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)


class ClaimBuilt(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d = os.path.join(t.name, "models", "kh2sora")

    def test_missing_and_empty(self):
        gc.claim_built(self.d)
        os.makedirs(self.d)
        gc.claim_built(self.d)
        self.assertFalse(os.path.exists(self.d))

    def test_our_leftover_goes(self):
        put(os.path.join(self.d, gc.BUILT_MARK))
        put(os.path.join(self.d, "sora_body.mdl"))
        gc.claim_built(self.d)
        self.assertFalse(os.path.exists(self.d))

    def test_mark_goes_last(self):
        """stopped in the middle of the removal, the folder is still known as ours"""
        put(os.path.join(self.d, gc.BUILT_MARK))
        put(os.path.join(self.d, "sora_body.mdl"))
        put(os.path.join(self.d, "zz", "x.mdl"))
        gone, real = [], os.remove
        with mock.patch("os.remove", lambda p: (gone.append(os.path.basename(p)), real(p))):
            gc.remove_built(self.d)
        self.assertEqual(gone[-1], gc.BUILT_MARK)
        self.assertFalse(os.path.exists(self.d))

    def test_somebody_elses_stays(self):
        put(os.path.join(self.d, "own.mdl"))
        with self.assertRaises(SystemExit):
            gc.claim_built(self.d)
        self.assertTrue(os.path.isfile(os.path.join(self.d, "own.mdl")))

    @unittest.skipUnless(os.name == "nt", "junctions are Windows")
    def test_junction_stays(self):
        other = os.path.join(os.path.dirname(os.path.dirname(self.d)), "other")
        put(os.path.join(other, gc.BUILT_MARK))
        os.makedirs(os.path.dirname(self.d))
        subprocess.run(["cmd", "/c", "mklink", "/J", self.d, other], check=True, capture_output=True)
        with self.assertRaises(SystemExit):
            gc.claim_built(self.d)
        self.assertTrue(os.path.isfile(os.path.join(other, gc.BUILT_MARK)))
        os.rmdir(self.d)


if __name__ == "__main__":
    unittest.main()
