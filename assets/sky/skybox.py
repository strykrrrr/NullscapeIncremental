"""Generates the void skybox (six 1024px PNG faces in assets/sky/out): a dark violet dome, a soft glow at the horizon
and a sea of layered cloud far below, seen in perspective. Everything is a function of the view direction, so faces
meet without seams. All original, procedural. Usage: python3 assets/sky/skybox.py"""
import os

import numpy as np
from PIL import Image

SIZE = 1024
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")

TOP = np.array([7, 8, 22]) / 255  # zenith
HIGH = np.array([16, 16, 44]) / 255
HORIZON = np.array([66, 54, 128]) / 255  # band just above the horizon
GLOW = np.array([150, 128, 220]) / 255  # thin bright line where sky meets cloud
CLOUD_LIT = np.array([92, 78, 160]) / 255
CLOUD_DARK = np.array([22, 18, 48]) / 255
ABYSS = np.array([4, 5, 14]) / 255

# Roblox's slot name -> (forward, right, up) in Roblox axes (Y up, camera looks down -Z). Measured in Studio with
# direction-coloured test faces: Lf is the +X side and Rt the -X side, and Up/Dn have image-up along -Z/+Z.
FACES = {
    "Ft": ((0, 0, -1), (1, 0, 0), (0, 1, 0)),
    "Bk": ((0, 0, 1), (-1, 0, 0), (0, 1, 0)),
    "Lf": ((1, 0, 0), (0, 0, 1), (0, 1, 0)),
    "Rt": ((-1, 0, 0), (0, 0, -1), (0, 1, 0)),
    "Up": ((0, 1, 0), (1, 0, 0), (0, 0, -1)),
    "Dn": ((0, -1, 0), (1, 0, 0), (0, 0, 1)),
}


def value_noise(x, y, seed):
    xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    xf, yf = x - xi, y - yi

    def h(a, b):
        n = (a * 374761393 + b * 668265263 + seed * 2147483647) & 0xFFFFFFFF
        n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    u, v = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    a, b = h(xi, yi), h(xi + 1, yi)
    c, d = h(xi, yi + 1), h(xi + 1, yi + 1)
    return (a + (b - a) * u) + ((c + (d - c) * u) - (a + (b - a) * u)) * v


def fbm(x, y, octaves=6, seed=1):
    total, amp, norm = 0.0, 1.0, 0.0
    for i in range(octaves):
        total = total + value_noise(x, y, seed + i) * amp
        norm += amp
        x, y, amp = x * 2.03 + 17.1, y * 2.03 - 9.3, amp * 0.5
    return total / norm


def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return a + (b - a) * t


def shade(d):
    x, y, z = d[..., 0], d[..., 1], d[..., 2]
    e = y  # sin(elevation)
    # Sky: zenith -> high -> horizon band.
    sky = mix(HIGH, TOP, (e - 0.25) / 0.75)
    sky = mix(HORIZON, sky, e / 0.25)
    # Cloud sea: the cloud plane far below, seen in perspective (coordinates on the plane y = -1).
    below = np.maximum(-y, 1e-3)
    px, pz = x / below, z / below
    n = fbm(px * 0.9, pz * 0.9, 6, 3)
    ridges = 1 - np.abs(fbm(px * 2.2 + 5, pz * 2.2 - 3, 4, 11) * 2 - 1)
    density = np.clip((n - 0.38) * 2.2 + ridges * 0.35, 0, 1)
    distance = np.clip(1 - (-e) / 0.6, 0, 1)  # 1 at the horizon, 0 straight down
    cloud = mix(CLOUD_DARK, CLOUD_LIT, density * (0.35 + 0.65 * distance))
    floor_col = mix(ABYSS, cloud, density * 0.9 + distance * 0.3)
    floor_col = mix(floor_col, HORIZON, distance**6)  # haze into the horizon
    col = np.where((e >= 0)[..., None], sky, floor_col)
    # Glow line at the horizon.
    col = col + GLOW * (np.exp(-np.abs(e) * 24) * 0.4)[..., None]
    # Faint stars in the upper sky (hashed from direction, so stable).
    sx, sy, sz = (np.floor(d * 300)).astype(np.int64).transpose(2, 0, 1)
    star = value_noise(sx * 1.0 + sz * 0.37, sy * 1.0 - sz * 0.71, 99)
    stars = np.where((star > 0.993) & (e > 0.12), (star - 0.993) * 160 * np.clip(e * 2, 0, 1), 0)
    col = col + np.array([0.75, 0.72, 1.0]) * stars[..., None]
    return np.clip(col, 0, 1)


def face(name):
    f, r, u = (np.array(v, float) for v in FACES[name])
    s = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    a, b = np.meshgrid(s, -s)  # a: right, b: up (image row 0 is the top)
    d = f + a[..., None] * r + b[..., None] * u
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    return Image.fromarray((shade(d) * 255).astype(np.uint8))


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in FACES:
        face(name).save(os.path.join(OUT, f"Sky{name}.png"))
    print("skybox written to", OUT)


if __name__ == "__main__":
    main()
