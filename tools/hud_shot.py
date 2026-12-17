# The HUD pages as a picture without the game (HUD H4): draws the polygons a glue test wrote (SHOT=<file>, tests/lib/
# abil_stub.lua: one line per polygon: material blend r g b a, then x y u v per corner) from this PC's own HUD sheets.
#   python tools/hud_shot.py <polygon file> <sheets folder (build/kh2/hud/sheets)> <out.png>
# The output holds KH2 art: never in git. Needs Pillow and numpy (the build kit's Python has both).
import sys
import numpy as np
from PIL import Image

W, H = 1920, 1080


def main(src, sheets, out):
    img = lin(np.zeros((H, W, 3), np.float32) + np.array([70, 90, 70], np.float32) / 255)
    tex = {}
    for line in open(src):
        f = line.split()
        if f[0] == "rect":
            r, g, b, a = [float(x) / 255 for x in f[2:6]]
            img[:] = img * (1 - a) + lin(np.array([r, g, b], np.float32)) * a
            continue
        name = f[0].split("/")[-1]
        if name not in tex:
            tex[name] = np.asarray(Image.open("%s/%s.png" % (sheets, name)).convert("RGBA"), np.float32) / 255
        t, blend, col = tex[name], int(f[1]), np.array([float(x) for x in f[2:6]], np.float32) / 255
        v = np.array([float(x) for x in f[6:]]).reshape(-1, 4)
        for i in range(1, len(v) - 1):
            tri(img, t, v[[0, i, i + 1]], blend, col)
    Image.fromarray((gamma(np.clip(img, 0, 1)) * 255).astype(np.uint8)).save(out)


def lin(v):  # GMod blends and adds in linear light (measured live, 2026-12-15)
    return np.where(v <= 0.04045, v / 12.92, ((np.maximum(v, 0) + 0.055) / 1.055) ** 2.4)


def gamma(v):
    return np.where(v <= 0.0031308, v * 12.92, 1.055 * np.maximum(v, 1e-9) ** (1 / 2.4) - 0.055)


def tri(img, t, v, blend, col):
    x0, y0 = np.floor(v[:, :2].min(0)).astype(int)
    x1, y1 = np.ceil(v[:, :2].max(0)).astype(int)
    x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, W), min(y1, H)
    if x1 <= x0 or y1 <= y0:
        return
    m = np.column_stack([v[:, :2], np.ones(3)])
    if abs(np.linalg.det(m)) < 1e-9:
        return
    inv = np.linalg.inv(m)
    gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
    b = np.stack([gx, gy, np.ones_like(gx)], -1) @ inv
    # top-left rule stand-in: the shared edge of two triangles is drawn once
    edge = np.array([1e-7, 2e-7, 3e-7]) * (1 if np.linalg.det(m) > 0 else -1)
    inside = ((b + edge) >= 0).all(-1)
    uv = b @ v[:, 2:]
    th, tw = t.shape[:2]
    px, py = np.clip(uv[..., 0] * tw - 0.5, 0, tw - 1), np.clip(uv[..., 1] * th - 0.5, 0, th - 1)
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    fx, fy = (px - ix)[..., None], (py - iy)[..., None]
    jx, jy = np.minimum(ix + 1, tw - 1), np.minimum(iy + 1, th - 1)
    c = (t[iy, ix] * (1 - fx) + t[iy, jx] * fx) * (1 - fy) + (t[jy, ix] * (1 - fx) + t[jy, jx] * fx) * fy
    c = c * col
    a = (c[..., 3] * inside)[..., None]
    c = lin(c)
    d = img[y0:y1, x0:x1]
    d[:] = d * (1 - a) + c[..., :3] * a if blend == 0 else np.clip(d + c[..., :3] * a, 0, 1) if blend == 1 else np.clip(d - c[..., :3] * a, 0, 1)


main(*sys.argv[1:4])
