"""Textures: the bake's BGRA8 images -> TGA (for plainvtf.py) and VertexLitGeneric VMTs."""
import struct


def bgra_to_rgba(px):
    b = bytearray(px)
    b[0::4], b[2::4] = px[2::4], px[0::4]
    return bytes(b)


def tga(w, h, bgra):
    """uncompressed 32-bit TGA, top-left origin (TGA stores BGRA, so the bake's bytes go in as they are)"""
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x28)
    return head + bytes(bgra)


def vmt(basetexture, alpha=False, shines=False, lit=False):
    """alpha = cut out where its alpha says so; shines = its alpha is how much of a point lights by itself (never both); lit = twice as light as its picture (D-BOSS-477)"""
    lines = ['"VertexLitGeneric"', "{", f'\t"$basetexture" "{basetexture}"']
    if alpha:
        lines += ['\t"$alphatest" "1"', '\t"$alphatestreference" "0.5"', '\t"$nocull" "1"']
    elif shines:
        lines.append('\t"$selfillum" "1"')
    if lit:
        lines.append('\t"$color2" "[2 2 2]"')
    lines.append("}")
    return "\n".join(lines) + "\n"


def vmt_costume(basetexture, way, envmap=None, mask=None):
    """a world costume's material (costumes.py). way: "solid" | "cut" (hard edges) | "soft" (the second layer over "cut": both our choice for the fur) |
    "glow" (envmap = the glow's cubes, seen through mask; none = all of it: costumeglow.py)"""
    if way in ("solid", "cut"):
        return vmt(basetexture, way == "cut")
    lines = ['"VertexLitGeneric"', "{", f'\t"$basetexture" "{basetexture}"']
    if way == "soft":
        lines += ['\t"$translucent" "1"', '\t"$nocull" "1"']
    elif way == "glow":
        lines += [f'\t"$envmap" "{envmap}"', '\t"$envmaptint" "[1 1 1]"', '\t"$envmapframe" "0"'] + ([f'\t"$envmapmask" "{mask}"'] if mask else [])
    else:
        raise ValueError(f"no way {way!r}")
    return "\n".join(lines + ["}"]) + "\n"


def vtex_txt(clamp_s=False, clamp_t=False, whole=False):
    """the options next to each TGA, in the words of the game's vtex: no mipmap blur tricks, keep 8888 so KH2's palette art stays exact; the effect textures
    (fxdata) add clamps / clampt where KH2's batch clamps that axis; whole = no smaller copies (D-BOSS-664)"""
    return '"nocompress" "1"\n"nolod" "1"\n' + ('"clamps" "1"\n' if clamp_s else '') + ('"clampt" "1"\n' if clamp_t else '') + ('"nomip" "1"\n' if whole else '')
