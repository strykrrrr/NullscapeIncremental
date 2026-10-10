"""Draws the painted texture sets for props, 512 x 512 and seamless, at the same texel density as VoidStone:
  voidpaint  SmoothPlastic props (gifts, ribbons, enemy bodies): soft directional brush strokes, very low contrast,
             matte. Reads as hand-painted rather than flat plastic, without changing the palette colour.
  voidgilt   Metal (golden gifts, gilded trims, beacon fittings): broad soft sheen bands and fine brushed streaks,
             semi-glossy, so gold reads as painted metal and never as chrome.
Both colour maps are near-white because Roblox tints a MaterialVariant's colour map by the part's Color.

Run: python tools/art/painted.py [preview_dir]  (writes assets/textures/voidpaint_*.png and voidgilt_*.png)
"""

import numpy as np
from PIL import Image, ImageFilter
from texlib import grey, normal_map, periodic_noise, rgb, save_set

SEED = 20261007


def paint(rng) -> Image.Image:
    strokes = periodic_noise(rng, 10, stretch=4)  # long soft strokes along X
    cross = periodic_noise(rng, 14, stretch=3).T  # a second pass across them, like layered brushwork
    blotch = periodic_noise(rng, 3)
    value = 0.95 + (strokes - 0.5) * 0.05 + (cross - 0.5) * 0.03 + (blotch - 0.5) * 0.03
    colour = rgb(value).filter(ImageFilter.GaussianBlur(0.6))
    height = strokes * 0.6 + cross * 0.4
    return save_set("voidpaint", colour, normal_map(height, 0.004), grey(0.8 + (strokes - 0.5) * 0.06))


def gilt(rng) -> Image.Image:
    sheen = periodic_noise(rng, 2.5)  # broad soft bands of lighter and darker gold
    brushed = periodic_noise(rng, 60, power=1.5, stretch=12)  # fine streaks along X
    value = 0.88 + (sheen - 0.5) * 0.14 + (brushed - 0.5) * 0.05
    colour = rgb(value).filter(ImageFilter.GaussianBlur(0.5))
    height = brushed * 0.5 + sheen * 0.5
    rough = grey(0.38 + (sheen - 0.5) * 0.12 + (brushed - 0.5) * 0.06)
    return save_set("voidgilt", colour, normal_map(height, 0.003), rough)


if __name__ == "__main__":
    import sys

    rng = np.random.default_rng(SEED)
    previews = {"voidpaint": paint(rng), "voidgilt": gilt(rng)}
    if len(sys.argv) > 1:  # optional: a folder for the 2 x 2 seam previews
        for name, image in previews.items():
            image.save(f"{sys.argv[1]}/{name}_preview.png")
