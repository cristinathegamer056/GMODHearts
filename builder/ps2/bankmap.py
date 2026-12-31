"""DEV, LOCAL: map every PC SCD sound bank of kit/kh2_files.json to its PS2 source and prove the ids line up.

  python -I builder/ps2/bankmap.py --iso <iso> --pc <PC KH2 extract> --kitlist builder/sorabuild/kit/kh2_files.json
      --list builder/sorabuild/kit/kh2_files_ps2.json --recipe <sounds_recipe.json> --out <banks.json>
  python -I builder/ps2/bankmap.py --survey --iso <iso> --pc <PC KH2 extract> --out <survey.json>

Reads the PS2 bytes straight from the ISO (Kh2Img) and the PC SCDs from the PC extract. Writes names, counts, offsets
and sha256 only (no game bytes). `mklist.py --banks <banks.json>` merges `sources` + `banks` into the PS2 list.

Where a PC bank's PS2 source is looked for, in this order (plan Task 5):
  1. same name: `se/seNNN.seb` / `voice/us/battle/<name>.vsb` in KH2.IDX or a sub-IDX (SUBS);
  2. an `obj/*.a.fm`: se banks = the type-31 SeBlock whose u16 bank (+8) is NNN (the PS2 entry has no "se/obj/seNNN"
     name, DATA); voice banks = the type-34 IopVoice entry of the object whose PC `.a.us` type-34 stub names
     "voice/battle/us/<name>". Candidates: every obj/*.a.us of the PC extract, renamed, plus EXTRA_OBJ;
  3. otherwise unmapped (listed, proven false).
A bank is proven when the counts are equal (CAPPED: the PS2 count equals the cap and every used id is below it; PS2
larger than the PC: proven to the PC count), every id the recipe uses is playable on the PC and present on the PS2
(superset banks: or excluded), and every WD its present sounds name (but NO_WD's) is provided by its source with the right bank id
(wd_proof; a missing WD, a wrong bank id, an .a.fm without a type-32 entry or a sound naming another object's WD =
not proven), and every driver-slot WD (program_slot 2 / 3 = se/wave0000.wd / se/wave0001.wd) its sounds use is on
the disc with the right header id (slot_wd_proof, Task 11; rows "slot_wd"). excluded_ids = every id below max_id whose slot pattern differs (all banks). ids >= max_id and
excluded_ids count as absent on the PS2 path (see prove).
"""
import argparse
import collections
import glob
import hashlib
import json
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "sorabuild", "sounds", "mine"))
from ps2 import iso as _iso, idximg  # noqa: E402
from ps2.seb import SebBank, bar_entry  # noqa: E402
from ps2.vsb import Vsb  # noqa: E402
from ps2.wd import Wd  # noqa: E402

# DATA (KH2.IDX of SLPM-66675, names from PUBLIC OpenKH's IdxImg name list): the 19 sub-IDX
SUBS = ["000hb", "000mu", "000di", "000ca", "000al", "000tt", "000po", "000gumi", "000es", "000lk", "000eh", "000tr",
        "000wm", "000wi", "000lm", "000nm", "000bb", "000dc", "000he"]
# DATA survey s7 (bankmap --survey over every .a.fm on the disc): objects whose SeBlock a PC bank needs but whose
# .a.us is not in the PC extract. W_EX000 holds bank 503 (the only holder on the disc).
EXTRA_OBJ = ["obj/W_EX000.a.fm"]
# DATA s6 research + s7 survey: se729 has 464 sounds on the PC and 60 on the PS2; only ids < 60 can line up.
CAPPED = {"se/se729.win32.scd": 60}
# DATA (every .a.fm on the disc read, 2026-12-29): sounds that name a WD which neither their bank's source nor any other file of the disc has ({bank: {sound: that WD}}). Such a
# sound is as an empty slot, silent in a disc build; the rest of its bank stands. se266 37 (Xaldin's; only his effect 14 names it) is another object's leftover: WD 256
NO_WD = {"se/se266.win32.scd": {37: 256}}
SE_DIR, VOICE_DIR = "se/", "voice/us/battle/"


