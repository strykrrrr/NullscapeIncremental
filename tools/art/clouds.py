"""Draws the cloud sea textures: seamless, near-white with soft alpha, 1024 x 1024, original art.

  cloudsea_billow  the lower, denser layer: rounded billows with soft painted edges and lighter tops
  cloudsea_wisp    the upper, thinner layer: long stretched wisps
The colour is near-white because a Texture's Color3 tints it (EnvironmentController tints it to the Depth band).

Run: python tools/art/clouds.py [preview_dir]  (writes assets/textures/cloudsea_*.png)
"""

import numpy as np
from PIL import Image, ImageFilter
from texlib import OUT, periodic_noise

SIZE = 1024
SEED = 20261009


def noise(rng, scale: float, stretch: float = 1.0, power: float = 4.0) -> np.ndarray:
    """Smooth periodic noise (steep falloff: broad painted shapes, no fine grain) at this script's size (texlib draws 512;
    upscale smoothly so it stays seamless)."""
    small = periodic_noise(rng, scale, power=power, stretch=stretch)
    tiled = np.tile(small, (3, 3))
    image = Image.fromarray((tiled * 65535).astype(np.uint16)).resize((SIZE * 3, SIZE * 3), Image.BICUBIC)
    big = np.asarray(image, dtype=np.float64)[SIZE : SIZE * 2, SIZE : SIZE * 2] / 65535
    return np.clip(big, 0, 1)


def rgba(value: np.ndarray, alpha: np.ndarray) -> Image.Image:
    v = (np.clip(value, 0, 1) * 255).astype(np.uint8)
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(np.stack([v, v, v, a], axis=-1), "RGBA")


def billow(rng) -> Image.Image:
    base = noise(rng, 3) * 0.8 + noise(rng, 6) * 0.2  # big, soft forms only: stylized cloud, not noise
    alpha = np.clip((base - 0.48) / 0.3, 0, 1)
    alpha = np.round(alpha * 4) / 4  # a few painted steps...
    alpha = np.asarray(Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14))) / 255
    value = 0.85 + 0.15 * alpha  # ...softened, thicker parts a little lighter like lit tops
    return rgba(value, alpha * 0.9)


def wisp(rng) -> Image.Image:
    base = noise(rng, 7, stretch=4) * 0.7 + noise(rng, 16, stretch=3) * 0.3
    alpha = np.clip((base - 0.5) / 0.22, 0, 1) ** 1.6
    return rgba(np.full_like(alpha, 0.92), alpha * 0.7)


if __name__ == "__main__":
    import sys

    rng = np.random.default_rng(SEED)
    OUT.mkdir(parents=True, exist_ok=True)
    images = {"cloudsea_billow": billow(rng), "cloudsea_wisp": wisp(rng)}
    for name, image in images.items():
        image.save(OUT / f"{name}.png")
        if len(sys.argv) > 1:  # a 2 x 2 tiling over navy, to check seams and shapes by eye
            back = Image.new("RGBA", (SIZE * 2, SIZE * 2), (20, 28, 52, 255))
            for ox in (0, SIZE):
                for oy in (0, SIZE):
                    back.alpha_composite(image, (ox, oy))
            back.convert("RGB").resize((1024, 1024)).save(f"{sys.argv[1]}/{name}_preview.png")
