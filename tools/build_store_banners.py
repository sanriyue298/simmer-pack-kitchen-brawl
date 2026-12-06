#!/usr/bin/env python3
"""Generate TapTap 1920x1080 Banner & Google Play 1024x500 Feature Graphic in storybook bakery style."""

from __future__ import annotations

import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ASSETS = Path(r"D:\2 GAME\game\assets")
DISHES = ASSETS / "sprites" / "dishes"
CHEFS = ASSETS / "sprites" / "chefs"
CUSTS = ASSETS / "sprites" / "customers"
BRANDING = ASSETS / "branding"
OUT_DIR = Path(r"D:\2 GAME\build\store_assets")

COCOA = (75, 46, 32, 255)
COCOA_DARK = (56, 32, 20, 255)
COCOA_MID = (116, 78, 56, 255)
CREAM = (255, 248, 236, 255)
GOLD = (247, 198, 66, 255)
GOLD_HI = (255, 238, 152, 255)
ORANGE = (234, 126, 52, 255)


def _star_poly(cx: float, cy: float, r_out: float, r_in: float, pts: int = 5) -> list[tuple[float, float]]:
    out = []
    for i in range(pts * 2):
        r = r_out if i % 2 == 0 else r_in
        ang = -math.pi / 2 + i * math.pi / pts
        out.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return out


