#!/usr/bin/env bash
source "$(dirname "$0")/common"
ref=${1:-$sha}
[[ $ref =~ ^[0-9a-f]{40}$ || $ref =~ ^v?[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail '仅接受正式版标签或完整 SHA'
if [[ $ref =~ ^[0-9a-f]{40}$ ]]; then
  if ! git -C "$up" cat-file -e "$ref^{commit}" 2>/dev/null; then git -C "$up" fetch origin "$ref"; fi
else
  if ! git -C "$up" show-ref --verify --quiet "refs/tags/$ref"; then git -C "$up" fetch origin "refs/tags/$ref:refs/tags/$ref"; fi
  ref=refs/tags/$ref
fi
target=$(git -C "$up" rev-parse --verify "$ref^{commit}")
dir=$root/.run/$target
if [[ ! -e $dir ]]; then git clone --local --no-checkout "$up" "$dir"; git -C "$dir" checkout --detach "$target"; fi
[[ $(git -C "$dir" rev-parse HEAD) = "$target" ]] || fail '集成副本版本异常'
if [[ -f patches/bridge.patch ]]; then
  git -C "$dir" apply --reverse --check "$root/patches/bridge.patch" 2>/dev/null || git -C "$dir" apply --check "$root/patches/bridge.patch" || fail '桥接冲突，保留原选择。请核对错误列出的宿主接口。'
fi
pointer=$(mktemp .run/current.XXXXXXXX)
printf '%s\n' "$target" > "$pointer"; mv "$pointer" .run/current
