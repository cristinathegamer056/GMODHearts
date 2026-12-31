"""PS2 sound banks behind the sound miner's SCD interface (plan Task 6; spec 5b call 1).

A PS2 extract (builder/ps2/unpack.py) has no .win32.scd files. It has the PS2 sound sources in the PC layout
(se/seNNN.seb + se/waveNNNN.wd, voice/us/battle/*.vsb, obj/*.a.us = the PS2 .a.fm with full type 31/32/34 entries)
and <kh2>/ps2_banks.json (= the `banks` of builder/sorabuild/kit/kh2_files_ps2.json): PC bank rel -> its PS2 source,
whether the bank is proven, max_id, excluded_ids (builder/ps2/bankmap.py, our notes).

  Ps2Cache(kh2).get(pc_rel) -> (source rel from the extract root, Ps2Bank) or (None, None)   (= ScdCache.get)
  sound_record(cache, key)  -> the recipe record of a PS2 sound, or None                     (= kh2snd.sound_record)

Rules (project decisions):
  - an unproven or unmapped bank is not used (logged once: "ps2 bank not used (unproven): <rel>");
  - an id >= max_id or in excluded_ids is absent; a reference to one is listed ("ps2 sound left out (...): <key>");
  - the SEB bodies are never parsed here (project decision: with -PS2Sfx off no SE body is read, an unknown opcode fails at
    render): an SE record's "_loop_flag" is False; the render step (Task 11) sets it with loop_flag_from_render();
  - the source gate's sha256 come from kit/kh2_files_ps2.json (listed_sha), never from the files themselves; a bank's
    sources are its SEB/VSB, its WDs and the driver-slot WDs its sounds use (slot_wd, project decision);
  - sound_wds(rel, id): the WDs the renderer (build_sounds --ps2-sfx, plan Task 11) gives an SE sound.
Records: SE  rate 48000 (the SPU2 output rate the render writes), 2 channels, codec "ps2seb";
         voice rate = the clip's VAG rate (no resampling), 1 channel, codec "ps2vag".
         volume 1.0 for both (spec 5b call 3: the PS2 driver's levels are baked into the wavs; voices GUESS until Task 13).
         stream = the slot id, subsong = id + 1 (no vgmstream subsong numbering on PS2; empty slots keep their ids).
"""
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
if BUILDER not in sys.path:
    sys.path.insert(0, BUILDER)
# builder/ps2 (and numpy, through ps2.psvoice) are imported only where a PS2 bank is read (final review minor): the PC
# miner and kbhitse load this module for is_ps2 / seb_bank_of, which need neither.

MARKER = "ps2_banks.json"
KIT_LIST = os.path.normpath(os.path.join(HERE, "..", "..", "kit", "kh2_files_ps2.json"))
SE_RATE, SE_CHANNELS = 48000, 2   # the render's output (SPU2 rate, stereo; spec 5)
VOLUME = 1.0                      # spec 5b call 3 (voices: GUESS until Task 13 measures the driver level)
SEB_MAGIC = b"SeBlock\0"


def is_ps2(kh2):
    return os.path.isfile(os.path.join(kh2, MARKER))


def find_source(kh2, rel):
    """'obj/W_EX010.a.us' -> 'kh2_first/original/obj/W_EX010.a.us': every kh2_<pkg> package in name order (an .a.fm
    source can sit in another package than the PC SCD, Task 5), original/ only (the unpack writes nothing else)."""
    for pk in sorted(d for d in os.listdir(kh2) if d.startswith("kh2_")):
        if os.path.isfile(os.path.join(kh2, pk, "original", *rel.split("/"))):
            return pk + "/original/" + rel
    return None


def seb_bank_of(entry):
    """The bank of a PS2 SeBlock (u16 at +8; DATA, our notes), or None if it is no SeBlock (a PC stub)."""
    if entry is None or len(entry) < 16 or entry[:8] != SEB_MAGIC:
        return None
    return struct.unpack_from("<H", entry, 8)[0]


