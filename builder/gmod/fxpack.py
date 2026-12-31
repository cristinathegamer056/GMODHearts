"""Compact pack of KH2 Drive form effects (formfx follow-up, project decision: a shippable compact format, loaded per form).

One pack per set: <out>/data_static/kh2sora/fx/<set>.dat, set = drive (sora.1..27, sora.110 / .111) / valor / wisdom / final.
data_static/*.dat is on GMod's addon whitelist (gmad AddonWhiteList.h, PUBLIC) and is read with file.Read(path, "GAME")
(wiki File_Search_Paths: DATA does not cover data_static, PUBLIC). The Lua reader is addon/kh2sora/lua/kh2sora/core/fxpack.lua.

File (all little-endian):
  "KFX1"  u16 version (1)  u16 n
  n x { u8 name length, name (ASCII "valor.13"), u32 offset (from the file start), u32 length, u8 method, u32 raw length }
  blocks: method 0 = the payload as is, method 1 = GMod util.Compress's LZMA: 5 props bytes + u64 raw length + an LZMA1 stream
          (the LZMA "alone" header with the real size; the stream ends with an end marker. util.Decompress reads it with the LZMA
          SDK (GMod Bootil): GUESS-light, not yet tried in a game; Python's lzma reads it with the size field set to unknown)
          method 2 = a payload over CHUNK bytes: { u32 length, such an LZMA block } for every CHUNK raw bytes, so that the client
          can stop between two blocks (master review I5; all packs together grow 10%)
Payload of one element:
  u8 flags (1 bound, 2 loop, 4 recorded given, 8 some batch has ages, 16 up given, 32 half: r, g, b are KH2's own numbers, 128 = full (fxdata.half); without it 255 = full, 64 the ages are halves of a frame), i16 bone, u16 frames, [u16 recorded], [3 x i16 up / 32767: the
     axis its upright batches (flag 4) turn about, their oy is then the way FORWARD; a pack without it is older: oy = up], u32 qpos, u32 qoff, u32 quv
     a quantized value v means v * q / 65536 (KH cm for x,y,z and ox,oy; texture units for u,v)
  u8 ntex, ntex x { u8 length, name }   texture names of the element ("" = none: the drawing side's plain material)
  per frame: u16 batches; per batch: u8 tex index (255 = none), u8 blend, u8 flags, u32 vertices n, u8 mode
     blend 0 additive, 1 alpha, 2 taken away (picture - colour x alpha), 3 solid: covers, writes depth (fxdata.SORA_BLENDS, boss_batches), 4 only
     writes depth: nothing of it is seen (fxpush.Mask)
     flags the recording's (1 offsets, 2 sorted, 4 upright, 8 ribbon) + 16 = drawn over everything, 32 = only what faces the eye (fxdata.OVER, FRONT); 64 =
     a second draw of an older build, not drawn any more
     (8: ox = the width across its way, signed, oy = 0; fxdata.ribbon_rows) + 128 = has ages
     then 7 planes of n i16 (x, y, z, ox, oy, u, v) and 4 planes of n u8 (r, g, b, a), with flag 128 one more: how long the point has been
     left behind, in quarters of a 60 Hz frame, up to 63.75; of an element that has older ones and no ribbon (D-BOSS-271) in halves (fxdata.batch_rows)
     mode bit 0 = the i16 planes are deltas (mod 65536) to the same planes of batch j of the previous frame (same n), else values as they
     are; bit 1 = one i8 follows the mode: how much further from the camera the batch counts in depth, cm (- = nearer; fxpush), the picture
     staying as it is; bit 2 = three i16 instead: that shift along the owner's axes (x, y, z as the corners');
     bit 3 = one more plane of n i16 at the batch's end, in the offsets' step: a plain billboard's way along the view (fxdata.batch_rows)
Vertices are those of gen/fx.lua (fxdata.convert_batch: Sora frame) after two lossless steps:
a triangle whose three vertices have alpha 0 (or, additive, colour 0) is left out (draws nothing), and the vertices past the
last whole triangle are left out (the client drops them too). Colours are exact (u8 as gen/fx.lua); x,y,z,ox,oy,u,v are rounded
to the element's step q / 65536 (max error q / 131072; measured per build, the log line "fxpack: ... max err").
"""
import lzma
import math
import struct

