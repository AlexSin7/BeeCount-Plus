#!/usr/bin/env bash
set -euo pipefail
exec python3 "$(dirname "$0")/compliance.py" prepare_public_source "$@"
