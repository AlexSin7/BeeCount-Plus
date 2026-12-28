#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
version=${1:?需要新版本号}; build=${2:?需要构建号}; notes=${3:?需要更新说明}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[1-9][0-9]*$ ]] || exit 2
export PYTHONPATH="$root/.tools/qr${PYTHONPATH:+:$PYTHONPATH}"
cli=${WRANGLER:-$(command -v wrangler || true)}
[[ -x $cli ]] || { echo '请用 WRANGLER 指定本机 Wrangler 的绝对路径'; exit 1; }
state="$HOME/Library/Application Support/LedgerLabFeed"
[[ -s $state/path && -s $state/domain && -s .run/feed/assets/apps.json ]] || { echo '原订阅配置缺失，停止以免更换地址'; exit 1; }
python3 sidestore/feed.py verify
scripts/check_licenses.sh
ipa="artifacts/phone-$version-$build/LedgerLab-$version.ipa"
if [[ ! -f $ipa ]]; then sidestore/build.sh "$version" "$build"; fi
python3 sidestore/feed.py stage "$ipa" "$notes"
(cd .run/feed && "$cli" deploy)
python3 sidestore/feed.py verify
