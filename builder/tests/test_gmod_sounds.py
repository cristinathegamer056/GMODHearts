"""gen/sounds.lua data (sound plan Task 1). Run from the repo root:
<kit>/python/python.exe -I -m unittest discover -s builder/tests -p test_gmod_sounds.py
Only made-up numbers here (a small fixture recipe and table, no KH2 data)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import devpaths  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, BUILDER)
from gmod import kbsounds, sounddata  # noqa: E402

LUAJIT = [p for p in (os.path.join(BUILDER, "..", "tools", "luajit", "bin", "luajit.exe"),
                      os.path.join(devpaths.ROOT, "tools", "luajit", "bin", "luajit.exe")) if os.path.isfile(p)]


def snd(key, vol=0.8, **kw):
    bank, i = key.split("#")
    b = bank.split("/")[1].split(".")[0]
    d = dict(file=f"se/{b}/{int(i):03d}.wav", rate=48000, channels=1, volume=vol)
    d.update(kw)
    return d


def fixture(ps2=False):
    se = lambda b, i: f"se/se{b:03d}.win32.scd#{i}"
    vo = lambda i: f"voice/us/battle/hb0_sora.win32.scd#{i}"
    step = lambda frame, idx, cycle: {"frame": frame, "kind": "sfx", "type": "footstep_sound", "cycle": cycle,
                                      "sounds": [se(705, idx + k) for k in range(4 if cycle else 1)]}
    recipe = {"actors": {"0": {
        "slots": {
            "7": {"frames": 64, "triggers": [step(48, 20, True), {"frame": 32, "kind": "sfx", "type": "play_sound",
                  "se": 300, "sounds": [se(0, 300)]}, step(16, 20, True)]},
            "838": {"frames": 52, "triggers": [{"frame": 0, "kind": "voice", "type": "vsb_voice2", "vtbl": 7,
                    "priority": 1, "choices": []}, step(26, 26, False)]},
            "18": {"frames": 8, "triggers": []},
        },
        "loops": {"18": {"from": 0.5}},
        "vtbl": {"0": {"vtbl": 7, "priority": 1, "choices": [{"vsb": 10 + k, "weight": 0, "sound": vo(10 + k)} for k in range(5)]},
                 "1": {"vtbl": 3, "priority": 1, "choices": [{"vsb": -3, "weight": 100}, {"vsb": 23, "weight": 0, "sound": vo(23)}]}},
        "hits": {"126": {"se": 500000, "sounds": [se(500, 0)]}, "127": {"se": 500001, "sounds": [se(500, 1)]}},
    }}, "system": {"lock_on": {"sound": se(0, 7)}, "lock_off": {"sound": se(0, 8)}, "cursor": {"sound": se(0, 1)}}}
    table = {}
    for k in ([se(705, i) for i in range(16, 30)] + [se(0, 300), se(0, 7), se(0, 8), se(0, 1), se(0, 999), se(500, 0), se(500, 1)]):
        table[k] = snd(k)
    for i in list(range(10, 15)) + [23, 99]:
        table[vo(i)] = {"file": f"voice/us/battle/hb0_sora/{i:03d}.wav", "rate": 48000, "channels": 1, "volume": 0.8}
    if ps2:
        table[se(705, 20)].update(variants=["se/se705/020_v1.wav", "se/se705/020_v2.wav"], volume=1.0)
    return recipe, table, {"walk": 7, "roll": 838, "fall": 18, "ghost": 9999}


class Sounds(unittest.TestCase):
    def build(self, **kw):
        r, t, s = fixture(kw.pop("ps2", False))
        return sounddata.build_sounds(r, t, s, kw.pop("se_present", True), **kw)

    def test_walk_triggers(self):
        w = self.build()["motions"]["walk"]
        self.assertEqual(w["len"], 64)
        self.assertEqual(w["trig"], [
            {"f": 16, "kind": "step", "step": 20, "cycle": True},
            {"f": 32, "kind": "se", "key": "se/se000.win32.scd#300"},
            {"f": 48, "kind": "step", "step": 20, "cycle": True}])
        self.assertNotIn("ghost", self.build()["motions"])
        self.assertNotIn("loop_from", w)
        self.assertEqual(self.build()["motions"]["fall"]["loop_from"], 4)

    def test_magic_rows(self):   # magic task 4: the spell elements' sounds (recipe "effects"), Sora only
        r, t, s = fixture()
        k = "se/se000.win32.scd#999"
        r["effects"] = {"fire_1.2": {"sounds": [k], "se": 999, "wait": 0.1}, "cure_3.4": {"sounds": [], "wait": 0.0},
                        "magnet_1.3": {"sounds": [k], "wait": 0.0}, "blizzard_2.1": {"sounds": [k], "wait": 0.0}}
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["magic"], {"fire_1.2": {"key": k, "wait": 6}, "blizzard_2.1": {"key": k, "wait": 0},
                                      "magnet_1.3": {"key": k, "wait": 0}})
        self.assertIn(k, d["files"])
        self.assertEqual(self.build()["magic"], {}, "a recipe without them: an empty table")

    def test_form_casters_and_own_hit_bank(self):
        """anti task 6: a form that moves by its own motions plays every effect caster's sound; bank 503 hits are keyed 3000 + cue"""
        r, t, s = fixture()
        r["effects"] = {"anti.0": {"sounds": ["se/se500.win32.scd#1"], "wait": 0.1}}
        r["actors"]["0"]["slots"]["7"]["triggers"].append({"type": "effect_caster", "frame": 3, "fx": "anti.0"})
        r["actors"]["0"]["hits"]["474"] = {"se": 503014, "sounds": ["se/se503.win32.scd#14"]}
        t["se/se503.win32.scd#14"] = snd("se/se503.win32.scd#14")
        row = {"f": 9, "kind": "se", "fx": True, "key": "se/se500.win32.scd#1"}
        d = sounddata.build_sounds(r, t, s, True)
        self.assertIn(row, d["motions"]["walk"]["trig"])
        self.assertEqual(d["hit"][3014], "se/se503.win32.scd#14")
        self.assertIn("se/se503.win32.scd#14", d["files"])

    def test_voice_row(self):
        d = self.build()
        self.assertIn({"f": 0, "kind": "voice", "row": 7}, d["motions"]["roll"]["trig"])
        self.assertEqual(d["vtbl"][7]["pri"], 1)
        self.assertEqual(len(d["vtbl"][7]["choices"]), 5)

    def test_roxas_rows(self):
        """his rows hold only lines this build has a clip for; a row without any is not his (the game then plays his row 7)"""
        r, t, s = fixture()
        v = lambda i: f"voice/us/battle/tt0_roxas.win32.scd#{i}"
        t[v(5)] = {"file": "voice/us/battle/tt0_roxas/005.wav", "rate": 48000, "channels": 1, "volume": 0.8}
        r["actors"]["20"] = {"vtbl": {"0": {"vtbl": 0, "priority": 1, "choices": [{"vsb": 5, "weight": 0, "sound": v(5)}, {"vsb": 9, "weight": 0, "sound": v(9)}]},
                                      "2": {"vtbl": 2, "priority": 3, "choices": [{"vsb": 14, "weight": 0, "sound": v(14)}]},
                                      "3": {"vtbl": 3, "priority": 1, "choices": [{"vsb": -3, "weight": 100}, {"vsb": 31, "weight": 0, "sound": v(31)}]}}}
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["roxas_vtbl"], {0: {"pri": 1, "choices": [{"key": v(5), "w": 0}]}})
        self.assertIn(v(5), d["files"])
        self.assertNotIn("roxas_vtbl", self.build())

    def test_negative_choice_is_false(self):
        c = self.build()["vtbl"][3]["choices"]
        self.assertIs(c[0]["key"], False)
        self.assertEqual(c[0]["w"], 100)
        self.assertEqual(c[1]["key"], "voice/us/battle/hb0_sora.win32.scd#23")

    def test_subset_only(self):
        d = self.build()
        want = {"se/se000.win32.scd#300", "se/se000.win32.scd#7", "se/se000.win32.scd#8",
                "se/se500.win32.scd#0", "se/se500.win32.scd#1", "voice/us/battle/hb0_sora.win32.scd#23"}
        want |= {f"se/se705.win32.scd#{i}" for i in range(16, 27)}
        want |= {f"voice/us/battle/hb0_sora.win32.scd#{i}" for i in range(10, 15)}
        want |= {"se/se000.win32.scd#1"}   # HUD H1 task 6: the ui table's cursor (system "cursor")
        self.assertEqual(set(d["files"]), want)   # no #999, voice #99, se705 #27..29
        self.assertEqual(d["hit"], {0: "se/se500.win32.scd#0", 1: "se/se500.win32.scd#1"})
        self.assertEqual(d["lock"], {"on": "se/se000.win32.scd#7", "off": "se/se000.win32.scd#8"})
        self.assertEqual(sorted(d["step"]), list(range(16, 27)))
        f = d["files"]["se/se705.win32.scd#20"]
        self.assertEqual((f["file"], f["src"], f["vol"]), ("kh2sora/se/se705/020.wav", "sounds/se/se705/020.wav", 0.8))

    def test_ui_table(self):
        # HUD H1 task 6: the recipe "system" rows the HUD plays (UI names), each pointing at its clip
        r, t, s = fixture()
        r["system"] = {"cursor": {"sound": "se/se000.win32.scd#1"}, "danger": {"sound": "se/se000.win32.scd#9"},
                       "lock_on": {"sound": "se/se000.win32.scd#7"}}
        t["se/se000.win32.scd#9"] = snd("se/se000.win32.scd#9")
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["ui"], {"cursor": "se/se000.win32.scd#1", "danger": "se/se000.win32.scd#9"})
        self.assertIn("se/se000.win32.scd#9", d["files"])
        self.assertEqual(d["files"]["se/se000.win32.scd#9"]["file"], "kh2sora/se/se000/009.wav")
        r.pop("system")
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["ui"], {})

    def test_ui_game_over(self):
        """D-BOSS-82: se000 #19 at Sora's defeat (EXE(0x13)); mined for long, now the client plays it"""
        r, t, s = fixture()
        r["system"] = {"game_over": {"sound": "se/se000.win32.scd#19"}}
        t["se/se000.win32.scd#19"] = snd("se/se000.win32.scd#19")
        self.assertEqual(sounddata.build_sounds(r, t, s, True)["ui"], {"game_over": "se/se000.win32.scd#19"})

    def test_the_drive_orbs(self):
        """a Drive orb's own sounds (EXE: kinds 7 and 8 have 30 = it lands, 31 = taken) are effects at a place, not the HUD's; without them: no row"""
        r, t, s = fixture()
        r["system"] = {"orb_land": {"sound": "se/se000.win32.scd#30"}, "orb_get": {"sound": "se/se000.win32.scd#31"}}
        for n in (30, 31):
            t["se/se000.win32.scd#%d" % n] = snd("se/se000.win32.scd#%d" % n)
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual({k: v for k, v in d["effects"].items() if k.startswith("orb")}, {"orb_land": "se/se000.win32.scd#30", "orb_get": "se/se000.win32.scd#31"})
        self.assertFalse(any(k.startswith("orb") for k in d["ui"]))
        r.pop("system")
        self.assertNotIn("orb_get", sounddata.build_sounds(r, t, s, True)["effects"])

    def test_the_hp_and_mp_orbs(self):
        """what a Heartless leaves sounds as the Drive orbs do: each kind its own two (EXE rows 0, 1, 5, 6); one that is not in the build costs only itself"""
        r, t, s = fixture()
        ids = {"hporb_land": 12, "hporb_get": 16, "mporb_land": 13, "mporb_get": 17}
        r["system"] = {n: {"sound": "se/se000.win32.scd#%d" % i} for n, i in ids.items()}
        for n in (12, 16, 13):
            t["se/se000.win32.scd#%d" % n] = snd("se/se000.win32.scd#%d" % n)
        d = sounddata.build_sounds(r, t, s, True)["effects"]
        self.assertEqual({k: v for k, v in d.items() if "orb" in k}, {n: "se/se000.win32.scd#%d" % ids[n] for n in ("hporb_land", "hporb_get", "mporb_land")})

    def test_ui_boss_finish(self):
        # plan 3 Task 6: a boss's finish sound (se000 #23, DATA msn re_deadboss) is a system row the client plays by name
        r, t, s = fixture()
        r["system"] = {"boss_finish": {"sound": "se/se000.win32.scd#23"}}
        t["se/se000.win32.scd#23"] = snd("se/se000.win32.scd#23")
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["ui"], {"boss_finish": "se/se000.win32.scd#23"})
        self.assertEqual(d["files"]["se/se000.win32.scd#23"]["file"], "kh2sora/se/se000/023.wav")
        import importlib.util
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "sorabuild", "sounds", "mine",
                            "mine_misc.py")
        spec = importlib.util.spec_from_file_location("mine_misc_t6", path)
        mm = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mm)
        self.assertIn(("boss_finish", 23), mm.SYSTEM)
        self.assertLessEqual({("orb_land", 30), ("orb_get", 31)}, set(mm.SYSTEM))
        self.assertLessEqual({"orb_land", "orb_get"}, mm.OPTIONAL)
        # fix round 1: a player whose SCD lacks it loses only that sound (one warning), not the whole mine
        import contextlib
        import io
        real = mm.kh2snd.sound_record
        mm.kh2snd.sound_record = lambda cache, key: key != mm.kh2snd.se_key(23)
        try:
            err = io.StringIO()
            with contextlib.redirect_stdout(err):
                out = mm.mine_system({})
        finally:
            mm.kh2snd.sound_record = real
        self.assertNotIn("boss_finish", out)
        self.assertIn("cursor", out)
        self.assertEqual(err.getvalue().count("WARNING"), 1, err.getvalue())
        mm.kh2snd.sound_record = lambda cache, key: key != mm.kh2snd.se_key(1)
        try:
            with self.assertRaises(SystemExit):
                mm.mine_system({})
        finally:
            mm.kh2snd.sound_record = real

    def test_ps2_variants_and_stereo_prefix(self):
        f = self.build(ps2=True)["files"]["se/se705.win32.scd#20"]
        self.assertEqual(f["variants"], ["kh2sora/se/se705/020_v1.wav", "kh2sora/se/se705/020_v2.wav"])
        self.assertEqual(f["variants_src"], ["sounds/se/se705/020_v1.wav", "sounds/se/se705/020_v2.wav"])
        d = self.build(ps2=True, ps2_stereo=True)
        f = d["files"]["se/se705.win32.scd#20"]
        self.assertEqual(f["file"], ")kh2sora/se/se705/020.wav")
        self.assertEqual(f["src"], "sounds/se/se705/020.wav")
        self.assertEqual(f["variants"][0], ")kh2sora/se/se705/020_v1.wav")
        v = d["files"]["voice/us/battle/hb0_sora.win32.scd#10"]
        self.assertEqual(v["file"], "kh2sora/voice/us/battle/hb0_sora/010.wav")   # voices: no prefix

    def test_no_ps2_sfx(self):
        d = self.build(ps2=True, se_present=False)
        self.assertIs(d["se_present"], False)
        self.assertFalse([k for k in d["files"] if k.startswith("se/")])
        self.assertTrue([k for k in d["files"] if k.startswith("voice/")])
        self.assertTrue(self.build()["se_present"])
        self.assertIn("se/se000.win32.scd#300", self.build()["files"])

    def test_dur_from_wav(self):
        import wave
        tmp = tempfile.mkdtemp()
        try:
            p = os.path.join(tmp, "sounds", "se", "se705")
            os.makedirs(p)
            with wave.open(os.path.join(p, "020.wav"), "wb") as w:
                w.setnchannels(1), w.setsampwidth(2), w.setframerate(48000)
                w.writeframes(b"\0\0" * 24000)
            d = self.build(sound_dir=tmp)["files"]
            self.assertEqual(d["se/se705.win32.scd#20"]["dur"], 0.5)
            self.assertNotIn("dur", d["se/se705.win32.scd#21"])
        finally:
            shutil.rmtree(tmp)

    @unittest.skipUnless(LUAJIT, "no LuaJIT (tools\\luajit\\bin)")
    def test_lua_roundtrip(self):
        d = self.build(ps2=True, ps2_stereo=True)
        tmp = tempfile.mkdtemp()
        try:
            p = os.path.join(tmp, "sounds.lua")
            sounddata.write_lua(d, p, "test")
            chk = ("local t = dofile(arg[1]); local m = t.motions.walk; "
                   "print(t.version, tostring(t.se_present), m.len, #m.trig, m.trig[1].step, tostring(m.trig[1].cycle), m.trig[2].key, "
                   "t.motions.fall.loop_from, t.vtbl[7].pri, #t.vtbl[7].choices, tostring(t.vtbl[3].choices[1].key), "
                   "t.step[20], t.lock.on, t.hit[1], t.files['se/se705.win32.scd#20'].file, #t.files['se/se705.win32.scd#20'].variants)")
            out = subprocess.run([LUAJIT[0], "-e", chk.replace("arg[1]", repr(p.replace("\\", "/")))],
                                 capture_output=True, text=True, check=True).stdout.split()
            self.assertEqual(out, ["1", "true", "64", "3", "20", "true", "se/se000.win32.scd#300", "4", "1", "5", "false",
                                   "se/se705.win32.scd#20", "se/se000.win32.scd#7", "se/se500.win32.scd#1",
                                   ")kh2sora/se/se705/020.wav", "2"])
        finally:
            shutil.rmtree(tmp)


    def test_ps2_baked_vol_is_one(self):
        d = self.build(ps2=True, ps2_baked=True)
        self.assertEqual({e["vol"] for e in d["files"].values()}, {1.0})
        self.assertEqual(self.build()["files"]["se/se705.win32.scd#20"]["vol"], 0.8)

    def test_ps2_build_gets_no_paren_by_default(self):
        d = self.build(ps2=True, ps2_baked=True)
        self.assertFalse([e for e in d["files"].values() if e["file"].startswith(")")])

    def test_dur_longest_take(self):
        import wave
        tmp = tempfile.mkdtemp()
        try:
            p = os.path.join(tmp, "sounds", "se", "se705")
            os.makedirs(p)
            for n, frames in (("020.wav", 12000), ("020_v1.wav", 24000), ("020_v2.wav", 6000)):
                with wave.open(os.path.join(p, n), "wb") as w:
                    w.setnchannels(1), w.setsampwidth(2), w.setframerate(48000)
                    w.writeframes(b"\0\0" * frames)
            self.assertEqual(self.build(ps2=True, sound_dir=tmp)["files"]["se/se705.win32.scd#20"]["dur"], 0.5)
        finally:
            shutil.rmtree(tmp)

    def test_effect_guard_rows(self):
        # fx plan task 5: the Guard spark's own sound = the recipe "effects" rows system.11 / 12 / 13 (made-up ids here)
        r, t, s = fixture()
        se = lambda i: f"se/se000.win32.scd#{i}"
        r["effects"] = {"system.11": {"sounds": [se(40)], "se": 40, "wait": 0.0},
                        "system.12": {"sounds": [se(41)], "se": 41, "wait": 0.0},
                        "system.13": {"sounds": [se(41)], "se": 41, "wait": 0.0},
                        "system.0": {"sounds": [se(42)], "se": 42, "wait": 0.0},
                        "gravity_1.0": {"sounds": [se(43)], "se": 43, "wait": 0.1}}
        for i in (40, 41, 42, 43):
            t[se(i)] = snd(se(i))
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["effects"], {"sys0": se(42), "sys11": se(40), "sys12": se(41), "sys13": se(41)})
        self.assertIn(se(40), d["files"])
        self.assertIn(se(41), d["files"])
        self.assertNotIn(se(43), d["files"])   # a spell's row is not here
        self.assertEqual(self.build()["effects"], {})   # a recipe without "effects": none, no error

    def test_effect_wall_row_only_with_the_clip(self):
        # fx plan task 6: se500 #10 (the wall clank) gets an effects.wall row only when the sounds table carries it
        r, t, s = fixture()
        self.assertNotIn("wall", sounddata.build_sounds(r, t, s, True)["effects"])
        k = "se/se500.win32.scd#10"
        t[k] = snd(k)
        d = sounddata.build_sounds(r, t, s, True)
        self.assertEqual(d["effects"]["wall"], k)
        self.assertIn(k, d["files"])

    def test_drive_sounds_only_with_the_clips(self):
        # cl_sound.lua driveSound plays se000 #114 (drive start) / #115 (revert) by key: the build must bring their clips
        r, t, s = fixture()
        ks = ["se/se000.win32.scd#114", "se/se000.win32.scd#115"]
        self.assertFalse(set(ks) & set(sounddata.build_sounds(r, t, s, True)["files"]))
        for k in ks:
            t[k] = snd(k)
        self.assertLessEqual(set(ks), set(sounddata.build_sounds(r, t, s, True)["files"]))

    def test_effect_caster_sound(self):
        # aircombo2 task 5: an effect_caster trigger plays its effect row's sound (recipe "effects", made-up ids here);
        # an fx with no effects row (or a row without sounds) gives no trigger
        r, t, s = fixture()
        k = "se/se999.win32.scd#7"
        r["actors"]["0"]["slots"]["776"] = {"frames": 116, "triggers": [
            {"frame": 18, "type": "effect_caster", "kind": "fx", "fx": "sora.35"},
            {"frame": 20, "type": "effect_caster", "kind": "fx", "fx": "sora.99"},
            {"frame": 22, "type": "effect_caster", "kind": "fx", "fx": "sora.98"}]}
        r["effects"] = {"sora.35": {"sounds": [k], "se": 999007, "wait": 0.1}, "sora.98": {"se": 0, "wait": 0.0}}
        t[k] = snd(k)
        d = sounddata.build_sounds(r, t, dict(s, a343=776), True)
        # sndfix2 (D-AC2-10): the sound plays at the caster frame + the row's wait (0.1 s = 6 GFR at 60 GFR/s)
        self.assertEqual(d["motions"]["a343"]["trig"], [{"f": 24, "kind": "se", "fx": True, "key": k}])
        self.assertIn(k, d["files"])
        self.assertEqual(d["effects"], {})   # not an effects-table row (those are the Guard / wall ones)
        # s9 (user heard Explosion without its blast): every motion's casters sound, as KH2; only the Drive start / revert keys,
        # which cl_sound.lua driveSound plays itself, stay out (never twice)
        d = sounddata.build_sounds(r, t, dict(s, airrecover=776), True)
        self.assertEqual(d["motions"]["airrecover"]["trig"], [{"f": 24, "kind": "se", "fx": True, "key": k}])
        self.assertIn(k, d["files"])
        d = sounddata.build_sounds(r, t, dict(s, a330=776), True)
        self.assertEqual(d["motions"]["a330"]["trig"], [{"f": 24, "kind": "se", "fx": True, "key": k}])
        for own in ("se/se000.win32.scd#114", "se/se000.win32.scd#115"):
            t[own] = snd(own)
            r["effects"]["sora.35"]["sounds"] = [own]
            self.assertEqual(sounddata.build_sounds(r, t, dict(s, drivein=776), True)["motions"]["drivein"]["trig"], [])
        r["effects"] = {}
        d = sounddata.build_sounds(r, t, dict(s, a343=776), True)
        self.assertEqual(d["motions"]["a343"]["trig"], [])
        self.assertNotIn(k, d["files"])

    def test_shooting_form_sounds(self):
        # wisdom task 9: made-up numbers. A form that shoots hears its swings' casters and has its bullet ends' sounds; nobody else
        r, t, s = fixture()
        k, e, q = "se/se999.win32.scd#7", "se/se999.win32.scd#8", "se/se999.win32.scd#9"
        for x in (k, e, q):
            t[x] = snd(x)
        rows = {"frames": 50, "triggers": [{"frame": 10, "type": "effect_caster", "kind": "fx", "fx": "wisdom.25"}]}
        r["actors"]["11"] = {"slots": {"604": rows, "40": rows}}
        r["actors"]["0"]["slots"]["604"] = rows
        r["effects"] = {"wisdom.25": {"sounds": [k], "wait": 0.1}, "wisdom.21": {"sounds": [e], "wait": 0.0},
                        "wisdom.110": {"sounds": [q], "wait": 0.1}, "sora.110": {"sounds": [q], "wait": 0.1}}
        sl = {"a300": 604, "jump": 40}
        d = sounddata.build_sounds(r, t, sl, True, actor="11", shoots=True)
        self.assertEqual(d["motions"]["a300"]["trig"], [{"f": 16, "kind": "se", "fx": True, "key": k}])
        self.assertEqual(d["motions"]["jump"]["trig"], d["motions"]["a300"]["trig"])
        self.assertEqual(d["effects"], {"qrun": q, "shot21": e})
        self.assertTrue({k, e, q} <= set(d["files"]))
        d = sounddata.build_sounds(r, t, sl, True)
        self.assertEqual((d["motions"]["a300"]["trig"], d["effects"]), ([{"f": 16, "kind": "se", "fx": True, "key": k}], {"qrun": q}))

    def test_effect_caster_wait(self):
        # sndfix2 (D-AC2-10): every effect-row sound plays at its row's wait: f = caster frame + round(wait * 60) GFR;
        # a row with wait 0 keeps its caster frame; trigger rows stay sorted by frame (made-up ids)
        r, t, s = fixture()
        k1, k2, k3 = "se/se999.win32.scd#7", "se/se999.win32.scd#8", "se/se999.win32.scd#6"
        r["actors"]["0"]["slots"]["776"] = {"frames": 116, "triggers": [
            {"frame": 10, "type": "effect_caster", "kind": "fx", "fx": "sora.35"},
            {"frame": 12, "type": "effect_caster", "kind": "fx", "fx": "sora.36"},
            {"frame": 14, "type": "effect_caster", "kind": "fx", "fx": "sora.37"},
            {"frame": 13, "kind": "sfx", "type": "play_sound", "se": 300, "sounds": ["se/se000.win32.scd#300"]}]}
        r["effects"] = {"sora.35": {"sounds": [k1], "se": 999007, "wait": 0.1},
                        "sora.36": {"sounds": [k2], "se": 999008, "wait": 0.0},
                        "sora.37": {"sounds": [k3], "se": 999006, "wait": 4.1}}
        for k in (k1, k2, k3):
            t[k] = snd(k)
        d = sounddata.build_sounds(r, t, dict(s, a343=776), True)
        self.assertEqual([(x["f"], x["key"]) for x in d["motions"]["a343"]["trig"]],
                         [(12, k2), (13, "se/se000.win32.scd#300"), (16, k1), (260, k3)])
        self.assertEqual(sounddata.wait_gfr(0.1), 6)
        self.assertEqual(sounddata.wait_gfr(0.0), 0)
        self.assertEqual(sounddata.wait_gfr(None), 0)

    def test_missing_key_warns(self):
        import contextlib
        import io
        r, t, s = fixture()
        del t["se/se000.win32.scd#300"]
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            d = sounddata.build_sounds(r, t, s, True)
        self.assertNotIn("se/se000.win32.scd#300", d["files"])
        self.assertIn("se/se000.win32.scd#300", err.getvalue())


