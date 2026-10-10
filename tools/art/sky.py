"""Draws our skybox: one cube map per Depth band, 1024 px per face, original art.

Look (style guide "Colour grade"): a dark sky in the band's hue, brightest along the horizon, with long soft cloud
streaks that converge on one point of the horizon (and on its opposite point, like great circles), and one dim warm
amber glow low on the other side. Nothing in it is brighter than a gift. Below the horizon it falls to the void colour
(the cloud sea covers that part anyway).

Every band shares the same structure (same streaks, same glow); only the hue, saturation and value change, read from
the band table below, which mirrors VisualStyle.DepthBands and VisualStyle.Grade.

Face directions were measured in Studio with a labelled test cube (u = image right, v = image down, both -1..1):
  Ft -Z: (u, -v, -1)   Bk +Z: (-u, -v, 1)   Lf +X: (1, -v, u)   Rt -X: (-1, -v, -u)
  Up +Y: (-v, 1, -u)   Dn -Y: (v, -1, -u)

Run: python tools/art/sky.py [preview_dir]  (writes assets/textures/sky_<band>_<face>.png)
"""

import colorsys

import numpy as np
from PIL import Image
from texlib import OUT, periodic_noise

FACE = 1024
SEED = 20261008

# name -> (hue degrees, dim): mirrors VisualStyle.DepthBands.
BANDS = {
    "shallows": (225, 1.0),
    "drift": (200, 0.9),
    "hollow": (280, 0.85),
    "cinder": (18, 0.85),
    "abyss": (228, 0.7),
}
GAIN = 1.9  # Roblox's tonemapping crushes dark sky values to black, so the sky is painted this much brighter
SKY_SATURATION = 0.3  # renders near the grade's 0.5 target (tonemapping adds about 0.2 to dark blues)
STREAK_SATURATION = 0.12  # streaks are paler, never white
GLOW_HUE, GLOW_SATURATION = 36, 0.65  # amber, our accent

FACES = {
    "Ft": lambda u, v: (u, -v, -np.ones_like(u)),
    "Bk": lambda u, v: (-u, -v, np.ones_like(u)),
    "Lf": lambda u, v: (np.ones_like(u), -v, u),
    "Rt": lambda u, v: (-np.ones_like(u), -v, -u),
    "Up": lambda u, v: (-v, np.ones_like(u), -u),
    "Dn": lambda u, v: (v, -np.ones_like(u), -u),
}

VANISH = np.array([0.8, 0.0, 0.6])  # where the streaks converge, on the horizon
GLOW = np.array([-0.55, 0.0, 0.83])  # the warm glow's direction, on the horizon


def unit(v):
    return v / np.linalg.norm(v)


