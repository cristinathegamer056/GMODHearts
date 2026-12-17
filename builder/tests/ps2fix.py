"""Synthetic ISO9660 fixture builder (no game bytes)."""
import struct

SEC = 2048


def _rec(name, lba, size, is_dir):
    nb = name if isinstance(name, bytes) else name.encode("ascii")
    ln = 33 + len(nb)
    if ln % 2:
        ln += 1
    r = bytearray(ln)
    r[0] = ln
    r[2:6] = struct.pack("<I", lba)
    r[6:10] = struct.pack(">I", lba)
    r[10:14] = struct.pack("<I", size)
    r[14:18] = struct.pack(">I", size)
    r[25] = 2 if is_dir else 0
    r[28:30] = struct.pack("<H", 1)
    r[30:32] = struct.pack(">H", 1)
    r[32] = len(nb)
    r[33:33 + len(nb)] = nb
    return bytes(r)


def _pack(recs):
    out = bytearray()
    for r in recs:
        if len(out) % SEC + len(r) > SEC:
            out += b"\0" * (SEC - len(out) % SEC)
        out += r
    if len(out) % SEC or not out:
        out += b"\0" * (SEC - len(out) % SEC)
    return len(out)


def make_iso(files):
    """files: {"DIR/A.BIN": bytes}. Returns ISO bytes."""
    tree = {}
    for p, data in files.items():
        parts = p.split("/")
        d = tree
        for part in parts[:-1]:
            d = d.setdefault(part, {})
        d[parts[-1]] = data
    dirs = []  # (tree dict, parent index)

    def collect(t, parent):
        idx = len(dirs)
        dirs.append((t, parent))
        for k, v in t.items():
            if isinstance(v, dict):
                collect(v, idx)
        return idx
    collect(tree, 0)
    ids = {id(t): i for i, (t, _) in enumerate(dirs)}

    def recs_for(i, lbas, filelba):
        t, parent = dirs[i]
        out = [_rec(b"\0", lbas[i], dsize[i], True), _rec(b"\1", lbas[parent], dsize[parent], True)]
        for k, v in t.items():
            if isinstance(v, dict):
                j = ids[id(v)]
                out.append(_rec(k, lbas[j], dsize[j], True))
            else:
                out.append(_rec(k + ";1", filelba[(id(t), k)], len(v), False))
        return out
    dsize = {j: 0 for j in range(len(dirs))}
    lbas = {}
    filelba = {}
    # sizes do not depend on LBA values
    for i in range(len(dirs)):
        dsize[i] = _pack(recs_for(i, {j: 0 for j in range(len(dirs))}, {(id(dirs[i][0]), k): 0 for k, v in dirs[i][0].items() if not isinstance(v, dict)}))
    lba = 18
    for i in range(len(dirs)):
        lbas[i] = lba
        lba += dsize[i] // SEC
    order = []
    for t, _ in dirs:
        for k, v in t.items():
            if not isinstance(v, dict):
                filelba[(id(t), k)] = lba
                order.append(v)
                lba += max(1, -(-len(v) // SEC))
    img = bytearray(lba * SEC)
    pvd = bytearray(SEC)
    pvd[0] = 1
    pvd[1:6] = b"CD001"
    pvd[6] = 1
    pvd[80:88] = struct.pack("<I", lba) + struct.pack(">I", lba)
    pvd[128:132] = struct.pack("<H", SEC) + struct.pack(">H", SEC)
    pvd[156:156 + 34] = _rec(b"\0", lbas[0], dsize[0], True)[:34]
    pvd[156] = 34
    img[16 * SEC:17 * SEC] = pvd
    term = bytearray(SEC)
    term[0] = 255
    term[1:6] = b"CD001"
    term[6] = 1
    img[17 * SEC:18 * SEC] = term
    for i in range(len(dirs)):
        recs = recs_for(i, lbas, filelba)
        buf = bytearray()
        for r in recs:
            if len(buf) % SEC + len(r) > SEC:
                buf += b"\0" * (SEC - len(buf) % SEC)
            buf += r
        buf += b"\0" * (dsize[i] - len(buf))
        img[lbas[i] * SEC:lbas[i] * SEC + dsize[i]] = buf
    for (tid, k), fl in filelba.items():
        for t, _ in dirs:
            if id(t) == tid:
                d = t[k]
                img[fl * SEC:fl * SEC + len(d)] = d
    return bytes(img)


def _h32(name):
    c = 0xFFFFFFFF
    for b in name.encode("utf-8"):
        c ^= b << 24
        for _ in range(8):
            c = (((c << 1) ^ 0x04C11DB7) if c & 0x80000000 else (c << 1)) & 0xFFFFFFFF
    return c ^ 0xFFFFFFFF


def _h16(name):
    s = 0xFFFF
    for b in reversed(name.encode("utf-8")):
        s ^= b << 8
        for _ in range(8):
            s = (((s << 1) ^ 0x1021) if s & 0x8000 else (s << 1)) & 0xFFFF
    return s ^ 0xFFFF


def compress_simple(data):
    """KH2 IMG compression (format of PUBLIC OpenKH Img.Decompress), written independently: a nonzero key byte,
    literals, key+0 for a literal key, key+dist+(len-3) back-references (dist 1..255, len 4..258) found greedily
    from the end. The stream is stored reversed with the u32 size and key at the end."""
    counts = [0] * 256
    for b in data:
        counts[b] += 1
    key = min(range(1, 256), key=lambda i: counts[i])
    out = bytearray([key, len(data) & 255, (len(data) >> 8) & 255, (len(data) >> 16) & 255, len(data) >> 24])
    i = len(data) - 1
    while i >= 0:
        best, bdist = 0, 0
        for dist in range(1, 256):
            if i + dist >= len(data):
                break
            n = 0
            while n < 258 and i - n >= 0 and data[i - n] == data[i + dist - n]:
                n += 1
            if n > best:
                best, bdist = n, dist
        if best >= 4:
            out += bytes([key, bdist, best - 3])
            i -= best
        elif data[i] == key:
            out += bytes([key, 0])
            i -= 1
        else:
            out.append(data[i])
            i -= 1
    return bytes(out[::-1])


def make_idx(entries, compress=()):
    """entries: {"name": bytes} for the main IDX, {"000xx/name": bytes} for sub-IDX 000xx.idx (built here and
    listed in the main IDX). Names in `compress` are stored compressed. Returns (KH2.IDX bytes, KH2.IMG bytes)."""
    img = bytearray()
    main, subs = [], {}

    def put(name, data):
        comp = name in compress
        stored = compress_simple(data) if comp else data
        off = len(img) // SEC
        blocks = max(1, -(-len(stored) // SEC))
        img.extend(stored)
        img.extend(b"\0" * (blocks * SEC - len(stored)))
        return (blocks - 1) | (0x4000 if comp else 0), off, len(data)

    def idx_bytes(rows):
        return struct.pack("<I", len(rows)) + b"".join(
            struct.pack("<IHHIi", _h32(n), _h16(n), d, o, ln) for n, (d, o, ln) in rows)

    for name, data in entries.items():
        sub, _, rest = name.partition("/")
        if sub.startswith("000") and rest:
            subs.setdefault(sub, []).append((rest, put(name, data)))
        else:
            main.append((name, put(name, data)))
    for sub, rows in subs.items():
        main.append((sub + ".idx", put(sub + ".idx", idx_bytes(rows))))
    return idx_bytes(main), bytes(img)


# --- PS2 sound containers (layouts: our notes; synthetic bytes only) ---

def make_seb(sounds, bank=7):
    """SeBlock: 16-byte header (magic, u16 bank, u16 count, u32 size), u32 offset per sound relative to the end of
    the table (0xFFFFFFFF = empty), then the sounds' bytes. sounds: list of bytes or None."""
    n = len(sounds)
    offs, body = [], bytearray()
    for s in sounds:
        if s is None:
            offs.append(0xFFFFFFFF)
        else:
            offs.append(len(body))
            body += s
    size = 16 + 4 * n + len(body)
    return struct.pack("<8sHHI", b"SeBlock\0", bank, n, size) + struct.pack("<%dI" % n, *offs) + bytes(body)


def make_region(sample_offset=0, loop_offset=0, adsr1=0x00FF, adsr2=0x5FC8, pitch_word=0, key_hi=127, vel_hi=127,
                volume=0x7F, pan=0, mode=0, stereo=False, last=False, key_ranges=False):
    """One 0x20-byte WD region (layout: our notes section 5): flag bytes +00 (bit 0 stereo), +01 (bit 1
    last region), +02 (bit 0 key ranges), u32 sample offset, u32 loop offset, u16 ADSR1, u16 ADSR2, s32 pitch word,
    key high, velocity high, volume, pan, mode, 7 zero bytes."""
    return struct.pack("<BBBxIIHHiBBBBB7x", 1 if stereo else 0, 2 if last else 0, 1 if key_ranges else 0,
                       sample_offset, loop_offset, adsr1, adsr2, pitch_word, key_hi, vel_hi, volume, pan, mode)


def make_wd(bank=7, n_instruments=2, n_regions=3, samples=b"\0" * 64, regions=None, firsts=None):
    """WD header: "WD", u16 bank, u32 sample size, u32 instruments, u32 regions, u32 (unknown), 12 zero bytes, u32
    instrument offset per instrument (from the WD start), 16-aligned, 0x20 bytes per region, then the samples.
    regions: list of make_region() bytes (n_regions = its length); firsts: first region index per instrument
    (default: instrument i -> region min(i, n_regions - 1))."""
    if regions is not None:
        n_regions = len(regions)
    reg0 = (0x20 + 4 * n_instruments + 15) & ~15
    if firsts is None:
        firsts = [min(i, n_regions - 1) for i in range(n_instruments)]
    offs = [reg0 + 0x20 * f for f in firsts]
    head = struct.pack("<2sHIIII", b"WD", bank, len(samples), n_instruments, n_regions, 0x100) + b"\0" * 12
    head += struct.pack("<%dI" % n_instruments, *offs)
    head += b"\0" * (reg0 - len(head))
    table = b"".join(regions) if regions is not None else b"\0" * (0x20 * n_regions)
    return head + table + samples


def adpcm_block(shift=12, filt=0, flags=0, nibbles=()):
    """One 16-byte PS-ADPCM block (PUBLIC psx-spx): byte 0 = shift | filter << 4, byte 1 = flags (bit 0 end, bit 1
    repeat, bit 2 loop start), then 28 4-bit samples, low nibble first. nibbles: up to 28 values 0..15 (rest 0)."""
    n = list(nibbles) + [0] * (28 - len(nibbles))
    body = bytes((n[2 * k] & 15) | (n[2 * k + 1] & 15) << 4 for k in range(14))
    return bytes([(shift & 15) | (filt & 15) << 4, flags & 0xFF]) + body


def make_vag(body, rate=22050):
    """Standard VAGp header (big-endian: version, 0, data size, rate) + body."""
    return struct.pack(">4sIIII12s16s", b"VAGp", 0x20, 0, len(body), rate, b"\0" * 12, b"synthetic") + body


def make_vsb(clips):
    """IopVoice: magic, u32 0, u32 count, (u32 offset, u32 size) per id relative to the end of the table
    (0xFFFFFFFF both = empty), then the clips. clips: list of bytes or None."""
    n = len(clips)
    tab, body = [], bytearray()
    for c in clips:
        if c is None:
            tab += [0xFFFFFFFF, 0xFFFFFFFF]
        else:
            tab += [len(body), len(c)]
            body += c
    return struct.pack("<8sII", b"IopVoice", 0, n) + struct.pack("<%dI" % (2 * n), *tab) + bytes(body)


def make_bar(entries):
    """BAR: "BAR\\x01", u32 count, 8 bytes, then (u16 type, u16 dup, 4-byte name, u32 offset, u32 size) per entry."""
    head = 16 + 16 * len(entries)
    out, body = bytearray(struct.pack("<4sI8s", b"BAR\x01", len(entries), b"\0" * 8)), bytearray()
    for t, name, data in entries:
        out += struct.pack("<HH4sII", t, 0, name, head + len(body), len(data))
        body += data
        body += b"\0" * (-len(body) % 16)
    return bytes(out + body)


# --- SEB sequences (opcodes: our notes section 3, table = builder/ps2/seb.py SEB_OPS) ---

def varlen_bytes(v):
    """MIDI-style variable-length number: 7 bits per byte, high bit = another byte follows (ps2-seb.md s2)."""
    out = [v & 0x7F]
    v >>= 7
    while v:
        out.append(0x80 | (v & 0x7F))
        v >>= 7
    return bytes(reversed(out))


def seq(*events):
    """Track bytes from (delta, op name, *args) tuples through SEB_OPS: varlen delta, opcode byte, then each argument
    by the op's spec ("b" = one byte, negative values as s8; "v" = variable-length number)."""
    from ps2.seb import SEB_OPS, op_byte
    out = bytearray()
    for ev in events:
        delta, name, args = ev[0], ev[1], ev[2:]
        b = op_byte(name)
        spec = SEB_OPS[b][1]
        if len(args) != len(spec):
            raise ValueError("%s takes %d arguments" % (name, len(spec)))
        out += varlen_bytes(delta) + bytes([b])
        for k, a in zip(spec, args):
            out += bytes([a & 0xFF]) if k == "b" else varlen_bytes(a)
    return bytes(out)


def make_sound(tracks, wd=7, prio=0, flags=0, linked=(), lengths=None):
    """One SEB sound: u8 track count, u16 WD id, u8 priority, u8 flags, u16 length per track (bit 15 = linked to the
    track before), then the tracks back to back. lengths: override the stored lengths (e.g. a track without its end)."""
    lens = list(lengths) if lengths is not None else [len(t) for t in tracks]
    head = bytearray([len(tracks)]) + struct.pack("<HBB", wd, prio, flags)
    for i, n in enumerate(lens):
        head += struct.pack("<H", n | (0x8000 if i in linked else 0))
    return bytes(head) + b"".join(tracks)