BAKE = devpaths.BAKE
RECIPE = os.path.join(BAKE, "sounds", "sounds_recipe.json")
TABLE = os.path.join(BAKE, "sounds", "kh2_sounds.kh.json")


class Air2Sounds(unittest.TestCase):   # aircombo2 task 5: the bake's own rows (DATA P_EX100.mset / 00battle / 00effect)
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE), "no bake sound data (tools/Build-KH2.ps1)")
    def test_sounds_air2(self):
        import json
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            r = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            t = json.load(f)
        d = sounddata.build_sounds(r, t, gc.load_slots(), True)
        trig = d["motions"]["a343"]["trig"]
        se = [(x["f"], x["key"]) for x in trig if x["kind"] == "se"]
        # the element effects sora.35..38 (spec: se999 sounds) at caster 18 / 32 / 48 / 80 + their rows' wait 0.1 s = 6 GFR
        # (sndfix2, D-AC2-10); 18 / 32 / 50 / 62 / 78 are play_sound rows (no wait)
        self.assertEqual(sorted({f for f, _ in se}), [18, 24, 32, 38, 50, 54, 62, 78, 86])
        for f, n in ((24, 7), (38, 8), (54, 6), (86, 151)):
            self.assertIn((f, f"se/se999.win32.scd#{n}"), se)
            self.assertIn(f"se/se999.win32.scd#{n}", d["files"])
        self.assertIn({"f": 0, "kind": "voice", "row": 5}, trig)
        self.assertIn({"f": 60, "kind": "voice", "row": 6}, trig)
        self.assertIn(6, d["vtbl"])
        for n in (0, 1, 5, 9):
            self.assertIn(n, d["hit"])
        for n in ("a340", "a341", "a345"):
            self.assertTrue(d["motions"][n]["trig"], n)
        # airrecover's effect_caster sora.0 @0 = se999 #1 plays (s8, approved)
        # its row's wait 0.1 s: f 6 (sndfix2)
        self.assertIn({"f": 6, "kind": "se", "fx": True, "key": "se/se999.win32.scd#1"}, d["motions"]["airrecover"]["trig"])


