"""python tools/tests/test_prederr_compare.py (exit 0 = pass): made-up logs."""
import os
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import prederr_compare as pc

C = """kh2sora: PREDERR n=90 e=500.000 dz=0.000 mode=1 push=1 lag=0 x=300
kh2sora: ACOMBO pred swing=a300 d74=1 cmd=100
kh2sora: PREDERR n=118 e=2.000 dz=0.000 mode=12 push=1 lag=0 x=300
kh2sora: ACOMBO pred swing=a302 d74=2 cmd=140
kh2sora: PREDERR n=165 e=12.000 dz=0.000 mode=12 push=1 lag=0 x=300
kh2sora: PREDERR n=165 e=11.900 dz=0.000 mode=12 push=1 lag=0 x=300
kh2sora: PREDERR n=166 e=25.000 dz=0.000 mode=12 push=1 lag=0 x=300
kh2sora: ACOMBO pred swing=a302 d74=2 cmd=300
kh2sora: PREDERR n=390 e=30.000 dz=0.000 mode=12 push=1 lag=0 x=300""".split("\n")
H = """kh2sora: ECHO PUSHPULL 0
kh2sora: ECHO PART 0 SWING human2 nextbot lock
kh2sora: ACOMBO swing=a300 d74=1 d75=1 air=0 max=3 fin=1 cm=0 cmd=100
kh2sora: MOVE cmd ply=2 n=100 tc=1 mode=12 draw=0,0,0
kh2sora: ACOMBO swing=a302 d74=2 d75=1 air=0 max=3 fin=1 cm=0 cmd=140
kh2sora: MOVE cmd ply=2 n=140 tc=2 mode=12 draw=0,0,0
kh2sora: MOVE extern d=9.0 draw=0,0,0 origin=0,0,0 phys=- gnd=-
kh2sora: MOVE cmd ply=2 n=166 tc=3 mode=12 draw=0,0,0
kh2sora: MOVE extern d=9.0 draw=0,0,0 origin=0,0,0 phys=- gnd=-
kh2sora: MOVE cmd ply=3 n=167 tc=3 mode=12 draw=0,0,0
kh2sora: ECHO PUSHPULL 1
kh2sora: ACOMBO swing=a302 d74=2 d75=1 air=0 max=3 fin=1 cm=0 cmd=300
kh2sora: MOVE cmd ply=2 n=300 tc=9 mode=12 draw=0,0,0
kh2sora: MOVE shadow put back ply=2 n=1 why=pull d=9.000 phys0=0 phys1=0 origin=0,0,0""".split("\n")

r = {(x["sec"], x["motion"]): x for x in pc.rows("c", C)}
a = r[("-", "a302")]
assert (a["swings"], a["lines"], a["any"], a["n9"], a["n20"], a["max"]) == (2, 2, 1, 1, 1, 25.0), a
assert a["median"] == 12.5 and a["extern"] == "-"
assert r[("-", "a300")]["max"] == 2.0
r = {(x["sec"], x["motion"]): x for x in pc.rows("c", C, pc.read_host(H))}
assert r[("0", "a302")]["extern"] == 1 and r[("0", "a302")]["pull"] == 0
assert r[("1", "a302")]["extern"] == 0 and r[("1", "a302")]["pull"] == 1 and r[("1", "a302")]["max"] == 0
r = pc.rows("c", C, pc.read_host(H), True)
assert any(x["part"] == "nextbot/lock" for x in r)
H2 = [l.replace("PART 0 SWING human2 nextbot lock", "PART 0 DRAG human2 nextbot nolock") for l in H]
r = {(x["sec"], x["part"], x["motion"]): x for x in pc.rows("c", C, pc.read_host(H2), True)}
assert r[("0*", "DRAG", "a302")]["extern"] == 1 and ("1", "-", "a302") in r and not any(k[0] == "0" for k in r), r
print("PASS prederr_compare")
