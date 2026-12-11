#!/usr/bin/env python3
"""Rebuild v1.1.0 branding assets:
- Android 12+ safe-circle compliant adaptive icon (app_icon_fg.png & app_icon_bg.png, 432x432)
- Store / legacy app_icon.png (512x512)
- Seamless edge-fading 720x1280 storybook boot_splash.png featuring the NEW watercolor chef portraits
"""

from __future__ import annotations

import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(r"D:\2 GAME\game\assets")
DISHES = ROOT / "sprites" / "dishes"
CHEFS = ROOT / "sprites" / "chefs"
BRANDING = ROOT / "branding"

COCOA = (75, 46, 32, 255)
COCOA_MID = (122, 78, 52, 255)
COCOA_SOFT = (158, 114, 86, 255)
GOLD = (245, 184, 48, 255)
GOLD_HI = (255, 236, 138, 255)
CREAM_SPLASH = (250, 241, 228)  # Exact match to project.godot Color(0.98, 0.945, 0.895, 1)


def _star_poly(cx: float, cy: float, r_out: float, r_in: float, pts: int = 5) -> list[tuple[float, float]]:
    out: list[tuple[float, float]] = []
    for i in range(pts * 2):
        ang = -math.pi * 0.5 + i * math.pi / pts
        r = r_out if i % 2 == 0 else r_in
        out.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return out


def _sparkle_poly(cx: float, cy: float, r: float) -> list[tuple[float, float]]:
    r_in = r * 0.28
    return [
        (cx, cy - r),
        (cx + r_in, cy - r_in),
        (cx + r, cy),
        (cx + r_in, cy + r_in),
        (cx, cy + r),
        (cx - r_in, cy + r_in),
        (cx - r, cy),
        (cx - r_in, cy - r_in),
    ]


def _make_sunburst(sz: int) -> Image.Image:
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    cx = cy = sz * 0.5
    dx = xx - cx
    dy = yy - cy
    dist = np.sqrt(dx * dx + dy * dy) / (sz * 0.72)
    ang = np.arctan2(dy, dx)
    ray = (np.sin(ang * 12.0) * 0.5 + 0.5) ** 1.6
    c_in = np.array([255.0, 244.0, 214.0])
    c_out = np.array([240.0, 174.0, 96.0])
    t = np.clip(dist, 0.0, 1.0) ** 0.95
    base = c_in[None, None, :] * (1.0 - t[:, :, None]) + c_out[None, None, :] * t[:, :, None]
    base = np.clip(base + ray[:, :, None] * np.array([12.0, 9.0, 4.0]), 0, 255)
    rgba = np.concatenate([base, np.full((sz, sz, 1), 255.0)], axis=2)
    return Image.fromarray(rgba.astype(np.uint8), mode="RGBA")