def _make_warm_backdrop(w: int, h: int) -> Image.Image:
    # Sunburst + warm bakery gingham top/bottom strips
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = w * 0.50, h * 0.48
    dx = (xx - cx) / (w * 0.62)
    dy = (yy - cy) / (h * 0.72)
    dist = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(yy - cy, xx - cx)
    rays = np.sin(ang * 16.0) * 0.5 + 0.5
    c_in = np.array([255.0, 246.0, 224.0])
    c_out = np.array([248.0, 206.0, 148.0])
    t = np.clip(dist, 0.0, 1.0) ** 0.92
    rgb = c_in[None, None, :] * (1.0 - t[:, :, None]) + c_out[None, None, :] * t[:, :, None]
    rgb += (rays[:, :, None] * 10.0) * (1.0 - np.clip(dist, 0.0, 1.0)[:, :, None] * 0.4)

    # Cozy gingham check strips at top and bottom
    strip_h = max(24, int(h * 0.055))
    cell = max(18, strip_h // 2)
    gx = (xx.astype(np.int32) // cell) % 2
    gy = (yy.astype(np.int32) // cell) % 2
    gingham = np.where((gx + gy) == 0, 0, np.where((gx + gy) == 1, 1, 2))
    pal = np.array([[255.0, 246.0, 232.0], [248.0, 214.0, 182.0], [238.0, 184.0, 142.0]])
    g_rgb = pal[gingham]
    top_m = yy < strip_h
    bot_m = yy >= (h - strip_h)
    rgb[top_m] = g_rgb[top_m]
    rgb[bot_m] = g_rgb[bot_m]

    rgba = np.concatenate([np.clip(rgb, 0, 255), np.full((h, w, 1), 255.0)], axis=2)
    im = Image.fromarray(rgba.astype(np.uint8), mode="RGBA")
    d = ImageDraw.Draw(im)
    d.line([(0, strip_h), (w, strip_h)], fill=COCOA, width=max(3, h // 240))
    d.line([(0, h - strip_h), (w, h - strip_h)], fill=COCOA, width=max(3, h // 240))
    return im


def _paste_shadowed(base: Image.Image, fg: Image.Image, xy: tuple[int, int], shadow_offset=(8, 12), shadow_alpha=95) -> None:
    alpha = fg.split()[3]
    sh = Image.new("RGBA", fg.size, (56, 32, 20, 0))
    sh_a = alpha.point(lambda p: int(p * (shadow_alpha / 255.0)))
    sh.putalpha(sh_a)
    sh = sh.filter(ImageFilter.GaussianBlur(8))
    base.alpha_composite(sh, (xy[0] + shadow_offset[0], xy[1] + shadow_offset[1]))
    base.alpha_composite(fg, xy)


def _draw_text_outlined(
    draw: ImageDraw.ImageDraw,
    xy: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int],
    stroke_w: int = 8,
    anchor: str = "mm",
) -> None:
    draw.text(xy, text, font=font, fill=fill, anchor=anchor, stroke_width=stroke_w, stroke_fill=outline)


def build_banner_1920x1080() -> Path:
    W, H = 1920, 1080
    im = _make_warm_backdrop(W, H)
    d = ImageDraw.Draw(im)

    # Cozy wooden bakery counter bar across lower third
    d.rounded_rectangle([60, 748, W - 60, 976], radius=36, fill=(238, 200, 152, 240), outline=COCOA, width=7)
    d.rounded_rectangle([78, 762, W - 78, 792], radius=16, fill=(255, 236, 206, 230))

    # Left side: 3 charming chef portraits in golden storybook medallions
    chef_specs = [
        ("bobo", 215, 360, 118, (238, 134, 62, 255)),
        ("lulu", 390, 565, 112, (232, 108, 148, 255)),
        ("afu", 195, 650, 108, (236, 174, 42, 255)),
    ]
    for cid, cx, cy, r, ring_col in chef_specs:
        d.ellipse([cx - r - 12, cy - r - 12, cx + r + 12, cy + r + 12], fill=(ring_col[0], ring_col[1], ring_col[2], 70))
        d.ellipse([cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6], fill=CREAM, outline=COCOA, width=8)
        d.ellipse([cx - r + 4, cy - r + 4, cx + r - 4, cy + r - 4], fill=(255, 242, 222, 255), outline=ring_col, width=5)
        c_im = Image.open(CHEFS / f"{cid}.png").convert("RGBA").resize((int(r * 1.92), int(r * 1.92)), Image.Resampling.LANCZOS)
        cmask = Image.new("L", c_im.size, 0)
        ImageDraw.Draw(cmask).ellipse([4, 4, c_im.size[0] - 5, c_im.size[1] - 5], fill=255)
        c_im.putalpha(ImageChops.multiply(c_im.split()[3], cmask))
        im.alpha_composite(c_im, (cx - c_im.size[0] // 2, cy - c_im.size[1] // 2))
        d = ImageDraw.Draw(im)
        d.ellipse([cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6], outline=COCOA, width=8)

    # Right side: Iconic Bosses (Ember Dragon + Sweet Cat Boss + Cake Dragon Boss!)
    cake_boss = Image.open(CUSTS / "cake_dragon_boss.png").convert("RGBA").resize((330, 330), Image.Resampling.LANCZOS)
    ember_boss = Image.open(CUSTS / "ember_dragon_boss.png").convert("RGBA").resize((310, 310), Image.Resampling.LANCZOS)
    cat_boss = Image.open(CUSTS / "sweet_cat_boss.png").convert("RGBA").resize((240, 240), Image.Resampling.LANCZOS)
    _paste_shadowed(im, cake_boss, (1530, 165))
    _paste_shadowed(im, ember_boss, (1395, 420))
    _paste_shadowed(im, cat_boss, (1630, 515))

    # Center Hero Crest: Pure storybook title matching TapTap game name (no app icon, no extra bullet pills)
    d = ImageDraw.Draw(im)
    card = [550, 210, 1370, 560]
    d.rounded_rectangle([card[0] + 10, card[1] + 14, card[2] + 10, card[3] + 14], radius=52, fill=(75, 46, 32, 62))
    d.rounded_rectangle(card, radius=52, fill=(255, 249, 238, 248), outline=COCOA, width=9)
    d.rounded_rectangle([card[0] + 16, card[1] + 16, card[2] - 16, card[3] - 16], radius=38, outline=GOLD, width=5)

    # Decorative golden crown emblem above title
    d.polygon(_star_poly(960, 272, 34, 15), fill=GOLD, outline=COCOA, width=4)
    d.polygon(_star_poly(960, 272, 18, 8), fill=GOLD_HI)
    d.polygon(_star_poly(886, 282, 18, 8), fill=GOLD, outline=COCOA, width=3)
    d.polygon(_star_poly(1034, 282, 18, 8), fill=GOLD, outline=COCOA, width=3)

    # Fonts (single title matching TapTap store title exactly, no extra subtitle)
    f_title = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 138)

    d = ImageDraw.Draw(im)
    _draw_text_outlined(d, (960, 424), "咕嘟便当", f_title, (242, 126, 44, 255), COCOA, stroke_w=13)

    # Bottom wooden counter: 6 gleaming legendary dishes showcased cleanly without extra caption text
    showcase = [
        "molten_butter_oven",
        "caramel_mille_feuille",
        "berry_cloud_sundae",
        "royal_gold_palace",
        "inferno_chili_wok",
        "kyoto_matcha_cup",
    ]
    slot_w = 278
    start_x = (W - slot_w * len(showcase)) // 2
    for idx, did in enumerate(showcase):
        cx = start_x + idx * slot_w + slot_w // 2
        cy = 842
        # Golden legendary halo card on counter
        d.rounded_rectangle([cx - 118, cy - 116, cx + 118, cy + 114], radius=28, fill=(255, 246, 212, 245), outline=GOLD, width=6)
        d.rounded_rectangle([cx - 122, cy - 120, cx + 122, cy + 118], radius=30, outline=COCOA, width=5)
        dish = Image.open(DISHES / f"{did}.png").convert("RGBA").resize((198, 198), Image.Resampling.LANCZOS)
        _paste_shadowed(im, dish, (cx - 99, cy - 99), (4, 7), 72)
        d = ImageDraw.Draw(im)

    # Decorative golden stars sparkling in corners
    for sx, sy, sr in [(485, 165, 28), (1440, 155, 30), (495, 420, 20), (1425, 365, 22)]:
        d.polygon(_star_poly(sx, sy, sr, sr * 0.45), fill=GOLD, outline=COCOA, width=4)
        d.polygon(_star_poly(sx, sy, sr * 0.55, sr * 0.25), fill=GOLD_HI)

    os.makedirs(OUT_DIR, exist_ok=True)
    out = OUT_DIR / "taptap_banner_1920x1080.png"
    im.convert("RGB").save(out, "PNG", optimize=True)
    return out


def build_gplay_feature_1024x500(banner_path: Path) -> Path:
    im = Image.open(banner_path).convert("RGB")
    # Crop vertically centered band & resize to crisp 1024x500 for Google Play Feature Graphic
    w, h = im.size
    target_ratio = 1024.0 / 500.0
    crop_h = int(round(w / target_ratio))
    y0 = max(0, (h - crop_h) // 2 - 20)
    cropped = im.crop((0, y0, w, min(h, y0 + crop_h))).resize((1024, 500), Image.Resampling.LANCZOS)
    out = OUT_DIR / "gplay_feature_1024x500.png"
    cropped.save(out, "PNG", optimize=True)
    return out


def build_square_promo_1440() -> Path:
    W, H = 1440, 1440
    im = _make_warm_backdrop(W, H)
    d = ImageDraw.Draw(im)

    # Cozy wooden bakery counter bar at bottom
    d.rounded_rectangle([54, 1020, W - 54, 1300], radius=38, fill=(238, 200, 152, 240), outline=COCOA, width=8)
    d.rounded_rectangle([72, 1036, W - 72, 1068], radius=16, fill=(255, 236, 206, 230))

    # Top Center Hero Crest: Exact TapTap game title only (zero app icon, zero extra captions)
    card = [220, 150, 1220, 505]
    d.rounded_rectangle([card[0] + 10, card[1] + 14, card[2] + 10, card[3] + 14], radius=52, fill=(75, 46, 32, 62))
    d.rounded_rectangle(card, radius=52, fill=(255, 249, 238, 248), outline=COCOA, width=9)
    d.rounded_rectangle([card[0] + 16, card[1] + 16, card[2] - 16, card[3] - 16], radius=38, outline=GOLD, width=5)

    d.polygon(_star_poly(720, 214, 34, 15), fill=GOLD, outline=COCOA, width=4)
    d.polygon(_star_poly(720, 214, 18, 8), fill=GOLD_HI)
    d.polygon(_star_poly(642, 224, 18, 8), fill=GOLD, outline=COCOA, width=3)
    d.polygon(_star_poly(798, 224, 18, 8), fill=GOLD, outline=COCOA, width=3)

    f_title = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 150)
    _draw_text_outlined(d, (720, 372), "咕嘟便当", f_title, (242, 126, 44, 255), COCOA, stroke_w=14)

    # Middle row: 3 Chefs on left + 3 Foodie Bosses on right
    chef_specs = [
        ("bobo", 230, 725, 118, (238, 134, 62, 255)),
        ("lulu", 475, 785, 108, (232, 108, 148, 255)),
        ("afu", 250, 955, 96, (236, 174, 42, 255)),
    ]
    for cid, cx, cy, r, ring_col in chef_specs:
        d.ellipse([cx - r - 12, cy - r - 12, cx + r + 12, cy + r + 12], fill=(ring_col[0], ring_col[1], ring_col[2], 70))
        d.ellipse([cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6], fill=CREAM, outline=COCOA, width=8)
        d.ellipse([cx - r + 4, cy - r + 4, cx + r - 4, cy + r - 4], fill=(255, 242, 222, 255), outline=ring_col, width=5)
        c_im = Image.open(CHEFS / f"{cid}.png").convert("RGBA").resize((int(r * 1.92), int(r * 1.92)), Image.Resampling.LANCZOS)
        cmask = Image.new("L", c_im.size, 0)
        ImageDraw.Draw(cmask).ellipse([4, 4, c_im.size[0] - 5, c_im.size[1] - 5], fill=255)
        c_im.putalpha(ImageChops.multiply(c_im.split()[3], cmask))
        im.alpha_composite(c_im, (cx - c_im.size[0] // 2, cy - c_im.size[1] // 2))
        d = ImageDraw.Draw(im)
        d.ellipse([cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6], outline=COCOA, width=8)

    cake_boss = Image.open(CUSTS / "cake_dragon_boss.png").convert("RGBA").resize((330, 330), Image.Resampling.LANCZOS)
    ember_boss = Image.open(CUSTS / "ember_dragon_boss.png").convert("RGBA").resize((300, 300), Image.Resampling.LANCZOS)
    cat_boss = Image.open(CUSTS / "sweet_cat_boss.png").convert("RGBA").resize((240, 240), Image.Resampling.LANCZOS)
    _paste_shadowed(im, cake_boss, (985, 550))
    _paste_shadowed(im, ember_boss, (735, 650))
    _paste_shadowed(im, cat_boss, (1085, 790))

    # Bottom wooden counter: 4 gleaming legendary dishes cleanly displayed
    d = ImageDraw.Draw(im)
    showcase = [
        "molten_butter_oven",
        "caramel_mille_feuille",
        "berry_cloud_sundae",
        "royal_gold_palace",
    ]
    slot_w = 310
    start_x = (W - slot_w * len(showcase)) // 2
    for idx, did in enumerate(showcase):
        cx = start_x + idx * slot_w + slot_w // 2
        cy = 1152
        d.rounded_rectangle([cx - 126, cy - 124, cx + 126, cy + 122], radius=30, fill=(255, 246, 212, 245), outline=GOLD, width=6)
        d.rounded_rectangle([cx - 130, cy - 128, cx + 130, cy + 126], radius=32, outline=COCOA, width=5)
        dish = Image.open(DISHES / f"{did}.png").convert("RGBA").resize((216, 216), Image.Resampling.LANCZOS)
        _paste_shadowed(im, dish, (cx - 108, cy - 108), (5, 8), 72)
        d = ImageDraw.Draw(im)

    for sx, sy, sr in [(135, 210, 28), (1305, 200, 30), (680, 585, 24), (925, 560, 20)]:
        d.polygon(_star_poly(sx, sy, sr, sr * 0.45), fill=GOLD, outline=COCOA, width=4)
        d.polygon(_star_poly(sx, sy, sr * 0.55, sr * 0.25), fill=GOLD_HI)

    os.makedirs(OUT_DIR, exist_ok=True)
    out = OUT_DIR / "taptap_square_1440x1440.png"
    im.convert("RGB").save(out, "PNG", optimize=True)
    return out


if __name__ == "__main__":
    p1 = build_banner_1920x1080()
    p2 = build_gplay_feature_1024x500(p1)
    p3 = build_square_promo_1440()
    print(f"Saved: {p1} ({p1.stat().st_size // 1024} KB)")
    print(f"Saved: {p2} ({p2.stat().st_size // 1024} KB)")
    print(f"Saved: {p3} ({p3.stat().st_size // 1024} KB)")
