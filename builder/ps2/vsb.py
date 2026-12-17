"""PS2 KH2 FM voice bank: `voice/us/battle/*.vsb`, and BAR entry type 34 of the summon `.a.fm` (same layout, DATA).

Layout (DATA, the user's disc; our notes):
  +0x00 "IopVoice"  +0x08 u32 (0 on every bank seen)  +0x0C u32 count
  +0x10 (u32 offset, u32 size)[count], offset relative to 0x10 + 8*count; 0xFFFFFFFF = empty id
  clip = a standard VAGp (big-endian header, sample rate u32 at +0x10), PS-ADPCM mono.
"""
import struct

MAGIC = b"IopVoice"
EMPTY = 0xFFFFFFFF


class Vsb:
    def __init__(self, data):
        if len(data) < 16 or data[:8] != MAGIC:
            raise ValueError("not an IopVoice bank")
        self.count = struct.unpack_from("<I", data, 12)[0]
        self.base = 16 + 8 * self.count
        if self.base > len(data):
            raise ValueError("IopVoice table past end")
        self.tab = [struct.unpack_from("<II", data, 16 + 8 * i) for i in range(self.count)]
        for o, s in self.tab:
            if o != EMPTY and self.base + o + s > len(data):
                raise ValueError("IopVoice clip past end")
        self.d = data

    def present(self):
        return [o != EMPTY for o, _ in self.tab]

    def clip(self, i):
        if not 0 <= i < self.count or self.tab[i][0] == EMPTY:
            return None
        o, s = self.tab[i]
        return self.d[self.base + o:self.base + o + s]

    def rate(self, i):
        c = self.clip(i)
        if c is None:
            return None
        if c[:4] != b"VAGp":
            raise ValueError("clip %d is not VAGp" % i)
        return struct.unpack_from(">I", c, 0x10)[0]
