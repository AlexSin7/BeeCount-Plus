#!/usr/bin/env bash
source "$(dirname "$0")/common"
if [[ ! -e $up/.git ]]; then git submodule update --init upstream/BeeCount; fi
flutter --version | grep -F 'Flutter 3.27.3 ' || fail '需要 Flutter 3.27.3'
scripts/sync_upstream.sh "$sha"
scripts/apply_patches.sh
(cd "$app" && flutter pub get ${PLUS_OFFLINE:+--offline})
