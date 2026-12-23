import hashlib, json, os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import unpack

FILES = {
    "obj/A.a.fm": b"MDLX" + bytes(range(200)) * 30,
    "msg/jp/f.bar": b"BAR!" * 900,
    "000qq/voice/us/battle/v.vsb": b"VSB!" * 700,
    "00x.bin": bytes(range(256)) * 3,
}
ROWS = [  # made-up names; pc_path, ps2_path
    ("kh2_sixth/original/obj/A.a.us", "KH2/obj/A.a.fm", "obj/A.a.fm"),
    ("kh2_first/original/msg/us/f.bar", "KH2/msg/jp/f.bar", "msg/jp/f.bar"),
    ("kh2_sixth/original/voice/us/battle/v.vsb", "000qq/voice/us/battle/v.vsb", "000qq/voice/us/battle/v.vsb"),
    ("kh2_sixth/original/00x.bin", "KH2/00x.bin", "00x.bin"),
]


def row(pc, ps2, key):
    d = FILES[key]
    return [pc, ps2, len(d), hashlib.sha256(d).hexdigest()]


class UnpackTests(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.addCleanup(self.d.cleanup)
        idx, img = ps2fix.make_idx(FILES, {"obj/A.a.fm"})
        self.iso = os.path.join(self.d.name, "t.iso")
        with open(self.iso, "wb") as f:
            f.write(ps2fix.make_iso({"SYSTEM.CNF": b"x", "KH2.IDX": idx, "KH2.IMG": img}))
        self.dst = os.path.join(self.d.name, "out", "kh2")
        self.list = os.path.join(self.d.name, "list.json")

    def write_list(self, rows, banks=None):
        with open(self.list, "w") as f:
            json.dump({"what": "t", "disc": {}, "files": rows, "sources": [], "banks": banks or {}}, f)

    def rows(self):
        return [row(pc, ps2, key) for pc, ps2, key in ROWS]

    def test_unpack_layout(self):
        self.write_list(self.rows(), {"b": 1})
        self.assertEqual(unpack.unpack(self.iso, self.list, self.dst), 4)
        for pc, ps2, key in ROWS:
            with open(os.path.join(self.dst, *pc.split("/")), "rb") as f:
                self.assertEqual(f.read(), FILES[key], pc)
        with open(os.path.join(self.dst, "ps2_banks.json")) as f:
            self.assertEqual(json.load(f), {"b": 1})
        self.assertFalse(os.path.exists(self.dst + ".tmp"))

    def test_unpack_sha_mismatch(self):
        rows = self.rows()
        rows[1][3] = "0" * 64
        self.write_list(rows)
        with self.assertRaises(unpack.UnpackError) as c:
            unpack.unpack(self.iso, self.list, self.dst)
        self.assertIn("PS2 file differs: KH2/msg/jp/f.bar (sha256 ", str(c.exception))
        self.assertFalse(os.path.exists(self.dst))
        self.assertFalse(os.path.exists(self.dst + ".tmp"))

    def test_unpack_missing(self):
        rows = self.rows() + [["kh2_sixth/original/nope.bin", "KH2/nope.bin", 1, "0" * 64]]
        self.write_list(rows)
        with self.assertRaises(unpack.UnpackError) as c:
            unpack.unpack(self.iso, self.list, self.dst)
        self.assertEqual(str(c.exception), "PS2 file missing in KH2.IDX: KH2/nope.bin")
        self.assertFalse(os.path.exists(self.dst))
        self.assertFalse(os.path.exists(self.dst + ".tmp"))

    def test_unpack_replaces_existing(self):
        self.write_list(self.rows())
        os.makedirs(self.dst)
        with open(os.path.join(self.dst, "stale.txt"), "w") as f:
            f.write("old")
        unpack.unpack(self.iso, self.list, self.dst)
        self.assertFalse(os.path.exists(os.path.join(self.dst, "stale.txt")))
        self.assertTrue(os.path.exists(os.path.join(self.dst, "kh2_sixth", "original", "00x.bin")))
        self.assertFalse(os.path.exists(self.dst + ".old"))
        # a failed re-unpack leaves the old tree alone
        rows = self.rows()
        rows[0][3] = "1" * 64
        self.write_list(rows)
        with self.assertRaises(unpack.UnpackError):
            unpack.unpack(self.iso, self.list, self.dst)
        self.assertTrue(os.path.exists(os.path.join(self.dst, "kh2_sixth", "original", "00x.bin")))

    def test_pc_path_renames(self):
        for pc, ps2, _ in ROWS:
            self.assertEqual(unpack.pc_path(ps2, pc.split("/")[0]), pc)
        self.assertEqual(unpack.pc_path("KH2/menu/fm/camp.2ld", "kh2_fifth"), "kh2_fifth/original/menu/us/camp.2ld")
        self.assertEqual(unpack.pc_path("000eh/msn/jp/a.bar", "kh2_fifth"), "kh2_fifth/original/msn/us/a.bar")
        self.assertEqual(unpack.pc_path("000tt/field2d/jp/a.2dd", "kh2_first"), "kh2_first/original/field2d/us/a.2dd")

    def test_bad_path_rejected(self):
        rows = self.rows()
        rows[0][0] = "../evil"
        self.write_list(rows)
        with self.assertRaises(unpack.UnpackError):
            unpack.unpack(self.iso, self.list, self.dst)
        self.assertFalse(os.path.exists(self.dst + ".tmp"))


if __name__ == "__main__":
    unittest.main()
