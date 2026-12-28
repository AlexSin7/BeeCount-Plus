"""Read deployment identity outside the checkout. Never generate a replacement."""
import json
import re
from pathlib import Path


def load_identity():
    path = Path.home() / 'Library/Application Support/LedgerLabFeed/identity.json'
    try:
        data = json.loads(path.read_text())
        bundle, worker = data['bundle'], data['worker']
        if (re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+){2,}', bundle)
                and re.fullmatch(r'[a-z0-9][a-z0-9-]{0,62}', worker)):
            return bundle, worker
    except (OSError, ValueError, KeyError, TypeError):
        pass
    raise SystemExit('缺少有效的本机 identity.json，请按 sidestore/README.md 配置')