def prove(pc_present, ps2_present, used, cap=None):
    """pc_present / ps2_present: one bool per id (PC: the SCD sound is playable; PS2: the slot is not empty).

    Three cases:
      - equal counts: proven when every used id is present on both; max_id = the count;
      - cap (CAPPED, PS2 smaller than the PC): the PS2 count must equal the cap and every used id be below it;
      - PS2 larger than the PC (project decision, Task 5): proven to the PC count (`proven_to`); ids below it
        whose patterns differ are `excluded_ids` (absent on the PS2 path); a used id among them is `left_out`
        (listed, does not block the proof).
    In every case `excluded_ids` = the ids below the limit whose patterns differ (absent on the PS2 path, Task 6); only
    the superset case lets a used id among them through as `left_out`.
    Returns {proven, max_id, proven_to (None unless the PS2 has more ids), missing (used ids not present on both and
    not left out), excluded_ids, left_out, pattern_diff (ids below the limit where the patterns differ; info)}."""
    npc, nps = len(pc_present), len(ps2_present)
    superset = cap is None and nps > npc
    if cap is not None:
        n, counts_ok = cap, nps == cap <= npc
    elif superset:
        n, counts_ok = npc, True
    else:
        n, counts_ok = nps, npc == nps
    lim = min(n, npc, nps)
    diff = [i for i in range(lim) if bool(pc_present[i]) != bool(ps2_present[i])]
    excluded = diff  # (Task 6) every case: the ids below the limit whose slot pattern differs are absent on the PS2 path
    # a used id among them: left out (listed) only when the PS2 has more ids (project decision); else it blocks the proof
    left_out = sorted(i for i in set(used) if i in excluded) if superset else []
    missing = sorted(i for i in set(used) if i not in left_out and
                     not (0 <= i < n and i < nps and ps2_present[i] and i < npc and pc_present[i]))
    ok = counts_ok and not missing
    return {"proven": ok, "max_id": n if ok else None, "proven_to": (n if ok else None) if superset else None,
            "missing": missing, "excluded_ids": excluded if ok else [], "left_out": left_out if ok else [],
            "pattern_diff": diff}


def wd_proof(sound_wds, wds):
    """WD availability is part of the proof (Task 5 review carry, fail closed).
    sound_wds: {sound id: WD bank id it names (sound +1)} of the PS2 bank's present sounds;
    wds: {WD id: the bank id in that WD's header} of the WDs the bank's source provides (same-name bank: the
    se/waveNNNN.wd files found on the disc, keyed NNNN; .a.fm bank: its type-32 entry, keyed by its header id).
    -> [problems]; any problem = the bank is not proven."""
    probs = []
    for wid in sorted(set(sound_wds.values())):
        if wid not in wds:
            n = sum(1 for v in sound_wds.values() if v == wid)
            probs.append("%d sounds name WD %d, which the source does not provide" % (n, wid))
        elif wds[wid] != wid:
            probs.append("WD %d's header says bank %d" % (wid, wds[wid]))
    return probs


def no_wd(rel, sound_wds, have):
    """the sounds of the bank rel that NO_WD lets off: named there with the very WD they name, and it is not there"""
    return [i for i, w in sorted(NO_WD.get(rel, {}).items()) if sound_wds.get(i) == w and w not in have]


def slot_wd_proof(raws, have):
    """project decision: the driver-slot WDs (program_slot 0x21: slot 2 = se/wave0000.wd, 3 = se/wave0001.wd, seb.SLOT_WD;
    ps2-seb.md s5) are part of the bank proof, fail closed.
    raws: {sound id: SebBank.raw} of the bank's present sounds; have: {slot WD name: the bank id in its header} of
    the slot WDs found on the disc. Parses the sound bodies (dev tool; the miner never does, P3).
    -> ({slot WD name: sounds using it}, [problems]); a slot WD's header id must be the number in its name."""
    from ps2.seb import SLOT_WD, SebError, parse
    need, probs = collections.Counter(), []
    for i in sorted(raws):
        try:
            tracks = parse(raws[i], "sound %d" % i)
        except SebError as e:
            probs.append("does not parse: %s" % e)
            continue
        names = set()
        for ev in tracks:
            for _, op, args in ev:
                if op != "program_slot" or args[0] >= 0x10:      # >= 0x10 = the sound's own WD
                    continue
                if args[0] not in SLOT_WD:
                    probs.append("sound %d: program_slot %d (no WD known for that driver slot)" % (i, args[0]))
                else:
                    names.add(SLOT_WD[args[0]])
        need.update(names)
    for name in sorted(need):
        want = int(os.path.basename(name)[4:8])
        if name not in have:
            probs.append("%d sounds use %s, which is not on the disc" % (need[name], name))
        elif have[name] != want:
            probs.append("%s's header says bank %d" % (name, have[name]))
    return dict(need), probs


