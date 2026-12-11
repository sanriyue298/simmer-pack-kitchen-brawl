#!/usr/bin/env python3
"""Generate 4th Chef portrait: Ajiao (阿椒 · 爆炒川湘小当家) in matching
Japanese picture-book watercolor style (1024 -> 256 RGBA PNG, #4B2E20 cocoa ink).
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(r"D:\2 GAME\game\assets")
CHEFS = ROOT / "sprites" / "chefs"

COCOA = (75, 46, 32, 255)        # #4B2E20
COCOA_SOFT = (116, 78, 56, 255)  # #744E38
CREAM = (255, 246, 232, 255)
GOLD = (247, 198, 66, 255)
GOLD_HI = (255, 238, 152, 255)
CHILI_RED = (218, 62, 50, 255)
CHILI_BRIGHT = (238, 88, 62, 255)
CHILI_DEEP = (168, 38, 34, 255)
LEAF_GREEN = (98, 166, 68, 255)
HAIR_DARK = (72, 42, 34, 255)
HAIR_MID = (102, 56, 44, 255)
HAIR_HI = (158, 92, 68, 255)


def _add_watercolor_paper(im: Image.Image, strength: float = 0.032, seed: int = 204) -> Image.Image:
    arr = np.array(im, dtype=np.float32)
    rng = np.random.default_rng(seed)
    h, w, _ = arr.shape
    low = rng.normal(0.0, 1.0, (max(4, h // 12), max(4, w // 12))).astype(np.float32)
    low_im = Image.fromarray(((low * 0.25 + 0.5).clip(0, 1) * 255).astype(np.uint8)).resize(
        (w, h), Image.Resampling.BICUBIC
    )
    n = (np.array(low_im, dtype=np.float32) / 255.0 - 0.5) * 2.0
    mask = (arr[:, :, 3:4] > 20.0).astype(np.float32)
    delta = n[:, :, None] * 255.0 * strength * mask
    arr[:, :, :3] = np.clip(arr[:, :, :3] + delta, 0.0, 255.0)
    return Image.fromarray(arr.astype(np.uint8), mode="RGBA")


def _add_outer_cocoa_stroke(im: Image.Image, radius: int = 8, color=COCOA) -> Image.Image:
    alpha = im.split()[3]
    expanded = alpha.filter(ImageFilter.MaxFilter(radius * 2 + 1))
    expanded = expanded.filter(ImageFilter.GaussianBlur(1.4))
    arr_e = np.array(expanded, dtype=np.float32)
    arr_e = np.clip((arr_e - 85.0) * 3.0, 0.0, 255.0).astype(np.uint8)
    outline = Image.new("RGBA", im.size, (color[0], color[1], color[2], 0))
    outline.putalpha(Image.fromarray(arr_e, mode="L"))
    return Image.alpha_composite(outline, im)


def _radial_gradient_ellipse(
    size: tuple[int, int],
    bbox: tuple[int, int, int, int],
    col_center: tuple[int, int, int, int],
    col_edge: tuple[int, int, int, int],
    highlight_offset: tuple[float, float] = (-0.20, -0.22),
) -> Image.Image:
    w, h = size
    x0, y0, x1, y1 = bbox
    cx = (x0 + x1) * 0.5 + (x1 - x0) * highlight_offset[0]
    cy = (y0 + y1) * 0.5 + (y1 - y0) * highlight_offset[1]
    rx = max(1.0, (x1 - x0) * 0.55)
    ry = max(1.0, (y1 - y0) * 0.55)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    t = np.clip(d, 0.0, 1.0) ** 1.25
    c0 = np.array(col_center, dtype=np.float32)
    c1 = np.array(col_edge, dtype=np.float32)
    rgba = c0[None, None, :] * (1.0 - t[:, :, None]) + c1[None, None, :] * t[:, :, None]
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).ellipse(bbox, fill=255)
    rgba[:, :, 3] = np.minimum(rgba[:, :, 3], np.array(mask, dtype=np.float32))
    return Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), mode="RGBA")


def _draw_chili_charm(d: ImageDraw.ImageDraw, cx: float, cy: float, scale: float = 1.0, flip_x: float = 1.0) -> None:
    pts = [
        (0.55, -0.55),
        (0.76, 0.05),
        (0.28, 0.72),
        (-0.62, 0.80),
        (-0.18, 0.24),
        (0.10, -0.44),
    ]
    poly = [(cx + px * 58.0 * scale * flip_x, cy + py * 58.0 * scale) for px, py in pts]
    d.polygon(poly, fill=CHILI_BRIGHT, outline=COCOA, width=int(round(10 * scale)))
    # Tiny glossy chili highlight
    d.line(
        [
            (cx + 22.0 * scale * flip_x, cy - 10.0 * scale),
            (cx + 8.0 * scale * flip_x, cy + 20.0 * scale),
        ],
        fill=(255, 198, 174, 255),
        width=max(4, int(round(7 * scale))),
    )
    # Green chili calyx & curved stem
    d.line(
        [
            (cx + 16.0 * scale * flip_x, cy - 28.0 * scale),
            (cx + 38.0 * scale * flip_x, cy - 52.0 * scale),
        ],
        fill=LEAF_GREEN,
        width=max(5, int(round(10 * scale))),
    )
    d.ellipse(
        [
            cx + (14.0 * flip_x - 14.0) * scale,
            cy - 36.0 * scale,
            cx + (14.0 * flip_x + 14.0) * scale,
            cy - 12.0 * scale,
        ],
        fill=LEAF_GREEN,
        outline=COCOA,
        width=max(4, int(round(6 * scale))),
    )


def _finalize_256(hi_im: Image.Image, out_path: Path, max_dim: int = 220, seed: int = 204) -> dict[str, object]:
    hi_im = _add_watercolor_paper(hi_im, strength=0.032, seed=seed)
    arr = np.array(hi_im)
    ys, xs = np.where(arr[:, :, 3] > 12)
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = hi_im.crop((x0, y0, x1, y1))

    cw, ch = cropped.size
    scale = min(max_dim / float(cw), max_dim / float(ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    # Premultiplied Lanczos downsample -> zero white halo!
    c_arr = np.array(cropped, dtype=np.float32)
    a = c_arr[:, :, 3:4] / 255.0
    prem = np.concatenate([c_arr[:, :, :3] * a, c_arr[:, :, 3:4]], axis=2)
    rp = np.array(
        Image.fromarray(np.clip(prem, 0, 255).astype(np.uint8), mode="RGBA").resize(
            (nw, nh), Image.Resampling.LANCZOS
        ),
        dtype=np.float32,
    )
    ra = rp[:, :, 3:4]
    rgb = np.where(ra > 1.0, rp[:, :, :3] * (255.0 / np.maximum(ra, 1.0)), 0.0)
    final_rgba = np.concatenate([np.clip(rgb, 0, 255), np.clip(ra, 0, 255)], axis=2).astype(np.uint8)
    resized = Image.fromarray(final_rgba, mode="RGBA")

    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    ox = (256 - nw) // 2
    oy = (256 - nh) // 2
    canvas.alpha_composite(resized, (ox, oy))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, "PNG", optimize=True)

    check = np.array(canvas)
    corners = [int(check[0, 0, 3]), int(check[0, 255, 3]), int(check[255, 0, 3]), int(check[255, 255, 3])]
    opaque_pct = float((check[:, :, 3] > 20).mean() * 100.0)
    return {
        "path": str(out_path),
        "size": canvas.size,
        "corners_alpha": corners,
        "opaque_pct": round(opaque_pct, 2),
    }


def craft_chef_ajiao() -> dict[str, object]:
    """阿椒 · 爆炒川湘小当家"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Twin energetic Chinese odango buns behind head (wrapped in red-gold ribbons)
    for bx in (260, 764):
        d.ellipse([bx - 102, 232, bx + 102, 436], fill=HAIR_DARK, outline=COCOA, width=18)
        d.arc([bx - 76, 260, bx + 76, 392], start=200, end=330, fill=HAIR_HI, width=12)
        # Decorative red-gold bun cover & ribbon tails
        d.arc([bx - 104, 240, bx + 104, 428], start=125, end=235 if bx < 512 else 55, fill=CHILI_RED, width=22)
        d.ellipse([bx - 30, 396, bx + 30, 452], fill=GOLD, outline=COCOA, width=12)
        # Hanging red tassel ribbon
        sign = -1 if bx < 512 else 1
        d.polygon(
            [
                (bx + sign * 8, 444),
                (bx + sign * 54, 548),
                (bx + sign * 12, 566),
                (bx - sign * 18, 452),
            ],
            fill=CHILI_RED,
            outline=COCOA,
            width=12,
        )

    # Back hair volume
    d.ellipse([268, 286, 756, 650], fill=HAIR_DARK, outline=COCOA, width=18)

    # Sichuan-Hunan chef tangzhuang tunic (crimson & cream with golden frog-knot clasps)
    coat = [(214, 916), (258, 712), (386, 646), (638, 646), (766, 712), (810, 916)]
    d.polygon(coat, fill=CHILI_RED, outline=COCOA, width=18)
    # Warm cream inner apron / panel
    d.polygon([(352, 706), (672, 706), (710, 916), (314, 916)], fill=CREAM, outline=COCOA, width=14)
    # Crimson Mandarin mandarin collar + golden trim
    d.polygon([(392, 640), (512, 728), (632, 640), (602, 616), (422, 616)], fill=CHILI_DEEP, outline=COCOA, width=14)
    d.line([(406, 648), (512, 724), (618, 648)], fill=GOLD, width=12)
    # Traditional golden Chinese knot buttons down center chest
    for ky in (752, 816, 878):
        d.line([(468, ky), (556, ky)], fill=GOLD, width=12)
        d.ellipse([498, ky - 14, 526, ky + 14], fill=GOLD_HI, outline=COCOA, width=8)
    # Small flame-red pocket accent on apron
    d.polygon([(584, 788), (656, 788), (648, 862), (592, 862)], fill=CHILI_BRIGHT, outline=COCOA, width=10)

    # Neck & Ears
    d.rounded_rectangle([466, 610, 558, 716], radius=24, fill=(242, 198, 166, 255), outline=COCOA, width=16)
    for ex in (286, 738):
        d.ellipse([ex - 44, 466, ex + 44, 558], fill=(242, 198, 166, 255), outline=COCOA, width=16)
        d.ellipse([ex - 20, 492, ex + 20, 536], fill=(248, 148, 134, 185))

    # Warm storybook round head
    head = _radial_gradient_ellipse((S, S), (304, 314, 720, 678), (255, 236, 214, 255), (242, 198, 166, 255), (-0.18, -0.22))
    im = Image.alpha_composite(im, head)
    d = ImageDraw.Draw(im)
    d.ellipse([304, 314, 720, 678], outline=COCOA, width=18)

    # Rosy spicy-warm cheeks
    for bx in (384, 640):
        cheek = _radial_gradient_ellipse(
            (S, S), (bx - 54, 514, bx + 54, 580), (248, 128, 114, 195), (248, 128, 114, 0), (0.0, 0.0)
        )
        im = Image.alpha_composite(im, cheek)

    d = ImageDraw.Draw(im)
    # Confident fiery storybook eyes + expressive determined brows!
    for ex, side in [(420, -1), (604, 1)]:
        d.ellipse([ex - 30, 462, ex + 30, 532], fill=COCOA)
        # Warm amber-red iris glow at bottom
        d.pieslice([ex - 22, 482, ex + 22, 526], start=15, end=165, fill=(214, 88, 52, 255))
        # Big starry specular highlight
        d.ellipse([ex - 16, 474, ex + 6, 498], fill=(255, 255, 255, 255))
        d.ellipse([ex + 6, 504, ex + 17, 516], fill=(255, 238, 186, 255))
        # Perky angled eyebrow
        d.line(
            [(ex - 28 * side, 444), (ex + 30 * side, 432)],
            fill=COCOA,
            width=12,
        )

    # Tiny cute button nose
    d.arc([502, 522, 522, 540], start=20, end=160, fill=COCOA_SOFT, width=7)

    # Cheeky confident grin with cute tiny fang!
    d.pieslice([456, 546, 568, 622], start=0, end=180, fill=(228, 86, 82, 255), outline=COCOA, width=13)
    d.line([(456, 584), (568, 584)], fill=COCOA, width=13)
    d.ellipse([484, 592, 540, 616], fill=(248, 160, 152, 255))
    # Cute white fang triangle on right corner of smile
    d.polygon([(534, 584), (552, 584), (543, 602)], fill=(255, 252, 246, 255), outline=COCOA, width=5)

    # Spiky energetic bangs
    bangs = [
        (290, 480), (308, 344), (420, 294), (604, 294), (716, 344), (734, 480),
        (690, 412), (642, 456), (584, 384), (528, 448), (470, 380), (402, 454), (344, 404),
    ]
    d.polygon(bangs, fill=HAIR_MID, outline=COCOA, width=16)
    d.arc([362, 336, 478, 388], start=200, end=330, fill=HAIR_HI, width=12)
    d.arc([546, 336, 662, 388], start=210, end=340, fill=HAIR_HI, width=12)

    # Sichuan wok-master red & gold chef headband + miniature twin chili hairpins!
    d.rounded_rectangle([302, 286, 722, 366], radius=30, fill=CHILI_RED, outline=COCOA, width=16)
    d.rectangle([314, 314, 710, 342], fill=GOLD, outline=COCOA, width=8)

    # Central wok-flame golden crest badge on forehead
    flame_outer = [(512, 212), (562, 278), (548, 342), (512, 360), (476, 342), (462, 278)]
    d.polygon(flame_outer, fill=CHILI_BRIGHT, outline=COCOA, width=14)
    flame_inner = [(512, 252), (538, 300), (512, 338), (486, 300)]
    d.polygon(flame_inner, fill=GOLD_HI, outline=COCOA, width=8)

    # Adorable twin glossy red chili charms tucked beside her odango buns!
    _draw_chili_charm(d, 344, 268, scale=0.92, flip_x=-1.0)
    _draw_chili_charm(d, 680, 268, scale=0.92, flip_x=1.0)

    im = _add_outer_cocoa_stroke(im, radius=8)
    return _finalize_256(im, CHEFS / "ajiao.png", seed=204)


if __name__ == "__main__":
    info = craft_chef_ajiao()
    print("Crafted Ajiao portrait:", info)
