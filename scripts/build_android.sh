#!/usr/bin/env bash
source "$(dirname "$0")/common"
scripts/bootstrap.sh
cd "$app"
flutter build apk --debug
