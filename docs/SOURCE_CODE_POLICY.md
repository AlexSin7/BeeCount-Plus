# 方案 A · 源码公开范围

采用单一扩展仓库，固定官方 Git 子模块。公开 `packages/` 全部四包、`patches/`、`scripts/`、`.github/`、`integration_test/`、依赖锁文件、说明与许可。每个版本另备 ZIP，其中 `upstream/BeeCount/` 展开为原版源码，`SOURCE_REVISION.txt` 记录两项提交，补丁单独存放。该包不含 Git 历史、已签名应用、依赖下载缓存或专用 SDK。

## 本地准备

在已初始化子模块且工作区干净的扩展仓库执行以下命令。输出在 `artifacts/`，不会自动上传。

```bash
scripts/check_licenses.sh
scripts/prepare_public_source.sh
scripts/verify_public_source.sh "artifacts/source-$(git rev-parse HEAD).zip"
```

归档仅取两仓库已提交的 Git 快照，按路径和私钥标头做基础拦截，回读逐文件比较内容、权限和文件列表，校验补丁上下文。重复执行会核验已有文件，不覆盖。校验须在快照对应的 Git 提交执行。过滤无法识别所有敏感数据，公开前需人工检查图片、夹具、文档、提交历史和元数据，特别是作者邮箱及本机路径。禁止提交个人账单、备份、日志、证书和密钥。

## 从归档重建

将 ZIP 解压至任何 Git 仓库之外的全新空目录，避免父仓库导致 Git 忽略补丁，根目录下运行以下命令。使用 Flutter 3.27.3。直接从 Git 克隆时改用根目录 README 的 bootstrap 流程。快照没有 Git 元数据，以下命令只在解压出的副本执行。

```bash
set -e
cd upstream/BeeCount
if git rev-parse --is-inside-work-tree 2>/dev/null; then exit 1; fi
git apply --check ../../patches/bridge.patch
git apply ../../patches/bridge.patch
grep -F beecount_adapter pubspec.yaml
grep -F plus.initializePlus lib/main.dart
flutter pub get
flutter build bundle --no-pub
```

正式公开前核对公众无需登录即可获取对应提交与归档，在 README 和发行说明中登记永久链接、提交及归档 SHA-256，并标明构建环境。[公开仓库](https://github.com/xianhengye/BeeCount-Plus) 提供源码和快照生成脚本，未发布二进制版本。上游是否接受此交付形式及独立包许可范围待书面确认。

上游 `tool/release/ios_beta_release.py` 的格式解析表达式及 `test_ios_beta_release.py` 的合成样例含私钥标头文字。经人工核对，仅匹配已审查的文件路径和完整 SHA-256 时接受这两个文件。任一字节变更后会重新拦截，须复核。未豁免目录或后续版本。
