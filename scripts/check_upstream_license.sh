#!/usr/bin/env bash
set -euo pipefail
exec python3 "$(dirname "$0")/compliance.py" check_upstream_license "$@"
