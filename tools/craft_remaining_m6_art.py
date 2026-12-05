#!/usr/bin/env python3
"""Craft & refine remaining M6 storybook watercolor assets (1024->256 RGBA, #4B2E20 cocoa ink):
- Touch-up: clean drawer text on star_spice_mill.png
- 3 legendary fusions: fortune_treasure_boat.png, michelin_codex.png, uji_berry_parfait.png
- 3 chef portraits: bobo.png, lulu.png, afu.png
- Branding: app_icon.png (512x512), app_icon_fg.png, app_icon_bg.png, boot_splash.png (720x1280)
"""

from __future__ import annotations

import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageFont

ROOT = Path(r"D:\2 GAME\game\assets")
DISHES = ROOT / "sprites" / "dishes"
CHEFS = ROOT / "sprites" / "chefs"
BRANDING = ROOT / "branding"

COCOA = (75, 46, 32, 255)        # #4B2E20
COCOA_SOFT = (116, 78, 56, 255)  # #744E38
CREAM = (255, 246, 232, 255)
CREAM_SH = (239, 215, 186, 255)
GOLD = (247, 198, 66, 255)
GOLD_HI = (255, 238, 152, 255)
GOLD_SH = (205, 138, 28, 255)


def _add_watercolor_paper(im: Image.Image, strength: float = 0.045, seed: int = 42) -> Image.Image:
    """Apply subtle warm paper watercolor grain only inside opaque pixels."""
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


def _add_outer_cocoa_stroke(im: Image.Image, radius: int = 12, color=COCOA) -> Image.Image:
    """Add a clean thick outer warm-cocoa outline around an RGBA composite."""
    alpha = im.split()[3]
    expanded = alpha.filter(ImageFilter.MaxFilter(radius * 2 + 1))
    expanded = expanded.filter(ImageFilter.GaussianBlur(1.4))
    arr_e = np.array(expanded, dtype=np.float32)
    arr_e = np.clip((arr_e - 85.0) * 3.0, 0.0, 255.0).astype(np.uint8)
    outline = Image.new("RGBA", im.size, (color[0], color[1], color[2], 0))
    outline.putalpha(Image.fromarray(arr_e, mode="L"))
    out = Image.alpha_composite(outline, im)
    return out


def _radial_gradient_ellipse(
    size: tuple[int, int],
    bbox: tuple[int, int, int, int],
    col_center: tuple[int, int, int, int],
    col_edge: tuple[int, int, int, int],
    highlight_offset: tuple[float, float] = (-0.22, -0.25),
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
    md = ImageDraw.Draw(mask)
    md.ellipse(bbox, fill=255)
    rgba[:, :, 3] = np.minimum(rgba[:, :, 3], np.array(mask, dtype=np.float32))
    return Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), mode="RGBA")


def _star_poly(cx: float, cy: float, r_out: float, r_in: float, pts: int = 5, rot: float = -math.pi / 2) -> list[tuple[float, float]]:
    out = []
    for i in range(pts * 2):
        r = r_out if i % 2 == 0 else r_in
        ang = rot + i * math.pi / pts
        out.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return out


