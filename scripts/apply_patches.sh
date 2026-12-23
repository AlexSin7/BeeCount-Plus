#!/usr/bin/env bash
source "$(dirname "$0")/common"
state=$(scripts/check_patches.sh)
case ${1:-apply}:$state in
 apply:clean) git -C "$app" apply "$root/patches/bridge.patch";;
 undo:applied) git -C "$app" apply -R "$root/patches/bridge.patch";;
 apply:applied|undo:clean) echo '已处于目标状态';;
 *) fail '只支持 apply 或 undo';;
esac
