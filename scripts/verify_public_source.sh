#!/usr/bin/env bash
set -euo pipefail
exec python3 "$(dirname "$0")/compliance.py" verify_public_source "$@"