def _read(p):
    with open(p, "rb") as f:
        return f.read()


class Ps2Bank:
    """One PS2 bank (SeBlock or IopVoice) with its proof limits. snd_offs: one int per slot, non-zero where the slot has
    a sound usable on the PS2 path (so mine_sounds.full_table runs unchanged)."""

    def __init__(self, rel, kind, data, rec):
        from ps2.seb import SebBank
        from ps2.vsb import Vsb
        self.rel, self.kind = rel, kind
        if kind == "se":
            self.seb = SebBank(data)
            self.count = self.seb.count
            self._has = self.seb.has
        else:
            self.vsb = Vsb(data)
            self.count = self.vsb.count
            self._has = lambda i: self.vsb.clip(i) is not None
        self.max_id = rec["max_id"]
        self.excluded = set(rec.get("excluded_ids") or [])
        self.superset = rec.get("proven_to") is not None
        self.pc_count = rec.get("pc_count") or self.max_id
        self.snd_offs = [1 if self.playable(i) else 0 for i in range(self.count)]

    def present(self, i):
        return 0 <= i < self.count and self._has(i)

    def playable(self, i):
        return self.present(i) and i < self.max_id and i not in self.excluded

    def why_absent(self, i):
        """the P4 reason a sound the PC has is absent on the PS2 path, or None. Only real losses are named: an excluded id
        whose PS2 slot is empty (its pattern differs, so the PC has it), an id in max_id .. pc_count of a capped bank; not
        ids past the PC bank, nor the PS2's extra ids (an excluded id the PS2 fills but the PC leaves empty, ids >= proven_to of a bank with more ids)."""
        if i in self.excluded and not self.present(i):
            return "excluded id"
        if self.max_id <= i < self.pc_count and not self.superset:
            return "id >= max_id %d" % self.max_id
        return None

    def sound(self, i):
        """se: {"wd": WD id it names} (the body is the render's); voice: {"rate": VAG rate}; or None"""
        if not self.playable(i):
            return None
        if self.kind == "se":
            return {"wd": self.seb.sound_wd(i)}
        return {"rate": self.vsb.rate(i)}


