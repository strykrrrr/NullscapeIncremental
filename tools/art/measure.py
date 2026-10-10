"""Measures a screenshot against the colour-grade targets (style guide "Colour grade"), the same way the reference
notes were measured: average saturation and brightness, median hue of the world, and how much of the frame is a
saturated accent.

  world     pixels that are not near-white and not accents: stone, fog, void (what the grade colours)
  void      the darkest world pixels (value < 0.2): the grade's void / fog target
  accents   saturated, bright pixels (saturation > 0.55 and value > 0.45): target under ~3% of the frame,
            and only meaning colours (amber, teal, red, plum)

Run: python tools/art/measure.py shot1.jpg [shot2.jpg ...]
"""

import sys

import numpy as np
from PIL import Image


def hsv(path: str) -> np.ndarray:
    return np.asarray(Image.open(path).convert("HSV"), dtype=np.float64) / 255.0


def circular_median_hue(h: np.ndarray) -> float:
    """Hue in degrees around the circular mean (a median on a circle is ill-defined; the mean is stable here)."""
    if h.size == 0:
        return float("nan")
    angle = np.angle(np.exp(2j * np.pi * h).mean())
    return float(np.degrees(angle) % 360)


def report(path: str) -> str:
    image = hsv(path)
    h, s, v = image[..., 0], image[..., 1], image[..., 2]
    accent = (s > 0.55) & (v > 0.45)
    world = ~accent & ~((s < 0.15) & (v > 0.75))
    void = world & (v < 0.2) & (v > 0.02)
    hues = {}
    for name, (lo, hi) in {"amber": (20, 55), "teal": (160, 200), "red": (340, 15), "plum": (265, 320)}.items():
        deg = h * 360
        inside = (deg >= lo) & (deg <= hi) if lo < hi else (deg >= lo) | (deg <= hi)
        hues[name] = (accent & inside).mean() * 100
    accents = " ".join(f"{k} {val:.1f}%" for k, val in hues.items())
    return (
        f"{path.split('/')[-1].split(chr(92))[-1]}\n"
        f"  world: hue {circular_median_hue(h[world]):.0f} sat {s[world].mean():.2f} bright {v[world].mean():.2f}\n"
        f"  void:  hue {circular_median_hue(h[void]):.0f} sat {s[void].mean():.2f} bright {v[void].mean():.2f}"
        f" ({void.mean() * 100:.0f}% of frame)\n"
        f"  accents {accent.mean() * 100:.1f}% of frame ({accents})"
    )


if __name__ == "__main__":
    for arg in sys.argv[1:]:
        print(report(arg))
