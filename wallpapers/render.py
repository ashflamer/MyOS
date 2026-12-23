#!/usr/bin/env python3
"""Renders the default wallpaper: a seamless 12-second loop of drifting light.

    render.py OUTPUT_DIR      writes aurora.mp4, aurora.jpg and aurora-blurred.jpg

Needs numpy, pillow and ffmpeg. The result is original work under the
repository's licence, so it can be redistributed freely.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

FFMPEG = "ffmpeg"
W, H, FPS, SECONDS = 1920, 1080, 30, 12
w, h = W // 4, H // 4  # the picture is soft, so render small and scale up

y, x = np.mgrid[0:h, 0:w].astype(np.float32)
x, y = x / w, y / h
TAU = 2 * np.pi

BASE_TOP = np.array([9, 11, 26], np.float32)
BASE_BOTTOM = np.array([22, 14, 44], np.float32)
# centre line, amplitude, waves across, speed (whole turns per loop), thickness, colour
RIBBONS = [
    (0.34, 0.10, 1.1, 1, 0.20, (38, 92, 214)),
    (0.52, 0.13, 0.8, -1, 0.17, (122, 60, 224)),
    (0.66, 0.09, 1.6, 1, 0.12, (228, 74, 158)),
    (0.78, 0.07, 1.3, -2, 0.08, (255, 146, 92)),
    (0.46, 0.08, 2.1, 2, 0.05, (92, 214, 240)),
]
rng = np.random.default_rng(7)
DITHER = rng.uniform(-0.5, 0.5, (H, W, 1)).astype(np.float32)  # hides banding


def frame(t: float) -> np.ndarray:
    """One frame; t runs from 0 to 1 and wraps."""
    img = BASE_TOP + (BASE_BOTTOM - BASE_TOP) * y[..., None]
    for i, (centre, amp, waves, speed, thick, colour) in enumerate(RIBBONS):
        phase = TAU * speed * t + i * 1.7
        line = centre + amp * np.sin(TAU * waves * x + phase) + amp * 0.45 * np.sin(TAU * waves * 1.9 * x - phase + i)
        width = thick * (1 + 0.35 * np.sin(TAU * x * 0.7 + phase + 2))
        d = (y - line) / width
        # Sharp upper edge, long glow below: reads as a lit fold of glass.
        glow = np.where(d < 0, np.exp(-(d * 3.4) ** 2), np.exp(-(d * 1.15) ** 2))
        glow *= 0.62 + 0.38 * np.sin(TAU * x * 0.5 + i * 2.2 - phase)
        img = 255 - (255 - img) * (1 - glow[..., None] * np.array(colour, np.float32) / 255 * 0.78)
    vignette = 1 - 0.45 * ((x - 0.5) ** 2 + (y - 0.5) ** 2)
    return img * vignette[..., None]


def full(t: float) -> np.ndarray:
    small = frame(t)
    planes = [Image.fromarray(small[..., c]).resize((W, H), Image.Resampling.BICUBIC) for c in range(3)]
    return (np.stack(planes, -1) + DITHER).clip(0, 255).astype(np.uint8)


def main(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    still = Image.fromarray(full(0))
    still.save(out / "aurora.jpg", quality=92)
    still.filter(ImageFilter.GaussianBlur(48)).save(out / "aurora-blurred.jpg", quality=90)
    n = FPS * SECONDS
    encoder = subprocess.Popen(
        [FFMPEG, "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "24", "-pix_fmt", "yuv420p", "-g", "60",
         "-movflags", "+faststart", str(out / "aurora.mp4")], stdin=subprocess.PIPE)
    for i in range(n):
        encoder.stdin.write(full(i / n).tobytes())
    encoder.stdin.close()
    sys.exit(encoder.wait())


if __name__ == "__main__":
    main(Path(sys.argv[1]))
