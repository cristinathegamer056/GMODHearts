"""KH2.IDX / KH2.IMG reader (PS2 KH2 FM): name hashes, sub-IDX, IMG decompression.

Ported from PUBLIC OpenKH (github.com/OpenKH/OpenKh, OpenKh.Kh2/Idx.cs, Img.cs, IdxDictionary.cs) and
checked against OpenKh.Kh2.dll at OpenKH (hashes, Img.Compress output) and OpenKH IdxImg's extract of the disc.
"""
import struct
from collections import namedtuple

SEC = 0x800  # PUBLIC OpenKH Img.IsoBlockAlign

IdxEntry = namedtuple("IdxEntry", "hash32 hash16 compressed streamed blocks offset length")


def hash32(name):
    """PUBLIC OpenKH Idx.GetHash32: CRC32 poly 0x04C11DB7, MSB-first, init -1, final NOT, over UTF-8 bytes."""
    c = 0xFFFFFFFF
    for b in name.encode("utf-8"):
        c ^= b << 24
        for _ in range(8):
            c = ((c << 1) ^ 0x04C11DB7) if c & 0x80000000 else (c << 1)
            c &= 0xFFFFFFFF
    return c ^ 0xFFFFFFFF


def hash16(name):
    """PUBLIC OpenKH Idx.GetHash16: CRC16 poly 0x1021, init -1, final NOT, over the UTF-8 bytes LAST to FIRST."""
    s = 0xFFFF
    for b in reversed(name.encode("utf-8")):
        s ^= b << 8
        for _ in range(8):
            s = ((s << 1) ^ 0x1021) if s & 0x8000 else (s << 1)
            s &= 0xFFFF
    return s ^ 0xFFFF


def parse_idx(data):
    """PUBLIC OpenKH Idx.Read: u32 count, then count x 16-byte entries. Returns {(hash32, hash16): IdxEntry}."""
    if len(data) < 4:
        raise ValueError("IDX too short")
    n = struct.unpack_from("<I", data, 0)[0]
    if len(data) != 4 + 16 * n:  # PUBLIC OpenKH Idx.IsValid
        raise ValueError("IDX size %d does not match %d entries" % (len(data), n))
    out = {}
    for k in range(n):
        h32, h16, desc, off, length = struct.unpack_from("<IHHIi", data, 4 + 16 * k)
        comp = bool(desc & 0x4000)
        bl = desc & 0x3FFF
        if comp and length >= 0x1000000:  # PUBLIC OpenKH Idx.Entry.BlockLength hack (IdxBlockSizeBugTest)
            bl |= 0x1000
        out[(h32, h16)] = IdxEntry(h32, h16, comp, bool(desc & 0x8000), bl + 1, off, length)
    return out


def decompress(src, length):
    """Port of PUBLIC OpenKH Img.Decompress. Data is read backwards: trailing zero padding, key byte, u32 size
    (stored so it reads little-endian backwards), then literals; key + idx(>0) + len = copy len+3 bytes from
    dst[pos + idx]; key + 0 = a literal key byte. `length` is the IDX entry length; a different size is an error."""
    si = len(src) - 1
    key = 0
    while si > 0:
        key = src[si]
        si -= 1
        if key != 0:
            break
    if si <= 0 or key == 0:
        size = 0
        if length != size:
            raise ValueError("compressed data empty, IDX length %d" % length)
        return b""
    if si < 3:
        raise ValueError("compressed data truncated")
    size = src[si] | (src[si - 1] << 8) | (src[si - 2] << 16) | (src[si - 3] << 24)
    si -= 4
    if size != length:
        raise ValueError("decompressed size %d, IDX length %d" % (size, length))
    dst = bytearray(size)
    di = size - 1
    while di >= 0 and si >= 0:
        data = src[si]
        si -= 1
        if data == key and si >= 0:
            ci = src[si]
            si -= 1
            if ci > 0 and si >= 0:
                n = src[si] + 3
                si -= 1
                for _ in range(n):
                    if di < 0:
                        break
                    if di + ci >= size:
                        raise ValueError("back-reference past end of data")
                    dst[di] = dst[di + ci]
                    di -= 1
            else:
                dst[di] = data
                di -= 1
        else:
            dst[di] = data
            di -= 1
    return bytes(dst)


class Kh2Img:
    """Reads files from KH2.IDX/KH2.IMG on an Iso. Paths: `KH2/<name>` (main IDX) or `<sub>/<name>` (sub-IDX
    `<sub>.idx`, itself a file in the main IDX; its offsets point into the same KH2.IMG, PUBLIC OpenKH Img ctor)."""

    def __init__(self, iso):
        self._iso = iso
        self._main = parse_idx(iso.read("KH2.IDX"))
        self._img = iso.open("KH2.IMG")
        self._subs = {}

    def _table(self, sub):
        if sub == "KH2":
            return self._main
        if sub not in self._subs:
            e = self._main.get(_key(sub + ".idx"))
            self._subs[sub] = parse_idx(self._data(e)) if e else None
        return self._subs[sub]

    def entry(self, ps2_path):
        sub, sep, name = ps2_path.partition("/")
        t = self._table(sub) if sep and name else None
        e = t.get(_key(name)) if t else None
        if e is None:
            raise KeyError(ps2_path)
        return e

    def exists(self, ps2_path):
        try:
            self.entry(ps2_path)
            return True
        except KeyError:
            return False

    def _data(self, e):
        self._img.seek(e.offset * SEC)
        if e.compressed:  # PUBLIC OpenKH Img.FileOpen: BlockLength * 0x800 + 0x800 bytes, then Decompress
            raw = self._img.read(e.blocks * SEC)
            return decompress(raw, e.length)
        raw = self._img.read(e.length)
        if len(raw) != e.length:
            raise ValueError("IMG entry past end of KH2.IMG")
        return raw

    def read(self, ps2_path):
        return self._data(self.entry(ps2_path))


def _key(name):
    return hash32(name), hash16(name)
