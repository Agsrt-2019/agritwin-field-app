from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = root / 'config.json'
copy = root / 'plugins' / 'agritwin_home' / 'config.json'
if source.read_bytes() != copy.read_bytes():
    raise SystemExit('Plugin config copy differs from agritwin/config.json')
print('Plugin config copy matches agritwin/config.json')