class GroundASounds(unittest.TestCase):   # abilities_a task 6: the bake's own rows (DATA P_EX100.mset / 00battle), read 2026-12-14
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE), "no bake sound data (tools/Build-KH2.ps1)")
    def test_sounds_ga(self):
        import json
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            r = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            t = json.load(f)
        d = sounddata.build_sounds(r, t, gc.load_slots(), True)

        def rows(n, kind):
            return [(x["f"], x.get("row", x.get("key"))) for x in d["motions"][n]["trig"] if x["kind"] == kind]
        # voices at trigger 14 frames
        self.assertEqual(rows("a311", "voice"), [(0, 4)])
        self.assertEqual(rows("a312", "voice"), [(0, 4), (30, 4)])
        self.assertEqual(rows("a313", "voice"), [(0, 4)])
        self.assertEqual(rows("a314", "voice"), [(0, 6)])
        self.assertEqual(rows("a318", "voice"), [(0, 4)])
        # se at trigger 2 / 19 frames (pinned keys)
        self.assertEqual(rows("a311", "se"), [(6, "se/se500.win32.scd#49")])
        self.assertEqual(rows("a312", "se"), [(8, "se/se500.win32.scd#43"), (30, "se/se500.win32.scd#48"),
                                              (52, "se/se500.win32.scd#49")])
        self.assertEqual(rows("a313", "se"), [(18, "se/se500.win32.scd#50")])
        self.assertEqual(rows("a314", "se"), [(5, "se/se500.win32.scd#53"), (24, "se/se500.win32.scd#43"),
                                              (36, "se/se999.win32.scd#5")])   # 36: its effect sora.32 (caster 30 + wait 6)
        self.assertEqual(rows("a318", "se"), [(10, "se/se000.win32.scd#307"), (11, "se/se500.win32.scd#44")])
        # the hit SE of their atkp rows (sound 500001 / 2 / 3 / 6 / 9 / 12)
        for n in (1, 2, 3, 6, 9, 12):
            self.assertEqual(d["hit"].get(n), f"se/se500.win32.scd#{n}", n)


