#!/usr/bin/env bash
source "$(dirname "$0")/common"
[[ -f .run/previous_verified ]] || fail '尚无通过全套验收的上一版本'
read -r old extension < .run/previous_verified
[[ $old =~ ^[a-f0-9]{40}$ && $extension =~ ^[a-f0-9]{40}$ ]] || fail '无效版本记录'
folder=$root/.run/recovery-$extension
if [[ ! -e $folder ]]; then
 git clone --local --no-checkout "$root" "$folder"
 git -C "$folder" checkout --detach "$extension"
 git -C "$folder" -c protocol.file.allow=always -c "submodule.upstream/BeeCount.url=$up" submodule update --init
fi
[[ -z $(git -C "$folder" status --porcelain) && $(git -C "$folder" rev-parse HEAD) = "$extension" ]] || fail '恢复目录有修改或版本不符'
[[ $(git -C "$folder" rev-parse HEAD:upstream/BeeCount) = "$old" ]] || fail '上游版本不匹配'
(cd "$folder" && scripts/bootstrap.sh)
echo "已在独立目录恢复源码 $folder，未切换或降级数据库"
