"""Microsoft ADPCM wav (keyblades task 1): 4 bits a sample, for the per-Keyblade sound banks (project decision).

Format PUBLIC (Microsoft "Multimedia Data Standards Update" 1994, WAVE_FORMAT_ADPCM): RIFF WAVE, fmt tag 0x0002 with
wSamplesPerBlock + the 7 standard coefficient pairs, a `fact` chunk with the sample count, data in independent blocks: per
channel a predictor index, the first delta, sample 2, sample 1 (the header's first stored sample is the SECOND played), then one
signed nibble per sample (high nibble first, channels interleaved). Not KH2's own codec (our notes).

The last block is cut to the samples it needs (rounded up to a whole byte), so the length is the clip's own.
Every block is encoded with all 7 predictors (one path each) and the one with the least squared error is kept; then _refine
searches that predictor again with PATHS paths side by side and three first step sizes, which costs no bytes (blocks are
independent: numpy runs them together)."""
import os
import struct

import numpy as np

TAG = 0x0002
COEFS = np.array([(256, 0), (512, -256), (0, 0), (192, 64), (240, 0), (460, -208), (392, -232)], dtype=np.int64)
ADAPT = np.array([230, 230, 230, 230, 307, 409, 512, 614, 768, 614, 512, 409, 307, 230, 230, 230], dtype=np.int64)
MIN_DELTA = 16
HEAD = 7   # header bytes per channel
PATHS = 4  # kept paths of _refine (1 = off)
START = (0.25, 1.0, 4.0)   # _refine's first step sizes, x the guess of _encode_blocks
CHUNK = 4096   # lanes per _refine run (memory, cache)


def samples_per_block(block_align, ch):
    return (block_align - HEAD * ch) * 2 // ch + 2


