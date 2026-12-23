#!/usr/bin/env bash
source "$(dirname "$0")/common"
testdir=$(mktemp -d "$app/plus_checks.XXXXXXXX")
cp integration_test/*.dart "$testdir/"
if [[ -d integration_test/goldens ]]; then cp -R integration_test/goldens "$testdir/"; fi
echo "$testdir" >&2
export FLUTTER_ROOT="${FLUTTER_ROOT:-$(cd "$(dirname "$(command -v flutter)")/.." && pwd -P)}"
cd "$app"
flutter test --no-pub -r expanded "$testdir/host_test.dart" "$@"
