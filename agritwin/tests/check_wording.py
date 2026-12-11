#!/usr/bin/env python3
"""Ensure every visible QField reference has an AgriTwin translation."""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import gen_wording

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "agritwin/i18n/agritwin_en.ts"
# Product and licence attribution in the About screen intentionally retain the upstream name.
ALLOWED_EXCEPTIONS = {
    ("QfAbout", "Powered by QField"),
    ("QfAbout", "Support QField"),
}
def main() -> int:
    if not gen_wording.SOURCE.exists():
        print(f"Missing source catalog: {gen_wording.SOURCE.relative_to(ROOT)}", file=sys.stderr)
        return 1
    if not CATALOG.exists():
        print(f"Missing catalog: {CATALOG.relative_to(ROOT)}", file=sys.stderr)
        return 1
    expected = gen_wording.make_catalog()
    if CATALOG.read_bytes() != expected:
        print("AgriTwin wording catalog is stale; run python3 agritwin/tools/gen_wording.py")
        return 1
    root = ET.parse(CATALOG).getroot()
    source_root = ET.parse(gen_wording.SOURCE).getroot()
    expected_keys = {
        (context.findtext("name", ""), message.findtext("source", ""))
        for context in source_root.findall("context")
        for message in context.findall("message")
        if gen_wording.matches(message.findtext("source", ""))
    }
    catalog_keys = {
        (context.findtext("name", ""), message.findtext("source", ""))
        for context in root.findall("context")
        for message in context.findall("message")
    }
    missing = expected_keys - catalog_keys
    if missing:
        print("Uncovered source catalog wording:")
        for context, source in sorted(missing):
            print(f"  {context}: {source}")
        return 1
    print(f"Covered all {len(expected_keys)} source catalog messages; {len(expected_keys & ALLOWED_EXCEPTIONS)} documented About exceptions.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
