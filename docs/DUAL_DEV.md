# 本机和云电脑接力开发

两端共用 GitHub `AlexSin7/BeeCount-Plus` 的 `main`。分支提交一经推送就公开。私人安装包仓库不作为源码远端。脚本只在手动执行时同步，未提交的修改不会自动转移。

## 首次准备

使用 Bash、Git 2.28 以上、Python 3、Flutter 3.27.3 和 Dart 3.6.1。Windows 可用 WSL 的 Linux 工具链。iOS 打包仍需 Mac 和 Xcode。若云端已有副本，先运行 `git status -sb`，保留已有修改，不在原目录重复克隆。

```bash
git clone --recurse-submodules https://github.com/AlexSin7/BeeCount-Plus.git
cd BeeCount-Plus
git config --local pull.ff only
git config --local push.default simple
# 确认 gh 当前账号并仅使用公开登录名和 GitHub noreply 地址
git config --local user.name "$(gh api user --jq .login)"
git config --local user.email "$(gh api user --jq '.id|tostring')+$(gh api user --jq .login)@users.noreply.github.com"
scripts/dev_sync.sh status
scripts/bootstrap.sh
scripts/check_patches.sh
```

## 开始和接手

先查看 `scripts/dev_sync.sh status`。若有修改、冲突、未推送提交或正在进行的 Git 操作，先核对并保留。以下命令从干净的 `main` 开始，选一项执行。

| 场景 | 命令 |
|---|---|
| 更新正式代码 | `scripts/dev_sync.sh pull` |
| 本机开始新功能 | `scripts/dev_sync.sh start feature/local-account-filter` |
| 云电脑开始另一项功能 | `scripts/dev_sync.sh start feature/cloud-layout` |
| 云电脑接手本机已推送的任务 | `scripts/dev_sync.sh resume feature/local-account-filter` |
| 已在该功能分支，获取另一台电脑的更新 | `scripts/dev_sync.sh pull` |

每个分支同一时间只由一台电脑写入。跨端交接时核对 `git rev-parse HEAD` 和上次交接 SHA。并行任务各用一条分支。脚本仅快进。分叉或主线前进导致推送被拒时，保留原分支，从最新 main 建新分支并逐项挑选需要的提交，解决冲突、重新测试。不要强推。

## 提交和交接

1. 修改扩展包、补丁或脚本。`.run`、`.tools` 及 `artifacts` 不同步，不能只在临时副本中改代码。补丁切换后若隔离副本失配，先核对其中的修改，备份旧副本，再运行 `scripts/bootstrap.sh`。上游锁定值改变时先审查新版本及 `.run/current`。
2. 按路径暂存，检查 `git diff --cached`、`git diff --cached --check`，按范围提交。检查 `git log --format=fuller -p origin/main..HEAD` 和所有图片。自动筛查不能替代人工隐私检查。
3. 执行相关测试。涉及 Git 工具时运行 `scripts/test_dev_sync.sh`，应用变更按 AGENTS.md 验证。获准后执行 `scripts/dev_sync.sh push`。它只推当前功能分支，先做许可、历史与源码快照检查，最后比对远端 SHA。超时先查询远端，不重复创建分支。
4. 交接时记录分支、完整 SHA、变更、测试及剩余问题。通过 PR 审阅与 CI 后压缩合并到 main。两端在工作区干净时执行 `git switch main` 和 `scripts/dev_sync.sh pull`，再核对 `git rev-parse HEAD origin/main` 两行一致。已合并的任务不继续在旧功能分支上开发。

本机旧 `archive/local-history` 含私人历史，仅限本地。不要将其推送、合入主线或复制到云端。推送代码不触发 IPA 或私人订阅部署，发版另见[发布清单](RELEASES.md)。

合并前检查 GitHub 网页的提交邮箱隐私设置，确认合并作者也使用 noreply。无法确认时停止合并。不要把旧用户名、设备目录、部署标识或私人账户写进脚本和示例。