def _read(p):
    with open(p, "rb") as fh:
        return fh.read()


def _sha(d):
    return hashlib.sha256(d).hexdigest()


class Disc:
    def __init__(self, iso_path):
        self.iso = _iso.Iso(iso_path)
        self.img = idximg.Kh2Img(self.iso)
        self._c = {}

    def find(self, name):
        """KH2 first, then the sub-IDX in SUBS order: [Kh2Img paths]"""
        return [s + "/" + name for s in ["KH2"] + SUBS if self.img.exists(s + "/" + name)]

    def read(self, p):
        if p not in self._c:
            self._c[p] = self.img.read(p)
        return self._c[p]


def pc_objects(pc):
    """{rel 'obj/X.a.us': pc path from the extract root} (last package wins, like kh2snd.kh2_file)"""
    out = {}
    for p in sorted(glob.glob(os.path.join(glob.escape(pc), "kh2_*", "original", "obj", "*.a.us"))):
        rel = os.path.relpath(p, pc).replace("\\", "/")
        out["obj/" + os.path.basename(p)] = rel
    return out


def pc_voice_stubs(pc, objs):
    """{voice name: [obj rel .a.us]} from the PC type-34 stubs ("voice/battle/us/<name>" at +16)"""
    out = collections.defaultdict(list)
    for rel, p in objs.items():
        e = bar_entry(_read(os.path.join(pc, p)), 34)
        if e:
            m = re.match(rb"voice/battle/us/([0-9a-z_]+)\0", e[16:])
            if m:
                out[m.group(1).decode()].append(rel)
    return out


class Finder:
    def __init__(self, disc, pc):
        self.disc, self.pc = disc, pc
        self.objs = pc_objects(pc)
        self.voice_stubs = pc_voice_stubs(pc, self.objs)
        self._sebidx = None

    def candidates(self):
        names = sorted({r[:-len(".a.us")] + ".a.fm" for r in self.objs} | set(EXTRA_OBJ))
        out = []
        for n in names:
            out += self.disc.find(n)
        return out

    def seb_index(self):
        """{bank: [Kh2Img path of an .a.fm whose type-31 SeBlock has that bank]}"""
        if self._sebidx is None:
            self._sebidx = collections.defaultdict(list)
            for p in self.candidates():
                e = bar_entry(self.disc.read(p), 31)
                if e and e[:8] == b"SeBlock\0":
                    self._sebidx[struct.unpack_from("<H", e, 8)[0]].append(p)
        return self._sebidx

    def se(self, num):
        hit = self.disc.find("se/se%03d.seb" % num)
        if hit:
            return {"how": "same name", "seb": hit[0]}
        hit = self.seb_index().get(num)
        if hit:
            return {"how": "a.fm type 31", "afm": hit}
        return None

    def voice(self, name):
        hit = self.disc.find("voice/us/battle/%s.vsb" % name)
        if hit:
            return {"how": "same name", "vsb": hit[0]}
        afm = []
        for rel in sorted(self.voice_stubs.get(name, [])):
            for p in self.disc.find(rel[:-len(".a.us")] + ".a.fm"):
                if bar_entry(self.disc.read(p), 34) is not None:
                    afm.append(p)
        if afm:
            return {"how": "a.fm type 34", "afm": afm}
        return None


def _pc_rel(ps2_path):
    return ps2_path.split("/", 1)[1][:-len(".a.fm")] + ".a.us" if ps2_path.endswith(".a.fm") else ps2_path.split("/", 1)[1]


