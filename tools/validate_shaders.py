#!/usr/bin/env python3
"""
Lightweight structural validator for OmniRTX shaders.
Checks include guards, balanced braces, ReShade metadata, and credit attribution.
Made by Rishon — free to use with credit.
"""

from pathlib import Path
import sys

SHADER_EXTS = {".hlsli", ".hlsl", ".glsl", ".fx", ".usf", ".gdshader"}


def check_balanced_braces(text: str) -> bool:
    depth = 0
    in_line_comment = False
    in_block_comment = False
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
        elif in_block_comment:
            if ch == "*" and nxt == "/":
                in_block_comment = False
                i += 1
        else:
            if ch == "/" and nxt == "/":
                in_line_comment = True
                i += 1
            elif ch == "/" and nxt == "*":
                in_block_comment = True
                i += 1
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth < 0:
                    return False
        i += 1
    return depth == 0


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    files = sorted(p for p in root.rglob("*") if p.suffix.lower() in SHADER_EXTS)
    if not files:
        print("ERROR: No shader files found.")
        return 1

    failures = 0
    for path in files:
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(root)
        if not check_balanced_braces(text):
            print(f"[FAIL] {rel}: Unbalanced braces")
            failures += 1
            continue

        if path.suffix.lower() in {".hlsli", ".hlsl", ".glsl", ".usf"}:
            opens = sum(
                1 for line in text.splitlines()
                if line.lstrip().startswith(("#if ", "#ifdef ", "#ifndef "))
            )
            closes = sum(
                1 for line in text.splitlines()
                if line.lstrip().startswith("#endif")
            )
            if opens != closes:
                print(f"[FAIL] {rel}: Mismatched preprocessor #if* ({opens}) / #endif ({closes})")
                failures += 1
                continue

        if path.suffix.lower() == ".fx" and "technique " not in text:
            print(f"[FAIL] {rel}: Missing ReShade technique block")
            failures += 1
            continue

        print(f"[OK]   {rel} ({len(text.splitlines())} lines)")

    readme = (root / "README.md").read_text(encoding="utf-8")
    if "Rishon" not in readme:
        print("[FAIL] README.md missing attribution")
        failures += 1

    print(f"\nValidated {len(files)} shader files, {failures} failure(s).")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