class GroundBSounds(unittest.TestCase):   # abilities_b task 7: DATA P_EX100.mset triggers, read 2026-12-15
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE), "no bake sound data (tools/Build-KH2.ps1)")
    def test_sounds_gb(self):   # their atkp rows have no hit SE (sound -1: test_atkp_gb)
        import json
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            r = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            t = json.load(f)
        d = sounddata.build_sounds(r, t, gc.load_slots(), True)

        def rows(n):
            return [(x["f"], x["kind"], x.get("row", x.get("key", x.get("step")))) for x in d["motions"][n]["trig"]]
        self.assertEqual(rows("a315"), [(0, "voice", 6), (6, "se", "se/se999.win32.scd#38"), (18, "se", "se/se500.win32.scd#42"),
                                        (40, "se", "se/se999.win32.scd#42"), (78, "step", 26)])   # 6 / 40: the blast, effects sora.44 / .48
        self.assertEqual(rows("a319"), [(0, "voice", 4), (6, "step", 20), (8, "se", "se/se500.win32.scd#46"), (18, "step", 25),
                                        (20, "se", "se/se999.win32.scd#3"),
                                        (38, "step", 26)])


class GroundCSounds(unittest.TestCase):   # abilities_c: DATA P_EX100.mset triggers, read 2026-12-16
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE), "no bake sound data (tools/Build-KH2.ps1)")
    def test_sounds_gc(self):
        import json
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            r = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            t = json.load(f)
        d = sounddata.build_sounds(r, t, gc.load_slots(), True)

        def se(n):
            return [(x["f"], x["kind"], x.get("row", x.get("key", "").replace("se/se500.win32.scd", ""))) for x in d["motions"][n]["trig"]
                    if x["kind"] != "step"]
        E = "se/se999.win32.scd#"   # their effects' own sounds (caster + 6)
        self.assertEqual({n: se(n) for n in ("a310", "a316", "a320", "a321", "a342", "a346")}, {
            "a310": [(0, "voice", 4), (1, "se", "#42")], "a316": [(0, "voice", 6), (8, "se", E + "38"), (26, "se", "#44"), (34, "se", E + "39")],
            "a320": [(0, "voice", 4), (2, "se", "#42"), (24, "se", E + "40")], "a321": [(0, "voice", 4), (4, "se", "#53"), (6, "se", E + "1"), (35, "se", "#49")],
            "a342": [(0, "voice", 4), (16, "se", "#51"), (36, "se", "#49")], "a346": [(0, "voice", 7), (16, "se", "se/se000.win32.scd#169"),
                                                                              (18, "se", "#44"), (50, "voice", 6), (66, "se", E + "21")]})


