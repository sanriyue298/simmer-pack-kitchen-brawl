#!/usr/bin/env python3
"""M6 sprite matting, warm-cocoa defringing, centering (256x256 RGBA), and 3-bg QA sheet generator.

Usage:
    python refine_sprites_m6.py single <input.png> <output.png> [--max-dim 220] [--threshold 28]
    python refine_sprites_m6.py sheet <out_sheet.png> <sprite1.png> [<sprite2.png> ...]
"""

from __future__ import annotations

import argparse
import os
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

COCOA_RGB = np.array([75.0, 46.0, 32.0], dtype=np.float32)  # #4B2E20


def _sample_bg_color(rgb: np.ndarray) -> np.ndarray:
    h, w, _ = rgb.shape
    border = np.concatenate(
        [
            rgb[0, :, :],
            rgb[h - 1, :, :],
            rgb[:, 0, :],
            rgb[:, w - 1, :],
        ],
        axis=0,
    )
    return np.median(border.astype(np.float32), axis=0)


def _flood_fill_bg(rgb: np.ndarray, bg_rgb: np.ndarray, threshold: float) -> np.ndarray:
    """Flood-fill background pixels starting from all 4 image edges."""
    h, w, _ = rgb.shape
    diff = np.linalg.norm(rgb.astype(np.float32) - bg_rgb[None, None, :], axis=2)
    # Also consider near-white low-saturation pixels as candidate background if bg is light
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = rgb.max(axis=2).astype(np.float32) - rgb.min(axis=2).astype(np.float32)
    bg_is_light = float(bg_rgb.mean()) > 220.0
    if bg_is_light:
        candidate = (diff <= threshold) | ((lum >= 242.0) & (sat <= 18.0))
    else:
        candidate = diff <= threshold

    visited = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()

    for x in range(w):
        if candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        y, x = q.popleft()
        if y > 0 and candidate[y - 1, x] and not visited[y - 1, x]:
            visited[y - 1, x] = True
            q.append((y - 1, x))
        if y + 1 < h and candidate[y + 1, x] and not visited[y + 1, x]:
            visited[y + 1, x] = True
            q.append((y + 1, x))
        if x > 0 and candidate[y, x - 1] and not visited[y, x - 1]:
            visited[y, x - 1] = True
            q.append((y, x - 1))
        if x + 1 < w and candidate[y, x + 1] and not visited[y, x + 1]:
            visited[y, x + 1] = True
            q.append((y, x + 1))

    return visited


