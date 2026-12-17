"""DEV, LOCAL (plan Task 8): decode every SEB sound of the proven PS2 banks with the opcode table of
our notes and report what does not fit.

  python -E -P builder/ps2/sebdump.py --kh2 <PS2 extract (has ps2_banks.json)> --out <scratch dir>

Prints an opcode histogram, the first unknown opcode per sound and every sound whose tracks do not reach `end` (or the
endless `jump`) exactly at their length. Writes <out>/sebdump.json (names, counts, ids and offsets only; no bytes).
This tool only studies the format: the renderer's own table is SEB_OPS in builder/ps2/seb.py (plan Task 10).

Sound layout (EXE, DATA): u8 track count, u16 WD id, u8 priority, u8 flags, u16 length per track
(bit 15: track shares a voice group with the one before), then the tracks back to back. A track is a list of events,
each = MIDI-style variable-length delta time (ticks, EXE) + opcode byte + arguments.
Argument spec per opcode: "b" = one byte, "v" = one variable-length number (same coding as the delta).
"""
import argparse
import collections
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BUILDER = os.path.dirname(HERE)
for p in (BUILDER, os.path.join(BUILDER, "sorabuild", "sounds", "mine")):
    if p not in sys.path:
        sys.path.insert(0, p)

# opcode byte -> (name, argument spec). Handler table EXE (129 code pointers, index = opcode,
# 0x80..0xff share entry 128). Bytes missing here go to the driver's stop handler EXE: invalid (unknown) for us.
OPS = {
    0x00: ("end", ""), 0x02: ("bgm_loop_mark", ""), 0x03: ("bgm_loop_jump", ""),
    0x04: ("loop_start", ""), 0x05: ("loop_end", "b"), 0x06: ("jump", ""),
    0x08: ("tempo", "b"), 0x09: ("nop_09", "bb"), 0x0a: ("fade_out_ch1", "b"), 0x0b: ("nop_0b", "bb"),
    0x0c: ("time_signature", "bb"), 0x0d: ("nop_0d", "b"), 0x0e: ("beat_mark", "b"),
    0x10: ("key_on_prev", ""), 0x11: ("key_on", "bb"), 0x12: ("key_on_key", "b"), 0x13: ("key_on_vel", "b"),
    0x14: ("iop_voice_play", "b"), 0x15: ("iop_voice_stop", "b"), 0x16: ("iop_voice_volume", "b"),
    0x18: ("key_off_prev", ""), 0x19: ("key_off", "bb"), 0x1a: ("key_off_key", "b"), 0x1b: ("key_off_vel", "b"),
    0x20: ("program", "b"), 0x21: ("program_slot", "bb"),
    0x22: ("volume", "b"), 0x23: ("volume_slide", "vb"), 0x24: ("expression", "b"), 0x25: ("expression_slide", "vb"),
    0x26: ("pan", "b"), 0x27: ("pan_slide", "vb"),
    0x28: ("portamento_on", "v"), 0x29: ("portamento_off", ""), 0x2a: ("hold_on", ""), 0x2b: ("hold_off", ""),
    0x2c: ("pitch_sweep", "vb"), 0x2d: ("surround_pan", "b"), 0x2e: ("tie_on", ""), 0x2f: ("tie_off", ""),
    0x30: ("adsr_reset", ""), 0x31: ("attack_rate", "b"), 0x32: ("decay_rate_clear", "b"), 0x33: ("sustain_level", "b"),
    0x34: ("sustain_rate", "b"), 0x35: ("release_rate", "b"), 0x36: ("attack_mode", "b"), 0x37: ("sustain_mode", "b"),
    0x38: ("release_mode", "b"), 0x39: ("decay_sustain", "bb"),
    0x3c: ("sustain_pedal", "b"), 0x3e: ("voice_priority", "b"),
    0x40: ("vibrato", "bbb"), 0x41: ("vibrato_off", ""), 0x42: ("vibrato_depth", "b"), 0x43: ("vibrato_depth_slide", "vb"),
    0x44: ("vibrato_rate", "b"), 0x45: ("vibrato_rate_slide", "vb"), 0x46: ("vibrato_wave", "b"), 0x47: ("vibrato_delay", "bb"),
    0x48: ("tremolo", "bbb"), 0x49: ("tremolo_off", ""), 0x4a: ("tremolo_depth", "b"), 0x4b: ("tremolo_depth_slide", "vb"),
    0x4c: ("tremolo_rate", "b"), 0x4d: ("tremolo_rate_slide", "vb"), 0x4e: ("tremolo_wave", "b"), 0x4f: ("tremolo_delay", "bb"),
    0x50: ("autopan", "bbb"), 0x51: ("autopan_off", ""), 0x52: ("autopan_depth", "b"), 0x53: ("autopan_depth_slide", "vb"),
    0x54: ("autopan_rate", "b"), 0x55: ("autopan_rate_slide", "vb"), 0x56: ("autopan_wave", "b"),
    0x58: ("detune", "b"), 0x59: ("detune_add", "b"), 0x5a: ("transpose", "b"), 0x5b: ("transpose_add", "b"),
    0x5c: ("pitch_bend", "bb"), 0x5d: ("bend_range", "b"),
    0x60: ("reverb_on", ""), 0x61: ("reverb_off", ""), 0x62: ("output_mix", "bb"),
    0x64: ("pitch_mod_on", ""), 0x65: ("pitch_mod_off", ""), 0x66: ("nop_66", "b"), 0x67: ("nop_67", "b"),
    0x68: ("noise_on", ""), 0x69: ("noise_off", ""), 0x6a: ("nop_6a", "b"), 0x6b: ("nop_6b", "b"), 0x6c: ("noise_clock", "b"),
    0x70: ("note_delay_adjust", "b"), 0x71: ("gate", "b"),
    0x72: ("lfo_off", "b"), 0x73: ("lfo_delay", "bbb"), 0x74: ("lfo_wave", "bbb"), 0x75: ("lfo_depth_rate", "bbb"),
    0x76: ("lfo_depth_slide", "bvb"), 0x77: ("lfo_rate_slide", "bvb"),
    0x78: ("random", "bb"), 0x79: ("random_off", "b"),
    0x7c: ("goto_track", "b"), 0x7d: ("call_track", "b"), 0x7e: ("return_check", ""), 0x7f: ("nop_7f", ""),
}
_BY_NAME = {n: b for b, (n, _) in OPS.items()}
ENDS = {"end": "end", "jump": "loop", "goto_track": "goto", "return_check": "end"}   # a track's bytes stop here
# (return_check ends a track outside a call_track; this linear walk never enters a call)
LOOP_STACK = 4   # loop_start pushes per track (EXE); one more ends the track


