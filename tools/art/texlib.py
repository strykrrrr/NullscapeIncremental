"""Shared helpers for the texture scripts in tools/art: seamless noise, normal maps and saving a texture set.

Every set is SIZE x SIZE and used at StudsPerTile 16 in Roblox, so every surface has the same texel density
(32 px per stud): the style guide's "one consistent texture fidelity".
"""

from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 512
OUT = Path(__file__).resolve().parents[2] / "assets" / "textures"

yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float64) / SIZE


def periodic_noise(rng, scale: float, power: float = 2.0, stretch: float = 1.0) -> np.ndarray:
    """Filtered white noise; an FFT filter is periodic, so the result tiles. `stretch` > 1 elongates it along X
    (brush strokes). Returns 0..1."""
    white = rng.standard_normal((SIZE, SIZE))
    f = np.fft.fftfreq(SIZE)
    fx, fy = np.meshgrid(f, f)
    radius = np.sqrt((fx * stretch) ** 2 + fy * fy) * SIZE / scale
    spectrum = np.fft.fft2(white) / (1 + radius**power)
    n = np.real(np.fft.ifft2(spectrum))
    return (n - n.min()) / (n.max() - n.min())


def normal_map(height: np.ndarray, strength: float) -> Image.Image:
    """Tangent-space normal map from a height field (wrapped differences, so it tiles); OpenGL convention (+Y up)."""
    gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * SIZE / 2 * strength
    gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * SIZE / 2 * strength
    n = np.stack([-gx, gy, np.ones_like(gx)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB")


def grey(values: np.ndarray) -> Image.Image:
    return Image.fromarray((np.clip(values, 0, 1) * 255).astype(np.uint8), "L")


def rgb(values: np.ndarray) -> Image.Image:
    v = np.clip(values, 0, 1)
    return Image.fromarray((np.stack([v, v, v], axis=-1) * 255).astype(np.uint8), "RGB")


def save_set(name: str, colour: Image.Image, normal: Image.Image, roughness: Image.Image) -> Image.Image:
    """Writes <name>_color/_normal/_roughness.png and returns a 2 x 2 tiling of the colour map to check seams."""
    OUT.mkdir(parents=True, exist_ok=True)
    colour.save(OUT / f"{name}_color.png")
    normal.save(OUT / f"{name}_normal.png")
    roughness.save(OUT / f"{name}_roughness.png")
    preview = Image.new("RGB", (SIZE * 2, SIZE * 2))
    for ox in (0, SIZE):
        for oy in (0, SIZE):
            preview.paste(colour.convert("RGB"), (ox, oy))
    return preview
