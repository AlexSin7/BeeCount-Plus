#!/usr/bin/env bash
source "$(dirname "$0")/common"
p=$root/patches/bridge.patch
cd "$app"
[[ $(git rev-parse HEAD) = "$sha" ]] || fail '版本不符'
if git apply --reverse --check "$p" 2>/dev/null; then echo applied
elif git apply --check "$p"; then echo clean
else git diff --stat; fail '补丁冲突，请比对宿主构造器、Provider 及 pubspec，并只更新失配的注入点'; fi
