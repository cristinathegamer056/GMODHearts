"""The HUD bake's pictures when KH2 comes from the PS2 disc (the PC release's HD pages do not exist there).

The disc keeps every picture next to its sequence, in the same files the PC reads its sequences from. The layout numbers of a
disc build come from the disc's own files too, so its smaller pages and its cell coordinates always belong together.

  picture(b)               an IMGD -> RGBA Image at its own size (8- and 4-bit palette pages, KH2's swizzle; 32-bit pages)
  font_sheet(bar, widths)  the sys font -> (Image, widths): KH2's international cells (pieces.FONT: the codes core/kh2text.lua
                           uses), x SCALE. The disc is Japanese: capitals, digits and signs are its own glyphs; it has no small
                           letters, so those cells are its capitals at the height of KH2's small letters (10 of 14 rows).
                           A cell the disc has no glyph for gets width None: the game side draws that character its usual other way
  icon_sheet(bar, font)    the icon page -> Image in the PC sheet's cells (pieces.ICON), x SCALE: the disc's PlayStation buttons;
                           Xbox buttons, the stick and key caps do not exist on a PS2 disc and are plain drawings of ours
"""
import struct

from PIL import Image, ImageChops, ImageDraw, ImageFilter

from hud import kh2hud, pieces

SCALE = 2             # font / icon sheets: as the PC's, so the smaller letters and key caps keep their pixels
PSM_32, PSM_8, PSM_4 = 0x00, 0x13, 0x14
SWIZZLED = 4          # IMGD +0x3C
PER_ROW = 28
GLYPH = 18            # DATA fontimage.bar 'sys' on the disc: 18 x 18 cells, 28 rows in each of the two 2-bit planes
PLANE_ROWS = 28
SYS_W = 512
BASE_Y = 4            # DATA: the same digit sits 4 rows lower in the PC's 18 x 24 cell (both files read)
INK = (0, 85, 170, 255)   # GUESS: the 4 steps of the 2-bit font, evenly spaced (PC HD letters: median 0, 81, 255, 255)
GREY = 128            # DATA the PC font sheet's colour is 50% grey; KH2 text colours count from there
CAP_ROWS, SMALL_ROWS = 14, 10     # DATA PC font cells: capitals rows 7 .. 20, x-height rows 11 .. 20
BASELINE = 20
INDENT = (0x73, 18)   # DATA PC fontinfo: an empty cell 18 wide, before "Equip" / "Don't Equip"

# font code (KH2 international) -> cell of the disc's sys font, read off its sheet
CELLS = {c: c - 32 for c in list(range(0x21, 0x4c)) + [0x4f, 0x50, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x5a, 0x5b, 0x62, 0x63,
                                                       0x64, 0x65, 0x66]}
CELLS.update({0x90 + i: 1 + i for i in range(10)})                        # the second row of digits
CELLS.update({0xeb: 55, 0xec: 55, 0xee: 55, 0xe9: 64, 0xea: 65, 0xed: 64, 0xf9: 73, 0xfa: 74, 0xfd: 49, 0xef: 98, 0xf0: 99,
              0x86: 42 * PER_ROW + 18})
SMALL = {0x9a + i: 0x2e - 32 + i for i in range(26)}


def _swizzle8(w, h):
    """where pixel (x, y) of an 8-bit page lies in KH2's upload order (PSMT8 written as PSMCT32, PUBLIC PS2 GS layout)"""
    out = []
    for y in range(h):
        swap = (((y + 2) >> 2) & 1) * 4
        row = (y & ~15) * w + ((((y & ~3) >> 1) + (y & 1)) & 7) * w * 2 + ((y >> 1) & 1)
        out += [row + (x & ~15) * 2 + ((x + swap) & 7) * 4 + ((x >> 2) & 2) for x in range(w)]
    return out


# PUBLIC PS2 GS layout: the blocks of a page (rows of PSMT4's 4 x 8, of PSMCT32's 8 x 4), and a block's nibbles / words
_BLOCK4 = (0, 2, 8, 10, 1, 3, 9, 11, 4, 6, 12, 14, 5, 7, 13, 15)
_BLOCK32 = (0, 1, 4, 5, 16, 17, 20, 21, 2, 3, 6, 7, 18, 19, 22, 23)
_COLUMN4 = ((0, 8, 32, 40, 64, 72, 96, 104), (16, 24, 48, 56, 80, 88, 112, 120), (65, 73, 97, 105, 1, 9, 33, 41),
            (81, 89, 113, 121, 17, 25, 49, 57), (192, 200, 224, 232, 128, 136, 160, 168), (208, 216, 240, 248, 144, 152, 176, 184),
            (129, 137, 161, 169, 193, 201, 225, 233), (145, 153, 177, 185, 209, 217, 241, 249))