def _remove_small_components(fg_mask: np.ndarray, min_ratio: float = 0.012) -> np.ndarray:
    """Drop isolated tiny dust specks disconnected from the main subject."""
    h, w = fg_mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    sizes: list[int] = [0]
    cur = 0

    for y in range(h):
        for x in range(w):
            if fg_mask[y, x] and labels[y, x] == 0:
                cur += 1
                cnt = 0
                q: deque[tuple[int, int]] = deque([(y, x)])
                labels[y, x] = cur
                while q:
                    cy, cx = q.popleft()
                    cnt += 1
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < h and 0 <= nx < w and fg_mask[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = cur
                            q.append((ny, nx))
                sizes.append(cnt)

    if cur <= 1:
        return fg_mask

    max_sz = max(sizes[1:])
    keep = np.zeros(cur + 1, dtype=bool)
    for idx in range(1, cur + 1):
        if sizes[idx] >= max(32, int(max_sz * min_ratio)):
            keep[idx] = True

    return keep[labels]


def _dilate_bool(mask: np.ndarray, steps: int = 1) -> np.ndarray:
    out = mask.copy()
    for _ in range(steps):
        p = np.pad(out, 1, mode="constant", constant_values=False)
        out = (
            p[1:-1, 1:-1]
            | p[:-2, 1:-1]
            | p[2:, 1:-1]
            | p[1:-1, :-2]
            | p[1:-1, 2:]
            | p[:-2, :-2]
            | p[:-2, 2:]
            | p[2:, :-2]
            | p[2:, 2:]
        )
    return out


def _erode_bool(mask: np.ndarray, steps: int = 1) -> np.ndarray:
    return ~_dilate_bool(~mask, steps=steps)


def _punch_white_holes(rgb: np.ndarray, fg_mask: np.ndarray, bg_rgb: np.ndarray, threshold: float) -> np.ndarray:
    """Remove enclosed pure-white background pockets (e.g. inside mug handles or swirl loops)."""
    if float(bg_rgb.mean()) <= 220.0:
        return fg_mask
    diff = np.linalg.norm(rgb.astype(np.float32) - bg_rgb[None, None, :], axis=2)
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = rgb.max(axis=2).astype(np.float32) - rgb.min(axis=2).astype(np.float32)
    pure_white = fg_mask & ((diff <= threshold * 0.85) | ((lum >= 246.0) & (sat <= 12.0)))
    # Only drop pure-white interior components that are small-to-medium (not huge cream bodies)
    h, w = fg_mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    cur = 0
    out = fg_mask.copy()
    for y in range(h):
        for x in range(w):
            if pure_white[y, x] and labels[y, x] == 0:
                cur += 1
                coords: list[tuple[int, int]] = []
                q: deque[tuple[int, int]] = deque([(y, x)])
                labels[y, x] = cur
                while q:
                    cy, cx = q.popleft()
                    coords.append((cy, cx))
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < h and 0 <= nx < w and pure_white[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = cur
                            q.append((ny, nx))
                if 20 <= len(coords) <= int(h * w * 0.08):
                    for cy, cx in coords:
                        out[cy, cx] = False
    return out


def refine_sprite(
    input_path: str,
    output_path: str,
    canvas_size: int = 256,
    max_dim: int = 220,
    threshold: float = 34.0,
    erode_px: int = 1,
    punch_holes: bool = False,
) -> dict[str, object]:
    im = Image.open(input_path).convert("RGBA")
    arr = np.array(im)
    rgb = arr[:, :, :3].astype(np.float32)
    alpha_in = arr[:, :, 3].astype(np.float32) / 255.0

    # Check if image already has real transparency on borders
    h, w, _ = arr.shape
    border_alpha = np.concatenate(
        [alpha_in[0, :], alpha_in[-1, :], alpha_in[:, 0], alpha_in[:, -1]]
    )
    already_transparent = float(np.mean(border_alpha < 0.1)) > 0.7

    if already_transparent:
        bg_mask = alpha_in < 0.08
        bg_rgb = np.array([255.0, 255.0, 255.0], dtype=np.float32)
    else:
        bg_rgb = _sample_bg_color(arr[:, :, :3])
        bg_mask = _flood_fill_bg(arr[:, :, :3], bg_rgb, threshold=threshold)

    fg_mask = _remove_small_components(~bg_mask)
    if punch_holes:
        fg_mask = _punch_white_holes(arr[:, :, :3], fg_mask, bg_rgb, threshold=threshold)

    # Soften & clean edge halo (1-2px band touching background)
    bg_clean = ~fg_mask
    bg_near_1 = _dilate_bool(bg_clean, steps=1) & fg_mask
    bg_near_2 = _dilate_bool(bg_clean, steps=2) & fg_mask
    bg_near_3 = _dilate_bool(bg_clean, steps=3) & fg_mask

    diff_bg = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]

    alpha = np.where(fg_mask, 1.0, 0.0).astype(np.float32)
    if already_transparent:
        alpha = np.minimum(alpha, alpha_in)

    # Soft ramp for light anti-aliased fringe pixels on outer edge
    bg_is_light = float(bg_rgb.mean()) > 210.0
    if bg_is_light:
        # Remove outer light halo pixels that are bright and close to white bg
        fringe_1 = bg_near_1 & (diff_bg < threshold * 2.4) & (lum > 155.0)
        fringe_2 = bg_near_2 & (diff_bg < threshold * 1.7) & (lum > 185.0)
        alpha[fringe_2] = np.clip((diff_bg[fringe_2] - threshold * 0.7) / (threshold * 1.1), 0.0, 1.0)
        alpha[fringe_1] = np.clip((diff_bg[fringe_1] - threshold * 1.1) / (threshold * 1.3), 0.0, 1.0)
        if erode_px > 0:
            # Trim 1px outer bright rim if still pale
            outer_pale = bg_near_1 & (lum > 205.0)
            alpha[outer_pale] = 0.0

        # Un-premultiply & cocoa-defringe semi-transparent boundary pixels
        edge_band = (alpha > 0.01) & (alpha < 0.99)
        if np.any(edge_band):
            a_safe = np.maximum(alpha[edge_band], 0.15)[:, None]
            unprem = (rgb[edge_band] - bg_rgb[None, :] * (1.0 - alpha[edge_band])[:, None]) / a_safe
            unprem = np.clip(unprem, 0.0, 255.0)
            # Blend slightly toward warm cocoa if pixel is pale outline transition
            pale_w = np.clip((lum[edge_band] - 110.0) / 145.0, 0.0, 0.75)[:, None]
            rgb[edge_band] = unprem * (1.0 - pale_w) + COCOA_RGB[None, :] * pale_w

        # Also darken faint whitish 1-2px fringe directly adjacent to transparency
        re_bg = alpha < 0.05
        re_edge = _dilate_bool(re_bg, steps=2) & (alpha >= 0.05) & (lum > 175.0)
        if np.any(re_edge):
            # Pull bright outer fringe toward cocoa outline to kill white halo on dark bg
            blend = np.clip((lum[re_edge] - 170.0) / 85.0, 0.0, 0.85)[:, None]
            rgb[re_edge] = rgb[re_edge] * (1.0 - blend) + COCOA_RGB[None, :] * blend
            alpha[re_edge] = np.minimum(alpha[re_edge], 0.85)

    # Re-clean tiny specks after alpha trimming
    fg_final = _remove_small_components(alpha > 0.12)
    alpha = np.where(fg_final, alpha, 0.0)

    # Tight crop & centered resize onto 256x256
    ys, xs = np.where(alpha > 0.08)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"Empty foreground after matting: {input_path}")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1

    out_rgba = np.zeros((h, w, 4), dtype=np.uint8)
    out_rgba[:, :, :3] = np.clip(rgb, 0.0, 255.0).astype(np.uint8)
    out_rgba[:, :, 3] = np.clip(alpha * 255.0, 0.0, 255.0).astype(np.uint8)

    cropped = Image.fromarray(out_rgba[y0:y1, x0:x1], mode="RGBA")
    cw, ch = cropped.size
    scale = min(max_dim / float(cw), max_dim / float(ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))

    # Premultiplied-alpha resize prevents any dark/white color bleeding from transparent pixels!
    c_arr = np.array(cropped, dtype=np.float32)
    c_a = c_arr[:, :, 3:4] / 255.0
    c_prem = np.concatenate([c_arr[:, :, :3] * c_a, c_arr[:, :, 3:4]], axis=2)
    prem_im = Image.fromarray(np.clip(c_prem, 0.0, 255.0).astype(np.uint8), mode="RGBA")
    resized_prem = np.array(prem_im.resize((nw, nh), Image.Resampling.LANCZOS), dtype=np.float32)
    ra = resized_prem[:, :, 3:4] / 255.0
    r_rgb = np.where(ra > 0.004, resized_prem[:, :, :3] / np.maximum(ra, 0.004), 0.0)
    # Zero out RGB where alpha is effectively zero
    r_alpha = resized_prem[:, :, 3]
    r_rgb[r_alpha < 3.0] = 0.0
    r_alpha[r_alpha < 3.0] = 0.0

    final_crop = np.zeros((nh, nw, 4), dtype=np.uint8)
    final_crop[:, :, :3] = np.clip(r_rgb, 0.0, 255.0).astype(np.uint8)
    final_crop[:, :, 3] = np.clip(r_alpha, 0.0, 255.0).astype(np.uint8)

    canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    ox = (canvas_size - nw) // 2
    oy = (canvas_size - nh) // 2
    canvas.paste(Image.fromarray(final_crop, mode="RGBA"), (ox, oy))

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    canvas.save(output_path, "PNG", optimize=True)

    # QA metrics
    fa = np.array(canvas)[:, :, 3]
    corners_max = int(max(fa[0, 0], fa[0, -1], fa[-1, 0], fa[-1, -1]))
    border_max = int(max(fa[0, :].max(), fa[-1, :].max(), fa[:, 0].max(), fa[:, -1].max()))
    fill_ratio = float(np.mean(fa > 16))
    return {
        "path": output_path,
        "size": canvas.size,
        "bbox": (ox, oy, ox + nw - 1, oy + nh - 1),
        "corners_max_alpha": corners_max,
        "border_max_alpha": border_max,
        "fill_ratio": round(fill_ratio, 3),
    }


