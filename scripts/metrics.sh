#!/usr/bin/env bash
source "$(dirname "$0")/common"
git apply --stat patches/bridge.patch
git apply --stat patches/ios-scene.patch
wc -l packages/*/lib/*.dart
if [[ -d $app ]]; then git -C "$app" diff --stat HEAD; fi
git -C "$up" status --short