def _pick_afm(paths, files_by_ps2):
    """KH2 main first; among those the one already in the list's files; else the first by name."""
    return sorted(paths, key=lambda p: (not p.startswith("KH2/"), p not in files_by_ps2, p))[0]


def recipe_used(recipe):
    """{bank rel 'se/se500.win32.scd': sorted used ids} (both packages of a rel together)"""
    out = collections.defaultdict(set)
    for k in recipe["sounds"]:
        rel, idx = k.split("#")
        out[rel].add(int(idx))
    return {k: sorted(v) for k, v in out.items()}


def build(disc, pc, kitlist, lst, recipe):
    import kh2snd  # PC reader, unchanged
    f = Finder(disc, pc)
    files_by_ps2 = {r[1]: r[0] for r in lst["files"]}
    files_pc = {r[0] for r in lst["files"]}
    used = recipe_used(recipe)
    banks, table, sources = {}, [], {}

    def add_source(pkg, ps2):
        """the PC-layout path of a PS2 file (same pkg as the PC SCD), as a sources row unless `files` has it"""
        if ps2 in files_by_ps2:
            return files_by_ps2[ps2].split("/original/", 1)[1]
        pcp = "%s/original/%s" % (pkg, _pc_rel(ps2))
        if pcp not in files_pc:
            d = disc.read(ps2)
            row = [pcp, ps2, len(d), _sha(d)]
            if pcp in sources and sources[pcp] != row:
                raise SystemExit("two PS2 sources for %s" % pcp)
            sources[pcp] = row
        return _pc_rel(ps2)

    rows = [r[0] for r in kitlist["files"] if r[0].endswith(".win32.scd")]
    by_rel = collections.OrderedDict()
    for p in rows:
        by_rel.setdefault(p.split("/original/", 1)[1], []).append(p.split("/", 1)[0])
    for rel, pkgs in by_rel.items():
        kind = "se" if rel.startswith(SE_DIR) else "voice" if rel.startswith(VOICE_DIR) else None
        if kind is None:
            continue
        scd = kh2snd.Scd(os.path.join(pc, pkgs[0], "original", rel))
        pc_present = [scd.playable(i) is not None for i in range(len(scd.snd_offs))]
        u = used.get(rel, [])
        name = os.path.basename(rel)[:-len(".win32.scd")]
        rec = {"kind": kind, "pc_count": len(pc_present), "count": None, "proven": False, "max_id": None,
               "used": len(u), "note": ""}
        notes, wd_probs = [], []

        def slot_rows(b, pkgs):
            """(Task 11) the slot WDs the bank's sounds use: rec["slot_wd"], proof problems into wd_probs"""
            have, paths = {}, {}
            for name in ("se/wave0000.wd", "se/wave0001.wd"):
                w = disc.find(name)
                if w:
                    have[name], paths[name] = Wd(disc.read(w[0])).bank_id, w[0]
            need, probs = slot_wd_proof({i: b.raw(i) for i in range(b.count) if b.has(i)}, have)
            wd_probs.extend(probs)
            rows = []
            for name in sorted(need):
                if name in paths:
                    for pk in pkgs:
                        fr = add_source(pk, paths[name])
                    rows.append({"file": fr, "ps2": paths[name], "sounds": need[name]})
            if rows:
                rec["slot_wd"] = rows

        if kind == "se":
            hit = f.se(int(name[2:]))
            ps2_present = None
            if hit and hit["how"] == "same name":
                d = disc.read(hit["seb"])
                b = SebBank(d)
                for pk in pkgs:
                    rec["seb"] = {"file": add_source(pk, hit["seb"]), "ps2": hit["seb"]}
                if b.bank != int(name[2:]):
                    wd_probs.append("%s says bank %d" % (hit["seb"], b.bank))
                sound_wds = {i: b.sound_wd(i) for i in range(b.count) if b.has(i)}
                wds = collections.Counter(sound_wds.values())
                wd_rows, have = [], {}
                for wid, _ in wds.most_common():
                    w = disc.find("se/wave%04d.wd" % wid)
                    if not w:
                        continue
                    have[wid] = Wd(disc.read(w[0])).bank_id
                    for pk in pkgs:
                        fr = add_source(pk, w[0])
                    wd_rows.append({"file": fr, "ps2": w[0], "sounds": wds[wid]})
                wd_probs += wd_proof(sound_wds, have)
                slot_rows(b, pkgs)
                if wd_rows:
                    rec["wd"] = wd_rows[0]
                if len(wd_rows) > 1:
                    rec["wd_more"] = wd_rows[1:]
                ps2_present = b.present()
            elif hit:
                pick = _pick_afm(hit["afm"], files_by_ps2)
                d = disc.read(pick)
                e31, e32 = bar_entry(d, 31), bar_entry(d, 32)
                b = SebBank(e31)
                same = sum(bar_entry(disc.read(p), 31) == e31 and bar_entry(disc.read(p), 32) == e32
                           for p in hit["afm"])
                for pk in pkgs:
                    fr = add_source(pk, pick)
                rec["seb"] = {"file": fr, "ps2": pick, "bar_type": 31}
                have = {}
                if e32 is None:
                    wd_probs.append("%s has no type-32 (WD) entry" % pick)
                else:
                    w = Wd(e32)
                    rec["wd"] = {"file": fr, "ps2": pick, "bar_type": 32}
                    have[w.bank_id] = w.bank_id
                    if w.bank_id != b.bank:
                        wd_probs.append("WD bank %d != SEB bank %d" % (w.bank_id, b.bank))
                sound_wds = {i: b.sound_wd(i) for i in range(b.count) if b.has(i)}
                off = no_wd(rel, sound_wds, have)
                wd_probs += wd_proof({i: w for i, w in sound_wds.items() if i not in off}, have)
                slot_rows(b, pkgs)
                notes.append("%d .a.fm hold this bank, %d with identical type 31+32 entries" % (len(hit["afm"]), same))
                ps2_present = [x and i not in off for i, x in enumerate(b.present())]
                if off:
                    notes.append("no WD on the disc for %s" % off)
            if ps2_present is not None:
                rec["count"] = len(ps2_present)
                rec["ps2_present"] = sum(ps2_present)
                r = prove(pc_present, ps2_present, u, CAPPED.get(rel))
        else:
            hit = f.voice(name)
            if hit and hit["how"] == "same name":
                v = Vsb(disc.read(hit["vsb"]))
                for pk in pkgs:
                    fr = add_source(pk, hit["vsb"])
                rec["vsb"] = {"file": fr, "ps2": hit["vsb"]}
            elif hit:
                pick = _pick_afm(hit["afm"], files_by_ps2)
                e34 = bar_entry(disc.read(pick), 34)
                v = Vsb(e34)
                same = sum(bar_entry(disc.read(p), 34) == e34 for p in hit["afm"])
                for pk in pkgs:
                    fr = add_source(pk, pick)
                rec["vsb"] = {"file": fr, "ps2": pick, "bar_type": 34}
                notes.append("%d .a.fm hold this voice bank, %d identical" % (len(hit["afm"]), same))
            if hit:
                rates = sorted({v.rate(i) for i in range(v.count) if v.clip(i) is not None})
                rec["count"] = v.count
                rec["ps2_present"] = sum(v.present())
                rec["rates"] = rates
                r = prove(pc_present, v.present(), u)
        if not hit:
            notes.append("no PS2 source found (same-name file, .a.fm type %d)" % (31 if kind == "se" else 34))
            r = prove([], [], [])
            r.update(proven=False, max_id=None)
        if wd_probs:  # (Task 6) no instruments for the sounds = not proven, fail closed
            notes.append("WD not proven: " + "; ".join(wd_probs))
            r.update(proven=False, max_id=None, proven_to=None, excluded_ids=[], left_out=[])
        rec["proven"], rec["max_id"] = r["proven"], r["max_id"]
        rec["excluded_ids"] = r["excluded_ids"]
        if r["proven_to"] is not None:
            rec["proven_to"] = r["proven_to"]
            notes.append("PS2 has more ids: proven for ids < %d (the PC count); ids >= %d absent on the PS2 path"
                         % (r["proven_to"], r["proven_to"]))
        if r["excluded_ids"]:
            notes.append("excluded ids (patterns differ): %s" % r["excluded_ids"])
        if r["left_out"]:
            notes.append("recipe ids left out (excluded): %s" % r["left_out"])
        if r["missing"]:
            notes.append("used ids not present on both: %s" % r["missing"])
        if hit and rec["count"] != rec["pc_count"]:
            notes.append("count PC %d, PS2 %d" % (rec["pc_count"], rec["count"]))
        rec["pattern_diff"] = len(r["pattern_diff"])
        if rec["proven"] and rel in CAPPED:
            notes.append("proven only for ids < %d (ids >= %d are absent on the PS2 path)" % (r["max_id"], r["max_id"]))
        rec["where"] = hit["how"] if hit else "unmapped"
        rec["note"] = "; ".join(notes)
        banks[rel] = rec
        table.append((rel, rec["pc_count"], rec["count"], r["missing"], len(u), rec["pattern_diff"], rec["where"],
                      rec["proven"]))
    return {"sources": [sources[k] for k in sorted(sources)], "banks": banks}, table