MAGIC = b"KFX1"
VERSION = 1
METHOD_STORED, METHOD_LZMA, METHOD_CHUNKS = 0, 1, 2
CHUNK = 1 << 17   # raw bytes per LZMA block of method 2: under 1 ms of util.Decompress, the only part of the decode that cannot be
# cut (fxsmooth: 512 KB took up to 3.3 ms; master.20, 14 MB in one block: 41 ms). The packs grow 16% against 512 KB
LZMA_FILTERS = [{"id": lzma.FILTER_LZMA1, "preset": 9, "dict_size": 1 << 24}]
Q_ONE = 65536
I16 = 32767
RIBBON = 8        # a batch flag of the recording
AGED = 128        # ours: one more plane, u8 x n: the ages
AGE_STEPS = 4     # a frame
LONG, LONG_STEPS = 64, 2    # element flag, and then so many


def gmod_lzma(raw):
    """util.Compress-shaped LZMA: props(5) + u64 size + stream (see the docstring)"""
    c = lzma.compress(raw, format=lzma.FORMAT_ALONE, filters=LZMA_FILTERS)
    return c[:5] + struct.pack("<Q", len(raw)) + c[13:]


def gmod_unlzma(blob):
    """Python's reading of gmod_lzma (liblzma wants the end marker with an unknown size)"""
    return lzma.decompress(blob[:5] + b"\xff" * 8 + blob[13:], format=lzma.FORMAT_ALONE)


def pack_block(p):
    """(method, bytes) of a payload: one LZMA block, or method 2 past CHUNK"""
    if len(p) <= CHUNK:
        return METHOD_LZMA, gmod_lzma(p)
    out = bytearray()
    for i in range(0, len(p), CHUNK):
        b = gmod_lzma(p[i:i + CHUNK])
        out += struct.pack("<I", len(b)) + b
    return METHOD_CHUNKS, bytes(out)


def unpack_block(method, b):
    if method == METHOD_LZMA:
        return gmod_unlzma(b)
    if method != METHOD_CHUNKS:
        return b
    q, out = 0, bytearray()
    while q < len(b):
        ln = struct.unpack_from("<I", b, q)[0]
        out += gmod_unlzma(b[q + 4:q + 4 + ln])
        q += 4 + ln
    return bytes(out)


def qstep(maxabs):
    """the u32 q of a plane set: |v| <= maxabs fits in i16 with step q / 65536"""
    q = max(1, int(math.ceil(maxabs * Q_ONE / I16)))
    while maxabs / (q / Q_ONE) > I16:
        q += 1
    return q


def visible(tri, blend):
    """a triangle (3 vertices of 11 numbers) draws something: some alpha > 0 and, additive or taken away, some colour > 0"""
    if max(v[10] for v in tri) <= 0:
        return False
    if blend in (0, 2) and max(max(v[7:10]) for v in tri) <= 0:
        return False
    return True


