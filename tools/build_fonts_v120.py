#!/usr/bin/env python3
"""
Simmer Pack v1.2.0 — Embedded SIL OFL 1.1 Font Subset Pipeline.
Extracts all characters used across game/scripts + GB2312 Level-1 common 3,755 Hanzi
+ full ASCII & CJK punctuation, producing compact subsets in game/assets/fonts/.
Zero proprietary fonts; 100% SIL Open Font License 1.1 free for commercial use.
"""
import os
import sys
from fontTools.subset import Subsetter, Options
from fontTools.ttLib import TTFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCRIPTS_DIR = os.path.join(ROOT, "game", "scripts")
OUT_DIR = os.path.join(ROOT, "game", "assets", "fonts")
WIN_FONTS = r"C:\Windows\Fonts"

SOURCES = [
    ("SimmerBody-Medium.otf", os.path.join(WIN_FONTS, "Noto Sans SC Medium (TrueType).otf"), "full"),
    ("SimmerBody-Bold.otf", os.path.join(WIN_FONTS, "Noto Sans SC Bold (TrueType).otf"), "full"),
    ("SimmerDisplay-Heavy.ttf", os.path.join(WIN_FONTS, "Source Han Serif SC Heavy (TrueType).ttf"), "display"),
]


def collect_gb2312_level1() -> set[str]:
    """Collect the 3,755 GB2312 Level-1 common Simplified Chinese characters."""
    chars = set()
    # GB2312 Level-1 Hanzi: qu 16..55 (0xB0..0xD7), wei 1..94 (0xA1..0xFE)
    for qu in range(0xB0, 0xD8):
        for wei in range(0xA1, 0xFF):
            if qu == 0xD7 and wei >= 0xFA:
                continue
            try:
                ch = bytes([qu, wei]).decode("gb2312")
                chars.add(ch)
            except UnicodeDecodeError:
                pass
    return chars


def collect_script_chars() -> set[str]:
    chars = set()
    for r, _, files in os.walk(SCRIPTS_DIR):
        for fn in files:
            if fn.endswith((".gd", ".tscn", ".cfg")):
                p = os.path.join(r, fn)
                with open(p, "r", encoding="utf-8", errors="ignore") as f:
                    chars.update(f.read())
    # Also scan docs/GDD_V2.md and PROGRESS.md for future Phase 2/3 culinary terms
    for extra in [os.path.join(ROOT, "PROGRESS.md"), os.path.join(ROOT, "docs", "GDD_V2.md")]:
        if os.path.isfile(extra):
            with open(extra, "r", encoding="utf-8", errors="ignore") as f:
                chars.update(f.read())
    return chars


def collect_base_symbols() -> set[str]:
    s = set()
    # Printable ASCII
    for code in range(0x20, 0x7F):
        s.add(chr(code))
    # Common CJK punctuation, symbols, math/UI glyphs
    extra = (
        "，。！？、；：“”‘’（）【】《》〈〉—…·•～￥％＋－×÷＝＜＞"
        "★☆●○◆◇■□▲△▼▽♪♫✓✕✔✘←→↑↓↔⇒•·°℃"
        "①②③④⑤⑥⑦⑧⑨⑩ⅠⅡⅢⅣⅤ"
    )
    s.update(extra)
    return s


def subset_font(src_path: str, dst_path: str, unicodes: set[int]) -> tuple[int, int]:
    font = TTFont(src_path)
    cmap = font.getBestCmap() or {}
    present = unicodes.intersection(cmap.keys())
    options = Options()
    options.layout_features = ["kern", "liga"]
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14]
    options.notdef_outline = True
    options.drop_tables += ["DSIG", "GPOS"] if dst_path.endswith(".otf") else ["DSIG"]
    options.desubroutinize = False
    options.hinting = False
    subsetter = Subsetter(options=options)
    subsetter.populate(unicodes=present)
    subsetter.subset(font)
    font.save(dst_path)
    font.close()
    return len(present), os.path.getsize(dst_path)


def main() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    script_chars = collect_script_chars()
    gb1_chars = collect_gb2312_level1()
    sym_chars = collect_base_symbols()

    full_chars = {c for c in (script_chars | gb1_chars | sym_chars) if ord(c) >= 0x20 and not (0x1F300 <= ord(c) <= 0x1FAFF)}
    # Display font (Source Han Serif SC Heavy): script + culinary/UI chars + top common chars (keeps bundle slim)
    display_chars = {c for c in (script_chars | sym_chars) if ord(c) >= 0x20 and not (0x1F300 <= ord(c) <= 0x1FAFF)}
    # Add first 1200 GB1 chars so display headlines in Phase 2/3 are also covered
    display_chars.update(sorted(gb1_chars)[:1200])

    full_unicodes = {ord(c) for c in full_chars}
    display_unicodes = {ord(c) for c in display_chars}

    total_bytes = 0
    for out_name, src_path, mode in SOURCES:
        if not os.path.isfile(src_path):
            print(f"[ERROR] Missing source font: {src_path}", file=sys.stderr)
            return 1
        dst_path = os.path.join(OUT_DIR, out_name)
        u_set = full_unicodes if mode == "full" else display_unicodes
        n_glyphs, size_b = subset_font(src_path, dst_path, u_set)
        total_bytes += size_b
        print(f"[OK] {out_name:28s} | glyphs={n_glyphs:4d} | size={size_b / 1024:.1f} KB")

    print(f"Total embedded fonts size: {total_bytes / (1024 * 1024):.2f} MB")

    lic_md = os.path.join(OUT_DIR, "FONT_LICENSE.md")
    with open(lic_md, "w", encoding="utf-8") as f:
        f.write(
            "# Embedded Fonts License (SIL Open Font License 1.1)\n\n"
            "- `SimmerBody-Medium.otf`: Subset of **Noto Sans SC Medium** (Google / Adobe, SIL OFL 1.1).\n"
            "- `SimmerBody-Bold.otf`: Subset of **Noto Sans SC Bold** (Google / Adobe, SIL OFL 1.1).\n"
            "- `SimmerDisplay-Heavy.ttf`: Subset of **Source Han Serif SC Heavy** (Adobe / Google, SIL OFL 1.1).\n\n"
            "Generated reproducibly via `tools/build_fonts_v120.py`.\n"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
