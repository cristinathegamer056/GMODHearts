"""BAR archive reader (layout: PUBLIC, OpenKH docs "BAR"; checked on the user's 00battle.bin / 03system.bin)."""
import struct

MAGIC = b"BAR\x01"


class BarError(ValueError):
    pass


def entries(data):
    """-> list of (type, name, payload bytes) in archive order."""
    if len(data) < 16 or data[:4] != MAGIC:
        raise BarError("not a BAR archive")
    count = struct.unpack_from("<i", data, 4)[0]
    if not 0 <= count <= (len(data) - 16) // 16:
        raise BarError("bad BAR entry count %d" % count)
    out = []
    # the 2x skips the duplicate number: no table here needs it
    for kind, tag, start, length in struct.iter_unpack("<H2x4sII", data[16:16 * (count + 1)]):
        label = tag.rstrip(b"\0").decode("ascii", "replace")
        payload = data[start:start + length]
        if len(payload) != length:
            raise BarError("BAR entry %r needs %d bytes at %d, the archive has only %d" % (label, length, start, len(data)))
        out.append((kind, label, payload))
    return out


def entry(data, name):
    """Payload of the first entry called `name` (None if absent)."""
    for _typ, n, payload in entries(data):
        if n == name:
            return payload
    return None