class FormSounds(unittest.TestCase):   # drive task 3: a form's own recipe actor -> gen/<form>_sounds.lua
    def test_actor_rows(self):
        """build_sounds(actor="10") reads that actor's slots / hits / loops; a voice trigger whose vtbl row the actor lacks
        takes the trigger's own choices (the recipe row, DATA)"""
        r, t, s = fixture()
        a = r["actors"]["0"]
        r["actors"]["10"] = {"slots": {"7": a["slots"]["7"], "838": {"frames": 52, "triggers": [
            {"frame": 0, "kind": "voice", "type": "vsb_voice2", "vtbl": 9, "priority": 2,
             "choices": [{"vsb": 9, "weight": 3, "sound": "voice/us/battle/hb0_sora.win32.scd#9"}]}]}}, "vtbl": {}, "hits": {}}
        d = sounddata.build_sounds(r, t, s, True, actor="10")
        self.assertEqual(sorted(d["motions"]), sorted(n for n, sl in s.items() if str(sl) in ("7", "838")))
        self.assertEqual(d["vtbl"], {9: {"pri": 2, "choices": [{"key": "voice/us/battle/hb0_sora.win32.scd#9", "w": 3}]}})
        self.assertEqual(d["hit"], {})
        self.assertIsNone(sounddata.actor_rows(r, "99"))

    def test_write_form_sounds_none(self):
        """no rows for the actor in the recipe: no file, one log line"""
        import io
        import json
        from contextlib import redirect_stdout
        from gmod import compile as gc
        r, t, s = fixture()
        bake = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, bake)
        os.makedirs(os.path.join(bake, "sounds"))
        for n, v in (("sounds_recipe.json", r), ("kh2_sounds.kh.json", {"sounds": t})):
            with open(os.path.join(bake, "sounds", n), "w") as f:
                json.dump(v, f)
        gen = os.path.join(bake, "gen")
        os.makedirs(gen)
        open(os.path.join(gen, "valor_sounds.lua"), "w").close()   # stale
        buf = io.StringIO()
        with redirect_stdout(buf):
            gc.write_sounds(bake, s, gen, forms_slots={"valor": s})
        self.assertTrue(os.path.isfile(os.path.join(gen, "sounds.lua")))
        self.assertFalse(os.path.exists(os.path.join(gen, "valor_sounds.lua")))
        self.assertIn("convert: valor sounds: none in the recipe", buf.getvalue())