def _finalize_256(hi_im: Image.Image, out_path: Path, max_dim: int = 220, seed: int = 42) -> dict[str, object]:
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

    # Premultiplied Lanczos downsample
    c_arr = np.array(cropped, dtype=np.float32)
    a = c_arr[:, :, 3:4] / 255.0
    prem = np.concatenate([c_arr[:, :, :3] * a, c_arr[:, :, 3:4]], axis=2)
    rp = np.array(
        Image.fromarray(np.clip(prem, 0, 255).astype(np.uint8), mode="RGBA").resize(
            (nw, nh), Image.Resampling.LANCZOS
        ),
        dtype=np.float32,
    )
    ra = rp[:, :, 3:4] / 255.0
    rgb = np.where(ra > 0.004, rp[:, :, :3] / np.maximum(ra, 0.004), 0.0)
    alpha = rp[:, :, 3]
    rgb[alpha < 4.0] = 0.0
    alpha[alpha < 4.0] = 0.0

    final = np.zeros((nh, nw, 4), dtype=np.uint8)
    final[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    final[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)

    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    ox = (256 - nw) // 2
    oy = (256 - nh) // 2
    canvas.paste(Image.fromarray(final, mode="RGBA"), (ox, oy))

    os.makedirs(out_path.parent, exist_ok=True)
    canvas.save(out_path, "PNG", optimize=True)
    fa = np.array(canvas)[:, :, 3]
    return {
        "name": out_path.name,
        "size": canvas.size,
        "bbox": (ox, oy, ox + nw - 1, oy + nh - 1),
        "corners": int(max(fa[0, 0], fa[0, -1], fa[-1, 0], fa[-1, -1])),
        "border": int(max(fa[0, :].max(), fa[-1, :].max(), fa[:, 0].max(), fa[:, -1].max())),
    }


# ---------------------------------------------------------------------------
# 1. Clean tiny English drawer text on star_spice_mill.png
# ---------------------------------------------------------------------------
def clean_star_spice_mill() -> None:
    p = DISHES / "star_spice_mill.png"
    im = Image.open(p).convert("RGBA")
    # Paint a matching warm watercolor brass-wood plaque over the tiny drawer text (around x:74..134, y:168..190)
    overlay = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    # Tilted wooden drawer plate covering the text seamlessly
    pts = [(75, 165), (125, 179), (123, 194), (73, 179)]
    d.polygon(pts, fill=(179, 128, 79, 255))
    # Subtle soft watercolor highlight strip & tiny golden star emblem
    d.line([(77, 168), (122, 181)], fill=(214, 166, 112, 200), width=2)
    star = _star_poly(100.0, 179.0, 6.2, 2.8, 5, -0.35)
    d.polygon(star, fill=(247, 206, 94, 255), outline=COCOA)
    # Soft feather mask on polygon edges so it blends cleanly into wood grain
    im = Image.alpha_composite(im, overlay)
    im.save(p, "PNG", optimize=True)


# ---------------------------------------------------------------------------
# 2. Three remaining legendary fusion dishes (1024x1024 storybook watercolor)
# ---------------------------------------------------------------------------
def craft_fortune_treasure_boat() -> dict[str, object]:
    """满福招财宝船 (lucky_taiyaki + fortune_cookie)"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # 1) Golden mast & red-gold lucky treasure sail behind the hull
    d.rounded_rectangle([466, 160, 502, 570], radius=14, fill=(176, 108, 56, 255), outline=COCOA, width=14)
    # Curved cream-gold treasure sail with vermilion festive bands
    sail = [
        (492, 195), (710, 232), (765, 345), (748, 488), (492, 505), (535, 360)
    ]
    d.polygon(sail, fill=(255, 241, 205, 255), outline=COCOA, width=16)
    # Red top & bottom silk stripes on sail
    d.polygon([(505, 224), (702, 256), (722, 296), (518, 272)], fill=(224, 78, 66, 255), outline=COCOA, width=8)
    d.polygon([(518, 434), (744, 424), (740, 464), (506, 476)], fill=(224, 78, 66, 255), outline=COCOA, width=8)
    # Golden star-coin crest on sail
    d.ellipse([580, 304, 686, 410], fill=GOLD, outline=COCOA, width=12)
    d.ellipse([600, 324, 666, 390], fill=GOLD_HI, outline=COCOA, width=7)
    d.rectangle([622, 346, 644, 368], fill=(224, 78, 66, 255), outline=COCOA, width=6)
    # Golden finial orb on top of mast
    d.ellipse([446, 128, 522, 204], fill=GOLD, outline=COCOA, width=14)
    d.ellipse([462, 142, 488, 168], fill=GOLD_HI)

    # 2) Heaping mound of golden coins inside the boat deck
    coin_centers = [
        (330, 535), (390, 515), (455, 500), (520, 495), (585, 505), (650, 520), (705, 540),
        (375, 560), (440, 550), (515, 548), (590, 552), (660, 560),
    ]
    for cx, cy in coin_centers:
        d.ellipse([cx - 46, cy - 30, cx + 46, cy + 30], fill=GOLD, outline=COCOA, width=10)
        d.ellipse([cx - 26, cy - 16, cx + 26, cy + 16], fill=GOLD_HI)
        d.rectangle([cx - 9, cy - 7, cx + 9, cy + 7], fill=GOLD_SH, outline=COCOA, width=4)

    # 3) Integrate hand-drawn lucky_taiyaki & fortune_cookie as hero treasures riding the boat!
    taiyaki = Image.open(DISHES / "lucky_taiyaki.png").convert("RGBA").resize((430, 430), Image.Resampling.LANCZOS)
    taiyaki = taiyaki.rotate(10, resample=Image.Resampling.BICUBIC, expand=True)
    im.alpha_composite(taiyaki, (165, 225))

    cookie = Image.open(DISHES / "fortune_cookie.png").convert("RGBA").resize((330, 330), Image.Resampling.LANCZOS)
    cookie = cookie.rotate(-12, resample=Image.Resampling.BICUBIC, expand=True)
    im.alpha_composite(cookie, (525, 365))

    # 4) Rich storybook curved wooden Takarabune hull in foreground
    d = ImageDraw.Draw(im)
    hull_outer = [
        (132, 522), (240, 578), (510, 598), (785, 574), (892, 515),
        (850, 690), (735, 795), (512, 838), (288, 798), (174, 692)
    ]
    d.polygon(hull_outer, fill=(198, 118, 56, 255), outline=COCOA, width=18)
    # Warm golden upper rail trim
    rail = [
        (146, 534), (248, 588), (512, 608), (776, 584), (878, 528),
        (864, 584), (766, 642), (512, 666), (258, 644), (160, 588)
    ]
    d.polygon(rail, fill=GOLD, outline=COCOA, width=14)
    # Crimson lacquer mid band
    mid_band = [
        (178, 616), (274, 666), (512, 688), (750, 664), (846, 614),
        (824, 686), (726, 744), (512, 770), (298, 746), (200, 688)
    ]
    d.polygon(mid_band, fill=(214, 72, 58, 255), outline=COCOA, width=12)
    # Golden wave crests & emblem on bow
    for bx in (310, 512, 714):
        d.ellipse([bx - 42, 680, bx + 42, 756], fill=GOLD, outline=COCOA, width=10)
        d.ellipse([bx - 22, 698, bx + 22, 738], fill=GOLD_HI)
    # Cute swirling golden prow ornament on left
    d.ellipse([108, 466, 206, 564], fill=GOLD, outline=COCOA, width=16)
    d.ellipse([130, 488, 184, 542], fill=GOLD_HI, outline=COCOA, width=8)
    # Soft cream sea-foam ruffle hugging base of hull
    for fx, fy, fr in [(270, 818, 48), (370, 840, 54), (485, 852, 58), (605, 845, 54), (715, 824, 48)]:
        d.ellipse([fx - fr, fy - fr * 0.65, fx + fr, fy + fr * 0.65], fill=(212, 238, 248, 255), outline=COCOA, width=12)
        d.ellipse([fx - fr * 0.6, fy - fr * 0.4, fx + fr * 0.4, fy + fr * 0.2], fill=(244, 252, 255, 255))

    im = _add_outer_cocoa_stroke(im, radius=10)
    return _finalize_256(im, DISHES / "fortune_treasure_boat.png", seed=101)


def craft_michelin_codex() -> dict[str, object]:
    """米其林黄金圣典 (golden_ladle + chef_grimoire)"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # 1) Warm golden radial halo medallion behind the grand tome (contained with crisp cocoa ring)
    d = ImageDraw.Draw(im)
    d.ellipse([195, 195, 829, 829], fill=(255, 232, 148, 255), outline=COCOA, width=16)
    d.ellipse([235, 235, 789, 789], fill=(255, 246, 206, 255), outline=(228, 166, 44, 255), width=10)
    # Decorative sunburst rays inside medallion
    for i in range(12):
        ang = i * math.pi / 6.0
        p1 = (512 + math.cos(ang - 0.08) * 265, 512 + math.sin(ang - 0.08) * 265)
        p2 = (512 + math.cos(ang + 0.08) * 265, 512 + math.sin(ang + 0.08) * 265)
        d.polygon([(512, 512), p1, p2], fill=(255, 218, 108, 180))

    # 2) Royal golden-crimson upgraded grimoire based on hand-drawn chef_grimoire
    book = Image.open(DISHES / "chef_grimoire.png").convert("RGBA").resize((700, 700), Image.Resampling.LANCZOS)
    # Shift violet cover gently toward regal burgundy-gold while keeping outline & gold corners intact!
    b_arr = np.array(book, dtype=np.float32)
    r, g, b, a = b_arr[:, :, 0], b_arr[:, :, 1], b_arr[:, :, 2], b_arr[:, :, 3]
    # Detect lavender/purple cover pixels (b > g and r > g)
    is_purple = (a > 80) & (b > g + 10) & (r > g + 6) & (r < 230)
    b_arr[is_purple, 0] = np.clip(r[is_purple] * 1.18 + 26.0, 0, 245)  # rich crimson-ruby
    b_arr[is_purple, 1] = np.clip(g[is_purple] * 0.56 + 12.0, 0, 140)
    b_arr[is_purple, 2] = np.clip(b[is_purple] * 0.48 + 10.0, 0, 120)
    book = Image.fromarray(b_arr.astype(np.uint8), mode="RGBA")
    im.alpha_composite(book, (130, 190))

    # 3) Three gleaming Michelin golden stars arcing over the top of the codex
    d = ImageDraw.Draw(im)
    for sx, sy, sr in [(335, 195, 58), (512, 138, 76), (689, 195, 58)]:
        d.polygon(_star_poly(sx, sy, sr, sr * 0.45), fill=GOLD, outline=COCOA, width=14)
        d.polygon(_star_poly(sx, sy - 4, sr * 0.62, sr * 0.28), fill=GOLD_HI)

    # 4) Gleaming ruby-studded golden_ladle crossing majestically over the tome
    ladle = Image.open(DISHES / "golden_ladle.png").convert("RGBA").resize((660, 660), Image.Resampling.LANCZOS)
    ladle = ladle.rotate(-14, resample=Image.Resampling.BICUBIC, expand=True)
    im.alpha_composite(ladle, (240, 210))

    # 5) Crimson wax ribbon bookmark & golden tassel seal at bottom-left
    d = ImageDraw.Draw(im)
    d.ellipse([210, 690, 326, 806], fill=(224, 62, 58, 255), outline=COCOA, width=14)
    d.polygon(_star_poly(268, 748, 36, 16), fill=GOLD_HI, outline=COCOA, width=6)

    im = _add_outer_cocoa_stroke(im, radius=10)
    return _finalize_256(im, DISHES / "michelin_codex.png", seed=102)


def craft_uji_berry_parfait() -> dict[str, object]:
    """和风宇治莓莓芭菲 (strawberry_mochi + matcha_foam)"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # 1) Crisp matcha wafer biscuit stick & golden fan cookie poking out the top-right
    wafer = [(578, 140), (632, 118), (748, 412), (694, 434)]
    d.polygon(wafer, fill=(138, 186, 84, 255), outline=COCOA, width=14)
    d.line([(606, 146), (712, 408)], fill=(192, 224, 136, 255), width=12)
    # Pink strawberry wafer stick on top-left
    wafer_l = [(356, 152), (404, 174), (318, 430), (270, 408)]
    d.polygon(wafer_l, fill=(244, 134, 156, 255), outline=COCOA, width=14)
    d.line([(376, 172), (304, 404)], fill=(255, 200, 212, 255), width=10)

    # 2) Tall scalloped parfait glass stem & pedestal base
    d.ellipse([336, 822, 688, 916], fill=(236, 246, 240, 255), outline=COCOA, width=16)
    d.ellipse([378, 838, 646, 892], fill=(255, 255, 255, 220))
    d.polygon([(466, 728), (558, 728), (578, 848), (446, 848)], fill=(228, 242, 234, 255), outline=COCOA, width=16)

    # 3) Parfait glass goblet body with delicious layered matcha + strawberry + cream bands!
    cup_pts = [(266, 374), (758, 374), (702, 642), (618, 756), (406, 756), (322, 642)]
    d.polygon(cup_pts, fill=(248, 252, 246, 255), outline=COCOA, width=18)

    # Layered fillings clipped inside goblet
    cup_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(cup_mask).polygon(
        [(282, 388), (742, 388), (688, 636), (608, 740), (416, 740), (336, 636)], fill=255
    )
    layers = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layers)
    # Bottom emerald Uji matcha jelly
    ld.rectangle([250, 628, 770, 760], fill=(116, 168, 66, 255))
    # Sweet strawberry compote layer
    ld.rectangle([250, 540, 770, 634], fill=(238, 118, 140, 255))
    # Fluffy vanilla cream layer with scalloped wave
    ld.rectangle([250, 468, 770, 546], fill=(255, 244, 224, 255))
    for wx in range(280, 760, 68):
        ld.ellipse([wx - 38, 524, wx + 38, 566], fill=(255, 244, 224, 255))
    # Rich Uji matcha pudding layer
    ld.rectangle([250, 382, 770, 476], fill=(138, 188, 78, 255))
    for wx in range(280, 760, 64):
        ld.ellipse([wx - 36, 456, wx + 36, 496], fill=(138, 188, 78, 255))
    # Little diced strawberry ruby chunks in strawberry layer
    for sx, sy in [(380, 582), (465, 594), (555, 578), (632, 596)]:
        ld.rounded_rectangle([sx - 24, sy - 18, sx + 24, sy + 18], radius=10, fill=(214, 52, 68, 255), outline=COCOA, width=6)
    # Glass specular highlight stripe
    ld.polygon([(318, 405), (366, 405), (418, 725), (382, 725)], fill=(255, 255, 255, 110))
    layers.putalpha(ImageChops.multiply(layers.split()[3], cup_mask))
    im = Image.alpha_composite(im, layers)

    # Re-draw crisp cocoa goblet rim
    d = ImageDraw.Draw(im)
    d.polygon(cup_pts, outline=COCOA, width=18)
    d.ellipse([264, 344, 760, 412], fill=(154, 202, 92, 255), outline=COCOA, width=16)

    # 4) Whipped cream crown + matcha dusting (inspired by matcha_foam) + hero strawberry_mochi on top!
    for cx, cy, cr in [(360, 344, 78), (462, 326, 92), (576, 332, 88), (664, 348, 74)]:
        d.ellipse([cx - cr, cy - cr * 0.72, cx + cr, cy + cr * 0.72], fill=(255, 250, 240, 255), outline=COCOA, width=14)
    # Matcha ice-cream scoop nestled on right
    scoop = _radial_gradient_ellipse(
        (S, S), (508, 204, 706, 396), (186, 224, 122, 255), (112, 164, 62, 255)
    )
    im = Image.alpha_composite(im, scoop)
    d = ImageDraw.Draw(im)
    d.ellipse([508, 204, 706, 396], outline=COCOA, width=15)

    # Hero hand-drawn strawberry_mochi crowned proudly on top-center-left!
    mochi = Image.open(DISHES / "strawberry_mochi.png").convert("RGBA").resize((390, 390), Image.Resampling.LANCZOS)
    im.alpha_composite(mochi, (256, 76))

    # Two glossy mint leaves tucked beside the scoop
    d = ImageDraw.Draw(im)
    d.polygon([(665, 242), (758, 198), (748, 272), (674, 276)], fill=(106, 178, 72, 255), outline=COCOA, width=12)
    d.line([(674, 258), (740, 226)], fill=(176, 224, 126, 255), width=6)

    im = _add_outer_cocoa_stroke(im, radius=9)
    return _finalize_256(im, DISHES / "uji_berry_parfait.png", seed=103)


# ---------------------------------------------------------------------------
# 3. Three charming Japanese picture-book chef bust portraits (1024->256 RGBA)
# ---------------------------------------------------------------------------
def _draw_chef_base_head(
    im: Image.Image,
    skin_hi: tuple[int, int, int, int],
    skin_sh: tuple[int, int, int, int],
    blush: tuple[int, int, int, int],
    eye_style: str = "happy",
) -> Image.Image:
    S = im.size[0]
    d = ImageDraw.Draw(im)
    # Neck
    d.rounded_rectangle([466, 610, 558, 718], radius=24, fill=skin_sh, outline=COCOA, width=16)
    # Ears
    for ex in (286, 738):
        d.ellipse([ex - 44, 466, ex + 44, 558], fill=skin_sh, outline=COCOA, width=16)
        d.ellipse([ex - 20, 492, ex + 20, 536], fill=blush)
    # Softly shaded round storybook head
    head = _radial_gradient_ellipse((S, S), (304, 314, 720, 678), skin_hi, skin_sh, (-0.18, -0.22))
    im = Image.alpha_composite(im, head)
    d = ImageDraw.Draw(im)
    d.ellipse([304, 314, 720, 678], outline=COCOA, width=18)

    # Rosy watercolor cheeks
    for bx in (386, 638):
        cheek = _radial_gradient_ellipse((S, S), (bx - 52, 514, bx + 52, 578), blush, (blush[0], blush[1], blush[2], 0), (0.0, 0.0))
        im = Image.alpha_composite(im, cheek)

    d = ImageDraw.Draw(im)
    # Expressive dark-cocoa storybook eyes
    if eye_style == "jolly":
        # Cheerful smiling crescent eyes (Afu!)
        for ex in (422, 602):
            d.arc([ex - 42, 462, ex + 42, 526], start=195, end=345, fill=COCOA, width=16)
        # Cute round smile with warm rosy tongue
        d.pieslice([456, 540, 568, 622], start=0, end=180, fill=(224, 96, 98, 255), outline=COCOA, width=14)
        d.line([(456, 581), (568, 581)], fill=COCOA, width=14)
    elif eye_style == "witch":
        # Sparkly big anime-storybook eyes with eyelashes (Lulu!)
        for ex, side in [(420, -1), (604, 1)]:
            d.ellipse([ex - 30, 462, ex + 30, 534], fill=COCOA)
            d.ellipse([ex - 16, 474, ex + 6, 498], fill=(255, 255, 255, 255))
            d.ellipse([ex + 4, 506, ex + 16, 518], fill=(255, 232, 238, 255))
            # Delicate outer lash flick
            lx = ex + side * 26
            d.line([(lx, 476), (lx + side * 18, 464)], fill=COCOA, width=11)
        # Sweet cat-like ":3" smile
        d.arc([476, 558, 514, 594], start=10, end=175, fill=COCOA, width=11)
        d.arc([510, 558, 548, 594], start=5, end=170, fill=COCOA, width=11)
    else:
        # Bright enthusiastic apprentice eyes (Bobo!)
        for ex in (420, 604):
            d.ellipse([ex - 28, 464, ex + 28, 530], fill=COCOA)
            d.ellipse([ex - 14, 476, ex + 6, 496], fill=(255, 255, 255, 255))
            d.ellipse([ex + 4, 506, ex + 15, 517], fill=(255, 240, 212, 255))
        # Wide cheerful open grin
        d.pieslice([462, 548, 562, 620], start=0, end=180, fill=(236, 112, 102, 255), outline=COCOA, width=13)
        d.line([(462, 584), (562, 584)], fill=COCOA, width=13)
        d.ellipse([488, 590, 536, 614], fill=(248, 166, 158, 255))

    # Tiny cute button nose
    d.arc([502, 520, 522, 538], start=20, end=160, fill=COCOA_SOFT, width=7)
    return im


def craft_chef_bobo() -> dict[str, object]:
    """波波 · 焦糖烘焙学徒"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Back caramel hair volume
    d.ellipse([264, 286, 760, 650], fill=(166, 98, 52, 255), outline=COCOA, width=18)

    # Cozy cream double-breasted baker coat & shoulders
    coat = [(222, 916), (262, 720), (390, 650), (634, 650), (762, 720), (802, 916)]
    d.polygon(coat, fill=(255, 246, 232, 255), outline=COCOA, width=18)
    # Caramel oven-mitt / apron straps
    d.polygon([(352, 672), (424, 672), (412, 912), (336, 912)], fill=(234, 128, 56, 255), outline=COCOA, width=12)
    d.polygon([(600, 672), (672, 672), (688, 912), (612, 912)], fill=(234, 128, 56, 255), outline=COCOA, width=12)
    # Double-breasted wooden buttons
    for bx in (462, 562):
        for by in (782, 854):
            d.ellipse([bx - 16, by - 16, bx + 16, by + 16], fill=(178, 108, 56, 255), outline=COCOA, width=9)

    # Warm orange baker neckerchief
    d.polygon([(384, 646), (512, 742), (640, 646), (598, 624), (426, 624)], fill=(242, 118, 44, 255), outline=COCOA, width=14)
    d.ellipse([484, 678, 540, 730], fill=(255, 164, 72, 255), outline=COCOA, width=12)

    # Head & face
    im = _draw_chef_base_head(im, (255, 234, 212, 255), (242, 198, 166, 255), (248, 152, 134, 185), "happy")
    d = ImageDraw.Draw(im)

    # Fluffy caramel bangs
    bangs = [
        (292, 468), (314, 344), (422, 294), (602, 294), (710, 344), (732, 468),
        (686, 408), (642, 450), (582, 386), (528, 444), (470, 384), (402, 446), (344, 402)
    ]
    d.polygon(bangs, fill=(182, 110, 58, 255), outline=COCOA, width=16)
    # Soft hair highlight arcs
    d.arc([364, 336, 476, 390], start=200, end=330, fill=(228, 166, 108, 255), width=12)
    d.arc([546, 336, 658, 390], start=210, end=340, fill=(228, 166, 108, 255), width=12)

    # Tall puffy storybook chef toque hat!
    for hx, hy, hr in [(378, 224, 102), (512, 178, 126), (646, 224, 102)]:
        d.ellipse([hx - hr, hy - hr, hx + hr, hy + hr], fill=(255, 250, 240, 255), outline=COCOA, width=16)
    # Fill inner puff seamlessly so no internal lines cross the center
    d.ellipse([320, 158, 704, 314], fill=(255, 250, 240, 255))
    # Subtle cream pleat lines
    d.line([(432, 194), (446, 294)], fill=(226, 206, 182, 255), width=10)
    d.line([(592, 194), (578, 294)], fill=(226, 206, 182, 255), width=10)
    # Hat band with warm caramel-flame stripe & cute flame emblem
    d.rounded_rectangle([326, 276, 698, 356], radius=24, fill=(255, 246, 232, 255), outline=COCOA, width=16)
    d.rectangle([334, 314, 690, 344], fill=(238, 124, 48, 255), outline=COCOA, width=10)
    # Flame crest badge on hat
    flame = [(512, 236), (546, 286), (534, 326), (512, 338), (490, 326), (478, 286)]
    d.polygon(flame, fill=(246, 124, 42, 255), outline=COCOA, width=12)
    d.polygon([(512, 268), (528, 302), (512, 322), (496, 302)], fill=(255, 222, 108, 255))

    im = _add_outer_cocoa_stroke(im, radius=8)
    return _finalize_256(im, CHEFS / "bobo.png", seed=201)


def craft_chef_lulu() -> dict[str, object]:
    """露露 · 甜点护盾魔女"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Soft wavy pastel strawberry-pink back hair
    d.ellipse([236, 304, 788, 724], fill=(236, 128, 162, 255), outline=COCOA, width=18)
    # Cute curled side hair puffs
    d.ellipse([212, 520, 370, 696], fill=(236, 128, 162, 255), outline=COCOA, width=16)
    d.ellipse([654, 520, 812, 696], fill=(236, 128, 162, 255), outline=COCOA, width=16)

    # Pastry witch dress & ruffled cream apron
    dress = [(222, 916), (274, 718), (394, 650), (630, 650), (750, 718), (802, 916)]
    d.polygon(dress, fill=(236, 118, 156, 255), outline=COCOA, width=18)
    apron = [(350, 704), (674, 704), (712, 916), (312, 916)]
    d.polygon(apron, fill=(255, 248, 238, 255), outline=COCOA, width=14)
    # Scalloped cream collar & golden star brooch
    for cx in (418, 466, 512, 558, 606):
        d.ellipse([cx - 34, 646, cx + 34, 712], fill=(255, 248, 238, 255), outline=COCOA, width=12)
    d.polygon(_star_poly(512, 702, 42, 19), fill=GOLD, outline=COCOA, width=10)
    d.polygon(_star_poly(512, 700, 22, 10), fill=GOLD_HI)

    # Head & sweet witch face
    im = _draw_chef_base_head(im, (255, 238, 224, 255), (246, 206, 186, 255), (250, 140, 168, 190), "witch")
    d = ImageDraw.Draw(im)

    # Strawberry-pink fluffy bangs
    bangs = [
        (288, 496), (304, 348), (420, 302), (604, 302), (720, 348), (736, 496),
        (686, 422), (638, 456), (574, 392), (512, 444), (450, 392), (386, 456), (338, 422)
    ]
    d.polygon(bangs, fill=(244, 144, 174, 255), outline=COCOA, width=16)
    d.arc([374, 344, 488, 394], start=200, end=330, fill=(255, 208, 224, 255), width=12)
    d.arc([536, 344, 650, 394], start=210, end=340, fill=(255, 208, 224, 255), width=12)

    # Adorable tilted pastry-witch hat (creamy frosting brim + berry pointed crown)
    d.ellipse([212, 266, 812, 392], fill=(255, 244, 232, 255), outline=COCOA, width=18)
    # Pointed whimsical witch crown curving right
    crown = [
        (334, 326), (410, 188), (540, 102), (674, 134), (620, 184), (662, 256), (690, 326)
    ]
    d.polygon(crown, fill=(232, 104, 146, 255), outline=COCOA, width=18)
    # Cream frosting ribbon around hat base
    d.rounded_rectangle([324, 286, 700, 344], radius=24, fill=(255, 248, 236, 255), outline=COCOA, width=14)
    # Glossy ruby strawberry charm tucked onto hat band!
    d.polygon([(380, 246), (434, 254), (424, 316), (392, 324), (366, 286)], fill=(228, 56, 74, 255), outline=COCOA, width=12)
    d.polygon([(384, 232), (420, 226), (432, 254), (376, 252)], fill=(112, 178, 68, 255), outline=COCOA, width=10)
    # Tiny dangling gold star at hat tip
    d.polygon(_star_poly(676, 152, 38, 17), fill=GOLD, outline=COCOA, width=10)

    im = _add_outer_cocoa_stroke(im, radius=8)
    return _finalize_256(im, CHEFS / "lulu.png", seed=202)


def craft_chef_afu() -> dict[str, object]:
    """阿福 · 招财金牌掌柜"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Warm dark-chestnut hair
    d.ellipse([278, 282, 746, 610], fill=(104, 64, 44, 255), outline=COCOA, width=18)

    # Festive cream-and-gold shopkeeper happi jacket with vermilion collar
    coat = [(210, 916), (254, 712), (384, 646), (640, 646), (770, 712), (814, 916)]
    d.polygon(coat, fill=(255, 245, 218, 255), outline=COCOA, width=18)
    # Festive vermilion-gold collar V-lapels
    d.polygon([(378, 650), (452, 650), (546, 916), (458, 916)], fill=(220, 74, 58, 255), outline=COCOA, width=14)
    d.polygon([(646, 650), (572, 650), (478, 916), (566, 916)], fill=(220, 74, 58, 255), outline=COCOA, width=14)
    # Golden lucky apron bib
    d.polygon([(366, 756), (658, 756), (690, 916), (334, 916)], fill=GOLD, outline=COCOA, width=14)
    # Lucky golden coin medallion on chest
    d.ellipse([458, 782, 566, 890], fill=GOLD_HI, outline=COCOA, width=12)
    d.rectangle([494, 818, 530, 854], fill=(220, 74, 58, 255), outline=COCOA, width=8)

    # Jolly face
    im = _draw_chef_base_head(im, (255, 232, 206, 255), (242, 196, 160, 255), (246, 138, 122, 195), "jolly")
    d = ImageDraw.Draw(im)

    # Neat chestnut side hair tufts
    d.polygon([(292, 466), (308, 360), (402, 344), (354, 434)], fill=(104, 64, 44, 255), outline=COCOA, width=14)
    d.polygon([(732, 466), (716, 360), (622, 344), (670, 434)], fill=(104, 64, 44, 255), outline=COCOA, width=14)

    # Cute round shopkeeper chef cap + festive red-and-gold hachimaki headband!
    d.ellipse([322, 168, 702, 370], fill=(255, 248, 232, 255), outline=COCOA, width=18)
    # Golden brocade cap dome accent
    d.arc([346, 192, 678, 346], start=195, end=345, fill=GOLD, width=18)
    # Twisted red-and-gold hachimaki headband across forehead
    d.rounded_rectangle([296, 312, 728, 386], radius=32, fill=(224, 72, 58, 255), outline=COCOA, width=16)
    for sx in range(340, 690, 68):
        d.line([(sx, 318), (sx + 28, 380)], fill=GOLD, width=14)
    # Big gleaming lucky golden coin crest centered on headband
    d.ellipse([444, 272, 580, 408], fill=GOLD, outline=COCOA, width=16)
    d.ellipse([468, 296, 556, 384], fill=GOLD_HI, outline=COCOA, width=8)
    d.rectangle([496, 324, 528, 356], fill=(224, 72, 58, 255), outline=COCOA, width=8)
    # Cute knotted headband ribbon tails fluttering on right
    d.polygon([(714, 336), (824, 294), (802, 358), (718, 376)], fill=(224, 72, 58, 255), outline=COCOA, width=14)
    d.polygon([(718, 362), (832, 388), (796, 444), (710, 392)], fill=GOLD, outline=COCOA, width=14)

    im = _add_outer_cocoa_stroke(im, radius=8)
    return _finalize_256(im, CHEFS / "afu.png", seed=203)


# ---------------------------------------------------------------------------
# 4. App Icon (512x512 + Adaptive FG/BG) & Boot Splash (720x1280)
# ---------------------------------------------------------------------------
def craft_branding() -> None:
    os.makedirs(BRANDING, exist_ok=True)

    # A) Warm caramel-cream sunburst background (512x512)
    def make_sunburst(sz: int) -> Image.Image:
        yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
        cx = cy = sz * 0.5
        dx = xx - cx
        dy = yy - cy
        dist = np.sqrt(dx * dx + dy * dy) / (sz * 0.72)
        ang = np.arctan2(dy, dx)
        ray = (np.sin(ang * 12.0) * 0.5 + 0.5) > 0.5
        c_in = np.array([255.0, 236.0, 186.0])
        c_out = np.array([234.0, 146.0, 68.0])
        t = np.clip(dist, 0.0, 1.0) ** 0.9
        base = c_in[None, None, :] * (1.0 - t[:, :, None]) + c_out[None, None, :] * t[:, :, None]
        base[ray] = np.clip(base[ray] + np.array([14.0, 10.0, 4.0]), 0, 255)
        rgba = np.concatenate([base, np.full((sz, sz, 1), 255.0)], axis=2)
        return Image.fromarray(rgba.astype(np.uint8), mode="RGBA")

    # Adaptive background (432x432)
    bg_432 = make_sunburst(432)
    bg_432.save(BRANDING / "app_icon_bg.png", "PNG", optimize=True)

    # Hero foreground composition: warm golden bento frame + Molten Butter Oven + Berry Cloud Sundae + Golden Star
    def compose_icon_fg(sz: int, pad_ratio: float = 0.14) -> Image.Image:
        im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        m = int(sz * pad_ratio)
        # Cozy wooden bento box tray tilted subtly in center
        box = [m, m + int(sz * 0.06), sz - m, sz - m]
        d.rounded_rectangle(box, radius=int(sz * 0.14), fill=(214, 152, 92, 255), outline=COCOA, width=max(8, sz // 36))
        inner = [box[0] + int(sz * 0.045), box[1] + int(sz * 0.045), box[2] - int(sz * 0.045), box[3] - int(sz * 0.045)]
        d.rounded_rectangle(inner, radius=int(sz * 0.10), fill=(255, 245, 224, 255), outline=COCOA, width=max(6, sz // 52))
        # Soft bento grid lines inside
        midx = (inner[0] + inner[2]) // 2
        midy = (inner[1] + inner[3]) // 2
        d.line([(midx, inner[1] + 10), (midx, inner[3] - 10)], fill=(232, 204, 166, 255), width=max(4, sz // 80))
        d.line([(inner[0] + 10, midy), (inner[2] - 10, midy)], fill=(232, 204, 166, 255), width=max(4, sz // 80))

        # Place two signature legendary dishes popping out of the bento tray!
        oven = Image.open(DISHES / "molten_butter_oven.png").convert("RGBA")
        sundae = Image.open(DISHES / "berry_cloud_sundae.png").convert("RGBA")
        palace = Image.open(DISHES / "royal_gold_palace.png").convert("RGBA")

        s_big = int(sz * 0.48)
        s_mid = int(sz * 0.42)
        im.alpha_composite(palace.resize((s_mid, s_mid), Image.Resampling.LANCZOS), (int(sz * 0.46), int(sz * 0.14)))
        im.alpha_composite(sundae.resize((s_mid, s_mid), Image.Resampling.LANCZOS), (int(sz * 0.10), int(sz * 0.18)))
        im.alpha_composite(oven.resize((s_big, s_big), Image.Resampling.LANCZOS), (int(sz * 0.25), int(sz * 0.34)))

        # Shining legendary golden star crest at top-center
        d = ImageDraw.Draw(im)
        st = _star_poly(sz * 0.50, sz * 0.16, sz * 0.11, sz * 0.05)
        d.polygon(st, fill=GOLD, outline=COCOA, width=max(6, sz // 56))
        d.polygon(_star_poly(sz * 0.50, sz * 0.155, sz * 0.062, sz * 0.028), fill=GOLD_HI)
        return im

    fg_432 = compose_icon_fg(432, pad_ratio=0.19)  # Android adaptive safe zone
    fg_432.save(BRANDING / "app_icon_fg.png", "PNG", optimize=True)

    # Full 512x512 app icon (sunburst + warm cocoa inner frame + foreground)
    icon_512 = make_sunburst(512)
    fg_512 = compose_icon_fg(512, pad_ratio=0.11)
    icon_512 = Image.alpha_composite(icon_512, fg_512)
    d = ImageDraw.Draw(icon_512)
    d.rounded_rectangle([10, 10, 501, 501], radius=88, outline=COCOA, width=14)
    icon_512.convert("RGBA").save(BRANDING / "app_icon.png", "PNG", optimize=True)

    # B) Vertical 720x1280 Storybook Boot Splash
    splash = Image.open(ROOT / "sprites" / "bg_kitchen.png").convert("RGBA").resize((720, 1280), Image.Resampling.LANCZOS)
    d = ImageDraw.Draw(splash)
    # Warm center glow card
    d.rounded_rectangle([86, 268, 634, 960], radius=40, fill=(255, 248, 236, 236), outline=COCOA, width=8)
    d.rounded_rectangle([102, 284, 618, 944], radius=32, outline=GOLD, width=4)

    # Emblem icon in center of splash
    emblem = icon_512.resize((300, 300), Image.Resampling.LANCZOS)
    # Soft rounded mask on emblem
    emask = Image.new("L", (300, 300), 0)
    ImageDraw.Draw(emask).rounded_rectangle([0, 0, 299, 299], radius=54, fill=255)
    emblem.putalpha(ImageChops.multiply(emblem.split()[3], emask))
    splash.alpha_composite(emblem, (210, 342))

    # Three mini chef portraits smiling underneath
    for idx, cid in enumerate(["bobo", "lulu", "afu"]):
        c_im = Image.open(CHEFS / f"{cid}.png").convert("RGBA").resize((124, 124), Image.Resampling.LANCZOS)
        cx = 166 + idx * 194
        d.ellipse([cx - 64, 668, cx + 64, 796], fill=(255, 240, 214, 255), outline=COCOA, width=5)
        splash.alpha_composite(c_im, (cx - 62, 670))

    # Title typography using system Chinese bold font
    try:
        f_title = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 56)
        f_sub = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 26)
        f_tag = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 22)
    except Exception:
        f_title = f_sub = f_tag = ImageFont.load_default()

    d = ImageDraw.Draw(splash)
    d.text((360, 840), "咕嘟便当 2.0", fill=COCOA, font=f_title, anchor="mm")
    d.text((360, 898), "SIMMER PACK · KITCHEN BRAWL", fill=(184, 102, 44, 255), font=f_sub, anchor="mm")
    d.text((360, 1025), "正在预热烤箱与准备便当格...", fill=COCOA_SOFT, font=f_tag, anchor="mm")

    splash.convert("RGB").save(BRANDING / "boot_splash.png", "PNG", optimize=True)


def main() -> None:
    clean_star_spice_mill()
    print("Cleaned star_spice_mill.png")
    print(craft_fortune_treasure_boat())
    print(craft_michelin_codex())
    print(craft_uji_berry_parfait())
    print(craft_chef_bobo())
    print(craft_chef_lulu())
    print(craft_chef_afu())
    craft_branding()
    print("Crafted branding assets (app_icon, adaptive fg/bg, boot_splash)")


if __name__ == "__main__":
    main()
