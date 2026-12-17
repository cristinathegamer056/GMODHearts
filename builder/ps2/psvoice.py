"""PlayStation 2 sound voices: ADPCM decoding, interpolation, envelope, mixing.

Reference: nocash, "PSX Specifications", chapter "Sound Processing Unit (SPU)".
"""

import numpy as np

# "SPU ADPCM Pitch", 4-Point Gaussian Interpolation: the table as printed.
GAUSS = (
    -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001,
    -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001, -0x0001,
    0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0001,
    0x0001, 0x0001, 0x0001, 0x0002, 0x0002, 0x0002, 0x0003, 0x0003,
    0x0003, 0x0004, 0x0004, 0x0005, 0x0005, 0x0006, 0x0007, 0x0007,
    0x0008, 0x0009, 0x0009, 0x000A, 0x000B, 0x000C, 0x000D, 0x000E,
    0x000F, 0x0010, 0x0011, 0x0012, 0x0013, 0x0015, 0x0016, 0x0018,
    0x0019, 0x001B, 0x001C, 0x001E, 0x0020, 0x0021, 0x0023, 0x0025,
    0x0027, 0x0029, 0x002C, 0x002E, 0x0030, 0x0033, 0x0035, 0x0038,
    0x003A, 0x003D, 0x0040, 0x0043, 0x0046, 0x0049, 0x004D, 0x0050,
    0x0054, 0x0057, 0x005B, 0x005F, 0x0063, 0x0067, 0x006B, 0x006F,
    0x0074, 0x0078, 0x007D, 0x0082, 0x0087, 0x008C, 0x0091, 0x0096,
    0x009C, 0x00A1, 0x00A7, 0x00AD, 0x00B3, 0x00BA, 0x00C0, 0x00C7,
    0x00CD, 0x00D4, 0x00DB, 0x00E3, 0x00EA, 0x00F2, 0x00FA, 0x0101,
    0x010A, 0x0112, 0x011B, 0x0123, 0x012C, 0x0135, 0x013F, 0x0148,
    0x0152, 0x015C, 0x0166, 0x0171, 0x017B, 0x0186, 0x0191, 0x019C,
    0x01A8, 0x01B4, 0x01C0, 0x01CC, 0x01D9, 0x01E5, 0x01F2, 0x0200,
    0x020D, 0x021B, 0x0229, 0x0237, 0x0246, 0x0255, 0x0264, 0x0273,
    0x0283, 0x0293, 0x02A3, 0x02B4, 0x02C4, 0x02D6, 0x02E7, 0x02F9,
    0x030B, 0x031D, 0x0330, 0x0343, 0x0356, 0x036A, 0x037E, 0x0392,
    0x03A7, 0x03BC, 0x03D1, 0x03E7, 0x03FC, 0x0413, 0x042A, 0x0441,
    0x0458, 0x0470, 0x0488, 0x04A0, 0x04B9, 0x04D2, 0x04EC, 0x0506,
    0x0520, 0x053B, 0x0556, 0x0572, 0x058E, 0x05AA, 0x05C7, 0x05E4,
    0x0601, 0x061F, 0x063E, 0x065C, 0x067C, 0x069B, 0x06BB, 0x06DC,
    0x06FD, 0x071E, 0x0740, 0x0762, 0x0784, 0x07A7, 0x07CB, 0x07EF,
    0x0813, 0x0838, 0x085D, 0x0883, 0x08A9, 0x08D0, 0x08F7, 0x091E,
    0x0946, 0x096F, 0x0998, 0x09C1, 0x09EB, 0x0A16, 0x0A40, 0x0A6C,
    0x0A98, 0x0AC4, 0x0AF1, 0x0B1E, 0x0B4C, 0x0B7A, 0x0BA9, 0x0BD8,
    0x0C07, 0x0C38, 0x0C68, 0x0C99, 0x0CCB, 0x0CFD, 0x0D30, 0x0D63,
    0x0D97, 0x0DCB, 0x0E00, 0x0E35, 0x0E6B, 0x0EA1, 0x0ED7, 0x0F0F,
    0x0F46, 0x0F7F, 0x0FB7, 0x0FF1, 0x102A, 0x1065, 0x109F, 0x10DB,
    0x1116, 0x1153, 0x118F, 0x11CD, 0x120B, 0x1249, 0x1288, 0x12C7,
    0x1307, 0x1347, 0x1388, 0x13C9, 0x140B, 0x144D, 0x1490, 0x14D4,
    0x1517, 0x155C, 0x15A0, 0x15E6, 0x162C, 0x1672, 0x16B9, 0x1700,
    0x1747, 0x1790, 0x17D8, 0x1821, 0x186B, 0x18B5, 0x1900, 0x194B,
    0x1996, 0x19E2, 0x1A2E, 0x1A7B, 0x1AC8, 0x1B16, 0x1B64, 0x1BB3,
    0x1C02, 0x1C51, 0x1CA1, 0x1CF1, 0x1D42, 0x1D93, 0x1DE5, 0x1E37,
    0x1E89, 0x1EDC, 0x1F2F, 0x1F82, 0x1FD6, 0x202A, 0x207F, 0x20D4,
    0x2129, 0x217F, 0x21D5, 0x222C, 0x2282, 0x22DA, 0x2331, 0x2389,
    0x23E1, 0x2439, 0x2492, 0x24EB, 0x2545, 0x259E, 0x25F8, 0x2653,
    0x26AD, 0x2708, 0x2763, 0x27BE, 0x281A, 0x2876, 0x28D2, 0x292E,
    0x298B, 0x29E7, 0x2A44, 0x2AA1, 0x2AFF, 0x2B5C, 0x2BBA, 0x2C18,
    0x2C76, 0x2CD4, 0x2D33, 0x2D91, 0x2DF0, 0x2E4F, 0x2EAE, 0x2F0D,
    0x2F6C, 0x2FCC, 0x302B, 0x308B, 0x30EA, 0x314A, 0x31AA, 0x3209,
    0x3269, 0x32C9, 0x3329, 0x3389, 0x33E9, 0x3449, 0x34A9, 0x3509,
    0x3569, 0x35C9, 0x3629, 0x3689, 0x36E8, 0x3748, 0x37A8, 0x3807,
    0x3867, 0x38C6, 0x3926, 0x3985, 0x39E4, 0x3A43, 0x3AA2, 0x3B00,
    0x3B5F, 0x3BBD, 0x3C1B, 0x3C79, 0x3CD7, 0x3D35, 0x3D92, 0x3DEF,
    0x3E4C, 0x3EA9, 0x3F05, 0x3F62, 0x3FBD, 0x4019, 0x4074, 0x40D0,
    0x412A, 0x4185, 0x41DF, 0x4239, 0x4292, 0x42EB, 0x4344, 0x439C,
    0x43F4, 0x444C, 0x44A3, 0x44FA, 0x4550, 0x45A6, 0x45FC, 0x4651,
    0x46A6, 0x46FA, 0x474E, 0x47A1, 0x47F4, 0x4846, 0x4898, 0x48E9,
    0x493A, 0x498A, 0x49D9, 0x4A29, 0x4A77, 0x4AC5, 0x4B13, 0x4B5F,
    0x4BAC, 0x4BF7, 0x4C42, 0x4C8D, 0x4CD7, 0x4D20, 0x4D68, 0x4DB0,
    0x4DF7, 0x4E3E, 0x4E84, 0x4EC9, 0x4F0E, 0x4F52, 0x4F95, 0x4FD7,
    0x5019, 0x505A, 0x509A, 0x50DA, 0x5118, 0x5156, 0x5194, 0x51D0,
    0x520C, 0x5247, 0x5281, 0x52BA, 0x52F3, 0x532A, 0x5361, 0x5397,
    0x53CC, 0x5401, 0x5434, 0x5467, 0x5499, 0x54CA, 0x54FA, 0x5529,
    0x5558, 0x5585, 0x55B2, 0x55DE, 0x5609, 0x5632, 0x565B, 0x5684,
    0x56AB, 0x56D1, 0x56F6, 0x571B, 0x573E, 0x5761, 0x5782, 0x57A3,
    0x57C3, 0x57E2, 0x57FF, 0x581C, 0x5838, 0x5853, 0x586D, 0x5886,
    0x589E, 0x58B5, 0x58CB, 0x58E0, 0x58F4, 0x5907, 0x5919, 0x592A,
    0x593A, 0x5949, 0x5958, 0x5965, 0x5971, 0x597C, 0x5986, 0x598F,
    0x5997, 0x599E, 0x59A4, 0x59A9, 0x59AD, 0x59B0, 0x59B2, 0x59B3,
)

