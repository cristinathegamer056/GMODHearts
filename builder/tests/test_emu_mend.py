"""builder/sorabuild/cs/shared/EmuMend.cs: KH2's arc tangent in OpenKH's Kh2AnimEmu when x is exactly 0 (the Samurai's slots 16 and 20). No KH2 data.
The tool: GMODSORA_SORABAKE=<sorabake.exe>, else the kit's when it was built from these sources"""
import json
import os
import re
import subprocess
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
SB = os.path.join(REPO, "builder", "sorabuild")
sys.path[:0] = [SB, os.path.join(REPO, "builder")]
import devpaths  # noqa: E402
import sb  # noqa: E402

KIT = devpaths.KIT
PLUS, MINUS = "3fc90fda", "bfc90fda"   # +-pi/2 as KH2 has them (EXE SLPM_666.75 EXE)


def tool():
    t = os.environ.get("GMODSORA_SORABAKE")
    if t:
        return t
    try:
        with open(os.path.join(KIT, "kit.json"), encoding="utf-8") as f:
            stale = sb.kit_stale(json.load(f), ["sorabake"])
    except OSError:
        return None
    return None if stale else os.path.join(KIT, "tools", "sorabake", "sorabake" + sb.EXE)


class Sources(unittest.TestCase):
    def test_the_kit_hash_knows_every_shared_file(self):
        """a change in a shared file must make the kit's tool stale"""
        for t in ("sorabake", "partybake"):
            with open(os.path.join(SB, "cs", t, t + ".csproj"), encoding="utf-8") as f:
                want = sorted(re.findall(r'Include="\.\./shared/(\w+\.cs)"', f.read()))
            self.assertEqual(sorted(sb.SHARED_CS[t]), want, t)
            self.assertEqual(sorted(os.path.basename(p) for p in sb.src_files(t) if os.path.basename(os.path.dirname(p)) == "shared"), want, t)

    def test_no_pose_goes_past_it(self):
        with open(os.path.join(SB, "cs", "sorabake", "Program.cs"), encoding="utf-8") as f:
            self.assertNotIn("GetAnimProvider(", f.read())


@unittest.skipUnless(tool(), "no sorabake of these sources (Update-Kit, or GMODSORA_SORABAKE)")
class Atan2(unittest.TestCase):
    def ask(self, y, x, q):
        env = {k: v for k, v in os.environ.items() if not k.startswith("SORABAKE_")}
        env.setdefault("DOTNET_ROOT", os.path.join(KIT, "dotnet"))
        r = subprocess.run([tool(), "atan2", repr(y), repr(x), repr(q)], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)
        return r.stdout.strip()

    def test_x_zero(self):
        for y in (1.0, 2.5e-05, 3e10):
            for x in (0.0, -0.0):
                for q in (1.0, -7.25):   # what was left in Q must not matter
                    self.assertEqual(self.ask(y, x, q), PLUS, (y, x, q))
                    self.assertEqual(self.ask(-y, x, q), MINUS, (-y, x, q))


if __name__ == "__main__":
    unittest.main()