class Ps2Cache:
    is_ps2 = True

    def __init__(self, kh2, kit_list=KIT_LIST, log=print):
        self.kh2, self.kit_list, self.log = kh2, kit_list, log
        with open(os.path.join(kh2, MARKER), encoding="utf-8") as f:
            self.banks = json.load(f)
        self.c = {}
        self._wds = {}          # rel -> ({WD id: Wd}, {slot WD name: Wd}) for the renderer (sound_wds)
        self.left = {}          # key -> reason (P4: listed in the build log)
        self.unused = set()     # bank rels not used (unproven / unmapped)
        self._sha = None
        self._said = set()      # each log line once

    def say(self, msg):
        if msg not in self._said:
            self._said.add(msg)
            self.log(msg)

    def all_banks(self):
        return sorted(self.banks)

    def _src(self, rel, ent):
        p = find_source(self.kh2, ent["file"])
        if not p:
            raise SystemExit("ps2: %s is proven but its source %s is not in the extract %s (re-unpack)" % (rel, ent["file"], self.kh2))
        return p

    def get(self, rel):
        if rel not in self.c:
            rec = self.banks.get(rel)
            if not rec or not rec.get("proven"):
                self.unused.add(rel)
                self.say("ps2 bank not used (%s): %s" % ("unproven" if rec else "unmapped", rel))
                self.c[rel] = (None, None)
            else:
                kind = rec["kind"]
                ent = rec["seb"] if kind == "se" else rec["vsb"]
                p = self._src(rel, ent)
                d = _read(os.path.join(self.kh2, *p.split("/")))
                if ent.get("bar_type"):
                    from ps2.seb import bar_entry
                    d = bar_entry(d, ent["bar_type"])
                    if d is None:
                        raise SystemExit("ps2: %s has no BAR type-%d entry (bank %s)" % (p, ent["bar_type"], rel))
                bank = Ps2Bank(rel, kind, d, rec)
                if kind == "se":
                    want = int(os.path.basename(rel).split(".")[0][2:])
                    if bank.seb.bank != want:
                        raise SystemExit("ps2: %s is SeBlock bank %d, not %d" % (p, bank.seb.bank, want))
                self.c[rel] = (p, bank)
        return self.c[rel]

    def sources(self, rel):
        """every extract file a proven bank's sounds come from (SEB/VSB + its WDs): the per-source sha256 gate (P8)"""
        p, b = self.get(rel)
        if not b:
            return []
        rec = self.banks[rel]
        out = [p]
        for ent in [rec.get("wd")] + list(rec.get("wd_more") or []) + list(rec.get("slot_wd") or []):
            if ent:
                q = self._src(rel, ent)
                if q not in out:
                    out.append(q)
        return out

    def _wd(self, rel, ent):
        from ps2.seb import bar_entry
        from ps2.wd import Wd
        p = self._src(rel, ent)
        d = _read(os.path.join(self.kh2, *p.split("/")))
        if ent.get("bar_type"):
            d = bar_entry(d, ent["bar_type"])
            if d is None:
                raise SystemExit("ps2: %s has no BAR type-%d entry (bank %s)" % (p, ent["bar_type"], rel))
        return Wd(d)

    def sound_wds(self, rel, idx):
        """the WDs the renderer gives an SE sound (plan Task 11): {"own": the WD whose id the sound header names
        (rec wd / wd_more), "se/wave0000.wd" / "se/wave0001.wd": the slot WDs of rec slot_wd}. Loaded once per bank."""
        if rel not in self._wds:
            rec = self.banks[rel]
            by_id = {}
            for ent in [rec.get("wd")] + list(rec.get("wd_more") or []):
                if ent:
                    w = self._wd(rel, ent)
                    by_id.setdefault(w.bank_id, w)
            slots = {}
            for ent in rec.get("slot_wd") or []:
                slots["se/" + os.path.basename(ent["file"])] = self._wd(rel, ent)
            self._wds[rel] = (by_id, slots)
        by_id, slots = self._wds[rel]
        _, b = self.get(rel)
        wid = b.seb.sound_wd(idx)
        if wid not in by_id:
            raise SystemExit("ps2: %s#%d names WD %d, which bank %s does not provide" % (rel, idx, wid, rel))
        return dict(slots, own=by_id[wid])

    def listed_sha(self, src):
        """sha256 of a source file as kit/kh2_files_ps2.json lists it (P8). The list's banks must be the extract's."""
        if self._sha is None:
            with open(self.kit_list, encoding="utf-8") as f:
                lst = json.load(f)
            if lst.get("banks") != self.banks:
                raise SystemExit("ps2: %s differs from the banks of %s (an extract from another list: re-unpack)"
                                 % (os.path.join(self.kh2, MARKER), self.kit_list))
            self._sha = {r[0]: r[3] for r in list(lst["files"]) + list(lst.get("sources", []))}
        if src not in self._sha:
            raise SystemExit("ps2: %s is not in %s (no sha256 to check it against)" % (src, self.kit_list))
        return self._sha[src]

    def phantoms(self):
        """{key: (why, silent-wav record)} of every sound the PS2 path drops at bank level (fix round 1 of Task 6, P4):
        a proven bank's why_absent ids (excluded with an empty slot, max_id .. pc_count of a capped bank) and every id
        below pc_count of an unproven bank. mine_sounds offers them to the sfx tools in the trace, so a sound only a tool
        asks for is listed too; they never enter the recipe."""
        out = {}
        for rel in self.all_banks():
            rec = self.banks[rel]
            name = rel[:-len(".win32.scd")]
            _, b = self.get(rel)
            if b:
                ids = [(i, b.why_absent(i)) for i in range(max(b.count, b.pc_count)) if b.why_absent(i)]
                rates = [b.vsb.rate(i) for i in range(b.count) if b.present(i)] if b.kind == "voice" else []
            else:
                ids = [(i, "unproven bank") for i in range(rec.get("pc_count") or 0)]
                rates = list(rec.get("rates") or [])
            if rec.get("kind") == "voice":
                rate, ch = (rates[0] if rates else 22050), 1
            else:
                rate, ch = SE_RATE, SE_CHANNELS
            for i, why in ids:
                out["%s#%d" % (rel, i)] = (why, {"file": name + "/%03d.wav" % i, "rate": rate, "channels": ch,
                                                 "volume": VOLUME})
        return out

    def bank_summary(self):
        """one build-log line per proven bank that drops ids (fix round 1, P4): which ids and why"""
        for rel in self.all_banks():
            _, b = self.get(rel)
            if not b:
                continue
            exc = sorted(i for i in range(b.count) if b.why_absent(i) == "excluded id")
            cap = [i for i in range(b.max_id, b.pc_count)] if not b.superset else []
            if not exc and not cap:
                continue
            parts = (["excluded %s" % exc] if exc else []) + (
                ["ids %d..%d >= max_id %d" % (cap[0], cap[-1], b.max_id)] if cap else [])
            self.say("ps2 bank %s: %d ids absent on the PS2 path (%s)" % (rel, len(exc) + len(cap), "; ".join(parts)))

    def leave_out(self, key, reason):
        if key not in self.left:
            self.left[key] = reason
            self.say("ps2 sound left out (%s): %s" % (reason, key))