class SebError(Exception):
    pass


def op_byte(name):
    return _BY_NAME[name]


def varlen(buf, pos):
    """(value, next pos): 7 bits per byte, high bit = more follows (EXE; MIDI-style)"""
    v = 0
    while True:
        if pos >= len(buf):
            raise SebError("variable-length number past end")
        b = buf[pos]
        pos += 1
        v = (v << 7) | (b & 0x7f)
        if not b & 0x80:
            return v, pos


def header(raw):
    if len(raw) < 5:
        raise SebError("sound header past end")
    n = raw[0]
    body = 5 + 2 * n
    if body > len(raw):
        raise SebError("track length table past end")
    words = [raw[5 + 2 * i] | raw[6 + 2 * i] << 8 for i in range(n)]
    return {"tracks": n, "wd": raw[1] | raw[2] << 8, "priority": raw[3], "flags": raw[4],
            "lengths": [w & 0x7fff for w in words], "linked": [bool(w & 0x8000) for w in words], "body": body}


def tracks(raw):
    h = header(raw)
    out, pos = [], h["body"]
    for ln in h["lengths"]:
        if pos + ln > len(raw):
            raise SebError("track past the end of the sound")
        out.append(raw[pos:pos + ln])
        pos += ln
    return out


def track_events(t, limit=None):
    """(events, status). event = (tick, name, args, byte offset of the opcode). t = the track's bytes; with `limit`
    (the track's length) t may run on to the end of the sound, as the driver reads on past a track's length until an
    end (EXE sets only the start pointers). status: "end", "loop" (ends with the endless jump),
    "goto", "runs on N bytes past its length", "unknown 0xNN at 0xOFFS", "truncated at 0xOFFS",
    "trailing N bytes after end", "no end", "fifth loop_start ends the track", "jump without loop_start".
    The walk is linear: it never follows a jump, so every loop body is read once (loop_end = its exit path)."""
    if limit is None:
        limit = len(t)
    ev, pos, tick, depth, looped = [], 0, 0, 0, False
    try:
        while pos < len(t):
            d, pos = varlen(t, pos)
            tick += d
            if pos >= len(t):
                return ev, "truncated at 0x%x" % pos
            at, b = pos, t[pos]
            pos += 1
            if b not in OPS:
                return ev, "unknown 0x%02x at 0x%x" % (b, at)
            name, spec = OPS[b]
            args = []
            for k in spec:
                if k == "b":
                    if pos >= len(t):
                        return ev, "truncated at 0x%x" % at
                    args.append(t[pos])
                    pos += 1
                else:
                    v, pos = varlen(t, pos)
                    args.append(v)
            ev.append((tick, name, tuple(args), at))
            if name == "loop_start":
                if depth == LOOP_STACK:
                    return ev, "fifth loop_start ends the track"
                depth, looped = depth + 1, True
            elif name == "loop_end":
                depth = max(0, depth - 1)
            elif name == "jump" and not looped:
                return ev, "jump without loop_start"
            if name in ENDS:
                if pos > limit:
                    return ev, "runs on %d bytes past its length" % (pos - limit)
                rest = limit - pos
                return ev, ENDS[name] if rest == 0 else "trailing %d bytes after %s" % (rest, name)
    except SebError:
        return ev, "truncated at 0x%x" % pos
    return ev, "no end"


