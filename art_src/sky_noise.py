"""Bakes the seamless cloud noise used by shaders/sky.gdshader (R: cumulus, G: billow detail, B: soft fbm).
Run: python3 art_src/sky_noise.py"""
import os
import numpy as np
from PIL import Image

S = 1024
rng = np.random.default_rng(7)
u, v = np.meshgrid(np.arange(S) / S, np.arange(S) / S)


def perlin(cells):
    ang = rng.random((cells, cells)) * 2 * np.pi
    gx, gy = np.cos(ang), np.sin(ang)
    x, y = u * cells, v * cells
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = x - ix, y - iy

    def dot(ox, oy):
        a, b = (ix + ox) % cells, (iy + oy) % cells
        return gx[b, a] * (fx - ox) + gy[b, a] * (fy - oy)

    sx = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    sy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    top = dot(0, 0) * (1 - sx) + dot(1, 0) * sx
    bot = dot(0, 1) * (1 - sx) + dot(1, 1) * sx
    return top * (1 - sy) + bot * sy


def worley(cells):
    """1 at a cell's feature point, falling to 0: round billows."""
    px, py = rng.random((cells, cells)), rng.random((cells, cells))
    x, y = u * cells, v * cells
    ix, iy = x.astype(int), y.astype(int)
    best = np.full((S, S), 9.0)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            a, b = (ix + ox) % cells, (iy + oy) % cells
            dx = ix + ox + px[b, a] - x
            dy = iy + oy + py[b, a] - y
            best = np.minimum(best, np.sqrt(dx * dx + dy * dy))
    return np.clip(1.0 - best, 0.0, 1.0)


def norm(a):
    lo, hi = np.percentile(a, 0.5), np.percentile(a, 99.5)
    return np.clip((a - lo) / (hi - lo), 0, 1)


soft = norm(perlin(4) + 0.5 * perlin(8) + 0.25 * perlin(16) + 0.12 * perlin(32) + 0.06 * perlin(64))
billow = norm(worley(6) * 0.55 + worley(13) * 0.28 + worley(27) * 0.12 + worley(55) * 0.05)
cumulus = norm(soft * 0.55 + billow * 0.6)
detail = norm(worley(12) * 0.5 + worley(26) * 0.3 + worley(52) * 0.2 + perlin(32) * 0.1)
wisp = norm(perlin(3) + 0.6 * perlin(7) + 0.35 * perlin(15) + 0.2 * perlin(31))
out = (np.dstack([cumulus, detail, wisp]) * 255 + 0.5).astype(np.uint8)
dst = os.path.join(os.path.dirname(__file__), "..", "art", "sky", "cloud_noise.png")
Image.fromarray(out, "RGB").save(dst, optimize=True)
print("wrote", dst, os.path.getsize(dst))
