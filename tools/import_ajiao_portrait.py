#!/usr/bin/env python3
"""Import & cleanly cut out hand-painted Ajiao portrait into 256x256 RGBA transparent PNG.
Supports reading from a local file path (default: D:/2 GAME/ajiao_raw.png) OR --from-clipboard.
Applies border connected-component background removal + white-halo fringe cleanup + premultiplied Lanczos downsample.
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageGrab

OUT_PATH = Path(r"D:\2 GAME\game\assets\sprites\chefs\ajiao.png")
DEFAULT_SRC = Path(r"D:\2 GAME\ajiao_raw.png")


def remove_white_backdrop(im: Image.Image, thresh: int = 242) -> Image.Image:
    rgba = im.convert("RGBA")
    arr = np.array(rgba, dtype=np.uint8)
    h, w, _ = arr.shape

    # If already has transparent corners, keep alpha and just clean faint white fringe
    corners_alpha = [int(arr[0, 0, 3]), int(arr[0, w - 1, 3]), int(arr[h - 1, 0, 3]), int(arr[h - 1, w - 1, 3])]
    if all(a < 10 for a in corners_alpha):
        return rgba

    # Flood-fill connected near-white background starting from all 4 image edges
    bg_mask = np.zeros((h, w), dtype=bool)
    rgb = arr[:, :, :3].astype(np.int16)
    is_light = (rgb[:, :, 0] >= thresh) & (rgb[:, :, 1] >= thresh) & (rgb[:, :, 2] >= thresh) & (
        np.max(rgb, axis=2) - np.min(rgb, axis=2) <= 22
    )

    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if is_light[0, x]:
            bg_mask[0, x] = True
            q.append((0, x))
        if is_light[h - 1, x] and not bg_mask[h - 1, x]:
            bg_mask[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_light[y, 0] and not bg_mask[y, 0]:
            bg_mask[y, 0] = True
            q.append((y, 0))
        if is_light[y, w - 1] and not bg_mask[y, w - 1]:
            bg_mask[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not bg_mask[ny, nx] and is_light[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    out = arr.copy()
    out[bg_mask, 3] = 0

    # Soften 1px semi-white fringe touching background
    padded = np.pad(bg_mask, 1, mode="constant", constant_values=True)
    touches_bg = (
        padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
    ) & (~bg_mask)
    luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    fringe = touches_bg & (luma > 215.0)
    out[fringe, 3] = np.clip((255.0 - luma[fringe]) * 4.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def _strip_isolated_specks(rgba: Image.Image, min_ratio: float = 0.005) -> Image.Image:
    """Keep only foreground components >= min_ratio of largest component (strips corner sparkle/dust)."""
    arr = np.array(rgba, dtype=np.uint8)
    h, w, _ = arr.shape
    # Downsample mask to max 512 for instant connected-component labeling
    scale = max(1, max(h, w) // 512)
    small = arr[::scale, ::scale, 3] > 20
    sh, sw = small.shape
    labels = np.zeros((sh, sw), dtype=np.int32)
    comp_sizes: dict[int, int] = {}
    cur_lbl = 0
    for y in range(sh):
        for x in range(sw):
            if small[y, x] and labels[y, x] == 0:
                cur_lbl += 1
                q: deque[tuple[int, int]] = deque([(y, x)])
                labels[y, x] = cur_lbl
                cnt = 0
                while q:
                    cy, cx = q.popleft()
                    cnt += 1
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < sh and 0 <= nx < sw and small[ny, nx] and labels[ny, nx] == 0:
                            labels[ny, nx] = cur_lbl
                            q.append((ny, nx))
                comp_sizes[cur_lbl] = cnt
    if not comp_sizes:
        return rgba
    max_sz = max(comp_sizes.values())
    keep = {lbl for lbl, sz in comp_sizes.items() if sz >= max(12, int(max_sz * min_ratio))}
    keep_small = np.isin(labels, list(keep))
    # Map back to full-res mask via nearest upsample
    keep_full = np.array(
        Image.fromarray((keep_small.astype(np.uint8) * 255), mode="L").resize((w, h), Image.Resampling.NEAREST)
    ) > 127
    out = arr.copy()
    out[~keep_full, 3] = 0
    return Image.fromarray(out, mode="RGBA")


def finalize_256(rgba: Image.Image, out_path: Path, max_dim: int = 232) -> dict[str, object]:
    rgba = _strip_isolated_specks(rgba)
    arr = np.array(rgba)
    ys, xs = np.where(arr[:, :, 3] > 18)
    if len(xs) == 0:
        raise ValueError("Input image became completely transparent after background removal.")
    cropped = rgba.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))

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
    canvas.alpha_composite(resized, ((256 - nw) // 2, (256 - nh) // 2))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, "PNG", optimize=True)

    check = np.array(canvas)
    corners = [int(check[0, 0, 3]), int(check[0, 255, 3]), int(check[255, 0, 3]), int(check[255, 255, 3])]
    opaque_pct = float((check[:, :, 3] > 20).mean() * 100.0)
    return {
        "path": str(out_path),
        "size": canvas.size,
        "bbox": (nw, nh),
        "corners_alpha": corners,
        "opaque_pct": round(opaque_pct, 2),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("src", nargs="?", default=str(DEFAULT_SRC))
    parser.add_argument("--from-clipboard", action="store_true")
    args = parser.parse_args()

    if args.from_clipboard:
        clip = ImageGrab.grabclipboard()
        if not isinstance(clip, Image.Image):
            print("[ERROR] No image found in Windows clipboard.", file=sys.stderr)
            return 2
        im = clip
    else:
        p = Path(args.src)
        if not p.is_file():
            print(f"[ERROR] Source image not found: {p}", file=sys.stderr)
            return 1
        im = Image.open(p)

    clean = remove_white_backdrop(im)
    info = finalize_256(clean, OUT_PATH)
    print("Imported hand-painted Ajiao portrait:", info)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
