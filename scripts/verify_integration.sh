#!/usr/bin/env bash
source "$(dirname "$0")/common"
[[ $(scripts/check_patches.sh) = applied ]] || fail '尚未集成'
git -C "$app" diff HEAD --exit-code -- lib/data lib/cloud
base="$root/.run/base-$sha"
if [[ ! -e $base ]]; then git clone --local --no-checkout "$up" "$base"; git -C "$base" checkout --detach "$sha"; fi
[[ $(git -C "$base" rev-parse HEAD) = "$sha" && -z $(git -C "$base" status --porcelain) ]] || fail '原版校验目录存在修改'
(cd "$base" && flutter pub get ${PLUS_OFFLINE:+--offline} --enforce-lockfile)
for dir in "$base" "$app"; do
  report="$root/.run/$(basename "$dir").analysis"
  (cd "$dir" && flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings lib) | tee "$report"
  sed -En '/ • /s/:[0-9]+:[0-9]+ • / • /p' "$report" | LC_ALL=C sort > "$report.normalized"
done
LC_ALL=C comm -13 "$base.analysis.normalized" "$app.analysis.normalized" > .run/new-findings
if [[ -s .run/new-findings ]]; then cat .run/new-findings; fail '新增静态检查问题'; fi
