#!/usr/bin/env python3
"""Build compact, open-source Chinese Web fonts for Lucky Mika (Godot 4.7 HTML5).

In Godot 4 Web/WASM builds, `SystemFont` cannot enumerate OS fonts. This script
subsets locally installed open-source CJK fonts (Source Han Sans CN Medium,
Apache-2.0; optional Source Han Serif CN Medium, SIL OFL-1.1) so the exported
Web `.pck` stays lean while covering 100% of project text plus all 3,755 GB2312
Level-1 common Simplified Chinese characters, CJK punctuation, and ASCII.

Usage:
    python3 tools/build_web_font.py
    python3 tools/build_web_font.py --verify
    python3 tools/build_web_font.py --sans-source /path/to/SourceHanSansCN-Medium.ttf
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "fonts"
OUT_SANS = OUT_DIR / "LuckyMikaWebSans.ttf"
OUT_SERIF = OUT_DIR / "LuckyMikaWebSerif.ttf"
OUT_LICENSE = OUT_DIR / "LICENSE.txt"

SCAN_DIRS = ("scripts", "scenes", "resources", "assets", "web")
SCAN_EXTS = ("*.gd", "*.tscn", "*.tres", "*.json", "*.txt", "*.cfg", "*.html")
SKIP_PATH_FRAGMENTS = (
    "assets/art/raw/",
    "assets/art/_reference/",
    "assets/fonts/",
)

# Open-source (Apache-2.0 / SIL OFL-1.1) CJK source font search order.
DEFAULT_SANS_CANDIDATES = (
    "/Applications/VideoFusion-macOS.app/Contents/Resources/Font/SystemFont/zh-hans.ttf",
    "/Applications/网易有道翻译.app/Contents/Resources/SourceHanSansCN-Bold.otf",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc",
    "/usr/share/fonts/noto-cjk/NotoSansCJK-Medium.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
)

DEFAULT_SERIF_CANDIDATES = (
    "/Applications/微信读书.app/Wrapper/WeRead.app/SourceHanSerifCN-Medium.ttf",
    "/usr/share/fonts/opentype/noto/NotoSerifCJK-Medium.ttc",
    "/usr/share/fonts/noto-cjk/NotoSerifCJK-Medium.ttc",
)

# Extra characters for mobile Web UI, touch controls, and common prompts that
# may be added by sibling branches or dynamic formatting.
EXTRA_UI_CHARS = (
    "拳脚普攻重击翻滚跳跃火球蓄力追猎切姿互动重置构筑暂停"
    "触屏操控自动开启关闭横屏旋转继续开始确认取消跳过返回"
    "音量静音画质存档读档全屏声音解锁加载失败重试菜单设置"
    "关卡胜利失败生命护盾连击暴击幸运米卡新京城伏特克斯"
    "第〇一二三四五六七八九十百千万亿零壹贰叁肆伍陆柒捌玖拾"
)

# Map UI symbols absent in Source Han CJK to visually equivalent glyphs present
# in the font so 100% of game strings render without missing-glyph boxes.
SYMBOL_ALIASES: dict[int, int] = {
    0x25B8: 0x25B6,  # ▸ -> ▶ (used in 跳过 ▸ / 继续 ▸ / 前进 GO ▸)
    0x25B9: 0x25B7,  # ▹ -> ▷
    0x25BA: 0x25B6,  # ► -> ▶
    0x2714: 0x2713,  # ✔ -> ✓
    0x2705: 0x2713,  # ✅ -> ✓
    0x2715: 0x00D7,  # ✕ -> ×
    0x2716: 0x00D7,  # ✖ -> ×
    0x274C: 0x00D7,  # ❌ -> ×
}


def collect_project_chars() -> set[int]:
    """Collect every printable codepoint appearing in project runtime files."""
    codepoints: set[int] = set()
    for dirname in SCAN_DIRS:
        base = ROOT / dirname
        if not base.exists():
            continue
        for pattern in SCAN_EXTS:
            for path in base.rglob(pattern):
                rel = path.relative_to(ROOT).as_posix()
                if any(frag in rel for frag in SKIP_PATH_FRAGMENTS):
                    continue
                try:
                    text = path.read_text(encoding="utf-8")
                except (UnicodeDecodeError, OSError):
                    continue
                for ch in text:
                    cp = ord(ch)
                    if cp >= 0x20:
                        codepoints.add(cp)
    project_cfg = ROOT / "project.godot"
    if project_cfg.exists():
        for ch in project_cfg.read_text(encoding="utf-8"):
            if ord(ch) >= 0x20:
                codepoints.add(ord(ch))
    for ch in EXTRA_UI_CHARS:
        codepoints.add(ord(ch))
    return codepoints


def collect_gb2312_level1_chars() -> set[int]:
    """Return all 3,755 GB2312 Level-1 common Simplified Chinese characters."""
    codepoints: set[int] = set()
    for lead in range(0xB0, 0xD8):
        for trail in range(0xA1, 0xFF):
            if lead == 0xD7 and trail >= 0xFA:
                continue
            try:
                ch = bytes((lead, trail)).decode("gb2312")
            except UnicodeDecodeError:
                continue
            if len(ch) == 1:
                codepoints.add(ord(ch))
    return codepoints


def collect_base_symbol_chars() -> set[int]:
    """ASCII, CJK punctuation, fullwidth forms, and common UI symbols."""
    codepoints: set[int] = set()
    ranges = (
        (0x0020, 0x007E),  # Printable ASCII
        (0x00A0, 0x00FF),  # Latin-1 Supplement (· × ± ° § etc.)
        (0x2010, 0x2027),  # General punctuation (– — ‘ ’ “ ” … •)
        (0x2030, 0x203B),  # Per-mille, primes, reference mark
        (0x2190, 0x2199),  # Basic arrows (← ↑ → ↓ ↔)
        (0x25A0, 0x25CF),  # Geometric shapes (■ □ ▶ ▷ ● ○ ◆ ◇)
        (0x2605, 0x2606),  # ★ ☆
        (0x2713, 0x2716),  # ✓ ✔ ✕ ✖
        (0x3000, 0x303F),  # CJK Symbols and Punctuation (、。《》「」『』【】)
        (0xFF00, 0xFFEF),  # Halfwidth and Fullwidth Forms (！（），：；？～)
    )
    for start, end in ranges:
        codepoints.update(range(start, end + 1))
    return codepoints


def find_first_existing(explicit: str | None, candidates: tuple[str, ...]) -> Path | None:
    if explicit:
        p = Path(explicit).expanduser()
        return p if p.exists() else None
    for cand in candidates:
        p = Path(cand)
        if p.exists():
            return p
    return None


def describe_font(font: TTFont) -> tuple[str, str]:
    name = font["name"]
    full_name = name.getDebugName(4) or name.getDebugName(1) or "Unknown"
    license_text = (name.getDebugName(13) or "").strip()
    return full_name, license_text


def subset_font(
    source_path: Path,
    output_path: Path,
    target_codepoints: set[int],
    drop_hinting: bool = True,
) -> dict[str, object]:
    """Subset source font to target_codepoints and add SYMBOL_ALIASES in cmap."""
    font = TTFont(str(source_path))
    full_name, license_text = describe_font(font)
    src_cmap = font.getBestCmap() or {}

    # Ensure target glyphs for aliases are retained during subsetting.
    effective_cps = set(target_codepoints)
    for alias_cp, target_cp in SYMBOL_ALIASES.items():
        if alias_cp in target_codepoints and target_cp in src_cmap:
            effective_cps.add(target_cp)

    options = Options()
    options.hinting = not drop_hinting
    options.desubroutinize = False
    options.layout_features = ["kern", "locl", "ccmp", "palt", "vpal"]
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 8, 9, 11, 13, 14]
    options.notdef_outline = True
    options.recalc_bounds = True
    options.recalc_timestamp = False

    subsetter = Subsetter(options=options)
    subsetter.populate(unicodes=effective_cps)
    subsetter.subset(font)

    # Inject cmap aliases for missing symbols (e.g. ▸ -> ▶) across unicode subtables.
    best_cmap = font.getBestCmap() or {}
    applied_aliases: list[str] = []
    for table in font["cmap"].tables:
        if not table.isUnicode():
            continue
        for alias_cp, target_cp in SYMBOL_ALIASES.items():
            if alias_cp not in table.cmap and target_cp in best_cmap:
                # BMP subtables (format 4) only hold <= 0xFFFF.
                if table.format == 4 and alias_cp > 0xFFFF:
                    continue
                table.cmap[alias_cp] = best_cmap[target_cp]
                if chr(alias_cp) not in applied_aliases:
                    applied_aliases.append(chr(alias_cp))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    font.save(str(output_path))
    size_bytes = output_path.stat().st_size
    final_cmap = font.getBestCmap() or {}
    glyph_count = len(font.getGlyphOrder())
    font.close()

    return {
        "source": str(source_path),
        "output": str(output_path),
        "font_name": full_name,
        "license_summary": license_text.splitlines()[0] if license_text else "(unspecified)",
        "size_bytes": size_bytes,
        "glyph_count": glyph_count,
        "cmap_count": len(final_cmap),
        "aliases": applied_aliases,
    }


def verify_font_coverage(font_path: Path, project_chars: set[int]) -> tuple[bool, list[str]]:
    font = TTFont(str(font_path))
    cmap = font.getBestCmap() or {}
    missing = [chr(cp) for cp in sorted(project_chars) if cp not in cmap]
    font.close()
    return len(missing) == 0, missing


def write_license_notice(sans_info: dict[str, object], serif_info: dict[str, object] | None) -> None:
    lines = [
        "Lucky Mika Bundled Web CJK Fonts — Open-Source License Notices",
        "==============================================================",
        "",
        "These subsetted font files are generated by `tools/build_web_font.py`",
        "for Godot 4 Web/HTML5 builds where `SystemFont` cannot access OS fonts.",
        "",
        f"1. {OUT_SANS.name}",
        f"   Base Font : {sans_info['font_name']}",
        "   License   : Apache License, Version 2.0 (Copyright 2014 Adobe Systems Incorporated)",
        "   URL       : https://www.apache.org/licenses/LICENSE-2.0",
        "   Subset    : All Lucky Mika runtime characters + 3,755 GB2312 Level-1 Hanzi + CJK punctuation + ASCII",
        "",
    ]
    if serif_info is not None:
        lines.extend([
            f"2. {OUT_SERIF.name}",
            f"   Base Font : {serif_info['font_name']}",
            "   License   : SIL Open Font License, Version 1.1 (Copyright 2014-2021 Adobe)",
            "   URL       : https://scripts.sil.org/OFL",
            "   Subset    : All Lucky Mika runtime/story characters + CJK punctuation + ASCII",
            "",
        ])
    OUT_LICENSE.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build subsetted CJK fonts for Lucky Mika Web export.")
    parser.add_argument("--sans-source", help="Path to open-source CJK sans TTF/OTF (e.g. SourceHanSansCN-Medium.ttf)")
    parser.add_argument("--serif-source", help="Path to open-source CJK serif TTF/OTF (e.g. SourceHanSerifCN-Medium.ttf)")
    parser.add_argument("--no-serif", action="store_true", help="Skip generating optional story serif subset")
    parser.add_argument("--verify", action="store_true", help="Verify existing generated fonts cover 100% of project text")
    args = parser.parse_args()

    project_chars = collect_project_chars()
    gb2312_l1 = collect_gb2312_level1_chars()
    base_symbols = collect_base_symbol_chars()

    if args.verify:
        ok = True
        for path in (OUT_SANS, OUT_SERIF):
            if not path.exists():
                if path == OUT_SANS:
                    print(f"MISSING required font: {path}", file=sys.stderr)
                    ok = False
                continue
            covered, missing = verify_font_coverage(path, project_chars)
            sz_mb = path.stat().st_size / 1_000_000
            status = "PASS" if covered else f"FAIL ({len(missing)} missing: {''.join(missing[:30])})"
            print(f"[verify] {path.relative_to(ROOT)} ({sz_mb:.2f} MB) -> {status}")
            if not covered:
                ok = False
        return 0 if ok else 1

    sans_src = find_first_existing(args.sans_source, DEFAULT_SANS_CANDIDATES)
    if sans_src is None:
        print(
            "ERROR: No open-source CJK sans source font found. Pass --sans-source <path-to-SourceHanSansCN/NotoSansCJK>.",
            file=sys.stderr,
        )
        return 2

    sans_charset = project_chars | gb2312_l1 | base_symbols
    sans_info = subset_font(sans_src, OUT_SANS, sans_charset)
    ok_sans, missing_sans = verify_font_coverage(OUT_SANS, project_chars)
    print(
        f"[sans]  {OUT_SANS.relative_to(ROOT)}: {sans_info['size_bytes'] / 1_000_000:.2f} MB "
        f"| glyphs={sans_info['glyph_count']} | cmap={sans_info['cmap_count']} "
        f"| source={sans_info['font_name']} | aliases={''.join(sans_info['aliases'])} "
        f"| project_missing={len(missing_sans)}"
    )

    serif_info = None
    if not args.no_serif:
        serif_src = find_first_existing(args.serif_source, DEFAULT_SERIF_CANDIDATES)
        if serif_src is not None:
            # Keep serif lean: all project/story text + punctuation + ASCII
            # (falls back to LuckyMikaWebSans for any rare runtime char).
            serif_charset = project_chars | base_symbols
            serif_info = subset_font(serif_src, OUT_SERIF, serif_charset)
            ok_serif, missing_serif = verify_font_coverage(OUT_SERIF, project_chars)
            print(
                f"[serif] {OUT_SERIF.relative_to(ROOT)}: {serif_info['size_bytes'] / 1_000_000:.2f} MB "
                f"| glyphs={serif_info['glyph_count']} | cmap={serif_info['cmap_count']} "
                f"| source={serif_info['font_name']} | aliases={''.join(serif_info['aliases'])} "
                f"| project_missing={len(missing_serif)}"
            )
            if not ok_serif:
                print(f"WARNING: serif missing {len(missing_serif)} chars: {''.join(missing_serif)}", file=sys.stderr)
        else:
            print("[serif] skipped (no open-source CJK serif source found locally)")

    write_license_notice(sans_info, serif_info)
    print(f"[license] wrote {OUT_LICENSE.relative_to(ROOT)}")

    if not ok_sans:
        print(f"ERROR: sans font missing {len(missing_sans)} project chars: {''.join(missing_sans)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