def _compose_bento_emblem(canvas_sz: int, content_scale: float) -> Image.Image:
    """Draw the cozy bento box + 3 legendary dishes + crown star centered tightly inside content_scale."""
    # Draw high-res 512x512 master artwork first, then scale cleanly inside safe circle!
    ms = 512
    master = Image.new("RGBA", (ms, ms), (0, 0, 0, 0))
    d = ImageDraw.Draw(master)

    # Cozy wooden bento tray
    box = [76, 114, 436, 456]
    d.rounded_rectangle([box[0], box[1] + 8, box[2], box[3] + 8], radius=64, fill=(75, 46, 32, 65))
    d.rounded_rectangle(box, radius=64, fill=(218, 156, 94, 255), outline=COCOA, width=14)
    inner = [box[0] + 22, box[1] + 22, box[2] - 22, box[3] - 22]
    d.rounded_rectangle(inner, radius=46, fill=(255, 247, 232, 255), outline=COCOA, width=8)
    midx = (inner[0] + inner[2]) // 2
    midy = (inner[1] + inner[3]) // 2
    d.line([(midx, inner[1] + 14), (midx, inner[3] - 14)], fill=(235, 212, 178, 255), width=6)
    d.line([(inner[0] + 14, midy), (inner[2] - 14, midy)], fill=(235, 212, 178, 255), width=6)

    oven = Image.open(DISHES / "molten_butter_oven.png").convert("RGBA")
    sundae = Image.open(DISHES / "berry_cloud_sundae.png").convert("RGBA")
    palace = Image.open(DISHES / "royal_gold_palace.png").convert("RGBA")

    master.alpha_composite(palace.resize((206, 206), Image.Resampling.LANCZOS), (236, 94))
    master.alpha_composite(sundae.resize((208, 208), Image.Resampling.LANCZOS), (68, 114))
    master.alpha_composite(oven.resize((236, 236), Image.Resampling.LANCZOS), (138, 200))

    # Crisp golden star tucked warmly right atop the tray (never protruding too far)
    d = ImageDraw.Draw(master)
    st = _star_poly(256.0, 96.0, 44.0, 20.0)
    d.polygon(st, fill=GOLD, outline=COCOA, width=9)
    d.polygon(_star_poly(256.0, 94.0, 24.0, 11.0), fill=GOLD_HI)

    # Fit cleanly inside canvas_sz * content_scale (strictly inside Android 12's 61% safe circle when content_scale <= 0.60!)
    bbox = master.getbbox()
    if bbox:
        cropped = master.crop(bbox)
    else:
        cropped = master
    target_max = int(round(canvas_sz * content_scale))
    cw, ch = cropped.size
    ratio = min(target_max / max(1, cw), target_max / max(1, ch))
    nw, nh = max(1, int(round(cw * ratio))), max(1, int(round(ch * ratio)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)

    out = Image.new("RGBA", (canvas_sz, canvas_sz), (0, 0, 0, 0))
    out.alpha_composite(resized, ((canvas_sz - nw) // 2, (canvas_sz - nh) // 2))
    return out


def _draw_outlined_text(
    draw: ImageDraw.ImageDraw,
    xy: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int],
    stroke_w: int = 5,
    shadow_offset: tuple[int, int] = (0, 5),
) -> None:
    x, y = xy
    if shadow_offset != (0, 0):
        draw.text(
            (x + shadow_offset[0], y + shadow_offset[1]),
            text,
            fill=(75, 46, 32, 70),
            font=font,
            anchor="mm",
            stroke_width=stroke_w,
            stroke_fill=(75, 46, 32, 70),
        )
    draw.text(
        (x, y),
        text,
        fill=fill,
        font=font,
        anchor="mm",
        stroke_width=stroke_w,
        stroke_fill=outline,
    )


def build_all() -> None:
    os.makedirs(BRANDING, exist_ok=True)

    # 1. Android Adaptive Icon BG & FG (432x432) — FG strictly fits within 248px diameter safe circle!
    bg_432 = _make_sunburst(432)
    bg_432.save(BRANDING / "app_icon_bg.png", "PNG", optimize=True)

    fg_432 = _compose_bento_emblem(432, content_scale=0.56)
    fg_432.save(BRANDING / "app_icon_fg.png", "PNG", optimize=True)

    # 2. Store / Legacy 512x512 App Icon
    icon_512 = _make_sunburst(512)
    fg_512 = _compose_bento_emblem(512, content_scale=0.80)
    icon_512 = Image.alpha_composite(icon_512, fg_512)
    d_ic = ImageDraw.Draw(icon_512)
    d_ic.rounded_rectangle([10, 10, 501, 501], radius=92, outline=COCOA, width=14)
    icon_512.convert("RGBA").save(BRANDING / "app_icon.png", "PNG", optimize=True)

    # 3. Seamless 720x1280 Storybook Boot Splash (top & bottom seamlessly fade to exact CREAM_SPLASH #FAF1E4!)
    W, H = 720, 1280
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    # Soft warm sunlit golden-cream radial aura (pure warm tones, zero muddy grey halo!)
    cx, cy = W * 0.5, H * 0.43
    dist = np.sqrt(((xx - cx) / 390.0) ** 2 + ((yy - cy) / 450.0) ** 2)
    glow = np.clip(1.0 - dist, 0.0, 1.0) ** 1.8
    ang = np.arctan2(yy - cy, xx - cx)
    sunbeams = (np.sin(ang * 12.0) * 0.5 + 0.5) ** 2.2 * glow * 0.32

    # Vertical seamless edge mask: strictly 0.0 at y<=95 and y>=H-95 so 20:9 top/bottom match boot_splash/bg_color 100%!
    edge_top = np.clip((yy - 80.0) / 140.0, 0.0, 1.0)
    edge_bot = np.clip((H - 80.0 - yy) / 140.0, 0.0, 1.0)
    edge_mask = edge_top * edge_bot

    c_cream = np.array(CREAM_SPLASH, dtype=np.float32)
    c_warm = np.array([255.0, 229.0, 182.0], dtype=np.float32)
    c_beam = np.array([255.0, 251.0, 238.0], dtype=np.float32)

    bg_arr = c_cream[None, None, :] * (1.0 - glow[:, :, None] * 0.78 * edge_mask[:, :, None]) + c_warm[None, None, :] * (glow[:, :, None] * 0.78 * edge_mask[:, :, None])
    bg_arr = bg_arr * (1.0 - sunbeams[:, :, None] * edge_mask[:, :, None]) + c_beam[None, None, :] * (sunbeams[:, :, None] * edge_mask[:, :, None])
    splash = Image.fromarray(np.clip(bg_arr, 0, 255).astype(np.uint8), mode="RGB").convert("RGBA")
    d = ImageDraw.Draw(splash)

    # Subtle watercolor sparkle dust in middle safe area
    sparkles = [
        (110, 220, 11), (608, 226, 13), (62, 500, 9), (656, 496, 10),
        (145, 748, 10), (584, 740, 12), (250, 212, 8), (470, 212, 9),
    ]
    for sx, sy, sr in sparkles:
        d.polygon(_sparkle_poly(sx, sy, sr), fill=(246, 188, 66, 215))

    # Orbiting signature hand-painted legendary dishes (clearly framed around the 3 chefs, zero overlap!)
    dish_specs = [
        ("berry_cloud_sundae.png", 122, (46, 242)),
        ("royal_gold_palace.png", 128, (546, 232)),
        ("caramel_mille_feuille.png", 112, (52, 578)),
        ("fortune_treasure_boat.png", 118, (550, 574)),
    ]
    for fname, dsz, pos in dish_specs:
        im_d = Image.open(DISHES / fname).convert("RGBA").resize((dsz, dsz), Image.Resampling.LANCZOS)
        # Soft drop shadow under floating dish
        sh = Image.new("RGBA", (dsz, dsz), (75, 46, 32, 0))
        sh_a = im_d.split()[3].point(lambda a: int(a * 0.22))
        sh.paste((75, 46, 32, 255), (0, 0), sh_a)
        sh = sh.filter(ImageFilter.GaussianBlur(5))
        splash.alpha_composite(sh, (pos[0], pos[1] + 8))
        splash.alpha_composite(im_d, pos)

    # Four hand-painted watercolor Chefs — Lulu, Bobo, Ajiao, Afu in a lively warm arc!
    chef_specs = [
        ("lulu", 180, (124, 484), (248, 212, 224, 255), (226, 108, 144, 255)),
        ("afu", 180, (596, 484), (255, 238, 196, 255), (228, 162, 34, 255)),
        ("bobo", 214, (274, 422), (255, 232, 200, 255), (232, 126, 52, 255)),
        ("ajiao", 214, (446, 422), (255, 218, 210, 255), (216, 70, 56, 255)),
    ]
    d = ImageDraw.Draw(splash)
    for cid, csz, (cx_p, cy_p), fill_c, rim_c in chef_specs:
        r_med = csz // 2 - 4
        # Soft shadow
        d.ellipse([cx_p - r_med, cy_p - r_med + 8, cx_p + r_med, cy_p + r_med + 8], fill=(75, 46, 32, 48))
        # Medallion disc
        d.ellipse([cx_p - r_med, cy_p - r_med, cx_p + r_med, cy_p + r_med], fill=(255, 250, 240, 255), outline=COCOA, width=6)
        d.ellipse([cx_p - r_med + 8, cy_p - r_med + 8, cx_p + r_med - 8, cy_p + r_med - 8], fill=fill_c, outline=rim_c, width=3)
        c_im = Image.open(CHEFS / f"{cid}.png").convert("RGBA").resize((csz, csz), Image.Resampling.LANCZOS)
        splash.alpha_composite(c_im, (cx_p - csz // 2, cy_p - csz // 2 - 8))
        d = ImageDraw.Draw(splash)

    # Hero steaming Molten Butter Oven centered right below the 3 chefs!
    oven_hero = Image.open(DISHES / "molten_butter_oven.png").convert("RGBA").resize((190, 190), Image.Resampling.LANCZOS)
    sh_ov = Image.new("RGBA", (190, 190), (0, 0, 0, 0))
    sh_ov.paste((75, 46, 32, 255), (0, 0), oven_hero.split()[3].point(lambda a: int(a * 0.25)))
    sh_ov = sh_ov.filter(ImageFilter.GaussianBlur(7))
    splash.alpha_composite(sh_ov, (265, 558))
    splash.alpha_composite(oven_hero, (265, 548))

    # Rich Storybook Title Typography
    try:
        f_title = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 82)
        f_sub = ImageFont.truetype("C:/Windows/Fonts/msyhbd.ttc", 26)
        f_tip = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 22)
    except Exception:
        f_title = f_sub = f_tip = ImageFont.load_default()

    d = ImageDraw.Draw(splash)
    _draw_outlined_text(d, (360, 818), "咕嘟便当", f_title, (242, 134, 52, 255), COCOA, stroke_w=8, shadow_offset=(0, 7))

    # Subtle warm pill behind subtitle (generous side padding!)
    d.rounded_rectangle([126, 882, 594, 928], radius=23, fill=(255, 248, 234, 240), outline=(218, 166, 108, 220), width=3)
    d.text((360, 905), "暖火手作便当屋 · SIMMER PACK", fill=COCOA_MID, font=f_sub, anchor="mm")

    # Minimal warm loading caption near lower third (cleanly above fade zone)
    d.text((360, 1046), "正在预热烤箱 · 备齐今日食材...", fill=COCOA_SOFT, font=f_tip, anchor="mm")

    splash.convert("RGB").save(BRANDING / "boot_splash.png", "PNG", optimize=True)
    print("Rebuilt branding assets successfully:", list(p.name for p in BRANDING.glob("*.png")))


if __name__ == "__main__":
    build_all()
