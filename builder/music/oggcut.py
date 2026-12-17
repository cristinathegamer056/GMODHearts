"""Cuts an Ogg Vorbis track to the sample without decoding or encoding it (music plan task 1; research 2026-12-15 section 8).

  unwrap(scd) -> the Ogg file inside a KH2 (PC) SCD
  t = Track(ogg)      t.rate, t.length (samples), t.loop = (first, last) sample from the LoopStart / LoopEnd tags | None
  t.cut(a, b) -> Ogg Vorbis bytes that decode to exactly samples a .. b-1 of the track

How: a Vorbis packet gives sound only together with the one before it, and packet ends fall on fixed samples. The cut takes the
packet before `a` as well, so the first sound is exact, and lets the page positions trim both ends: the last page says how
many samples the file has, the first sound page says fewer than it decodes to, and the difference is cut off the front. That
page must hold two packets only (the one without sound and the first with sound): decoders trim what the page's last packet
gave. Exact in GMod's bass.dll and libvorbis, looped and after a seek (all 89 looping tracks); ffmpeg ignores the front trim.
"""
import re
import struct
from bisect import bisect_left, bisect_right

PAGE = 4096


def _table():
    t = []
    for i in range(256):
        r = i << 24
        for _ in range(8):
            r = ((r << 1) ^ 0x04C11DB7 if r & 0x80000000 else r << 1) & 0xFFFFFFFF
        t.append(r)
    return t


_CRC = _table()


def crc(b):
    c = 0
    for x in b:
        c = ((c << 8) & 0xFFFFFFFF) ^ _CRC[(c >> 24) ^ x]
    return c


def unwrap(d):
    i = d.find(b"OggS")
    for p in range(min(i if i >= 0 else 0x4000, 0x4000, max(0, len(d) - 0x20))):
        if d[p] in (0, 2, 3) and d[p + 1] == 0x20:       # the stream header: key, seek table size, size of the scrambled head
            k = d[p + 2]
            seek, head = struct.unpack_from("<II", d, p + 0x10)
            a = p + 0x20 + seek
            if 0 < head < 0x20000 and bytes(x ^ k for x in d[a:a + 4]) == b"OggS":
                return bytes(x ^ k for x in d[a:a + head]) + d[a + head:]
    if i < 0:
        raise ValueError("no Ogg sound in this file")
    return d[i:]


def _packets(o):
    """-> (packets, [(granule, packets complete so far) per page])"""
    p, out, cur, pages = 0, [], b"", []
    while o[p:p + 4] == b"OggS" and len(o) >= p + 27:
        gran, = struct.unpack_from("<q", o, p + 6)
        n = o[p + 26]
        q = p + 27 + n
        for x in o[p + 27:q]:
            cur += o[q:q + x]
            q += x
            if x < 255:
                out.append(cur)
                cur = b""
        pages.append((gran, len(out)))
        p = q
        if p > len(o):
            raise ValueError("the file is cut short")
    return out, pages


def _mode_flags(setup):
    """long / short block per mode: the list at the very end of the setup header, read backwards"""
    bits = int.from_bytes(setup, "little")
    n = bits.bit_length() - 1                            # the framing bit
    flags, count = [], 0
    while n >= 47 and len(flags) < 64:
        n -= 41                                          # 1 flag, 16 + 16 zero bits, 8 mapping
        m = bits >> n
        if (m >> 1) & 0xFFFFFFFF:
            break
        flags.append(m & 1)
        if ((bits >> (n - 6)) & 63) + 1 == len(flags):   # the number of modes stands in front of the list
            count = len(flags)
    if not count:
        raise ValueError("unknown Vorbis setup header")
    return flags[:count][::-1]


def _lacing(p):
    return b"\xff" * (len(p) // 255) + bytes([len(p) % 255])


def _mux(head, audio, gran):
    """head: id, comment, setup packets; gran[i] = the position after audio[i]"""
    out = []

    def page(segs, body, g, flags):
        h = bytearray(b"OggS\0" + bytes([flags]) + struct.pack("<qIII", g, 1, len(out), 0) + bytes([len(segs)]) + segs + body)
        struct.pack_into("<I", h, 22, crc(h))
        out.append(bytes(h))
    page(_lacing(head[0]), head[0], 0, 2)
    segs, body, q = _lacing(head[1]) + _lacing(head[2]), head[1] + head[2], 0
    for i in range(0, len(segs), 255):
        s = segs[i:i + 255]
        n = sum(s)
        page(s, body[q:q + n], 0 if min(s) < 255 else -1, 1 if i and segs[i - 1] == 255 else 0)
        q += n
    i = 0
    while i < len(audio):
        j, size, segs = i, 0, b""
        while j < len(audio) and (j == i or size < PAGE and len(segs) + len(_lacing(audio[j])) <= 255) and (i or j < 2):
            size += len(audio[j])
            segs += _lacing(audio[j])
            j += 1
        page(segs, b"".join(audio[i:j]), gran[j - 1], 4 if j == len(audio) else 0)
        i = j
    return b"".join(out)


class Track:
    def __init__(self, ogg):
        pk, pages = _packets(ogg)
        if len(pk) < 6 or pk[0][:7] != b"\x01vorbis" or pk[1][:7] != b"\x03vorbis" or pk[2][:7] != b"\x05vorbis":
            raise ValueError("not an Ogg Vorbis track")
        self.rate, = struct.unpack_from("<I", pk[0], 12)
        self.head, self.audio = pk[:3], pk[3:]
        block = (1 << (pk[0][28] & 15), 1 << (pk[0][28] >> 4))
        flags = _mode_flags(pk[2])
        mask = (1 << (len(flags) - 1).bit_length()) - 1
        size = []
        for p in self.audio:
            m = (p[0] >> 1) & mask if p else len(flags)
            if m >= len(flags) or p[0] & 1:
                raise ValueError("damaged Vorbis packet")
            size.append(block[flags[m]])
        self.end = [0]                                   # end[i] = samples the track has after packet i
        for a, b in zip(size, size[1:]):
            self.end.append(self.end[-1] + (a + b) // 4)
        for g, n in pages[:-1]:
            if n > 3 and g >= 0 and g != self.end[n - 4]:
                raise ValueError("the track's page positions do not match its packets")
        self.length = min(pages[-1][0], self.end[-1])
        tags = {k.lower(): int(v) for k, v in re.findall(rb"(?i)(LoopStart|LoopEnd)=(\d+)", pk[1])}
        self.loop = (tags[b"loopstart"], tags[b"loopend"]) if len(tags) == 2 else None

    def cut(self, a, b):
        if not 0 <= a < b <= self.length:
            raise ValueError(f"cut {a}..{b} does not fit a track of {self.length} samples")
        k = bisect_right(self.end, a) - 1
        e = bisect_left(self.end, b)
        comment = b"\x03vorbis" + bytes(8) + b"\x01"     # no tags
        return _mux([self.head[0], comment, self.head[2]], self.audio[k:e + 1], [min(x, b) - a for x in self.end[k:e + 1]])
