#!/usr/bin/env python3
"""
Simmer Pack v1.2.0 — Procedural Seamless Storybook Micro-Texture Generator (CC0-1.0).
Generates 4 compact tileable/radial textures for tactile paper, wood, gingham, and stage lighting:
  1. tex_paper_grain.png   (256x256 seamless warm watercolor paper fiber)
  2. tex_wood_grain.png    (256x256 seamless warm honey-oak bento box wood)
  3. tex_gingham_cloth.png (128x128 seamless cozy bakery cream/apricot gingham)
  4. tex_warm_vignette.png (256x256 soft radial spotlight & warm dark-corner vignette)
"""
import math
import os
import random
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(ROOT, "game", "assets", "textures")


def _tile_noise_grid(size: int, grid_n: int, seed: int) -> list[list[float]]:
    rng = random.Random(seed)
    g = [[rng.random() for _ in range(grid_n)] for _ in range(grid_n)]
    out = [[0.0] * size for _ in range(size)]
    for y in range(size):
        fy = (y / size) * grid_n
        y0 = int(fy) % grid_n
        y1 = (y0 + 1) % grid_n
        ty = fy - int(fy)
        ty = ty * ty * (3.0 - 2.0 * ty)
        for x in range(size):
            fx = (x / size) * grid_n
            x0 = int(fx) % grid_n
            x1 = (x0 + 1) % grid_n
            tx = fx - int(fx)
            tx = tx * tx * (3.0 - 2.0 * tx)
            v00 = g[y0][x0]
            v10 = g[y0][x1]
            v01 = g[y1][x0]
            v11 = g[y1][x1]
            a = v00 + (v10 - v00) * tx
            b = v01 + (v11 - v01) * tx
            out[y][x] = a + (b - a) * ty
    return out


def gen_paper_grain(path: str) -> None:
    """256x256 seamless subtle watercolor cold-press paper texture (centered around neutral gray/cream)."""
    sz = 256
    n1 = _tile_noise_grid(sz, 16, 101)
    n2 = _tile_noise_grid(sz, 48, 202)
    n3 = _tile_noise_grid(sz, 96, 303)
    rng = random.Random(404)
    img = Image.new("RGBA", (sz, sz))
    px = img.load()
    for y in range(sz):
        for x in range(sz):
            # Layered cold-press valleys + fine linen fibers
            v = n1[y][x] * 0.42 + n2[y][x] * 0.36 + n3[y][x] * 0.22
            # Subtle directional fiber specks
            speck = (rng.random() - 0.5) * 0.08
            val = max(0.0, min(1.0, v + speck))
            # Soft warm ivory-to-cocoa micro variation, low alpha for clean overlay
            if val >= 0.5:
                # Warm highlight tooth
                a = int(min(255, (val - 0.5) * 2.0 * 52))
                px[x, y] = (255, 250, 238, a)
            else:
                # Warm cocoa paper valley
                a = int(min(255, (0.5 - val) * 2.0 * 44))
                px[x, y] = (118, 82, 54, a)
    img.save(path, optimize=True)


def gen_wood_grain(path: str) -> None:
    """256x256 seamless warm honey-oak bento wood grain overlay."""
    sz = 256
    n_low = _tile_noise_grid(sz, 8, 505)
    n_mid = _tile_noise_grid(sz, 24, 606)
    img = Image.new("RGBA", (sz, sz))
    px = img.load()
    for y in range(sz):
        for x in range(sz):
            # Horizontal wavy wood rings seamless in both X and Y
            u = x / sz
            v = y / sz
            warp = (n_low[y][x] - 0.5) * 2.6 + (n_mid[y][x] - 0.5) * 0.65
            rings = math.sin((v * 14.0 + warp * 0.45 + math.sin(u * math.tau) * 0.15) * math.tau)
            fine = math.sin((v * 42.0 + warp * 0.9) * math.tau) * 0.25
            grain = rings * 0.65 + fine + (n_mid[y][x] - 0.5) * 0.35
            if grain >= 0.0:
                a = int(min(255, grain * 36))
                px[x, y] = (255, 236, 200, a)
            else:
                a = int(min(255, (-grain) * 48))
                px[x, y] = (102, 58, 28, a)
    img.save(path, optimize=True)


def gen_gingham_cloth(path: str) -> None:
    """128x128 seamless cozy French bakery warm-apricot gingham cloth."""
    sz = 128
    half = sz // 2
    img = Image.new("RGBA", (sz, sz))
    px = img.load()
    for y in range(sz):
        for x in range(sz):
            in_x = (x % sz) < half
            in_y = (y % sz) < half
            # Subtle woven thread crosshatch
            weave = ((x + y) % 4 == 0)
            if in_x and in_y:
                # Intersection (richest warm apricot)
                a = 46 if weave else 38
                px[x, y] = (224, 138, 86, a)
            elif in_x or in_y:
                # Single stripe
                a = 24 if weave else 18
                px[x, y] = (232, 158, 108, a)
            else:
                # Cream woven gap
                a = 10 if weave else 0
                px[x, y] = (255, 250, 240, a)
    img.save(path, optimize=True)


def gen_warm_vignette(path: str) -> None:
    """256x256 soft radial vignette + warm center glow (used to add painterly stage depth)."""
    sz = 256
    img = Image.new("RGBA", (sz, sz))
    px = img.load()
    cx = (sz - 1) * 0.5
    cy = (sz - 1) * 0.5
    max_d = math.hypot(cx, cy)
    for y in range(sz):
        for x in range(sz):
            dx = (x - cx) / cx
            dy = (y - cy) / cy
            d = math.hypot(dx, dy)
            if d < 0.58:
                # Subtle warm sunlight center bloom
                t = (0.58 - d) / 0.58
                a = int(t * t * 30)
                px[x, y] = (255, 244, 214, a)
            else:
                # Soft warm cocoa edge vignette
                t = min(1.0, (d - 0.58) / 0.85)
                a = int(t * t * 92)
                px[x, y] = (64, 36, 22, a)
    img = img.filter(ImageFilter.GaussianBlur(radius=1.5))
    img.save(path, optimize=True)


def main() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    jobs = [
        ("tex_paper_grain.png", gen_paper_grain),
        ("tex_wood_grain.png", gen_wood_grain),
        ("tex_gingham_cloth.png", gen_gingham_cloth),
        ("tex_warm_vignette.png", gen_warm_vignette),
    ]
    total = 0
    for name, fn in jobs:
        p = os.path.join(OUT_DIR, name)
        fn(p)
        sz = os.path.getsize(p)
        total += sz
        print(f"[OK] {name:24s} | {sz / 1024:.1f} KB")
    print(f"Total micro-textures size: {total / 1024:.1f} KB")

    with open(os.path.join(OUT_DIR, "TEXTURE_LICENSE.md"), "w", encoding="utf-8") as f:
        f.write(
            "# Procedural Micro-Textures License (CC0-1.0)\n\n"
            "All textures in this directory (`tex_paper_grain.png`, `tex_wood_grain.png`,\n"
            "`tex_gingham_cloth.png`, `tex_warm_vignette.png`) are 100% procedurally generated\n"
            "by `tools/build_textures_v120.py` and dedicated to the public domain (CC0-1.0).\n"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