VALOR_MOTION = os.path.join(BAKE, "out", "forms", "valor_motion.bin")


class ValorSounds(unittest.TestCase):   # drive task 3: the bake's own actor 10 rows (DATA P_EX100_BTLF.mset via the recipe)
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE) and os.path.isfile(VALOR_MOTION),
                         "no bake sound data / Valor bake")
    def test_valor_sounds(self):
        """pinned 2026-12-14: the recipe HAS actor 10 rows; Valor's a300 (B300, slot 604) plays se500 #48 at 12, #49 at 32"""
        import json
        from gmod import combatdata, forms
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            recipe = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            table = json.load(f)
        self.assertIsNotNone(sounddata.actor_rows(recipe, forms.FORMS["valor"]["actor"]))
        picked = forms.pick_slots(gc.load_slots(), set(combatdata.skrm_slots(VALOR_MOTION)))
        d = sounddata.build_sounds(recipe, table, picked, True, actor="10")
        se = [(t["f"], t["key"]) for t in d["motions"]["a300"]["trig"] if t["kind"] == "se"]
        self.assertIn((12, "se/se500.win32.scd#48"), se)
        self.assertIn((32, "se/se500.win32.scd#49"), se)
        self.assertEqual(d["motions"]["a300"]["len"], 64)


MASTER_MOTION = os.path.join(BAKE, "out", "forms", "master_motion.bin")


