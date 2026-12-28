#!/usr/bin/env bash
# 两台电脑只连接临时裸仓库，禁止网络传输。
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/plus-sync.XXXXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export GIT_AUTHOR_NAME=Tester GIT_COMMITTER_NAME=Tester
export GIT_AUTHOR_EMAIL=test@users.noreply.github.com
export GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL
cd "$sandbox"
git init -q -b main upstream
git -C upstream commit -qm seed --allow-empty
git init -q -b main local
cd local
git submodule add -q ../upstream upstream/BeeCount
mkdir scripts
# 只替换测试副本的目标仓库，实际许可与归档检查另由 CI 运行。
sed 's|^    "https://github.com/\$repo".*|    "../origin.git") ;;|' "$root/scripts/dev_sync.sh" > scripts/dev_sync.sh
chmod +x scripts/dev_sync.sh
cp "$root/scripts/check_dev_history.py" "$root/scripts/privacy_guard.py" scripts/
echo __pycache__/ > .gitignore
for name in check_licenses prepare_public_source; do
  printf '#!/bin/sh\ntest ! -e .git/block-check\n' > "scripts/$name.sh"
  chmod +x "scripts/$name.sh"
done
git add . && git commit -qm init
git clone -q --bare . ../origin.git
git remote add origin ../origin.git
git clone -q --recurse-submodules ../origin.git ../cloud
git -C ../cloud remote set-url origin ../origin.git
sync_dev() { scripts/dev_sync.sh "$@"; }
reject() {
  local before
  before=$(git rev-parse HEAD)
  if sync_dev "$@"; then echo "错误放行 $*"; exit 1; fi
  [[ $(git rev-parse HEAD) == "$before" ]]
}
sync_dev pull
reject push
reject start archive/local-history
touch unstaged; reject start feature/local-demo; test -f unstaged; mv unstaged ../kept
sync_dev start feature/local-demo
echo one > one; git add one; git commit -qm one
touch .git/block-check; reject push; mv .git/block-check ../blocked
sync_dev push
cd ../cloud
reject start feature/local-demo
sync_dev resume feature/local-demo
test "$(cat one)" = one
echo two > two; git add two; git commit -qm two; sync_dev push
cd ../local
sync_dev pull; test "$(cat two)" = two
git commit -qm local --allow-empty
cd ../cloud
git commit -qm cloud --allow-empty; sync_dev push
cd ../local
reject pull; reject push
git switch -q main
git switch -qc archive/local-history; reject push; git switch -q main
sync_dev start feature/cloud-private
GIT_AUTHOR_EMAIL=private@example.invalid git commit -qm private --allow-empty
reject push
git switch -q main
sync_dev start feature/local-intermediate
printf 'fixture' > fixture.p12; git add fixture.p12; git commit -qm fixture
git rm -q fixture.p12; git commit -qm removed; reject push
git switch -q main
git remote set-url --push origin ../elsewhere.git; reject pull
git remote set-url --push origin ../origin.git
git commit -qm unpublished --allow-empty; reject pull
echo '双端同步及拒绝路径通过'
