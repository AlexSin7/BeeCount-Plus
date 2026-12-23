#!/usr/bin/env bash
source "$(dirname "$0")/common"
for pkg in packages/*; do (cd "$pkg" && flutter pub get ${PLUS_OFFLINE:+--offline} && flutter analyze --no-pub && flutter test --no-pub -r expanded); done
scripts/verify_integration.sh
scripts/host_tests.sh
(cd "$app" && flutter test --no-pub -r expanded)
