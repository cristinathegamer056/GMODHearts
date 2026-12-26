"""builder/gmod/townpack.py and its reader core/townpack.lua: not one number is another one. Made-up numbers"""
import os
import subprocess
import sys
import tempfile
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.dirname(HERE), HERE]
from gmod import huddata, townpack   # noqa: E402
import devpaths   # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
LUAJIT = next((p for p in (os.path.join(d, "tools", "luajit", "bin", "luajit.exe") for d in (REPO, devpaths.ROOT)) if os.path.isfile(p)), None)
EDGES = [0, 1, -1, 127, -128, 128, -129, 32767, -32768, 32768, -32769, 8388607, -8388608, 8388608, 2 ** 31 - 1, -2 ** 31, 2 ** 31, 2 ** 46, -2 ** 46]


def parts():
    rng = np.random.default_rng(1)
    rows = np.stack([rng.integers(-20000, 20000, 300), rng.integers(0, 256, 300), rng.integers(-2 ** 24, 2 ** 24, 300), *[np.full(300, 255)] * 6], 1)
    return [[[1, rows.reshape(-1).tolist()], [2, (EDGES * 9)]], [[2, EDGES * 18], [70, rng.integers(-9, 9, 180).tolist()]], [], [[3, []]]]


class Pack(unittest.TestCase):
    def test_there_and_back(self):
        b = townpack.pack("tt99", "abc123", parts(), {70: 18})
        self.assertEqual(townpack.unpack(b), ("tt99", "abc123", parts()))

    def test_smaller(self):
        many = [[[1, [100, -200, 300, 40, 50, 255, 255, 255, 255] * 5000]]]
        self.assertLess(len(townpack.pack("tt99", "x", many, {})), len(huddata.lua(many)) / 50)

    def test_what_it_cannot_hold(self):
        """then the table stays text (towndata.py)"""
        for bad in ([1.5] * 9, [2 ** 48] * 9, [float("nan")] * 9, [1] * 10, [True] * 9, ["1"] * 9):
            with self.assertRaises((ValueError, TypeError), msg=str(bad[:1])):
                townpack.pack("tt99", "x", [[[1, bad]]], {})
        with self.assertRaises(ValueError):
            townpack.pack("tt99", "x", [[]] * 201, {})
        with self.assertRaises(ValueError):
            townpack.pack("tt99", "x", [[[70000, [1] * 9]]], {})

    @unittest.skipIf(LUAJIT is None, "no luajit (tools/Get-LuaJit.ps1)")
    def test_the_game_reads_the_same(self):
        """LuaJIT has no LZMA: `unpack` finds each block's bytes in a file of its own"""
        with tempfile.TemporaryDirectory() as d:
            d = d.replace("\\", "/")
            b = townpack.pack("tt99", "abc123", parts(), {70: 18})
            with open(d + "/a.dat", "wb") as f:
                f.write(b)
            for i, raw in enumerate(townpack.blocks(b), 1):
                with open("%s/%d.raw" % (d, i), "wb") as f:
                    f.write(raw)
            with open(d + "/want.lua", "w") as f:
                f.write("return " + huddata.lua(parts()))
            code = """package.path = '%s/addon/kh2sora/lua/?.lua;' .. package.path
                local Pack, G = require('kh2sora.core.townpack'), require('kh2sora.core.genload')
                local function rd(p) local f = assert(io.open(p, 'rb')) local b = f:read('*a') f:close() return b end
                local b, want = rd('%s/a.dat'), dofile('%s/want.lua')
                local blocks = assert(Pack.open(b, 'tt99', 'abc123', #want))
                for i, p in ipairs(want) do
                    local got = assert(Pack.part(b, blocks, i, function() return rd('%s/' .. i .. '.raw') end, G.hash))
                    assert(#got == #p)
                    for k, e in ipairs(p) do
                        assert(got[k][1] == e[1] and #got[k][2] == #e[2])
                        for j, v in ipairs(e[2]) do assert(got[k][2][j] == v, v) end
                    end
                end
                io.write('fine')""" % (REPO.replace("\\", "/"), d, d, d)
            r = subprocess.run([LUAJIT, "-e", code], capture_output=True, text=True)
            self.assertEqual((r.stdout, r.stderr), ("fine", ""))


if __name__ == "__main__":
    unittest.main()