def _make_checker(w: int, h: int, cell: int = 16) -> Image.Image:
    ys = np.arange(h)[:, None] // cell
    xs = np.arange(w)[None, :] // cell
    pat = (xs + ys) % 2
    arr = np.where(pat[:, :, None] == 0, 212, 174).astype(np.uint8)
    rgb = np.repeat(arr, 3, axis=2)
    return Image.fromarray(rgb, mode="RGB")


def make_contact_sheet(out_path: str, sprite_paths: list[str]) -> None:
    """Create a 3-background QA contact sheet (Cream, Dark Cocoa, Checker) for visual inspection."""
    tile = 180
    pad = 14
    label_h = 26
    n = len(sprite_paths)
    cols = min(3, max(1, n))
    rows = (n + cols - 1) // cols

    group_w = tile * 3 + pad * 2
    group_h = tile + label_h + pad
    sheet_w = cols * group_w + pad * (cols + 1)
    sheet_h = rows * group_h + pad * (rows + 1)

    sheet = Image.new("RGB", (sheet_w, sheet_h), (242, 232, 218))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 16)
    except Exception:
        font = ImageFont.load_default()

    checker = _make_checker(tile, tile, 14)

    for idx, sp in enumerate(sprite_paths):
        r = idx // cols
        c = idx % cols
        gx = pad + c * (group_w + pad)
        gy = pad + r * (group_h + pad)

        im = Image.open(sp).convert("RGBA")
        arr = np.array(im)
        a = arr[:, :, 3]
        ok = (
            im.size == (256, 256)
            and int(max(a[0, 0], a[0, -1], a[-1, 0], a[-1, -1])) == 0
            and int(max(a[0, :].max(), a[-1, :].max(), a[:, 0].max(), a[:, -1].max())) == 0
            and float(np.mean(a > 16)) > 0.15
        )
        thumb = im.resize((tile, tile), Image.Resampling.LANCZOS)

        bgs = [
            Image.new("RGB", (tile, tile), (255, 248, 238)),  # Cream
            Image.new("RGB", (tile, tile), (43, 26, 18)),     # Dark Cocoa
            checker.copy(),                                   # Checker
        ]
        for bi, bg in enumerate(bgs):
            bx = gx + bi * (tile + pad)
            bg.paste(thumb, (0, 0), thumb)
            sheet.paste(bg, (bx, gy))
            draw.rectangle([bx, gy, bx + tile - 1, gy + tile - 1], outline=(75, 46, 32), width=2)

        tag = "OK" if ok else "CHECK"
        name = f"{Path(sp).stem} [{im.size[0]}x{im.size[1]} {tag}]"
        draw.text((gx + 4, gy + tile + 4), name, fill=(75, 46, 32) if ok else (190, 30, 30), font=font)

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    sheet.save(out_path, "PNG")


def main() -> int:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd", required=True)

    p1 = sub.add_parser("single")
    p1.add_argument("input")
    p1.add_argument("output")
    p1.add_argument("--max-dim", type=int, default=220)
    p1.add_argument("--threshold", type=float, default=34.0)
    p1.add_argument("--erode", type=int, default=1)
    p1.add_argument("--punch-holes", action="store_true")

    p2 = sub.add_parser("sheet")
    p2.add_argument("output")
    p2.add_argument("sprites", nargs="+")

    args = parser.parse_args()
    if args.cmd == "single":
        info = refine_sprite(
            args.input,
            args.output,
            max_dim=args.max_dim,
            threshold=args.threshold,
            erode_px=args.erode,
            punch_holes=args.punch_holes,
        )
        print(info)
    elif args.cmd == "sheet":
        make_contact_sheet(args.output, args.sprites)
        print(f"Saved QA sheet: {args.output} ({len(args.sprites)} sprites)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
