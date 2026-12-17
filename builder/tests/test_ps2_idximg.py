import os, struct, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "builder"))
sys.path.insert(0, HERE)
import ps2fix
from ps2 import iso, idximg


class HashTests(unittest.TestCase):
    def test_hash_known(self):
        # PUBLIC OpenKH: OpenKh.Kh2.Idx.GetHash32 / GetHash16, run on these made-up names (OpenKH OpenKh.Kh2.dll)
        known = {
            "00madeup.bin": (0x23E788D6, 0x099D),
            "msg/xx/madeup.bar": (0xB4B58970, 0xAABB),
            "000qq.idx": (0x28753279, 0xBF74),
            "obj/A.mdlx": (0x0E7E131E, 0x5C65),
            "voice/x.vsb": (0x2C7BD216, 0x0075),
        }
        for name, (h32, h16) in known.items():
            self.assertEqual(idximg.hash32(name), h32, name)
            self.assertEqual(idximg.hash16(name), h16, name)


class IdxTests(unittest.TestCase):
    def test_parse_flags(self):
        data = struct.pack("<I", 2)
        data += struct.pack("<IHHII", 0x11111111, 0x2222, 0x4000 | 2, 7, 5000)
        data += struct.pack("<IHHII", 0x33333333, 0x4444, 0x8000, 9, 100)
        d = idximg.parse_idx(data)
        a = d[(0x11111111, 0x2222)]
        self.assertEqual((a.compressed, a.streamed, a.blocks, a.offset, a.length), (True, False, 3, 7, 5000))
        b = d[(0x33333333, 0x4444)]
        self.assertEqual((b.compressed, b.streamed, b.blocks, b.offset, b.length), (False, True, 1, 9, 100))

    def test_parse_bad_size(self):
        with self.assertRaises(ValueError):
            idximg.parse_idx(struct.pack("<I", 2) + b"\0" * 16)
        with self.assertRaises(ValueError):
            idximg.parse_idx(b"\1")

    def test_block_size_hack(self):
        # PUBLIC OpenKH Idx.Entry.BlockLength: compressed + length >= 0x1000000 sets bit 0x1000
        data = struct.pack("<I", 1) + struct.pack("<IHHII", 1, 2, 0x4000 | 5, 0, 0x1000000)
        self.assertEqual(idximg.parse_idx(data)[(1, 2)].blocks, (5 | 0x1000) + 1)


class DecompressTests(unittest.TestCase):
    PAYLOADS = [bytes(3000), bytes(range(256)), b"abcabcabcXYZ" * 50 + b"\x01\x02\x01"]

    def test_decompress_roundtrip(self):
        for b in self.PAYLOADS:
            c = ps2fix.compress_simple(b)
            self.assertEqual(idximg.decompress(c, len(b)), b)
            self.assertEqual(idximg.decompress(c + bytes(2048), len(b)), b)  # sector padding
        self.assertLess(len(ps2fix.compress_simple(bytes(3000))), 100)  # back-references used

    def test_decompress_openkh_vector(self):
        # PUBLIC OpenKH: Img.Compress(new byte[20]) from OpenKh.Kh2.dll
        c = bytes.fromhex("000F0101000000001401")
        self.assertEqual(idximg.decompress(c, 20), bytes(20))

    def test_decompress_bad(self):
        c = ps2fix.compress_simple(b"hello hello hello")
        with self.assertRaises(ValueError):
            idximg.decompress(c, 5)
        with self.assertRaises(ValueError):
            idximg.decompress(bytes(10), 4)


class ImgTests(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.addCleanup(self.d.cleanup)

    def test_img_main_and_sub(self):
        files = {
            "00madeup.bin": bytes(range(256)) * 9,
            "obj/A.mdlx": b"MDLX" + bytes(5000) + b"tail" * 100,
            "000qq/voice/x.vsb": b"VSB!" * 700,
        }
        idx, img = ps2fix.make_idx(files, {"obj/A.mdlx"})
        p = os.path.join(self.d.name, "t.iso")
        with open(p, "wb") as f:
            f.write(ps2fix.make_iso({"SYSTEM.CNF": b"x", "KH2.IDX": idx, "KH2.IMG": img}))
        with iso.Iso(p) as i:
            k = idximg.Kh2Img(i)
            self.assertTrue(k.entry("KH2/obj/A.mdlx").compressed)
            self.assertEqual(k.read("KH2/00madeup.bin"), files["00madeup.bin"])
            self.assertEqual(k.read("KH2/obj/A.mdlx"), files["obj/A.mdlx"])
            self.assertEqual(k.read("000qq/voice/x.vsb"), files["000qq/voice/x.vsb"])
            self.assertTrue(k.exists("KH2/000qq.idx"))
            self.assertTrue(k.exists("000qq/voice/x.vsb"))
            for missing in ("KH2/nope.bin", "000qq/nope.vsb", "000zz/voice/x.vsb", "KH2/voice/x.vsb", "nope"):
                self.assertFalse(k.exists(missing), missing)
                with self.assertRaises(KeyError) as c:
                    k.read(missing)
                self.assertEqual(c.exception.args[0], missing)


if __name__ == "__main__":
    unittest.main()