def cull(verts, blend, step=3):
    """lossless: whole triangles only, invisible ones left out. verts = [(x,y,z,ox,oy,u,v,r,g,b,a[,age])]. step 6 = a ribbon: all of it or
    nothing, its lines find their way by the lines before and after them"""
    out = []
    if step == 6:
        return verts if any(visible(verts[k:k + 3], blend) for k in range(0, len(verts), 3)) else []
    for k in range(0, len(verts) // 3 * 3, 3):
        tri = verts[k:k + 3]
        if visible(tri, blend):
            out += tri
    return out


def encode_element(frames, bound, bone, loop, recorded, texnames, up=None, half=False):
    """frames = [[(tex name or None, blend, flags, [11-tuples][, push])]] (fxdata's converted values, floats). Returns (payload bytes,
    {"verts": n, "err_pos": .., "err_off": .., "err_uv": ..}) - errors = max |decoded - float| per kind"""
    fr = [[(t, bl, fl | (AGED if any(len(v) > 11 and v[11] for v in vs) else 0), cull(vs, bl, 6 if fl & RIBBON else 3)) for t, bl, fl, vs, *_z in f] for f in frames]
    push = [[b[4] if len(b) > 4 else 0 for b in f] for f in frames]
    allv = [v for f in fr for _t, _b, _f, vs in f for v in vs]
    mp = max([abs(c) for v in allv for c in v[0:3]] + [0.0])
    mo = max([abs(c) for v in allv for c in (*v[3:5], *v[12:13])] + [0.0])
    mu = max([abs(c) for v in allv for c in v[5:7]] + [0.0])
    qp, qo, qu = qstep(mp), qstep(mo), qstep(mu)
    texs = []
    for f in fr:
        for t, _b, _f, _v in f:
            if t is not None and t not in texs:
                texs.append(t)
    if len(texs) > 254:
        raise ValueError("more than 254 textures in one element")
    flags = (1 if bound else 0) | (2 if loop else 0) | (4 if recorded else 0) | (8 if any(b[2] & AGED for f in fr for b in f) else 0) | (16 if up else 0) | (32 if half else 0)
    steps = AGE_STEPS
    if flags & 8 and not any(b[2] & RIBBON for f in fr for b in f) and max((v[11] for v in allv if len(v) > 11), default=0) * AGE_STEPS > 255:
        flags, steps = flags | LONG, LONG_STEPS
    out = bytearray(struct.pack("<BhH", flags, bone, len(fr)))
    if recorded:
        out += struct.pack("<H", recorded)
    if up:
        out += struct.pack("<3h", *(int(round(c * I16)) for c in up))
    out += struct.pack("<III", qp, qo, qu)
    out += struct.pack("<B", len(texs))
    for t in texs:
        b = t.encode("ascii")
        out += struct.pack("<B", len(b)) + b
    err = {"pos": 0.0, "off": 0.0, "uv": 0.0}
    prev = []
    for f, zs in zip(fr, push):
        out += struct.pack("<H", len(f))
        cur = []
        for j, (t, bl, fl, vs) in enumerate(f):
            n = len(vs)
            planes = []
            for c, q, kind in ((0, qp, "pos"), (1, qp, "pos"), (2, qp, "pos"), (3, qo, "off"), (4, qo, "off"), (5, qu, "uv"), (6, qu, "uv")):
                p = []
                for v in vs:
                    iv = int(round(v[c] * Q_ONE / q))
                    iv = max(-I16, min(I16, iv))
                    e = abs(iv * q / Q_ONE - v[c])
                    if e > err[kind]:
                        err[kind] = e
                    p.append(iv)
                planes.append(p)
            mode = 1 if j < len(prev) and len(prev[j][0]) == n and n else 0
            deep = bool(vs) and len(vs[0]) > 12
            out += struct.pack("<BBBIB", texs.index(t) if t is not None else 255, bl, fl, n, mode | (8 if deep else 0) | (4 if isinstance(zs[j], list) else 2 if zs[j] else 0))
            if isinstance(zs[j], list):
                out += struct.pack("<3h", *zs[j])
            elif zs[j]:
                out += struct.pack("<b", zs[j])
            for k, p in enumerate(planes):
                w = [(a - b) & 0xFFFF for a, b in zip(p, prev[j][k])] if mode else [a & 0xFFFF for a in p]
                out += struct.pack(f"<{n}H", *w)
            for c in range(7, 11):
                out += bytes(int(v[c]) for v in vs)
            if fl & AGED:
                out += bytes(min(255, int(round(v[11] * steps))) for v in vs)
            if deep:
                out += struct.pack(f"<{n}h", *(max(-I16, min(I16, int(round(v[12] * Q_ONE / qo)))) for v in vs))
            cur.append(planes)
        prev = cur
    return bytes(out), {"verts": len(allv), "err_pos": err["pos"], "err_off": err["off"], "err_uv": err["uv"]}


def write_pack(path, elements, method=METHOD_LZMA):
    """elements = [(name, payload)] in order -> the pack file; returns its size"""
    head = bytearray(MAGIC + struct.pack("<HH", VERSION, len(elements)))
    entry_size = sum(1 + len(n.encode("ascii")) + 4 + 4 + 1 + 4 for n, _p in elements)
    off = len(head) + entry_size
    blocks = []
    for n, p in elements:
        m, b = pack_block(p) if method == METHOD_LZMA else (method, p)
        nb = n.encode("ascii")
        head += struct.pack("<B", len(nb)) + nb + struct.pack("<IIBI", off, len(b), m, len(p))
        blocks.append(b)
        off += len(b)
    with open(path, "wb") as f:
        f.write(bytes(head))
        for b in blocks:
            f.write(b)
    return off


def read_pack(path):
    """{name: payload bytes} (the Python reader, for tests and the error check)"""
    with open(path, "rb") as f:
        raw = f.read()
    if raw[:4] != MAGIC:
        raise ValueError("not a KFX1 pack")
    _v, n = struct.unpack_from("<HH", raw, 4)
    q, out = 8, {}
    for _ in range(n):
        ln = raw[q]
        name = raw[q + 1:q + 1 + ln].decode("ascii")
        q += 1 + ln
        off, size, method, rawlen = struct.unpack_from("<IIBI", raw, q)
        q += 13
        b = raw[off:off + size]
        p = unpack_block(method, b)
        if len(p) != rawlen:
            raise ValueError("%s: length %d != %d" % (name, len(p), rawlen))
        out[name] = p
    return out


def decode_element(p):
    """payload -> {"bound", "loop", "bone", "recorded"?, "frames": [[(tex, blend, flags, [11-tuples][, push])]]} (mirror of core/fxpack.lua)"""
    flags, bone, nf = struct.unpack_from("<BhH", p, 0)
    q = 5
    e, steps = {"bound": bool(flags & 1), "loop": bool(flags & 2), "bone": bone}, LONG_STEPS if flags & LONG else AGE_STEPS
    if flags & 32:
        e["half"] = True
    if flags & 4:
        (e["recorded"],) = struct.unpack_from("<H", p, q)
        q += 2
    if flags & 16:
        e["up"] = tuple(c / I16 for c in struct.unpack_from("<3h", p, q))
        q += 6
    qp, qo, qu = struct.unpack_from("<III", p, q)
    q += 12
    nt = p[q]
    q += 1
    texs = []
    for _ in range(nt):
        ln = p[q]
        texs.append(p[q + 1:q + 1 + ln].decode("ascii"))
        q += 1 + ln
    frames, prev = [], []
    for _ in range(nf):
        (nb,) = struct.unpack_from("<H", p, q)
        q += 2
        f, cur = [], []
        for j in range(nb):
            ti, bl, fl, n, mode = struct.unpack_from("<BBBIB", p, q)
            q += 8
            push = struct.unpack_from("<b", p, q) if mode & 2 else ([*struct.unpack_from("<3h", p, q)],) if mode & 4 else ()
            q += 1 if mode & 2 else 6 if mode & 4 else 0
            deep = mode & 8
            mode &= 1
            planes = []
            for k in range(7):
                w = list(struct.unpack_from(f"<{n}H", p, q))
                q += 2 * n
                if mode:
                    w = [(a + b) & 0xFFFF for a, b in zip(w, prev[j][k])]
                planes.append(w)
            cols = [p[q + c * n:q + (c + 1) * n] for c in range(4)]
            q += 4 * n
            old = [(p[q + i] / steps,) for i in range(n)] if fl & AGED else [()] * n
            q += n if fl & AGED else 0
            if deep:
                old = [(o[0] if o else 0, z * qo / Q_ONE) for o, z in zip(old, struct.unpack_from(f"<{n}h", p, q))]
                q += 2 * n
            cur.append(planes)

            def s16(x):
                return x - 0x10000 if x >= 0x8000 else x
            sc = (qp, qp, qp, qo, qo, qu, qu)
            vs = [tuple(s16(planes[k][i]) * sc[k] / Q_ONE for k in range(7)) + tuple(cols[c][i] for c in range(4)) + old[i] for i in range(n)]
            f.append((texs[ti] if ti != 255 else None, bl, fl, vs, *push))
        frames.append(f)
        prev = cur
    e["frames"] = frames
    return e
