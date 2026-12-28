#!/usr/bin/env bash
# 在保有原订阅配置的 Mac 上运行。默认只检查配置。
set -euo pipefail
cd "$(dirname "$0")/.."
state="$HOME/Library/Application Support/LedgerLabFeed"
repo=AlexSin7/BeeCount-Plus-Private
python3 - "$state" <<'PY'
from scripts.local_identity import load_identity
from pathlib import Path
import re, sys
_, name = load_identity()
state = Path(sys.argv[1])
if not re.fullmatch(r'[A-Za-z0-9_-]{43}', (state/'path').read_text().strip()):
    raise SystemExit('路径格式错误')
if not re.fullmatch(r'https://' + re.escape(name) + r'\.[a-z0-9-]+\.workers\.dev',
                    (state/'domain').read_text().strip()):
    raise SystemExit('原服务名和域名不一致')
print('本机配置格式通过')
PY
[[ $# == 0 ]] && exit 0
[[ $# == 1 && $1 == --configure-private ]] || exit 2
[[ $(gh api "repos/$repo" --jq .visibility) == private ]]
for env in ios-build ios-preview ios-release; do
  gh api "repos/$repo/environments/$env" --silent
done
for env in ios-build ios-preview ios-release; do
  gh secret set LEDGER_IDENTITY --env "$env" -R "$repo" < "$state/identity.json"
  if [[ $env != ios-build ]]; then
    for field in domain path; do
      key=FEED_DOMAIN
      if [[ $field == path ]]; then key=FEED_PATH; fi
      tr -d '\r\n' < "$state/$field" | gh secret set "$key" --env "$env" -R "$repo"
    done
  fi
done
echo '原身份和订阅配置已写入私人环境。另行设置 Xcode 版本及 Cloudflare 发布凭证。'