def scan_bank(data, where, ids=None):
    """Decode every present sound (or only `ids`) of one SeBlock. Returns counts and problems, no bytes. `where` names
    the source in the error raised for a bad SeBlock."""
    from ps2.seb import SebBank
    try:
        bank = SebBank(data)
    except ValueError as e:
        raise SebError("%s: %s" % (where, e))
    hist, slots, tempos = collections.Counter(), collections.Counter(), collections.Counter()
    unknown, not_clean, runs_on, shapes = {}, {}, {}, collections.Counter()
    n = 0
    for i in range(bank.count):
        if not bank.has(i) or (ids is not None and i not in ids):
            continue
        n += 1
        raw = bank.raw(i)
        try:
            h = header(raw)
            tracks(raw)
        except SebError as e:
            not_clean[str(i)] = ["header: %s" % e]
            continue
        shapes["%d tracks" % h["tracks"]] += 1
        if h["body"] + sum(h["lengths"]) != len(raw):
            not_clean.setdefault(str(i), []).append("%d bytes after the tracks" % (len(raw) - h["body"] - sum(h["lengths"])))
        start = h["body"]
        for k, ln in enumerate(h["lengths"]):
            if ln == 0:     # a length of 0 drops the track (EXE)
                continue
            ev, status = track_events(raw[start:], limit=ln)
            start += ln
            for e in ev:
                hist[e[1]] += 1
                if e[1] == "program_slot":
                    slots[str(e[2][0])] += 1
                if e[1] == "tempo":
                    tempos[str(e[2][0])] += 1
            if status.startswith("unknown") and str(i) not in unknown:
                unknown[str(i)] = "track %d: %s" % (k, status)
            if status.startswith("runs on"):
                runs_on.setdefault(str(i), []).append("track %d: %s" % (k, status))
            elif status not in ("end", "loop"):
                not_clean.setdefault(str(i), []).append("track %d: %s" % (k, status))
    return {"sounds": n, "hist": dict(hist), "slots": dict(slots), "tempos": dict(tempos), "shapes": dict(shapes),
            "unknown": unknown, "not_clean": not_clean, "runs_on": runs_on}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--kh2", required=True, help="PS2 extract (builder/ps2/unpack.py output with ps2_banks.json)")
    ap.add_argument("--out", required=True, help="local scratch dir for sebdump.json")
    a = ap.parse_args(argv)
    import ps2snd
    cache = ps2snd.Ps2Cache(a.kh2, log=lambda m: None)
    rep = {}
    tot = {"hist": collections.Counter(), "sounds": 0, "unknown_sounds": 0, "not_clean_sounds": 0, "runs_on_sounds": 0}
    for rel in cache.all_banks():
        rec = cache.banks[rel]
        if rec.get("kind") != "se" or not rec.get("proven"):
            continue
        src, b = cache.get(rel)
        ids = {i for i in range(b.count) if b.playable(i)}
        r = scan_bank(b.seb.d, src, ids)
        rep[rel] = dict(r, source=src)
        tot["hist"].update(r["hist"])
        tot["sounds"] += r["sounds"]
        tot["unknown_sounds"] += len(r["unknown"])
        tot["not_clean_sounds"] += len(r["not_clean"])
        tot["runs_on_sounds"] += len(r["runs_on"])
        print("%-28s %4d sounds  unknown %3d  not clean %3d  runs on %3d" % (
            rel, r["sounds"], len(r["unknown"]), len(r["not_clean"]), len(r["runs_on"])))
        for kind in ("not_clean", "runs_on"):
            for i, why in sorted(r[kind].items(), key=lambda kv: int(kv[0])):
                print("    #%s %s" % (i, "; ".join(why)))
    print("total: %d sounds in %d banks, %d with an unknown opcode, %d not clean, %d with a track that runs on" % (
        tot["sounds"], len(rep), tot["unknown_sounds"], tot["not_clean_sounds"], tot["runs_on_sounds"]))
    for name, c in sorted(tot["hist"].items(), key=lambda kv: -kv[1]):
        print("  0x%02x %-22s %6d" % (op_byte(name), name, c))
    os.makedirs(a.out, exist_ok=True)
    tot["hist"] = dict(tot["hist"])
    with open(os.path.join(a.out, "sebdump.json"), "w", encoding="utf-8") as f:
        json.dump({"total": tot, "banks": rep}, f, indent=1, sort_keys=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
