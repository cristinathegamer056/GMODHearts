"""Dev tool (boss spike): copy the AI script out of a KH2 model file, bytes as they are.

    python -I builder/boss/bdxextract.py <obj.mdlx> <out.bdx>

Reads the player's own extract only. The output goes to a scratch folder, never into the repo.
The AI script is the mdlx's BAR entry of type 3 (PUBLIC: OpenKH Bar entry types, "Bdx"); BAR header "BAR\\x01",
u32 count at +4, 16-byte entries from +0x10: u16 type, u16 duplicate, 4-byte name, u32 offset, u32 size
(same reader as builder/gmod/kbreach.py).
"""
import struct
import sys

BDX_TYPE = 3  # PUBLIC: OpenKH Bar.EntryType.Bdx


def extract(data):
    """the bytes of the single type-3 entry; ValueError if the file is not a BAR or has none / two"""
    if data[:4] != b"BAR\x01":
        raise ValueError("not a BAR file")
    found = None
    for i in range(struct.unpack_from("<I", data, 4)[0]):
        t, _, _, off, size = struct.unpack_from("<HH4sII", data, 16 + 16 * i)
        if t != BDX_TYPE:
            continue
        if found is not None:
            raise ValueError("two AI entries")
        found = data[off:off + size]
    if found is None:
        raise ValueError("no AI entry (type 3)")
    return found


def main(argv):
    if len(argv) != 3:
        print(__doc__.strip().splitlines()[2].strip())
        return 2
    with open(argv[1], "rb") as f:
        data = f.read()
    try:
        bdx = extract(data)
    except ValueError as e:
        print("bdxextract: %s: %s" % (argv[1], e))
        return 1
    with open(argv[2], "wb") as f:
        f.write(bdx)
    print("bdxextract: %s -> %s (%d bytes)" % (argv[1], argv[2], len(bdx)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
