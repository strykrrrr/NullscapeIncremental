"""Draws the VoidStone texture set (colour, normal, roughness), 512 x 512 and seamless.

Style guide: "Low-contrast, soft hand-painted look". The look is stylized chiselled stone: a few large flat facets
(periodic Voronoi cells, each tilted a little so light picks out the planes), soft painted value bands inside them,
faint broken cracks along some cell borders and lighter worn edges. The colour map is light and nearly neutral because
Roblox tints a MaterialVariant's colour map by the part's Color, so tile colours still come from VisualStyle.

Run: python tools/art/voidstone.py [preview.png]  (writes assets/textures/voidstone_*.png)
"""

import numpy as np
from PIL import Image, ImageFilter
from texlib import SIZE, grey, normal_map, save_set, xx, yy
from texlib import periodic_noise as noise

CELLS = 8  # facets per tile; at StudsPerTile 16 a facet is about 6 studs
MIN_GAP = 0.22  # facet points keep this far apart (wrapped), so there are no tiny slivers
SEED = 20261006

rng = np.random.default_rng(SEED)


def periodic_noise(scale: float) -> np.ndarray:
    return noise(rng, scale)


def voronoi():
    """Nearest and second-nearest wrapped distances to jittered points, and the nearest point's index."""
    points = []
    while len(points) < CELLS:
        p = rng.random(2)
        if all(np.hypot(*np.minimum(np.abs(p - q), 1 - np.abs(p - q))) >= MIN_GAP for q in points):
            points.append(p)
    d1 = np.full((SIZE, SIZE), np.inf)
    d2 = np.full((SIZE, SIZE), np.inf)
    owner = np.zeros((SIZE, SIZE), dtype=np.int32)
    for i, (px, py) in enumerate(points):
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, 1 - dx)
        dy = np.minimum(dy, 1 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        owner = np.where(closer, i, owner)
        d1 = np.where(closer, d, d1)
    return d1, d2, owner


def wrapped_offset(px: float, py: float):
    dx = xx - px
    dy = yy - py
    dx = dx - np.round(dx)
    dy = dy - np.round(dy)
    return dx, dy


def build():
    d1, d2, owner = voronoi()
    edge = d2 - d1  # 0 on a border between two facets

    # Height: each facet is a gently tilted plane, plus soft broad noise, minus a bevel near the borders.
    tilts = rng.normal(0, 0.9, (CELLS, 2))
    lifts = rng.normal(0, 0.06, CELLS)
    height = np.zeros((SIZE, SIZE))
    # A plane per facet through its centroid (a circular mean, so it is right for facets that wrap over the seam).
    for i in range(CELLS):
        mask = owner == i
        ang_x = np.angle(np.exp(2j * np.pi * xx[mask]).mean()) / (2 * np.pi) % 1
        ang_y = np.angle(np.exp(2j * np.pi * yy[mask]).mean()) / (2 * np.pi) % 1
        dx, dy = wrapped_offset(ang_x, ang_y)
        height[mask] = lifts[i] + tilts[i, 0] * dx[mask] * 0.25 + tilts[i, 1] * dy[mask] * 0.25
    broad = periodic_noise(3)
    fine = periodic_noise(24)
    bevel = np.clip(edge / 0.035, 0, 1)
    bevel = bevel * bevel * (3 - 2 * bevel)
    height = height + broad * 0.08 + fine * 0.012
    height = height * (0.55 + 0.45 * bevel) - (1 - bevel) * 0.05

    # Cracks: only along some borders (broken by noise), thin and soft.
    crack_gate = periodic_noise(5) > 0.7
    crack = np.clip(1 - edge / 0.005, 0, 1) * crack_gate
    height -= crack * 0.02

    # Colour: light neutral base, painted value bands from the broad noise (posterized, then softened), per-facet
    # value shift, lighter worn edges along the bevel, darker cracks. Kept low contrast on purpose.
    bands = np.round(broad * 4) / 4
    value = 0.86 + (bands - 0.5) * 0.07
    shift = rng.normal(0, 0.018, CELLS)
    value += shift[owner]
    wear = (1 - bevel) * (1 - crack) * periodic_noise(8)
    value += wear * 0.04
    value -= crack * 0.08
    value += (fine - 0.5) * 0.025
    value = np.clip(value, 0, 1)
    # A whisper of cool tint so the stone sits in the blue void even on light colours.
    rgb = np.stack([value * 0.985, value * 0.995, value * 1.0], axis=-1)
    colour = Image.fromarray((rgb * 255).astype(np.uint8), "RGB").filter(ImageFilter.GaussianBlur(0.8))

    normal = normal_map(height, 0.06 / 9.0)
    # Roughness: matte everywhere, a touch smoother on worn edges.
    roughness = grey(0.9 - wear * 0.12 + (fine - 0.5) * 0.04)
    return save_set("voidstone", colour, normal, roughness)


if __name__ == "__main__":
    import sys

    tiled = build()
    if len(sys.argv) > 1:  # optional: where to write the 2 x 2 seam preview
        tiled.save(sys.argv[1])
