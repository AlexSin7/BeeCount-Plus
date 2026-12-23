#!/usr/bin/env bash
set -euo pipefail
curl -fsSL --retry 2 https://api.github.com/repos/TNT-Likely/BeeCount/releases/latest | python3 -c 'import json,sys,re; d=json.load(sys.stdin); t=d["tag_name"]; assert not d["draft"] and not d["prerelease"] and re.fullmatch(r"v?\d+\.\d+\.\d+",t);print(t)'