def sample(noise: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Bilinear sample of a periodic noise array at fractional coords (wrapping)."""
    n = noise.shape[0]
    x = (x % 1.0) * n
    y = (y % 1.0) * n
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    x1, y1 = (x0 + 1) % n, (y0 + 1) % n
    x0, y0 = x0 % n, y0 % n
    top = noise[y0, x0] * (1 - fx) + noise[y0, x1] * fx
    bottom = noise[y1, x0] * (1 - fx) + noise[y1, x1] * fx
    return top * (1 - fy) + bottom * fy


def structure(d, streaks, wisps, billows):
    """Per-direction fields shared by every band: value, streak amount, glow amount."""
    x, y, z = d
    length = np.sqrt(x * x + y * y + z * z)
    x, y, z = x / length, y / length, z / length
    elevation = np.arcsin(np.clip(y, -1, 1))  # radians, 0 at the horizon

    # Base value: brightest in a band along the horizon, darker toward the zenith. Below the horizon the sky is what you
    # see past the edge of the cloud sea, so it carries on as a far cloud sea: a soft mottled tone that fades slowly.
    above = np.clip(elevation / (np.pi / 2), 0, 1)
    below = np.clip(-elevation / 0.9, 0, 1)
    value = 0.2 * np.exp(-((above / 0.18) ** 2)) + 0.07 + 0.03 * (1 - above)
    depth = 1 / np.maximum(-y, 0.02)  # where the ray meets a floor one unit below: perspective, receding to the horizon
    mottle = sample(billows, x * depth * 0.05, z * depth * 0.05)
    far_sea = 0.1 + 0.06 * mottle * np.clip(1.5 - depth * 0.02, 0, 1) - 0.06 * below
    value = np.where(elevation >= 0, value, far_sea * np.clip(-elevation / 0.03, 0, 1) + value * (1 - np.clip(-elevation / 0.03, 0, 1)))
    value = value * GAIN

    # Streaks: noise in "angle around the vanishing axis" x "angle from it", stretched along the second, so features
    # are long arcs converging on the vanishing point. Fade them at the convergence points, near the zenith and below
    # the horizon.
    vanish = unit(VANISH)
    cos_t = np.clip(x * vanish[0] + y * vanish[1] + z * vanish[2], -1, 1)
    theta = np.arccos(cos_t)
    ref = unit(np.cross(vanish, [0, 1, 0]))
    up = np.cross(ref, vanish)
    phi = np.arctan2(x * up[0] + y * up[1] + z * up[2], x * ref[0] + y * ref[1] + z * ref[2])
    s = sample(streaks, theta / np.pi * 0.5, phi / (2 * np.pi))
    s = np.clip((s - 0.52) / 0.3, 0, 1) ** 1.5
    w = sample(wisps, theta / np.pi * 2.0, phi / (2 * np.pi) * 3)
    s = s * (0.25 + 0.75 * w)  # broken up, so streaks read as cloud, not sunburst rays
    ends = np.sin(theta) ** 2  # zero at the vanishing point and its opposite
    s *= ends * np.clip(elevation / 0.04, 0, 1) * (1 - above * 0.75)

    # Warm glow: a soft patch low on the horizon.
    g = unit(GLOW)
    to_glow = np.arccos(np.clip(x * g[0] + y * g[1] + z * g[2], -1, 1))
    glow = np.exp(-((to_glow / 0.45) ** 2)) * np.exp(-((np.abs(elevation) / 0.12) ** 2))
    return value, s, glow


def colourise(value, s, glow, hue: float, dim: float) -> Image.Image:
    v = value * dim
    sky = np.stack(hsv_to_rgb(hue, SKY_SATURATION, v), axis=-1)
    streak_v = np.clip(v + 0.12 * dim, 0, 1)
    streak = np.stack(hsv_to_rgb(hue, STREAK_SATURATION, streak_v), axis=-1)
    warm = np.stack(hsv_to_rgb(GLOW_HUE, GLOW_SATURATION, np.clip(v + 0.12, 0, 1)), axis=-1)
    rgb = sky * (1 - s[..., None]) + streak * s[..., None]
    rgb = rgb * (1 - 0.45 * glow[..., None]) + warm * (0.45 * glow[..., None])  # dim: never warmer than a gift
    return Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")


def hsv_to_rgb(hue: float, saturation: float, value: np.ndarray):
    r, g, b = colorsys.hsv_to_rgb(hue / 360, saturation, 1.0)
    return value * r, value * g, value * b


def build(preview_dir=None):
    rng = np.random.default_rng(SEED)
    streaks = periodic_noise(rng, 18, stretch=6)
    wisps = periodic_noise(rng, 30, stretch=3)
    billows = periodic_noise(rng, 6, power=4)
    coords = (np.arange(FACE) + 0.5) / FACE * 2 - 1
    u, v = np.meshgrid(coords, coords)
    fields = {name: structure(face(u, v), streaks, wisps, billows) for name, face in FACES.items()}
    OUT.mkdir(parents=True, exist_ok=True)
    for band, (hue, dim) in BANDS.items():
        images = {name: colourise(*fields[name], hue, dim) for name in FACES}
        for name, image in images.items():
            image.save(OUT / f"sky_{band}_{name}.png")
        if preview_dir:
            # A horizontal strip around the horizon (Ft, Lf, Bk, Rt) to check the seams by eye.
            strip = Image.new("RGB", (FACE * 4, FACE))
            for i, name in enumerate(["Rt", "Ft", "Lf", "Bk"]):
                strip.paste(images[name], (i * FACE, 0))
            strip.resize((2048, 512)).save(f"{preview_dir}/sky_{band}_strip.png")


if __name__ == "__main__":
    import sys

    build(sys.argv[1] if len(sys.argv) > 1 else None)