# "CDROM File XA-ADPCM", Pos/neg Tables: weights of the last sample and the one before.
_FILTERS = ((0, 0), (60, 0), (115, -52), (98, -55), (122, -60))

_BLOCK_BYTES = 16
_BLOCK_SAMPLES = 28

# "SPU ADPCM Samples", Flag Bits.
_LOOP_END = 1
_LOOP_REPEAT = 2
_LOOP_START = 4

_LEVEL_MAX = 0x7FFF
_STEP_MAX = 0x4000


def decode_block(block, last, before):
    """Decode one 16-byte block; return (28 samples, last, before)."""
    if len(block) != _BLOCK_BYTES:
        raise ValueError(f"an ADPCM block has 16 bytes, got {len(block)}")
    shift = block[0] & 15
    number = block[0] >> 4
    if number >= len(_FILTERS):
        raise ValueError(f"unknown ADPCM filter {number}, only 0 to 4 exist")
    if shift > 12:
        shift = 9  # "XA-ADPCM Header Bytes": 13..15 act the same as 9
    weight_last, weight_before = _FILTERS[number]

    samples = []
    for pair in block[2:]:
        for nibble in (pair & 15, pair >> 4):
            value = ((nibble ^ 8) - 8 << 12 >> shift) + (
                last * weight_last + before * weight_before + 32 >> 6)
            if value > 32767:
                value = 32767
            elif value < -32768:
                value = -32768
            samples.append(value)
            before = last
            last = value
    return samples, last, before