class MasterSounds(unittest.TestCase):   # master task 3: recipe actor 13 (DATA P_EX100_TRIF.mset via the recipe, research R9)
    @unittest.skipUnless(os.path.isfile(RECIPE) and os.path.isfile(TABLE) and os.path.isfile(MASTER_MOTION),
                         "no bake sound data / Master bake")
    def test_master_sounds(self):
        import json
        from gmod import combatdata, forms
        from gmod import compile as gc
        with open(RECIPE, encoding="utf-8") as f:
            recipe = json.load(f)
        with open(TABLE, encoding="utf-8") as f:
            table = json.load(f)
        self.assertIsNotNone(sounddata.actor_rows(recipe, forms.FORMS["master"]["actor"]))
        picked = forms.pick_slots(gc.load_slots(), set(combatdata.skrm_slots(MASTER_MOTION)))
        for d in (sounddata.build_sounds(recipe, table, picked, True, actor="13"),
                  sounddata.build_sounds(recipe, table, gc.load_slots(), True)):   # the Aerial Dodge, Master and base
            m = d["motions"]["a160"]
            self.assertIn((1, "se/se999.win32.scd#19"), [(t["f"], t["key"]) for t in m["trig"] if t["kind"] == "se"])
            self.assertEqual((m["len"], m.get("loop_from")), (12, 4))


