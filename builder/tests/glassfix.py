"""A made-up KH2 room file (no KH2 data): a flat square floor of 2 x 2 pictures, a wall under it, a sky of two layers. For test_arena.py."""
import os
import struct

import numpy as np

R = 100.0             # cm: the floor is a square of 2 x R, cut so that nothing of it lies outside
SIZE = 128            # the pictures' side in the file (8 bit: at least one page row)


def _pad(b, n=16):
    return b + bytes(-len(b) % n)


def packet(corners, points, colours, cut=()):
    """one VIF chain: corners [(u, v, point, flag)], points [(x, y, z)], colours [(r, g, b, a)]"""
    n, nv = len(corners), len(points)
    head = struct.pack("<16i", 0, 0, 0, 0, n, 4, 0, 0, n, 4 + n, 0, 0, nv, 4 + 2 * n, 0, 0)
    vif = struct.pack("<I", 0x6C000000 | 4 << 16 | 0) + head
    vif += struct.pack("<I", 0x65000000 | n << 16 | 4) + b"".join(struct.pack("<2h", int(u * 4096), int(v * 4096)) for u, v, _, _ in corners)
    for k, mask in ((2, 0xCFCFCFCF), (3, 0x3F3F3F3F)):   # KH2 sends the point's number and the flag as single columns behind a mask
        col = bytes(c[k] for c in corners)
        vif += struct.pack("<II", 0x20000000, mask) + struct.pack("<I", 0x72000000 | 0x4000 | n << 16 | 4) + _pad(col, 4)
    vif += struct.pack("<I", 0x6E000000 | 0x4000 | n << 16 | 4 + n) + b"".join(bytes(c) for c in colours)
    vif += struct.pack("<II", 0x20000000, 0x3F3F3F3F & 0)
    vif += struct.pack("<I", 0x68000000 | nv << 16 | 4 + 2 * n) + b"".join(struct.pack("<3f", *p) for p in points)
    vif += struct.pack("<I", 0x14000000)
    body = _pad(vif[8:]) if len(vif) > 8 else b""
    return struct.pack("<II", 0x60000000 | len(body) // 16, 0) + vif[:8].ljust(8, b"\0") + body


def quad(x0, z0, x1, z1, y=0.0, colour=(128, 128, 128, 128), wall=False):
    pts = [(x0, y, z0), (x1, y, z0), (x0, y, z1), (x1, y, z1)]
    if wall:
        pts = [(x0, 0.0, z0), (x1, 0.0, z1), (x0, -50.0, z0), (x1, -50.0, z1)]
    return packet([(0, 0, 0, 0x10), (1, 0, 1, 0x10), (0, 1, 2, 0x20), (1, 1, 3, 0x30)], pts, [colour] * 4)


def model(rows):
    """[(picture, flags, packet)] -> a background model"""
    at, table, data = 0xB0 - 0x90 + 16 * len(rows), b"", b""
    for tex, flags, p in rows:
        table += struct.pack("<4I", at + len(data), tex, 16, flags | 2 << 16)
        data += p
    return bytes(0x90) + struct.pack("<5I2H2I", 2, 0, 0, 0, len(rows), 0, 0, 0, 0) + table + data


def tim(images, scrolls=(), clamps=None, junk=b"", frames=(), sent=None, own=None, films=None, loud=()):
    """[(128, 128, 3 or 4) uint8 with at most 256 colours] -> a texture part, 8 bit. clamps: {picture: its CLAMP_1 register}; junk: more bytes at the end;
    frames: the pictures that have frames, one after the other; sent: {picture: how many of its SIZE rows}; own: {pictuEXE | 0x14}: sent
    in its own format, not as 32 bit, so its rows lie plainly one after the other (0x14: 16 colours at most, two pixels a byte, the low half first)
    films: {picture: (x, y, [its frames, each as large as the others, in colours of that picture], [the script: (what, least, most, frame or how far to jump)])}"""
    # loud: the pictures whose alpha is given as the file has it, 128 = once, up to 255
    from hud import disc
    n = len(images)
    order = np.asarray(disc._swizzle8(SIZE, SIZE))
    csm = [i & 0xE7 | (i & 8) << 1 | (i & 16) >> 1 for i in range(256)]
    block = (0, 1, 4, 5, 16, 17, 20, 21, 2, 3, 6, 7, 18, 19, 22, 23, 8, 9, 12, 13, 24, 25, 28, 29, 10, 11, 14, 15, 26, 27, 30, 31)
    high = (n + 7) // 8 * 32
    own, starts = own or {}, []
    clut, bodies, base, inks = np.zeros((high, 64, 4), np.uint8), b"", 0x2C00, []
    for k, im in enumerate(images):
        cols, px = np.unique(im.reshape(-1, im.shape[2]), axis=0, return_inverse=True)
        inks.append({tuple(c): i for i, c in enumerate(cols.tolist())})
        pal = np.zeros((256, 4), np.uint8)
        pal[:, 3] = 128
        pal[:len(cols), :3] = cols[:, :3]
        if im.shape[2] == 4:
            pal[:len(cols), 3] = cols[:, 3] if k in loud else (cols[:, 3].astype(int) * 128 + 127) // 255
        grid = np.zeros((256, 4), np.uint8)
        grid[csm] = pal
        grid = grid.reshape(16, 16, 4)
        for j in range(4):
            page, b = divmod(4 * k + j, 32)
            i = block.index(b)
            y, x = page * 32 + i // 8 * 8, i % 8 * 8
            clut[y:y + 8, x:x + 8] = grid[j // 2 * 8:j // 2 * 8 + 8, j % 2 * 8:j % 2 * 8 + 8]
        raw, px = np.zeros(SIZE * SIZE, np.uint8), px.reshape(-1).astype(np.uint8)
        if k not in own:
            raw[order] = px
        elif own[k] == 0x14:
            assert len(cols) <= 16
            raw = px[0::2] | px[1::2] << 4
        else:
            raw = px
        starts.append(len(bodies))
        bodies += raw.tobytes()
    o_index = 0x24
    o_send = (o_index + n + 15) // 16 * 16
    o_reg = o_send + 0x90 * (n + 1)
    o_pix = o_reg + 0xA0 * n
    o_col = o_pix + len(bodies)

    def send(dbp, w, h, data, kind=0):
        b = struct.pack("<4Q", 0x1000000000000006, 0x5000000613000000, 0x1000000000000004, 0x0E)
        for a, v in ((0x50, dbp << 32 | kind << 56), (0x51, 0), (0x52, w | h << 32), (0x53, 0)):
            b += struct.pack("<2Q", v, a)
        b += struct.pack("<2Q", 0, 0)
        return (b + struct.pack("<II", 0x30000000, data)).ljust(0x90, b"\0")

    def reg(k):
        side = SIZE.bit_length() - 1
        return (struct.pack("<2Q", 0, 0) * 2 + struct.pack("<2Q", (0x14 if own.get(k) == 0x14 else 0x13) << 20 | side << 26 | side << 30 | (base + 4 * k) << 37, 6)
                + (struct.pack("<2Q", clamps[k], 8) if clamps and k in clamps else b"")).ljust(0xA0, b"\0")

    out = struct.pack("<9I", 0, clut.size // 4, n, n, o_index, o_send, o_reg, o_pix, o_col) + bytes(range(n))
    out = out.ljust(o_send, b"\0") + send(base, 64, high, o_col)
    out += b"".join(send(0x2000, SIZE // (1 if k in own else 2), (sent or {}).get(k, SIZE) // (1 if k in own else 2), o_pix + starts[k], own.get(k, 0)) for k in range(n))
    out += b"".join(reg(k) for k in range(n)) + bodies + clut.tobytes()[:-64]   # KH2's last page is short too
    if scrolls:
        out += b"_DMY\0\0\0\0" + b"".join(struct.pack("<4sIIff", b"UVSC", 12, i, u * 2 ** 28, v * 2 ** 28) for i, (u, v) in enumerate(scrolls))
    for k in frames:
        out += b"_DMY\0\0\0\0" + b"TEXA" + struct.pack("<I12H4I", 104, n, k, 0, 8, 0, 255, 1, 1, 0, 0, 8, 8, 40, 0, 0, 0).ljust(104, b"\0")
    for k, (x, y, pictures, script) in (films or {}).items():
        (h, w), four = pictures[0].shape[:2], own.get(k) == 0x14
        px = np.array([inks[k][tuple(c)] for a in pictures for c in a.reshape(-1, a.shape[2]).tolist()], np.uint8)
        px = (px[0::2] | px[1::2] << 4 if four else px).tobytes()
        rows = b"".join(struct.pack("<h3H", what | (v << 4 if what == 2 else 0), a, b, 0 if what == 2 else v) for what, a, b, v in script)
        slots, at = bytes(16), 40 + 16 + 4
        head = struct.pack("<12H4I", n, k, 0, 4 if four else 8, 0, 7, 1, len(pictures), x, y, w, h, 40, 56, at + len(rows), 0) + slots + struct.pack("<I", at)
        out += b"_DMY\0\0\0\0" + b"TEXA" + struct.pack("<I", len(head + rows + px)) + head + rows + px
    return out + b"_KN5" + junk


def bar(rows):
    at, table, data = 16 + 16 * len(rows), b"", b""
    for t, name, b in rows:
        table += struct.pack("<HH4sII", t, 0, name, at + len(data), len(b))
        data += _pad(b)
    return b"BAR\x01" + struct.pack("<3I", len(rows), 0, 0) + table + data


COLOURS = [(150, 20, 20), (20, 150, 20), (20, 20, 150), (150, 150, 20)]   # x-z-, x+z-, x-z+, x+z+


def images():
    """the wall's picture, the four of the floor, each with a white mark in its corner u = v = 0"""
    out = [np.full((SIZE, SIZE, 3), 40, np.uint8)]
    for c in COLOURS:
        a = np.zeros((SIZE, SIZE, 3), np.uint8)
        a[:] = c
        a[:16, :16] = 180
        out.append(a)
    return out


def room(floor_y=0.0, extra=()):
    rows = [(0, 0x4001, quad(-R, -R, R, -R, wall=True))]
    for k, (x, z) in enumerate(((-R, -R), (0, -R), (-R, 0), (0, 0))):
        rows.append((k + 1, 0x4000, quad(x, z, x + R, z + R, floor_y)))
    sky = [(0, 0x4001, quad(-900, -900, 900, 900, 400.0, (64, 64, 64, 128))),
           (1, 0xC100 | 1 << 1 | 1, quad(-900, -900, 900, 900, 300.0, (128, 128, 128, 64))),
           (1, 0xC100 | 0x40 | 2 << 1 | 1, quad(-900, -900, 900, 900, 200.0, (84, 84, 84, 32)))]
    grey = [np.full((SIZE, SIZE, 3), v, np.uint8) for v in (30, 90)]
    return bar([(4, b"MAP", model(rows + list(extra))), (7, b"MAP", tim(images())), (4, b"SK0", model(sky)),
                (7, b"SK0", tim(grey, [(0.001, 0.0), (0.0005, 0.0005)]))])


def extract(root, hd=None, data=None):
    """<root>/kh2_fifth/original/map/eh21.map, and with hd {number: (h, w, 3)} the PC's own pictures; returns root"""
    from PIL import Image
    p = os.path.join(root, "kh2_fifth", "original", "map", "eh21.map")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(room() if data is None else data)
    d = os.path.join(root, "kh2_fifth", "remastered", "map", "eh21.map")
    for k, a in (hd or {}).items():
        os.makedirs(d, exist_ok=True)
        Image.fromarray(np.dstack([a, np.full(a.shape[:2], 255, np.uint8)])).save(os.path.join(d, "-%d.dds" % k))
    return root


def hd_images(side=256):
    """the same pictures, larger and with another brightness: tells which source was used"""
    return {k: np.repeat(np.repeat(np.minimum(a.astype(int) + 50, 255).astype(np.uint8), side // SIZE, 0), side // SIZE, 1)
            for k, a in enumerate(images() + [np.full((SIZE, SIZE, 3), v, np.uint8) for v in (30, 90)])}
