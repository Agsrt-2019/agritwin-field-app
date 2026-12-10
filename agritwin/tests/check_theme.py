#!/usr/bin/env python3
"""Check that the custom theme matches the upstream theme schema and uses hex colours."""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[2]
source = json.loads((root / "resources/theme/theme.json").read_text(encoding="utf-8"))
theme = json.loads((root / "agritwin/theme.json").read_text(encoding="utf-8"))

if set(theme) != set(source):
    raise SystemExit(f"top-level keys differ: expected {sorted(source)}, got {sorted(theme)}")
for palette in ("darkThemeColors", "lightThemeColors"):
    if set(theme[palette]) != set(source[palette]):
        raise SystemExit(f"{palette} keys differ from resources/theme/theme.json")

color = re.compile(r"^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$")
def check_values(obj, path="theme"):
    if isinstance(obj, dict):
        for key, value in obj.items():
            check_values(value, f"{path}.{key}")
    elif not isinstance(obj, str) or not color.fullmatch(obj):
        raise SystemExit(f"{path} must be a #RRGGBB or #AARRGGBB colour, got {obj!r}")

check_values(theme)
print("theme-ok")
