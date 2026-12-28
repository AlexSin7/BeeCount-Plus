#!/usr/bin/env bash
# 本机与云电脑共用。只同步已有提交，不代替开发者选择文件或解决冲突。
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "停止：$*" >&2; exit 1; }
repo=AlexSin7/BeeCount-Plus
up=upstream/BeeCount
valid_remote() {
  case "$1" in
    "https://github.com/$repo"|"https://github.com/$repo.git"|"git@github.com:$repo.git") ;;
    *) fail 'origin 地址异常，请检查拉取和推送地址' ;;
  esac
}
valid_remote "$(git remote get-url --all origin)"
valid_remote "$(git remote get-url --push --all origin)"
[[ $(git config --get remote.origin.mirror || true) != true ]] || fail '禁止镜像推送'
branch=$(git symbolic-ref --quiet --short HEAD) || fail '当前不在分支上'
command=${1:-status}
name=${2:-}
case "$command" in
  start|resume) [[ $# == 2 && $name =~ ^feature/(local|cloud)-[a-z0-9][a-z0-9._-]*$ ]] && git check-ref-format --branch "$name" >/dev/null || fail '需要 feature/local-主题 或 feature/cloud-主题（英文小写）' ;;
  status|pull|push) [[ $# -le 1 ]] || fail '多余参数' ;;
  *) fail '用法：scripts/dev_sync.sh status|pull|start 分支|resume 分支|push' ;;
esac
# 不允许同名旧远端分支被误当作新的工作分支。
git fetch --no-tags --prune origin '+refs/heads/*:refs/remotes/origin/*'
base=$(git rev-parse --verify refs/remotes/origin/main)
echo "当前 $branch $(git rev-parse HEAD)，GitHub main $base"
git status --short --branch --ignore-submodules=none
if [[ $command == status ]]; then
  echo '相对 GitHub main 的本地独有、远端独有提交数'
  git rev-list --left-right --count "HEAD...$base"
  git submodule status
  exit 0
fi
for mark in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer; do
  [[ ! -e $(git rev-parse --git-path "$mark") ]] || fail '请先完成当前 Git 操作'
done
clean=$(git status --porcelain --untracked-files=all --ignore-submodules=none)
[[ -z $clean ]] || fail '请先处理未提交文件或子模块变更'
[[ $branch == main || $branch =~ ^feature/(local|cloud)-[a-z0-9][a-z0-9._-]*$ ]] || fail '禁止在归档或未知分支操作'
check_pin() {
  local pin
  pin=$(git rev-parse "$1:$up")
  if [[ -f .run/current && $(cat .run/current) != "$pin" ]]; then
    fail '隔离工程与目标上游版本不同，请先审核并用 scripts/sync_upstream.sh 对齐版本'
  fi
}
update_module() {
  git submodule update --init --checkout -- "$up"
  [[ $(git -C "$up" rev-parse HEAD) == "$(git rev-parse HEAD:$up)" ]] || fail '上游版本不一致'
  if [[ -d .run/$(git rev-parse HEAD:"$up") ]]; then scripts/check_patches.sh; fi
}
if [[ $command == push ]]; then
  [[ $branch != main ]] || fail '禁止直接推送 main'
  git merge-base --is-ancestor "$base" HEAD || fail '请先合入最新 origin/main 并重新测试'
  if git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
    git merge-base --is-ancestor "refs/remotes/origin/$branch" HEAD || fail '另一台电脑已有新提交，先整合再推送'
  fi
  [[ -z $(git rev-list --merges "$base..HEAD") ]] || fail '请检查合并历史，防止带入归档分支'
  if git show-ref --verify --quiet refs/heads/archive/local-history; then
    old=$(git merge-base HEAD refs/heads/archive/local-history || true)
    if [[ -n $old ]]; then git merge-base --is-ancestor "$old" "$base" || fail '包含本地归档历史'; fi
  fi
  emails=$(git log --format='%ae%n%ce' "$base..HEAD")
  [[ -n $emails ]] || fail '没有待提交的功能改动'
  while IFS= read -r email; do
    [[ $email =~ ^[a-zA-Z0-9+._-]+@users\.noreply\.github\.com$ ]] || fail '请检查未公开提交的作者及提交者邮箱'
  done <<< "$emails"
  check_pin HEAD
  git diff --check "$base" HEAD
  # 检查最终快照以外的中间提交，避免先加入后删除的敏感文件进入公开历史。
  python3 scripts/check_dev_history.py "$base"
  scripts/check_licenses.sh
  scripts/prepare_public_source.sh
  sha=$(git rev-parse HEAD)
  git -c push.followTags=false push -u origin "refs/heads/$branch:refs/heads/$branch"
  remote=$(git ls-remote --exit-code origin "refs/heads/$branch" | cut -f1)
  [[ $sha == "$remote" ]] || fail '远端 SHA 已变化，请先回读分支'
  echo "远端已核验 $branch $sha"
  exit 0
fi
if [[ $command == start || $command == resume ]]; then
  [[ $branch == main ]] || fail '请先切回 main'
  if [[ $command == start ]]; then
    if git show-ref --verify --quiet "refs/heads/$name" || git show-ref --verify --quiet "refs/remotes/origin/$name"; then fail '分支已存在，请用 resume'; fi
  else
    target=$(git rev-parse --verify "refs/remotes/origin/$name") || fail '远端分支不存在'
    check_pin "$target"
    if git show-ref --verify --quiet "refs/heads/$name"; then
      git merge-base --is-ancestor "refs/heads/$name" "$target" || fail '本地功能分支有独有提交'
    fi
  fi
fi
if [[ $branch == main ]]; then
  git merge-base --is-ancestor HEAD "$base" || fail 'main 有独有提交，请人工核对'
  check_pin "$base"
  git merge --ff-only "$base"
  git branch --set-upstream-to=origin/main main
else
  target=$(git rev-parse --verify "refs/remotes/origin/$branch") || fail '远端没有此分支'
  check_pin "$target"
  git merge --ff-only "$target"
fi
if [[ $command == start ]]; then
  git switch -c "$name"
elif [[ $command == resume ]]; then
  if git show-ref --verify --quiet "refs/heads/$name"; then
    git switch "$name"
    git merge --ff-only "$target"
    git branch --set-upstream-to="origin/$name" "$name"
  else
    git switch --track -c "$name" "origin/$name"
  fi
fi
update_module
git status -sb
