#!/usr/bin/env python3
"""Ensure every visible QField reference has an AgriTwin translation."""
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
SEARCH_ROOTS = (ROOT / "src/app/qml", ROOT / "src/gui/qml", ROOT / "src/core")
CATALOG = ROOT / "agritwin/i18n/agritwin_en.ts"
# Product and licence attribution in the About screen intentionally retain the upstream name.
ALLOWED_EXCEPTIONS = {
    ("QfAbout", "Powered by QField"),
    ("QfAbout", "Support QField"),
}
QS_TR = re.compile(r"\bqsTr\(\s*([\"'])(.*?)(?<!\\)\1", re.DOTALL)


def main() -> int:
    found = set()
    for directory in SEARCH_ROOTS:
        for path in directory.rglob("*"):
            if path.suffix not in {".qml", ".cpp", ".h"}:
                continue
            content = path.read_text(encoding="utf-8", errors="replace")
            for match in QS_TR.finditer(content):
                source = match.group(2)
                if "QField" in source:
                    found.add((path.stem, source))

    if not CATALOG.exists():
        print(f"Missing catalog: {CATALOG.relative_to(ROOT)}", file=sys.stderr)
        return 1
    root = ET.parse(CATALOG).getroot()
    covered = {
        (context.findtext("name", ""), message.findtext("source", ""))
        for context in root.findall("context")
        for message in context.findall("message")
    }
    missing = sorted(found - covered - ALLOWED_EXCEPTIONS)
    if missing:
        print("Uncovered QField wording:")
        for context, source in missing:
            print(f"  {context}: {source}")
        return 1
    print(f"Covered {len(found) - len(found & ALLOWED_EXCEPTIONS)} QField strings; {len(found & ALLOWED_EXCEPTIONS)} documented exceptions.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