def survey(disc, pc):
    """Format facts for our notes (counts and field values only)."""
    out = {"wave_wd": [n for n in range(10000) if disc.img.exists("KH2/se/wave%04d.wd" % n)]}
    objs = pc_objects(pc)
    stubs = []
    for rel, p in sorted(objs.items()):
        pcd = _read(os.path.join(pc, p))
        s31 = bar_entry(pcd, 31)
        if s31 is None:
            continue
        hit = disc.find(rel[:-len(".a.us")] + ".a.fm")
        if not hit:
            stubs.append({"obj": rel, "ps2": None})
            continue
        e = bar_entry(disc.read(hit[0]), 31)
        pb, pc10, pc12 = struct.unpack_from("<HHH", s31, 8)
        b = SebBank(e)
        e32p, e32s = bar_entry(disc.read(hit[0]), 32), bar_entry(pcd, 32)
        stubs.append({"obj": rel, "pc_len": len(s31), "ps2_len": len(e), "stub_is_prefix": e[:len(s31)] == s31,
                      "pc_magic": s31[:8].rstrip(b"\0").decode("ascii", "replace"),
                      "pc_8": pb, "pc_10": pc10, "pc_12": pc12, "ps2_bank": b.bank, "ps2_count": b.count,
                      "ps2_size": b.size, "wd_same_as_pc": e32p == e32s,
                      "ps2_has_name": b"se/obj/" in e})
    out["stubs"] = stubs
    return out


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--iso", required=True)
    ap.add_argument("--pc", required=True)
    ap.add_argument("--kitlist")
    ap.add_argument("--list")
    ap.add_argument("--recipe")
    ap.add_argument("--out", required=True)
    ap.add_argument("--survey", action="store_true")
    a = ap.parse_args(argv)
    disc = Disc(a.iso)
    if a.survey:
        doc = survey(disc, a.pc)
    else:
        if not (a.kitlist and a.list and a.recipe):
            ap.error("--kitlist, --list and --recipe are needed without --survey")
        with open(a.kitlist, encoding="utf-8") as fh:
            kitlist = json.load(fh)
        with open(os.path.join(os.path.dirname(HERE), "boss", "kh2_bosses.json"), encoding="utf-8") as fh:   # optional on the PC
            kitlist["files"] += json.load(fh)["files"]
        with open(a.list, encoding="utf-8") as fh:
            lst = json.load(fh)
        with open(a.recipe, encoding="utf-8") as fh:
            recipe = json.load(fh)
        doc, table = build(disc, a.pc, kitlist, lst, recipe)
        print("%-34s %5s %5s %5s %5s %-14s %s" % ("bank", "PC", "PS2", "used", "pdiff", "where", "proven / missing"))
        for rel, pcn, ps2n, miss, nu, pdiff, where, ok in table:
            print("%-34s %5d %5s %5d %5d %-14s %s%s" % (rel, pcn, ps2n, nu, pdiff, where, "yes" if ok else "NO",
                                                      (" missing %s" % miss) if miss else ""))
        print("proven %d / %d, sources %d" % (sum(t[-1] for t in table), len(table), len(doc["sources"])))
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with open(a.out, "w", encoding="utf-8") as fh:
        json.dump(doc, fh, indent=1)
        fh.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
