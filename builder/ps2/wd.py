"""PS2 KH2 FM WD wave bank (`se/waveNNNN.wd`, or BAR entry type 32 of an `obj/*.a.fm`): header, regions, samples.

Layout (DATA, the user's disc; EXE; our notes and ps2-seb.md section 5):
  +0x00 "WD"  +0x02 u16 bank id  +0x04 u32 sample area size  +0x08 u32 instruments  +0x0C u32 regions
  +0x10 u32 (SPU address field)  +0x14 12 zero bytes  +0x20 u32 instrument offset[instruments] (from the WD start,
  -> its first region); regions: 0x20 bytes each from align16(0x20 + 4*instruments); the sample area (PS-ADPCM)
  follows the region table and region sample offsets count from its start.
Region (0x20): +00 u8 bit 0 stereo pair, +01 u8 bit 1 last region of the instrument, +02 u8 bit 0 key ranges apply
  (read together as the u32 at +00: 0x1 / 0x200 / 0x10000), +04 u32 sample offset, +08 u32 loop offset (from the
  sample start), +0C u16 ADSR1, +0E u16 ADSR2, +10 s32 pitch word (1/2^24 semitone), +14 u8 key high, +15 u8 velocity
  high, +16 u8 volume, +17 u8 pan, +18 u8 dry/effect mode. No key low / velocity low (EXE).
Which region plays: the SE path (our renderer) always uses `first(prog)` (EXE, ps2-seb.md s5);
`pick(prog, key, velocity)` is the driver's key/velocity walk, used only by its BGM voice update.
"""
import struct
from dataclasses import dataclass

F_STEREO, F_LAST, F_KEYRANGE = 0x1, 0x200, 0x10000


@dataclass(frozen=True)
class Region:
    index: int          # position in the WD's region table
    flags: int          # u32 at +00
    sample_offset: int
    loop_offset: int
    adsr1: int
    adsr2: int
    pitch_word: int
    key_hi: int
    vel_hi: int
    volume: int
    pan: int
    mode: int

    @property
    def stereo(self):
        return bool(self.flags & F_STEREO)

    @property
    def last(self):
        return bool(self.flags & F_LAST)

    @property
    def key_ranges(self):
        return bool(self.flags & F_KEYRANGE)


class Wd:
    def __init__(self, data):
        if len(data) < 0x20 or data[:2] != b"WD":
            raise ValueError("not a WD")
        self.bank_id, self.sample_size, self.n_instruments, self.n_regions = struct.unpack_from("<HIII", data, 2)
        self.region_base = (0x20 + 4 * self.n_instruments + 15) & ~15
        if self.region_base + 0x20 * self.n_regions > len(data):
            raise ValueError("WD tables past end")
        self.instrument_offsets = list(struct.unpack_from("<%dI" % self.n_instruments, data, 0x20))
        self.sample_base = self.region_base + 0x20 * self.n_regions
        self.d = data

    def region(self, i):
        if not 0 <= i < self.n_regions:
            raise IndexError("WD region %d of %d" % (i, self.n_regions))
        v = struct.unpack_from("<IIIHHiBBBBB", self.d, self.region_base + 0x20 * i)
        return Region(i, *v)

    def _first_index(self, prog):
        if not 0 <= prog < self.n_instruments:
            raise IndexError("WD instrument %d of %d" % (prog, self.n_instruments))
        off = self.instrument_offsets[prog] - self.region_base
        if off < 0 or off % 0x20 or off // 0x20 >= self.n_regions:
            raise ValueError("WD instrument %d offset 0x%x not on a region" % (prog, self.instrument_offsets[prog]))
        return off // 0x20

    def first(self, prog):
        """The instrument's first region: the one the SE path plays (EXE)."""
        return self.region(self._first_index(prog))

    def instrument(self, prog):
        """The instrument's regions: from its first region up to the one flagged last, the next instrument's first
        region, or the table end, whichever comes first (DATA: one region per instrument on the proven SE banks)."""
        i = self._first_index(prog)
        starts = {self._first_index(p) for p in range(self.n_instruments)}
        out = [self.region(i)]
        while not out[-1].last and i + 1 < self.n_regions and i + 1 not in starts:
            i += 1
            out.append(self.region(i))
        return out

    def pick(self, prog, key, velocity):
        """The driver's region walk at note-on (EXE; BGM only, the SE path uses `first`):
        start at the instrument's first region; if that region has the key-range flag, step on while key high <
        key; then step on while velocity high < velocity. A region with both key-range and last flags ends either
        walk. The walk is not bounded by the instrument (the driver reads on through the table); here running off
        the region table returns None."""
        i = self._first_index(prog)
        r = self.region(i)
        stop = F_KEYRANGE | F_LAST
        if r.flags & F_KEYRANGE:
            while (r.flags & stop) != stop and r.key_hi < key:
                i += 1
                if i >= self.n_regions:
                    return None
                r = self.region(i)
        while (r.flags & stop) != stop and r.vel_hi < velocity:
            i += 1
            if i >= self.n_regions:
                return None
            r = self.region(i)
        return r

    def sample(self, region):
        """The PS-ADPCM blocks from the region's sample offset through the first block with the end flag (byte 1
        bit 0, PUBLIC psx-spx), or to the end of the data if none has it."""
        start = self.sample_base + region.sample_offset
        if start > len(self.d):
            raise ValueError("WD region %d sample offset 0x%x past end" % (region.index, region.sample_offset))
        p = start
        while p + 16 <= len(self.d):
            p += 16
            if self.d[p - 15] & 1:
                break
        return self.d[start:p]