class BossSounds(unittest.TestCase):   # plan 5 Task 7: gen/sounds.lua boss.<name>
    SE, VO = "se/se393.win32.scd#%d", "voice/us/battle/n_roxas.win32.scd#%d"

    def build(self, snd=None, **kw):
        r, t, s = fixture()
        for i in (17, 81, 84):
            t[self.SE % i] = snd_row = snd_wav("se/se393", i)
        snd_row["loop"] = True   # 84, the last one
        for i in (4, 9):
            t[self.VO % i] = snd_wav("voice/us/battle/n_roxas", i)
        for i in (5, 6):
            t["se/se507.win32.scd#%d" % i] = snd_wav("se/se507", i)
        base = {"bank": 393, "voice": "n_roxas", "kb": {"light": None, "dark": None}, "se": [393017, 393084],
                "trig": {"roxas_4": {"len": 38, "loop_top": 14, "rows": [[4, "se", 393017], [9, "voice", 99]]},
                         "roxas_cap253": {"len": 210, "loop_top": 210, "rows": [[1, "se", 393081]]}}}
        return sounddata.build_sounds(r, t, s, True, bosses={"roxas": dict(base, **(snd or {}))}, **kw)

    def test_section(self):
        d = self.build()
        b = d["boss"]["roxas"]
        self.assertEqual(b["se"], {393000 + i: self.SE % i for i in (17, 81, 84)}, "every cue of his bank, by its KH2 id")
        self.assertEqual(b["voice"], {i: self.VO % i for i in (4, 9)}, "9 = his script's death line")
        self.assertEqual(b["trig"]["roxas_4"], [[4, "se", 393017], [9, "voice", 99]], "cue 99 has no clip: the row stays, nothing plays")
        self.assertEqual(b["trig"]["roxas_cap253"], [[1, "se", 393081]])
        self.assertEqual(b["len"], {"roxas_4": [38, 14], "roxas_cap253": [210, 210]})
        for k in list(b["se"].values()) + list(b["voice"].values()):
            self.assertIn(k, d["files"])
        self.assertIs(d["files"][self.SE % 84].get("loop"), True)
        self.assertNotIn("loop", d["files"][self.SE % 17])
        self.assertNotIn("boss", sounddata.build_sounds(*fixture(), True), "a bake without him: no section")

    def test_weapon_bank(self):
        """an id 500xxx = the cue in the hand's weapon bank (EXE); no bank there = the id as it is (se500)"""
        b = self.build({"kb": {"light": 507, "dark": 508}, "se": [500005]})["boss"]["roxas"]
        self.assertEqual(b["se"][500005], "se/se507.win32.scd#5")
        self.assertNotIn(500006, b["se"], "only the ones he uses")
        b = self.build({"se": [500001, 500099]})["boss"]["roxas"]
        self.assertEqual(b["se"][500001], "se/se500.win32.scd#1")
        self.assertNotIn(500099, b["se"], "no such clip: silent")

    def test_the_thrown_blades_hit_sound(self):
        """Data Axel plan Task 19: the cue his capture's blade rows name (roster blade_se) is a hit of Sora's: hit[14], and kbsounds.py takes it from there
        for the other Keyblades. Only with a boss who has it, only when the bake has the clip"""
        def hit(names, clip=True):
            r, t, s = fixture()
            if clip:
                t["se/se500.win32.scd#14"] = snd_wav("se/se500", 14)
            return sounddata.build_sounds(r, t, s, True, bosses={n: {"bank": 262, "voice": "n_axel_re", "trig": {}} for n in names})
        d = hit(["axel"])
        self.assertEqual(d["hit"].get(14), "se/se500.win32.scd#14")
        self.assertIn("se/se500.win32.scd#14", d["files"])
        self.assertIn(14, kbsounds.cues([d["files"]]))
        for names, clip in ((["roxas"], True), ([], True), (["axel"], False), (["made"], True)):
            self.assertNotIn(14, hit(names, clip)["hit"], (names, clip))

    def test_the_shared_sounds_of_an_enemys_effects(self):
        """ids under 1000 are cues of se000 (as system.11's 108): coming, leaving, beaten. One without a clip stays silent"""
        r, t, s = fixture()
        t["se/se000.win32.scd#105"] = snd_wav("se/se000", 105)
        d = sounddata.build_sounds(r, t, s, True, bosses={"largebody": {"bank": 202, "voice": "none", "trig": {}, "se": [105, 110]}})
        self.assertEqual(d["boss"]["largebody"]["se"], {105: "se/se000.win32.scd#105"})
        self.assertIn("se/se000.win32.scd#105", d["files"])

    def test_the_discs_lines_cut_each_other(self):
        """Sephiroth plan Task 13 (FOOTAGE): on the PS2 the second line of his combo is heard, on the HD versions it is lost. His disc build says so; Roxas and Axel as they were"""
        def cuts(name, **kw):
            r, t, s = fixture()
            return sounddata.build_sounds(r, t, s, True, bosses={name: {"bank": 363, "voice": name, "trig": {}}}, **kw)["boss"][name].get("cuts")
        self.assertEqual([cuts("sephiroth", ps2_baked=True), cuts("sephiroth"), cuts("roxas", ps2_baked=True), cuts("axel", ps2_baked=True)], [True, None, None, None])

    def test_no_se(self):
        r, t, s = fixture()
        d = sounddata.build_sounds(r, t, s, False, bosses={"roxas": {"bank": 393, "voice": "n_roxas", "trig": {}}})
        self.assertEqual(d["boss"]["roxas"]["se"], {}, "a bake older than his clips: an empty section, no error")

    def test_lua_text(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = os.path.join(tmp, "sounds.lua")
            sounddata.write_lua(self.build(), p)
            with open(p, encoding="ascii") as f:
                src = f.read()
        self.assertIn('["trig"]={["roxas_4"]={{4,"se",393017},{9,"voice",99}},', src)


def snd_wav(bank, i):
    return {"file": "%s/%03d.wav" % (bank, i), "rate": 48000, "channels": 1, "volume": 0.7}


@unittest.skipUnless(os.path.isfile(os.path.join(os.environ.get("GMODSORA_BAKE", ""), "sounds", "kh2_sounds.kh.json")), "no bake (GMODSORA_BAKE)")
class RealBossSounds(unittest.TestCase):
    def test_counts(self):
        """DATA (our notes): PC se393 has 67 playable cues, n_roxas 22 (that script said 20: it read the audio table too short; builder
        /tests/test_mine_runtime.py MoreStreamsThanSounds)"""
        import json
        bake = os.environ["GMODSORA_BAKE"]
        with open(os.path.join(bake, "sounds", "kh2_sounds.kh.json"), encoding="utf-8") as f:
            t = json.load(f)["sounds"]
        with open(os.path.join(bake, "out", "boss", "roxas", "roxas.json"), encoding="utf-8") as f:
            s = json.load(f)["snd"]
        b = sounddata.boss_section(s, t, lambda k: k)
        self.assertEqual((len(b["se"]), len(b["voice"])), (67, 22), "20: a bake from before plan 5 Task 8 fix round 1")
        for i in (393037, 393051, 393061, 393062):
            self.assertNotIn(i, b["se"], "KH2 has no audio for it either")
        for c in (20, 22):
            self.assertIn(c, b["voice"], "his motions 202, 204 and 210")
        self.assertTrue({393084, 393073, 393081, 393082, 393083} <= set(b["se"]) and 9 in b["voice"])
        self.assertEqual(b["trig"]["roxas_cap253"], [[1, "se", 393081], [120, "row", 5]])
        self.assertEqual(b["trig"]["roxas_212_161"], [[12, "voice", 27]])
        self.assertEqual(s["kb"], {"light": None, "dark": None}, "DATA: his Keyblades' .a.us has no sound bank")
        self.assertFalse([i for r in b["trig"].values() for _f, k, i in r if k == "se" and i // 1000 != 393], "and he uses no 500xxx")


class BuildInfo(unittest.TestCase):
    CASES = {"pc": ("source: Epic\nKH2 exe: x\n", (True, False)),
             "ps2_on": ("source: PS2 SLPM-66675 VER 1.01 abc\nPS2 sound effects: on\n", (True, True)),
             "ps2_off": ("source: PS2 SLPM-66675 VER 1.01 abc\nPS2 sound effects: off (-NoPS2Sfx)\n", (False, True))}

    def bake(self, text):
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp)
        if text is not None:
            with open(os.path.join(tmp, "build-info.txt"), "w") as f:
                f.write(text)
        return tmp

    def test_read_build_info(self):
        for name, (text, want) in self.CASES.items():
            self.assertEqual(sounddata.read_build_info(self.bake(text)), want, name)
        self.assertEqual(sounddata.read_build_info(self.bake(None)), (True, False))

    def test_write_sounds(self):
        import json
        from gmod import compile as gc
        r, t, s = fixture(ps2=True)
        for name, (text, (se, ps2)) in self.CASES.items():
            bake = self.bake(text)
            os.makedirs(os.path.join(bake, "sounds"))
            for n, v in (("sounds_recipe.json", r), ("kh2_sounds.kh.json", {"sounds": t})):
                with open(os.path.join(bake, "sounds", n), "w") as f:
                    json.dump(v, f)
            gen = os.path.join(bake, "gen")
            os.makedirs(gen)
            gc.write_sounds(bake, s, gen)
            with open(os.path.join(gen, "sounds.lua")) as f:
                lua = f.read()
            self.assertIn("se_present=" + ("true" if se else "false"), lua, name)
            self.assertNotIn('"file"=")', lua, name)
            self.assertNotIn('file="),', lua, name)
            self.assertNotIn(')kh2sora', lua, name)   # a PS2 build gets no stereo `)` prefix unless asked
            if ps2:
                self.assertNotIn('vol=0.8', lua, name)   # baked clips: 1.0
        # an older build without the json files: no sounds.lua, no crash
        bake = self.bake(self.CASES["pc"][0])
        gen = os.path.join(bake, "gen")
        os.makedirs(gen)
        out = os.path.join(bake, "addon")
        stale = os.path.join(out, "sound", "kh2sora", "se", "old.wav")
        os.makedirs(os.path.dirname(stale))
        open(stale, "wb").close()
        gc.write_sounds(bake, s, gen, out)
        self.assertFalse(os.path.exists(os.path.join(gen, "sounds.lua")))
        self.assertFalse(os.path.exists(stale))   # no stale clips when the sound data is missing


if __name__ == "__main__":
    unittest.main()