_WORD32 = (0, 1, 4, 5, 8, 9, 12, 13, 2, 3, 6, 7, 10, 11, 14, 15)


def _swizzle4(w, h):
    """where pixel (x, y) of a 4-bit page lies in KH2's upload order, counted in nibbles (PSMT4 written as PSMCT32: a page is
    128 x 128 of the one and 64 x 32 of the other)"""
    at = [0] * 2048                          # word of a GS page -> its place (x, y) in the 64 x 32 page that was sent
    for y in range(32):
        for x in range(64):
            block = _BLOCK32[(y // 8 & 1) * 8 + x // 8] + (y // 16) * 8
            at[block * 64 + _WORD32[(y & 1) * 8 + (x & 7)] + (y % 8 // 2) * 16] = (x, y)
    out = []
    for y in range(h):
        for x in range(w):
            px, py = x % 128, y % 128
            block = _BLOCK4[(py // 16 & 3) * 4 + px // 32] + (py // 64) * 16
            n = block * 512 + _COLUMN4[py % 8][px % 8] + px % 32 // 8 * 2 + (py // 8 & 1) * 256
            wx, wy = at[n // 8]
            out.append(((y // 128 * 32 + wy) * (w // 2) + x // 128 * 64 + wx) * 8 + n % 8)
    return out


_ORDER = {}


def _edges(im):
    """the invisible pixels next to a visible one take the colour of their visible neighbours (changed in place, alpha kept):
    the disc leaves them grey, and the game's smoothing would mix that grey into every outline"""
    alpha = im.getchannel("A")
    near = alpha.filter(ImageFilter.MaxFilter(3)).tobytes()
    a, px, (w, h) = alpha.tobytes(), im.load(), im.size
    new = []
    for i, n in enumerate(near):
        if n and not a[i]:
            x, y = i % w, i // w
            by = [px[u, v] for v in range(max(y - 1, 0), min(y + 2, h)) for u in range(max(x - 1, 0), min(x + 2, w)) if a[v * w + u]]
            s = sum(q[3] for q in by)
            new.append((x, y, tuple(sum(q[c] * q[3] for q in by) // s for c in range(3)) + (0,)))
    for x, y, c in new:
        px[x, y] = c
    return im


def _rgba(index, w, h, pal):
    """palette indices + 256 PS2 colours (CSM1 order, alpha 0x80 = full) -> Image"""
    at = [(i & 0xe7) | ((i & 8) << 1) | ((i & 16) >> 1) for i in range(256)]
    tabs = [bytes(pal[4 * at[i] + c] for i in range(256)) for c in range(3)]
    tabs.append(bytes(min(255, (pal[4 * at[i] + 3] * 255 + 64) // 128) for i in range(256)))
    return _edges(Image.merge("RGBA", [Image.frombytes("L", (w, h), index.translate(t)) for t in tabs]))


def picture(b):
    w, h = kh2hud.imgd_size(b)
    data, size, pal, pal_size = struct.unpack_from("<4I", b, 8)
    psm, flags = struct.unpack_from("<H", b, 0x26)[0], struct.unpack_from("<I", b, 0x3c)[0]
    n = w * h * 4 if psm == PSM_32 else (w * h + 1) // 2 if psm == PSM_4 else w * h
    if psm not in (PSM_32, PSM_8, PSM_4) or size < n or len(b) < data + n:
        raise ValueError(f"IMGD {w} x {h} format {psm:#x} is not a page this bake reads")
    px = b[data:data + n]
    if psm == PSM_32:
        return _edges(Image.frombytes("RGBA", (w, h), px))
    if psm == PSM_4:
        if pal_size < 64 or len(b) < pal + 64:
            raise ValueError("IMGD without its 16 colours")
        px = bytes(v for c in px for v in (c & 15, c >> 4))[:w * h]
        if flags & SWIZZLED:
            if w % 128 or h % 128:
                raise ValueError(f"swizzled 4-bit IMGD {w} x {h}")
            if (w, h, 4) not in _ORDER:
                _ORDER[w, h, 4] = _swizzle4(w, h)
            px = bytes(map(px.__getitem__, _ORDER[w, h, 4]))
        tabs = [bytes(b[pal + 4 * (i & 15) + c] for i in range(256)) for c in range(3)]
        tabs.append(bytes(min(255, (b[pal + 4 * (i & 15) + 3] * 255 + 64) // 128) for i in range(256)))
        return _edges(Image.merge("RGBA", [Image.frombytes("L", (w, h), px.translate(t)) for t in tabs]))
    if pal_size < 1024 or len(b) < pal + 1024:
        raise ValueError("IMGD without its 256 colours")
    if flags & SWIZZLED:
        if w % 16 or h % 16:
            raise ValueError(f"swizzled IMGD {w} x {h}")
        if (w, h) not in _ORDER:
            _ORDER[w, h] = _swizzle8(w, h)
        px = bytes(map(px.__getitem__, _ORDER[w, h]))
    return _rgba(px, w, h, b[pal:pal + 1024])


# ---------------------------------------------------------------- the sys font
def _glyph(sys_font, cell):
    """the disc's 18 x 18 glyph as an alpha mask"""
    row, col = divmod(cell, PER_ROW)
    plane, row = divmod(row, PLANE_ROWS)
    out = bytearray()
    for y in range(GLYPH):
        for x in range(GLYPH):
            p = (row * GLYPH + y) * SYS_W + col * GLYPH + x
            v = (sys_font[p >> 1] >> (4 * (p & 1))) & 15
            out.append(INK[(v >> (2 * plane)) & 3])
    return Image.frombytes("L", (GLYPH, GLYPH), bytes(out))


def _grey(mask):
    return Image.merge("RGBA", [Image.new("L", mask.size, GREY)] * 3 + [mask])


def font_sheet(fontimage, disc_widths):
    sys_font = kh2hud.bar_entry(fontimage, "sys")
    if len(sys_font) < SYS_W * SYS_W // 2:
        raise ValueError(f"sys font of {len(sys_font)} bytes is not the Japanese disc's")
    (cw, ch), cols, first = pieces.FONT["cell"], pieces.FONT["cols"], pieces.FONT["first"]
    codes = sorted(set(CELLS) | set(SMALL))
    rows = (codes[-1] - first) // cols + 1
    s = SCALE
    sheet = Image.new("L", (cols * cw * s, rows * ch * s), 0)
    widths = [None] * (codes[-1] - first + 1)

    def place(code, im, x, y, adv):
        r, c = divmod(code - first, cols)
        sheet.paste(im, (c * cw * s + x, r * ch * s + y))
        widths[code - first] = adv

    for code, cell in CELLS.items():
        g = _glyph(sys_font, cell).resize((GLYPH * s, GLYPH * s), Image.Resampling.BICUBIC)
        place(code, g, 0, BASE_Y * s, disc_widths[cell])
    for code, cell in SMALL.items():
        g = _glyph(sys_font, cell)
        box = g.getbbox()
        if not box:
            continue
        w = max(1, round((box[2] - box[0]) * SMALL_ROWS / CAP_ROWS))
        h = max(1, round((box[3] - box[1]) * SMALL_ROWS / CAP_ROWS))
        im = g.crop(box).resize((w * s, h * s), Image.Resampling.BICUBIC)
        place(code, im, s, (BASELINE + 1 - h) * s, w + 2)        # DATA PC small letters: 1 px before, advance = ink + 2
    widths[INDENT[0] - first] = INDENT[1]
    widths[0] = disc_widths[0]       # code 32: no picture (both fonts have a plain block there); the readers want a first width
    return _grey(sheet), widths


# ---------------------------------------------------------------- the icons
ICON_PAGE = (256, 160)       # DATA fontimage.bar 'icon': 8-bit, then 256 colours; 10 cells of 24 a row
ICON_COLS = 10
DISC_ICONS = {67: 34, 68: 35, 69: 36, 70: 37, 71: 30, 72: 31, 73: 32, 74: 33}   # PC cell -> disc cell: the buttons, R1 R2 L1 L2
# ours (a PS2 disc has none of these): PC cell -> (shape, text, colour)
PAD = (205, 205, 205)
OURS = {34: ("round", "Y", (245, 205, 60)), 35: ("round", "A", (90, 205, 90)), 36: ("round", "X", (90, 150, 245)),
        37: ("round", "B", (240, 80, 70)), 30: ("key", "RB", PAD), 31: ("key", "RT", PAD), 32: ("key", "LB", PAD),
        33: ("key", "LT", PAD), 78: ("round", "L", PAD), 137: ("key", "SHIFT", PAD), 145: ("key", "SPACE", PAD)}
OURS.update({111 + i: ("key", chr(65 + i), PAD) for i in range(26)})


def _word(font, text, box):
    """capitals of the font sheet as one mask that fits box (w, h)"""
    (cw, ch), cols, first = pieces.FONT["cell"], pieces.FONT["cols"], pieces.FONT["first"]
    letters = []
    for t in text:
        r, c = divmod(0x2e + ord(t) - 65 - first, cols)
        g = font.getchannel("A").crop((c * cw * SCALE, r * ch * SCALE, (c + 1) * cw * SCALE, (r + 1) * ch * SCALE))
        letters.append(g.crop(g.getbbox() or (0, 0, 1, 1)))
    gap = 2 * SCALE
    out = Image.new("L", (sum(g.width for g in letters) + gap * (len(letters) - 1), max(g.height for g in letters)), 0)
    x = 0
    for g in letters:
        out.paste(g, (x, 0))
        x += g.width + gap
    k = min(box[0] / out.width, box[1] / out.height)
    return out.resize((max(1, round(out.width * k)), max(1, round(out.height * k))), Image.Resampling.LANCZOS)


def _ours(shape, text, colour, font, size):
    im = Image.new("RGBA", (size * 4, size * 4), (0, 0, 0, 0))
    d, m = ImageDraw.Draw(im), size * 4
    if shape == "round":
        d.ellipse((m * .06, m * .06, m * .94, m * .94), fill=(38, 38, 42, 255), outline=(92, 92, 98, 255), width=m // 24)
    else:
        d.rounded_rectangle((m * .04, m * .1, m * .96, m * .9), m // 10, fill=(52, 52, 56, 255), outline=(98, 98, 104, 255), width=m // 24)
    im = im.resize((size, size), Image.Resampling.LANCZOS)
    w = _word(font, text, (size * .5 if len(text) == 1 else size * .74, size * .5))
    mask = Image.new("L", im.size, 0)
    mask.paste(w, ((size - w.width) // 2, (size - w.height) // 2))
    ink = Image.new("RGBA", im.size, colour + (255,))
    ink.putalpha(ImageChops.multiply(mask, Image.new("L", im.size, 255)))
    im.alpha_composite(ink)
    return im


def icon_sheet(fontimage, font):
    b = kh2hud.bar_entry(fontimage, "icon")
    w, h = ICON_PAGE
    if len(b) < w * h + 1024:
        raise ValueError(f"icon page of {len(b)} bytes")
    page = _rgba(b[:w * h], w, h, b[w * h:w * h + 1024])
    (cw, ch), cols, s = pieces.ICON["cell"], pieces.ICON["cols"], SCALE
    out = Image.new("RGBA", (cols * cw * s, (max(max(DISC_ICONS), max(OURS)) // cols + 1) * ch * s), (0, 0, 0, 0))

    def place(cell, im):
        r, c = divmod(cell, cols)
        out.paste(im, (c * cw * s, r * ch * s))

    for cell, disc in DISC_ICONS.items():
        r, c = divmod(disc, ICON_COLS)
        place(cell, page.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)).resize((cw * s, ch * s), Image.Resampling.BICUBIC))
    for cell, (shape, text, colour) in OURS.items():
        place(cell, _ours(shape, text, colour, font, cw * s))
    return out


# The disc lays the start menu's page out for a 4:3 screen; the PC files hold the same groups with every part that runs off the
# side moved 85 units further out (measured group by group: disc camp.2ld against the PC's) and nothing else moved. The mod draws
# the page the PC's way, so the disc's parts get the PC's ends. {sprite group: {x on the disc: x on the PC}}
WIDE_X = {5: {-16: -101, 527: 612, 790: 875, 830: 915, 870: 955, 910: 995, 950: 1035, 990: 1075, 1030: 1115, 1070: 1155},
          6: {-15: -100, -16: -101, 253: 168}, 7: {525: 610}, 8: {-94: -179}, 9: {539: 624}, 10: {-6: -91},
          36: {7: 0}, 53: {-20: 0, -22: -2}}
WIDE_SHIFT = {14: -85, 20: 85}      # sprite groups whose animations move as a whole (the side stripes, the Mickey head)
WIDE_FLAT = {52: (5, 6), 53: (5, 6)}        # the title bar's middle: one column of the sheet, as on the PC (the disc's ramp is off its screen)
# parts only the PC has: the tab line's right end, and the title bar's round left end (here the right end's sprites, mirrored)
WIDE_ADD = {36: [[0, 2, 75, 4, 4]], 53: [[0, -13, -17, 12, 55], [-2, -15, -19, 10, 54]]}


def widen(seq):
    """the disc's start menu sequence (hudbake._seq_json, changed in place) as wide as the PC's. False, and nothing changed, when
    it is not the sequence that was measured (another disc): the page then keeps its 4:3 sides"""
    parts, groups = seq["parts"], seq["sgroups"]
    if len(groups) <= max(WIDE_X) or len(seq["sprites"]) <= max(WIDE_FLAT):
        return False
    for g, xs in WIDE_X.items():
        first, n = groups[g][:2]
        if not set(xs) <= {p[k] for p in parts[first:first + n] for k in (0, 2)}:
            return False
    for g, xs in WIDE_X.items():
        first, n = groups[g][:2]
        new = [[xs.get(p[0], p[0]), p[1], xs.get(p[2], p[2]), *p[3:]] for p in parts[first:first + n]]
        new = [list(p) for p in WIDE_ADD.get(g, ())] + new     # first = underneath: the bar's shadow end stays under the bar
        groups[g] = [len(parts), len(new), *groups[g][2:]]
        parts += new
    for s, (left, right) in WIDE_FLAT.items():
        seq["sprites"][s][0], seq["sprites"][s][2] = left, right
    for a in seq["anims"]:
        if a[1] in WIDE_SHIFT:
            a[4] += WIDE_SHIFT[a[1]]
            a[5] += WIDE_SHIFT[a[1]]
    return True


BLEED = 24      # of 255: how much a pixel behind a side may differ from the one before it, unseen (ours)


def _bleeds(im, s, i):
    """does side i (0 left, 1 top, 2 right, 3 bottom, as the sprite counts them) of sprite s show its neighbour when it is read to the edge?"""
    ax = i % 2
    here, there = s[i], s[(i + 2) % 4]
    out, into = (here - 1, here) if here < there else (here, here - 1)
    lo, hi = sorted((s[1 - ax], s[3 - ax]))
    size, px = im.size, im.load()
    if not 0 <= out < size[ax] or not 0 <= into < size[ax]:
        return False

    def seen(x, y):
        r, g, b, a = px[x, y]
        return r * a // 255, g * a // 255, b * a // 255, a
    for k in range(max(int(lo), 0), min(max(int(hi), int(lo) + 1), size[1 - ax])):
        p, q = ((into, k), (out, k)) if ax == 0 else ((k, into), (k, out))
        if max(abs(a - b) for a, b in zip(seen(*p), seen(*q))) > BLEED:
            return True
    return False


GREEN_BAR = [-100, 41, 0, 28]   # DATA es0field 'gaug' sg 94 of the disc


def seat_bar(seq, sg=94):
    """the HP gauge's green bar one unit down (changed in place; True = done). It is drawn upside down (its first corner is the lower one), and a PS2
    reads such a sprite a line further on (the GS reads the picture at a pixel's upper left corner), so there it lies exactly between the black
    lines of its bar (27 .. 44: gray 30 .. 41). Drawn by its numbers it covers the upper line and leaves a dark strip below, which ends in a
    step where the ring begins (decided, 2026-12-22)"""
    groups, parts = seq["sgroups"], seq["parts"]
    if not 0 <= sg < len(groups):
        return False
    p = parts[groups[sg][0]]
    if list(p[:4]) != GREEN_BAR:
        return False
    p[1], p[3] = p[1] + 1, p[3] + 1
    return True


def inset(seq, im=None):
    """every sprite of a disc sequence read half a pixel inside its edges (changed in place): the game smooths between pixels, and
    on a sheet this small the neighbour sprite would show as a thin line. The PC's sheets are 2-4 times larger and need none.
    A sprite that is one line of the sheet (left = right or top = bottom) keeps that line.
    im = the sheet: only the sides where something else would show (the HP gauge: a piece read half a pixel inside is drawn a little too large,
    each by its own size, so its lines missed those of the next piece)"""
    for s in seq["sprites"]:
        was = list(s[:4])
        for a, b in ((0, 2), (1, 3)):
            if s[a] != s[b]:
                d = 0.5 if s[b] > s[a] else -0.5
                if im is None or _bleeds(im, was, a):
                    s[a] += d
                if im is None or _bleeds(im, was, b):
                    s[b] -= d