def _encode_blocks(x):
    """x int64 (lanes, spb): each lane one block of one channel -> (predictor, delta0, nibbles (lanes, spb - 2))"""
    lanes, spb = x.shape
    nco = len(COEFS)
    c1, c2 = COEFS[:, 0][:, None], COEFS[:, 1][:, None]                  # (7, 1)
    s2 = np.broadcast_to(x[:, 0], (nco, lanes)).copy()
    s1 = np.broadcast_to(x[:, 1], (nco, lanes)).copy()
    # first step size: from the mean size of the first open-loop prediction errors
    k = min(spb - 2, 16)
    if k > 0:
        e = x[None, :, 2:2 + k] - ((x[None, :, 1:1 + k] * c1[..., None] + x[None, :, 0:k] * c2[..., None]) >> 8)
        delta = np.clip(np.abs(e).mean(axis=2).astype(np.int64) // 2, MIN_DELTA, 32767)
    else:
        delta = np.full((nco, lanes), MIN_DELTA, dtype=np.int64)
    d0 = delta.copy()
    err = np.zeros((nco, lanes), dtype=np.float64)
    nib = np.zeros((nco, lanes, max(spb - 2, 0)), dtype=np.int8)
    for i in range(2, spb):
        pred = (s1 * c1 + s2 * c2) >> 8
        q = np.clip(np.floor_divide(2 * (x[:, i] - pred) + delta, 2 * delta), -8, 7)
        s2 = s1
        s1 = np.clip(pred + q * delta, -32768, 32767)
        err += (x[:, i] - s1).astype(np.float64) ** 2
        nib[:, :, i - 2] = q
        delta = np.clip((ADAPT[q & 15] * delta) >> 8, MIN_DELTA, 32767)
    best = err.argmin(axis=0)
    at = np.arange(lanes)
    return best, d0[best, at], nib[best, at], err[best, at]


def _refine(x, best, d0, nib, err, paths=None):
    """_encode_blocks' result with a beam search over the nibbles of the chosen predictor: each step every kept path tries the
    nearest code and its two neighbours, the `paths` best sums of squared error go on. A lane keeps its old result unless the
    search beats it"""
    paths = PATHS if paths is None else paths
    lanes, spb = x.shape
    if paths < 2 or spb < 3:
        return best, d0, nib
    d0, nib = d0.copy(), nib.copy()
    for a in range(0, lanes, CHUNK):
        b = min(a + CHUNK, lanes)
        nd, nn, ne = _beam(x[a:b].astype(np.int32), best[a:b], d0[a:b], paths)
        win = ne < err[a:b]
        d0[a:b][win], nib[a:b][win] = nd[win], nn[win]
    return best, d0, nib


def _beam(x, best, d0, paths):
    lanes, spb = x.shape
    row = np.arange(lanes)[:, None]
    c1, c2 = COEFS[best, 0].astype(np.int32)[:, None], COEFS[best, 1].astype(np.int32)[:, None]
    adapt = ADAPT.astype(np.int32)
    start = np.clip((d0[:, None] * np.array(START)).astype(np.int64), MIN_DELTA, 32767).astype(np.int32)
    k = start.shape[1]
    delta = start
    s2, s1 = np.repeat(x[:, :1], k, axis=1), np.repeat(x[:, 1:2], k, axis=1)
    err = np.zeros((lanes, k))
    codes, froms = [], []
    for i in range(2, spb):
        want = x[:, i:i + 1]
        pred = (s1 * c1 + s2 * c2) >> 8
        q0 = np.floor_divide(2 * (want - pred) + delta, 2 * delta)
        q = np.clip(np.concatenate([q0, q0 - 1, q0 + 1], axis=1), -8, 7)
        pq = np.concatenate([pred] * 3, axis=1) + q * np.concatenate([delta] * 3, axis=1)
        v = np.clip(pq, -32768, 32767)
        d = (want - v).astype(np.float64)
        e = np.concatenate([err] * 3, axis=1) + d * d
        n = s1.shape[1]
        e[:, n:][(q[:, n:] == np.concatenate([q[:, :n]] * 2, axis=1))] = np.inf   # a neighbour clipped onto the nearest code
        keep = min(paths, e.shape[1])
        pick = np.argpartition(e, keep - 1, axis=1)[:, :keep]
        par = pick % n
        q = q[row, pick]
        err, s2, s1 = e[row, pick], s1[row, par], v[row, pick]
        delta = np.clip((adapt[q & 15] * delta[row, par]) >> 8, MIN_DELTA, 32767)
        # two paths in the same state: one is enough
        for j in range(1, keep):
            for h in range(j):
                same = (s1[:, j] == s1[:, h]) & (delta[:, j] == delta[:, h]) & (s2[:, j] == s2[:, h])
                lose = np.where(err[:, j] >= err[:, h], j, h)
                err[same, lose[same]] = np.inf
        codes.append(q.astype(np.int8))
        froms.append(par.astype(np.int8))
    at = err.argmin(axis=1)
    out_err = err[row[:, 0], at]
    nib = np.empty((lanes, spb - 2), dtype=np.int8)
    for i in range(spb - 3, -1, -1):
        nib[:, i] = codes[i][row[:, 0], at]
        at = froms[i][row[:, 0], at]
    return start[row[:, 0], at], nib, out_err


def encode(x, rate, block_align=None):
    """np.int16 (n, ch) -> the bytes of a whole MS-ADPCM wav"""
    return encode_many([x], rate, block_align)[0]


def encode_many(xs, rate, block_align=None):
    """encode() of several clips with the same channel count at once (all their blocks side by side: much faster)"""
    xs = [np.asarray(x, dtype=np.int16) for x in xs]
    for x in xs:
        if x.ndim != 2 or x.shape[1] not in (1, 2) or x.shape[1] != xs[0].shape[1]:
            raise ValueError(f"adpcm: expected (n, 1 or 2) samples, one channel count; got shape {x.shape}")
    if not xs:
        return []
    ch = xs[0].shape[1]
    block_align = block_align or 1024 * ch
    spb = samples_per_block(block_align, ch)
    counts = [-(-len(x) // spb) for x in xs]
    pads = [np.concatenate([x, np.repeat(x[-1:], c * spb - len(x), axis=0)]) for x, c in zip(xs, counts) if c]
    blocks = np.zeros((0, block_align), dtype=np.uint8)
    if pads:
        blocks = _pack_blocks(np.concatenate(pads).astype(np.int64), ch, block_align, spb)
    out, at = [], 0
    for x, c in zip(xs, counts):
        data = b""
        if c:
            last = len(x) - (c - 1) * spb                                # samples in the last block
            keep = HEAD * ch + (max(last - 2, 0) * ch + 1) // 2
            data = blocks[at:at + c].tobytes()[:(c - 1) * block_align + keep]
        out.append(_riff(data, len(x), ch, rate, block_align, spb))
        at += c
    return out


def _pack_blocks(pad, ch, block_align, spb):
    """int64 samples (blocks * spb, ch) -> uint8 (blocks, block_align)"""
    blocks = len(pad) // spb
    lanes = pad.reshape(blocks, spb, ch).transpose(0, 2, 1).reshape(blocks * ch, spb)
    best, d0, nib = _refine(lanes, *_encode_blocks(lanes))
    out = np.zeros((blocks, block_align), dtype=np.uint8)
    first = lanes.reshape(blocks, ch, spb)
    out[:, 0:ch] = best.reshape(blocks, ch)
    for k, v in enumerate((d0.reshape(blocks, ch), first[:, :, 1], first[:, :, 0])):
        out[:, ch + 2 * ch * k:ch + 2 * ch * (k + 1)] = v.astype("<i2").view(np.uint8).reshape(blocks, 2 * ch)
    u = (nib.reshape(blocks, ch, spb - 2).transpose(0, 2, 1).reshape(blocks, -1) & 15).astype(np.uint8)
    out[:, HEAD * ch:] = (u[:, 0::2] << 4) | u[:, 1::2]
    return out


def _riff(data, n, ch, rate, block_align, spb):
    fmt = struct.pack("<HHIIHHHHH", TAG, ch, rate, rate * block_align // spb, block_align, 4, 32, spb, len(COEFS))
    fmt += COEFS.astype("<i2").tobytes()
    body = b"WAVE"
    for cid, p in ((b"fmt ", fmt), (b"fact", struct.pack("<I", n)), (b"data", data)):
        body += cid + struct.pack("<I", len(p)) + p + (b"\0" if len(p) & 1 else b"")
    return b"RIFF" + struct.pack("<I", len(body)) + body


def decode(data):
    """bytes of an MS-ADPCM wav -> (np.int16 (n, ch), rate); the tests' oracle (n = the `fact` count)"""
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError("adpcm: not a RIFF WAVE")
    ck, at = {}, 12
    while at + 8 <= len(data):
        n = struct.unpack_from("<I", data, at + 4)[0]
        ck[data[at:at + 4]] = data[at + 8:at + 8 + n]
        at += 8 + n + (n & 1)
    tag, ch, rate, _, align, bits, _, _, nco = struct.unpack_from("<HHIIHHHHH", ck[b"fmt "], 0)
    if tag != TAG or bits != 4:
        raise ValueError(f"adpcm: format tag {tag}, {bits} bits")
    coefs = struct.unpack_from(f"<{2 * nco}h", ck[b"fmt "], 22)
    total = struct.unpack_from("<I", ck[b"fact"], 0)[0]
    d, out = ck[b"data"], []
    for b in range(0, len(d), align):
        blk = d[b:b + align]
        st = []
        rows = [[0] * ch, [0] * ch]
        for c in range(ch):
            p = blk[c]
            delta, a1, a2 = (struct.unpack_from("<h", blk, ch + 2 * ch * k + 2 * c)[0] for k in range(3))
            st.append([coefs[2 * p], coefs[2 * p + 1], delta, a1, a2])
            rows[0][c], rows[1][c] = a2, a1
        vals = []
        for i in range((len(blk) - HEAD * ch) * 2):
            by = blk[HEAD * ch + i // 2]
            u = by >> 4 if i % 2 == 0 else by & 15
            s = st[i % ch]
            v = ((s[3] * s[0] + s[4] * s[1]) >> 8) + (u - 16 if u > 7 else u) * s[2]
            v = max(-32768, min(32767, v))
            s[4], s[3] = s[3], v
            s[2] = max(MIN_DELTA, (int(ADAPT[u]) * s[2]) >> 8)
            vals.append(v)
        vals = vals[:len(vals) // ch * ch]
        out += rows + [vals[i:i + ch] for i in range(0, len(vals), ch)]
    return np.array(out[:total], dtype=np.int16).reshape(-1, ch), rate


def write(path, x, rate):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "wb") as f:
        f.write(encode(x, rate))