def sound_record(cache, key):
    """recipe key -> the PS2 recipe record (field order = the PC record's), or None"""
    rel, idx = key.split("#")
    idx = int(idx)
    p, b = cache.get(rel)
    if not b:
        if rel in cache.banks:
            cache.left.setdefault(key, "unproven bank")
        return None
    s = b.sound(idx)
    if s is None:
        why = b.why_absent(idx)
        if why:
            cache.leave_out(key, why)
        return None
    name = rel[:-len(".win32.scd")]
    if b.kind == "se":
        rate, ch, codec = SE_RATE, SE_CHANNELS, "ps2seb"
        loop = False                                # P3: set at render, loop_flag_from_render()
    else:
        rate, ch, codec = s["rate"], 1, "ps2vag"
        loop = False
    return {"file": name + "/%03d.wav" % idx, "rate": rate, "channels": ch, "volume": VOLUME, "scd": p,
            "stream": idx, "subsong": idx + 1, "codec": codec, "_loop_flag": loop}


def loop_flag_from_render(raw, key):
    """The SE "_loop_flag" for the render step (plan Task 11; P3 keeps it out of the miner): True if the sound ends
    in an endless `jump` (builder/ps2/seb.py Sequencer.loops). raw = SebBank.raw(id), key = "<rel>#<id>" (named in a
    SebError)."""
    from ps2.seb import loops
    return loops(raw, key)


class Cues(dict):
    """{cue: slot or None} plus .why(cue): the P4 reason a cue is absent (mine_actors lists a reference to one)"""

    def __init__(self, cache, rel, bank):
        super().__init__()
        self.cache, self.rel, self.bank = cache, rel, bank

    def leave_out(self, cue):
        """list a reference to an absent cue; True if it was one (P4)"""
        why = self.bank.why_absent(cue) if self.bank else "unproven bank"
        if why:
            self.cache.leave_out("%s#%d" % (self.rel, cue), why)
        return bool(why)


def voice_cues(cache, voice):
    """{cue: slot or None} of a PS2 voice bank (= kh2bin.scd_cues on the PC): slot = the cue itself (empty slots keep
    their ids); an id >= max_id or excluded is None. An unproven bank: no cues."""
    rel = "voice/us/battle/%s.win32.scd" % voice
    _, b = cache.get(rel)
    out = Cues(cache, rel, b)
    for i in range(b.count if b else 0):
        out[i] = i if b.playable(i) else None
    return out