def interpolate(a, b, c, d, phase):
    """Value between four samples, oldest first; phase 0..255."""
    # "SPU ADPCM Pitch", 4-Point Gaussian Interpolation.
    return ((GAUSS[255 - phase] * a >> 15) + (GAUSS[511 - phase] * b >> 15)
            + (GAUSS[256 + phase] * c >> 15) + (GAUSS[phase] * d >> 15))


def _rate(shift, change, exponential):
    """Envelope rate as (samples to wait, level change, exponential)."""
    # "SPU Volume and ADSR Generator", Envelope Operation.
    return 1 << max(0, shift - 11), change << max(0, 11 - shift), exponential


class Envelope:
    """Volume envelope of a voice ("SPU Volume and ADSR Generator")."""

    def __init__(self, reg1, reg2):
        self.level = 0
        self.state = "off"
        self._waited = 0
        self.set(reg1, reg2)

    def set(self, reg1, reg2):
        """Take new register values; level, state and waiting go on."""
        self._sustain_level = min(((reg1 & 15) + 1) * 0x800, _LEVEL_MAX)
        sustain_step = reg2 >> 6 & 3
        falling = reg2 >> 14 & 1
        self._rates = {
            "attack": _rate(reg1 >> 10 & 31, 7 - (reg1 >> 8 & 3), bool(reg1 & 0x8000)),
            "decay": _rate(reg1 >> 4 & 15, -8, True),
            "sustain": _rate(reg2 >> 8 & 31,
                             sustain_step - 8 if falling else 7 - sustain_step,
                             bool(reg2 & 0x8000)),
            "release": _rate(reg2 & 31, -8, bool(reg2 & 0x20)),
        }

    def key_on(self):
        self.level = 0
        self._enter("attack")

    def key_off(self):
        if self.state not in ("off", "release"):
            self._enter("release")

    def step(self):
        """Let one output sample of time pass; return the new level."""
        state = self.state
        if state == "off":
            return 0
        level = self.level
        wait, change, exponential = self._rates[state]
        if exponential and change > 0 and level > 0x6000:
            wait *= 4
        self._waited += 1
        if self._waited >= wait:
            self._waited = 0
            if exponential and change < 0:
                change = change * level >> 15
            level = self.level = min(max(level + change, 0), _LEVEL_MAX)

        if state == "attack":
            if level == _LEVEL_MAX:
                self._enter("decay" if level > self._sustain_level else "sustain")
        elif state == "decay":
            if level <= self._sustain_level:
                self._enter("sustain")
        elif state == "release":
            if level == 0:
                self._enter("off")
        return level

    def _enter(self, state):
        self.state = state
        self._waited = 0

    def _silence(self):
        self.level = 0
        self._enter("off")


def _fixed_volume(register):
    """Bits 0-14 of a volume register as a signed number."""
    return ((register & 0x7FFF) ^ 0x4000) - 0x4000


