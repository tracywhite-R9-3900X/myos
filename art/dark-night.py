#!/usr/bin/env python3
"""Paints the first wallpaper, "Dark night". Made by this program and nothing else, so it is ours.
Usage: paint.py OUT.png [WIDTH HEIGHT]. Needs numpy and pillow."""
import sys
import numpy as np
from PIL import Image

out = sys.argv[1]
W, H = (int(n) for n in sys.argv[2:4]) if len(sys.argv) > 3 else (3840, 2160)
rng = np.random.default_rng(1827)
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
u = x / W                      # 0 left, 1 right
v = y / H                      # 0 top, 1 bottom
a = W / H


def rgb(code):
    """A colour as people write it, in linear light, so that mixing looks like light does."""
    c = np.array([int(code[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255
    return c ** 2.2


def ramp(t, stops):
    t = np.clip(t, 0, 1)
    where = [s[0] for s in stops]
    return np.stack([np.interp(t, where, [rgb(s[1])[i] for s in stops]) for i in range(3)], -1).astype(np.float32)


def smooth(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise1(n, points, seed):
    r = np.random.default_rng(seed)
    p = r.uniform(-1, 1, points + 3)
    t = np.linspace(0, points, n, dtype=np.float32)
    i = t.astype(int); f = t - i; f = f * f * (3 - 2 * f)
    return p[i] * (1 - f) + p[i + 1] * f


def noise2(px, py, seed):
    r = np.random.default_rng(seed)
    g = r.uniform(-1, 1, (64, 64)).astype(np.float32)
    ix = np.floor(px).astype(int); iy = np.floor(py).astype(int)
    fx = px - ix; fy = py - iy
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    def at(i, j): return g[j % 64, i % 64]
    return (at(ix, iy) * (1 - fx) + at(ix + 1, iy) * fx) * (1 - fy) + (at(ix, iy + 1) * (1 - fx) + at(ix + 1, iy + 1) * fx) * fy


def cloud(px, py, seed, octaves=4):
    s = 0; k = 1.0; total = 0
    for o in range(octaves):
        s = s + k * noise2(px * 2 ** o, py * 2 ** o, seed + o); total += k; k *= 0.5
    return s / total


horizon = 0.70
# --- The sky
sky = ramp(v / horizon, [(0, "#05060f"), (0.28, "#0a0c22"), (0.55, "#121036"), (0.78, "#241853"), (0.92, "#3f2472"), (1, "#58328a")])
# The light behind the mountains is strongest under the moon.
mx, my, mr = 0.685, 0.265, 0.044
glow = np.exp(-(((u - mx) / 0.34) ** 2 + ((v - horizon) / 0.20) ** 2))
sky += glow[..., None] * rgb("#7a46c4") * 0.42
glow = np.exp(-(((u - mx) / 0.16) ** 2 + ((v - horizon) / 0.09) ** 2))
sky += glow[..., None] * rgb("#d183d6") * 0.17

# --- Slow bands of light, like silk
warp = cloud(u * a * 1.3, v * 1.6, 11, 3)
for shift, width, seed, colour, strength in ((0.17, 0.095, 21, "#4560f0", 0.20), (0.34, 0.075, 31, "#8a50f0", 0.20), (0.08, 0.060, 41, "#3f86d8", 0.07)):
    line = shift + 0.16 * np.sin(2.2 * (u - 0.12 * shift) * np.pi + seed) * 0.6 + 0.10 * warp + 0.10 * (u - 0.5)
    d = (v - line) / width
    body = np.where(d < 0, np.exp(-(d * 1.9) ** 2), np.exp(-(d * 0.62) ** 2))   # sharp above, fading below
    rays = 0.72 + 0.28 * cloud(u * a * 7 + warp * 1.5, v * 0.5, seed + 3, 3)
    fade = smooth(0.0, 0.22, u) * (1 - smooth(0.80, 1.0, u)) * (1 - smooth(0.50, 0.66, v))
    sky += (body * rays * fade)[..., None] * rgb(colour) * strength

# --- Stars, fewer towards the light
stars = np.zeros((H, W), np.float32)
count = 620
sx = rng.uniform(0, 1, count); sy = rng.uniform(0, 0.60, count) ** 1.0; sb = rng.power(0.42, count)
scale = W / 3840
for i in range(count):
    if rng.uniform() < smooth(0.25, 0.62, np.float32(sy[i])): continue
    if (sx[i] - mx) ** 2 * a * a + (sy[i] - my) ** 2 < 0.02: continue
    cx, cy = sx[i] * W, sy[i] * H
    r = (0.75 + 1.25 * sb[i] ** 2) * scale; R = int(6 * r + 2)
    x0, x1, y0, y1 = max(0, int(cx) - R), min(W, int(cx) + R), max(0, int(cy) - R), min(H, int(cy) + R)
    dd = (x[y0:y1, x0:x1] - cx) ** 2 + (y[y0:y1, x0:x1] - cy) ** 2
    stars[y0:y1, x0:x1] += (0.12 + 0.75 * sb[i]) * (np.exp(-dd / (2 * r * r)) + 0.06 * np.exp(-dd / (2 * (3.2 * r) ** 2)))
sky += stars[..., None] * rgb("#e4e2ff")

# --- The moon: a soft disc with a halo
d = np.sqrt(((u - mx) * a) ** 2 + (v - my) ** 2)
halo = 0.26 * np.exp(-(d / 0.075) ** 2) + 0.085 * np.exp(-(d / 0.19) ** 2)
sky += halo[..., None] * rgb("#9c8cff")
disc = 1 - smooth(mr - 0.0014, mr + 0.0014, d)
seas = cloud((u - mx) * a * 26 + 9, (v - my) * 26 + 5, 77, 4)
light = 0.90 - 0.20 * smooth(-0.05, 0.55, seas) - 0.13 * smooth(-0.6, 1.0, ((u - mx) * a - (v - my)) / mr * -0.7)
moon = light[..., None] * rgb("#ddd2fb")
sky = sky * (1 - disc[..., None]) + moon * disc[..., None]

picture = sky
# --- Mountains, one behind the other. The further away, the more they take the colour of the air.
layers = (
    # base, height, points, seed, colour at the top, colour at the foot (mist)
    (0.665, 0.085, 7, 101, "#392468", "#573787"),
    (0.725, 0.105, 6, 202, "#261b53", "#3f2b72"),
    (0.795, 0.110, 5, 303, "#17133b", "#281e50"),
    (0.880, 0.100, 4, 404, "#0c0b24", "#151233"),
    (0.965, 0.085, 4, 505, "#07071a", "#0b0a22"),
)
for base, height, points, seed, top, foot in layers:
    ridge = np.zeros(W, np.float32); k = 1.0; total = 0
    for o in range(7):
        n = noise1(W, points * 2 ** o, seed + o)
        ridge += k * (1 - 2 * np.abs(n) if o < 3 else n); total += k; k *= 0.46
    ridge = base - height * (ridge / total * 0.9 + 0.12)
    edge = np.clip((v - ridge[None, :]) * H / (1.3 * scale) + 0.5, 0, 1)
    depth = np.clip((v - ridge[None, :]) / 0.13, 0, 1)
    body = ramp(depth, [(0, top), (0.35, top), (1, foot)])
    # A little light from the moon side on each ridge
    rim = np.exp(-((v - ridge[None, :]) / 0.0022) ** 2) * np.exp(-((u - mx) / 0.26) ** 2)
    body += rim[..., None] * rgb("#a274e8") * 0.10
    picture = picture * (1 - edge[..., None]) + body * edge[..., None]
    mist = np.exp(-((v - (base + 0.045)) / 0.040) ** 2) * (0.6 + 0.4 * cloud(u * a * 2.2 + seed, v * 7, seed + 50, 3)) * np.exp(-((u - mx) / 0.55) ** 2)
    if base < 0.85: picture += mist[..., None] * rgb("#7f5ac6") * 0.085

# --- Calm edges: darker corners, and a dark foot where the dock is
corner = 1 - 0.34 * smooth(0.45, 1.05, np.sqrt(((u - 0.52) * 1.15) ** 2 + ((v - 0.48) * 1.0) ** 2) * 1.35)
picture *= corner[..., None]

# --- A little grain, or a dark gradient shows steps on many screens
final = np.clip(picture, 0, 1) ** (1 / 2.2) * 255
final += rng.triangular(-1.0, 0, 1.0, (H, W, 1)).astype(np.float32) + rng.normal(0, 0.45, (H, W, 3)).astype(np.float32)
Image.fromarray(np.clip(final + 0.5, 0, 255).astype(np.uint8)).save(out)
