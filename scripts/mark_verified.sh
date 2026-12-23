#!/usr/bin/env bash
source "$(dirname "$0")/common"
[[ $(git rev-parse HEAD:upstream/BeeCount) = "$sha" ]] || fail "请先记录对应的上游引用"
[[ -z $(git status --porcelain) ]] || fail '请先提交或保留修改，当前不记录验证状态'
scripts/bootstrap.sh
scripts/run_tests.sh
scripts/build_android.sh
scripts/build_ios.sh
record="$sha $(git rev-parse HEAD)"
if [[ -f .run/verified && $(cat .run/verified) != "$record" ]]; then cp .run/verified .run/previous_verified; fi
printf '%s\n' "$record" > .run/verified