class Voice:
    """One keyed-on voice playing a sound made of ADPCM blocks."""

    def __init__(self, data, repeat_offset, reg1, reg2, step):
        count = len(data) // _BLOCK_BYTES
        if count == 0:
            raise ValueError("the sound needs at least one block of 16 bytes")
        if repeat_offset < 0:
            raise ValueError("repeat_offset must not be negative")
        self.ran = 0
        self._data = bytes(data[:count * _BLOCK_BYTES])
        self._count = count
        self._repeat = min(repeat_offset // _BLOCK_BYTES, count - 1)
        self._last = self._before = 0
        # The three samples before the current block, then its own 28.
        self._window = [0] * (3 + _BLOCK_SAMPLES)
        self._start = 0  # source samples played before the current block
        self._position = 0  # 1/4096 source samples since key on, loops included
        self._begin_block(0)
        self._envelope = Envelope(reg1, reg2)
        self._envelope.key_on()
        self.set_step(step)
        self.set_volume(0x3FFF, 0x3FFF)

    @property
    def done(self):
        return self._envelope.state == "off"

    @property
    def position(self):
        """Distance played since key on, in 1/4096 source samples."""
        return self._position

    def set_step(self, v):
        self._step = v & 0xFFFF

    def set_volume(self, left, right):
        self._left = _fixed_volume(left)
        self._right = _fixed_volume(right)

    def set_envelope(self, reg1, reg2):
        self._envelope.set(reg1, reg2)

    def key_off(self):
        self._envelope.key_off()

    def render(self, n, bend=None):
        """Play n samples; return (stereo, mono) as int32 arrays."""
        if bend is not None:
            bend = np.asarray(bend).tolist()
            if len(bend) != n:
                raise ValueError(f"bend has {len(bend)} values for {n} samples")
        mono = np.zeros(n, np.int32)
        values = []
        envelope = self._envelope
        step = min(self._step, _STEP_MAX)
        for i in range(n):
            if envelope.state == "off":
                break
            at = (self._position >> 12) - self._start
            a, b, c, d = self._window[at:at + 4]
            values.append(
                interpolate(a, b, c, d, self._position >> 4 & 255) * envelope.level >> 15)
            envelope.step()
            self._advance(step if bend is None else self._bent_step(bend[i]))
        self.ran = len(values)
        mono[:self.ran] = values
        wide = mono.astype(np.int64)
        stereo = np.stack((wide * self._left >> 14, wide * self._right >> 14), axis=1)
        return stereo.astype(np.int32), mono

    def _bent_step(self, other):
        # "SPU ADPCM Pitch", Pitch Counter, with pitch modulation enabled.
        step = (self._step ^ 0x8000) - 0x8000
        step = (step * (other + 0x8000) >> 15) & 0xFFFF
        return _STEP_MAX if step > 0x3FFF else step

    def _advance(self, step):
        self._position += step
        while (self._position >> 12) - self._start >= _BLOCK_SAMPLES:
            self._start += _BLOCK_SAMPLES
            following = self._block + 1
            if self._flags & _LOOP_END:
                following = self._repeat if self._flags & _LOOP_REPEAT else self._count
            if following >= self._count:
                self._envelope._silence()
                return
            self._begin_block(following)

    def _begin_block(self, number):
        at = number * _BLOCK_BYTES
        block = self._data[at:at + _BLOCK_BYTES]
        samples, self._last, self._before = decode_block(block, self._last, self._before)
        self._window = self._window[-3:] + samples
        self._block = number
        self._flags = block[1]
        if self._flags & _LOOP_START:
            self._repeat = number


def mix(voices, bent, to_left, to_right, n):
    """Sum of all voices as an int64 array (n, 2), not limited."""
    if not len(voices) == len(bent) == len(to_left) == len(to_right):
        raise ValueError("voices, bent, to_left and to_right differ in length")
    total = np.zeros((n, 2), np.int64)
    silence = np.zeros(n, np.int32)
    previous = None
    for voice, is_bent, left, right in zip(voices, bent, to_left, to_right):
        if voice is None:
            previous = silence
            continue
        # "SPU ADPCM Pitch": voice x is modulated by voice x-1, voice 0 never.
        stereo, previous = voice.render(n, previous if is_bent else None)
        if left:
            total[:, 0] += stereo[:, 0]
        if right:
            total[:, 1] += stereo[:, 1]
    return total
